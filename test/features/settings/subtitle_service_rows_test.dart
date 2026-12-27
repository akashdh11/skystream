/// Accounts' subtitle services: what their rows say, and the form behind each,
/// which tries a key or a sign-in before it keeps it. How a service is asked is
/// test/common/accounts/subtitle_service_checks_test.dart's.
library;

import 'dart:async';

import 'package:flutter/rendering.dart'
    show RenderParagraph, SemanticsData, SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfForm, NfIconButton, NfInfoNote, NfTextField, NfToastHost;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/accounts/subtitle_service_checks.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/core/storage/storage_service.dart'
    show kOsPasswordKey, kSubDlPasswordKey;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, PlayerSettingsNotifier, playerSettingsProvider;
import 'package:skystream/features/settings/presentation/subtitle_service_forms.dart'
    show OpenSubtitlesAccount;
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:talker/talker.dart' show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/memory_secure_store.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;
import '../../support/test_logging.dart';

final _l10n = AppLocalizationsEn();

const _key = 'fixture-key';
const _other = 'fixture-other-key';
const _name = 'fixture-name';
const _mail = 'someone@fixture.test';
const _word = 'fixture-word';

const _yes = ServiceAccepted();
const _silent = ServiceNotChecked(ServiceSilence.noAnswer);

/// Stands in for asking the services: each question waits for [answer].
final class _Services implements SubtitleServiceChecks {
  _Services({this.openSubtitlesBuiltIn = true});

  @override
  final bool openSubtitlesBuiltIn;

  /// What was asked, with what.
  final List<String> asked = [];

  /// Which of the questions nobody wanted to know about any more.
  final Set<int> stopped = {};

  /// What an account at SubDL hands out.
  String fetched = _key;

  final List<Completer<ServiceCheck>> _answers = [];

  Future<ServiceCheck> _ask(String question, Future<void>? stopped) {
    final index = asked.length;
    final answer = Completer<ServiceCheck>();
    asked.add(question);
    _answers.add(answer);
    unawaited(
      stopped!.then((_) {
        if (!answer.isCompleted) this.stopped.add(index);
      }),
    );
    return answer.future;
  }

  /// Answers the last question.
  void answer(ServiceCheck check) => _answers.last.complete(check);

  @override
  Future<ServiceCheck> openSubtitles({
    required String key,
    required String username,
    required String password,
    Future<void>? stopped,
  }) => _ask('OpenSubtitles [$key] [$username] [$password]', stopped);

  @override
  Future<ServiceCheck> subDl(String key, {Future<void>? stopped}) =>
      _ask('SubDL [$key]', stopped);

  @override
  Future<({String? key, ServiceCheck check})> fetchSubDlKey({
    required String email,
    required String password,
    Future<void>? stopped,
  }) async {
    final check = await _ask('SubDL [$email] [$password]', stopped);
    return (key: check is ServiceAccepted ? fetched : null, check: check);
  }

  @override
  Future<ServiceCheck> subSource(String key, {Future<void>? stopped}) =>
      _ask('SubSource [$key]', stopped);
}

final _services = Provider<SubtitleServiceChecks>(
  (ref) => throw UnimplementedError(),
);

final _openSubtitles = openSubtitlesRow(checks: _services);
final _subDl = subDlRow(checks: _services);
final _subSource = subSourceRow(checks: _services);

/// A store with no room left.
final class _Full extends PlayerSettingsNotifier {
  @override
  PlayerSettings build() => const PlayerSettings();

  @override
  Future<void> setSubSourceApiKey(String key) async => throw StateError(key);
}

void main() {
  // Whether the buttons stand side by side goes by how wide their words are.
  setUpAll(loadAppTestFonts);

  TestWidgetsFlutterBinding.ensureInitialized();

  late _Services services;
  late Preferences prefs;
  late MemorySecureStore secrets;

  Future<List<Override>> given(
    Map<String, Object> stored, {
    Map<String, String> passwords = const {},
    bool builtIn = true,
  }) async {
    services = _Services(openSubtitlesBuiltIn: builtIn);
    // As v3 leaves it, so that nothing of v2's is looked for.
    prefs = await testPreferences({'doh_enabled': false, ...stored});
    secrets = MemorySecureStore(passwords);
    return [
      _services.overrideWithValue(services),
      preferencesProvider.overrideWithValue(prefs),
      secureStoreProvider.overrideWithValue(secrets),
    ];
  }

  group('The rows', () {
    Future<List<String?>> lines(
      Map<String, Object> stored, {
      Map<String, String> passwords = const {},
      bool builtIn = true,
    }) async {
      final container = ProviderContainer.test(
        overrides: await given(stored, passwords: passwords, builtIn: builtIn),
      );
      final scope = ContainerSettingsScope(container);
      container.listen(playerSettingsProvider, (_, _) {});
      await pumpEventQueue();
      return [
        for (final row in [_openSubtitles, _subDl, _subSource])
          row.line(_l10n, scope),
      ];
    }

    test('say what each service is asked with', () async {
      expect(await lines({}), [
        'Built-in access',
        'Not set up',
        'Built-in access',
      ]);
      expect(
        await lines({
          'player_os_key': _key,
          'player_subdl_key': _key,
          'player_ss_key': _key,
        }),
        ['Your own API key', 'API key saved', 'Your own API key'],
      );
      expect(
        await lines(
          {'player_os_user': _name},
          passwords: {kOsPasswordKey: _word},
        ),
        ['Signed in as fixture-name', 'Not set up', 'Built-in access'],
      );
    });

    test('a name whose password did not come along is not signed in, and '
        'neither is a build without a key', () async {
      expect((await lines({'player_os_user': _name})).first, 'Built-in access');
      expect(
        (await lines({'player_os_user': _name, 'player_os_key': _key})).first,
        'Your own API key',
      );
      expect((await lines({}, builtIn: false)).first, 'Not set up');
      expect(
        (await lines(
          {'player_os_user': _name},
          passwords: {kOsPasswordKey: _word},
          builtIn: false,
        )).first,
        'Not set up',
      );
    });
  });

  test('an account says what is there, never what it is', () {
    expect(
      '${const OpenSubtitlesAccount(key: _key, username: _name)}',
      allOf(isNot(contains(_key)), isNot(contains(_name))),
    );
  });

  group('The form', () {
    /// Opens the page and presses [row].
    Future<void> open(
      WidgetTester tester,
      ActionRow row, {
      Map<String, Object> stored = const {},
      Map<String, String> passwords = const {},
      bool builtIn = true,
      bool full = false,
      FormFactorPreset preset = FormFactorPreset.desktop,
      double textScale = 1,
      Locale? locale,
      void Function()? before,
    }) async {
      final overrides = await given(
        stored,
        passwords: passwords,
        builtIn: builtIn,
      );
      final page = SettingsPlacePage(
        tree: SettingsTree([
          [
            SettingsSection(
              id: 'accounts',
              title: (_) => 'Accounts',
              line: (_, _) => '',
              icon: row.icon,
              page: SettingsPageSpec(
                id: 'accounts',
                title: (_) => 'Accounts',
                groups: [
                  SettingsGroup(
                    id: 'default',
                    rows: [_openSubtitles, _subDl, _subSource],
                  ),
                ],
              ),
            ),
          ],
        ]),
        place: SettingsPlace.tryParse('accounts')!,
        onGo: (_) {},
      );
      // From the platform, as a person sets it: the form lies over the page.
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAppScreen(
        tester,
        page,
        preset: preset,
        locale: locale,
        around: (navigator) => NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: navigator,
        ),
        overrides: [
          ...overrides,
          if (full) playerSettingsProvider.overrideWith(_Full.new),
        ],
      );
      await tester.pumpAndSettle();
      before?.call();
      if (preset.isTv) {
        // With the remote, so that the row has the focus to give and to get.
        final stop = 'settings-${row.id}';
        for (var i = 0; i < 4 && focusedStopId() != stop; i++) {
          await press(tester, 'D');
        }
        expectFocus(stop);
        await press(tester, 'O');
      } else {
        await tester.tap(find.text(row.title(_l10n)));
      }
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsWidgets);
    }

    Finder field(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is NfTextField && w.label == label),
      matching: find.byType(EditableText),
    );

    String? errorAt(WidgetTester tester, String label) => tester
        .widget<NfTextField>(
          find.byWidgetPredicate((w) => w is NfTextField && w.label == label),
        )
        .error;

    Finder button(String label) => find.widgetWithText(NfButton, label);

    Future<void> save(WidgetTester tester, [String label = 'Save']) async {
      await tester.tap(button(label));
      await tester.pump();
    }

    bool isOpen() => find.byType(NfTextField).evaluate().isNotEmpty;

    testWidgets('keeps a sign-in that the service takes, the password in the '
        'protected store alone, and says so', (tester) async {
      await open(tester, _openSubtitles);
      await tester.enterText(field('Username'), ' $_name ');
      await tester.enterText(field('Password'), _word);
      await save(tester);
      expect(services.asked, ['OpenSubtitles [] [$_name] [$_word]']);
      expect(prefs.peekRaw('player_os_user'), isNull);
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(prefs.peekRaw('player_os_user'), _name);
      expect(secrets.entries, {kOsPasswordKey: _word});
      expect(find.text('Signed in as fixture-name'), findsOneWidget);
      expect(find.text('OpenSubtitles is set up.'), findsOneWidget);
    });

    testWidgets(
      'has the password that the protected store would not give while '
      'the settings were read',
      (tester) async {
        await open(
          tester,
          _openSubtitles,
          stored: {'player_os_user': _name},
          before: () => secrets.entries[kOsPasswordKey] = _word,
        );
        String typed(String label) =>
            tester.widget<EditableText>(field(label)).controller.text;
        expect((typed('Username'), typed('Password') == _word), (_name, true));
        await tester.tap(button('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Signed in as fixture-name'), findsOneWidget);
      },
    );

    testWidgets('puts a no under what it is about, keeps nothing and leaves '
        'what was typed', (tester) async {
      await open(tester, _openSubtitles);
      await tester.enterText(field('Username'), _name);
      await tester.enterText(field('Password'), _word);
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      services.answer(const ServiceRefused(ServiceRefusal.key));
      await tester.pumpAndSettle();
      expect(
        errorAt(tester, 'API key (optional)'),
        "OpenSubtitles doesn't know this key. Copy it again from your account.",
      );
      expect(errorAt(tester, 'Password'), isNull);
      await save(tester);
      services.answer(const ServiceRefused(ServiceRefusal.signIn));
      await tester.pumpAndSettle();
      expect(errorAt(tester, 'API key (optional)'), isNull);
      expect(
        errorAt(tester, 'Password'),
        "OpenSubtitles doesn't accept this name or password.",
      );
      expect(button('Save anyway'), findsNothing);
      expect(services.asked, hasLength(2));
      expect(services.asked.toSet(), hasLength(1), reason: 'the same again');
      expect(prefs.peekRaw('player_os_user'), isNull);
      expect(prefs.peekRaw('player_os_key'), isNull);
      expect(secrets.entries, isEmpty);
    });

    testWidgets('says why nobody knows, and keeps it all the same if told '
        'to', (tester) async {
      await open(tester, _subSource);
      await tester.enterText(field('API key (optional)'), _key);
      var label = 'Save';
      for (final (check, words) in [
        (_silent, "Can't reach SubSource. Check your connection."),
        (
          const ServiceNotChecked(ServiceSilence.tooOften),
          'SubSource asks for a pause. Try again later.',
        ),
        (
          const ServiceNotChecked(
            ServiceSilence.tooOften,
            retryAfter: Duration(seconds: 60),
          ),
          'SubSource asks for a pause. Try again in a minute.',
        ),
        (
          const ServiceNotChecked(
            ServiceSilence.tooOften,
            retryAfter: Duration(seconds: 61),
          ),
          'SubSource asks for a pause. Try again in 2 minutes.',
        ),
        (
          const ServiceNotChecked(ServiceSilence.blocked),
          'SubSource answered with a web page instead of data. Your network '
              'or a bot check may be blocking it. Try another network, or turn '
              'on DNS over HTTPS in Settings, Network.',
        ),
        (
          const ServiceNotChecked(ServiceSilence.unreadable),
          "SubSource gave an answer SkyStream doesn't understand.",
        ),
      ]) {
        await save(tester, label);
        expect(button('Save anyway'), findsNothing);
        services.answer(check);
        await tester.pumpAndSettle();
        expect(find.text(words), findsOneWidget);
        expect(
          tester.getSemantics(find.text(words)),
          isSemantics(label: words, isLiveRegion: true),
          reason: 'a screen reader says it',
        );
        label = 'Retry';
      }
      await save(tester, 'Save anyway');
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(prefs.peekRaw('player_ss_key'), _key);
      expect(find.text('Your own API key'), findsOneWidget);
      expect(
        find.text('SubSource is set up.'),
        findsNothing,
        reason: 'nobody knows that',
      );
    });

    testWidgets('does not send a person to DNS over HTTPS who has it on', (
      tester,
    ) async {
      await open(tester, _subSource, stored: {'doh_enabled': true});
      expect(
        ProviderScope.containerOf(tester.element(find.byType(NfTextField)))
            .read(dohSettingsProvider)
            .enabled,
        isTrue,
      );
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      services.answer(const ServiceNotChecked(ServiceSilence.blocked));
      await tester.pumpAndSettle();
      expect(find.textContaining('Try another network.'), findsOneWidget);
      expect(find.textContaining('DNS over HTTPS'), findsNothing);
    });

    testWidgets('"Save anyway" is only for what was just tried', (
      tester,
    ) async {
      await open(tester, _subSource);
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      services.answer(_silent);
      await tester.pumpAndSettle();
      expect(button('Save anyway'), findsOneWidget);
      await tester.enterText(field('API key (optional)'), _other);
      await tester.pumpAndSettle();
      expect(button('Save anyway'), findsNothing);
      expect(button('Save'), findsOneWidget);
      expect(find.textContaining("Can't reach"), findsNothing);
    });

    testWidgets('a field that changes while the service is asked stops the '
        'question, and its answer is not that of the new text', (tester) async {
      await open(tester, _subSource);
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      await tester.enterText(field('API key (optional)'), _other);
      await tester.pump();
      expect(services.stopped, {0});
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(isOpen(), isTrue);
      expect(prefs.peekRaw('player_ss_key'), isNull);
      await save(tester);
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('player_ss_key'), _other);
    });

    testWidgets('Back while the service is asked stops the question and '
        'leaves everything as it was', (tester) async {
      await open(tester, _subSource);
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      await save(tester);
      expect(services.asked, ['SubSource [$_key]'], reason: 'asked once');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(services.stopped, {0});
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(prefs.peekRaw('player_ss_key'), isNull);
      expect(find.text('SubSource is set up.'), findsNothing);
    });

    testWidgets('takes a key without the blanks and line breaks that a copy '
        'brings, and a password as it was typed', (tester) async {
      await open(tester, _openSubtitles);
      await tester.enterText(field('Username'), _name);
      await tester.enterText(field('Password'), ' $_word ');
      await tester.enterText(
        field('API key (optional)'),
        ' fixture-\u200Bkey\u00A0',
      );
      await save(tester);
      expect(services.asked, ['OpenSubtitles [$_key] [$_name] [ $_word ]']);
    });

    testWidgets('all of it empty goes back to the built-in access, and asks '
        'nobody', (tester) async {
      await open(
        tester,
        _openSubtitles,
        stored: {'player_os_user': _name, 'player_os_key': _key},
        passwords: {kOsPasswordKey: _word},
      );
      for (final label in ['Username', 'Password', 'API key (optional)']) {
        await tester.enterText(field(label), '');
      }
      await save(tester);
      await tester.pumpAndSettle();
      expect(services.asked, isEmpty);
      expect(isOpen(), isFalse);
      expect(secrets.entries, isEmpty);
      expect(prefs.peekRaw('player_os_key'), '');
      expect(find.text('OpenSubtitles is set up.'), findsNothing);
      expect(find.text('Built-in access'), findsNWidgets(2));
    });

    testWidgets('a name without its password, as it comes from an old '
        "phone's backup, asks for the other half", (tester) async {
      await open(tester, _openSubtitles, stored: {'player_os_user': _name});
      expect(find.text(_name), findsOneWidget);
      await save(tester);
      expect(services.asked, isEmpty);
      await tester.pumpAndSettle();
      expect(
        errorAt(tester, 'Password'),
        'Fill in the name and the password, or neither.',
      );
      await tester.enterText(field('Username'), '');
      await tester.enterText(field('Password'), _word);
      await save(tester);
      await tester.pumpAndSettle();
      expect(services.asked, isEmpty);
      expect(errorAt(tester, 'Password'), isNull);
      expect(errorAt(tester, 'Username'), isNotNull);
    });

    testWidgets('a build without a key of its own asks for one first', (
      tester,
    ) async {
      await open(tester, _openSubtitles, builtIn: false);
      expect(
        tester
            .widgetList<NfTextField>(find.byType(NfTextField))
            .map((field) => field.label),
        [_l10n.apiKey, 'Username', 'Password'],
      );
      await tester.enterText(field('Username'), _name);
      await tester.enterText(field('Password'), _word);
      await save(tester);
      await tester.pumpAndSettle();
      expect(services.asked, isEmpty);
      expect(errorAt(tester, _l10n.apiKey), 'Enter your API key.');
    });

    testWidgets("SubDL's key is fetched with an account, and neither its "
        'password nor an old one is kept', (tester) async {
      await open(
        tester,
        _subDl,
        stored: {'player_subdl_key': _other, 'player_subdl_email': _mail},
        passwords: {kSubDlPasswordKey: _word},
      );
      expect(field('Email'), findsOneWidget);
      expect(find.text(_mail), findsNothing);
      await tester.enterText(field('Email'), _mail);
      await tester.enterText(field('Password'), _word);
      await save(tester);
      expect(services.asked, ['SubDL [$_mail] [$_word]']);
      services.answer(const ServiceRefused(ServiceRefusal.noKey));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This SubDL account has no key yet. Make one on its website.',
        ),
        findsOneWidget,
      );
      expect(button('Save anyway'), findsNothing);
      expect(prefs.peekRaw('player_subdl_key'), _other);
      await save(tester, 'Retry');
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(prefs.peekRaw('player_subdl_key'), _key);
      expect(prefs.peekRaw('player_subdl_email'), '');
      expect(secrets.entries, isEmpty);
      expect(find.text('SubDL is set up.'), findsOneWidget);
    });

    testWidgets('a sign-in that could not be asked about has nothing to '
        'keep', (tester) async {
      await open(tester, _subDl);
      await tester.enterText(field('Email'), _mail);
      await tester.enterText(field('Password'), _word);
      await save(tester);
      services.answer(_silent);
      await tester.pumpAndSettle();
      expect(find.textContaining("Can't reach SubDL"), findsOneWidget);
      expect(button('Save anyway'), findsNothing);
    });

    testLogging('says that it could not be saved, and tells the log neither '
        'the key nor what went wrong with it', (tester) async {
      await open(tester, _subSource, full: true);
      await tester.enterText(field('API key (optional)'), _key);
      await save(tester);
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't save this."), findsOneWidget);
      expect(find.text('SubSource is set up.'), findsNothing);
      expect(
        loggedMessages(LogLevel.warning),
        contains('Settings: accounts.subsource is not saved (StateError)'),
      );
      expectLogHoldsNone([_key]);
    });

    testWidgets('leads to where the service hands out a key', (tester) async {
      final browser = BrowserProbe(tester);
      for (final (row, label, address) in [
        (
          _openSubtitles,
          'Create an account',
          'https://www.opensubtitles.com/users/sign_up',
        ),
        (_subDl, 'Get your key', 'https://subdl.com/panel/api'),
        (_subSource, 'Get your key', 'https://subsource.net/dashboard/profile'),
      ]) {
        await open(tester, row);
        await tester.tap(button(label));
        await tester.pumpAndSettle();
        expect('${browser.opened.last}', address);
        await tester.tap(button('Cancel'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('on a keyboard Enter goes from field to field, past the eye, '
        'and saves from the last', (tester) async {
      await open(tester, _openSubtitles);
      expect(focusedStopId(), 'form.name');
      await tester.enterText(field('Username'), _name);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(focusedStopId(), 'form.password');
      await tester.enterText(field('Password'), _word);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(focusedStopId(), 'form.key');
      expect(services.asked, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(services.asked, ['OpenSubtitles [] [$_name] [$_word]']);
      services.answer(_yes);
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
    });

    testWidgets('on a TV the remote reaches every part, with the eye beside '
        'its field', (tester) async {
      await open(tester, _openSubtitles, preset: FormFactorPreset.tv);
      expectFocus('form.name');
      expect(tester.testTextInput.isVisible, isFalse);
      await press(tester, 'D');
      expectFocus('form.password');
      await press(tester, 'R');
      expectFocus('form.password.reveal');
      await press(tester, 'L');
      expectFocus('form.password');
      await press(tester, 'D');
      expectFocus('form.key');
      await press(tester, 'D');
      expectFocus('form.link');
      await press(tester, 'D');
      final landed = focusedStopId();
      expect(landed, anyOf('form.cancel', 'form.save'));
      await press(tester, landed == 'form.save' ? 'L' : 'R');
      expect(focusedStopId(), isNot(landed));
      expect(focusedStopId(), anyOf('form.cancel', 'form.save'));
    });

    /// Whether [text] is anywhere in what a screen reader is given.
    bool isSaid(WidgetTester tester, String text) {
      var found = false;
      bool visit(SemanticsNode node) {
        final SemanticsData(:label, :value, :hint, :tooltip) = node
            .getSemanticsData();
        found |= [label, value, hint, tooltip].any((it) => it.contains(text));
        node.visitChildren(visit);
        return true;
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      return found;
    }

    final eye = find.byWidgetPredicate(
      (widget) => widget is NfIconButton && widget.tooltip == 'Show code',
    );

    testWidgets(
      'a saved key is covered when its form opens again, for a screen '
      'reader too, until its eye is pressed',
      (tester) async {
        for (final (row, setting, label) in [
          (_openSubtitles, 'player_os_key', 'API key (optional)'),
          (_subDl, 'player_subdl_key', _l10n.apiKey),
          (_subSource, 'player_ss_key', 'API key (optional)'),
        ]) {
          await open(tester, row, stored: {setting: _key});
          final key = field(label);
          bool isCovered() => tester.widget<EditableText>(key).obscureText;
          expect(
            tester.widget<EditableText>(key).controller.text == _key,
            isTrue,
            reason: '$setting: it is there',
          );
          expect(isCovered(), isTrue, reason: setting);
          expect(isSaid(tester, _key), isFalse, reason: setting);
          await tester.tap(eye);
          await tester.pump();
          expect(isCovered(), isFalse, reason: setting);
          await tester.tap(eye);
          await tester.pump();
          expect(isCovered(), isTrue, reason: setting);
          expect(isSaid(tester, _key), isFalse, reason: setting);
          await tester.tap(button('Cancel'));
          await tester.pumpAndSettle();
        }
        expectLogHoldsNone([_key]);
      },
    );

    testWidgets(
      'a key that is typed stands in the open, and is covered once it '
      'was saved',
      (tester) async {
        await open(tester, _subSource);
        final key = field('API key (optional)');
        expect(eye, findsNothing);
        await tester.enterText(key, _key);
        await tester.pump();
        expect(tester.widget<EditableText>(key).obscureText, isFalse);
        expect(eye, findsNothing);
        await save(tester);
        services.answer(_yes);
        await tester.pumpAndSettle();
        expect(isOpen(), isFalse);
        await tester.tap(find.text('SubSource'));
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(key).obscureText, isTrue);
        expect(eye, findsOneWidget);
        expect(isSaid(tester, _key), isFalse);
      },
    );

    testWidgets(
      'on a TV a saved key is covered in the entry over its field too, '
      'and the remote reaches its eye',
      (tester) async {
        await open(
          tester,
          _subSource,
          stored: {'player_ss_key': _key},
          preset: FormFactorPreset.tv,
        );
        expectFocus('form.key');
        await press(tester, 'R');
        expectFocus('form.key.reveal');
        await press(tester, 'L');
        expectFocus('form.key');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        final holding = [
          for (final it in tester.widgetList<EditableText>(
            find.byType(EditableText),
          ))
            if (it.controller.text == _key) it.obscureText,
        ];
        expect(holding, [
          true,
          true,
        ], reason: 'the field, and the entry over it');
        expect(isSaid(tester, _key), isFalse);
      },
    );

    testWidgets('on a TV the focus stays on the button that asked, whatever '
        'the service says', (tester) async {
      await open(
        tester,
        _subSource,
        stored: {'player_ss_key': _key},
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DD');
      if (focusedStopId() == 'form.cancel') await press(tester, 'R');
      expectFocus('form.save');
      await press(tester, 'O');
      expectFocus('form.save');
      services.answer(_silent);
      await tester.pumpAndSettle();
      expectFocus('form.save');
      await press(tester, 'L');
      expectFocus('form.anyway');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
      expect(focusedStopId(), 'settings-accounts.subsource');
    });

    /// What of the form is in sight.
    Rect window(WidgetTester tester) => tester.getRect(
      find
          .ancestor(
            of: find.byType(NfForm),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );

    void expectInSight(WidgetTester tester, Finder what) {
      final box = tester.getRect(what);
      final sight = window(tester);
      expect(
        box.top >= sight.top - 0.5 && box.bottom <= sight.bottom + 0.5,
        isTrue,
        reason: '$box in $sight',
      );
    }

    /// Asks with the form's last button, which is Save.
    Future<void> ask(WidgetTester tester, ServiceCheck answer) async {
      final save = find.byType(NfButton).last;
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pump();
      services.answer(answer);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a no is in sight under its field, on a phone on its side too',
      (tester) async {
        await open(
          tester,
          _subDl,
          stored: {'player_subdl_key': _key},
          preset: FormFactorPreset.phoneLandscape,
        );
        await ask(tester, const ServiceRefused(ServiceRefusal.key));
        expectInSight(tester, find.text(_l10n.accountKeyUnknown('SubDL')));
      },
    );

    for (final (scale, answer) in [
      (1.0, _silent),
      (1.0, const ServiceNotChecked(ServiceSilence.blocked)),
      (1.3, _silent),
      (1.3, const ServiceNotChecked(ServiceSilence.blocked)),
    ]) {
      testWidgets('on a TV the sentence and the button with the focus are in '
          'sight at text size $scale: ${answer.why.name}', (tester) async {
        await open(
          tester,
          _subDl,
          stored: {'player_subdl_key': _key},
          preset: FormFactorPreset.tv,
          textScale: scale,
        );
        await press(tester, 'DDDDDD');
        if (focusedStopId() == 'form.cancel') await press(tester, 'R');
        expectFocus('form.save');
        await press(tester, 'O');
        services.answer(answer);
        await tester.pumpAndSettle();
        expectFocus('form.save');
        expectInSight(tester, find.byType(NfButton).last);
        expectInSight(tester, find.byType(NfInfoNote));
      });
    }

    testWidgets('on a TV a no takes the focus to its field, with the reason in '
        'sight', (tester) async {
      await open(
        tester,
        _subDl,
        stored: {'player_subdl_key': _key},
        preset: FormFactorPreset.tv,
        textScale: 1.3,
      );
      await press(tester, 'DDDDDD');
      if (focusedStopId() == 'form.cancel') await press(tester, 'R');
      await press(tester, 'O');
      services.answer(const ServiceRefused(ServiceRefusal.key));
      await tester.pumpAndSettle();
      expectFocus('form.key');
      expectInSight(tester, find.text(_l10n.accountKeyUnknown('SubDL')));
    });

    testWidgets('on a TV a no leaves the focus with somebody who has moved on '
        'to Cancel', (tester) async {
      await open(
        tester,
        _subDl,
        stored: {'player_subdl_key': _key},
        preset: FormFactorPreset.tv,
        textScale: 1.3,
      );
      await press(tester, 'DDDDDD');
      if (focusedStopId() == 'form.cancel') await press(tester, 'R');
      await press(tester, 'O');
      await press(tester, 'L');
      expectFocus('form.cancel');
      services.answer(const ServiceRefused(ServiceRefusal.key));
      await tester.pumpAndSettle();
      expectFocus('form.cancel');
    });

    for (final (preset, locale) in [
      (FormFactorPreset.phonePortrait, const Locale('en')),
      (FormFactorPreset.phoneLandscape, const Locale('en')),
      (FormFactorPreset.phonePortrait, const Locale('ar')),
      (FormFactorPreset.tv, const Locale('en')),
    ]) {
      testWidgets('fits at twice the text on ${preset.name} in '
          '${locale.languageCode}, with every sentence showing', (
        tester,
      ) async {
        await open(
          tester,
          _subDl,
          stored: {'player_subdl_key': _key},
          preset: preset,
          locale: locale,
          textScale: 2,
        );
        await ask(tester, const ServiceNotChecked(ServiceSilence.blocked));
        expect(tester.takeException(), isNull);
        final words = lookupAppLocalizations(locale);
        expect(button(words.settingsSaveAnyway), findsOneWidget);
        expectInSight(tester, find.byType(NfInfoNote));
      });
    }

    for (final row in [_openSubtitles, _subDl, _subSource]) {
      testWidgets('cuts no button off on a phone at twice the text '
          '(${row.id})', (tester) async {
        await open(
          tester,
          row,
          preset: FormFactorPreset.phonePortrait,
          textScale: 2,
        );
        final labels = tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(NfButton, skipOffstage: false),
            matching: find.byType(RichText, skipOffstage: false),
            skipOffstage: false,
          ),
        );
        // The link, Cancel and Save.
        expect(labels, hasLength(greaterThanOrEqualTo(3)));
        for (final label in labels) {
          expect(
            label.didExceedMaxLines,
            isFalse,
            reason: label.text.toPlainText(),
          );
        }
      });
    }
  });
}

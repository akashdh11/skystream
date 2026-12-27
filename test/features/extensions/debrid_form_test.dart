// Plan 6G (Task 6G-5; R14 to R17): the form that debrid's row on Accounts opens. Save asks the service first; a clear no stands under the field, anything
// else over the buttons, with "Save anyway" beside it; a code that is kept is
// never shown again; closing the form ends the check, and waits for what is being
// written. What the row says of each standing, and when it has the store asked, is
// debrid_row_test's: here it asks nobody.
//
// The setup is the app's own, over a secure store and settings in memory; the
// service answers when the test says so. The codes are made up, and no failure's
// text may show one: a test asks with a bool, and names the place.
library;

import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PlatformException, TextInputAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfChip,
        NfIconButton,
        NfRowPlace,
        NfTextField,
        NfToastHost;
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        KeyRingStore,
        PrefKeys,
        Preferences,
        SecretCopies,
        SecureKeys,
        SecureStore;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/extensions/presentation/debrid_row.dart';
import 'package:skystream/features/settings/presentation/settings_row_view.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart' show loadAppTestFonts, pumpAppScreen;
import '../../support/fake_sign_in_probe.dart';
import 'support/hub_pump.dart' show textOf;

/// Two codes, plainly made up.
final _code = 'made-up-' * 3;
final _other = 'also-made-up-' * 2;

const _rd = DebridProvider.realDebrid;
const _ad = DebridProvider.allDebrid;
const _tb = DebridProvider.torBox;
const _none = DebridProvider.none;

const _about = 'Plays torrents through your debrid service, as direct links.';
const _refused = "Real-Debrid doesn't accept the code any more";
const _wrong =
    'Real-Debrid says this code is wrong. Copy it again from your account '
    'page.';
const _saved = 'A code is saved.';
const _unread =
    "The saved code can't be read right now. Debrid is off until it can.";

final class _Refused implements Exception {
  const _Refused();
}

/// A secure store that may be locked, be full, or let a write wait.
final class _Store implements SecureStore {
  final Map<String, String> entries = {};
  int asked = 0;
  bool isLocked = false;
  Exception lockedWith = const _Refused();
  bool isFull = false;
  Future<void>? reads;
  Future<void>? writes;

  @override
  Future<String?> read(String key) async {
    asked++;
    if (reads case final reads?) await reads;
    if (isLocked) throw lockedWith;
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (writes case final writes?) await writes;
    if (isFull) throw const _Refused();
    entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (writes case final writes?) await writes;
    if (isFull) throw const _Refused();
    entries.remove(key);
  }

  /// Whether it holds [service] with [code], or nothing at all for none.
  bool holds(DebridProvider service, [String code = '']) => service == _none
      ? entries.isEmpty
      : entries[SecureKeys.debridProvider] == service.id &&
            entries[SecureKeys.debridApiKey] == code;
}

/// One check of a code that is out. It holds the code, so no matcher gets it.
final class _Ask {
  _Ask(this.service, this.code, this.scope);

  final DebridProvider service;
  final String code;
  final CallScope scope;
  final Completer<DebridChecked> answer = Completer();
}

/// The debrid services, which answer when the test says so.
final class _Services extends DebridService {
  _Services(super.ref, this._asks);

  final List<_Ask> _asks;

  @override
  Future<DebridChecked> verify({
    required DebridProvider provider,
    required String apiKey,
    required CallScope scope,
  }) {
    final ask = _Ask(provider, apiKey, scope);
    _asks.add(ask);
    return Future.any([
      ask.answer.future,
      scope.whenCancelled.then(
        (_) => const DebridRefusal(DebridFault.noAnswer),
      ),
    ]);
  }
}

/// Debrid's row as Accounts shows it: how it stands, and a press opens the form.
final Widget _debridRow = FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  child: SettingsRowView(
    row: debridRow,
    group: 'page',
    place: NfRowPlace.only,
    order: 0,
    onOpen: (_) {},
  ),
);

late _Store _store;
late Preferences _prefs;
late List<_Ask> _asks;
late ProviderContainer _app;

/// Draws debrid's row, over a device that has [kept] and [mark].
Future<void> _draw(
  WidgetTester tester, {
  (DebridProvider, String)? kept,
  String? mark,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  List<Override> overrides = const [],
  bool inKeyRing = false,
}) async {
  _store = _Store();
  if (kept case (final service, final code)) {
    _store.entries.addAll({
      SecureKeys.debridProvider: service.id,
      SecureKeys.debridApiKey: code,
      SecureKeys.debridUsername: 'tester',
    });
  }
  _prefs = await testPreferences({'debrid_mark': ?mark});
  _asks = [];
  _app = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(_prefs),
      secureStoreProvider.overrideWithValue(
        inKeyRing
            ? AppSecrets(
                store: KeyRingStore(_store),
                copies: SecretCopies.among(_prefs),
              )
            : _store,
      ),
      debridServiceProvider.overrideWith((ref) => _Services(ref, _asks)),
      debridLookProvider.overrideWith((ref) {}),
      ...overrides,
    ],
  );
  addTearDown(_app.dispose);
  await pumpAppScreen(
    tester,
    ListView(children: [_debridRow]),
    preset: preset,
    locale: locale,
    container: _app,
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: navigator,
    ),
  );
  await tester.pump();
}

/// What the row says of it.
String _row(WidgetTester tester) => textOf(
  tester,
  find.byKey(const ValueKey('page.debrid.line'), skipOffstage: false),
).replaceAll(RegExp('[\u2068\u2069]'), '');

/// Draws the row and opens its form.
Future<void> _open(
  WidgetTester tester, {
  (DebridProvider, String)? kept,
  String? mark,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  List<Override> overrides = const [],
}) async {
  await _draw(
    tester,
    kept: kept,
    mark: mark,
    preset: preset,
    locale: locale,
    overrides: overrides,
  );
  await _press(tester);
}

/// Presses the row.
Future<void> _press(WidgetTester tester) async {
  await tester.tap(find.byWidget(_debridRow));
  await tester.pumpAndSettle();
}

/// Some frames, for what goes on by itself while a button turns.
Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Finder _chip(DebridProvider service) => find.byWidgetPredicate(
  (widget) =>
      widget is NfChip && widget.stopId == 'form.service.${service.name}',
);

Finder _button(String id) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == 'form.$id',
);

NfButton _buttonOf(WidgetTester tester, String id) =>
    tester.widget<NfButton>(_button(id));

final Finder _field = find.descendant(
  of: find.byType(NfTextField),
  matching: find.byType(EditableText),
);

/// Whether the form is on the screen.
bool _isOpen() => _button('cancel').evaluate().isNotEmpty;

DebridProvider? _picked(WidgetTester tester) => DebridProvider.values
    .where((service) => tester.widget<NfChip>(_chip(service)).selected)
    .firstOrNull;

/// Picks [service], types [code] and presses Save.
Future<void> _save(
  WidgetTester tester,
  DebridProvider service,
  String code,
) async {
  await tester.tap(_chip(service));
  await tester.pumpAndSettle();
  await tester.enterText(_field, code);
  await tester.pump();
  await _tap(tester, 'save');
}

/// Presses the button [id] of the form.
Future<void> _tap(WidgetTester tester, String id) async {
  await tester.ensureVisible(_button(id));
  await tester.pump();
  await tester.tap(_button(id));
  await _pumps(tester);
}

/// Enters [code] on a TV, in the system's keyboard, which a press on the field
/// has opened. Its Done saves.
Future<void> _enterOnTv(WidgetTester tester, String code) async {
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(EditableText).last, code);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _pumps(tester);
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _answer(WidgetTester tester, DebridChecked answer) async {
  _asks.last.answer.complete(answer);
  await _pumps(tester);
  if (!_store.isFull) await tester.pumpAndSettle();
}

const _good = DebridAccount(name: 'tester', premium: true);

/// Fails when a code is in a text, in what a widget says of itself, in what a
/// screen reader hears, or in the log.
void _noCode(WidgetTester tester, String where) {
  final texts = [
    for (final text in tester.widgetList<Text>(
      find.byType(Text, skipOffstage: false),
    ))
      text.data ?? text.textSpan?.toPlainText() ?? '',
  ].join('\n');
  final widgets = tester.binding.rootElement!.toStringDeep();
  final heard = StringBuffer();
  void hear(SemanticsNode node) {
    final data = node.getSemanticsData();
    heard.writeln(
      '${data.identifier} ${data.label} ${data.value} ${data.hint} '
      '${data.tooltip}',
    );
    node.visitChildren((child) {
      hear(child);
      return true;
    });
  }

  if (tester.binding.renderViews.first.owner?.semanticsOwner?.rootSemanticsNode
      case final root?) {
    hear(root);
  }
  final log = [
    for (final data in talker.history)
      '${data.message} ${data.exception} ${data.error}',
  ].join('\n');
  for (final code in [_code, _other]) {
    expect(texts.contains(code), isFalse, reason: 'a text, $where');
    expect(widgets.contains(code), isFalse, reason: 'a widget, $where');
    expect('$heard'.contains(code), isFalse, reason: 'a reader, $where');
    expect(log.contains(code), isFalse, reason: 'the log, $where');
  }
}

/// Goes along the form's buttons to the one of [id].
Future<void> _walkTo(WidgetTester tester, String id) async {
  for (final key in ['LLLL', 'R', 'R', 'R']) {
    if (focusedStopId() == 'form.$id') return;
    await press(tester, key);
  }
  expectFocus('form.$id');
}

void main() {
  setUpAll(loadAppTestFonts);

  setUp(() {
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  group('Opening it', () {
    testWidgets(
      'asks the store that nobody has asked yet, and says what debrid '
      'does',
      (tester) async {
        await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
        await tester.pumpAndSettle();
        expect(_row(tester), 'API key saved');
        expect(_store.asked, 0);

        await _press(tester);
        expect(_store.asked, greaterThan(0));
        expect(find.text(_about), findsOneWidget);
        expect(_picked(tester), _rd);
        expect(find.text(_saved), findsOneWidget);
        await _tap(tester, 'cancel');
        await tester.pumpAndSettle();
        expect(_row(tester), 'Real-Debrid · tester');
      },
    );

    testWidgets(
      'its services have no outline in the panel at the side of a TV',
      (tester) async {
        for (final preset in [
          FormFactorPreset.tv,
          FormFactorPreset.phonePortrait,
        ]) {
          await _open(tester, preset: preset);
          for (final service in DebridProvider.values) {
            final chip = tester.widget<NfChip>(_chip(service));
            expect(chip.filled, preset.isTv, reason: '${preset.name} $service');
          }
        }
      },
    );

    testWidgets('with a mark that says there is none, opening the form asks no '
        'store either', (tester) async {
      await _open(tester, mark: 'off');
      expect(_picked(tester), _none);
      expect(_field, findsNothing);
      expect(_button('disconnect'), findsNothing);
      expect(_store.asked, 0);
    });
  });

  group('Save', () {
    testWidgets('keeps a code that the service takes, closes the form and says '
        'so', (tester) async {
      await _open(tester);
      await _save(tester, _ad, ' $_code\n');
      expect(_asks, hasLength(1));
      expect(_asks.single.service, _ad);
      expect(_asks.single.code == _code, isTrue, reason: 'as it is sent');
      expect(_buttonOf(tester, 'save').busy, isTrue);
      expect(_store.holds(_none), isTrue, reason: 'nothing is kept yet');

      // Pressing it again asks nobody.
      await _tap(tester, 'save');
      expect(_asks, hasLength(1));

      await _answer(tester, _good);
      expect(_isOpen(), isFalse);
      expect(_store.holds(_ad, _code), isTrue);
      expect(find.text('AllDebrid is set up.'), findsOneWidget);
      expect(_row(tester), 'AllDebrid · tester');
      _noCode(tester, 'after the save');
    });

    testWidgets('says that the code is wrong under the field, and keeps '
        'nothing', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      await _answer(tester, const DebridRefusal(DebridFault.refused));
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).error,
        _wrong,
      );
      expect(find.text(_wrong), findsOneWidget);
      expect(_button('anyway'), findsNothing);
      expect(find.widgetWithText(NfButton, 'Save'), findsOneWidget);
      expect(_store.holds(_none), isTrue);
      _noCode(tester, 'after a clear no');

      // It is about the text that was there.
      await tester.enterText(_field, _other);
      await tester.pump();
      expect(find.text(_wrong), findsNothing);
    });

    for (final (refusal, says) in [
      (
        const DebridRefusal(DebridFault.locked),
        'Real-Debrid has locked this account.',
      ),
      (
        const DebridRefusal(DebridFault.blocked),
        'Real-Debrid refuses this network. A VPN or your provider can be the '
            'reason.',
      ),
      (
        const DebridRefusal(DebridFault.tooMany),
        'Real-Debrid got too many requests. Wait a minute.',
      ),
      (
        const DebridRefusal(DebridFault.service),
        'Real-Debrid has trouble right now.',
      ),
      (
        const DebridRefusal(DebridFault.noAnswer),
        "Real-Debrid didn't answer in time.",
      ),
      (const DebridRefusal(DebridFault.offline), 'You seem to be offline.'),
      (
        const DebridRefusal(DebridFault.unreadable),
        "Real-Debrid gave an answer SkyStream can't read. Try again later.",
      ),
      (
        const DebridRefusal(DebridFault.said, message: 'Its own words'),
        'Real-Debrid says: \u2068Its own words\u2069',
      ),
    ]) {
      testWidgets(
        '"$says" stands over the buttons, and "Save anyway" keeps the '
        'code without another check',
        (tester) async {
          await _open(tester);
          await _save(tester, _rd, _code);
          await _answer(tester, refusal);
          expect(find.text(says), findsOneWidget);
          expect(
            tester.widget<NfTextField>(find.byType(NfTextField)).error,
            isNull,
          );
          expect(_buttonOf(tester, 'save').label, 'Retry');
          expect(_store.holds(_none), isTrue);
          _noCode(tester, says);

          await _tap(tester, 'anyway');
          await tester.pumpAndSettle();
          expect(_isOpen(), isFalse);
          expect(_asks, hasLength(1));
          expect(_store.holds(_rd, _code), isTrue);
          // Nobody has said that it works.
          expect(find.text('Real-Debrid is set up.'), findsNothing);
          expect(_row(tester), 'Real-Debrid');
        },
      );
    }

    for (final onTv in [false, true]) {
      testWidgets('a Wi-Fi that wants a sign-in is said in the place of that, '
          'with its button, and the code is asked about again after it · '
          '${onTv ? 'a remote' : 'a finger'}', (tester) async {
        final l10n = AppLocalizationsEn();
        final wifi = FakeSignInProbe(wanted: true);
        await _open(
          tester,
          overrides: [signInProbeProvider.overrideWithValue(wifi)],
        );
        await _save(tester, _rd, _code);
        await _answer(tester, const DebridRefusal(DebridFault.service));
        expect(wifi.asks, 0);
        await _tap(tester, 'save');
        await _answer(tester, const DebridRefusal(DebridFault.unreadable));
        expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
        expect(find.textContaining("can't read"), findsNothing);
        expect(_button('anyway'), findsOneWidget);
        if (onTv) {
          FocusEngine.of(tester.element(_button('sign-in'))).focusStop(
            FocusMemory.routeKeyOf(tester.element(_button('sign-in'))),
            'form.sign-in',
          );
          await tester.pump();
          expectFocus('form.sign-in');
          await press(tester, 'O');
        } else {
          await _tap(tester, 'sign-in');
        }
        expect(wifi.opened, 1);
        expect(_asks, hasLength(2));

        comeBackSignedIn(tester, wifi);
        await _pumps(tester);
        expect(_asks, hasLength(3));
        expect(_button('sign-in'), findsNothing);
        if (onTv) expectFocus('form.save');
        _noCode(tester, 'after a sign-in');
        await _answer(tester, _good);
        expect(_isOpen(), isFalse);
        expect(_store.holds(_rd, _code), isTrue);
      });
    }

    testWidgets('Retry asks once more, and another text takes "Save anyway" '
        'away', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      await _tap(tester, 'save');
      expect(_asks, hasLength(2));
      expect(_button('anyway'), findsNothing);
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      expect(_button('anyway'), findsOneWidget);
      await tester.enterText(_field, _other);
      await tester.pump();
      expect(_button('anyway'), findsNothing);
      expect(_buttonOf(tester, 'save').label, 'Save');
    });

    testWidgets('says when the device could not keep it, which nothing gets '
        'round', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      _store.isFull = true;
      await _answer(tester, _good);
      expect(
        find.text("The code couldn't be saved. Is the disk full?"),
        findsOneWidget,
      );
      expect(_button('anyway'), findsNothing);
      expect(_picked(tester), _rd, reason: 'what was typed is still there');
      expect(_field, findsOneWidget);
      _noCode(tester, 'after a full disk');

      _store.isFull = false;
      await _tap(tester, 'save');
      await _answer(tester, _good);
      expect(_isOpen(), isFalse);
      expect(_store.holds(_rd, _code), isTrue);
    });

    testWidgets('an empty field asks nobody, and says so under it', (
      tester,
    ) async {
      await _open(tester);
      await _save(tester, _ad, ' \u200B ');
      expect(find.text('Enter your code from AllDebrid.'), findsOneWidget);
      expect(_asks, isEmpty);
      expect(_button('anyway'), findsNothing);
      expect(_store.holds(_none), isTrue);
    });

    testWidgets('None, with nothing set up, closes the form', (tester) async {
      await _open(tester);
      await _tap(tester, 'save');
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      expect(_asks, isEmpty);
      expect(find.text('Disconnect'), findsNothing);
    });
  });

  group('The field', () {
    testWidgets('hides the code, and its keyboard neither corrects nor '
        'suggests', (tester) async {
      await _open(tester);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(_field);
      expect(field.obscureText, isTrue);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(
        find.text('Copy it from \u2068real-debrid.com/apitoken\u2069.'),
        findsOneWidget,
      );
    });

    testWidgets('says for each service where its code is', (tester) async {
      await _open(tester);
      for (final (service, page) in [
        (_rd, 'real-debrid.com/apitoken'),
        (_ad, 'alldebrid.com/apikeys'),
        (_tb, 'torbox.app/settings'),
      ]) {
        await tester.tap(_chip(service));
        await tester.pumpAndSettle();
        expect(find.text('Copy it from \u2068$page\u2069.'), findsOneWidget);
      }
      await _save(tester, _tb, _code);
      expect(_asks.single.service, _tb);
      await _answer(tester, _good);
      expect(_store.holds(_tb, _code), isTrue);
      expect(find.text('TorBox is set up.'), findsOneWidget);
    });

    testWidgets('shows the code by its eye alone', (tester) async {
      await _open(tester);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      await tester.enterText(_field, _code);
      final eye = find.byWidgetPredicate(
        (widget) => widget is NfIconButton && widget.tooltip == 'Show code',
      );
      bool isHidden() => tester.widget<EditableText>(_field).obscureText;
      expect(isHidden(), isTrue);
      await tester.tap(eye);
      await tester.pump();
      expect(isHidden(), isFalse);
      await tester.tap(eye);
      await tester.pump();
      expect(isHidden(), isTrue);
    });

    testWidgets('keeps what was typed when the service is changed, and only '
        'Save sends it, to the service that is picked then', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      expect(_button('anyway'), findsOneWidget);

      await tester.tap(_chip(_ad));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(_field).controller.text == _code,
        isTrue,
        reason: 'it is often pasted first',
      );
      expect(
        find.text('Copy it from \u2068alldebrid.com/apikeys\u2069.'),
        findsOneWidget,
      );
      // What Real-Debrid came to says nothing of AllDebrid.
      expect(find.textContaining("didn't answer"), findsNothing);
      expect(_button('anyway'), findsNothing);
      expect(_asks, hasLength(1), reason: 'a pick asks nobody');
      await tester.enterText(_field, _other);
      await _pumps(tester);
      expect(_asks, hasLength(1), reason: 'nor does typing');

      await _tap(tester, 'save');
      expect(_asks, hasLength(2));
      expect(_asks.last.service, _ad);
      expect(_asks.last.code == _other, isTrue, reason: 'what is there now');
      await _answer(tester, const DebridRefusal(DebridFault.refused));
      expect(find.textContaining('AllDebrid says'), findsOneWidget);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      expect(find.textContaining('says this code is wrong'), findsNothing);
      expect(_store.holds(_none), isTrue);
    });

    testWidgets('Enter saves', (tester) async {
      await _open(tester);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      await tester.enterText(_field, _code);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _pumps(tester);
      expect(_asks, hasLength(1));
      await _answer(tester, _good);
      expect(_store.holds(_rd, _code), isTrue);
    });
  });

  group('A code that is kept', () {
    testWidgets('is never shown again, and Save asks about it', (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      expect(find.text(_saved), findsOneWidget);
      expect(_field, findsNothing);
      _noCode(tester, 'over a kept code');

      await _tap(tester, 'save');
      expect(_asks.single.service, _rd);
      expect(_asks.single.code == _code, isTrue, reason: 'the kept one');
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      expect(find.text("Real-Debrid didn't answer in time."), findsOneWidget);
      expect(_button('anyway'), findsNothing, reason: 'it is kept already');
      await _tap(tester, 'save');
      await _answer(tester, _good);
      expect(_isOpen(), isFalse);
      expect(find.text('Real-Debrid is set up.'), findsOneWidget);
      expect(_store.holds(_rd, _code), isTrue);
    });

    testWidgets('and turns out to be wrong: it stays, and the field asks for '
        'another', (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      await _tap(tester, 'save');
      await _answer(tester, const DebridRefusal(DebridFault.refused));
      expect(find.text(_wrong), findsOneWidget);
      expect(_field, findsOneWidget);
      expect(find.text(_saved), findsNothing);
      expect(_store.holds(_rd, _code), isTrue);
      await _tap(tester, 'cancel');
      await tester.pumpAndSettle();
      expect(_row(tester), _refused);

      // Typed again and saved anyway, it is no better than it was.
      await _press(tester);
      expect(find.text(_wrong), findsOneWidget);
      await tester.enterText(_field, _code);
      await _tap(tester, 'save');
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      await _tap(tester, 'anyway');
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      expect(find.text('Real-Debrid is set up.'), findsNothing);
      expect(_row(tester), _refused);
    });

    testWidgets('is never offered, checked or kept for the other service', (
      tester,
    ) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      await tester.tap(_chip(_ad));
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsNothing);
      expect(
        tester.widget<EditableText>(_field).controller.text.isEmpty,
        isTrue,
        reason: 'the kept code is in no field',
      );
      await _tap(tester, 'save');
      expect(find.text('Enter your code from AllDebrid.'), findsOneWidget);
      expect(_asks, isEmpty);
      expect(_store.holds(_rd, _code), isTrue);

      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsOneWidget);
      expect(_field, findsNothing);
    });

    testWidgets('is replaced by another, and only then', (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      await tester.tap(_button('replace'));
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsNothing);
      expect(
        tester.widget<EditableText>(_field).focusNode.hasFocus,
        isTrue,
        reason: 'it was pressed to type',
      );
      await _tap(tester, 'save');
      expect(find.text('Enter your code from Real-Debrid.'), findsOneWidget);
      expect(_asks, isEmpty);

      await tester.enterText(_field, _other);
      await _tap(tester, 'save');
      expect(_store.holds(_rd, _code), isTrue, reason: 'not before the check');
      await _answer(tester, _good);
      expect(_store.holds(_rd, _other), isTrue);
      _noCode(tester, 'after another code');
    });

    testWidgets(
      'and was refused by a play: the form asks for another at once',
      (tester) async {
        await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
        final config = await _app.read(debridSettingsProvider.future);
        _app.read(debridKeeperProvider).refused(config.setup);
        await tester.pump();
        await _press(tester);
        expect(_picked(tester), _rd);
        expect(find.text(_wrong), findsOneWidget);
        expect(
          tester.widget<EditableText>(_field).focusNode.hasFocus,
          isTrue,
          reason: 'a new one is what it is for',
        );
        expect(_asks, isEmpty, reason: 'an open form asks nobody by itself');
      },
    );

    for (final (what, press) in [
      ('Disconnect', (WidgetTester tester) => _tap(tester, 'disconnect')),
      (
        'None and Save',
        (WidgetTester tester) async {
          await tester.tap(_chip(_none));
          await tester.pumpAndSettle();
          await _tap(tester, 'save');
        },
      ),
    ]) {
      testWidgets('$what deletes it, after a question', (tester) async {
        await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
        await press(tester);
        await tester.pumpAndSettle();
        expect(find.text('Disconnect Real-Debrid?'), findsOneWidget);
        expect(find.textContaining('The saved code is deleted.'), findsOne);
        await tester.tap(find.widgetWithText(NfButton, 'Cancel').last);
        await tester.pumpAndSettle();
        expect(_store.holds(_rd, _code), isTrue);
        expect(_isOpen(), isTrue);

        await press(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
        await tester.pumpAndSettle();
        expect(_store.holds(_none), isTrue);
        expect(_isOpen(), isFalse);
        expect(_row(tester), 'Not set up');
        expect(_prefs.peek(PrefKeys.debridMark), 'off:cleared');
      });
    }

    testWidgets('and can not be deleted: the form says so', (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.isFull = true;
      await _tap(tester, 'disconnect');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
      await _pumps(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text("The code couldn't be deleted. Is the disk full?"),
        findsOneWidget,
      );
      expect(_buttonOf(tester, 'save').label, 'Save');
    });
  });

  group('A store that does not answer', () {
    testWidgets('is asked again by a button, without a restart', (
      tester,
    ) async {
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.isLocked = true;
      await _press(tester);
      expect(find.text(_unread), findsOneWidget);
      expect(_picked(tester), isNull, reason: 'nobody knows');
      expect(_buttonOf(tester, 'save').onPressed, isNull);
      expect(_button('disconnect'), findsOneWidget);

      await _tap(tester, 'again');
      await tester.pumpAndSettle();
      expect(find.text(_unread), findsOneWidget);
      _store.isLocked = false;
      await _tap(tester, 'again');
      await tester.pumpAndSettle();
      expect(find.text(_unread), findsNothing);
      expect(_picked(tester), _rd);
      expect(find.text(_saved), findsOneWidget);
    });

    testWidgets(
      "is asked again by either also when it is a computer's key ring, "
      'which was left locked before',
      (tester) async {
        await _draw(
          tester,
          kept: (_rd, _code),
          mark: 'on:premium:',
          inKeyRing: true,
        );
        _store
          ..isLocked = true
          ..lockedWith = PlatformException(code: KeyRingStore.lockedCode);
        await _press(tester);
        expect(find.text(_unread), findsOneWidget);
        _store.isLocked = false;
        await _tap(tester, 'again');
        await tester.pumpAndSettle();
        expect(find.text(_unread), findsNothing);
        expect(_picked(tester), _rd);
      },
    );

    testWidgets(
      'and is a key ring that was left locked: opening the form once more asks '
      'it, and so does a name to write',
      (tester) async {
        await _draw(
          tester,
          kept: (_rd, _code),
          mark: 'on:premium:',
          inKeyRing: true,
        );
        _store
          ..isLocked = true
          ..lockedWith = PlatformException(code: KeyRingStore.lockedCode);
        await _press(tester);
        await _tap(tester, 'cancel');
        await tester.pumpAndSettle();
        _store.isLocked = false;
        await _press(tester);
        expect(find.text(_unread), findsNothing);
        expect(_picked(tester), _rd);

        _store.isLocked = true;
        Object? no;
        final other = _app
            .read(secureStoreProvider)
            .read(SecureKeys.traktAccessToken);
        unawaited(other.then((_) {}, onError: (Object error) => no = error));
        await _pumps(tester);
        expect(no, isA<PlatformException>(), reason: 'the app by itself');
        _store.isLocked = false;
        await _tap(tester, 'save');
        await _answer(
          tester,
          const DebridAccount(name: 'renamed', premium: true),
        );
        expect(_store.entries[SecureKeys.debridUsername], 'renamed');
      },
    );

    testWidgets('is asked again as the form opens', (tester) async {
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.isLocked = true;
      await _press(tester);
      expect(find.text(_unread), findsOneWidget);
      await _tap(tester, 'cancel');
      await tester.pumpAndSettle();
      expect(_row(tester), "The saved code can't be read right now");

      _store.isLocked = false;
      await _press(tester);
      expect(find.text(_unread), findsNothing);
      expect(_picked(tester), _rd);
      expect(find.text(_saved), findsOneWidget);
    });

    testWidgets(
      'and an empty field: it says both, and Save finds the code once '
      'the store answers',
      (tester) async {
        const needed =
            "Enter your code from Real-Debrid. A saved one can't be read right "
            'now.';
        await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
        _store.isLocked = true;
        await _press(tester);
        await tester.tap(_chip(_rd));
        await tester.pumpAndSettle();
        await _tap(tester, 'save');
        await tester.pumpAndSettle();
        expect(find.text(needed), findsOneWidget);
        expect(_button('anyway'), findsNothing);
        expect(_asks, isEmpty);

        _store.isLocked = false;
        await _tap(tester, 'save');
        expect(find.text(needed), findsNothing);
        expect(_asks.single.service, _rd);
        expect(_asks.single.code == _code, isTrue, reason: 'the kept one');
        await _answer(tester, _good);
        expect(_isOpen(), isFalse);
        expect(_store.holds(_rd, _code), isTrue);
      },
    );

    testWidgets(
      'at the first play, and no mark: the form gives the code once it '
      'is opened after that',
      (tester) async {
        Future<bool> plays() async {
          final setup = _app.read(debridSettingsProvider.future);
          await tester.pumpAndSettle();
          return (await setup).isConfigured;
        }

        await _draw(tester, kept: (_rd, _code));
        _store.isLocked = true;
        expect(await plays(), isFalse);
        _store.isLocked = false;
        final asked = _store.asked;
        expect(await plays(), isFalse);
        expect(_store.asked, asked, reason: 'a play asks once, without a mark');
        expect(_row(tester), "The protected storage can't be read right now");

        await _press(tester);
        expect(_picked(tester), _rd);
        expect(find.text(_saved), findsOneWidget);
        await _tap(tester, 'cancel');
        await tester.pumpAndSettle();
        expect(_row(tester), 'Real-Debrid · tester');
        expect(await plays(), isTrue);
      },
    );

    testWidgets('and no mark: nobody claims that there is a code, and one can '
        'be entered', (tester) async {
      await _draw(tester);
      _store.isLocked = true;
      await _press(tester);
      expect(
        find.text(
          "The protected storage can't be read right now. A code that is saved "
          "in it doesn't work until it can.",
        ),
        findsOneWidget,
      );
      expect(_button('disconnect'), findsNothing);
      await _save(tester, _rd, _code);
      await _answer(tester, _good);
      expect(_store.holds(_rd, _code), isTrue);
    });

    testWidgets('yet: Save turns, and what was picked meanwhile stays', (
      tester,
    ) async {
      final reads = Completer<void>();
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.reads = reads.future;
      await tester.tap(find.byWidget(_debridRow));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(_picked(tester), isNull);
      expect(_buttonOf(tester, 'save').busy, isTrue);
      await tester.tap(_chip(_ad));
      await tester.pump();
      expect(_buttonOf(tester, 'save').busy, isFalse);
      reads.complete();
      await tester.pumpAndSettle();
      expect(_picked(tester), _ad);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsOneWidget);
    });
  });

  group('Leaving', () {
    for (final (way, preset, leave)
        in <(String, FormFactorPreset, Future<void> Function(WidgetTester))>[
          (
            'Cancel',
            FormFactorPreset.phonePortrait,
            (tester) => _tap(tester, 'cancel'),
          ),
          (
            'Back',
            FormFactorPreset.phonePortrait,
            (tester) async => tester.binding.handlePopRoute(),
          ),
          (
            'a tap outside',
            FormFactorPreset.desktop,
            (tester) => tester.tapAt(const Offset(5, 5)),
          ),
          (
            'Esc',
            FormFactorPreset.desktop,
            (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
          ),
        ]) {
      testWidgets('by $way ends the check, and nothing is written after it', (
        tester,
      ) async {
        await _open(tester, preset: preset);
        await _save(tester, _rd, _code);
        final ask = _asks.single;
        await leave(tester);
        await tester.pumpAndSettle();
        expect(_isOpen(), isFalse);
        expect(ask.scope.isCancelled, isTrue);
        ask.answer.complete(_good);
        await tester.pumpAndSettle();
        expect(_store.holds(_none), isTrue);
        expect(find.text('Real-Debrid is set up.'), findsNothing);
      });

      testWidgets('by $way waits for what is being written, and says that it '
          'is kept', (tester) async {
        await _open(tester, preset: preset);
        final writes = Completer<void>();
        await _save(tester, _rd, _code);
        _store.writes = writes.future;
        _asks.single.answer.complete(_good);
        await _pumps(tester);
        await leave(tester);
        await _pumps(tester);
        expect(_isOpen(), isTrue, reason: 'it can not be stopped half way');
        writes.complete();
        await tester.pumpAndSettle();
        expect(_isOpen(), isFalse);
        expect(_store.holds(_rd, _code), isTrue);
        expect(find.text('Real-Debrid is set up.'), findsOneWidget);
      });
    }

    testWidgets('does not wait for ever', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      final writes = Completer<void>();
      _store.writes = writes.future;
      _asks.single.answer.complete(_good);
      await _pumps(tester);
      await _tap(tester, 'cancel');
      expect(_isOpen(), isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      // It goes on by itself, whole.
      writes.complete();
      await tester.pumpAndSettle();
      expect(_store.holds(_rd, _code), isTrue);
    });

    testWidgets('is not the only end of a check: another text and another '
        'service are too', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      await tester.enterText(_field, _other);
      await _pumps(tester);
      expect(_asks.last.scope.isCancelled, isTrue);
      expect(_buttonOf(tester, 'save').busy, isFalse);

      await _tap(tester, 'save');
      expect(_asks, hasLength(2));
      await tester.tap(_chip(_ad));
      await _pumps(tester);
      expect(_asks.last.scope.isCancelled, isTrue);
      expect(_store.holds(_none), isTrue);
      expect(_isOpen(), isTrue);
    });
  });

  group('A new code, while nobody knows what is kept,', () {
    testWidgets('is what Save and "Save anyway" keep, though the store answers '
        'by then', (tester) async {
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.isLocked = true;
      await _press(tester);
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      await tester.enterText(_field, _other);
      await tester.pump();
      _store.isLocked = false;
      await _tap(tester, 'save');
      expect(_asks.single.code == _other, isTrue, reason: 'the new one');
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      expect(_field, findsOneWidget);

      await _tap(tester, 'save');
      expect(_asks.last.code == _other, isTrue, reason: 'Retry too');
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      await _tap(tester, 'anyway');
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      expect(_store.holds(_rd, _other), isTrue);
    });

    testWidgets('stays in its field when the answer comes', (tester) async {
      final reads = Completer<void>();
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:');
      _store.reads = reads.future;
      await tester.tap(find.byWidget(_debridRow));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(_chip(_ad));
      await tester.pump();
      await tester.enterText(_field, _other);
      await tester.pump();
      // Typed first, and picked then.
      await tester.tap(_chip(_rd));
      await tester.pump();
      reads.complete();
      await tester.pumpAndSettle();
      expect(_field, findsOneWidget);
      expect(find.text(_saved), findsNothing);
      await _tap(tester, 'save');
      expect(_asks.single.service, _rd);
      expect(_asks.single.code == _other, isTrue, reason: 'the new one');
      await _answer(tester, _good);
      expect(_store.holds(_rd, _other), isTrue);
    });

    testWidgets('arrives from the keyboard of a TV', (tester) async {
      final reads = Completer<void>();
      await _draw(
        tester,
        kept: (_rd, _code),
        mark: 'on:premium:',
        preset: FormFactorPreset.tv,
      );
      _store.reads = reads.future;
      await press(tester, 'DO');
      await tester.pump(const Duration(seconds: 1));
      await press(tester, 'ROD');
      expectFocus('form.code');
      await press(tester, 'O');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(EditableText).last, _other);
      await tester.pump();
      _noCode(tester, 'in the entry of a TV');
      reads.complete();
      await _enterOnTv(tester, _other);
      expect(_asks.single.code == _other, isTrue, reason: 'the new one');
      expectFocus('form.code');
    });
  });

  testWidgets('Replace begins empty, whatever was typed for the other '
      'service', (tester) async {
    await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
    await tester.tap(_chip(_ad));
    await tester.pumpAndSettle();
    await tester.enterText(_field, _other);
    await tester.pump();
    await tester.tap(_chip(_rd));
    await tester.pumpAndSettle();
    await _tap(tester, 'replace');
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(_field).controller.text.isEmpty,
      isTrue,
      reason: 'the field',
    );
    await _tap(tester, 'save');
    expect(find.text('Enter your code from Real-Debrid.'), findsOneWidget);
    expect(_asks, isEmpty);
  });

  testWidgets('A new code for the kept service is still meant after a look at '
      'the other one', (tester) async {
    await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
    await _tap(tester, 'replace');
    await tester.pumpAndSettle();
    await tester.enterText(_field, _other);
    await tester.pump();
    for (final service in [_ad, _rd]) {
      await tester.tap(_chip(service));
      await tester.pumpAndSettle();
      expect(_field, findsOneWidget, reason: service.label);
    }
    expect(find.text(_saved), findsNothing);
    await _tap(tester, 'save');
    expect(_asks.single.service, _rd);
    expect(_asks.single.code == _other, isTrue, reason: 'the new code');
    await _answer(tester, _good);
    expect(_store.holds(_rd, _other), isTrue);
    expect(find.text('Real-Debrid is set up.'), findsOneWidget);
  });

  testWidgets(
    "A code typed for the other service isn't meant for the kept one",
    (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      await tester.tap(_chip(_ad));
      await tester.pumpAndSettle();
      await tester.enterText(_field, _other);
      await tester.pump();
      await tester.tap(_chip(_rd));
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsOneWidget);
      expect(_field, findsNothing);
      await _tap(tester, 'save');
      expect(_asks.single.service, _rd);
      expect(_asks.single.code == _code, isTrue, reason: 'the kept code');
    },
  );

  group('While it is being written', () {
    /// Presses Disconnect, confirms it, and holds the store at the delete.
    Future<Completer<void>> deletes(WidgetTester tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      final writes = Completer<void>();
      _store.writes = writes.future;
      await _tap(tester, 'disconnect');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      return writes;
    }

    testWidgets('Disconnect again asks nothing more', (tester) async {
      final writes = await deletes(tester);
      await _tap(tester, 'disconnect');
      writes.complete();
      await tester.pumpAndSettle();
      expect(_store.holds(_none), isTrue);
      expect(find.text('Disconnect Debrid?'), findsNothing);
      expect(_isOpen(), isFalse);
    });

    testWidgets('a delete that fails keeps the form open for whoever leaves, '
        'and is said', (tester) async {
      final writes = await deletes(tester);
      _store.isFull = true;
      await _tap(tester, 'cancel');
      writes.complete();
      await _pumps(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text("The code couldn't be deleted. Is the disk full?"),
        findsOneWidget,
      );
      expect(_store.holds(_rd, _code), isTrue);
      // The next press leaves.
      await _tap(tester, 'cancel');
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
    });

    testWidgets('Disconnect waits, asks then, and deletes', (tester) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      await _tap(tester, 'replace');
      await tester.pumpAndSettle();
      await tester.enterText(_field, _other);
      await _tap(tester, 'save');
      final writes = Completer<void>();
      _store.writes = writes.future;
      _asks.single.answer.complete(_good);
      await _pumps(tester);
      await _tap(tester, 'disconnect');
      expect(find.text('Disconnect Real-Debrid?'), findsNothing);

      writes.complete();
      await tester.pumpAndSettle();
      expect(find.text('Disconnect Real-Debrid?'), findsOneWidget);
      expect(_isOpen(), isTrue);
      expect(_store.holds(_rd, _other), isTrue);
      await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      expect(_store.holds(_none), isTrue);
    });

    testWidgets('and the text is changed: leaving waits all the same, and it '
        'is said that it is kept', (tester) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      final writes = Completer<void>();
      _store.writes = writes.future;
      _asks.single.answer.complete(_good);
      await _pumps(tester);
      await tester.enterText(_field, _other);
      await _pumps(tester);
      expect(_buttonOf(tester, 'save').busy, isTrue);
      await _tap(tester, 'cancel');
      expect(_isOpen(), isTrue);
      writes.complete();
      await tester.pumpAndSettle();
      expect(_isOpen(), isFalse);
      expect(_store.holds(_rd, _code), isTrue);
      expect(find.text('Real-Debrid is set up.'), findsOneWidget);
    });

    testWidgets('and another service is picked: a write that fails is said', (
      tester,
    ) async {
      await _open(tester);
      await _save(tester, _rd, _code);
      final writes = Completer<void>();
      _store
        ..writes = writes.future
        ..isFull = true;
      _asks.single.answer.complete(_good);
      await _pumps(tester);
      await tester.tap(_chip(_ad));
      await _pumps(tester);
      writes.complete();
      await _pumps(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(_picked(tester), _ad);
      expect(
        find.text("The code couldn't be saved. Is the disk full?"),
        findsOneWidget,
      );
      expect(_buttonOf(tester, 'save').label, 'Save');
      expect(_button('anyway'), findsNothing);
    });

    testWidgets('and another service is picked: a delete that fails is said', (
      tester,
    ) async {
      await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
      final writes = Completer<void>();
      _store
        ..writes = writes.future
        ..isFull = true;
      await _tap(tester, 'disconnect');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(_chip(_ad));
      await _pumps(tester);
      expect(_picked(tester), _ad);
      writes.complete();
      await _pumps(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text("The code couldn't be deleted. Is the disk full?"),
        findsOneWidget,
      );
      expect(_store.holds(_rd, _code), isTrue);
    });
  });

  testWidgets('Disconnect ends a check, which closes no form under its '
      'question', (tester) async {
    await _open(tester, kept: (_rd, _code), mark: 'on:premium:');
    await _tap(tester, 'save');
    await _tap(tester, 'disconnect');
    await tester.pumpAndSettle();
    expect(_asks.single.scope.isCancelled, isTrue);
    expect(find.text('Disconnect Real-Debrid?'), findsOneWidget);
    _asks.single.answer.complete(_good);
    await tester.pumpAndSettle();
    expect(find.text('Disconnect Real-Debrid?'), findsOneWidget);
    expect(_isOpen(), isTrue);
    await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
    await tester.pumpAndSettle();
    expect(_store.holds(_none), isTrue);
  });

  testWidgets('None and Save asks and deletes also when nobody knows whether '
      'there is a code', (tester) async {
    await _draw(tester, kept: (_rd, _code));
    _store
      ..isLocked = true
      ..isFull = true;
    await _press(tester);
    await tester.tap(_chip(_none));
    await tester.pumpAndSettle();
    await _tap(tester, 'save');
    await tester.pumpAndSettle();
    expect(find.text('Disconnect Debrid?'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
    await tester.pumpAndSettle();
    expect(
      find.text("The code couldn't be deleted. Is the disk full?"),
      findsOneWidget,
    );

    _store.isFull = false;
    await _tap(tester, 'save');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfButton, 'Disconnect').last);
    await tester.pumpAndSettle();
    expect(_isOpen(), isFalse);
    expect(_store.holds(_none), isTrue);
  });

  group('With a remote', () {
    const tv = FormFactorPreset.tv;

    testWidgets('the focus goes to the service once Retry has worked', (
      tester,
    ) async {
      await _draw(tester, kept: (_rd, _code), mark: 'on:premium:', preset: tv);
      _store.isLocked = true;
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      await press(tester, 'U');
      expectFocus('form.again');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('form.again');
      _store.isLocked = false;
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text(_saved), findsOneWidget);
      expectFocus('form.service.realDebrid');
    });

    testWidgets('whoever has moved on keeps the focus when the answer comes', (
      tester,
    ) async {
      await _draw(tester, preset: tv);
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      await press(tester, 'RODO');
      await _enterOnTv(tester, _code);
      expect(_asks, hasLength(1));
      await press(tester, 'D');
      await _walkTo(tester, 'cancel');
      await _answer(tester, const DebridRefusal(DebridFault.refused));
      expect(find.text(_wrong), findsOneWidget);
      expectFocus('form.cancel');
    });

    testWidgets('a code is entered and saved', (tester) async {
      await _draw(tester, preset: tv);
      await press(tester, 'D');
      expectFocus('page.debrid');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('form.service.none');
      await press(tester, 'RO');
      expectFocus('form.service.realDebrid');
      expect(_picked(tester), _rd);
      await press(tester, 'D');
      expectFocus('form.code');
      await press(tester, 'R');
      expectFocus('form.code.reveal');
      await press(tester, 'L');
      expectFocus('form.code');
      await press(tester, 'O');
      // The system keyboard's own field.
      await _enterOnTv(tester, _code);
      expect(_asks, hasLength(1), reason: 'confirming it saves');
      await _answer(tester, const DebridRefusal(DebridFault.noAnswer));
      expectFocus('form.code');
      _noCode(tester, 'on a TV');

      await press(tester, 'D');
      await tester.pumpAndSettle();
      await _walkTo(tester, 'anyway');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_store.holds(_rd, _code), isTrue);
      expectFocus('page.debrid');
    });

    testWidgets('a kept code is found at its service, replaced, and a clear no '
        'leads back to the field', (tester) async {
      await _draw(tester, kept: (_ad, _code), mark: 'on:premium:', preset: tv);
      await _app.read(debridSettingsProvider.future);
      await tester.pump();
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expectFocus('form.service.allDebrid');
      await press(tester, 'D');
      expectFocus('form.replace');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('form.code');
      await press(tester, 'O');
      await _enterOnTv(tester, _other);
      expect(_asks, hasLength(1));
      expect(_asks.single.code == _other, isTrue, reason: 'the new one');
      await _answer(tester, const DebridRefusal(DebridFault.refused));
      expectFocus('form.code');
      await press(tester, 'U');
      expectFocus('form.service.allDebrid');
    });

    testWidgets('the question begins on Cancel, and gives the focus back', (
      tester,
    ) async {
      await _draw(tester, kept: (_ad, _code), mark: 'on:premium:', preset: tv);
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      await press(tester, 'DD');
      await _walkTo(tester, 'disconnect');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('Disconnect AllDebrid?'), findsOneWidget);
      // Whoever only goes on pressing keeps the code.
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_store.holds(_ad, _code), isTrue);
      expectFocus('form.disconnect');
    });
  });

  testWidgets('a screen reader hears what each part is, and what came of a '
      'press', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    for (final service in DebridProvider.values) {
      expect(
        tester.getSemantics(_chip(service)),
        isSemantics(
          label: service.label,
          isButton: true,
          isSelected: service == _none,
        ),
      );
    }
    await _save(tester, _rd, _code);
    expect(
      tester.getSemantics(_field),
      isSemantics(label: 'Code', isTextField: true, isObscured: true),
    );
    await _answer(tester, const DebridRefusal(DebridFault.offline));
    expect(
      tester.getSemantics(find.text('You seem to be offline.')),
      isSemantics(label: 'You seem to be offline.', isLiveRegion: true),
    );
    _noCode(tester, 'with a reader');
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  group('It fits', () {
    for (final (preset, size, scale) in [
      (FormFactorPreset.phonePortrait, const Size(320, 568), 2.0),
      (FormFactorPreset.phoneLandscape, null, 2.0),
      (FormFactorPreset.tabletPortrait, null, 1.0),
      (FormFactorPreset.desktop, null, 1.0),
      (FormFactorPreset.desktopNarrow, null, 2.0),
      (FormFactorPreset.tv, null, 1.0),
      (FormFactorPreset.tv, null, 2.0),
    ]) {
      for (final language in ['en', 'hi', 'kn', 'ar']) {
        testWidgets('${preset.name}, ${size?.width ?? 'its'} wide, text x '
            '$scale, $language', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _draw(
            tester,
            kept: (_rd, _code),
            mark: 'on:free:',
            preset: preset,
            locale: Locale(language),
          );
          if (size != null) {
            tester.view.physicalSize = size * tester.view.devicePixelRatio;
            await tester.pumpAndSettle();
          }
          await _press(tester);
          expect(tester.takeException(), isNull, reason: 'a kept code');
          final rtl = language == 'ar';
          final none = tester.getCenter(_chip(_none));
          final next = tester.getCenter(_chip(_rd));
          if (none.dy == next.dy) {
            expect(none.dx > next.dx, rtl, reason: 'where reading starts');
          }

          await tester.ensureVisible(_chip(_ad));
          await tester.tap(_chip(_ad));
          await tester.pumpAndSettle();
          if (preset.isTv) {
            await tester.tap(_field);
            await _enterOnTv(tester, _other);
          } else {
            await tester.enterText(_field, _other);
            // The field comes into sight by itself first.
            await tester.pumpAndSettle();
            await _tap(tester, 'save');
          }
          await _answer(tester, const DebridRefusal(DebridFault.blocked));
          expect(tester.takeException(), isNull, reason: 'with a reason');
          expect(
            tester.widget<EditableText>(_field).textDirection ??
                (rtl ? TextDirection.rtl : TextDirection.ltr),
            TextDirection.ltr,
            reason: 'a code is read from left to right',
          );
          // What was said is in sight.
          final window =
              Offset.zero &
              tester.view.physicalSize / tester.view.devicePixelRatio;
          final note = tester.getRect(find.textContaining('VPN'));
          expect(note.top, greaterThanOrEqualTo(window.top));
          expect(note.top, lessThan(window.bottom));

          await _tap(tester, 'save');
          await _answer(tester, const DebridRefusal(DebridFault.refused));
          expect(tester.takeException(), isNull, reason: 'with a clear no');
          await _tap(tester, 'disconnect');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'the question');
        });
      }
    }
  });
}

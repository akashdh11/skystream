// A page of Settings (plan 6A, Task 6A-4): what each kind of row does, the
// picker of a choice, what a change builds again, what is said when a value
// can't be kept (R11), what a TV shows in place of a header (§4), where the
// focus goes as rows come and go, and what a screen reader hears. The rows of
// General are the app's own. The page's place in the app, with Back, its scroll
// and a new language, is test/app/router/settings_routes_test.dart's.
import 'dart:async' show Completer;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        NfDialogSurface,
        NfIcons,
        NfInfoNote,
        NfPageHeader,
        NfPopoverSurface,
        NfRow,
        NfRowEnd,
        NfToastHost,
        NfTvPanelSurface;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_data/sky_data.dart'
    show HistoryEntry, HistoryStore, PrefKey, PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, focusedStopId, press;
import 'package:skystream/app/bootstrap/default_home_from_prefs.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/builds.dart';
import '../../support/settings_fakes.dart';

final _l10n = AppLocalizationsEn();

/// Something that rows and options are shown by, off at first.
final class _Flag extends Notifier<bool> {
  @override
  bool build() => false;

  void turn({required bool on}) => state = on;
}

final _flag = NotifierProvider<_Flag, bool>(_Flag.new);

bool _whenFlagged(SettingsScope scope) => scope.watch(_flag);

const _autoplay = PrefValue(PrefKey('autoplay', true));
const _speed = PrefValue(PrefKey('speed', 1));

SwitchRow _switch(String id, {SettingsCondition? shownWhen}) => SwitchRow(
  id: id,
  icon: NfIcons.settings,
  title: (_) => 'Autoplay',
  value: _autoplay,
  shownWhen: shownWhen,
);

/// A choice of a few: 1, 2 while the flag is on, and 3.
final _speedRow = ChoiceRow<int>(
  id: 'player.speed',
  icon: NfIcons.settings,
  title: (_) => 'Speed',
  value: _speed,
  options: [
    SettingsOption(1, (_) => 'Normal', line: (_, _) => 'As it was made'),
    SettingsOption(2, (_) => 'Double', shownWhen: _whenFlagged),
    SettingsOption(3, (_) => 'Triple'),
  ],
);

final _general = SettingsTree([
  [
    fakeSection('general', [
      languageRow,
      defaultHomeScreenRow,
      recordWatchHistoryRow,
    ]),
  ],
]);

SettingsTree _treeOf(List<SettingsRow> rows) => SettingsTree([
  [fakeSection('player', rows)],
]);

class _DiskFull implements Exception {}

/// A store in memory that keeps nothing: each write fails after a moment, as a
/// device's does.
final class _FullDisk extends InMemorySharedPreferencesAsync {
  _FullDisk() : super.empty();

  Future<bool> _fail() =>
      Future.delayed(const Duration(milliseconds: 40), () => throw _DiskFull());

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => _fail();

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) => _fail();
}

/// A history with one title in it, played halfway.
final class _History extends Fake implements HistoryStore {
  @override
  Stream<List<HistoryEntry>> watchRecent({int limit = 20}) => Stream.value([
    const HistoryEntry(
      titleUrl: 'https://alpha.test/title',
      title: 'Halfway',
      posterUrl: '',
      contentType: 'movie',
      provider: 'dev.test.alpha',
      positionMs: 1800000,
      durationMs: 3600000,
      updatedAtMs: 1,
    ),
  ]);
}

/// The page that [tree] has at [place], over [prefs], as the app shows it: on a
/// TV beside the list, with the focus on it, as when another part of the app
/// opens it. Gives the places that are opened from it, in order.
Future<List<String>> _pump(
  WidgetTester tester,
  SettingsTree tree,
  String place, {
  Preferences? prefs,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  List<Override> overrides = const [],
}) async {
  final opened = <String>[];
  final stored = prefs ?? await testPreferences();
  final at = SettingsPlace.tryParse(place)!;
  final note = SettingsNote()..leave(at);
  addTearDown(note.dispose);
  void open(SettingsPlace to) => opened.add('$to');
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: preset == FormFactorPreset.tv
          ? SettingsScreen(
              tree: tree,
              open: at,
              twoPanes: true,
              onGo: open,
              note: note,
            )
          : SettingsPlacePage(tree: tree, place: at, onGo: open),
    ),
    preset: preset,
    locale: locale,
    overrides: [preferencesProvider.overrideWithValue(stored), ...overrides],
  );
  await tester.pumpAndSettle();
  return opened;
}

ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(NfToastHost)),
  listen: false,
);

Future<void> _turn(WidgetTester tester, {required bool on}) async {
  _container(tester).read(_flag.notifier).turn(on: on);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(NfRow, title));
  await tester.pumpAndSettle();
}

/// Taps the option called [label] in the picker that is open.
Future<void> _pick(WidgetTester tester, String label) async {
  final picker = find.byWidgetPredicate(
    (widget) => widget is FocusGroup && widget.id == 'picker',
    description: 'the picker',
  );
  final option = find.descendant(of: picker, matching: find.text(label));
  await tester.scrollUntilVisible(
    option,
    200,
    scrollable: find.descendant(of: picker, matching: find.byType(Scrollable)),
  );
  await tester.tap(option);
  await tester.pumpAndSettle();
}

/// The row called [title], as it is now.
NfRow _row(WidgetTester tester, String title) =>
    tester.widget(find.widgetWithText(NfRow, title));

/// What the page says, top to bottom: on a TV without the list beside it.
List<String> _texts(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byType(
        find.byType(SettingsPlacePage).evaluate().isEmpty
            ? SettingsPageView
            : SettingsPlacePage,
      ),
      matching: find.byType(Text),
    ),
  ))
    text.data ?? text.textSpan!.toPlainText(),
];

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("General's rows change what the app does: its language, where it "
      'starts and what it remembers', (tester) async {
    final prefs = await testPreferences({'language': 'en'});
    await _pump(
      tester,
      _general,
      'general',
      prefs: prefs,
      overrides: [
        dataReadyProvider.overrideWith((ref) => Future<void>.value()),
        historyStoreProvider.overrideWithValue(_History()),
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(const SearchableProviders([])),
        ),
      ],
    );
    final container = _container(tester);
    final language = container.listen(appLocaleProvider, (_, _) {});
    final start = container.listen(defaultHomeFromPrefsProvider, (_, _) {});
    final watching = container.listen(continueWatchingProvider, (_, _) {});
    await tester.pumpAndSettle();
    expect(language.read(), const Locale('en'));
    expect(start.read(), AppDestination.home);
    expect(watching.read().value, hasLength(1));

    await _tap(tester, 'Language');
    await _pick(tester, 'हिन्दी');
    expect(language.read(), const Locale('hi'));
    expect(_row(tester, 'Language').line, 'हिन्दी');

    await _tap(tester, _l10n.defaultHomeScreen);
    await _pick(tester, 'Explore');
    expect(start.read(), AppDestination.explore);
    expect(_row(tester, _l10n.defaultHomeScreen).line, 'Explore');

    await _tap(tester, _l10n.recordWatchHistory);
    expect(watching.read().value, isEmpty);
    expect(_row(tester, _l10n.recordWatchHistory).value, isFalse);
    expect(_row(tester, _l10n.recordWatchHistory).line, 'Disabled');
    await _tap(tester, _l10n.recordWatchHistory);
    expect(watching.read().value, hasLength(1));
    expect(_row(tester, _l10n.recordWatchHistory).value, isTrue);

    watching.close();
    await tester.pumpAndSettle();
  });

  group('a change builds', () {
    testWidgets('the row that shows it and no other, whoever makes it', (
      tester,
    ) async {
      final prefs = await testPreferences();
      await _pump(tester, _general, 'general', prefs: prefs);
      List<String> rows(List<Widget> built) => [
        for (final row in built.whereType<NfRow>()) row.title,
      ];

      // From elsewhere, such as an import: the row says so at once.
      var built = await builtBy(
        tester,
        () => prefs.set(PrefKeys.watchHistoryEnabled, false),
      );
      expect(_row(tester, _l10n.recordWatchHistory).value, isFalse);
      expect(rows(built), [_l10n.recordWatchHistory]);
      expect(built.whereType<SettingsPageView>(), isEmpty);

      built = await builtBy(
        tester,
        () => prefs.set(PrefKeys.defaultHomeScreen, '/library'),
      );
      expect(_row(tester, _l10n.defaultHomeScreen).line, 'Library');
      expect(rows(built), [_l10n.defaultHomeScreen]);
      expect(built.whereType<SettingsPageView>(), isEmpty);

      // From the row itself.
      built = await builtBy(
        tester,
        () => _tap(tester, _l10n.recordWatchHistory),
      );
      expect(_row(tester, _l10n.recordWatchHistory).value, isTrue);
      expect(rows(built).toSet(), {_l10n.recordWatchHistory});
    });

    testWidgets("the page's rows when one comes or goes, and nothing above "
        'them', (tester) async {
      await _pump(
        tester,
        _treeOf([
          _switch('player.a'),
          _switch('player.b', shownWhen: _whenFlagged),
        ]),
        'player',
      );
      expect(find.byType(NfRow), findsOneWidget);
      final built = await builtBy(tester, () => _turn(tester, on: true));
      expect(find.byType(NfRow), findsNWidgets(2));
      expect(built.whereType<SettingsPageView>(), hasLength(1));
      expect(built.whereType<SettingsPlacePage>(), isEmpty);
      expect(built.whereType<NfPageHeader>(), isEmpty);
    });
  });

  testWidgets('of a long page the rows near the screen are built and no more', (
    tester,
  ) async {
    await _pump(tester, _treeOf(fakeRows('player', 80)), 'player');
    final built = find.byType(NfRow, skipOffstage: false);
    expect(built.evaluate().length, inInclusiveRange(10, 25));
    await tester.drag(find.byType(ListView), const Offset(0, -20000));
    await tester.pumpAndSettle();
    expect(find.text('player row 79'), findsOneWidget);
    expect(built.evaluate().length, inInclusiveRange(10, 25));
  });

  group('a value that can not be kept', () {
    testWidgets('is shown, and one toast for one press says how long it '
        'holds', (tester) async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      await _pump(tester, _general, 'general', prefs: await Preferences.open());
      const said = "Couldn't save this. It stays until you close the app.";
      expect(find.text(said), findsNothing);
      await _tap(tester, _l10n.recordWatchHistory);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(said), findsOneWidget);
      expect(_row(tester, _l10n.recordWatchHistory).value, isFalse);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text(said), findsNothing);
    });

    testWidgets('and the toast is in the language that was just picked', (
      tester,
    ) async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final prefs = await Preferences.open();
      // The page under the app's language, which it follows as the app does.
      final locale = ValueNotifier(const Locale('en'));
      addTearDown(locale.dispose);
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: ValueListenableBuilder<Locale>(
            valueListenable: locale,
            builder: (context, shown, page) => Localizations.override(
              context: context,
              locale: shown,
              child: page,
            ),
            child: SettingsPlacePage(
              tree: _general,
              place: SettingsPlace.tryParse('general')!,
              onGo: (_) {},
            ),
          ),
        ),
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      _container(tester)
          .listen(appLocaleProvider, (_, now) => locale.value = now);
      final hindi = lookupAppLocalizations(const Locale('hi'));
      await _tap(tester, 'Language');
      await _pick(tester, hindi.languageName);
      expect(find.text(hindi.language), findsOneWidget);
      expect(find.text(hindi.settingsNotSaved), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('the picker of a choice', () {
    testWidgets('has the title, the options that are shown and the one that is '
        'chosen, and a pick is saved and shown', (tester) async {
      final prefs = await testPreferences({'speed': 3});
      await _pump(tester, _treeOf([_speedRow]), 'player', prefs: prefs);
      expect(_row(tester, 'Speed').line, 'Triple');
      await _tap(tester, 'Speed');
      final options = find.byWidgetPredicate(
        (widget) => widget is FocusStop && widget.id.startsWith('picker.'),
      );
      expect(options, findsNWidgets(2));
      Finder on(int option, Finder what) =>
          find.descendant(of: options.at(option), matching: what);
      expect(on(0, find.text('Normal')), findsOneWidget);
      expect(on(0, find.text('As it was made')), findsOneWidget);
      expect(on(1, find.text('Triple')), findsOneWidget);
      expect(find.byIcon(NfIcons.check), findsOneWidget);
      expect(on(1, find.byIcon(NfIcons.check)), findsOneWidget);
      expect(find.text('Speed'), findsNWidgets(2));

      await _pick(tester, 'Normal');
      expect(options, findsNothing);
      expect(prefs.peekRaw('speed'), 1);
      expect(_row(tester, 'Speed').line, 'Normal');
    });

    testWidgets('opens under the row, from where its text starts, and mirrored '
        'right to left', (tester) async {
      for (final preset in [
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        for (final locale in [const Locale('en'), const Locale('ar')]) {
          await _pump(
            tester,
            _treeOf([_switch('player.a'), _speedRow]),
            'player',
            preset: preset,
            locale: locale,
          );
          final title = tester.getRect(find.text('Speed'));
          final row = tester.getRect(find.widgetWithText(NfRow, 'Speed'));
          await _tap(tester, 'Speed');
          final popover = tester.getRect(find.byType(NfPopoverSurface));
          expect(popover.top, row.bottom, reason: preset.name);
          locale.languageCode == 'en'
              ? expect(popover.left, title.left, reason: preset.name)
              : expect(popover.right, title.right, reason: preset.name);
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets(
      'tints its row while it is open, and gives the focus back to it',
      (tester) async {
        final prefs = await testPreferences();
        await _pump(
          tester,
          _treeOf([_switch('player.a'), _speedRow]),
          'player',
          prefs: prefs,
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('settings-player.speed');
        for (final (close, line) in [
          ('B', 'Normal'),
          ('O', 'Normal'),
          ('DO', 'Triple'),
        ]) {
          expect(_row(tester, 'Speed').open, isFalse);
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(find.byType(NfTvPanelSurface), findsOneWidget);
          expect(_row(tester, 'Speed').open, isTrue);
          expect(focusedStopId(), startsWith('picker.'));
          await press(tester, close);
          await tester.pumpAndSettle();
          expect(find.byType(NfTvPanelSurface), findsNothing);
          expect(_row(tester, 'Speed').open, isFalse);
          expectFocus('settings-player.speed');
          expect(_row(tester, 'Speed').line, line);
          // Leaving it saves nothing.
          if (close == 'B') expect(prefs.peekRaw('speed'), isNull);
        }
      },
    );

    testWidgets('gives the pick to the options it showed, also when they have '
        'changed since', (tester) async {
      final prefs = await testPreferences();
      await _pump(tester, _treeOf([_speedRow]), 'player', prefs: prefs);
      await _turn(tester, on: true);
      await _tap(tester, 'Speed');
      expect(find.text('Double'), findsOneWidget);
      await _turn(tester, on: false);
      await _pick(tester, 'Triple');
      expect(prefs.peekRaw('speed'), 3);
    });

    testWidgets('of many options is a dialog, where the page still says what '
        'is chosen', (tester) async {
      await _pump(
        tester,
        _general,
        'general',
        prefs: await testPreferences({'language': 'kn'}),
        preset: FormFactorPreset.tabletPortrait,
      );
      await _tap(tester, 'Language');
      expect(find.byType(NfDialogSurface), findsOneWidget);
      expect(_row(tester, 'Language').line, 'ಕನ್ನಡ');
      expect(_row(tester, 'Language').open, isTrue);
    });
  });

  testWidgets('a page row opens its page, and an action does its own thing, '
      'once until it is done', (tester) async {
    var pressed = 0;
    var work = Completer<void>();
    BuildContext? given;
    final opened = await _pump(
      tester,
      SettingsTree([
        [
          fakeSection('app', [
            fakePageRow('app', fakePage('storage', fakeRows('app', 1))),
            ActionRow(
              id: 'app.clear',
              icon: NfIcons.settings,
              title: (_) => 'Clear',
              tone: SettingsTone.danger,
              onPressed: (context, ref) {
                pressed++;
                given = context;
                // It is given the row's own ref.
                expect(ref.read(_flag), isFalse);
                return work.future;
              },
            ),
            ActionRow(
              id: 'app.website',
              icon: NfIcons.settings,
              title: (_) => 'Website',
              external: true,
              onPressed: (_, _) async {},
            ),
            ActionRow(
              id: 'app.card',
              icon: NfIcons.settings,
              title: (_) => 'Card',
              opens: true,
              onPressed: (_, _) async {},
            ),
            FactRow(
              id: 'app.version',
              icon: NfIcons.settings,
              title: (_) => 'Version',
              value: (_, _) => '3.0.0',
            ),
          ]),
        ],
      ]),
      'app',
    );
    expect(_row(tester, 'storage').end, NfRowEnd.chevron);
    expect(_row(tester, 'Clear').end, NfRowEnd.none);
    expect(_row(tester, 'Clear').danger, isTrue);
    expect(_row(tester, 'Website').end, NfRowEnd.external);
    expect(_row(tester, 'Website').danger, isFalse);
    expect(_row(tester, 'Card').end, NfRowEnd.chevron);
    expect(_row(tester, 'Version').line, '3.0.0');

    await _tap(tester, 'storage');
    expect(opened, ['app/storage']);

    final clear = find.widgetWithText(NfRow, 'Clear');
    await tester.tap(clear);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_row(tester, 'Clear').end, NfRowEnd.none, reason: 'no flash');
    await tester.tap(clear);
    await tester.pump(const Duration(milliseconds: 200));
    expect(pressed, 1);
    expect(_row(tester, 'Clear').end, NfRowEnd.busy);
    expect(given!.mounted, isTrue);
    work.complete();
    await tester.pumpAndSettle();
    expect(_row(tester, 'Clear').end, NfRowEnd.none);
    work = Completer<void>()..complete();
    await _tap(tester, 'Clear');
    expect(pressed, 2);

    // A fact is no stop.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is FocusStop && widget.id.endsWith('version'),
      ),
      findsNothing,
    );
  });

  group('the page is called', () {
    final tree = SettingsTree([
      [
        fakeSection('app', [
          _switch('app.a'),
          fakePageRow('app', fakePage('storage', [_switch('app.b')])),
          fakePageRow(
            'app',
            SettingsPageSpec(
              id: 'developer',
              title: (_) => 'developer',
              groups: [
                SettingsGroup(
                  id: 'first',
                  title: (_) => 'Player',
                  rows: [
                    _switch('app.c'),
                    fakePageRow('app', fakePage('logs', [_switch('app.d')])),
                  ],
                ),
                SettingsGroup(id: 'second', rows: [_switch('app.e')]),
              ],
            ),
          ),
        ]),
        SettingsSection(
          id: 'skystream',
          title: (_) => 'skystream',
          line: (_, _) => '',
          icon: NfIcons.settings,
          page: SettingsPageSpec.body(
            id: 'skystream',
            title: (_) => 'skystream',
            body: (_) => const Align(child: TestStop('own-stop')),
          ),
        ),
      ],
    ]);

    testWidgets('by its header, with Back', (tester) async {
      for (final (place, texts) in [
        ('app', ['app', 'Autoplay', 'Enabled', 'storage', 'about storage']),
        ('app/storage', ['storage', 'Autoplay']),
        ('app/developer', ['developer', 'Player', 'Autoplay']),
        ('skystream', ['skystream']),
      ]) {
        await _pump(tester, tree, place);
        expect(_texts(tester).take(texts.length), texts, reason: place);
        expect(find.byType(NfPageHeader), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is FocusStop &&
                widget.id == 'settings-${place.replaceAll('/', '-')}.back',
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets("on a TV by its first caption, and by the way to it when it "
        'was opened from another', (tester) async {
      for (final (place, first, texts) in [
        ('app', 'settings-app.a', ['app', 'Autoplay']),
        (
          'app/storage',
          'settings-app-storage.b',
          ['app › storage', 'Autoplay'],
        ),
        (
          'app/developer',
          'settings-app-developer.c',
          ['app › developer', 'Player', 'Autoplay'],
        ),
        (
          'app/developer/logs',
          'settings-app-developer-logs.d',
          ['app › developer › logs', 'Autoplay'],
        ),
        ('skystream', 'own-stop', ['skystream']),
      ]) {
        await _pump(tester, tree, place, preset: FormFactorPreset.tv);
        expect(_texts(tester).take(texts.length), texts, reason: place);
        // The header there is is the list's.
        expect(
          find.descendant(
            of: find.byType(SettingsPageView),
            matching: find.byType(NfPageHeader),
          ),
          findsNothing,
        );
        expectFocus(first);
      }
    });

    // Beside the list the page is named as one goes to it (settings_panes_test).
    testWidgets('for a screen reader too, with its captions as headings', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await _pump(tester, tree, 'app/developer');
        expect(
          tester.getSemantics(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  (widget.properties.namesRoute ?? false),
            ),
          ),
          isSemantics(label: 'developer', namesRoute: true, scopesRoute: true),
        );
        for (final (preset, texts) in [
          (FormFactorPreset.phonePortrait, ['Player']),
          (FormFactorPreset.tv, ['app › developer', 'Player']),
        ]) {
          await _pump(tester, tree, 'app/developer', preset: preset);
          for (final text in texts) {
            expect(
              tester.getSemantics(find.text(text)),
              isSemantics(label: text, isHeader: true),
              reason: preset.name,
            );
          }
        }
      } finally {
        semantics.dispose();
      }
    });
  });

  testWidgets('what a person should know about all of the page stands over its '
      'rows, for as long as it is so', (tester) async {
    final tree = SettingsTree([
      [
        SettingsSection(
          id: 'player',
          title: (_) => 'player',
          line: (_, _) => '',
          icon: NfIcons.settings,
          page: SettingsPageSpec(
            id: 'player',
            title: (_) => 'player',
            notice: (_, scope) =>
                _whenFlagged(scope) ? 'Others can read this' : null,
            groups: [
              SettingsGroup(
                id: 'default',
                title: (_) => 'Group',
                rows: [_switch('player.a')],
              ),
            ],
          ),
        ),
      ],
    ]);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await _pump(tester, tree, 'player', preset: preset);
      expect(_texts(tester), containsAllInOrder(['Group', 'Autoplay']));
      expect(find.text('Others can read this'), findsNothing);
      await _turn(tester, on: true);
      final texts = _texts(tester);
      expect(texts, contains('Others can read this'));
      expect(
        texts.indexOf('Others can read this'),
        lessThan(texts.indexOf('Autoplay')),
      );
      expect(find.byType(NfInfoNote), findsOneWidget);
      if (preset == FormFactorPreset.tv) expectFocus('settings-player.a');
      await _turn(tester, on: false);
      expect(find.byType(NfInfoNote), findsNothing);
    }
  });

  testWidgets('rows come and go before the others of their group, with a few '
      'words beside its caption', (tester) async {
    SettingsRow device(String id, String name) => FactRow(
      id: 'player.device-$id',
      icon: NfIcons.settings,
      title: (_) => name,
      value: (_, _) => 'Yesterday',
      valueAtEnd: true,
    );
    final tree = SettingsTree([
      [
        SettingsSection(
          id: 'player',
          title: (_) => 'player',
          line: (_, _) => '',
          icon: NfIcons.settings,
          page: SettingsPageSpec(
            id: 'player',
            title: (_) => 'player',
            groups: [
              SettingsGroup(
                id: 'devices',
                title: (_) => 'Devices',
                aside: (_, scope) => _whenFlagged(scope) ? 'Now' : 'Never',
                rowsOf: (scope) => [
                  device('a', 'One'),
                  if (_whenFlagged(scope)) device('b', 'Two'),
                ],
                rows: [_switch('player.a')],
              ),
            ],
          ),
        ),
      ],
    ]);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await _pump(tester, tree, 'player', preset: preset);
      expect(
        _texts(tester),
        containsAllInOrder([
          'Devices',
          'Never',
          'One',
          'Yesterday',
          'Autoplay',
        ]),
      );
      expect(find.text('Two'), findsNothing);
      await _turn(tester, on: true);
      expect(
        _texts(tester),
        containsAllInOrder(['Devices', 'Now', 'One', 'Two', 'Autoplay']),
      );
      expect(
        tester.getCenter(find.text('Yesterday').last).dy,
        closeTo(tester.getCenter(find.text('Two')).dy, 1),
      );
      if (preset == FormFactorPreset.tv) expectFocus('settings-player.a');
    }
  });

  testWidgets('a switch that starts something shows what came of it, and takes '
      'no press meanwhile', (tester) async {
    final asked = <bool>[];
    var work = Completer<void>();
    await _pump(
      tester,
      _treeOf([
        SwitchRow(
          id: 'player.sync',
          icon: NfIcons.settings,
          title: (_) => 'Sync',
          value: _autoplay,
          onChanged: (context, ref, isOn) {
            asked.add(isOn);
            return work.future;
          },
        ),
      ]),
      'player',
    );
    expect(_row(tester, 'Sync').value, isTrue);
    await _tap(tester, 'Sync');
    await _tap(tester, 'Sync');
    expect(asked, [false]);
    expect(_row(tester, 'Sync').value, isTrue, reason: 'nothing came of it');
    work.complete();
    await tester.pumpAndSettle();
    work = Completer()..complete();
    await _tap(tester, 'Sync');
    expect(asked, [false, false]);
    expect(
      _container(tester).read(_autoplay.current),
      isTrue,
      reason: 'and nothing was saved',
    );
  });

  testWidgets('a long title takes the lines it needs, and nothing is cut at '
      '200 % text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // What two sections will be called.
    String title(AppLocalizations l10n) => l10n.settingsApp;
    final tree = SettingsTree([
      [
        SettingsSection(
          id: 'general',
          title: title,
          line: (_, _) => '',
          icon: NfIcons.settings,
          page: SettingsPageSpec(
            id: 'general',
            title: title,
            groups: [
              SettingsGroup(
                id: 'default',
                title: title,
                rows: [
                  languageRow,
                  defaultHomeScreenRow,
                  recordWatchHistoryRow,
                ],
              ),
            ],
          ),
        ),
      ],
    ]);
    for (final language in ['en', 'de', 'hi']) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final reason = '$language, ${preset.name}';
        await _pump(
          tester,
          tree,
          'general',
          locale: Locale(language),
          preset: preset,
        );
        for (final text in find.byType(RichText).evaluate()) {
          final paragraph = text.renderObject! as RenderParagraph;
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '$reason: ${paragraph.text.toPlainText()}',
          );
        }
        expect(tester.takeException(), isNull, reason: reason);
        if (preset == FormFactorPreset.tv) continue;
        // It needs more than one line, which is 30 high, and 60 at this size.
        final said = find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.byType(Text),
        );
        expect(tester.getSize(said).height, greaterThan(60), reason: reason);
      }
    }
  });

  group('on a TV', () {
    testWidgets('the focus of a row that goes is on the next one, and of the '
        'last on the one before it', (tester) async {
      await _pump(
        tester,
        _treeOf([
          _switch('player.a'),
          _switch('player.b', shownWhen: _whenFlagged),
          _switch('player.c'),
          _switch('player.d', shownWhen: _whenFlagged),
        ]),
        'player',
        preset: FormFactorPreset.tv,
      );
      await _turn(tester, on: true);
      expectFocus('settings-player.a');
      await press(tester, 'D');
      expectFocus('settings-player.b');
      await _turn(tester, on: false);
      expectFocus('settings-player.c');
      await _turn(tester, on: true);
      expectFocus('settings-player.c');
      await press(tester, 'D');
      expectFocus('settings-player.d');
      await _turn(tester, on: false);
      expectFocus('settings-player.c');
    });

    testWidgets('the focus goes into a page that draws itself, with groups of '
        'its own, as soon as it has a stop, unless a key was pressed '
        'meanwhile', (tester) async {
      final tree = SettingsTree([
        [
          SettingsSection(
            id: 'skystream',
            title: (_) => 'skystream',
            line: (_, _) => '',
            icon: NfIcons.settings,
            page: SettingsPageSpec.body(
              id: 'skystream',
              title: (_) => 'skystream',
              body: (_) => Consumer(
                builder: (_, ref, _) => ref.watch(_flag)
                    ? const Column(
                        children: [
                          FocusGroup(
                            id: 'own-tabs',
                            kind: FocusGroupKind.row,
                            child: Row(
                              children: [
                                TestStop('own-tabs.a'),
                                TestStop('own-tabs.b'),
                              ],
                            ),
                          ),
                          FocusGroup(
                            id: 'own-list',
                            kind: FocusGroupKind.list,
                            child: TestStop('own-list.a'),
                          ),
                        ],
                      )
                    : const SizedBox(),
              ),
            ),
          ),
        ],
      ]);
      await _pump(tester, tree, 'skystream', preset: FormFactorPreset.tv);
      expect(focusedStopId(), isNull);
      await _turn(tester, on: true);
      expectFocus('own-tabs.a');
      await press(tester, 'D');
      expectFocus('own-list.a');
      await press(tester, 'U');
      expectFocus('own-tabs.a');

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, tree, 'skystream', preset: FormFactorPreset.tv);
      await press(tester, 'D');
      expectFocus('settings-list.skystream');
      await _turn(tester, on: true);
      expectFocus('settings-list.skystream');
    });
  });

  testWidgets('off a TV nothing has the focus as a page opens, and Up from its '
      'first row is Back', (tester) async {
    await _pump(
      tester,
      _treeOf([_switch('player.a'), _speedRow]),
      'player',
      preset: FormFactorPreset.desktop,
    );
    expect(focusedStopId(), isNull);
    await press(tester, 'D');
    expectFocus('settings-player.back');
    await press(tester, 'D');
    expectFocus('settings-player.a');
    await press(tester, 'D');
    expectFocus('settings-player.speed');
    await press(tester, 'UU');
    expectFocus('settings-player.back');
  });
}

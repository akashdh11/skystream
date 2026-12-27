// Plan 3I (Task 3I-4; decisions 15 and 16): the provider picker's chips by
// kind, Manage extensions fixed under the list, the shape for little room, and
// where the picker opens. The rest of the picker is in
// provider_picker_test.dart, and what both open it with in
// support/provider_picker_pump.dart.
//
// Every package, provider and plugin is made up.
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfChip,
        NfIcons,
        NfMenuRow,
        NfSheetSurface,
        NfTextField,
        NfTokens,
        NfTvPanelSurface;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press, tabTo;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/provider_picker_pump.dart';

final _l10n = AppLocalizationsEn();

const _movies = ProviderKind.movies;
const _series = ProviderKind.series;
const _anime = ProviderKind.anime;
const _live = ProviderKind.live;
const _other = ProviderKind.other;

/// The name the kind is stored under.
final String _key = PrefKeys.homeCategoryFilter.name;

/// A SkyStream provider called [name], ready, of [kinds].
HomeProvider _of(String name, Set<ProviderKind> kinds) =>
    pickerOfKinds(pickerBase(name), kinds);

/// [count] providers, Provider 01 on: the third of each three has anime, the
/// others films.
List<HomeProvider> _many(int count) => [
  for (var n = 1; n <= count; n++)
    _of('Provider ${'$n'.padLeft(2, '0')}', {n % 3 == 0 ? _anime : _movies}),
];

/// One provider of each kind there is a chip for.
final _each = [
  _of('Alpha', {_movies}),
  _of('Beta', {_series}),
  _of('Gamma', {_anime}),
  _of('Omega', {_live}),
];

/// What the chips say, in their order.
List<String> _labels(WidgetTester tester) => [
  for (final chip in pickerChips(tester)) chip.label,
];

/// What the list's rows say, top down, Manage extensions aside.
List<String> _listed(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(
    find.descendant(
      of: pickerList,
      matching: find.byType(NfMenuRow, skipOffstage: false),
      skipOffstage: false,
    ),
  ))
    if (row.stopId != 'home-picker.manage') row.label,
];

/// The chip that says [label].
Finder _chip(String label) => find.byWidgetPredicate(
  (widget) => widget is NfChip && widget.label == label,
  description: 'the chip "$label"',
  skipOffstage: false,
);

/// Presses the chip that says [label] with a finger.
Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

/// The word stored for the kind, or null.
String? _stored(Preferences preferences) =>
    preferences.peek(PrefKeys.homeCategoryFilter);

/// Makes the window [size] dp, on a device of [preset]'s density, and draws.
Future<void> _resize(
  WidgetTester tester,
  FormFactorPreset preset,
  Size size,
) async {
  tester.view.physicalSize = size * preset.devicePixelRatio;
  await tester.pump();
}

/// Brings a keyboard [height] dp high up, or away with 0, and lets the surface
/// settle.
Future<void> _keyboard(
  WidgetTester tester,
  FormFactorPreset preset,
  double height,
) async {
  tester.view.viewInsets = FakeViewPadding(
    bottom: height * preset.devicePixelRatio,
  );
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpAndSettle();
}

/// Whether the chips and Manage extensions scroll with the rows.
bool _scrollsAll(WidgetTester tester) => tester.any(
  find.descendant(
    of: pickerList,
    matching: find.byWidgetPredicate(
      (widget) => widget is NfMenuRow && widget.stopId == 'home-picker.manage',
      skipOffstage: false,
    ),
    skipOffstage: false,
  ),
);

/// Text twice as large, for the case.
void _doubleText(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Puts focus on the stop [stop] of the picker.
Future<void> _focusStop(WidgetTester tester, String stop) async {
  final list = tester.element(pickerList);
  expect(
    FocusEngine.of(list).focusStop(FocusMemory.routeKeyOf(list), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Puts focus on the chip [name] is the kind of, or `all`.
Future<void> _focusChip(WidgetTester tester, String name) =>
    _focusStop(tester, 'home-picker-kinds.$name');

/// Types [text] in the picker's field, whose keyboard a TV has elsewhere.
Future<void> _type(WidgetTester tester, String text) async {
  final field = tester.widget<NfTextField>(find.byType(NfTextField));
  field.controller.text = text;
  field.onChanged!(text);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [
    FormFactorPreset.tv,
    FormFactorPreset.desktop,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets('its field and its chips are grey, without an outline, in the '
        'panel at the side of a TV alone: ${preset.name}', (tester) async {
      await pumpPicker(
        tester,
        providers: _each,
        preset: preset,
        preferences: await testPreferences(),
      );
      final field = tester.widget<NfTextField>(find.byType(NfTextField));
      expect(field.filled, preset.isTv);
      final chips = pickerChips(tester);
      expect(chips, hasLength(5));
      expect(chips.every((chip) => chip.filled == preset.isTv), isTrue);
    });
  }

  // -- Which chips --------------------------------------------------------------

  testWidgets('a chip for each kind a listed provider has, All first, and none '
      'while fewer than two have one', (tester) async {
    for (final (providers, labels) in <(List<HomeProvider>, List<String>)>[
      (_each, ['All', 'Movies', 'Series', 'Anime', 'Live TV']),
      (
        [
          _of('Alpha', {_live, _movies}),
          _of('Beta', {_movies}),
        ],
        ['All', 'Movies', 'Live TV'],
      ),
      // One that still loads, or failed, counts by the kinds it has.
      (
        [
          _of('Alpha', {_movies}),
          pickerPlugin('Beta', SearchableState.pending, kinds: {_anime}),
          pickerPlugin('Gamma', SearchableState.failed, kinds: {_series}),
        ],
        ['All', 'Movies', 'Series', 'Anime'],
      ),
      // One kind, or another beside it that has no chip: nothing to choose.
      (
        [
          _of('Alpha', {_anime}),
          _of('Beta', {_anime}),
        ],
        [],
      ),
      (
        [
          _of('Alpha', {_movies}),
          _of('Beta', {_other}),
        ],
        [],
      ),
      ([], []),
    ]) {
      await pumpPicker(
        tester,
        providers: providers,
        preferences: await testPreferences(),
      );
      expect(_labels(tester), labels);
      expect(pickerChosen(tester), [if (labels.isNotEmpty) 'All']);
      // Under All every provider stands, whatever its kind.
      expect(_listed(tester), [
        'None',
        for (final provider in providers) provider.name,
      ]);
    }
  });

  testWidgets("a kind's chip leaves its providers alone, without None, and the "
      'field narrows them; the chosen chip alone is selected', (tester) async {
    final semantics = tester.ensureSemantics();
    final preferences = await testPreferences();
    await pumpPicker(
      tester,
      providers: [
        _of('Alpha', {_movies, _anime}),
        _of('Beta', {_movies}),
        pickerPlugin('Gamma', SearchableState.pending, kinds: {_anime}),
        _of('Omega', {_other}),
      ],
      preferences: preferences,
    );
    expect(_listed(tester), ['None', 'Alpha', 'Beta', 'Gamma', 'Omega']);
    await _tapChip(tester, 'Anime');
    expect(pickerChosen(tester), ['Anime']);
    expect(
      tester.getSemantics(_chip('Anime')),
      isSemantics(isButton: true, hasSelectedState: true, isSelected: true),
    );
    expect(_listed(tester), ['Alpha', 'Gamma']);
    await tester.enterText(pickerField, 'gam');
    await tester.pump();
    expect(_listed(tester), ['Gamma']);
    await _tapChip(tester, 'Movies');
    expect(_listed(tester), isEmpty);
    await tester.enterText(pickerField, '');
    await tester.pump();
    expect(_listed(tester), ['Alpha', 'Beta']);
    await _tapChip(tester, 'All');
    expect(_listed(tester), ['None', 'Alpha', 'Beta', 'Gamma', 'Omega']);
    semantics.dispose();
  });

  testWidgets('a chip starts the list at its top, and pressed again changes '
      'nothing', (tester) async {
    final providers = _many(60);
    final preferences = await testPreferences();
    await pumpPicker(
      tester,
      providers: providers,
      choice: HomeChosen(providers[29].id),
      preset: FormFactorPreset.tv,
      preferences: preferences,
    );
    expect(pickerOffsetOf(tester), greaterThan(0));
    await _focusChip(tester, 'all');
    await press(tester, 'R O');
    await tester.pumpAndSettle();
    expect(pickerChosen(tester), ['Movies']);
    expect(pickerOffsetOf(tester), 0);
    expect(_listed(tester).first, 'Provider 01');
    // Focus stays on the chip, and the list is entered at its first row, not
    // at the one that was left under All.
    expectFocus('home-picker-kinds.movies');
    await press(tester, 'D');
    expectFocus('home-picker.0');
    await press(tester, 'D D D D D D D D');
    await tester.pumpAndSettle();
    final offset = pickerOffsetOf(tester);
    expect(offset, greaterThan(0));
    await _focusChip(tester, 'movies');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(pickerChosen(tester), ['Movies']);
    expect(pickerOffsetOf(tester), offset);
    expect(_stored(preferences), 'movie');
  });

  // -- Remembered ---------------------------------------------------------------

  testWidgets("the kind is remembered in v2's words, All as nothing stored", (
    tester,
  ) async {
    final preferences = await testPreferences();
    for (final (label, word) in [
      ('Movies', 'movie'),
      ('Series', 'series'),
      ('Anime', 'anime'),
      ('Live TV', 'livestream'),
    ]) {
      await pumpPicker(tester, providers: _each, preferences: preferences);
      await tester.ensureVisible(_chip(label));
      await _tapChip(tester, label);
      expect(_stored(preferences), word);
      // The next start reads it back.
      await tester.pumpWidget(const SizedBox());
      await pumpPicker(tester, providers: _each, preferences: preferences);
      expect(pickerChosen(tester), [label]);
      await tester.pumpWidget(const SizedBox());
    }
    await pumpPicker(tester, providers: _each, preferences: preferences);
    await tester.ensureVisible(_chip('All'));
    await _tapChip(tester, 'All');
    expect(preferences.containsRaw(_key), isFalse);
  });

  testWidgets('a word that names no kind, or a kind with no chip, reads as All '
      'and stays stored; it is back with its providers', (tester) async {
    for (final word in ['other', 'Movies', '']) {
      final preferences = await testPreferences({_key: word});
      await pumpPicker(tester, providers: _each, preferences: preferences);
      expect(pickerChosen(tester), ['All'], reason: word);
      expect(_stored(preferences), word);
      await tester.pumpWidget(const SizedBox());
    }

    final preferences = await testPreferences({_key: 'anime'});
    final films = _of('Alpha', {_movies});
    final both = [
      films,
      _of('Beta', {_live}),
    ];
    // Nothing of that kind; and its providers alone, with no chips at all.
    for (final (providers, chosen) in [
      (both, ['All']),
      (
        [
          _of('Gamma', {_anime}),
        ],
        <String>[],
      ),
    ]) {
      await pumpPicker(tester, providers: providers, preferences: preferences);
      expect(pickerChosen(tester), chosen);
      expect(_listed(tester).first, 'None');
      if (chosen.isNotEmpty) await _tapChip(tester, 'All');
      expect(_stored(preferences), 'anime', reason: 'only a change writes');
      await tester.pumpWidget(const SizedBox());
    }
    await pumpPicker(
      tester,
      providers: [
        ...both,
        _of('Gamma', {_anime}),
      ],
      preferences: preferences,
    );
    expect(pickerChosen(tester), ['Anime']);
    expect(_listed(tester), ['Gamma']);
  });

  testWidgets('the kind is not read before the view has a value', (
    tester,
  ) async {
    // With no preferences given, a read of them throws.
    await pumpPicker(tester, providers: null);
    expect(tester.takeException(), isNull);
    expect(pickerChips(tester), isEmpty);
    expect(_listed(tester), ['None']);
  });

  // -- The view changes while the picker is open --------------------------------

  testWidgets('chips come and go with the providers; the chosen kind goes back '
      'to All with its last provider, unstored', (tester) async {
    final views = PickerViews();
    final preferences = await testPreferences({_key: 'anime'});
    final films = _of('Alpha', {_movies});
    final shows = _of('Beta', {_series});
    final anime = _of('Gamma', {_anime});
    await pumpPicker(
      tester,
      providers: [films],
      views: views,
      preferences: preferences,
    );
    expect(_labels(tester), isEmpty);
    await views.give(tester, [films, shows]);
    expect(_labels(tester), ['All', 'Movies', 'Series']);
    expect(pickerChosen(tester), ['All']);
    await views.give(tester, [films, shows, anime]);
    expect(_labels(tester), ['All', 'Movies', 'Series', 'Anime']);
    expect(pickerChosen(tester), ['Anime']);
    expect(_listed(tester), ['Gamma']);
    // A plugin that finishes loading can turn out to be of another kind.
    await views.give(tester, [
      films,
      shows,
      _of('Gamma', {_movies}),
    ]);
    expect(_labels(tester), ['All', 'Movies', 'Series']);
    expect(pickerChosen(tester), ['All']);
    expect(_listed(tester), ['None', 'Alpha', 'Beta', 'Gamma']);
    expect(_stored(preferences), 'anime');
  });

  testWidgets('a kind that comes in, or goes, by itself starts the list as it '
      'opens, and focus that was on a row with it; a focused row that is still '
      'there stays', (tester) async {
    List<HomeProvider> run(String word, int count, ProviderKind kind) => [
      for (var n = 1; n <= count; n++)
        _of('$word ${'$n'.padLeft(2, '0')}', {kind}),
    ];
    final others = [...run('Film', 30, _movies), ...run('Show', 30, _series)];
    final anime = run('Anime', 20, _anime);
    final stored = await testPreferences({_key: 'anime'});
    for (final preset in [
      FormFactorPreset.tv,
      FormFactorPreset.phonePortrait,
    ]) {
      final tv = preset == FormFactorPreset.tv;
      // It comes in, with the list at its middle.
      var views = PickerViews();
      await pumpPicker(
        tester,
        providers: others,
        views: views,
        choice: HomeChosen(others[29].id),
        preset: preset,
        preferences: stored,
      );
      expect(pickerOffsetOf(tester), greaterThan(1000));
      if (tv) await press(tester, 'D D');
      await views.give(tester, [...others, ...anime]);
      expect(pickerOffsetOf(tester), 0, reason: preset.name);
      await tester.pumpAndSettle();
      expect(pickerChosen(tester), ['Anime']);
      expect(pickerOffsetOf(tester), 0, reason: preset.name);
      if (tv) {
        expectFocus('home-picker.0');
        expect(pickerRowOf(tester, 'home-picker.0').label, 'Anime 01');
      }
      await tester.pumpWidget(const SizedBox());

      // Its last provider goes, the current one with it.
      views = PickerViews();
      await pumpPicker(
        tester,
        providers: [...others, ...anime],
        views: views,
        choice: HomeChosen(anime[10].id),
        preset: preset,
        preferences: stored,
      );
      expectFocus('home-picker.10');
      await views.give(tester, others);
      await tester.pumpAndSettle();
      expect(pickerChosen(tester), ['All']);
      expect(pickerOffsetOf(tester), 0, reason: preset.name);
      expectFocus('home-picker.none');
      await tester.pumpWidget(const SizedBox());
    }

    // With one kind there are no chips and None stands first. A film brings the
    // chips, and the remembered kind with them: the focused row is still there.
    final views = PickerViews();
    await pumpPicker(
      tester,
      providers: anime,
      views: views,
      choice: HomeChosen(anime[9].id),
      preset: FormFactorPreset.tv,
      preferences: stored,
    );
    await press(tester, 'D');
    await tester.pumpAndSettle();
    double place() =>
        tester.getRect(pickerRow('home-picker.10')).top -
        tester.getRect(pickerList).top;
    final before = place();
    expect(pickerRowOf(tester, 'home-picker.10').label, 'Anime 11');
    await views.give(tester, [...anime, others.first]);
    await tester.pumpAndSettle();
    expect(pickerChosen(tester), ['Anime']);
    expect(pickerRow('home-picker.none', skipOffstage: false), findsNothing);
    expectFocus('home-picker.10');
    expect(place(), before);
  });

  testWidgets('where a kind starts with a long run of rows that load, it opens '
      'at the first that can be chosen, and the arrows find it from the chips '
      'and from Manage extensions', (tester) async {
    final film = _of('Alpha', {_movies});
    final providers = [
      film,
      for (var n = 1; n <= 40; n++)
        pickerPlugin(
          'Beta ${'$n'.padLeft(2, '0')}',
          SearchableState.pending,
          kinds: {_anime},
        ),
      _of('Zeta', {_anime}),
      for (var n = 1; n <= 40; n++)
        pickerPlugin(
          'Zulu ${'$n'.padLeft(2, '0')}',
          SearchableState.pending,
          kinds: {_anime},
        ),
    ];
    final stored = await testPreferences({_key: 'anime'});
    await pumpPicker(
      tester,
      providers: providers,
      choice: HomeChosen(film.id),
      preset: FormFactorPreset.tv,
      preferences: stored,
    );
    expectFocus('home-picker.40');
    expect(pickerRow('home-picker.40'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // Nothing chosen: it opens at its top, with no row to go to.
    await pumpPicker(
      tester,
      providers: providers,
      preset: FormFactorPreset.tv,
      preferences: stored,
    );
    expect(pickerOffsetOf(tester), 0);
    for (final (from, key) in [
      ('home-picker-kinds.anime', 'D'),
      ('home-picker.manage', 'U'),
      ('home-picker-kinds.anime', 'D'),
    ]) {
      await _focusStop(tester, from);
      await press(tester, key);
      await tester.pumpAndSettle();
      expectFocus('home-picker.40');
      expect(pickerRow('home-picker.40'), findsOneWidget, reason: from);
      // A wheel takes it away again.
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(pickerList),
          scrollDelta: const Offset(0, -10000),
        ),
      );
      await tester.pumpAndSettle();
      expect(pickerRow('home-picker.40'), findsNothing);
    }
  });

  testWidgets('a chip that has focus and goes gives it to its neighbour, and '
      'the last chips to the list', (tester) async {
    final views = PickerViews();
    final [films, shows, anime, live] = _each;
    await pumpPicker(
      tester,
      providers: _each,
      views: views,
      preset: FormFactorPreset.tv,
      preferences: await testPreferences(),
    );
    await _focusChip(tester, 'anime');
    await views.give(tester, [films, shows, live]);
    expectFocus('home-picker-kinds.live');
    await views.give(tester, [films, shows]);
    expectFocus('home-picker-kinds.series');
    await views.give(tester, [films]);
    expect(pickerChips(tester), isEmpty);
    expectFocus('home-picker.none');
  });

  // -- The row ------------------------------------------------------------------

  testWidgets('the row scrolls sideways where it is wider than the surface: '
      'the chosen chip is in view as the picker opens, by a wheel and a finger '
      'the others, and a focused one is whole on a TV', (tester) async {
    final preferences = await testPreferences({_key: 'livestream'});
    for (final locale in [null, const Locale('ar')]) {
      await pumpPicker(
        tester,
        providers: _each,
        locale: locale,
        preferences: preferences,
      );
      final sheet = tester.getRect(find.byType(NfSheetSurface));
      Rect chip(int index) =>
          tester.getRect(find.byType(NfChip, skipOffstage: false).at(index));
      bool within(Rect rect) =>
          rect.left >= sheet.left && rect.right <= sheet.right;
      expect(within(chip(4)), isTrue, reason: '$locale: ${chip(4)}');
      expect(within(chip(0)), isFalse, reason: 'it is wider than the sheet');
      await tester.drag(
        find.byType(SourceFilterStrip),
        Offset(locale == null ? 600 : -600, 0),
      );
      await tester.pumpAndSettle();
      expect(within(chip(0)), isTrue, reason: '$locale: ${chip(0)}');
      await tester.pumpWidget(const SizedBox());
    }

    // It comes in with its first provider, past the row's end.
    final views = PickerViews();
    await pumpPicker(
      tester,
      providers: _each.sublist(0, 3),
      views: views,
      preferences: preferences,
    );
    await views.give(tester, _each);
    await tester.pumpAndSettle();
    expect(pickerChosen(tester), ['Live TV']);
    expect(
      tester.getRect(_chip('Live TV')).right,
      lessThanOrEqualTo(tester.getRect(find.byType(NfSheetSurface)).right),
    );
    await tester.pumpWidget(const SizedBox());

    await pumpPicker(
      tester,
      providers: _each,
      preferences: await testPreferences(),
    );
    final before = tester.getRect(_chip('Live TV')).left;
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      pointer.hover(tester.getCenter(find.byType(SourceFilterStrip))),
    );
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 60)));
    await tester.pumpAndSettle();
    expect(tester.getRect(_chip('Live TV')).left, lessThan(before));
    await tester.pumpWidget(const SizedBox());

    await pumpPicker(
      tester,
      providers: _each,
      preset: FormFactorPreset.tv,
      preferences: preferences,
    );
    final panel = tester.getRect(find.byType(NfTvPanelSurface));
    await _focusChip(tester, 'all');
    for (final (name, label) in [
      ('all', 'All'),
      ('movies', 'Movies'),
      ('series', 'Series'),
      ('anime', 'Anime'),
      ('live', 'Live TV'),
    ]) {
      await tester.pumpAndSettle();
      expectFocus('home-picker-kinds.$name');
      // Its ×1.1 grows it by a twentieth at each side.
      final rect = tester.getRect(_chip(label));
      expect(rect.left - rect.width / 20, greaterThanOrEqualTo(panel.left));
      expect(rect.right + rect.width / 20, lessThanOrEqualTo(panel.right));
      await press(tester, 'R');
    }
  });

  testWidgets('the surface keeps its height, and its chips their place, as a '
      'kind and a typed name leave fewer rows', (tester) async {
    for (final (preset, surface) in <(FormFactorPreset, Type)>[
      (FormFactorPreset.phonePortrait, NfSheetSurface),
      (FormFactorPreset.tv, NfTvPanelSurface),
    ]) {
      await pumpPicker(
        tester,
        providers: _each,
        preset: preset,
        preferences: await testPreferences(),
      );
      final at = tester.getRect(find.byType(surface));
      final chips = tester.getRect(find.byType(SourceFilterStrip));
      final manage = tester.getRect(pickerRow('home-picker.manage'));
      await _tapChip(tester, 'Anime');
      await _type(tester, 'zzz');
      expect(_listed(tester), isEmpty);
      expect(tester.getRect(find.byType(surface)), at);
      expect(tester.getRect(find.byType(SourceFilterStrip)), chips);
      expect(tester.getRect(pickerRow('home-picker.manage')), manage);
    }
  });

  testWidgets('with no row left the list says No provider matches, and on a TV '
      'Down goes from the chips to Manage extensions', (tester) async {
    await pumpPicker(
      tester,
      providers: _each,
      preset: FormFactorPreset.tv,
      preferences: await testPreferences({_key: 'anime'}),
    );
    expect(find.text('No provider matches'), findsNothing);
    await _type(tester, 'alpha');
    expect(_listed(tester), isEmpty);
    expect(
      find.descendant(
        of: pickerList,
        matching: find.text('No provider matches'),
      ),
      findsOneWidget,
    );
    await _focusChip(tester, 'anime');
    await press(tester, 'D');
    expectFocus('home-picker.manage');
    await press(tester, 'U');
    expectFocus('home-picker-kinds.anime');
    await _type(tester, '');
    expect(find.text('No provider matches'), findsNothing);
    expect(_listed(tester), ['Gamma']);
  });

  // -- Manage extensions --------------------------------------------------------

  testWidgets('Manage extensions stands under the list, wherever that is '
      'scrolled: a button with the puzzle and a chevron, which a screen reader '
      'does not hear', (tester) async {
    final semantics = tester.ensureSemantics();
    final providers = _many(60);
    for (final (preset, locale) in [
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.phonePortrait, const Locale('ar')),
      (FormFactorPreset.desktop, null),
      (FormFactorPreset.tv, null),
    ]) {
      await pumpPicker(
        tester,
        providers: providers,
        choice: HomeChosen(providers[29].id),
        preset: preset,
        locale: locale,
        preferences: await testPreferences(),
      );
      final manage = pickerRow('home-picker.manage');
      final at = tester.getRect(manage);
      final list = tester.getRect(pickerList);
      expect(at.top, greaterThan(list.bottom), reason: preset.name);
      await tester.drag(pickerList, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(manage), at, reason: preset.name);
      Rect glyph(IconData icon) => tester.getRect(
        find.descendant(of: manage, matching: find.byIcon(icon)),
      );
      final puzzle = glyph(NfIcons.puzzle);
      final chevron = glyph(NfIcons.chevronForward);
      expect(
        locale == null
            ? puzzle.right < chevron.left
            : chevron.right < puzzle.left,
        isTrue,
        reason: '${preset.name} $locale',
      );
      if (locale == null) {
        expect(
          tester.getSemantics(manage),
          isSemantics(label: _l10n.manageExtensions, isButton: true),
          reason: preset.name,
        );
      }
    }
    semantics.dispose();
  });

  testWidgets('Up from Manage extensions goes back to the row that was left, '
      'though a wheel has scrolled it away', (tester) async {
    final providers = _many(60);
    await pumpPicker(
      tester,
      providers: providers,
      choice: HomeChosen(providers[58].id),
      preset: FormFactorPreset.desktop,
      preferences: await testPreferences(),
    );
    await press(tester, 'D D');
    expectFocus('home-picker.manage');
    await press(tester, 'U');
    expectFocus('home-picker.59');
    await press(tester, 'D');
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(pickerList),
        scrollDelta: const Offset(0, -10000),
      ),
    );
    await tester.pumpAndSettle();
    expect(pickerOffsetOf(tester), 0);
    expect(pickerRow('home-picker.59', skipOffstage: false), findsNothing);
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expectFocus('home-picker.59');
    expect(pickerRow('home-picker.59'), findsOneWidget);
  });

  // -- Keys ---------------------------------------------------------------------

  testWidgets(
    'on a TV Down goes field, chips, list, Manage extensions, and Up '
    'back, onto the chosen chip; Left and Right walk the chips; Back closes',
    (tester) async {
      final host = await pumpPicker(
        tester,
        providers: [
          ..._each,
          _of('Zeta', {_anime}),
        ],
        preset: FormFactorPreset.tv,
        preferences: await testPreferences({_key: 'anime'}),
      );
      await _focusStop(tester, 'home-picker-search');
      await press(tester, 'D');
      expectFocus('home-picker-kinds.anime');
      // Walked to another chip, and not chosen: focus comes back to the chosen.
      await press(tester, 'L L');
      expectFocus('home-picker-kinds.movies');
      await press(tester, 'D');
      expectFocus('home-picker.0');
      await press(tester, 'U');
      expectFocus('home-picker-kinds.anime');
      await press(tester, 'R');
      expectFocus('home-picker-kinds.live');
      await press(tester, 'R');
      expectFocus('home-picker-kinds.live');
      await press(tester, 'L L L L L');
      expectFocus('home-picker-kinds.all');
      await press(tester, 'D D D');
      expectFocus('home-picker.manage');
      await press(tester, 'D');
      expectFocus('home-picker.manage');
      await press(tester, 'U');
      expectFocus('home-picker.1');
      await press(tester, 'U U');
      expectFocus('home-picker-kinds.anime');
      await press(tester, 'U');
      expectFocus('home-picker-search');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(host.answers, [null]);

      // With no chips: the field, then the list.
      await tester.pumpWidget(const SizedBox());
      await pumpPicker(
        tester,
        providers: [_each.first],
        preset: FormFactorPreset.tv,
      );
      expectFocus('home-picker-search');
      await press(tester, 'D');
      expectFocus('home-picker.none');
    },
  );

  testWidgets('Tab stops at the chips once, on the chosen one', (tester) async {
    await pumpPicker(
      tester,
      providers: _each,
      preset: FormFactorPreset.desktop,
      preferences: await testPreferences({_key: 'series'}),
    );
    await _focusStop(tester, 'home-picker-search');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expectFocus('home-picker-kinds.series');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expectFocus('home-picker.0');
    await tabTo(tester, 'home-picker.manage');
  });

  // -- Where it opens -----------------------------------------------------------

  testWidgets('where the kind leaves the current choice out, it opens at its '
      'top, with focus on the first row that can be chosen and no row ticked', (
    tester,
  ) async {
    final providers = [
      pickerPlugin('Aardvark', SearchableState.pending, kinds: {_anime}),
      ..._many(60),
    ];
    for (final choice in [
      HomeChosen(providers[1].id),
      const HomeShowsNothing(),
    ]) {
      for (final late in [false, true]) {
        final reason = '$choice, late: $late';
        final views = PickerViews();
        await pumpPicker(
          tester,
          providers: late ? null : providers,
          views: views,
          choice: choice,
          preset: FormFactorPreset.tv,
          preferences: await testPreferences({_key: 'anime'}),
        );
        if (late) {
          await views.give(tester, providers);
          await tester.pumpAndSettle();
        }
        expect(pickerChosen(tester), ['Anime'], reason: reason);
        expect(pickerOffsetOf(tester), 0, reason: reason);
        expect(_listed(tester).take(2), ['Aardvark', 'Provider 03']);
        expectFocus('home-picker.1');
        expect(
          pickerRows(tester).where((row) => row.selected ?? false),
          isEmpty,
          reason: reason,
        );
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets(
    'with a kind chosen the list at its top stays there as a provider '
    'comes in above the first one',
    (tester) async {
      final views = PickerViews();
      await pumpPicker(
        tester,
        providers: _many(60),
        views: views,
        preset: FormFactorPreset.phonePortrait,
        preferences: await testPreferences({_key: 'anime'}),
      );
      expect(_listed(tester).first, 'Provider 03', reason: 'no None above it');
      await views.give(tester, [
        _of('Aachen', {_anime}),
        ..._many(60),
      ]);
      await tester.pumpAndSettle();
      expect(pickerOffsetOf(tester), 0);
      expect(_listed(tester).take(2), ['Aachen', 'Provider 03']);
    },
  );

  testWidgets('it opens at the current row under a remembered kind too, and '
      'nothing moves the list after its first frame', (tester) async {
    final providers = _many(60);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await pumpPicker(
        tester,
        providers: providers,
        // The tenth of the twenty with anime.
        choice: HomeChosen(providers[29].id),
        preset: preset,
        preferences: await testPreferences({_key: 'anime'}),
        open: false,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final offset = pickerOffsetOf(tester);
      await tester.pumpAndSettle();
      expect(pickerOffsetOf(tester), offset, reason: preset.name);
      expectFocus('home-picker.9');
      expect(
        tester.getRect(pickerRow('home-picker.9')).center.dy,
        moreOrLessEquals(tester.getRect(pickerList).center.dy),
        reason: preset.name,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  // -- Little room --------------------------------------------------------------

  testWidgets('on a phone on its side, 640 x 360, the chips and Manage '
      'extensions scroll with the rows, at 100 and at 200 %', (tester) async {
    const preset = FormFactorPreset.phoneLandscape;
    final providers = _many(20);
    for (final (double scale, late) in [(1, false), (1, true), (2, false)]) {
      if (scale == 2) _doubleText(tester);
      final reason = '$scale, late: $late';
      final views = PickerViews();
      await pumpPicker(
        tester,
        providers: late ? null : providers,
        views: views,
        choice: HomeChosen(providers[9].id),
        preset: preset,
        preferences: await testPreferences(),
        open: false,
      );
      await _resize(tester, preset, const Size(640, 360));
      await openPicker(tester);
      if (late) {
        await views.give(tester, providers);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull, reason: reason);
      expect(_scrollsAll(tester), isTrue, reason: reason);
      // Open at the current row, as anywhere, and the field stays.
      final list = tester.getRect(pickerList);
      expect(
        tester.getRect(pickerRow('home-picker.9')).center.dy,
        moreOrLessEquals(list.center.dy),
        reason: reason,
      );
      final field = tester.getRect(find.byType(NfTextField));
      // The chips first.
      await tester.drag(pickerList, const Offset(0, 5000));
      await tester.pumpAndSettle();
      final chips = tester.getRect(find.byType(SourceFilterStrip));
      final none = tester.getRect(
        pickerRow('home-picker.none', skipOffstage: false),
      );
      expect(chips.top, greaterThanOrEqualTo(list.top), reason: reason);
      expect(chips.bottom, lessThanOrEqualTo(none.top), reason: reason);
      // Manage extensions last, whole.
      await tester.drag(pickerList, const Offset(0, -5000));
      await tester.pumpAndSettle();
      final manage = tester.getRect(pickerRow('home-picker.manage'));
      expect(
        manage.top,
        greaterThan(tester.getRect(pickerRow('home-picker.19')).bottom),
        reason: reason,
      );
      expect(manage.bottom, lessThanOrEqualTo(list.bottom), reason: reason);
      expect(tester.getRect(find.byType(NfTextField)), field, reason: reason);
      // By keys too: the last row, Manage extensions, and all the way up.
      await _focusStop(tester, 'home-picker.19');
      await press(tester, 'D');
      expectFocus('home-picker.manage');
      await press(tester, 'U');
      expectFocus('home-picker.19');
      for (var row = 0; row < 20; row++) {
        await press(tester, 'U');
      }
      expectFocus('home-picker.none');
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('home-picker-kinds.all');
      expect(
        tester.getRect(find.byType(SourceFilterStrip)).top,
        greaterThanOrEqualTo(list.top),
        reason: reason,
      );
      await press(tester, 'U');
      expectFocus('home-picker-search');
      expect(tester.takeException(), isNull, reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a keyboard that comes and goes on a phone builds nothing anew: '
      'focus, and the rows, stay', (tester) async {
    const preset = FormFactorPreset.phonePortrait;
    // At 100 % two rows are left over the keyboard; at 200 % they are not.
    for (final double scale in [1, 2]) {
      if (scale == 2) _doubleText(tester);
      final reason = '$scale';
      final providers = _many(20);
      await pumpPicker(
        tester,
        providers: providers,
        choice: HomeChosen(providers[9].id),
        preset: preset,
        preferences: await testPreferences(),
      );
      expect(_scrollsAll(tester), isFalse, reason: reason);
      await tester.tap(pickerField);
      await tester.pumpAndSettle();
      expectFocus('home-picker-search');
      List<Element> parts() => [
        tester.element(find.byType(SourceFilterStrip, skipOffstage: false)),
        tester.element(pickerList),
        tester.element(pickerRow('home-picker.manage', skipOffstage: false)),
      ];
      final built = parts();
      await _keyboard(tester, preset, 336);
      expect(tester.takeException(), isNull, reason: reason);
      expect(_scrollsAll(tester), scale == 2, reason: reason);
      expect(parts(), built, reason: reason);
      expectFocus('home-picker-search');
      final sheet = tester.getRect(find.byType(NfSheetSurface));
      expect(sheet.bottom, lessThanOrEqualTo(844 - 336), reason: reason);
      if (scale == 1) {
        expect(
          tester.getRect(pickerList).height,
          greaterThanOrEqualTo(
            2 * NfTokens.forDevice(preset.device).sizes.listRow2,
          ),
        );
      }
      // A typed name still narrows, and a chip that has focus keeps it.
      await tester.enterText(pickerField, 'provider 0');
      await tester.pumpAndSettle();
      expect(_listed(tester).first, 'None');
      await _focusChip(tester, 'anime');
      await _keyboard(tester, preset, 0);
      expect(_scrollsAll(tester), isFalse, reason: reason);
      expect(parts(), built, reason: reason);
      expectFocus('home-picker-kinds.anime');
      expect(tester.takeException(), isNull, reason: reason);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('at 200 % text the chips are whole on a phone and a TV, and '
      'right to left they start at the right', (tester) async {
    _doubleText(tester);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await pumpPicker(
        tester,
        providers: _each,
        preset: preset,
        locale: const Locale('ar'),
        preferences: await testPreferences(),
      );
      expect(tester.takeException(), isNull, reason: preset.name);
      final rects = [
        for (final element
            in find.byType(NfChip, skipOffstage: false).evaluate())
          tester.getRect(find.byWidget(element.widget, skipOffstage: false)),
      ];
      expect(rects, hasLength(5));
      expect(
        [for (final rect in rects) rect.right],
        [for (final rect in rects) rect.right]..sort((a, b) => b.compareTo(a)),
        reason: preset.name,
      );
      final row = tester.getRect(find.byType(SourceFilterStrip));
      expect(rects.first.right, row.right, reason: preset.name);
      expect(rects.first.height, lessThanOrEqualTo(row.height));
    }
  });
}

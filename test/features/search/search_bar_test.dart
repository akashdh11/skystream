// Search's bar, SearchQueryBar (plan 3I, decisions 2 to 5; plan 3G, Rulings
// 3G-9, 3G-14 and 3G-61; plan 3T, Rulings 3T-2, 3T-7 and 3T-8).
//
// - **The field is the screen's** (Ruling 3G-9, M6): the bar types into the
//   screen's controller and node, tells the search's controller each change
//   through setText, from the field's onChanged alone, and hands a submit to
//   the screen's onSubmit. Nothing the controller does writes the field.
// - **The ×** is the kit's: shown while there is text, it empties the field,
//   keeps focus in it and leaves the results as they are.
// - **The first pill** reads Movies & Shows or Live TV and offers the two,
//   only while there are providers of both sorts. While one provider is chosen
//   it is off: dimmed and no stop.
// - **The provider pill** reads All providers or Only <name>, and opens the
//   picker at once (search_picker_test).
// - **One line or two** by the bar's width, the text's size and whether the
//   first pill is there, never by what is chosen.
// - **What the bar watches** (Ruling 3G-61): one value equal by its fields,
//   so a keystroke builds it not again.
// - **On a TV** it is U3's band: the field at the keyboard column's width, then
//   the pills, tall, in a row group of their own, search-pills.
//
// Right to left is Arabic (1E Ruling 30). The goldens skip off Linux
// (skipGoldens); the Ubuntu VM draws them. Every address is synthetic.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show
        LogicalKeyboardKey,
        PhysicalKeyboardKey,
        TextInputAction,
        TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroupKind,
        FocusStop,
        InitialFocus,
        NfContext,
        NfDialogSurface,
        NfIcons,
        NfMenuRow,
        NfPickerPill,
        NfPopoverSurface,
        NfPosterCard,
        NfSheetSurface,
        NfTvPanelSurface,
        TvTextEntry,
        TvTextEntryScope;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        press,
        skipGoldens,
        stopNode,
        tabTo;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_bar.dart';
import 'package:skystream/features/search/presentation/search_bar_layout.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/search_fakes.dart';
import 'support/search_bar_support.dart';

final _l10n = AppLocalizationsEn();

/// A TV's text entry that answers [value].
class _Entry implements TvTextEntry {
  _Entry(this.value);

  final String value;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async => value;
}

/// A host in the screen's place: it keeps the field's controller and node, as
/// the screen does, and notes each submit the bar hands it.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final field = TextEditingController();
  final focus = FocusNode(debugLabel: 'host field');

  /// The texts the bar's onSubmit was called with, in order.
  final submitted = <String>[];

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InitialFocus(
    stopId: 'search-field',
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: SearchQueryBar(
        field: field,
        focus: focus,
        onSubmit: submitted.add,
      ),
    ),
  );
}

/// The card titled [title].
Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

/// The boxes of the bar's parts that are there, in the order of their stops.
List<Rect> _parts(WidgetTester tester) => [
  tester.getRect(findStop('search-field')),
  for (final stop in ['search-scope', 'search-provider'])
    if (findStop(stop).evaluate().isNotEmpty) tester.getRect(barPill(stop)),
];

/// How many lines the bar has: whether its pills stand under the field.
int _lines(WidgetTester tester) {
  final [field, ...pills] = _parts(tester);
  final under = {for (final pill in pills) pill.top >= field.bottom};
  expect(under, hasLength(1), reason: 'the pills share a line');
  return under.single ? 2 : 1;
}

/// The ids of the stops built in the bar's group, `search-bar`, in the
/// tree's order, a hidden × among them.
List<String> _barStops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: groupOf('search-bar', FocusGroupKind.row),
      matching: find.byType(FocusStop, skipOffstage: false),
      skipOffstage: false,
    ),
  ))
    stop.id,
];

/// Sends Tab, as a keyboard does.
Future<void> _tab(WidgetTester tester) async {
  await tester.sendKeyEvent(
    LogicalKeyboardKey.tab,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.tab,
  );
  await tester.pump();
}

/// Sends Shift+Tab, as a keyboard does.
Future<void> _shiftTab(WidgetTester tester) async {
  await tester.sendKeyDownEvent(
    LogicalKeyboardKey.shiftLeft,
    platform: 'android',
  );
  await _tab(tester);
  await tester.sendKeyUpEvent(
    LogicalKeyboardKey.shiftLeft,
    platform: 'android',
  );
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  final zeta = skyEntry('com.zeta', name: 'Zeta');
  final nimbus = csEntry('Nimbus');
  // A long name, cut wherever it is short of room.
  final long = csEntry('Nimbus Streams Unlimited');
  final live = skyEntry('com.live', name: 'Lumen', kinds: liveKinds);
  final both = viewOf([zeta, nimbus, long, live]);

  // -- Its lines ---------------------------------------------------------------

  testWidgets('the field and its pills have one line where the field keeps 240 '
      'dp, and two on an upright phone and where it would not; a pick changes '
      'no line', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const phone = FormFactorPreset.phonePortrait;
    const turned = FormFactorPreset.phoneLandscape;
    const tablet = FormFactorPreset.tabletPortrait;
    const desktop = FormFactorPreset.desktop;
    // The lines at a text scale of 1, with the first pill.
    for (final (preset, size, lines) in [
      (phone, const Size(320, 640), 2),
      (phone, const Size(390, 844), 2),
      (turned, const Size(640, 360), 2),
      (turned, const Size(844, 390), 1),
      (tablet, const Size(834, 1194), 1),
      (desktop, const Size(1024, 700), 1),
      (desktop, const Size(1440, 900), 1),
      // The narrowest a desktop window may be.
      (desktop, const Size(360, 700), 2),
    ]) {
      for (final (locale, scale) in [
        (null, 1.0),
        (null, 2.0),
        (const Locale('ar'), 1.0),
      ]) {
        for (final view in [
          both,
          viewOf([zeta, long]),
        ]) {
          final where =
              '${size.width}x${size.height}, ${scale}x, '
              '${locale ?? 'en'}, ${view.providers.length} providers';
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pumpSearchBar(
            tester,
            views: Stream.value(view),
            preset: preset,
            locale: locale,
          );
          await sizeWindow(tester, preset, size);
          final kinds = view == both;
          final counts = <int>[];
          for (final chosen in [null, long, zeta]) {
            barController(tester).chooseProvider(chosen);
            await tester.pump();
            final reason = '$where, ${chosen?.name ?? 'all'}';
            expect(tester.takeException(), isNull, reason: reason);
            final bar = tester.getRect(find.byType(SearchQueryBar));
            final parts = _parts(tester);
            expect(parts, hasLength(kinds ? 3 : 2), reason: reason);
            counts.add(_lines(tester));
            final [field, ...pills] = parts;
            for (final part in parts) {
              expect(
                bar.inflate(0.5).expandToInclude(part),
                bar.inflate(0.5),
                reason: '$reason: $part lies in the bar',
              );
            }
            // From the start on, a gap between two of a line.
            final rtl = locale != null;
            final line = [if (counts.last == 1) field, ...pills];
            for (var n = 1; n < line.length; n++) {
              expect(
                rtl
                    ? line[n - 1].left - line[n].right
                    : line[n].left - line[n - 1].right,
                moreOrLessEquals(8, epsilon: 0.01),
                reason: reason,
              );
            }
            if (counts.last == 1) {
              expect(
                field.width,
                greaterThanOrEqualTo(kSearchFieldLeast - 0.01),
                reason: reason,
              );
              // To the bar's end.
              expect(
                rtl ? line.last.left : line.last.right,
                moreOrLessEquals(rtl ? bar.left : bar.right, epsilon: 0.01),
                reason: reason,
              );
            } else {
              expect(field.width, bar.width, reason: reason);
              expect(
                rtl ? pills.first.right : pills.first.left,
                moreOrLessEquals(rtl ? bar.right : bar.left, epsilon: 0.01),
                reason: reason,
              );
            }
          }
          expect(counts.toSet(), hasLength(1), reason: '$where: $counts');
          if (kinds && scale == 1) {
            expect(counts.first, lines, reason: where);
          }
        }
      }
    }
  });

  testWidgets('the pills come to the field\'s line at the width that holds 240 '
      'dp, the wider of Movies & Shows and Live TV, All providers and two '
      'gaps', (tester) async {
    await pumpSearchBar(
      tester,
      views: Stream.value(both),
      preset: FormFactorPreset.desktop,
    );
    final spacing = tester.element(find.byType(SearchQueryBar)).nf.spacing;
    double wide(String stop) => tester.getSize(barPill(stop)).width;
    final titles = wide('search-scope');
    final all = wide('search-provider');
    barController(tester).chooseLive(live: true);
    await tester.pump();
    final channels = wide('search-scope');
    expect(channels, isNot(titles));
    final least = 240 + math.max(titles, channels) + all + 2 * spacing.s8;
    for (final (width, lines) in [(least - 1, 2), (least + 1, 1)]) {
      await sizeWindow(
        tester,
        FormFactorPreset.desktop,
        Size(width + 2 * spacing.gutter, 900),
      );
      expect(
        tester.getSize(find.byType(SearchQueryBar)).width,
        moreOrLessEquals(width, epsilon: 0.01),
      );
      for (final live in [true, false]) {
        barController(tester).chooseLive(live: live);
        await tester.pump();
        expect(_lines(tester), lines, reason: '$width, live: $live');
      }
    }
    // Without the first pill the line holds its room too.
    await sizeWindow(
      tester,
      FormFactorPreset.desktop,
      Size(least - titles + 2 * spacing.gutter, 900),
    );
    expect(_lines(tester), 2);
  });

  testWidgets("on one line a long name has what the field's 240 dp leave, and "
      'a third of the bar at most', (tester) async {
    for (final narrow in [true, false]) {
      await pumpSearchBar(
        tester,
        views: Stream.value(viewOf([zeta, csEntry('Nimbus ' * 8), live])),
        preset: FormFactorPreset.desktop,
      );
      if (narrow) {
        // The narrowest window whose bar is one line: the case before this one.
        final spacing = tester.element(find.byType(SearchQueryBar)).nf.spacing;
        final [_, kind, all] = _parts(tester);
        final least = kSearchFieldLeast + kind.width + all.width;
        await sizeWindow(
          tester,
          FormFactorPreset.desktop,
          Size(least + 2 * spacing.s8 + 1 + 2 * spacing.gutter, 900),
        );
      }
      barController(tester).chooseProvider(barState(tester).providers[1]);
      await tester.pump();
      final bar = tester.getRect(find.byType(SearchQueryBar));
      final [field, _, provider] = _parts(tester);
      expect(_lines(tester), 1);
      expect(provider.width, lessThanOrEqualTo(bar.width / 3 + 0.01));
      expect(field.width, greaterThanOrEqualTo(240 - 0.01));
      expect(
        provider.width < bar.width / 3 - 1,
        // The kit's own most ends it in a wide bar, the field in a narrow one.
        isTrue,
      );
      if (narrow) {
        expect(field.width, moreOrLessEquals(240, epsilon: 0.01));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets("on the pills' own line each has what it needs, and two that "
      "don't fit share it, cut and heard whole", (tester) async {
    // Disposed in a finally block, not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    final semantics = tester.ensureSemantics();
    try {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await pumpSearchBar(tester, views: Stream.value(both));
      await sizeWindow(
        tester,
        FormFactorPreset.phonePortrait,
        const Size(320, 640),
      );
      barController(tester).chooseProvider(long);
      await tester.pump();
      var [_, kind, provider] = _parts(tester);
      expect(kind.width, moreOrLessEquals(provider.width, epsilon: 0.01));
      expect(kind.width, greaterThanOrEqualTo(96));
      for (final stop in ['search-scope', 'search-provider']) {
        final box = tester.renderObject<RenderBox>(barPill(stop));
        expect(
          box.size.width,
          lessThan(box.getMaxIntrinsicWidth(double.infinity)),
          reason: stop,
        );
      }
      expect(
        tester.getSemantics(findStop('search-scope')),
        isSemantics(
          label: 'Search in: ${_l10n.searchMoviesAndShows}',
          isButton: true,
        ),
      );
      expect(
        tester.getSemantics(findStop('search-provider')),
        isSemantics(
          label: 'Search in: Only Nimbus Streams Unlimited',
          isButton: true,
          hasTapAction: true,
        ),
      );

      // Live TV needs less than half, and leaves the rest to the name.
      tester.platformDispatcher.textScaleFactorTestValue = 1;
      barController(tester).chooseLive(live: true);
      await tester.pump();
      [_, kind, provider] = _parts(tester);
      final whole = tester
          .renderObject<RenderBox>(barPill('search-scope'))
          .getMaxIntrinsicWidth(double.infinity);
      expect(kind.width, moreOrLessEquals(whole, epsilon: 0.01));
      final bar = tester.getRect(find.byType(SearchQueryBar));
      expect(provider.right, moreOrLessEquals(bar.right, epsilon: 0.01));

      // Whole, both of them, on the usual phone.
      barController(tester)
        ..chooseLive(live: false)
        ..chooseProvider(null);
      await sizeWindow(
        tester,
        FormFactorPreset.phonePortrait,
        const Size(390, 844),
      );
      for (final stop in ['search-scope', 'search-provider']) {
        final box = tester.renderObject<RenderBox>(barPill(stop));
        expect(
          box.size.width,
          moreOrLessEquals(
            box.getMaxIntrinsicWidth(double.infinity),
            epsilon: 0.01,
          ),
          reason: '$stop at 390 dp',
        );
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("the bar's intrinsic widths agree with its lines: at its least "
      'each pill keeps its least, and at its most each is whole', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      await pumpSearchBar(tester, views: Stream.value(both), preset: preset);
      final gutter = tester
          .element(find.byType(SearchQueryBar))
          .nf
          .spacing
          .gutter;
      final box = tester.renderObject<RenderBox>(find.byType(SearchQueryBar));
      for (final (end, width) in [
        ('least', box.getMinIntrinsicWidth(double.infinity)),
        ('most', box.getMaxIntrinsicWidth(double.infinity)),
      ]) {
        final reason = '${preset.name}, at its $end, $width dp';
        await sizeWindow(tester, preset, Size(width + 2 * gutter, 700));
        expect(tester.takeException(), isNull, reason: reason);
        expect(
          box.size.height,
          moreOrLessEquals(box.getMaxIntrinsicHeight(width), epsilon: 0.01),
          reason: reason,
        );
        for (final stop in ['search-scope', 'search-provider']) {
          final pill = tester.renderObject<RenderBox>(barPill(stop));
          expect(
            pill.size.width,
            greaterThanOrEqualTo(
              (end == 'least'
                      ? pill.getMinIntrinsicWidth(double.infinity)
                      : pill.getMaxIntrinsicWidth(double.infinity)) -
                  0.01,
            ),
            reason: '$reason: $stop',
          );
        }
      }
    }
  });

  // -- Its field ---------------------------------------------------------------

  testWidgets("the field's × shows while it holds text; it empties the field, "
      'keeps focus in it and leaves the results as they are', (tester) async {
    // Disposed in a finally block, not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    final semantics = tester.ensureSemantics();
    try {
      final sources = FakeSearchSources();
      final alpha = skyEntry('com.alpha', name: 'Alpha');
      final told = await pumpSearchBar(
        tester,
        sources: sources,
        views: Stream.value(viewOf([alpha])),
      );
      // Built from the start, hidden and unable to take focus with no text.
      expect(findStop('search-field.clear'), findsNothing);
      expect(findStop('search-field.clear', skipOffstage: false), findsOne);
      expect(stopNode('search-field.clear')?.canRequestFocus, isNot(isTrue));

      await tester.enterText(barField, 'dune');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      sources.searchOf(alpha).answer(['Dune']);
      await tester.pump();
      expect(_card('Dune'), findsOne);
      expect(findStop('search-field.clear'), findsOne);
      expect(
        tester.getSemantics(findStop('search-field.clear')),
        isSemantics(label: 'Clear search', isButton: true, hasTapAction: true),
      );

      // A tap, with focus in the field (the submit's action took it away):
      // the field empties, the controller hears it, and focus stays in the
      // field, the screen's node.
      final bar = barOf(tester);
      expect(bar.focus.hasPrimaryFocus, isFalse);
      await tester.showKeyboard(barField);
      expect(bar.focus.hasPrimaryFocus, isTrue);
      await tester.tap(findStop('search-field.clear'));
      await tester.pump();
      expect(bar.field.text, isEmpty);
      expect(told.texts, ['dune', '']);
      expect(bar.focus.hasPrimaryFocus, isTrue);
      expectFocus('search-field');
      // The × goes with the text.
      await tester.pump();
      expect(findStop('search-field.clear'), findsNothing);
      // The results are as they were: the holder's query, its sections, and
      // nothing asked again.
      expect(barContainer(tester).read(searchResultsProvider).query, 'dune');
      expect(barState(tester).query, 'dune');
      expect(barState(tester).panel.text, '');
      expect(_card('Dune'), findsOne);
      expect(sources.asked, [alpha.id]);
      expect(told.submits, ['dune']);

      // By keys on a desktop: Tab reaches the × after the field, and Enter
      // empties the field and gives focus back to it.
      final keyed = FakeSearchSources();
      final keyedTold = await pumpSearchBar(
        tester,
        sources: keyed,
        views: Stream.value(viewOf([alpha])),
        preset: FormFactorPreset.desktop,
      );
      await tabTo(tester, 'search-field');
      await tester.enterText(barField, 'dune');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      keyed.searchOf(alpha).answer(['Dune']);
      await tester.pump();
      await tabTo(tester, 'search-field');
      await _tab(tester);
      expectFocus('search-field.clear');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      final desktop = barOf(tester);
      expect(desktop.field.text, isEmpty);
      expect(keyedTold.texts, ['dune', '']);
      expect(desktop.focus.hasPrimaryFocus, isTrue);
      expectFocus('search-field');
      expect(barContainer(tester).read(searchResultsProvider).query, 'dune');
      expect(_card('Dune'), findsOne);
      expect(keyed.asked, [alpha.id]);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("typing writes the screen's field controller and tells the "
      'controller through setText; a submit goes through onSubmit; nothing '
      'the controller does writes the field', (tester) async {
    // Nuvio's entry left out, so the controller makes a new list of
    // providers for each state, which a keystroke makes.
    final sources = FakeSearchSources()..canSearchTmdb = false;
    final tmdb = KeylessTmdb();
    final told = await pumpSearchBar(
      tester,
      sources: sources,
      views: Stream.value(viewOf([zeta, nuvioEntry, nimbus])),
      tmdb: tmdb,
      screen: const _Host(),
    );
    final host = tester.state<_HostState>(find.byType(_Host));
    final bar = barOf(tester);
    expect(bar.field, same(host.field));
    expect(bar.focus, same(host.focus));
    final editable = tester.widget<EditableText>(barField);
    expect(editable.controller, same(host.field));
    expect(editable.focusNode, same(host.focus));

    // Ten keystrokes: each written to the host's controller and told once,
    // through setText, and none builds the bar again.
    final pill = tester.widget<NfPickerPill>(barPill('search-provider'));
    const typed = 'dune: part';
    final texts = [
      for (var n = 1; n <= typed.length; n++) typed.substring(0, n),
    ];
    expect(texts, hasLength(10));
    List<SearchableProvider>? before;
    for (final text in texts) {
      await tester.enterText(barField, text);
      await tester.pump();
      expect(host.field.text, text);
      final state = barState(tester);
      expect(state.panel.text, text);
      if (before != null) {
        expect(identical(state.providers, before), isFalse);
      }
      before = state.providers;
      expect(
        tester.widget<NfPickerPill>(barPill('search-provider')),
        same(pill),
        reason: 'a keystroke builds the bar not again',
      );
    }
    expect(told.texts, texts);
    expect(told.submits, isEmpty);
    expect(tmdb.adapter.calls, isEmpty, reason: 'no key: TMDB is not asked');

    // A submit, by the keyboard's key, is the host's: the bar submits nothing
    // itself.
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(host.submitted, ['dune: part']);
    expect(told.submits, isEmpty);

    // A fill writes the field, then tells the controller: told once.
    final container = barContainer(tester);
    final controller = container.read(searchScreenControllerProvider.notifier);
    host.field.text = 'arrival';
    controller.setText('arrival');
    await tester.pump();
    expect(told.texts, [...texts, 'arrival']);

    // What the controller does writes nothing into the field: a text, a
    // query, a restore and a choice.
    controller.setText('from the controller');
    await tester.pump();
    expect(barState(tester).panel.text, 'from the controller');
    controller.submit('blade runner');
    await tester.pump();
    controller.restore('heat');
    controller.chooseProvider(nimbus);
    await tester.pump();
    expect(barState(tester).query, 'blade runner');
    expect(barState(tester).choice, onlyOf(nimbus));
    expect(host.field.text, 'arrival');
    expect(tmdb.adapter.calls, isEmpty);

    // OK on a TV: the entry's text is written to the host's controller, told
    // once, and submitted through onSubmit.
    final tvTold = await pumpSearchBar(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf([zeta])),
      preset: FormFactorPreset.tv,
      screen: TvTextEntryScope(entry: _Entry('dune'), child: const _Host()),
    );
    final tv = tester.state<_HostState>(find.byType(_Host));
    expectFocus('search-field');
    await press(tester, 'O');
    await tester.pump();
    expect(tv.field.text, 'dune');
    expect(tvTold.texts, ['dune']);
    expect(tv.submitted, ['dune']);
    expect(tvTold.submits, isEmpty);
  });

  // -- Its pills ---------------------------------------------------------------

  testWidgets('the first pill offers Movies & Shows and Live TV, each with its '
      'glyph, the current one checked; a pick asks that kind', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final told = await pumpSearchBar(
        tester,
        views: Stream.value(both),
        preset: FormFactorPreset.desktop,
      );
      expect(pillLabel(tester, 'search-scope'), _l10n.searchMoviesAndShows);
      expect(
        tester.getSemantics(findStop('search-scope')),
        isSemantics(
          label: 'Search in: ${_l10n.searchMoviesAndShows}',
          isButton: true,
          hasTapAction: true,
        ),
      );

      // Focus in the field, and a tap on the pill, which takes none: the menu,
      // a popover here, opens under the pill all the same.
      await tester.enterText(barField, 'du');
      await tester.pump();
      expect(barOf(tester).focus.hasPrimaryFocus, isTrue);
      Future<List<NfMenuRow>> open() async {
        await tester.tap(findStop('search-scope'));
        await tester.pumpAndSettle();
        return [
          for (final index in [0, 1]) tester.widget<NfMenuRow>(menuRow(index)),
        ];
      }

      var rows = await open();
      final pill = tester.getRect(findStop('search-scope'));
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      expect(popover.top, greaterThanOrEqualTo(pill.bottom));
      expect(popover.left, lessThan(pill.right));
      expect(popover.right, greaterThan(pill.left));
      expect(
        [for (final row in rows) (row.label, row.icon, row.selected)],
        [
          (_l10n.searchMoviesAndShows, NfIcons.film, true),
          ('Live TV', NfIcons.live, false),
        ],
      );
      expect(menuRow(2), findsNothing);

      // Esc closes it, changing nothing, and focus goes back where it was.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(barOf(tester).focus.hasPrimaryFocus, isTrue);
      expect(told.lives, isEmpty);

      await open();
      await tester.tap(menuRow(1));
      await tester.pumpAndSettle();
      expect(told.lives, [true]);
      expect(barState(tester).choice, const SearchChoice(live: true));
      final chosen = tester.widget<NfPickerPill>(barPill('search-scope'));
      expect((chosen.label, chosen.icon), ('Live TV', NfIcons.live));
      expect(
        tester.getSemantics(findStop('search-scope')),
        isSemantics(label: 'Search in: Live TV', isButton: true),
      );
      rows = await open();
      expect([for (final row in rows) row.selected], [false, true]);
      await tester.tap(menuRow(0));
      await tester.pumpAndSettle();
      expect(told.lives, [true, false]);
      expect(barState(tester).choice, const SearchChoice());
      expect(told.providers, isEmpty);

      // A sheet on a phone.
      await pumpSearchBar(tester, views: Stream.value(both));
      await open();
      expect(find.byType(NfSheetSurface), findsOne);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('read from right to left, a tap on a pill reaches the pill drawn '
      'there', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      final told = await pumpSearchBar(
        tester,
        views: Stream.value(both),
        preset: preset,
        locale: const Locale('ar'),
      );
      final [field, kind, provider] = _parts(tester);
      expect(provider.right, lessThan(kind.left), reason: preset.name);
      expect(kind.right, lessThanOrEqualTo(field.right), reason: preset.name);
      await tester.tapAt(kind.center);
      await tester.pumpAndSettle();
      await tester.tap(menuRow(1));
      await tester.pumpAndSettle();
      expect(told.lives, [true], reason: preset.name);
      await tester.tapAt(tester.getRect(barPill('search-provider')).center);
      await tester.pumpAndSettle();
      expect(pickerList, findsOneWidget, reason: preset.name);
    }
  });

  testWidgets('the first pill is there while films and live channels both have '
      'providers, and through a start or an update of the live ones', (
    tester,
  ) async {
    final views = StreamController<SearchableProviders>();
    addTearDown(views.close);
    Future<void> give(List<SearchableProvider> entries) async {
      views.add(viewOf(entries));
      await tester.pump();
      await tester.pump();
    }

    await pumpSearchBar(tester, views: views.stream);
    final kind = findStop('search-scope', skipOffstage: false);
    // Before the providers are known the provider pill has its place.
    expect(kind, findsNothing);
    expect(pillLabel(tester, 'search-provider'), 'All providers');
    final place = tester.getRect(barPill('search-provider'));

    await give([zeta, nimbus]);
    expect(kind, findsNothing);
    expect(tester.getRect(barPill('search-provider')), place);
    await give([live]);
    expect(kind, findsNothing, reason: 'live channels alone');

    await give([zeta, live]);
    expect(kind, findsOne);
    barController(tester).chooseLive(live: true);
    await tester.pump();
    // The live one loads again, as in an update: nothing tells its kinds.
    await give([
      zeta,
      skyEntry('com.live', name: 'Lumen', state: SearchableState.pending),
    ]);
    expect(pillLabel(tester, 'search-scope'), 'Live TV');
    await give([zeta, live]);
    expect(pillLabel(tester, 'search-scope'), 'Live TV');
    // It goes: nothing is left to choose, and films are asked again.
    await give([zeta]);
    expect(kind, findsNothing);
    expect(barState(tester).choice, const SearchChoice());

    // Nothing to search: neither pill.
    await give(const []);
    expect(_barStops(tester), ['search-field', 'search-field.clear']);

    // A provider that takes another name in an update is called by it.
    await give([zeta, nimbus]);
    barController(tester).chooseProvider(zeta);
    await give([skyEntry('com.zeta', name: 'Zeta Prime'), nimbus]);
    expect(pillLabel(tester, 'search-provider'), 'Only Zeta Prime');
  });

  testWidgets('while one provider is chosen its pill names it, through an '
      'update of its plugin too, and the first pill is off and keeps what it '
      'says', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final reason = preset.name;
        final views = StreamController<SearchableProviders>();
        addTearDown(views.close);
        final sub = skyEntry('com.nova', sub: 'kids', name: 'Nova Kids');
        final told = await pumpSearchBar(
          tester,
          views: views.stream,
          preset: preset,
        );
        views.add(viewOf([zeta, sub, live]));
        await tester.pump();
        await tester.pump();
        barController(tester).chooseLive(live: true);
        await tester.pump();

        // The picker at once, no menu before it.
        await tester.tap(findStop('search-provider'));
        await tester.pumpAndSettle();
        expect(pickerList, findsOne, reason: reason);
        await tester.tap(pickerRow(2));
        await tester.pumpAndSettle();
        expect(told.providers, ['Nova Kids'], reason: reason);
        expect(barState(tester).choice.live, isTrue, reason: 'kept');

        void chosen() {
          expect(
            pillLabel(tester, 'search-provider'),
            'Only Nova Kids',
            reason: reason,
          );
          expect(
            tester.getSemantics(findStop('search-provider')),
            isSemantics(
              label: 'Search in: Only Nova Kids',
              isButton: true,
              hasTapAction: true,
            ),
            reason: reason,
          );
          final off = tester.widget<NfPickerPill>(barPill('search-scope'));
          expect(off.label, 'Live TV', reason: reason);
          expect(off.onPressed, isNull, reason: reason);
          expect(
            stopNode('search-scope')?.canRequestFocus,
            isNot(isTrue),
            reason: reason,
          );
          expect(
            tester.getSemantics(findStop('search-scope')),
            isSemantics(
              label: 'Search in: Live TV',
              isButton: true,
              hasEnabledState: true,
              isEnabled: false,
            ),
            reason: reason,
          );
        }

        chosen();
        // Its plugin loads again: one entry for all of it stands meanwhile.
        views.add(
          viewOf([
            zeta,
            skyEntry('com.nova', state: SearchableState.pending),
            live,
          ]),
        );
        await tester.pump();
        await tester.pump();
        chosen();
        views.add(viewOf([zeta, sub, live]));
        await tester.pump();
        await tester.pump();
        chosen();

        // All of them again: the first pill can be pressed, and says the same.
        await tester.tap(findStop('search-provider'));
        await tester.pumpAndSettle();
        await tester.tap(pickerRow(0));
        await tester.pumpAndSettle();
        expect(told.providers, ['Nova Kids', null], reason: reason);
        final on = tester.widget<NfPickerPill>(barPill('search-scope'));
        expect(on.label, 'Live TV', reason: reason);
        expect(on.onPressed, isNotNull, reason: reason);
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("a choice made before a query is the next query's, and after one "
      'it narrows and widens the running query', (tester) async {
    final alpha = skyEntry('com.alpha', name: 'Alpha');
    final bravo = skyEntry('com.bravo', name: 'Bravo');
    final sources = FakeSearchSources();
    await pumpSearchBar(
      tester,
      sources: sources,
      views: Stream.value(viewOf([alpha, bravo, live])),
    );
    Future<void> pick(int index) async {
      await tester.tap(findStop('search-provider'));
      await tester.pumpAndSettle();
      await tester.tap(pickerRow(index));
      await tester.pumpAndSettle();
    }

    List<String> sections() => [
      for (final section in barState(tester).sections) section.provider.id,
    ];

    // Only Bravo, which asks nothing yet; the next query asks it alone.
    await pick(2);
    expect(sources.asked, isEmpty);
    await tester.enterText(barField, 'dune');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(sources.asked, [bravo.id]);
    expect(sections(), [bravo.id]);

    // All providers: films and shows of all, so not the live one.
    await pick(0);
    expect(sources.asked, [bravo.id, alpha.id]);
    expect(sections(), [alpha.id, bravo.id]);
    sources.searchOf(alpha).answer(['Dune']);
    await tester.pump();

    // Live TV asks the live one, and Movies & Shows brings the answers back.
    await tester.tap(findStop('search-scope'));
    await tester.pumpAndSettle();
    await tester.tap(menuRow(1));
    await tester.pumpAndSettle();
    expect(sources.asked, [bravo.id, alpha.id, live.id]);
    expect(sections(), [live.id]);
    await tester.tap(findStop('search-scope'));
    await tester.pumpAndSettle();
    await tester.tap(menuRow(0));
    await tester.pumpAndSettle();
    expect(sections(), [alpha.id, bravo.id]);
    expect(_card('Dune'), findsOne);
    expect(sources.asked, [bravo.id, alpha.id, live.id], reason: 'once each');
  });

  testWidgets("the bar's stops by keys on a desktop, and what each opens gives "
      'focus back', (tester) async {
    await pumpSearchBar(
      tester,
      views: Stream.value(both),
      preset: FormFactorPreset.desktop,
    );
    expect(_barStops(tester), [
      'search-field',
      'search-field.clear',
      'search-scope',
      'search-provider',
    ]);
    expect(groupOf('search-pills', FocusGroupKind.row), findsNothing);
    await tabTo(tester, 'search-field');
    await tester.enterText(barField, 'dune');
    await tester.pump();
    for (final stop in [
      'search-field.clear',
      'search-scope',
      'search-provider',
    ]) {
      await _tab(tester);
      expectFocus(stop);
    }

    // The picker: its field, then its rows in their list.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOne);
    expectFocus('search-picker.0');
    expect(
      find.ancestor(of: findStop('search-picker.1'), matching: pickerList),
      findsOne,
    );
    await press(tester, 'U');
    expectFocus('search-picker.field');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('search-provider');

    await _shiftTab(tester);
    expectFocus('search-scope');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expectFocus('menu.0');
    await press(tester, 'D');
    expectFocus('menu.1');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(barState(tester).choice.live, isTrue);
    expectFocus('search-scope');
  });

  testWidgets('under Reduce Motion the menu and the picker open at once', (
    tester,
  ) async {
    for (final (preset, menu, picker) in <(FormFactorPreset, Type, Type)>[
      (FormFactorPreset.desktop, NfPopoverSurface, NfDialogSurface),
      (FormFactorPreset.phonePortrait, NfSheetSurface, NfSheetSurface),
      (FormFactorPreset.tv, NfTvPanelSurface, NfTvPanelSurface),
    ]) {
      for (final reduceMotion in [true, false]) {
        await pumpSearchBar(
          tester,
          views: Stream.value(both),
          preset: preset,
          reduceMotion: reduceMotion,
        );
        for (final (stop, surface) in [
          ('search-scope', menu),
          ('search-provider', picker),
        ]) {
          await tester.tap(findStop(stop));
          await tester.pump();
          final first = tester.getRect(find.byType(surface));
          await tester.pumpAndSettle();
          final settled = tester.getRect(find.byType(surface));
          expect(
            first == settled,
            reduceMotion,
            reason: '${preset.name}, $stop, Reduce Motion $reduceMotion',
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
      }
    }
  });

  // -- On a TV, U3's band (plan 3T, Task 3T-5) --------------------------------

  // Ruling 3T-7, with Ruling 3T-2: a TV's bar is one plain row, the field at
  // the keyboard column's width with its × in it, the column's gap, then the
  // pills, tall, tvControlGap apart. It is measured from the bar's start in
  // this harness. On the page the bar starts at 88 dp, the shell's start inset
  // and the TV gutter, so the pills sit at 400 dp, which Task 3T-6's layout
  // case reads.
  testWidgets("on a TV the bar is U3's band: the field 276 dp wide with its "
      '×, then the pills from 312 dp, 44 dp tall and 12 dp apart', (
    tester,
  ) async {
    // Ruling 3T-2's four values.
    expect(
      [kU3ColumnWidth, kU3ColumnGap, kU3BandTop, kU3BandHeight],
      [276, 36, 24, 44],
    );
    for (final locale in [null, const Locale('ar')]) {
      for (final chosen in [null, long]) {
        final rtl = locale != null;
        final reason = '${rtl ? 'rtl' : 'ltr'}, ${chosen?.name ?? 'all'}';
        await pumpSearchBar(
          tester,
          views: Stream.value(both),
          preset: FormFactorPreset.tv,
          locale: locale,
        );
        barController(tester).chooseProvider(chosen);
        barOf(tester).field.text = 'dune';
        await tester.pump();
        expect(tester.takeException(), isNull, reason: reason);
        final bar = tester.getRect(find.byType(SearchQueryBar));
        final [field, kind, provider] = _parts(tester);
        final clear = tester.getRect(findStop('search-field.clear'));
        // Where a part starts, from the bar's start in the reading direction.
        double from(Rect part) =>
            rtl ? bar.right - part.right : part.left - bar.left;
        void near(double value, double target) => expect(
          value,
          moreOrLessEquals(target, epsilon: 0.01),
          reason: reason,
        );
        near(from(field), 0);
        near(field.width, 276);
        expect(field.expandToInclude(clear), field, reason: reason);
        near(from(kind), 312);
        near(from(provider) - from(kind) - kind.width, 12);
        near(bar.height, 44);
        for (final part in [field, kind, provider]) {
          near(part.height, 44);
          near(part.center.dy, bar.center.dy);
        }
      }
    }
  });

  // Ruling 3T-8, with plan 3I's decision 3: the field, its × while there is
  // text, then the pills, the first one skipped while it is off; and back the
  // same way, the pills' start edge going back along the bar, never past it.
  testWidgets('on a TV the remote goes field, ×, first pill, provider pill and '
      'back, past the first pill while a provider is chosen', (tester) async {
    for (final locale in [null, const Locale('ar')]) {
      final rtl = locale != null;
      // The end and the start directions, the screen's sides.
      final end = rtl ? 'L' : 'R';
      final start = rtl ? 'R' : 'L';
      await pumpSearchBar(
        tester,
        views: Stream.value(both),
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      Future<void> walk(List<String> stops) async {
        expectFocus('search-field');
        for (final stop in [...stops, stops.last]) {
          await press(tester, end);
          expectFocus(stop);
        }
        for (final stop in [...stops.reversed.skip(1), 'search-field']) {
          await press(tester, start);
          expectFocus(stop);
        }
      }

      await walk(['search-scope', 'search-provider']);
      barOf(tester).field.text = 'dune';
      await tester.pump();
      await walk(['search-field.clear', 'search-scope', 'search-provider']);
      barController(tester).chooseProvider(nimbus);
      await tester.pump();
      await walk(['search-field.clear', 'search-provider']);

      // The pills are a group of their own, which the results' Up enters: at
      // the first that is a stop.
      final pills = groupOf('search-pills', FocusGroupKind.row);
      expect(
        find.ancestor(
          of: pills,
          matching: groupOf('search-bar', FocusGroupKind.row),
        ),
        findsOne,
      );
      for (final (stop, inside) in [
        ('search-field', findsNothing),
        ('search-scope', findsOne),
        ('search-provider', findsOne),
      ]) {
        expect(
          find.ancestor(of: findStop(stop), matching: pills),
          inside,
          reason: stop,
        );
      }
      final engine = FocusEngine.of(
        tester.element(find.byType(SearchQueryBar)),
      );
      expect(engine.requestEntry(searchPillsGroup), isTrue);
      await tester.pump();
      expectFocus('search-provider');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('on a TV a pick leaves focus on the pill it was made from, by '
      'keys and by a pointer, and on the field where it was there', (
    tester,
  ) async {
    for (final locale in [null, const Locale('ar')]) {
      final end = locale == null ? 'R' : 'L';
      Future<BarTold> fresh() => pumpSearchBar(
        tester,
        views: Stream.value(both),
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      // By keys: Live TV, Nimbus, Zeta, then all of them.
      final keyed = await fresh();
      await press(tester, end);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('menu.0');
      await press(tester, 'D');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(keyed.lives, [true]);
      expectFocus('search-scope');
      await press(tester, end);
      for (final (keys, name, opensAt) in [
        ('DD', 'Nimbus', 'search-picker.0'),
        ('D', 'Zeta', 'search-picker.1'),
        ('U', null, 'search-picker.1'),
      ]) {
        expectFocus('search-provider');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expectFocus(opensAt);
        for (final key in keys.split('')) {
          await press(tester, key);
        }
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(keyed.providers.last, name);
        expectFocus('search-provider');
      }

      // By a pointer, as an air mouse picks: from the pill the remote had
      // focused, and from the field.
      for (final (presses, stop) in [
        (0, 'search-field'),
        (1, 'search-scope'),
        (2, 'search-provider'),
      ]) {
        final pointed = await fresh();
        for (var n = 0; n < presses; n++) {
          await press(tester, end);
        }
        expectFocus(stop);
        await tester.tap(findStop('search-scope'));
        await tester.pumpAndSettle();
        await tester.tap(menuRow(1));
        await tester.pumpAndSettle();
        expect(pointed.lives, [true]);
        expectFocus(stop);
        // The first pill goes off, so focus that was on it goes to the other.
        final after = stop == 'search-field' ? stop : 'search-provider';
        for (final index in [2, 0]) {
          await tester.tap(findStop('search-provider'));
          await tester.pumpAndSettle();
          await tester.tap(pickerRow(index));
          await tester.pumpAndSettle();
        }
        expect(pointed.providers, ['Nimbus', null]);
        if (stop != 'search-scope') expectFocus(after);
      }
      expect(tester.takeException(), isNull);
    }
  });

  // -- Goldens -----------------------------------------------------------------

  // The bar with a query in its field, so its × shows: with both kinds on every
  // device, right to left too, and with one provider chosen.
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (name, chosen, locale) in [
      ('ltr', null, null),
      ('rtl', null, const Locale('ar')),
      ('only', nimbus, null),
    ]) {
      testWidgets('golden: search bar, ${preset.name}, $name', (tester) async {
        await pumpSearchBar(
          tester,
          views: Stream.value(both),
          preset: preset,
          locale: locale,
        );
        barController(tester).chooseProvider(chosen);
        barOf(tester).field.text = 'dune';
        await tester.pump();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(SearchQueryBar),
          matchesGoldenFile('goldens/search_bar_${preset.name}_$name.png'),
        );
      }, skip: skipGoldens);
    }
  }
}

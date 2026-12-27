// An answered chip leads to its section (plan 3I, Task 3I-7b, decision 9): off
// a TV it is a button, and the list goes to where its section stands, which is
// its place among those that landed, built or not. A key's press takes focus
// along, and a screen reader goes on to the section's heading.
//
// Every provider and title is made up.
import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand;

import '../../support/app_golden.dart';
import 'support/held_screen.dart';
import 'support/held_search.dart';

/// The query whose [providers] all answered, the last in source order first,
/// but for those that [changed] has another section for.
SearchResultsState _landedBackwards(
  List<SearchableProvider> providers, {
  Map<SearchableProvider, SearchSection> changed = const {},
}) => heldQuery([
  for (final (at, entry) in providers.indexed)
    changed[entry] ??
        heldSection(
          entry,
          SearchSectionStatus.results,
          hits: 3,
          landed: providers.length - at,
        ),
]);

/// How far the section of [entry] is from the top of the results' view.
double _fromTop(WidgetTester tester, SearchableProvider entry) =>
    tester.getRect(heldSectionOf(entry)).top - tester.getRect(heldList).top;

String _chipStop(SearchableProvider entry) => 'search-chips.${entry.id}';
String _firstCard(SearchableProvider entry) => 'search-${entry.id}.0';

/// Brings the chip of [entry] into the band's view, the list left where it is,
/// and taps it.
Future<void> _tapChip(WidgetTester tester, SearchableProvider entry) async {
  final band = tester.state<ScrollableState>(
    find.descendant(
      of: find.byType(SearchChipsBand),
      matching: find.byType(Scrollable),
    ),
  );
  unawaited(
    band.position.ensureVisible(
      tester.renderObject(heldChip(entry)),
      alignment: 0.5,
    ),
  );
  await tester.pump();
  await tester.tap(findStop(_chipStop(entry)));
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  final providers = madeUpProviders(12);

  testWidgets('a tap glides to a section near by, by the order it landed in, '
      'and ends with its heading at the top of the view; focus stays', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      final why = preset.name;
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers),
        preset: preset,
      );
      // The second from the end in source order stands second.
      final entry = providers[providers.length - 2];
      final focused = focusedStopId();
      await _tapChip(tester, entry);
      await tester.pump(const Duration(milliseconds: 60));
      final under = heldPosition(tester).pixels;
      expect(under, greaterThan(0), reason: '$why: on its way');
      await tester.pump(const Duration(milliseconds: 60));
      expect(heldPosition(tester).pixels, greaterThan(under), reason: why);
      await tester.pumpAndSettle();
      expect(_fromTop(tester, entry), moreOrLessEquals(0), reason: why);
      expect(focusedStopId(), focused, reason: '$why: a tap moves no focus');
    }
  });

  testWidgets('a section more than two views away was never built: the list '
      'jumps to it, as it does to any with Reduce Motion', (tester) async {
    for (final (entry, reduced) in [
      (providers[3], false),
      (providers[10], true),
    ]) {
      final why = '${entry.name}, reduced: $reduced';
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers),
        reduceMotion: reduced,
      );
      if (!reduced) expect(heldSectionOf(entry), findsNothing, reason: why);
      await _tapChip(tester, entry);
      expect(_fromTop(tester, entry), moreOrLessEquals(0), reason: why);
      final at = heldPosition(tester).pixels;
      await tester.pump(const Duration(milliseconds: 200));
      expect(heldPosition(tester).pixels, at, reason: '$why: nothing moves on');
    }
  });

  testWidgets("a section at the list's end shows whole, as near the top as the "
      'end lets it', (tester) async {
    await pumpHeldSearch(
      tester,
      providers: providers,
      query: _landedBackwards(providers),
      preset: FormFactorPreset.desktop,
    );
    final last = providers.first;
    await _tapChip(tester, last);
    await tester.pumpAndSettle();
    final position = heldPosition(tester);
    expect(position.pixels, position.maxScrollExtent);
    expect(_fromTop(tester, last), greaterThan(0));
    expect(
      tester.getRect(heldSectionOf(last)).bottom,
      lessThanOrEqualTo(tester.getRect(heldList).bottom),
    );
  });

  testWidgets('it ends at the section too when an answer lands on the way, and '
      'when a section above goes', (tester) async {
    final entry = providers[providers.length - 3];
    for (final (what, changed) in [
      (
        'an answer lands',
        (
          before: {
            providers[0]: heldSection(
              providers[0],
              SearchSectionStatus.searching,
            ),
          },
          after: const <SearchableProvider, SearchSection>{},
        ),
      ),
      (
        'the first goes',
        (
          before: const <SearchableProvider, SearchSection>{},
          after: {
            providers.last: heldSection(
              providers.last,
              SearchSectionStatus.failed,
            ),
          },
        ),
      ),
    ]) {
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers, changed: changed.before),
      );
      await _tapChip(tester, entry);
      await tester.pump(const Duration(milliseconds: 80));
      expect(heldPosition(tester).pixels, greaterThan(0), reason: what);
      await holdSearch(
        tester,
        _landedBackwards(providers, changed: changed.after),
      );
      await tester.pumpAndSettle();
      expect(_fromTop(tester, entry), moreOrLessEquals(0), reason: what);
    }
  });

  testWidgets("a key's press takes focus to the section's first card, near by "
      'or far', (tester) async {
    for (final entry in [providers[10], providers[2]]) {
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers),
        preset: FormFactorPreset.desktop,
      );
      await focusHeld(tester, _chipStop(entry));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus(_firstCard(entry));
      final position = heldPosition(tester);
      expect(
        _fromTop(tester, entry),
        moreOrLessEquals(0),
        reason: '${entry.name}, at ${position.pixels}',
      );
    }
  });

  testWidgets("a mouse's click on the chip that a key had left focus on leaves "
      "focus there, and a key's press after it takes it along", (tester) async {
    await pumpHeldSearch(
      tester,
      providers: providers,
      query: _landedBackwards(providers),
      preset: FormFactorPreset.desktop,
    );
    // The last to answer in view: its section stands far down.
    final entry = providers[1];
    await focusHeld(tester, _chipStop(providers.first));
    await press(tester, 'R');
    expectFocus(_chipStop(entry));
    await tester.tap(findStop(_chipStop(entry)), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_fromTop(tester, entry), moreOrLessEquals(0));
    expectFocus(_chipStop(entry));

    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus(_firstCard(entry));
  });

  testWidgets("with a screen reader on, a chip's press has the reader go on to "
      "the section's heading, near by or far", (tester) async {
    final semantics = tester.ensureSemantics();
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        if (message case {'type': 'focus', 'nodeId': final id}) asked.add(id);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        null,
      ),
    );
    for (final (entry, reader) in [
      (providers[10], true),
      (providers[2], true),
      (providers[10], false),
    ]) {
      final why = '${entry.name}, reader: $reader';
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: reader);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers),
      );
      asked.clear();
      await _tapChip(tester, entry);
      await tester.pumpAndSettle();
      expect(_fromTop(tester, entry), moreOrLessEquals(0), reason: why);
      final heading = find.descendant(
        of: heldSectionOf(entry),
        matching: find.text(entry.name),
      );
      expect(asked, [if (reader) tester.getSemantics(heading).id], reason: why);
      if (reader) {
        expect(
          tester.getSemantics(heading).getSemanticsData().label,
          contains(entry.name),
          reason: why,
        );
      }
    }
    semantics.dispose();
  });

  testWidgets('another key on the way, or a list taken over, leaves focus to '
      'the person', (tester) async {
    final entry = providers[9];
    Future<void> start() async {
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _landedBackwards(providers),
        preset: FormFactorPreset.desktop,
      );
      await focusHeld(tester, _chipStop(entry));
      await press(tester, 'O');
      expect(heldPosition(tester).pixels, greaterThan(0));
    }

    await start();
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expectFocus(_chipStop(providers[10]));

    // The wheel stops the glide where it is.
    await start();
    heldPosition(tester).jumpTo(20);
    await tester.pumpAndSettle();
    expect(heldPosition(tester).pixels, 20);
    expectFocus(_chipStop(entry));
  });
}

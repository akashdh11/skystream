// Plan 4A (Task 4A-7a, §3 "Keys on TV"): the sources panel by keys: where the
// focus is as it opens, as links come and as there are none; the walk from the
// links to the header and back, one line at a time; and a keyboard's Esc, Tab
// and arrows.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show InputModality;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/presentation/sources_details.dart'
    show sourcesLineStop;

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _desktop = FormFactorPreset.desktop;
const _empty = StremioQueryOutcome.empty;

/// The stop of the link that is as high as [height] says.
String _link(WidgetTester tester, int height) {
  final card = tester
      .widgetList<SourceCard>(find.byType(SourceCard))
      .firstWhere((card) => card.row.height == height);
  return 'sources.${card.row.id}';
}

/// Links of each kind, so that there are several chips.
final _kinds = [at(1080), at(720), at(480), stremioTorrent(addonA)];

void main() {
  setUpAll(loadAppTestFonts);

  group('TV: it opens', () {
    testWidgets('on the first still card, whose place the best link takes, '
        'and the next better one', (tester) async {
      final page = await openPanel(tester);
      expectFocus('sources.waiting');
      await page.addons({addonA: linked, addonB: pending}, [at(720)]);
      await page.settle();
      expectFocus(_link(tester, 720));
      await page.addons(
        {addonA: linked, addonB: linked},
        [at(720), at(2160, by: addonB)],
      );
      await page.settle();
      expectFocus(_link(tester, 2160));
      await keys(tester, 'O');
      expect(page.picks.single!.picked.facts.height, 2160);
      expectFocus('opener');
    });

    testWidgets('and a link the person went to keeps the focus', (
      tester,
    ) async {
      final page = await openPanel(tester);
      await page.addons({addonA: linked, addonB: pending}, [at(1080), at(720)]);
      await page.settle();
      await keys(tester, 'D');
      final held = _link(tester, 720);
      expectFocus(held);
      final place = tester.getTopLeft(findStop(held));
      await page.addons(
        {addonA: linked, addonB: linked},
        [at(1080), at(720), at(2160, by: addonB), at(900, by: addonB)],
      );
      await page.settle();
      expectFocus(held);
      expect(tester.getTopLeft(findStop(held)), place);
    });
  });

  group('TV: with nothing found', () {
    testWidgets('the focus goes to Retry, from there to the still card, and '
        'then to the best link', (tester) async {
      final page = await openPanel(tester);
      await page.addons({addonA: _empty, addonB: _empty});
      await page.settle();
      expectFocus('sources-retry');
      await keys(tester, 'O');
      expect(page.calls.stremioCalls, hasLength(2));
      expectFocus('sources.waiting');
      await page.addons({addonA: linked, addonB: pending}, [at(720)]);
      await page.settle();
      expectFocus(_link(tester, 720));
      // Nobody has moved in this list, so it goes on to the better one.
      await page.addons(
        {addonA: linked, addonB: linked},
        [at(720), at(2160, by: addonB)],
      );
      await page.settle();
      expectFocus(_link(tester, 2160));
    });

    testWidgets('and nobody on, it goes to Extensions', (tester) async {
      final page = await openPanel(tester);
      page.calls.stremioCalls.single.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await page.calls.stremioCalls.single.close();
      await page.settle();
      expectFocus('sources-extensions');
    });

    testWidgets('and the only scraper without its password, it goes to '
        "Extensions too, and OK on the scraper's line asks nobody", (
      tester,
    ) async {
      final page = await openPanel(tester, nuvio: true);
      await page.addons({addonA: StremioQueryOutcome.empty});
      await page.scrapers(
        {scraperOne: NuvioRunOutcome.failed},
        const [],
        {scraperOne: ExtensionPasswordUnread(scraperOne, missing: true)},
      );
      await page.settle();
      expectFocus('sources-extensions');
      await keys(tester, 'RO');
      await page.settle();
      expect(find.text('Retry'), findsNothing);
      await keys(tester, 'D');
      expect(focusedStopId(), startsWith('sources-details.nuvio:'));
      await keys(tester, 'O');
      expect(page.calls.nuvioCalls, hasLength(1));
    });

    testWidgets('by the chips, it stays on the chip, and from Clear filters '
        'it goes to the links', (tester) async {
      final page = await openPanel(tester);
      await page.addons({addonA: linked}, [at(480), stremioTorrent(addonA)]);
      await page.settle();
      await keys(tester, 'U');
      expectFocus('sources-chip.1080p');
      await keys(tester, 'O');
      await keys(tester, 'RRO');
      expectFocus('sources-chip.direct');
      expect(find.byType(SourceCard), findsNothing);
      await keys(tester, 'D');
      expectFocus('sources-clear');
      await keys(tester, 'O');
      expect(find.byType(SourceCard), findsNWidgets(2));
      expect(focusedStopId(), startsWith('sources.'));
    });

    testWidgets('after Refresh it stays on Refresh', (tester) async {
      final page = await openPanel(tester);
      await page.addons({addonA: linked}, [at(720)]);
      await page.settle();
      await keys(tester, 'UUUR');
      expectFocus('sources-refresh');
      await keys(tester, 'O');
      expectFocus('sources-refresh');
      await page.addons({addonA: _empty});
      await page.settle();
      expectFocus('sources-refresh');
    });
  });

  testWidgets('TV: the walk from the first link to the header and back, one '
      'line at a time, by the chip used last', (tester) async {
    final page = await openPanel(tester);
    await page.addons({addonA: linked}, _kinds);
    await page.settle();
    final first = focusedStopId()!;
    await keys(tester, 'U');
    expectFocus('sources-chip.1080p');
    await keys(tester, 'RR');
    expectFocus('sources-chip.direct');
    await keys(tester, 'U');
    expectFocus('sources-details');
    await keys(tester, 'U');
    expectFocus('sources-search');
    // There is nothing above, and one other button.
    await keys(tester, 'U');
    expectFocus('sources-search');
    await keys(tester, 'R');
    expectFocus('sources-refresh');
    await keys(tester, 'R');
    expectFocus('sources-refresh');
    expect(findStop('sources-close'), findsNothing);
    await keys(tester, 'D');
    expectFocus('sources-details');
    await keys(tester, 'D');
    expectFocus('sources-chip.direct');
    await keys(tester, 'D');
    expectFocus(first);
    await keys(tester, 'U');
    expectFocus('sources-chip.direct');
    // From the row's first chip too, which has nothing right above it.
    await keys(tester, 'LL');
    expectFocus('sources-chip.1080p');
    await keys(tester, 'U');
    expectFocus('sources-details');
  });

  testWidgets('TV: while it searches, the walk goes from the still card to the '
      'header and back', (tester) async {
    await openPanel(tester);
    // A chip that doesn't go by what was found is there from the start.
    await keys(tester, 'U');
    expectFocus('sources-chip.1080p');
    await keys(tester, 'U');
    expectFocus('sources-details');
    await keys(tester, 'U');
    expectFocus('sources-refresh');
    await keys(tester, 'DD');
    expectFocus('sources-chip.1080p');
    await keys(tester, 'D');
    expectFocus('sources.waiting');
  });

  testWidgets('TV: when the chip with the focus goes, what is by it has it', (
    tester,
  ) async {
    final page = await openPanel(tester);
    final both = [at(1080), stremioTorrent(addonB)];
    await page.addons({addonA: linked, addonB: linked}, both);
    await page.settle();
    await keys(tester, 'U');
    await keys(tester, 'RRRO');
    expectFocus('sources-chip.torrent');
    // A chip that is on stays while a new search may still bring its links.
    await keys(tester, 'UURO');
    expectFocus('sources-refresh');
    await keys(tester, 'DD');
    expectFocus('sources-chip.torrent');
    await page.addons({addonA: linked, addonB: _empty}, [at(1080)]);
    await page.settle();
    expect(findStop('sources-chip.torrent'), findsNothing);
    expectFocus('sources-chip.1080p');
    expect(find.byType(SourceCard), findsOneWidget);
  });

  testWidgets('TV: Back closes it, and the focus is back where it was opened '
      'from', (tester) async {
    final page = await openPanel(tester);
    await keys(tester, 'B');
    expect(find.byType(SourceList), findsNothing);
    expect(page.picks, [null]);
    expectFocus('opener');
  });

  group('a keyboard', () {
    testWidgets('starts at the header, and goes on to the first link, and to a '
        'better one', (tester) async {
      final page = await openPanel(tester, preset: _desktop, byKey: true);
      expectFocus('sources-refresh');
      await page.addons({addonA: linked, addonB: pending}, [at(720)]);
      await page.settle();
      expectFocus(_link(tester, 720));
      await page.addons(
        {addonA: linked, addonB: linked},
        [at(720), at(2160, by: addonB)],
      );
      await page.settle();
      expectFocus(_link(tester, 2160));
    });

    testWidgets('that has moved is left where it is', (tester) async {
      final page = await openPanel(tester, preset: _desktop, byKey: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expectFocus('sources-close');
      await page.addons({addonA: linked}, [at(720)]);
      await page.settle();
      expectFocus('sources-close');
    });

    testWidgets('goes through all of it with Tab, from the top down', (
      tester,
    ) async {
      final page = await openPanel(tester, preset: _desktop, byKey: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await page.addons({addonA: linked}, [at(1080), at(720)]);
      await page.settle();
      expectFocus('sources-close');
      final walk = <String?>[];
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        walk.add(focusedStopId());
      }
      expect(walk.first, 'sources-details');
      expect(walk[1], startsWith('sources-chip.'));
      expect(walk.toSet(), hasLength(4));
    });

    testWidgets('closes it with Esc, from a button whose tooltip shows with '
        'the next one', (tester) async {
      Future<void> esc() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }

      final page = await openPanel(tester, preset: _desktop, byKey: true);
      expect(find.text('Refresh'), findsOneWidget);
      await esc();
      expect(find.text('Refresh'), findsNothing);
      expect(page.picks, isEmpty);
      await esc();
      expect(page.picks, [null]);
      expectFocus('opener');
      await page.open(byKey: true);
      await page.settle();
      await page.addons({addonA: linked}, [at(720)]);
      await page.settle();
      expectFocus(_link(tester, 720));
      await esc();
      expect(page.picks, [null, null]);
      expectFocus('opener');
    });

    testWidgets('goes from a Retry in Details to what is under it, since the '
        'button goes: the next Retry, then the chips', (tester) async {
      final page = await openPanel(tester, preset: _desktop, byKey: true);
      final late = {
        for (final addon in [addonB, cinema])
          addon: ExtensionTimedOut(addon.id, const Duration(seconds: 60)),
      };
      await page.addons(
        {
          addonA: linked,
          addonB: StremioQueryOutcome.failed,
          cinema: StremioQueryOutcome.failed,
        },
        [at(1080)],
        late,
      );
      await page.settle();
      final [first, second] = [
        for (final line in page.controller.state.details.finders)
          if (line.canRetry) sourcesLineStop(line),
      ];
      await keys(tester, 'UUODD');
      expectFocus(first);
      await keys(tester, 'O');
      expect(page.calls.stremioCalls, hasLength(2));
      expectFocus(second);
      await keys(tester, 'O');
      expect(page.calls.stremioCalls, hasLength(3));
      expectFocus('sources-chip.1080p');
    });
  });

  testWidgets('a finger gets no focus: a link that comes moves none', (
    tester,
  ) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
    );
    await page.addons({addonA: linked}, [at(720)]);
    await page.settle();
    expect(
      InputModality.of(tester.element(find.byType(SourceList))).focusVisible,
      isFalse,
    );
    expect(focusedStopId(), isNot(startsWith('sources.')));
  });
}

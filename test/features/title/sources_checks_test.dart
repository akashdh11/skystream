// Plan 4A (Task 4A-8b, 4A-R7): the sites that hold links back until they have
// checked who asks, in the sources panel: the app's one box of them, whose
// finder is asked again once a site cleared, and where the focus goes.
// What the box draws is `site_checks_box_test.dart`'s, and whom it asks again
// when is `search_checks_test.dart`'s.
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart' show CustomScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, showNfAlert;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/widgets/site_checks_box.dart';

import '../../support/app_golden.dart';
import '../../support/search_fakes.dart' show HostCheckStanding;
import 'support/sources_panel_support.dart';

const _phone = FormFactorPreset.phonePortrait;
const _failed = StremioQueryOutcome.failed;
const _site = 'films.test';
const _verify = 'sources-checks.verify';
const _sites = 'sources-checks.sites';

/// The check of [host] that the requests of [finders] have just met.
HostCheck _met(
  List<ExtensionId> finders, {
  String host = _site,
  HostCheckState state = HostCheckState.needsPerson,
}) => HostCheck(
  host: host,
  state: state,
  since: clock.now(),
  metAt: clock.now(),
  sources: {for (final finder in finders) finder.label},
);

/// Puts [check] in the place of its host's last one, and tells the panel.
Future<void> _put(PanelPage page, HostCheck check) async {
  page.checks
    ..put(check)
    ..emit();
  await page.settle();
}

/// The site of [check] has cleared.
Future<void> _clear(PanelPage page, HostCheck check) => _put(
  page,
  check.standing(state: HostCheckState.cleared, since: clock.now()),
);

/// A panel in which one add-on gave a link and the other met a site's check.
Future<(PanelPage, HostCheck)> _held(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.tv,
}) async {
  final page = await openPanel(tester, preset: preset);
  await page.addons({addonA: linked, addonB: _failed}, [at(1080)]);
  final check = _met([addonB.id]);
  await _put(page, check);
  return (page, check);
}

/// Opens what stands for a site's own page over the panel, by nobody's press.
Future<void> _openCheck(WidgetTester tester) => showNfAlert<void>(
  tester.element(find.byType(CustomScrollView).last),
  builder: (_) => NfAlert(
    title: _site,
    actions: [NfAlertAction(id: 'close', label: 'Close', onPressed: () {})],
  ),
);

void main() {
  setUpAll(loadAppTestFonts);

  final box = find.byType(SiteChecksBox);

  testWidgets('there is no box while nobody has met a check, nor for one that '
      'was met before the panel opened or by somebody it did not ask', (
    tester,
  ) async {
    final page = await openPanel(tester, preset: _phone);
    await page.addons({addonA: linked, addonB: _failed}, [at(1080)]);
    await page.settle();
    expect(box, findsNothing);
    final check = _met([addonB.id]);
    await _put(
      page,
      check.standing(metAt: clock.now().subtract(const Duration(hours: 1))),
    );
    expect(box, findsNothing);
    await _put(page, _met([stremioAddon('https://c.test/m.json', 'C').id]));
    expect(box, findsNothing);
    await _put(page, check);
    expect(box, findsOneWidget);
  });

  testWidgets('it stands right over the links, as wide as they are, and says '
      'whom the site holds back', (tester) async {
    await _held(tester, preset: _phone);
    final card = tester.getRect(find.byType(SourceCard).first);
    final rect = tester.getRect(box);
    expect((rect.left, rect.right), (card.left, card.right));
    expect(rect.bottom, lessThan(card.top));
    expect(
      rect.top,
      greaterThan(tester.getRect(findStop('sources-chip.1080p')).bottom),
    );
    expect(find.text('1 site needs you'), findsOneWidget);
    await tester.tap(findStop(_sites));
    await tester.pumpAndSettle();
    expect(find.textContaining(_site), findsWidgets);
    expect(find.textContaining('Addon B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('once the site clears by itself, whom it held back is asked '
      'again, once, and nobody else', (tester) async {
    final (page, check) = await _held(tester, preset: _phone);
    expect(page.calls.stremioCalls, hasLength(1));
    await _clear(page, check);
    expect(page.calls.stremioCalls, hasLength(2));
    expect(page.calls.stremioCalls.last.only, {addonB.id});
    // The counter is there again.
    expect(find.text('Asking add-ons… 1/2'), findsOneWidget);
    await page.addons({addonB: linked}, [at(720, by: addonB)]);
    await page.settle();
    expect(find.byType(SourceCard), findsNWidgets(2));
    page.checks.emit();
    await page.settle();
    expect(page.calls.stremioCalls, hasLength(2));
    // What became of the site stays there to read.
    expect(box, findsOneWidget);
    expect(find.text('1 cleared'), findsOneWidget);
  });

  testWidgets('the view that shows the site as cleared has whom it asks again '
      'in it: one view, not two', (tester) async {
    final (page, check) = await _held(tester, preset: _phone);
    final made = page.controller.debugViews;
    page.checks
      ..put(check.standing(state: HostCheckState.cleared, since: clock.now()))
      ..emit();
    await tester.pump();
    await tester.pump();
    expect(page.controller.debugViews, lessThanOrEqualTo(made + 1));
    expect(page.calls.stremioCalls, hasLength(2));
  });

  testWidgets('Verify shows the check at once, and what the person clears '
      'asks again', (tester) async {
    final (page, check) = await _held(tester, preset: _phone);
    await tester.tap(findStop(_verify));
    await tester.pump();
    expect(page.checks.verifyCalls, [_site]);
    expect(page.calls.stremioCalls, hasLength(1));
    page.checks
      ..put(check.standing(state: HostCheckState.cleared, since: clock.now()))
      ..answer(_site, cleared: true);
    await page.settle();
    expect(page.calls.stremioCalls.last.only, {addonB.id});
    expect(findStop(_verify), findsNothing);
  });

  testWidgets('a scraper that met a check is asked again as an add-on is', (
    tester,
  ) async {
    final page = await openPanel(tester, preset: _phone, nuvio: true);
    await page.addons({addonA: linked}, [at(1080)]);
    await page.scrapers({scraperOne: NuvioRunOutcome.empty});
    final check = _met([scraperOne]);
    await _put(page, check);
    expect(box, findsOneWidget);
    await _clear(page, check);
    expect(page.calls.nuvioCalls.last.only, {scraperOne});
    expect(page.calls.stremioCalls, hasLength(1));
  });

  testWidgets('Refresh begins with no site, and what cleared before it asks '
      'nobody', (tester) async {
    final (page, check) = await _held(tester, preset: _phone);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(findStop('sources-refresh'));
    await page.settle();
    expect(box, findsNothing);
    expect(page.calls.stremioCalls, hasLength(2));
    await page.addons({addonA: linked, addonB: _failed}, [at(1080)]);
    await _clear(page, check);
    expect(box, findsNothing);
    expect(page.calls.stremioCalls, hasLength(2));
  });

  group('Verify all', () {
    Future<PanelPage> two(WidgetTester tester) async {
      final page = await openPanel(tester, preset: _phone);
      await page.addons({addonA: _failed, addonB: _failed});
      page.checks.put(_met([addonA.id], host: 'one.test'));
      await _put(page, _met([addonB.id], host: 'two.test'));
      await tester.tap(find.text('Verify all'));
      await tester.pump();
      expect(page.checks.verifyCalls, ['one.test']);
      return page;
    }

    testWidgets('goes on to the next site', (tester) async {
      final page = await two(tester);
      page.checks.answer('one.test', cleared: false);
      await tester.pump();
      await tester.pump();
      expect(page.checks.verifyCalls, ['one.test', 'two.test']);
      page.checks.answer('two.test', cleared: false);
      await page.settle();
    });

    testWidgets('and not once the panel has closed', (tester) async {
      final page = await two(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
      page.checks.answer('one.test', cleared: false);
      await tester.pumpAndSettle();
      expect(page.checks.verifyCalls, ['one.test']);
    });
  });

  testWidgets('closing the panel ends it: nothing listens, waits or is asked '
      'any more', (tester) async {
    final (page, check) = await _held(tester, preset: _phone);
    expect(page.checks.listening, 1);
    await tester.tap(findStop('sources-close'));
    await tester.pumpAndSettle();
    expect(page.checks.listening, 0);
    page.checks.put(check.standing(state: HostCheckState.cleared));
    await tester.pumpAndSettle();
    expect(page.calls.stremioCalls, hasLength(1));
  });

  group('TV:', () {
    testWidgets('the box is the first stop up from the links, and Down from it '
        'goes to the first of them', (tester) async {
      await _held(tester);
      final first = focusedStopId()!;
      expect(first, startsWith('sources.'));
      await keys(tester, 'U');
      expect(focusedStopId(), startsWith('sources-checks.'));
      await keys(tester, 'U');
      expect(focusedStopId(), startsWith('sources-chip.'));
      await keys(tester, 'D');
      expect(focusedStopId(), startsWith('sources-checks.'));
      await keys(tester, 'D');
      expectFocus(first);
    });

    testWidgets('Verify keeps the focus, and as it goes the focus stays in '
        'the box', (tester) async {
      final (page, check) = await _held(tester);
      await keys(tester, 'U');
      if (focusedStopId() != _verify) await keys(tester, 'L');
      expectFocus(_verify);
      await keys(tester, 'O');
      expect(page.checks.verifyCalls, [_site]);
      expectFocus(_verify);
      page.checks
        ..put(check.standing(state: HostCheckState.cleared, since: clock.now()))
        ..answer(_site, cleared: true);
      await page.settle();
      expectFocus(_sites);
    });

    testWidgets('with no link at all the box is over the text that says so', (
      tester,
    ) async {
      final page = await openPanel(tester);
      await page.addons({addonA: _failed});
      await _put(page, _met([addonA.id]));
      expectFocus('sources-retry');
      await keys(tester, 'U');
      expect(focusedStopId(), startsWith('sources-checks.'));
    });

    // A check opens by itself, over whatever the person is on.
    for (final (what, answers, isHeld, stop) in [
      ('Verify, where nothing was found', false, true, _verify),
      ('Try again, where no site asks either', false, false, 'sources-retry'),
      ('the links, where some have come', true, true, null),
    ]) {
      testWidgets("what had the focus goes under a site's check: with that "
          'closed, the focus is on $what', (tester) async {
        final page = await openPanel(tester);
        expectFocus('sources.waiting');
        final check = _openCheck(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNot('sources.waiting'));

        await page.addons(
          {addonA: answers ? linked : _failed},
          [if (answers) at(1080)],
        );
        if (isHeld) await _put(page, _met([addonA.id]));
        await page.settle();
        expect(findStop('sources.waiting'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await check;
        if (stop != null) {
          expectFocus(stop);
        } else {
          expect(focusedStopId(), startsWith('sources.'));
        }
      });
    }

    testWidgets('and what is still there keeps it', (tester) async {
      await _held(tester);
      await keys(tester, 'UU');
      final had = focusedStopId()!;
      expect(had, startsWith('sources-chip.'));
      final check = _openCheck(tester);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await check;
      expectFocus(had);
    });
  });
}

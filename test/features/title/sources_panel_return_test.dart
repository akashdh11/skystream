// The sources panel under a page of Settings that lies over the title (line 2 of
// the 3.0.1 list), as it is come back to: who was switched on meanwhile is asked,
// nobody else is asked anew, what is there stays, and debrid that was set up
// counts. That the panel stays open below is sources_panel_press_test.dart's.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridSettingsProvider;
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsFoundProvider;
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/application/sources_debrid.dart'
    show sourcesDebridProvider;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'support/sources_panel_support.dart';

final _l10n = AppLocalizationsEn();

final _list = find.byType(SourceList, skipOffstage: false);

final _scraperThree = ExtensionIds.nuvio('https://repo.test/m.json', 's3');

/// A page of the app over everything, as Settings is, until what comes back is
/// called.
Future<Future<void> Function()> _cover(WidgetTester tester) async {
  final navigator = Navigator.of(tester.element(_list));
  unawaited(
    navigator.push(
      PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox.expand()),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(SourceList), findsNothing, reason: 'all of it is covered');
  return () async {
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  };
}

/// The links there are, by their heights.
List<int?> _heights(WidgetTester tester) => [
  for (final card in tester.widgetList<SourceCard>(find.byType(SourceCard)))
    card.row.height,
];

/// Says that no add-on is on.
Future<void> _nobodyOn(PanelPage page) async {
  final call = page.calls.stremioCalls.last
    ..send(const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons));
  await call.close();
}

/// Answers the tests of links that run.
Future<void> _test(WidgetTester tester, PanelPage page) async {
  for (var i = 0; i < 10 && page.probe.running.isNotEmpty; i++) {
    for (final test in page.probe.running) {
      test.answer(testWorks);
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  await page.settle();
}

void main() {
  testWidgets(
    'an add-on that was switched on meanwhile is asked on the return, '
    'and the links there are stay as they were',
    (tester) async {
      final page = await openPanel(
        tester,
        preset: FormFactorPreset.phonePortrait,
      );
      await page.addons({addonA: linked}, [at(1080)]);
      await _test(tester, page);
      final first = tester.widget<SourceCard>(find.byType(SourceCard)).row;

      final uncover = await _cover(tester);
      // One by one, as they are installed: nobody is asked under Settings.
      page.calls
        ..switchOn(addons: 1, ids: {addonA.id})
        ..switchOn(addons: 2, ids: {addonA.id, addonB.id});
      await tester.pumpAndSettle();
      expect(page.calls.stremioCalls, hasLength(1));

      await uncover();
      expect(page.calls.stremioCalls, hasLength(2), reason: 'asked once');
      final call = page.calls.stremioCalls.last;
      expect(call.only, {addonB.id});
      expect(call.again, isFalse);
      expect(
        tester.widget<SourceCard>(find.byType(SourceCard)).row.id,
        first.id,
        reason: 'the list stands while the new one is asked',
      );
      await page.addons({addonB: linked}, [at(720, by: addonB)]);
      await _test(tester, page);
      expect(_heights(tester), unorderedEquals([1080, 720]));
      expect(
        tester
            .widgetList<SourceCard>(find.byType(SourceCard))
            .map((card) => card.row)
            .firstWhere((row) => row.height == 1080)
            .id,
        first.id,
      );
    },
  );

  testWidgets('a scraper is asked too, where none was on before', (
    tester,
  ) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
    );
    await _nobodyOn(page);
    await page.settle();
    expect(page.calls.nuvioCalls, isEmpty);
    expect(findStop('sources-extensions'), findsOneWidget);

    final uncover = await _cover(tester);
    page.calls.switchOn(scrapers: 1, ids: {scraperOne});
    await uncover();
    expect(page.calls.nuvioCalls, hasLength(1));
    expect(
      page.calls.stremioCalls,
      hasLength(1),
      reason: 'nobody is new there',
    );
    await page.scrapers(
      {scraperOne: NuvioRunOutcome.links},
      [nuvioStream(scraperOne, 'https://n.test/k3y/1.mkv')],
    );
    await _test(tester, page);
    expect(find.byType(SourceCard), findsOneWidget);
    expect(findStop('sources-extensions'), findsNothing);
  });

  testWidgets('those that were switched off and are gone by the return: to add '
      'one', (tester) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
    );
    page.calls
      ..addons = 0
      ..others = const {ExtensionSystem.stremio: FindersOn.off};
    await _nobodyOn(page);
    await page.settle();
    expect(page.shows('Your providers are switched off'), isTrue);

    final uncover = await _cover(tester);
    page.calls.others = const {};
    await uncover();
    await page.settle();
    expect(page.shows('Your providers are switched off'), isFalse);
    expect(find.textContaining('Add one in Extensions'), findsOneWidget);
    expect(page.calls.stremioCalls, hasLength(1), reason: 'nobody is new');
  });

  testWidgets('nothing is asked again where nobody was switched on', (
    tester,
  ) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
      nuvio: true,
    );
    await page.addons({addonA: linked}, [at(1080)]);
    await page.scrapers({scraperOne: NuvioRunOutcome.empty});
    await _test(tester, page);
    final views = page.controller.debugViews;
    await (await _cover(tester))();
    expect(page.calls.stremioCalls, hasLength(1));
    expect(page.calls.nuvioCalls, hasLength(1));
    expect(page.controller.debugViews, views, reason: 'the list is as it was');
    expect(page.picks, isEmpty, reason: 'nothing plays');
  });

  // An install goes on without its page.
  testWidgets('one whose install ends after the return is asked then', (
    tester,
  ) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
    );
    await _nobodyOn(page);
    await page.settle();
    await (await _cover(tester))();
    expect(page.calls.stremioCalls, hasLength(1));

    page.calls.switchOn(addons: 1, ids: {addonA.id});
    await tester.pump(const Duration(seconds: 1));
    expect(page.calls.stremioCalls, hasLength(2));
    await page.addons({addonA: linked}, [at(1080)]);
    await _test(tester, page);
    expect(_heights(tester), [1080]);
    expect(findStop('sources-extensions'), findsNothing);
  });

  testWidgets('a scraper whose password was entered meanwhile is asked again, '
      'and nobody else', (tester) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
      nuvio: true,
    );
    await _nobodyOn(page);
    final container = ProviderScope.containerOf(tester.element(_list));
    final missing = container.read(nuvioPasswordsFoundProvider.notifier)
      ..take({scraperOne, scraperTwo});
    await page.scrapers(
      {
        scraperOne: NuvioRunOutcome.failed,
        scraperTwo: NuvioRunOutcome.failed,
        _scraperThree: NuvioRunOutcome.failed,
      },
      const [],
      {
        scraperOne: ExtensionPasswordUnread(scraperOne, missing: true),
        scraperTwo: ExtensionPasswordUnread(scraperTwo, missing: true),
        _scraperThree: ExtensionNeedsPerson(_scraperThree, 'three.test'),
      },
    );
    await page.settle();
    await (await _cover(tester))();
    expect(page.calls.nuvioCalls, hasLength(1), reason: 'none was entered');

    final uncover = await _cover(tester);
    missing.take({scraperTwo});
    await tester.pump();
    expect(page.calls.nuvioCalls, hasLength(1), reason: 'not under Settings');
    await uncover();
    expect(page.calls.nuvioCalls, hasLength(2));
    expect(page.calls.nuvioCalls.last.only, {scraperOne});
    expect(page.calls.stremioCalls, hasLength(1));
    await page.scrapers(
      {scraperOne: NuvioRunOutcome.links},
      [nuvioStream(scraperOne, 'https://n.test/k3y/1.mkv')],
    );
    await _test(tester, page);
    expect(find.byType(SourceCard), findsOneWidget);
    await (await _cover(tester))();
    expect(page.calls.nuvioCalls, hasLength(2), reason: 'it was asked once');
    expect(page.picks, isEmpty);
  });

  testWidgets('what was still asked goes on below, and shows on the return', (
    tester,
  ) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
    );
    final uncover = await _cover(tester);
    expect(page.calls.scopes.single.isCancelled, isFalse);
    await page.addons({addonA: linked}, [at(1080)]);
    await uncover();
    await _test(tester, page);
    expect(page.calls.stremioCalls, hasLength(1));
    expect(_heights(tester), [1080]);
  });

  testWidgets('debrid that was set up meanwhile has a torrent offered, and '
      'nothing plays or is saved by itself', (tester) async {
    final page = await openPanel(
      tester,
      preset: FormFactorPreset.phonePortrait,
      downloads: FakeTitleDownloads(),
    );
    await page.addons({addonA: linked}, [stremioTorrent(addonA), at(720)]);
    await _test(tester, page);
    SourceRow torrent() => tester
        .widgetList<SourceCard>(find.byType(SourceCard))
        .map((card) => card.row)
        .singleWhere((row) => row.height == 2160);
    expect(torrent().download.reason, "This kind can't be saved");

    final container = ProviderScope.containerOf(tester.element(_list));
    final uncover = await _cover(tester);
    container.read(debridSettingsProvider.notifier).state = const AsyncData(
      debridOn,
    );
    await tester.pump();
    await uncover();
    await page.settle();
    expect(torrent().download, SourceDownload.offered);
    expect(container.read(sourcesDebridProvider(page.request)), isNull);
    expect(page.debrid.asked, isEmpty);
    expect(page.downloads!.requests, isEmpty);
    expect(page.picks, isEmpty);
  });

  testWidgets(
    'a folder that nothing can be saved in leads to Network, over the '
    'panel',
    (tester) async {
      final page = await openPanel(
        tester,
        preset: FormFactorPreset.phonePortrait,
        downloads: FakeTitleDownloads()..refusal = DownloadStart.noPermission,
      );
      await page.addons({addonA: linked}, [at(720)]);
      await _test(tester, page);
      final row = tester.widget<SourceCard>(find.byType(SourceCard)).row;
      await tester.tap(findStop('sources.${row.id}.download'));
      await page.settle();
      await tester.tap(find.text(_l10n.downloadNow));
      await page.settle();
      await tester.tap(find.text('Open settings'));
      await page.settle();
      expect(page.navigator.pages, [SettingsPage.network]);
      expect(page.picks, isEmpty);
      expect(find.byType(SourceList), findsOneWidget);
    },
  );

  testWidgets("a TV's focus is where it was, or on the first link where that "
      'has gone', (tester) async {
    final page = await openPanel(tester);
    await _nobodyOn(page);
    await page.settle();
    await press(tester, 'D');
    expectFocus('sources-extensions');
    await (await _cover(tester))();
    expectFocus('sources-extensions');

    final uncover = await _cover(tester);
    page.calls.switchOn(addons: 1, ids: {addonB.id});
    await uncover();
    await page.addons({addonB: linked}, [at(1080, by: addonB)]);
    await _test(tester, page);
    expect(focusedStopId(), startsWith('sources.'));
  });
}

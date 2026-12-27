// Plan 4E (Task 4E-9; 4E-R9): a link is saved from the sources panel. Beside the
// links that play each has a button for it, and the panel stays; opened by
// "Download" the panel lists what can be saved, one press takes one, and it closes.
// sources_view_save_test.dart has which links those are.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;

const _began = 'Download started · Addon A · 1080p';

/// A panel whose search has ended with three links: the best, which is a file, a
/// torrent, and a file of 720 lines.
Future<PanelPage> _filled(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  SourcesPurpose purpose = SourcesPurpose.play,
  List<StremioStream>? links,
  SavedTogether? together,
  bool nuvio = false,
  Locale? locale,
  double scale = 1,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    purpose: purpose,
    downloads: FakeTitleDownloads(),
    together: together,
    nuvio: nuvio,
    locale: locale,
    scale: scale,
  );
  await page.addons({
    addonA: linked,
  }, links ?? [at(1080), stremioTorrent(addonA), at(720)]);
  await _tested(page);
  return page;
}

/// Every test of a link that runs ends well.
Future<void> _tested(PanelPage page) async {
  for (var i = 0; i < 10 && page.probe.running.isNotEmpty; i++) {
    for (final test in page.probe.running) {
      test.answer(testWorks);
    }
    await page.tester.pump(const Duration(milliseconds: 50));
  }
  await page.settle();
}

SourceRow _row(WidgetTester tester, int height) => tester
    .widgetList<SourceCard>(find.byType(SourceCard))
    .map((card) => card.row)
    .singleWhere((row) => row.height == height);

String _stop(WidgetTester tester, int height) =>
    'sources.${_row(tester, height).id}';

/// Presses the button at the end of the link [height] lines high, once the list
/// takes a press for what is there now.
Future<void> _save(WidgetTester tester, int height) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(findStop('${_stop(tester, height)}.download'));
  await tester.pump();
  await tester.pump();
}

/// Presses the link itself.
Future<void> _pick(WidgetTester tester, int height) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(findStop(_stop(tester, height)));
  await tester.pump();
  await tester.pump();
}

/// Lets a toast go.
Future<void> _quiet(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

void main() {
  setUpAll(loadAppTestFonts);

  group('beside the links that play', () {
    testWidgets('without downloads there is no button', (tester) async {
      final page = await openPanel(tester, preset: _phone);
      await page.addons({addonA: linked}, [at(1080)]);
      await _tested(page);
      expect(findStop('${_stop(tester, 1080)}.download'), findsNothing);
    });

    for (final preset in const [_phone, _desktop]) {
      testWidgets('a press saves the link, the panel stays, and the row shows '
          'how it goes (${preset.name})', (tester) async {
        final page = await _filled(tester, preset: preset);
        final answer = Completer<DownloadCheck>();
        page.downloads!.onCheck = (_) => answer.future;
        await _save(tester, 1080);
        expect(_row(tester, 1080).download, SourceDownload.checking);
        expect(find.text(_began), findsNothing);
        answer.complete(const DownloadCheck(bytes: 1200000000));
        await tester.pump();
        await tester.pump();
        expect(find.text(_began), findsOneWidget);
        expect(find.byType(SourceList), findsOneWidget);
        expect(page.picks, isEmpty);
        final request = page.downloads!.requests.single;
        expect(request.link!.url, endsWith('/1080.mkv'));
        expect(request.bytes, 1200000000);
        expect(
          _row(tester, 1080).download,
          const SourceDownload.begun(DownloadShown(DownloadLook.queued)),
        );
        page.put(
          const DownloadState(phase: DownloadPhase.running, progress: .37),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(
          _row(tester, 1080).download,
          const SourceDownload.begun(
            DownloadShown(DownloadLook.running, percent: 37),
          ),
        );
        expect(_row(tester, 720).download, SourceDownload.offered);
        expect(find.textContaining('Downloading 37%'), findsWidgets);
        // Deleted elsewhere, the link is offered again.
        page.put(null);
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(_row(tester, 1080).download, SourceDownload.offered);
        await _quiet(tester);
      });
    }

    testWidgets('a torrent has its button off, and a press does nothing', (
      tester,
    ) async {
      final page = await _filled(tester);
      expect(_row(tester, 2160).download.reason, "This kind can't be saved");
      await _save(tester, 2160);
      expect(page.downloads!.checked, isEmpty);
      expect(page.picks, isEmpty);
    });

    testWidgets('the same link pressed twice is asked about once, and another '
        'takes its place', (tester) async {
      final page = await _filled(tester);
      final answers = <Completer<DownloadCheck>>[];
      page.downloads!.onCheck = (_) =>
          (answers..add(Completer<DownloadCheck>())).last.future;
      await _save(tester, 1080);
      await _save(tester, 1080);
      expect(page.downloads!.checked, hasLength(1));
      await _save(tester, 720);
      expect(page.downloads!.checked, hasLength(2));
      expect(_row(tester, 1080).download, SourceDownload.offered);
      expect(_row(tester, 720).download, SourceDownload.checking);
      answers.first.complete(const DownloadCheck());
      await tester.pump();
      expect(page.downloads!.requests, isEmpty);
      answers.last.complete(const DownloadCheck());
      await tester.pump();
      await tester.pump();
      expect(page.downloads!.requests.single.link!.url, endsWith('/720.mkv'));
      await _quiet(tester);
    });

    testWidgets('a panel that closes while it checks starts nothing', (
      tester,
    ) async {
      final page = await _filled(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => answer.future;
      await _save(tester, 1080);
      await tester.tap(findStop('sources-close'));
      await tester.pump();
      answer.complete(const DownloadCheck());
      await tester.pumpAndSettle();
      expect(page.downloads!.requests, isEmpty);
      expect(page.picks, [null]);
      expect(find.text(_began), findsNothing);
    });

    testWidgets('a link that is picked to play ends the check of another', (
      tester,
    ) async {
      final page = await _filled(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => answer.future;
      await _save(tester, 1080);
      await _pick(tester, 720);
      answer.complete(const DownloadCheck());
      await tester.pumpAndSettle();
      expect(page.picks.single!.picked.facts.height, 720);
      expect(page.downloads!.requests, isEmpty);
    });

    testWidgets("one that can't be saved opens the dialog that says why; "
        '"Select another source" leads back to the list, where its button is '
        'off', (tester) async {
      final page = await _filled(tester);
      page.downloads!.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.linkExpired);
      await _save(tester, 1080);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
      expect(find.text('The link no longer works'), findsOneWidget);
      // It was asked once: the dialog goes on with what is known.
      expect(page.downloads!.checked, hasLength(1));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceList), findsOneWidget);
      expect(
        _row(tester, 1080).download,
        const SourceDownload.off('The link no longer works'),
      );
      expect(page.picks, isEmpty);
    });

    testWidgets('after Retry in the dialog it is saved as any other', (
      tester,
    ) async {
      final page = await _filled(tester);
      page.downloads!.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.noNetwork);
      await _save(tester, 1080);
      await tester.pumpAndSettle();
      page.downloads!.onCheck = (_) => const DownloadCheck();
      await tester.pump(const Duration(milliseconds: 600));
      // Retry, and then the yes that a dialog asks for.
      await tester.tap(findStop('alert.go'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pump();
      await tester.pump();
      expect(find.text(_began), findsOneWidget);
      expect(page.downloads!.requests, hasLength(1));
      await tester.pumpAndSettle();
      expect(_row(tester, 1080).download.begun, isNotNull);
      await _quiet(tester);
    });

    testWidgets('a yes in the dialog that comes before the check has passed '
        'counts', (tester) async {
      final page = await _filled(tester);
      page.downloads!.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.noNetwork);
      await _save(tester, 1080);
      await tester.pumpAndSettle();
      final check = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => check.future;
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(findStop('alert.go'));
      await tester.pump();
      expect(page.downloads!.requests, isEmpty);
      check.complete(const DownloadCheck());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(page.downloads!.requests, hasLength(1));
      expect(find.text(_began), findsOneWidget);
      await _quiet(tester);
    });

    testWidgets('while there is a download any press shows that; one that '
        'failed is begun anew', (tester) async {
      final page = await _filled(tester);
      const saved = DownloadState(phase: DownloadPhase.done);
      page.put(saved);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Downloaded'), findsOneWidget);
      await _save(tester, 1080);
      expect(page.there, [saved]);
      expect(page.downloads!.checked, isEmpty);
      page.put(
        const DownloadState(
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
        ),
      );
      await tester.pump();
      await tester.pump();
      await _save(tester, 720);
      expect(page.there, hasLength(1));
      expect(page.downloads!.requests, hasLength(1));
      await _quiet(tester);
    });

    testWidgets('a refresh takes the link away while it is checked: it starts '
        'all the same', (tester) async {
      final page = await _filled(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => answer.future;
      await _save(tester, 1080);
      await tester.tap(findStop('sources-refresh'));
      await tester.pump();
      await page.addons({addonA: linked}, [at(720)]);
      answer.complete(const DownloadCheck());
      await tester.pump();
      await tester.pump();
      expect(page.downloads!.requests, hasLength(1));
      expect(find.text(_began), findsOneWidget);
      await _tested(page);
      await _quiet(tester);
    });

    testWidgets('on a TV the button is reached from its card and left again, '
        'and OK saves', (tester) async {
      final page = await _filled(
        tester,
        preset: _tv,
        links: [at(1080), at(720)],
      );
      final card = _stop(tester, 1080);
      expectFocus(card);
      await press(tester, 'R');
      expectFocus('$card.download');
      await press(tester, 'L');
      expectFocus(card);
      await press(tester, 'R');
      await tester.pump(const Duration(milliseconds: 600));
      await press(tester, 'O');
      await tester.pump();
      await tester.pump();
      expect(page.downloads!.requests, hasLength(1));
      expect(find.text(_began), findsOneWidget);
      // The button is the same one, and keeps the focus.
      expectFocus('$card.download');
      expect(page.picks, isEmpty);
      await _quiet(tester);
    });
  });

  group('opened to save', () {
    for (final preset in FormFactorPreset.values.where(
      const {_phone, _desktop, _tv}.contains,
    )) {
      testWidgets('it lists what can be saved, and one press takes it, closes '
          'the panel and says so (${preset.name})', (tester) async {
        final page = await _filled(
          tester,
          preset: preset,
          purpose: SourcesPurpose.download,
        );
        expect(find.text('Download'), findsWidgets);
        expect(find.byType(SourceCard), findsNWidgets(2));
        expect(find.text("2 sources, 1 can't be saved"), findsOneWidget);
        expect(find.byIcon(NfIcons.play), findsNothing);
        final card = _stop(tester, 1080);
        expect(findStop('$card.download'), findsNothing);
        if (preset == _tv) {
          expectFocus(card);
          await tester.pump(const Duration(milliseconds: 600));
          await press(tester, 'O');
          await tester.pump();
        } else {
          await _pick(tester, 1080);
        }
        await tester.pump();
        expect(page.downloads!.requests, hasLength(1));
        expect(find.text(_began), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SourceList), findsNothing);
        expect(page.picks, [null]);
        expect(focusedStopId(), 'opener');
        await _quiet(tester);
      });
    }

    // 4E-R5: the page queues the others by the link that was pressed.
    testWidgets('for several, a press while the first starts does nothing', (
      tester,
    ) async {
      final followed = <String>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 3, follow: (link) => followed.add(link.url)),
      );
      final started = Completer<DownloadStart>();
      page.downloads!.onStart = (_) {
        // Its row is there before the system has answered.
        page.put(const DownloadState(phase: DownloadPhase.queued));
        return started.future;
      };
      await _pick(tester, 1080);
      await _pick(tester, 720);
      expect(followed, isEmpty);
      expect(find.byType(SourceList), findsOneWidget);
      started.complete(DownloadStart.started);
      await tester.pumpAndSettle();
      expect(followed.single, endsWith('/1080.mkv'));
      expect(page.downloads!.requests, hasLength(1));
      expect(page.there, isEmpty);
      final id = DownloadId.of(page.request.title.item);
      expect(page.downloads!.stateOf(id)?.phase, DownloadPhase.queued);
      expect(find.byType(SourceList), findsNothing);
      await _quiet(tester);
    });

    testWidgets('the third press, on a link that has taken the place of one '
        'that is listed only now, does nothing', (tester) async {
      final followed = <String>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 3, follow: (link) => followed.add(link.url)),
      );
      final started = Completer<DownloadStart>();
      final check = Completer<DownloadCheck>();
      page.downloads!
        ..onStart = ((_) => started.future)
        ..onCheck = ((link) => link.url.endsWith('/720.mkv')
            ? check.future
            : const DownloadCheck());
      await _pick(tester, 1080);
      expect(page.downloads!.requests, hasLength(1));
      await _pick(tester, 720);
      // The first one's row, which is taken back in a moment.
      page.put(const DownloadState(phase: DownloadPhase.queued));
      await _pick(tester, 720);
      expect(followed, isEmpty);
      expect(find.byType(SourceList), findsOneWidget);
      page.put(null);
      started.complete(DownloadStart.started);
      check.complete(const DownloadCheck());
      await tester.pumpAndSettle();
      expect(followed.single, endsWith('/720.mkv'));
      expect(page.there, isEmpty);
      await _quiet(tester);
    });

    testWidgets('a search by hand that comes over the panel before the start '
        'leaves the others with the link that was pressed', (tester) async {
      final followed = <String>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        nuvio: true,
        together: (count: 12, follow: (link) => followed.add(link.url)),
      );
      await page.scrapers(
        {scraperOne: NuvioRunOutcome.links},
        [nuvioStream(scraperOne, 'https://n.test/480.mkv', quality: '480p')],
      );
      await _tested(page);
      final check = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => check.future;
      await _pick(tester, 480);
      final controller = page.controller;
      final navigator = Navigator.of(tester.element(find.byType(SourceList)));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      check.complete(const DownloadCheck());
      await tester.pump();
      controller.searchByHand(const NuvioAim(id: '42', title: 'Other'));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.textContaining('Then 11 more episodes'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pumpAndSettle();
      expect(followed.single, 'https://n.test/480.mkv');
      await _quiet(tester);
    });

    for (final (count, height, together) in const [
      (3, 480, false),
      (3, 1080, true),
      (1, 480, true),
    ]) {
      testWidgets('of $count, after a search by hand the link of $height lines '
          '${together ? 'takes the others along' : 'is saved alone'}', (
        tester,
      ) async {
        final followed = <String>[];
        final page = await _filled(
          tester,
          purpose: SourcesPurpose.download,
          nuvio: true,
          together: (count: count, follow: (link) => followed.add(link.url)),
        );
        page.controller.searchByHand(const NuvioAim(id: '42', title: 'Other'));
        await tester.pump();
        await page.scrapers(
          {scraperOne: NuvioRunOutcome.links},
          [nuvioStream(scraperOne, 'https://n.test/480.mkv', quality: '480p')],
        );
        await _tested(page);
        await _pick(tester, height);
        await tester.pumpAndSettle();
        expect(page.downloads!.requests, hasLength(1));
        expect(followed, hasLength(together ? 1 : 0));
        expect(
          find.textContaining('Download started'),
          together ? findsNothing : findsOneWidget,
        );
        expect(find.byType(SourceList), findsNothing);
        await _quiet(tester);
      });
    }

    testWidgets('while it is checked the card says so, and the panel stays', (
      tester,
    ) async {
      final page = await _filled(tester, purpose: SourcesPurpose.download);
      page.downloads!.onCheck = (_) => Completer<DownloadCheck>().future;
      await _pick(tester, 1080);
      expect(_row(tester, 1080).reach, SourceReach.checking);
      expect(find.byType(SourceList), findsOneWidget);
      await tester.tap(findStop('sources-close'));
      await tester.pumpAndSettle();
      expect(page.picks, [null]);
      expect(page.downloads!.requests, isEmpty);
    });

    testWidgets("one that can't be saved leaves the panel open under the "
        'dialog, and is among the unavailable after it', (tester) async {
      final page = await _filled(tester, purpose: SourcesPurpose.download);
      page.downloads!.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.unsupported);
      await _pick(tester, 1080);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pumpAndSettle();
      expect(find.text('1 unavailable'), findsOneWidget);
      expect(page.picks, isEmpty);
    });

    testWidgets('with none left it says so and offers Close, which has the '
        'focus on a TV', (tester) async {
      final page = await _filled(
        tester,
        preset: _tv,
        purpose: SourcesPurpose.download,
        links: [stremioTorrent(addonA)],
      );
      expect(find.text('None of these sources can be saved.'), findsOneWidget);
      expect(find.text('1 source found'), findsOneWidget);
      expectFocus('sources-close-empty');
      await keys(tester, 'O');
      expect(page.picks, [null]);
      expectFocus('opener');
    });
  });

  for (final (language, scale) in const [('hi', 2.0), ('kn', 2.0)]) {
    testWidgets('fits in $language at 200 %', (tester) async {
      for (final purpose in SourcesPurpose.values) {
        final page = await _filled(
          tester,
          locale: Locale(language),
          scale: scale,
          purpose: purpose,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(SourceCard), findsWidgets);
        await tester.tap(findStop('sources-close'));
        await tester.pumpAndSettle();
        expect(page.picks, [null]);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}

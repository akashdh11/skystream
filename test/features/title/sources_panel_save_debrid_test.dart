// Plan 4E (Task 4E-14; 4E-R15): with debrid set up a torrent is saved from the
// sources panel, by its button and in a panel that is there to save. Nothing goes
// to debrid before the press. Then the strip says each step, with Cancel, as for a
// play, and what debrid gives is checked and saved. While debrid still fetches the
// file the download waits for it (contract 2). Without either the dialog says why.
// With several episodes it asks before the start.
//
// Debrid is a stand-in that the test answers. sources_debrid_test.dart has what
// is asked, and download_flow_test.dart what is said of each reason.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/presentation/sources_panel_header.dart'
    show sourcesCancelStop;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;

const _began = 'Download started · Addon A · 4K';
const _waits = 'Your debrid service is fetching this · Addon A · 4K';
const _all = 'Your debrid service fetches these episodes';

final _checking = find.text('Checking debrid…');
final _cancel = findStop(sourcesCancelStop);
final _dialog = find.text(_l10n.confirmDownload);

/// A panel whose search has ended with a torrent of 2160 lines and a file of 720.
Future<PanelPage> _filled(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  SourcesPurpose purpose = SourcesPurpose.play,
  SavedTogether? together,
  DebridConfig debrid = debridOn,
  Future<void>? debridRead,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    purpose: purpose,
    downloads: FakeTitleDownloads(),
    together: together,
    debrid: debrid,
    debridRead: debridRead,
  );
  await page.addons({addonA: linked}, [stremioTorrent(addonA), at(720)]);
  for (var i = 0; i < 10 && page.probe.running.isNotEmpty; i++) {
    for (final test in page.probe.running) {
      test.answer(testWorks);
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  await page.settle();
  return page;
}

SourceRow _row(WidgetTester tester, int height) => tester
    .widgetList<SourceCard>(find.byType(SourceCard))
    .map((card) => card.row)
    .singleWhere((row) => row.height == height);

String _stop(WidgetTester tester, int height) =>
    'sources.${_row(tester, height).id}';

/// Presses [stop] with a finger, or OK where a TV's focus is, once the list takes
/// a press for what is there now.
Future<void> _press(WidgetTester tester, PanelPage page, String stop) async {
  await tester.pump(const Duration(milliseconds: 600));
  if (page.isTv) {
    if (stop.endsWith('.download')) await press(tester, 'R');
    expectFocus(stop);
    await press(tester, 'O');
  } else {
    await tester.tap(findStop(stop));
  }
  await _rest(tester);
}

/// Saves the link [height] lines high: by its button, or in a panel that is there
/// for that by a press on it.
Future<void> _save(WidgetTester tester, PanelPage page, [int height = 2160]) =>
    _press(
      tester,
      page,
      page.request.purpose == SourcesPurpose.download
          ? _stop(tester, height)
          : '${_stop(tester, height)}.download',
    );

/// A few frames: a link that is checked turns its card, which is never still.
Future<void> _rest(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lays something over the panel, as a site's check that opens by itself. What
/// comes back takes it away.
Future<Future<void> Function()> _cover(WidgetTester tester) async {
  final navigator = Navigator.of(tester.element(find.byType(SourceList)));
  unawaited(
    navigator.push(
      PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox.expand()),
    ),
  );
  await _rest(tester);
  return () async {
    navigator.pop();
    await _rest(tester);
  };
}

/// Lets a toast go.
Future<void> _quiet(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, purpose) in [
    (_phone, SourcesPurpose.play),
    (_desktop, SourcesPurpose.play),
    (_tv, SourcesPurpose.play),
    (_phone, SourcesPurpose.download),
    (_tv, SourcesPurpose.download),
  ]) {
    final saves = purpose == SourcesPurpose.download;
    testWidgets(
      'a torrent goes to debrid once it is pressed, and what comes back '
      'is checked and saved (${preset.name}${saves ? ', opened to save' : ''})',
      (tester) async {
        final page = await _filled(tester, preset: preset, purpose: purpose);
        final logged = talker.history.length;
        if (!saves) {
          expect(_row(tester, 2160).download, SourceDownload.offered);
        }
        expect(page.debrid.asked, isEmpty);
        final answer = Completer<DownloadCheck>();
        page.downloads!.onCheck = (_) => answer.future;

        await _save(tester, page);
        expect(_checking, findsOneWidget);
        expect(_cancel, findsOneWidget);
        expect(page.debrid.asked, hasLength(1));
        expect(page.debrid.asks.single.toSave?.wantsSeason, isFalse);
        expect(page.downloads!.checked, isEmpty);
        if (saves) {
          expect(_row(tester, 2160).reach, SourceReach.checking);
        } else {
          expect(_row(tester, 2160).download, SourceDownload.checking);
        }
        page.debrid.step(DebridStep.fetching, 42);
        await tester.pump();
        expect(find.text('Real-Debrid: downloading 42%'), findsOneWidget);

        page.debrid.answer(debridLink);
        await _rest(tester);
        expect(_cancel, findsNothing);
        expect(page.downloads!.checked.single.url, debridLink.url);
        expect(page.downloads!.requests, isEmpty);
        expect(find.byType(SourceList), findsOneWidget);

        answer.complete(const DownloadCheck(bytes: 4123456789));
        await _rest(tester);
        final request = page.downloads!.requests.single;
        expect(request.link!.url, debridLink.url);
        expect(request.link!.madeFrom?.magnet, page.debrid.asked.single);
        expect(find.text(_began), findsOneWidget);
        expect(_dialog, findsNothing);
        expect(page.debrid.asked, hasLength(1));
        if (saves) {
          expect(find.byType(SourceList), findsNothing);
          expect(page.picks, [null]);
        } else {
          expect(find.byType(SourceList), findsOneWidget);
          expect(page.picks, isEmpty);
          expect(
            _row(tester, 2160).download,
            const SourceDownload.begun(DownloadShown(DownloadLook.queued)),
          );
        }
        for (final entry in talker.history.skip(logged)) {
          final text = entry.generateTextMessage();
          expect(text, isNot(contains('btih')));
          expect(text, isNot(contains('debrid.test')));
        }
        await _quiet(tester);
      },
    );
  }

  testWidgets('without debrid nothing has changed', (tester) async {
    final page = await _filled(tester, debrid: debridOff);
    expect(_row(tester, 2160).download.reason, "This kind can't be saved");
    await _save(tester, page);
    expect(page.debrid.asked, isEmpty);
    expect(page.downloads!.checked, isEmpty);
  });

  testWidgets('debrid that is known only later has the torrent offered then', (
    tester,
  ) async {
    final read = Completer<void>();
    final page = await _filled(tester, debridRead: read.future);
    expect(_row(tester, 2160).download.reason, "This kind can't be saved");
    read.complete();
    await _rest(tester);
    expect(_row(tester, 2160).download, SourceDownload.offered);
    expect(page.debridReads, 1);
  });

  group('while it waits', () {
    testWidgets('a second press on Save does nothing', (tester) async {
      final page = await _filled(tester);
      await _save(tester, page);
      page.debrid.step(DebridStep.reading);
      await _save(tester, page);
      expect(page.debrid.asked, hasLength(1));
      expect(page.debrid.asks.single.scope.isCancelled, isFalse);
      expect(find.text('Reading torrent contents…'), findsOneWidget);
      page.debrid.answer(debridLink);
      await _rest(tester);
      expect(page.downloads!.requests, hasLength(1));
      await _quiet(tester);
    });

    testWidgets(
      'nor does one on the source in a panel that saves: while debrid '
      'is asked, while its link is checked, and while it starts',
      (tester) async {
        final page = await _filled(tester, purpose: SourcesPurpose.download);
        final (check, start) = (
          Completer<DownloadCheck>(),
          Completer<DownloadStart?>(),
        );
        final downloads = page.downloads!
          ..onCheck = ((_) => check.future)
          ..onStart = ((_) => start.future);
        await _save(tester, page);
        await _save(tester, page);
        expect(page.debrid.asked, hasLength(1));
        expect(page.debrid.asks.single.scope.isCancelled, isFalse);
        page.debrid.answer(debridLink);
        await _rest(tester);
        await _save(tester, page);
        expect(downloads.checked, hasLength(1));
        check.complete(const DownloadCheck());
        await _rest(tester);
        await _save(tester, page);
        expect(downloads.requests, hasLength(1));
        start.complete(null);
        await _rest(tester);
        expect(page.debrid.asked, hasLength(1));
        expect(downloads.checked, hasLength(1));
        expect(downloads.requests, hasLength(1));
        expect(page.picks, [null]);
        expect(find.text(_began), findsOneWidget);
        await _quiet(tester);
      },
    );

    for (final how in ['Cancel', 'Back']) {
      testWidgets('$how stops it: nothing is saved, not even later', (
        tester,
      ) async {
        final page = await _filled(tester);
        await _save(tester, page);
        how == 'Cancel'
            ? await tester.tap(_cancel)
            : await tester.binding.handlePopRoute();
        await _rest(tester);
        expect(_checking, findsNothing);
        expect(find.byType(SourceList), findsOneWidget);
        expect(_row(tester, 2160).download, SourceDownload.offered);
        expect(page.debrid.asks.single.scope.isCancelled, isTrue);
        page.debrid.answer(debridLink);
        await _rest(tester);
        expect(page.downloads!.checked, isEmpty);
        // And it can be pressed again.
        await _save(tester, page);
        expect(page.debrid.asked, hasLength(2));
      });
    }

    testWidgets('the panel that closes ends it', (tester) async {
      final page = await _filled(tester);
      await _save(tester, page);
      await tester.tap(findStop('sources-close'));
      await tester.pumpAndSettle();
      expect(page.debrid.asks.single.scope.isCancelled, isTrue);
      page.debrid.answer(debridLink);
      await _rest(tester);
      expect(page.picks, [null]);
      expect(page.downloads!.checked, isEmpty);
    });

    testWidgets(
      'another link that is saved takes its place, and it takes that of '
      'one that is checked',
      (tester) async {
        final page = await _filled(tester);
        final answers = <Completer<DownloadCheck>>[];
        page.downloads!.onCheck = (_) =>
            (answers..add(Completer<DownloadCheck>())).last.future;
        await _save(tester, page);
        await _save(tester, page, 720);
        expect(page.debrid.asks.single.scope.isCancelled, isTrue);
        expect(_checking, findsNothing);
        expect(_row(tester, 2160).download, SourceDownload.offered);
        expect(_row(tester, 720).download, SourceDownload.checking);

        await _save(tester, page);
        expect(page.debrid.asked, hasLength(2));
        expect(_row(tester, 720).download, SourceDownload.offered);
        answers.single.complete(const DownloadCheck());
        await _rest(tester);
        expect(page.downloads!.requests, isEmpty);
      },
    );

    testWidgets('a press on the source itself plays it, by an ask of its own', (
      tester,
    ) async {
      final page = await _filled(tester);
      await _save(tester, page);
      await _press(tester, page, _stop(tester, 2160));
      expect(page.debrid.asks.map((ask) => ask.scope.isCancelled), [
        true,
        false,
      ]);
      expect(page.debrid.asks.last.toSave, isNull);
      page.debrid.answer(debridLink);
      await tester.pumpAndSettle();
      expect(page.picks.single!.direct?.url, debridLink.url);
      expect(page.downloads!.requests, isEmpty);
    });
  });

  group('what lies over the panel by then holds it back, and no more:', () {
    testWidgets("debrid's link is checked and saved once it has gone", (
      tester,
    ) async {
      final page = await _filled(tester);
      await _save(tester, page);
      final uncover = await _cover(tester);
      page.debrid.answer(debridLink);
      await _rest(tester);
      expect(page.downloads!.checked, isEmpty);
      await uncover();
      expect(page.downloads!.requests.single.link!.url, debridLink.url);
      expect(find.text(_began), findsOneWidget);
      await _quiet(tester);
    });

    testWidgets('the reason why there is none is said then', (tester) async {
      final page = await _filled(tester);
      await _save(tester, page);
      final uncover = await _cover(tester);
      page.debrid.refuse(DebridWhy.signIn);
      await _rest(tester);
      await uncover();
      expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
      expect(find.text('Sign in to your debrid service'), findsOneWidget);
    });

    testWidgets('a torrent that debrid still fetches waits then', (
      tester,
    ) async {
      final page = await _filled(tester);
      await _save(tester, page);
      final uncover = await _cover(tester);
      page.debrid.refuse(DebridWhy.fetching);
      await _rest(tester);
      expect(page.downloads!.requests, isEmpty);
      await uncover();
      expect(page.downloads!.requests, hasLength(1));
      expect(find.text(_waits), findsOneWidget);
      await _quiet(tester);
    });

    testWidgets('a link whose check ends under it is asked about then: nothing '
        'starts behind it', (tester) async {
      final page = await _filled(tester);
      final check = Completer<DownloadCheck>();
      page.downloads!.onCheck = (_) => check.future;
      await _save(tester, page, 720);
      final uncover = await _cover(tester);
      check.complete(const DownloadCheck());
      await _rest(tester);
      expect(page.downloads!.requests, isEmpty);
      await uncover();
      expect(_dialog, findsOneWidget);
      expect(page.downloads!.requests, isEmpty);
    });

    testWidgets('a start that ends under it is said then', (tester) async {
      final page = await _filled(tester);
      final start = Completer<DownloadStart?>();
      page.downloads!.onStart = (_) => start.future;
      await _save(tester, page);
      page.debrid.answer(debridLink);
      await _rest(tester);
      final uncover = await _cover(tester);
      start.complete(null);
      await _rest(tester);
      expect(find.text(_began), findsNothing);
      await uncover();
      expect(find.text(_began), findsOneWidget);
      expect(page.downloads!.requests, hasLength(1));
      await _quiet(tester);
    });

    testWidgets('a panel that goes with it saves nothing', (tester) async {
      final page = await _filled(tester);
      await _save(tester, page);
      final navigator = Navigator.of(tester.element(find.byType(SourceList)));
      await _cover(tester);
      page.debrid.answer(debridLink);
      navigator.popUntil((route) => route.isFirst);
      await _rest(tester);
      expect(page.downloads!.checked, isEmpty);
      expect(page.downloads!.requests, isEmpty);
    });
  });

  testWidgets('another source that is pressed before the dialog is there takes '
      'its place', (tester) async {
    final page = await _filled(tester);
    await _save(tester, page);
    page.debrid.refuse(DebridWhy.signIn);
    await tester.idle();
    await tester.tap(findStop('${_stop(tester, 720)}.download'));
    await _rest(tester);
    expect(find.text(_l10n.downloadUnavailable), findsNothing);
    expect(page.downloads!.requests.single.link!.url, endsWith('/720.mkv'));
    await _quiet(tester);
  });

  for (final (problem, isMarked) in [
    (DownloadProblem.linkExpired, false),
    (DownloadProblem.other, false),
    (DownloadProblem.noSpace, true),
  ]) {
    testWidgets(
      "what is wrong with debrid's link (${problem.name}) is said; it "
      '${isMarked ? 'marks' : "doesn't mark"} the torrent',
      (tester) async {
        final page = await _filled(tester);
        page.downloads!.onCheck = (_) => DownloadCheck(problem: problem);
        await _save(tester, page);
        page.debrid.answer(debridLink);
        await tester.pumpAndSettle();
        expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(findStop('alert.go'));
        await tester.pumpAndSettle();
        expect(_row(tester, 2160).download.isOffered, !isMarked);
      },
    );
  }

  for (final (preset, purpose) in [
    (_phone, SourcesPurpose.play),
    (_tv, SourcesPurpose.play),
    (_phone, SourcesPurpose.download),
  ]) {
    final saves = purpose == SourcesPurpose.download;
    testWidgets(
      'a torrent that debrid still fetches is saved as it is, and the download '
      'waits for it (${preset.name}${saves ? ', opened to save' : ''})',
      (tester) async {
        final page = await _filled(tester, preset: preset, purpose: purpose);
        final row = _stop(tester, 2160);
        final logged = talker.history.length;
        await _save(tester, page);
        page.debrid.refuse(DebridWhy.fetching);
        await _rest(tester);
        expect(find.text(_l10n.downloadUnavailable), findsNothing);
        final request = page.downloads!.requests.single;
        expect(request.link!.url, startsWith('magnet:?'));
        expect(request.link!.madeFrom, isNull);
        expect(find.text(_waits), findsOneWidget);
        expect(find.byType(SourceList), saves ? findsNothing : findsOneWidget);
        if (page.isTv) expectFocus('$row.download');
        for (final entry in talker.history.skip(logged)) {
          expect(entry.generateTextMessage(), isNot(contains('btih')));
        }
        await _quiet(tester);
      },
    );
  }

  group('without a link from debrid', () {
    for (final (why, says, isOff) in [
      (DebridWhy.busy, "Your debrid service couldn't fetch this", false),
      (DebridWhy.signIn, 'Sign in to your debrid service', false),
      (DebridWhy.account, 'Your debrid account takes no more right now', false),
      (null, "This kind can't be saved", true),
    ]) {
      testWidgets('the dialog says why (${why?.name}), and "Select another '
          'source" leads back to the list', (tester) async {
        final page = await _filled(tester);
        await _save(tester, page);
        page.debrid.refuse(why);
        await tester.pumpAndSettle();
        expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
        expect(find.text(says), findsOneWidget);
        expect(page.downloads!.checked, isEmpty);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(findStop('alert.go'));
        await tester.pumpAndSettle();
        expect(find.byType(SourceList), findsOneWidget);
        // What is about debrid says nothing against the torrent.
        expect(
          _row(tester, 2160).download,
          isOff
              ? const SourceDownload.off("This kind can't be saved")
              : SourceDownload.offered,
        );
        expect(page.downloads!.requests, isEmpty);
      });
    }
  });

  group('with several episodes', () {
    testWidgets('a torrent that debrid still fetches is no pattern for the '
        'others: the dialog says so, and nothing begins', (tester) async {
      final followed = <StreamResult>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 12, follow: followed.add),
      );
      await _save(tester, page);
      page.debrid.refuse(DebridWhy.fetching);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
      expect(find.text('Your debrid service is fetching this'), findsOneWidget);
      expect(page.downloads!.requests, isEmpty);
      expect(followed, isEmpty);
    });

    testWidgets('the dialog asks before the start and says that debrid fetches '
        'them; the others go on by what debrid gave', (tester) async {
      final followed = <StreamResult>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 12, follow: followed.add),
      );
      await _save(tester, page);
      expect(page.debrid.asks.single.toSave?.wantsSeason, isTrue);
      page.debrid.answer(debridLink);
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      expect(find.text(_all), findsOneWidget);
      expect(find.textContaining('Then 11 more episodes'), findsOneWidget);
      expect(page.downloads!.requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.go'));
      await tester.pumpAndSettle();
      expect(page.downloads!.requests.single.link!.url, debridLink.url);
      expect(followed.single.url, debridLink.url);
      expect(followed.single.madeFrom?.magnet, page.debrid.asked.single);
      expect(find.byType(SourceList), findsNothing);
      await _quiet(tester);
    });

    testWidgets('one that is ticked alone goes as without others: no season is '
        'asked for, and it starts at once', (tester) async {
      final followed = <StreamResult>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 1, follow: followed.add),
      );
      await _save(tester, page);
      expect(page.debrid.asks.single.toSave?.wantsSeason, isFalse);
      page.debrid.answer(debridLink);
      await _rest(tester);
      expect(_dialog, findsNothing);
      expect(page.downloads!.requests, hasLength(1));
      expect(followed, hasLength(1));
      await _quiet(tester);
    });

    testWidgets(
      'one that is ticked alone and there already is shown, and debrid '
      'is not asked',
      (tester) async {
        final followed = <StreamResult>[];
        final page = await _filled(
          tester,
          purpose: SourcesPurpose.download,
          together: (count: 1, follow: followed.add),
        );
        page.put(const DownloadState(phase: DownloadPhase.running));
        await _rest(tester);
        await _save(tester, page);
        expect(page.debrid.asked, isEmpty);
        expect(page.there.single?.phase, DownloadPhase.running);
        expect(followed, isEmpty);
        await _quiet(tester);
      },
    );

    testWidgets('Cancel in it saves none, and the list is there', (
      tester,
    ) async {
      final followed = <StreamResult>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 2, follow: followed.add),
      );
      await _save(tester, page);
      page.debrid.answer(debridLink);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(findStop('alert.cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceList), findsOneWidget);
      expect(page.downloads!.requests, isEmpty);
      expect(followed, isEmpty);
    });

    testWidgets('any other link starts at once, as before', (tester) async {
      final followed = <StreamResult>[];
      final page = await _filled(
        tester,
        purpose: SourcesPurpose.download,
        together: (count: 12, follow: followed.add),
      );
      await _save(tester, page, 720);
      expect(_dialog, findsNothing);
      expect(page.downloads!.requests, hasLength(1));
      expect(followed.single.url, endsWith('/720.mkv'));
      expect(page.debrid.asked, isEmpty);
      await _quiet(tester);
    });

    testWidgets(
      'while the first is there already debrid is asked all the same: '
      'the others are found by its link',
      (tester) async {
        final followed = <StreamResult>[];
        final page = await _filled(
          tester,
          purpose: SourcesPurpose.download,
          together: (count: 3, follow: followed.add),
        );
        page.put(const DownloadState(phase: DownloadPhase.running));
        await _rest(tester);
        await _save(tester, page);
        expect(followed, isEmpty);
        page.debrid.answer(debridLink);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(findStop('alert.go'));
        await tester.pumpAndSettle();
        expect(followed.single.madeFrom, isNotNull);
        await _quiet(tester);
      },
    );
  });

  group("on a TV the focus goes to the line's Cancel", () {
    testWidgets('and back to the button that was pressed, by OK and by Back; a '
        'second quick OK does nothing', (tester) async {
      for (final key in ['O', 'B']) {
        final page = await _filled(tester, preset: _tv);
        await _press(tester, page, '${_stop(tester, 2160)}.download');
        expectFocus(sourcesCancelStop);
        await tester.pump(const Duration(milliseconds: 600));
        await press(tester, key);
        await tester.pump();
        await tester.pump();
        expect(page.debrid.asks.single.scope.isCancelled, isTrue);
        expectFocus('${_stop(tester, 2160)}.download');
        // Cancel's own second quick OK doesn't press the button again.
        await press(tester, 'O');
        await _rest(tester);
        expect(page.debrid.asked, hasLength(1));
        expectFocus('${_stop(tester, 2160)}.download');
        await tester.pumpWidget(const SizedBox());
      }
      final page = await _filled(tester, preset: _tv);
      await tester.pump(const Duration(milliseconds: 600));
      await press(tester, 'R');
      await press(tester, 'O');
      await tester.pump();
      await tester.pump();
      expectFocus(sourcesCancelStop);
      await press(tester, 'O');
      await tester.pump();
      expect(page.debrid.asks.single.scope.isCancelled, isFalse);
      expect(_checking, findsOneWidget);
    });

    testWidgets('and from there, through the dialog that says why, back to the '
        'button', (tester) async {
      final page = await _filled(tester, preset: _tv);
      await _press(tester, page, '${_stop(tester, 2160)}.download');
      page.debrid.refuse(DebridWhy.busy);
      await tester.pumpAndSettle();
      expectFocus('alert.go');
      await tester.pump(const Duration(milliseconds: 600));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('${_stop(tester, 2160)}.download');
    });

    testWidgets(
      'and back to the button once debrid has the file. An OK that was '
      'meant for Cancel does nothing',
      (tester) async {
        final page = await _filled(tester, preset: _tv);
        await _press(tester, page, '${_stop(tester, 2160)}.download');
        page.debrid.answer(debridLink);
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expectFocus('${_stop(tester, 2160)}.download');
        await press(tester, 'O');
        await _rest(tester);
        expect(page.picks, isEmpty);
        expect(page.debrid.asked, hasLength(1));
        expect(page.downloads!.requests, hasLength(1));
        expectFocus('${_stop(tester, 2160)}.download');
        await _quiet(tester);
      },
    );

    testWidgets('and back to the button also when others have come in over it '
        'meanwhile', (tester) async {
      final page = await openPanel(
        tester,
        downloads: FakeTitleDownloads(),
        debrid: debridOn,
      );
      final first = [
        for (final height in [720, 480, 360, 240]) at(height),
        stremioTorrent(addonA, height: 144),
      ];
      await page.addons({addonA: linked, addonB: pending}, first);
      await _rest(tester);
      for (var i = 0; i < 4; i++) {
        await press(tester, 'D');
        await _rest(tester);
      }
      await _press(tester, page, '${_stop(tester, 144)}.download');
      expectFocus(sourcesCancelStop);
      await page.addons(
        {addonA: linked, addonB: linked},
        [
          ...first,
          for (final height in [2160, 1440, 1080]) at(height, by: addonB),
        ],
      );
      await _rest(tester);
      expectFocus(sourcesCancelStop);
      page.debrid.answer(debridLink);
      await _rest(tester);
      expectFocus('${_stop(tester, 144)}.download');
      await _quiet(tester);
    });

    testWidgets(
      'and back to a button far down, which the list has let go of, before '
      'the dialog takes it',
      (tester) async {
        final page = await openPanel(
          tester,
          preset: _tv,
          downloads: FakeTitleDownloads(),
          debrid: debridOn,
        );
        await page.addons(
          {addonA: linked, addonB: linked},
          [
            for (var i = 0; i < 30; i++) at(1080, name: 'link $i'),
            stremioTorrent(addonB, height: 480),
          ],
        );
        await page.settle();
        bool isOnTorrent() {
          final id = int.tryParse(focusedStopId()!.split('.').last);
          return id != null &&
              (page.controller.pick(id)?.picked.isTorrent ?? false);
        }

        for (var down = 0; down < 40 && !isOnTorrent(); down++) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        }
        expect(isOnTorrent(), isTrue);
        final button = '${focusedStopId()}.download';
        await _press(tester, page, button);
        expectFocus(sourcesCancelStop);
        await press(tester, 'D');
        await tester.pumpAndSettle();
        for (
          var up = 0;
          up < 60 && focusedStopId() != sourcesCancelStop;
          up++
        ) {
          await press(tester, 'U');
          await tester.pumpAndSettle();
        }
        expectFocus(sourcesCancelStop);
        expect(findStop(button), findsNothing);
        page.debrid.refuse(DebridWhy.busy);
        await tester.pumpAndSettle();
        expectFocus('alert.go');
        await tester.pump(const Duration(milliseconds: 600));
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expectFocus(button);
      },
    );

    testWidgets('and through the question about several episodes back to the '
        'source', (tester) async {
      final page = await _filled(
        tester,
        preset: _tv,
        purpose: SourcesPurpose.download,
        together: (count: 12, follow: (_) {}),
      );
      await _save(tester, page);
      expectFocus(sourcesCancelStop);
      page.debrid.answer(debridLink);
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      expectFocus('alert.go');
      await tester.pump(const Duration(milliseconds: 600));
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus(_stop(tester, 2160));
      expect(page.downloads!.requests, isEmpty);
    });
  });
}

// What a link does that a person has picked on a title's page (all in 3.0, line
// 1): it is saved at once, and a toast says so and takes it back. What still asks
// first, and what a dialog says, is here too; the dialogs themselves are
// download_dialogs_test.dart's. Every address is synthetic.
import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show Navigator, NavigatorState, PageRouteBuilder, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/background/network_is_metered_provider.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/fake_title_downloads.dart';
import 'support/download_support.dart' show downloadButton;
import 'support/downloads_page.dart';
import 'support/sources_fakes.dart'
    show FakeDebridService, debridOn, debridOverrides, skyLoaded;
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

StreamResult _link(String source, {int? quality, String? host}) => StreamResult(
  url: 'https://${host ?? 'cdn.test'}/$source-${quality ?? 0}.mkv',
  source: source,
  quality: quality,
);

LoadedTitle _film() =>
    skyLoaded(title: 'Glass Harbor', episodes: episodesOf(1));

final _id = DownloadId.of(playedItemOf(_film()));

LoadedTitle _series() => skyLoaded(
  title: 'Glass Harbor',
  type: MultimediaContentType.series,
  episodes: [
    for (var n = 1; n < 4; n++)
      Episode(
        name: 'Low Tide $n',
        url: 'https://site.test/s1e$n',
        season: 1,
        episode: n,
      ),
  ],
);

void main() {
  setUpAll(loadAppTestFonts);

  Future<DownloadsPage> open(
    WidgetTester tester, {
    LoadedTitle? title,
    Future<bool> Function()? isMetered,
    FakeTitleDownloads? downloads,
    FormFactorPreset preset = FormFactorPreset.desktop,
    bool hasDebrid = false,
  }) => DownloadsPage.open(
    tester,
    title ?? _film(),
    downloads: downloads,
    preset: preset,
    more: [
      networkIsMeteredProvider.overrideWithValue(
        isMetered ?? () async => false,
      ),
      if (hasDebrid) ...debridOverrides(debridOn, FakeDebridService()),
    ],
  );

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('on ${preset.name}: a pick begins it, and the toast says what '
        'it is and takes it back', (tester) async {
      final page = await open(tester, preset: preset);
      page.downloads.onCheck = (_) =>
          const DownloadCheck(bytes: 1420000000, folder: '/media/Films');
      await page.begin([_link('One', quality: 1080), _link('Two')]);
      expectFocus('pick-link.0');
      await press(tester, 'O');
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests.single.link!.source, 'One');
      expect(page.downloads.requests.single.bytes, 1420000000);
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
      expect(
        find.text('One · 1.4 GB · Will be saved in \u2068Films\u2069'),
        findsOneWidget,
      );
      expectFocus(titleDownloadStop);

      if (preset == FormFactorPreset.tv) {
        // A remote reaches no toast: the download's own dialog takes it back.
        expect(find.text(_l10n.libraryUndo), findsNothing);
        await page.pressTitle();
        await page.tap(_l10n.libraryCancelDownload);
      } else {
        await tester.tap(find.text(_l10n.libraryUndo));
        await page.rest();
      }
      expect(page.downloads.stateOf(_id), isNull);
    });
  }

  testWidgets('one link begins without the list', (tester) async {
    final page = await open(tester);
    await page.begin([_link('One')]);
    expect(page.isOpen, isFalse);
    expect(page.downloads.requests, hasLength(1));
    expect(find.textContaining('Size unknown'), findsOneWidget);
  });

  testWidgets('one that had failed is begun anew, with nothing to undo', (
    tester,
  ) async {
    final page = await open(tester);
    page.downloads.put(
      _id,
      const DownloadState(
        phase: DownloadPhase.failed,
        progress: .5,
        problem: DownloadProblem.linkExpired,
      ),
    );
    await page.rest();
    await page.pressTitle();
    await page.tap(_l10n.selectAnotherSource);
    await page.send([_link('One')]);
    expect(page.downloads.requests, hasLength(1));
    expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    expect(find.text(_l10n.libraryUndo), findsNothing);
  });

  group('a dialog comes', () {
    testWidgets('for what is wrong with it, and another source goes on', (
      tester,
    ) async {
      final page = await open(tester);
      page.downloads.onCheck = (link) => link.source == 'One'
          ? const DownloadCheck(problem: DownloadProblem.linkExpired)
          : const DownloadCheck();
      await page.begin([_link('One'), _link('Two')]);
      await press(tester, 'O');
      await page.rest();
      expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
      await press(tester, 'O');
      await page.rest();
      expect(find.text('The link no longer works'), findsOneWidget);
      expectFocus('pick-link.0');
      await press(tester, 'O');
      await page.rest();
      expect(page.downloads.requests.single.link!.source, 'Two');
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    });

    testWidgets('where its site takes its time: it asks nothing, and closes by '
        'itself', (tester) async {
      final page = await open(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads.onCheck = (_) => answer.future;
      await page.begin([_link('One')]);
      expect(page.isOpen, isFalse, reason: 'the control says it');
      await tester.pump(const Duration(seconds: 2));
      await page.rest();
      expect(page.isOpen, isTrue);
      expect(find.text(_l10n.confirmDownload), findsNothing);
      expect(alertButtons(tester), ['Cancel', 'Checking…*']);
      answer.complete(const DownloadCheck());
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests, hasLength(1));
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    });

    testWidgets('and Cancel there ends it', (tester) async {
      final page = await open(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads.onCheck = (_) => answer.future;
      await page.begin([_link('One')]);
      await tester.pump(const Duration(seconds: 2));
      await page.rest();
      await page.tap('Cancel');
      answer.complete(const DownloadCheck());
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests, isEmpty);
      expect(find.text(_l10n.titleDownloadBegun), findsNothing);
    });

    testWidgets('and closes too when it had begun before it was up', (
      tester,
    ) async {
      final page = await open(tester);
      page.downloads.onCheck = (_) => Future.delayed(
        const Duration(seconds: 2),
        () => const DownloadCheck(),
      );
      page.downloads.onStart = (_) => Future.delayed(Duration.zero, () => null);
      await page.begin([_link('One')]);
      await tester.pump(const Duration(seconds: 2));
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests, hasLength(1));
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    });

    testWidgets('and not at all when it has begun under a page that lay over '
        'this one', (tester) async {
      final page = await open(tester);
      final answer = Completer<DownloadCheck>();
      page.downloads.onCheck = (_) => answer.future;
      await page.pressTitle();
      page.page.calls.providerCalls.last.answer([_link('One')]);
      await tester.pump(const Duration(milliseconds: 100));
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).last,
      );
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await page.rest();
      answer.complete(const DownloadCheck());
      await page.rest();
      expect(page.downloads.requests, hasLength(1));
      navigator.pop();
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    });

    testWidgets('where it goes to another folder than it did', (tester) async {
      final page = await open(tester);
      page.downloads.onCheck = (_) => const DownloadCheck(hasLostFolder: true);
      await page.begin([_link('One')]);
      expect(find.text(_l10n.confirmDownload), findsOneWidget);
      expect(find.text(_l10n.libraryFolderLost), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
      await page.tap(_l10n.downloadNow);
      expect(page.downloads.requests, hasLength(1));
    });

    testWidgets('for a torrent, before debrid hears of it', (tester) async {
      final page = await open(tester, hasDebrid: true);
      await page.begin([
        const StreamResult(
          url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
          source: 'One',
        ),
      ]);
      expect(find.text(_l10n.confirmDownload), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
    });
  });

  group('on mobile data', () {
    testWidgets('it asks until the person has said yes once', (tester) async {
      final page = await open(tester, isMetered: () async => true);
      await page.begin([_link('One')]);
      expect(find.text(_l10n.confirmDownload), findsOneWidget);
      expect(find.text(_l10n.titleDownloadOnMobileData), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
      await page.tap('Cancel');
      await page.begin([_link('One')]);
      expect(find.text(_l10n.titleDownloadOnMobileData), findsOneWidget);
      await page.tap(_l10n.downloadNow);
      expect(page.downloads.requests, hasLength(1));

      page.downloads.put(_id, null);
      await page.rest();
      await page.begin([_link('One')]);
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests, hasLength(2));
      expect(find.text(_l10n.titleDownloadBegun), findsOneWidget);
    });

    testWidgets('the network counts as it is when the link is picked', (
      tester,
    ) async {
      var isMetered = false;
      final page = await open(tester, isMetered: () async => isMetered);
      await page.begin([_link('One'), _link('Two')]);
      isMetered = true;
      await press(tester, 'O');
      await page.rest();
      expect(find.text(_l10n.titleDownloadOnMobileData), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
    });

    testWidgets('where nobody knows, it asks, and says nothing of it', (
      tester,
    ) async {
      final page = await open(
        tester,
        isMetered: () => Completer<bool>().future,
      );
      await page.begin([_link('One')]);
      await tester.pump(const Duration(seconds: 1));
      await page.rest();
      expect(find.text(_l10n.confirmDownload), findsOneWidget);
      expect(find.text(_l10n.titleDownloadOnMobileData), findsNothing);
    });
  });

  group('the source that was picked', () {
    testWidgets('is taken for the next episode, and not for the same one '
        'again', (tester) async {
      final page = await open(
        tester,
        title: _series(),
        preset: FormFactorPreset.phonePortrait,
      );
      final links = [_link('One'), _link('Two')];
      Future<void> save(int episode) async {
        await tester.tap(downloadButton(episode));
        await page.rest();
        await page.send(links);
      }

      await save(1);
      await tester.tap(find.widgetWithText(NfMenuRow, 'Two'));
      await page.rest();
      await save(2);
      expect(find.byType(NfMenuRow), findsNothing);
      expect(
        [for (final it in page.downloads.requests) it.link!.source],
        ['Two', 'Two'],
      );

      // Undo: it wasn't what they wanted.
      await tester.tap(find.text(_l10n.libraryUndo));
      await page.rest();
      await save(3);
      expect(find.byType(NfMenuRow), findsNWidgets(2));
    });

    testWidgets('is not taken any more once its dialog has cancelled one', (
      tester,
    ) async {
      final page = await open(
        tester,
        title: _series(),
        preset: FormFactorPreset.phonePortrait,
      );
      final links = [_link('One'), _link('Two')];
      Future<void> save(int episode) async {
        await tester.tap(downloadButton(episode));
        await page.rest();
        await page.send(links);
      }

      await save(1);
      await tester.tap(find.widgetWithText(NfMenuRow, 'Two'));
      await page.rest();
      await tester.tap(downloadButton(1));
      await page.rest();
      await page.tap(_l10n.libraryCancelDownload);
      await save(2);
      expect(find.byType(NfMenuRow), findsNWidgets(2));
      expect(page.downloads.requests, hasLength(1));
    });

    testWidgets('of a film is not taken by itself', (tester) async {
      final page = await open(tester);
      final links = [_link('One'), _link('Two')];
      await page.begin(links);
      await press(tester, 'O');
      await page.rest();
      page.downloads.put(_id, null);
      await page.rest();
      await page.begin(links);
      expect(find.byType(NfMenuRow), findsNWidgets(2));
    });

    testWidgets('is not taken by itself for one who wants another', (
      tester,
    ) async {
      final page = await open(tester);
      final links = [_link('One'), _link('Two')];
      await page.begin(links);
      await press(tester, 'O');
      await page.rest();
      page.downloads.put(
        _id,
        const DownloadState(
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
        ),
      );
      await page.rest();
      await page.pressTitle();
      await page.tap(_l10n.selectAnotherSource);
      await page.send(links);
      expect(find.byType(NfMenuRow), findsNWidgets(2));
    });
  });

  testWidgets('what the list has heard is asked for once', (tester) async {
    final page = await open(tester);
    page.downloads.onLook = (link) => link.source == 'One'
        ? const DownloadCheck(bytes: 1420000000)
        : const DownloadCheck(problem: DownloadProblem.linkExpired);
    await page.begin([_link('One'), _link('Two', host: 'other.test')]);
    expect(find.textContaining('1.4 GB'), findsOneWidget);
    expect(find.text('The link no longer works'), findsOneWidget);
    await press(tester, 'O');
    await page.rest();
    expect(page.downloads.checked, isEmpty);
    expect(page.downloads.requests.single.bytes, 1420000000);
  });

  testWidgets('a site that wants a check is asked again, aloud', (
    tester,
  ) async {
    final page = await open(tester);
    page.downloads.onLook = (_) => const DownloadCheck(wantsCheck: true);
    await page.begin([_link('One'), _link('Two')]);
    expect(find.textContaining(_l10n.extensionFailedCheck), findsWidgets);
    await press(tester, 'O');
    await page.rest();
    expect(page.downloads.checked.single.source, 'One');
    expect(page.downloads.requests, hasLength(1));
  });

  testWidgets('a second press right after the pick does nothing', (
    tester,
  ) async {
    final page = await open(tester);
    await page.begin([_link('One'), _link('Two')]);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await page.rest();
    expect(page.downloads.requests, hasLength(1));
    expect(page.page.calls.providerCalls, hasLength(1));
    expect(page.isOpen, isFalse);
  });
}

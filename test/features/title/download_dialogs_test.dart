// Plan 4E, Tasks 4E-7 and 4E-8 (4E-R7, R8, R10; TVN-42 to 44): what a press on a
// title page's download does, from the provider's links to the start, and what
// it offers once the film or the episode is saved. The provider's list itself is
// pick_link_test.dart's, the check and the start by themselves are
// download_flow_test.dart's, and the dialog of one on its way is Library's
// (download_progress_dialog_test.dart). A provider's magnet goes through debrid
// (Task 4E-14; 4E-R15). Every address is synthetic.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridStep, DebridWhy, debridSettingsProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/links/system_settings.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/download_support.dart';
import 'support/downloads_page.dart';
import 'support/sources_fakes.dart'
    show
        FakeDebridService,
        FakeDebridSettings,
        debridLink,
        debridOff,
        debridOn,
        debridOverrides,
        skyLoaded;
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

StreamResult _link(String source, {String? url}) =>
    StreamResult(url: url ?? 'https://cdn.test/$source.mkv', source: source);

LoadedTitle _film() =>
    skyLoaded(title: 'Glass Harbor', episodes: episodesOf(1));

LoadedTitle _series() => skyLoaded(
  title: 'Glass Harbor',
  type: MultimediaContentType.series,
  episodes: [
    for (final (index, name) in ['Low Tide', 'The Lighthouse'].indexed)
      Episode(
        name: name,
        url: 'https://site.test/s1e${index + 1}',
        season: 1,
        episode: index + 1,
      ),
  ],
);

DownloadId _idOf(LoadedTitle title, [Episode? episode]) =>
    DownloadId.of(playedItemOf(title), episode);

Finder _button(String label) => buttonCalled(label);
List<String> _buttons(WidgetTester tester) => alertButtons(tester);

typedef _Page = DownloadsPage;

void main() {
  setUpAll(loadAppTestFonts);

  // What the quality setting asks: Wi-Fi's, or mobile data's.
  const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, (_) async => ['wifi']),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, null),
  );

  for (final preset in _presets) {
    group('on ${preset.name}', () {
      testWidgets('one link: the dialog says what, from where, how big and '
          'where to, and Download now starts it', (tester) async {
        final film = _film();
        final page = await _Page.open(tester, film, preset: preset);
        final answer = Completer<DownloadCheck>();
        page.downloads.onCheck = (_) => answer.future;
        await page.begin([_link('One')]);

        expect(find.text(_l10n.confirmDownload), findsOneWidget);
        expect(find.text('Glass Harbor'), findsWidgets);
        expect(find.text('One · cdn.test'), findsOneWidget);
        expect(find.text('Checking…'), findsOneWidget);
        expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);
        expectFocus('alert.go');
        final before = tester.getRect(find.byType(NfAlert));
        final button = tester.getRect(_button(_l10n.downloadNow));

        answer.complete(
          const DownloadCheck(bytes: 1420000000, folder: '/media/Films'),
        );
        await page.rest();
        expect(find.text('1.4 GB'), findsOneWidget);
        expect(find.textContaining('Films'), findsOneWidget);
        expect(find.textContaining('/media'), findsNothing);
        expect(tester.getRect(find.byType(NfAlert)), before);
        expect(tester.getRect(_button(_l10n.downloadNow)), button);
        expectFocus('alert.go');
        expect(page.downloads.requests, isEmpty);

        await press(tester, 'O');
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(page.downloads.requests.single.link!.source, 'One');
        expect(page.downloads.requests.single.bytes, 1420000000);
        expect(
          page.downloads.stateOf(_idOf(film))?.phase,
          DownloadPhase.queued,
        );
        expectFocus(titleDownloadStop);
      });

      testWidgets('Download now before the check has ended waits for it, and '
          'starts then', (tester) async {
        final page = await _Page.open(tester, _film(), preset: preset);
        final answer = Completer<DownloadCheck>();
        page.downloads.onCheck = (_) => answer.future;
        await page.begin([_link('One')]);
        await press(tester, 'O');
        await page.rest();
        expect(_buttons(tester), ['Cancel', 'Checking…*']);
        expectFocus('alert.go');
        await press(tester, 'O');
        await page.rest();
        expect(page.downloads.requests, isEmpty);
        answer.complete(const DownloadCheck());
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(page.downloads.requests, hasLength(1));
        expectFocus(titleDownloadStop);
      });

      for (final (:problem, :says, :way, :alone) in [
        (
          problem: DownloadProblem.linkExpired,
          says: 'The link no longer works',
          way: _l10n.selectAnotherSource,
          alone: null,
        ),
        (
          problem: DownloadProblem.unsupported,
          says: "This kind can't be saved",
          way: _l10n.selectAnotherSource,
          alone: null,
        ),
        (
          problem: DownloadProblem.noSpace,
          says: 'Not enough space',
          way: _l10n.selectAnotherSource,
          alone: null,
        ),
        (
          problem: DownloadProblem.tooLarge,
          says: "This drive can't hold files over 4 GB",
          way: _l10n.selectAnotherSource,
          alone: null,
        ),
        (
          problem: DownloadProblem.noNetwork,
          says: 'The connection was lost',
          way: 'Retry',
          alone: 'Retry',
        ),
        (
          problem: DownloadProblem.noPermission,
          says: 'No access to the folder',
          way: 'Open settings',
          alone: 'Open settings',
        ),
      ]) {
        testWidgets('${problem.name}: what it says, and the way on', (
          tester,
        ) async {
          for (final hasAnother in [true, false]) {
            final page = await _Page.open(
              tester,
              _film(),
              preset: preset,
              more: [
                systemSettingsProvider.overrideWithValue(() async => true),
              ],
            );
            page.downloads.onCheck = (_) => DownloadCheck(problem: problem);
            await page.begin([_link('One'), if (hasAnother) _link('Two')]);
            if (hasAnother) {
              expectFocus('pick-link.0');
              await press(tester, 'O');
              await page.rest();
            }
            expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
            expect(find.text(says), findsOneWidget);
            final button = hasAnother ? way : alone;
            expect(
              _buttons(tester),
              button == null ? ['Close'] : ['Cancel', button],
            );
            expectFocus(button == null ? 'alert.cancel' : 'alert.go');
            expect(page.downloads.requests, isEmpty);
          }
        });
      }

      testWidgets('a busy site: it can be saved all the same, and nothing is '
          'said of its size', (tester) async {
        final page = await _Page.open(tester, _film(), preset: preset);
        page.downloads.onCheck = (_) =>
            const DownloadCheck(problem: DownloadProblem.siteBusy);
        await page.begin([_link('One')]);
        expect(find.text(_l10n.confirmDownload), findsOneWidget);
        expect(
          find.text('The site is busy. It goes on by itself.'),
          findsOneWidget,
        );
        expect(find.text('Size unknown'), findsNothing);
        expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);
        expectFocus('alert.go');
        await press(tester, 'O');
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(page.downloads.requests.single.link!.source, 'One');
      });

      testWidgets('another source: the list again, asked of nobody, with the '
          'reason on the one that was tried', (tester) async {
        final page = await _Page.open(tester, _film(), preset: preset);
        page.downloads.onCheck = (link) => link.source == 'One'
            ? const DownloadCheck(problem: DownloadProblem.linkExpired)
            : const DownloadCheck();
        await page.begin([_link('One'), _link('Two'), _link('Three')]);
        await press(tester, 'O');
        await page.rest();
        await press(tester, 'O');
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(page.page.calls.providerCalls, hasLength(1));
        expect(
          [
            for (final row in tester.widgetList<NfMenuRow>(
              find.byType(NfMenuRow),
            ))
              (row.label, row.onPressed != null),
          ],
          [('Two', true), ('Three', true), ('One', false)],
        );
        expect(find.text('The link no longer works'), findsOneWidget);
        await press(tester, 'O');
        await page.rest();
        expect(find.text('Two · cdn.test'), findsOneWidget);
        await press(tester, 'O');
        await page.rest();
        expect(page.downloads.requests.single.link!.source, 'Two');
        expectFocus(titleDownloadStop);
      });

      testWidgets('Cancel and Back end it, and nothing starts later', (
        tester,
      ) async {
        // The check passes when the dialog is gone, or while it still fades.
        for (final (byBack, isGone) in const [
          (true, true),
          (false, true),
          (true, false),
          (false, false),
        ]) {
          final page = await _Page.open(tester, _film(), preset: preset);
          final answer = Completer<DownloadCheck>();
          page.downloads.onCheck = (_) => answer.future;
          await page.begin([_link('One')]);
          await press(tester, 'O');
          await page.rest();
          if (byBack) {
            await press(tester, 'B', between: const Duration(milliseconds: 20));
          } else {
            await tester.tap(_button('Cancel'));
            await tester.pump(const Duration(milliseconds: 20));
          }
          expect(page.isOpen, isTrue);
          if (!isGone) answer.complete(const DownloadCheck());
          await page.rest();
          expect(page.isOpen, isFalse);
          expectFocus(titleDownloadStop);
          if (isGone) answer.complete(const DownloadCheck());
          await page.rest();
          expect(page.downloads.requests, isEmpty);
        }
      });

      testWidgets(
        'one that is saved: Play now plays the file, for the title\'s '
        'own address',
        (tester) async {
          final film = _film();
          final page = await _Page.open(tester, film, preset: preset);
          page.downloads.save(
            _idOf(film),
            const DownloadedCopy(path: '/media/Films/glass-harbor.mkv'),
          );
          await page.rest();
          await page.pressTitle();
          expect(
            find.text(
              'This video is already downloaded. What would you like to do?',
            ),
            findsOneWidget,
          );
          expect(_buttons(tester), ['Cancel', 'Delete', _l10n.playNow]);
          expectFocus('alert.play');
          await press(tester, 'O');
          await page.rest();
          final launch = page.page.navigator.launches.single;
          expect(launch.videoUrl, 'https://site.test/s1e1');
          expect(launch.item.url, film.item.url);
          final link = launch.preloadedStreams!.single;
          expect(link.url, '/media/Films/glass-harbor.mkv');
          expect(link.source, 'Downloaded');
          expect(page.page.calls.providerCalls, isEmpty);
          expectFocus(titleDownloadStop);
        },
      );

      testWidgets('Delete asks once more, and the control is a download again, '
          'with the focus', (tester) async {
        final film = _film();
        final page = await _Page.open(tester, film, preset: preset);
        page.downloads.save(
          _idOf(film),
          const DownloadedCopy(path: '/media/f.mkv'),
        );
        await page.rest();
        await page.pressTitle();
        // Beside it, or over or under it where the three don't fit in one row.
        final play = tester.getTopLeft(findStop('alert.play')).dy;
        final delete = tester.getTopLeft(findStop('alert.delete')).dy;
        await press(tester, switch (delete.compareTo(play)) {
          0 => 'L',
          < 0 => 'U',
          _ => 'D',
        });
        expectFocus('alert.delete');
        await press(tester, 'O');
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(_button('Delete'), findsOneWidget);
        expect(page.downloads.stateOf(_idOf(film)), isNotNull);
        await page.tap('Delete');
        expect(_button('Delete'), findsNothing);
        expect(page.downloads.stateOf(_idOf(film)), isNull);
        expectFocus(titleDownloadStop);
      });
    });
  }

  testWidgets('a press on an episode names it, and saves it as that', (
    tester,
  ) async {
    final series = _series();
    final page = await _Page.open(
      tester,
      series,
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.tap(downloadButton(2));
    await page.rest();
    await page.send([_link('One')]);
    expect(find.text('Glass Harbor · S1 E2 · The Lighthouse'), findsOneWidget);
    await page.tap(_l10n.downloadNow);
    expect(page.downloads.requests.single.episode?.episode, 2);
    expect(
      page.downloads.stateOf(_idOf(series, series.item.episodes![1]))?.phase,
      DownloadPhase.queued,
    );
  });

  testWidgets('a second press that is meant as one does nothing', (
    tester,
  ) async {
    final page = await _Page.open(tester, _film());
    await page.pressTitle();
    page.page.calls.providerCalls.last.answer([_link('One')]);
    // As soon as the dialog is there.
    for (
      var i = 0;
      i < 20 && _button(_l10n.downloadNow).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await press(tester, 'O');
    await page.rest();
    expect(page.downloads.requests, isEmpty);
    expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);

    // And as the button comes to mean something else.
    page.downloads.refusal = DownloadStart.noSpace;
    await press(tester, 'OO');
    await page.rest();
    expect(find.text('Not enough space'), findsOneWidget);
    expect(page.downloads.requests, hasLength(1));
    expect(page.isOpen, isTrue);
  });

  testWidgets('two presses in one frame ask once and open nothing', (
    tester,
  ) async {
    final page = await _Page.open(
      tester,
      _series(),
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.tap(downloadButton(1));
    await tester.tap(downloadButton(2), warnIfMissed: false);
    await page.rest();
    expect(page.page.calls.providerCalls, hasLength(1));
    expect(find.byType(NfAlert), findsNothing);
  });

  testWidgets('a start that finds no space says so in the dialog', (
    tester,
  ) async {
    final page = await _Page.open(tester, _film());
    page.downloads.refusal = DownloadStart.noSpace;
    await page.begin([_link('One')]);
    await press(tester, 'O');
    await page.rest();
    expect(find.text('Not enough space'), findsOneWidget);
    expect(_buttons(tester), ['Close']);
    await press(tester, 'O');
    await page.rest();
    expect(page.isOpen, isFalse);
    expectFocus(titleDownloadStop);
  });

  const card = DownloadCheck(folder: '/storage/ABCD-1234/Films');
  for (final (name, check, hasPage, says) in [
    (
      'a folder of the person\'s own, also where the system has a page',
      card,
      true,
      "The app can't save in that folder. Please choose another one.",
    ),
    (
      'the usual folder of a computer, which has no such page',
      const DownloadCheck(),
      false,
      'No access to the folder',
    ),
  ]) {
    testWidgets('no access to $name: the way on is where another folder can be '
        'chosen', (tester) async {
      final page = await _Page.open(
        tester,
        _film(),
        more: [
          systemSettingsProvider.overrideWithValue(
            hasPage ? () async => fail('Nothing there helps.') : null,
          ),
        ],
      );
      page.downloads
        ..onCheck = ((_) => check)
        ..refusal = DownloadStart.noPermission;
      await page.begin([_link('One')]);
      await press(tester, 'O');
      await page.rest();
      expect(find.text(says), findsOneWidget);
      expect(_buttons(tester), ['Cancel', 'Open settings']);
      expect(page.page.navigator.pages, isEmpty);
      await press(tester, 'O');
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.page.navigator.pages, [SettingsPage.network]);
    });
  }

  testWidgets('no access on an iPhone: it has nothing to set for that, here or '
      'there', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final page = await _Page.open(
        tester,
        _film(),
        preset: FormFactorPreset.phonePortrait,
        more: [systemSettingsProvider.overrideWithValue(() async => true)],
      );
      page.downloads.refusal = DownloadStart.noPermission;
      await tester.tap(findStop(titleDownloadStop));
      await page.rest();
      await page.send([_link('One')]);
      await page.tap(_l10n.downloadNow);
      expect(_buttons(tester), ['Close']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'where the film goes now that the folder of v2 is out of reach is '
    'said before it begins, also when Download now came first',
    (tester) async {
      final page = await _Page.open(tester, _film());
      final answer = Completer<DownloadCheck>();
      page.downloads.onCheck = (_) => answer.future;
      await page.begin([_link('One')]);
      await press(tester, 'O');
      await page.rest();
      answer.complete(const DownloadCheck(bytes: 10, hasLostFolder: true));
      await tester.pump(const Duration(milliseconds: 100));
      // A second press that was meant for the first words doesn't count.
      await press(tester, 'O');
      expect(page.downloads.requests, isEmpty);
      await page.rest();
      expect(
        find.text(
          "Will be saved in SkyStream's own files. The app can't use your earlier "
          'download folder any more.',
        ),
        findsOneWidget,
      );
      expect(page.downloads.requests, isEmpty);
      expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);
      await press(tester, 'O');
      await page.rest();
      expect(page.downloads.requests, hasLength(1));
      expect(page.isOpen, isFalse);
    },
  );

  testWidgets('from the system\'s settings one comes back to Download now; '
      'where it has no such page ours opens', (tester) async {
    for (final didOpen in [true, false]) {
      var opened = 0;
      final page = await _Page.open(
        tester,
        _film(),
        more: [
          systemSettingsProvider.overrideWithValue(() async {
            opened++;
            return didOpen;
          }),
        ],
      );
      page.downloads.refusal = DownloadStart.noPermission;
      await page.begin([_link('One')]);
      await press(tester, 'O');
      await page.rest();
      expect(_buttons(tester), ['Cancel', 'Open settings']);
      page.downloads.refusal = null;
      await press(tester, 'O');
      await page.rest();
      expect(opened, 1);
      expect(page.downloads.requests, hasLength(1));
      if (didOpen) {
        expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);
        expectFocus('alert.go');
        expect(page.page.navigator.pages, isEmpty);
      } else {
        expect(page.isOpen, isFalse);
        expect(page.page.navigator.pages, [SettingsPage.network]);
      }
    }
  });

  testWidgets('one that was begun elsewhere meanwhile is shown as it is', (
    tester,
  ) async {
    final film = _film();
    final page = await _Page.open(tester, film);
    await page.begin([_link('One')]);
    page.downloads.put(_idOf(film), runningAt(.4));
    await page.rest();
    await press(tester, 'O');
    await page.rest();
    expect(find.byType(NfAlert), findsOneWidget);
    expect(find.text(_l10n.confirmDownload), findsNothing);
    expect(find.byType(NfProgressBar), findsOneWidget);
    // It closes by itself when that one has ended.
    page.downloads.put(_idOf(film), savedOne);
    await page.rest();
    expect(page.isOpen, isFalse);
  });

  testWidgets('one whose link is of no more use offers another, and asks the '
      'provider anew', (tester) async {
    final film = _film();
    final page = await _Page.open(tester, film);
    page.downloads.put(
      _idOf(film),
      const DownloadState(
        phase: DownloadPhase.failed,
        problem: DownloadProblem.linkExpired,
      ),
    );
    await page.rest();
    await page.pressTitle();
    await page.tap(_l10n.selectAnotherSource);
    expect(page.page.calls.providerCalls, hasLength(1));
    await page.send([_link('Fresh')]);
    await press(tester, 'O');
    await page.rest();
    expect(page.downloads.requests.single.link!.source, 'Fresh');
    expect(page.downloads.stateOf(_idOf(film))?.phase, DownloadPhase.queued);
  });

  testWidgets('a page covered while it checks goes on under it, and what has '
      'come to its end closes once it is seen', (tester) async {
    final page = await _Page.open(tester, _film());
    final answer = Completer<DownloadCheck>();
    page.downloads.onCheck = (_) => answer.future;
    await page.begin([_link('One')]);
    await press(tester, 'O');
    await page.rest();
    final navigator = Navigator.of(tester.element(find.byType(TitleScreen)));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Text('A page over it'),
        ),
      ),
    );
    await page.rest();
    answer.complete(const DownloadCheck());
    await page.rest();
    expect(find.text('A page over it'), findsOneWidget);
    navigator.pop();
    await page.rest();
    expect(page.isOpen, isFalse);
    expect(page.downloads.requests, hasLength(1));
  });

  testWidgets('the page gone with the dialog on it starts nothing', (
    tester,
  ) async {
    final page = await _Page.open(tester, _film());
    final answer = Completer<DownloadCheck>();
    page.downloads.onCheck = (_) => answer.future;
    await page.begin([_link('One')]);
    await press(tester, 'O');
    await page.rest();
    await tester.pumpWidget(const SizedBox());
    answer.complete(const DownloadCheck());
    await page.rest();
    expect(page.downloads.requests, isEmpty);
  });

  testWidgets('when no link can be saved that is said at once', (tester) async {
    final page = await _Page.open(tester, _film());
    await page.begin([
      _link('Stream', url: 'https://cdn.test/live.mpd'),
      _link('Torrent', url: 'magnet:?xt=urn:btih:${'0' * 40}'),
    ]);
    expect(find.text('None of these sources can be saved.'), findsOneWidget);
    expect(page.downloads.checked, isEmpty);
  });

  group("a provider's magnet with debrid", () {
    final magnet = 'magnet:?xt=urn:btih:${'0' * 40}';

    for (final preset in _presets) {
      testWidgets('goes to it once Download now is pressed, not before; the '
          'dialog says each step, and what debrid gives is saved '
          '(${preset.name})', (tester) async {
        final debrid = FakeDebridService();
        final page = await _Page.open(
          tester,
          _film(),
          preset: preset,
          more: debridOverrides(debridOn, debrid),
        );
        await page.begin([_link('One', url: magnet)]);
        expect(find.text(_l10n.confirmDownload), findsOneWidget);
        expect(find.text('One · Torrent'), findsOneWidget);
        expect(find.text('Your debrid service fetches this'), findsOneWidget);
        expect(_buttons(tester), ['Cancel', _l10n.downloadNow]);
        expectFocus('alert.go');
        expect(debrid.asked, isEmpty);
        expect(page.downloads.checked, isEmpty);
        final before = tester.getRect(find.byType(NfAlert));

        await press(tester, 'O');
        await page.rest();
        expect(debrid.asked, [magnet]);
        expect(debrid.asks.single.toSave?.wantsSeason, isFalse);
        expect(find.text('Checking debrid…'), findsOneWidget);
        debrid.step(DebridStep.fetching, 42);
        await page.rest();
        expect(find.text('Real-Debrid: downloading 42%'), findsOneWidget);
        expect(_buttons(tester), ['Cancel', 'Checking…*']);
        expect(tester.getRect(find.byType(NfAlert)), before);
        expect(page.downloads.checked, isEmpty);

        debrid.answer(debridLink);
        await page.rest();
        expect(page.isOpen, isFalse);
        final link = page.downloads.requests.single.link!;
        expect(link.url, debridLink.url);
        expect(link.madeFrom, (magnet: magnet, filename: null));
        expectFocus(titleDownloadStop);
      });
    }

    testWidgets('Cancel while it is asked ends that, and nothing starts', (
      tester,
    ) async {
      final debrid = FakeDebridService();
      final page = await _Page.open(
        tester,
        _film(),
        more: debridOverrides(debridOn, debrid),
      );
      await page.begin([_link('One', url: magnet)]);
      await page.tap(_l10n.downloadNow);
      await page.tap('Cancel');
      expect(page.isOpen, isFalse);
      expect(debrid.asks.single.scope.isCancelled, isTrue);
      debrid.answer(debridLink);
      await page.rest();
      expect(page.downloads.checked, isEmpty);
      expect(page.downloads.requests, isEmpty);
    });

    testWidgets('that debrid still fetches is saved as it is; a toast says so, '
        'and the control shows the wait', (tester) async {
      final debrid = FakeDebridService();
      final film = _film();
      final page = await _Page.open(
        tester,
        film,
        more: debridOverrides(debridOn, debrid),
      );
      page.downloads
        ..onCheck = ((_) =>
            const DownloadCheck(problem: DownloadProblem.unsupported))
        ..onStart = (_) {
          page.downloads.put(
            _idOf(film),
            const DownloadState(
              phase: DownloadPhase.waiting,
              problem: DownloadProblem.debridFetches,
            ),
          );
          return DownloadStart.started;
        };
      await page.begin([_link('One', url: magnet)]);
      await page.tap(_l10n.downloadNow);
      debrid.refuse(DebridWhy.fetching);
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.downloads.requests.single.link!.url, magnet);
      expect(find.text('Your debrid service is fetching this'), findsOneWidget);
      expect(
        find.descendant(
          of: findStop(titleDownloadStop),
          matching: find.byIcon(NfIcons.clock),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('that debrid still fetches says where it goes, and that the '
        'folder a person chose is gone before it begins', (tester) async {
      final debrid = FakeDebridService();
      final page = await _Page.open(
        tester,
        _film(),
        more: debridOverrides(debridOn, debrid),
      );
      var check = const DownloadCheck(
        problem: DownloadProblem.unsupported,
        folder: '/media/Films',
      );
      final start = Completer<DownloadStart?>();
      page.downloads
        ..onCheck = ((_) => check)
        ..onStart = (_) => start.future;
      await page.begin([_link('One', url: magnet)]);
      await page.tap(_l10n.downloadNow);
      debrid.refuse(DebridWhy.fetching);
      await page.rest();
      expect(_buttons(tester), ['Cancel', 'Starting…*']);
      expect(find.text('Your debrid service is fetching this'), findsOneWidget);
      expect(find.textContaining('Films'), findsOneWidget);
      expect(find.textContaining('Size unknown'), findsNothing);
      start.complete(DownloadStart.failed);
      await page.rest();
      await page.tap('Close');

      check = const DownloadCheck(
        problem: DownloadProblem.unsupported,
        hasLostFolder: true,
      );
      page.downloads
        ..requests.clear()
        ..onStart = (_) => null;
      await page.begin([_link('One', url: magnet)]);
      await page.tap(_l10n.downloadNow);
      debrid.refuse(DebridWhy.fetching);
      await page.rest();
      expect(find.text('Your debrid service is fetching this'), findsOneWidget);
      expect(find.textContaining('earlier download folder'), findsOneWidget);
      expect(page.downloads.requests, isEmpty);
      await page.tap(_l10n.downloadNow);
      expect(page.downloads.requests, hasLength(1));
      expect(page.isOpen, isFalse);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('that has no link says why; what is about debrid itself is '
        'nothing against the magnet in the list', (tester) async {
      for (final (why, says, isOff) in [
        (DebridWhy.signIn, 'Sign in to your debrid service', false),
        (null, "This kind can't be saved", true),
      ]) {
        final debrid = FakeDebridService();
        final page = await _Page.open(
          tester,
          _film(),
          more: debridOverrides(debridOn, debrid),
        );
        await page.begin([_link('One', url: magnet), _link('Two')]);
        await press(tester, 'O');
        await page.rest();
        await press(tester, 'O');
        await page.rest();
        debrid.refuse(why);
        await page.rest();
        expect(find.text(_l10n.downloadUnavailable), findsOneWidget);
        expect(find.text(says), findsOneWidget);
        await page.tap(_l10n.selectAnotherSource);
        final rows = tester.widgetList<NfMenuRow>(find.byType(NfMenuRow));
        expect(
          rows.singleWhere((row) => row.label == 'One').onPressed == null,
          isOff,
          reason: '$why',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('that is known only after the provider has answered: its links '
        'wait for that, two seconds at most', (tester) async {
      for (final isInTime in [true, false]) {
        final read = Completer<void>();
        final page = await _Page.open(
          tester,
          _film(),
          more: debridOverrides(
            debridOn,
            FakeDebridService(),
            read: read.future,
          ),
        );
        await page.begin([_link('One', url: magnet)]);
        expect(find.text(_l10n.confirmDownload), findsNothing);
        expect(find.text('None of these sources can be saved.'), findsNothing);
        if (isInTime) {
          read.complete();
        } else {
          await tester.pump(const Duration(seconds: 2));
        }
        await page.rest();
        expect(
          find.text(
            isInTime
                ? _l10n.confirmDownload
                : 'None of these sources can be saved.',
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('that nothing needs is not asked about', (tester) async {
      var reads = 0;
      final page = await _Page.open(
        tester,
        _film(),
        more: [
          debridSettingsProvider.overrideWith(() {
            reads++;
            return FakeDebridSettings(debridOn);
          }),
        ],
      );
      await page.begin([_link('One'), _link('Two')]);
      expect(find.text('Two'), findsOneWidget);
      expect(reads, 0);
    });

    testWidgets('that is off offers none', (tester) async {
      final debrid = FakeDebridService();
      final page = await _Page.open(
        tester,
        _film(),
        more: debridOverrides(debridOff, debrid),
      );
      await page.begin([_link('One', url: magnet)]);
      expect(find.text('None of these sources can be saved.'), findsOneWidget);
      expect(debrid.asked, isEmpty);
    });
  });

  group('one that is saved', () {
    testWidgets('and whose folder is out of reach can be deleted, not played', (
      tester,
    ) async {
      final film = _film();
      final page = await _Page.open(tester, film);
      page.downloads.put(_idOf(film), savedOne);
      await page.rest();
      await page.pressTitle();
      expect(
        find.text("Can't reach its folder. Is the card or drive connected?"),
        findsOneWidget,
      );
      expect(_buttons(tester), ['Close', 'Delete']);
      expect(find.textContaining('already downloaded'), findsNothing);
    });

    testWidgets('and whose folder turns out to be out of reach only after a '
        'moment: the focus goes from Play Now to Close, on a TV', (
      tester,
    ) async {
      final film = _film();
      final looked = Completer<void>();
      final page = await _Page.open(tester, film, preset: FormFactorPreset.tv);
      page.downloads
        ..looking = looked.future
        ..put(_idOf(film), savedOne);
      await page.rest();
      await page.pressTitle();
      expectFocus('alert.play');
      looked.complete();
      await page.rest();
      expect(_buttons(tester), ['Close', 'Delete']);
      expectFocus('alert.cancel');
    });

    testWidgets('and goes while its dialog is open closes it', (tester) async {
      final film = _film();
      final page = await _Page.open(tester, film);
      page.downloads.save(
        _idOf(film),
        const DownloadedCopy(path: '/media/f.mkv'),
      );
      await page.rest();
      await page.pressTitle();
      expect(page.isOpen, isTrue);
      page.downloads.put(_idOf(film), null);
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(find.byType(TitleScreen), findsOneWidget);
      expectFocus(titleDownloadStop);
    });

    testWidgets('and opens with a player up plays nothing', (tester) async {
      final film = _film();
      final page = await _Page.open(tester, film);
      page.downloads.save(
        _idOf(film),
        const DownloadedCopy(path: '/media/f.mkv'),
      );
      await page.rest();
      page.page.navigator.gate = Completer();
      await page.pressTitle();
      await page.tap(_l10n.playNow);
      await page.pressTitle();
      if (_button(_l10n.playNow).evaluate().isNotEmpty) {
        await page.tap(_l10n.playNow);
      }
      expect(page.page.navigator.launches, hasLength(1));
      page.page.navigator.gate!.complete();
      await page.rest();
    });
  });

  testWidgets('it says where the file goes on each system', (tester) async {
    for (final (platform, says) in [
      (TargetPlatform.android, 'Will be saved in your Downloads folder'),
      (TargetPlatform.macOS, 'Will be saved in your Downloads folder'),
      (TargetPlatform.iOS, "Will be saved in SkyStream's own files"),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final page = await _Page.open(
          tester,
          _film(),
          preset: FormFactorPreset.phonePortrait,
        );
        // A remote's OK is no key of an Apple device.
        await tester.tap(findStop(titleDownloadStop));
        await page.rest();
        await page.send([_link('One')]);
        expect(find.text(says), findsOneWidget, reason: platform.name);
        expect(find.text('Size unknown'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  testWidgets('a screen reader hears the size and what is wrong as they come, '
      'and never an address', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await _Page.open(tester, _film());
    final answer = Completer<DownloadCheck>();
    page.downloads.onCheck = (_) => answer.future;
    await page.begin([_link('One', url: 'https://cdn.test/a-secret/1.mkv')]);
    bool isLive(String label) => tester
        .getSemantics(find.bySemanticsLabel(label))
        .flagsCollection
        .isLiveRegion;
    expect(isLive('Checking…'), isTrue);
    answer.complete(const DownloadCheck(problem: DownloadProblem.linkExpired));
    await page.rest();
    expect(isLive('The link no longer works'), isTrue);
    expect(find.bySemanticsLabel(RegExp('a-secret')), findsNothing);
    expect(find.textContaining('a-secret'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a long name in large type fits a narrow phone', (tester) async {
    for (final locale in const [
      Locale('en'),
      Locale('hi'),
      Locale('kn'),
      Locale('ar'),
    ]) {
      final film = skyLoaded(
        title: 'The Long Way Round ' * 11,
        episodes: episodesOf(1),
      );
      final page = await _Page.open(
        tester,
        film,
        preset: FormFactorPreset.phonePortrait,
        window: const Size(320, 640),
        textScale: 2,
        locale: locale,
      );
      page.downloads.save(
        _idOf(film),
        const DownloadedCopy(path: '/media/f.mkv'),
      );
      await page.rest();
      await page.pressTitle();
      expect(find.byType(NfAlert), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$locale');
      await press(tester, 'B');
      page.downloads.put(_idOf(film), null);
      await page.rest();
      page.downloads.onCheck = (_) =>
          const DownloadCheck(problem: DownloadProblem.tooLarge);
      await page.begin([_link('One')]);
      expect(find.byType(NfAlert), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$locale');
    }
  });

  testWidgets('Esc on a computer is Cancel', (tester) async {
    final page = await _Page.open(tester, _film());
    await page.begin([_link('One')]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await page.rest();
    expect(page.isOpen, isFalse);
    expect(page.downloads.requests, isEmpty);
    expectFocus(titleDownloadStop);
  });
}

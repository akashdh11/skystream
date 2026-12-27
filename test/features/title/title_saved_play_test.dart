// Plan 4E, Task 4E-10 (4E-R11): what is saved plays first, before any link and
// without a network: Play, Resume, an episode and a page opened to play, for each
// kind of title. What plays when the file can't be had, how long a play waits for
// it, what takes that back, and that a page that saves nothing does what it always
// did. How the file is handed to a player is other_player_test.dart's. Every
// address is synthetic.
import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfEmptyState, NfMenuRow;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show TmdbNoKey, TmdbNotFound, TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionTimedOut, StremioVideo;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/common/playback/external_players.dart';
import 'package:skystream/common/playback/external_start.dart';
import 'package:skystream/common/widgets/site_checks_box.dart'
    show SiteChecksBox;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, playerSettingsProvider;
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayer;
import 'package:skystream/features/title/application/title_launcher.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/sources_panel_header.dart';
import 'package:skystream/features/title/presentation/title_states.dart'
    show TitleOffer;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_title_downloads.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/network_fakes.dart';
import 'support/page_support.dart' show HeldPage, tmdbSeries;
import 'support/page_view_support.dart';
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _play = 'title-play';
const _find = 'title-find-streams';
const _file = '/media/Films/saved.mkv';
const _outOfReach =
    "Can't reach the downloaded copy. Is the card or drive connected?";

final _film = skyLoaded(title: 'Glass Harbor', episodes: episodesOf(1));
final _tmdbFilm = tmdbLoaded();
final _tmdbSeries = tmdbSeries(seasons: const [1]);
final _stremioFilm = stremioLoaded();

/// A provider's film in two copies, without numbers.
LoadedTitle _inCopies() => skyLoaded(
  title: 'Glass Harbor',
  type: MultimediaContentType.movie,
  episodes: [
    for (final (at, name) in ['1080p', '720p'].indexed)
      Episode(name: name, url: 'https://site.test/c$at', season: 0, episode: 0),
  ],
);

final _mpv = externalPlayerById('mpv')!;
final _other = OtherPlayer(_mpv, _mpv.starts[TargetPlatform.linux]!);

DownloadId _idOf(LoadedTitle title, [Episode? episode]) =>
    DownloadId.of(playedItemOf(title), episode);

/// Downloads that count who asks for a file, and may keep them waiting.
final class _Downloads implements TitleDownloads {
  final given = FakeTitleDownloads();

  /// How often a file was asked for.
  int asked = 0;

  /// Holds a file back until the test completes it, when set.
  Completer<void>? slow;

  /// Holds back what is saved, when set.
  Completer<void>? untold;

  void save(LoadedTitle title, [Episode? episode]) =>
      given.save(_idOf(title, episode), const DownloadedCopy(path: _file));

  /// Saved, on a card that is out.
  void lose(LoadedTitle title, [Episode? episode]) => given.put(
    _idOf(title, episode),
    const DownloadState(phase: DownloadPhase.done),
  );

  @override
  Stream<Map<DownloadId, DownloadState>> watchTitle(MultimediaItem item) {
    final wait = untold;
    return wait == null
        ? given.watchTitle(item)
        : Stream.fromFuture(wait.future)
              .asyncExpand((_) => given.watchTitle(item));
  }

  @override
  Future<DownloadedCopy?> copyOf(
    MultimediaItem item, [
    Episode? episode,
  ]) async {
    asked++;
    if (slow case final slow?) await slow.future;
    return given.copyOf(item, episode);
  }

  @override
  Future<SavedTitle?> savedTitle(TitleTarget target) =>
      given.savedTitle(target);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Looks for what is saved of [title].
Future<SavedFound>? _look(HeldPage page, LoadedTitle title) =>
    page.launch.lookForSaved(SourcesRequest(title: title));

void main() {
  setUpAll(loadAppTestFonts);

  group('the look at the file', () {
    late _Downloads downloads;
    late FakeNavigator navigator;
    late FakeNetwork network;

    Future<HeldPage> open(LoadedTitle title) => loadedPage(
      title,
      config: debridOff,
      service: FakeDebridService(),
      navigator: navigator,
      more: [
        titleDownloadsProvider.overrideWithValue(downloads),
        deviceNetworkProvider.overrideWithValue(network),
      ],
    );

    setUp(() {
      downloads = _Downloads();
      navigator = FakeNavigator();
      network = FakeNetwork();
    });

    /// The page of [title], which has heard what is saved.
    Future<HeldPage> heard(LoadedTitle title) async {
      final page = await open(title);
      addTearDown(page.container.listen(page.key.saves, (_, _) {}).close);
      await pumpEventQueue();
      return page;
    }

    test('is not taken where nothing is saved', () async {
      final page = await heard(_film);
      expect(_look(page, _film), isNull);
      downloads.given.put(
        _idOf(_film),
        const DownloadState(phase: DownloadPhase.running),
      );
      await pumpEventQueue();
      expect(_look(page, _film), isNull);
      expect(downloads.asked, 0);
    });

    for (final (name, title) in [
      ("a provider's film", _film),
      ('a TMDB film', _tmdbFilm),
      ('a Stremio film', _stremioFilm),
    ]) {
      test('finds the file of $name, which plays as itself', () async {
        downloads.save(title);
        final page = await heard(title);
        final asked = network.asked;
        final found = await _look(page, title);
        expect(navigator.launches, isEmpty);
        final SavedFile(:request, :copy) = found! as SavedFile;
        await page.launch.playCopy(
          request,
          copy,
          sourceName: 'Downloaded',
          prompts: const NoPrompts(),
        );
        final launch = navigator.launches.single;
        expect(launch.preloadedStreams!.single.url, _file);
        expect(launch.videoUrl, SourcesRequest(title: title).videoUrl);
        expect(launch.item.url, title.item.url);
        expect(launch.episode, isNull);
        expect(network.asked, asked, reason: 'a file needs no network');
      });
    }

    test('of a film that was sent in several copies finds the one that is '
        'saved, but for who has picked another', () async {
      final film = _inCopies();
      final [first, second] = film.item.episodes!;
      downloads.save(film, second);
      final page = await heard(film);
      for (final asked in [null, first]) {
        final found = await page.launch.lookForSaved(
          SourcesRequest(title: film, episode: asked),
        );
        expect((found! as SavedFile).request.episode, second);
      }
      Future<SavedFound>? named(Episode episode) => page.launch.lookForSaved(
        SourcesRequest(title: film, episode: episode),
        isNamed: true,
      );
      expect(named(first), isNull);
      expect(await named(second), isA<SavedFile>());
    });

    for (final phase in [DownloadPhase.failed, DownloadPhase.running]) {
      test(
        'of a film in several copies finds the one that is saved, also where '
        'another is ${phase.name}',
        () async {
          final film = _inCopies();
          final [first, second] = film.item.episodes!;
          downloads
            ..given.put(
              _idOf(film, first),
              DownloadState(
                phase: phase,
                problem: phase == DownloadPhase.failed
                    ? DownloadProblem.linkExpired
                    : null,
              ),
            )
            ..save(film, second);
          final page = await heard(film);
          for (final asked in [null, first]) {
            final found = await page.launch.lookForSaved(
              SourcesRequest(title: film, episode: asked),
            );
            expect((found! as SavedFile).request.episode, second);
          }
        },
      );
    }

    test('that finds no file says so, and whether there is a network for the '
        'links', () async {
      downloads.lose(_film);
      final page = await heard(_film);
      for (final isUp in [true, false]) {
        network.say(isUp: isUp);
        expect(
          await _look(page, _film),
          isA<SavedOutOfReach>().having(
            (it) => it.hasNetwork,
            'has a network',
            isUp,
          ),
        );
      }
      expect(navigator.launches, isEmpty);
    });
  });

  /// The page of [title] over [downloads], landed.
  Future<OpenPage> openPageOver(
    WidgetTester tester,
    LoadedTitle title,
    _Downloads downloads, {
    FormFactorPreset preset = _phone,
    Size? window,
    bool autoPlay = false,
    bool land = true,
    FakeStarter? starter,
    FakeHistory? history,
    void Function(OpenPage page)? prepare,
  }) async {
    final page = await openTitle(
      tester,
      title,
      downloads: downloads,
      history: history,
      preset: preset,
      window: window,
      autoPlay: autoPlay,
      prepare: prepare,
      otherPlayer: starter == null ? null : _other,
      more: [
        if (starter != null) ...[
          externalStarterProvider.overrideWithValue(starter),
          playerSettingsProvider.overrideWithBuild(
            (_, _) => const PlayerSettings(),
          ),
        ],
      ],
    );
    await letLand(tester);
    if (land) {
      await page.land();
      await letLand(tester);
    }
    return page;
  }

  List<String?> files(OpenPage page) => [
    for (final launch in page.navigator.launches)
      launch.preloadedStreams?.first.url,
  ];

  Future<void> pressPlay(WidgetTester tester) async {
    await tester.tap(findStop(_play));
    await letLand(tester);
  }

  group('while the file is looked for', () {
    final opening = find.text('Opening…');

    /// The page of the film, whose Play was pressed, or that was opened to play,
    /// and waits for a slow file.
    Future<(OpenPage, _Downloads)> waiting(
      WidgetTester tester, {
      FormFactorPreset preset = _phone,
      bool autoPlay = false,
    }) async {
      final downloads = _Downloads()
        ..save(_film)
        ..slow = Completer();
      final page = await openPageOver(
        tester,
        _film,
        downloads,
        preset: preset,
        autoPlay: autoPlay,
        prepare: (page) => page.network.say(isUp: false),
      );
      if (autoPlay) {
        // It has pressed Play itself.
      } else if (preset == _tv) {
        expect(focusedStopId(), _play);
        await press(tester, 'O');
      } else {
        await tester.tap(findStop(_play));
      }
      await tester.pump();
      expect(opening, findsOneWidget);
      return (page, downloads);
    }

    testWidgets('Play says that it opens, and another press of it changes '
        'nothing', (tester) async {
      for (final preset in [_phone, _tv]) {
        final (page, downloads) = await waiting(tester, preset: preset);
        await tester.pump(const Duration(seconds: 2));
        expect(opening, findsOneWidget);
        if (preset == _tv) {
          await press(tester, 'O');
        } else {
          await tester.tap(findStop(_play));
        }
        await letLand(tester);
        expect(opening, findsOneWidget);
        expect(downloads.asked, 1);
        downloads.slow!.complete();
        await letLand(tester);
        expect(files(page), [_file]);
        expect(opening, findsNothing);
      }
    });

    final ways = <String, Future<void> Function(WidgetTester, OpenPage)>{
      'an arrow key': (tester, _) => press(tester, 'R'),
      'a touch beside Play': (tester, _) => tester.tapAt(const Offset(200, 60)),
      'the app going out of sight': (tester, _) async {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      },
      'leaving the page': (_, page) async => page.isOpen.value = false,
    };
    // Whoever pressed Play may look around until it plays, as ever.
    const isForAutoPlay = {'an arrow key', 'a touch beside Play'};
    for (final MapEntry(key: way, value: go) in ways.entries) {
      testWidgets('$way takes the play back', (tester) async {
        final (page, downloads) = await waiting(
          tester,
          preset: way == 'an arrow key' ? _tv : _phone,
          autoPlay: isForAutoPlay.contains(way),
        );
        await go(tester, page);
        await tester.pump();
        expect(opening, findsNothing);
        downloads.slow!.complete();
        await letLand(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(page.navigator.launches, isEmpty);
        expect(find.text(_outOfReach), findsNothing);
      });
    }

    testWidgets('nothing plays over what was opened meanwhile', (tester) async {
      final (page, downloads) = await waiting(tester);
      unawaited(
        Navigator.of(tester.element(findStop(_play))).push(
          PageRouteBuilder<void>(
            opaque: false,
            transitionDuration: Duration.zero,
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      downloads.slow!.complete();
      await letLand(tester);
      expect(page.navigator.launches, isEmpty);
      expect(opening, findsNothing);
    });

    testWidgets('a press of an episode plays that one instead', (tester) async {
      final series = skyLoaded(
        title: 'Hollow Peak',
        type: MultimediaContentType.series,
        episodes: episodesOf(3),
      );
      final downloads = _Downloads()
        ..save(series, series.item.episodes!.first)
        ..slow = Completer();
      final page = await openPageOver(tester, series, downloads);
      await tester.tap(findStop(_play));
      await tester.pump(const Duration(milliseconds: 100));
      expect(opening, findsOneWidget);
      await tester.tap(findStop('title-episode-1-2'));
      await letLand(tester);
      expect(files(page), [null]);
      expect(page.navigator.launches.single.episode?.episode, 2);
      downloads.slow!.complete();
      await letLand(tester);
      expect(page.navigator.launches, hasLength(1));
    });
  });

  group("a provider's title", () {
    testWidgets('plays its file, and with none its links as ever', (
      tester,
    ) async {
      for (final isSaved in [true, false]) {
        final downloads = _Downloads();
        if (isSaved) downloads.save(_film);
        final page = await openPageOver(tester, _film, downloads);
        await pressPlay(tester);
        expect(files(page), [if (isSaved) _file else null]);
        expect(downloads.asked, isSaved ? 1 : 0);
      }
    });

    testWidgets('opened to play waits to hear what is saved, for a moment', (
      tester,
    ) async {
      for (final comes in [true, false]) {
        final downloads = _Downloads()
          ..save(_film)
          ..untold = Completer();
        final page = await openPageOver(
          tester,
          _film,
          downloads,
          autoPlay: true,
        );
        expect(page.navigator.launches, isEmpty);
        if (comes) downloads.untold!.complete();
        await tester.pump(const Duration(milliseconds: 310));
        await letLand(tester);
        expect(files(page), [if (comes) _file else null]);
      }
    });

    testWidgets('whose file is slow plays its links after a second, with no '
        'word', (tester) async {
      final downloads = _Downloads()
        ..save(_film)
        ..slow = Completer();
      final page = await openPageOver(tester, _film, downloads);
      await pressPlay(tester);
      await tester.pump(const Duration(milliseconds: 950));
      expect(page.navigator.launches, isEmpty);
      await tester.pump(const Duration(milliseconds: 60));
      await letLand(tester);
      expect(files(page), [null]);
      expect(find.text(_outOfReach), findsNothing);
      // The file that comes then is for nobody.
      downloads.slow!.complete();
      await letLand(tester);
      expect(page.navigator.launches, hasLength(1));
    });

    testWidgets('whose file is slow and has no network waits for it', (
      tester,
    ) async {
      final downloads = _Downloads()
        ..save(_film)
        ..slow = Completer();
      final page = await openPageOver(tester, _film, downloads);
      page.network.say(isUp: false);
      await pressPlay(tester);
      await tester.pump(const Duration(seconds: 6));
      await letLand(tester);
      expect(page.navigator.launches, isEmpty);
      downloads.slow!.complete();
      await letLand(tester);
      expect(files(page), [_file]);
    });

    testWidgets('whose card is out plays its links, and says why once the '
        'player has closed; without a network it says so at once', (
      tester,
    ) async {
      for (final isUp in [true, false]) {
        final downloads = _Downloads()..lose(_film);
        final page = await openPageOver(tester, _film, downloads);
        page.network.say(isUp: isUp);
        final closed = page.navigator.gate = Completer();
        await pressPlay(tester);
        expect(files(page), [if (isUp) null]);
        expect(find.text(_outOfReach), isUp ? findsNothing : findsOneWidget);
        closed.complete();
        await letLand(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(_outOfReach), findsOneWidget);
        await tester.pump(const Duration(seconds: 10));
        await tester.pump(const Duration(seconds: 1));
      }
    });

    testWidgets('whose card is out says so before another player starts', (
      tester,
    ) async {
      final downloads = _Downloads()..lose(_film);
      final starter = FakeStarter(ExternalOutcome.started);
      final page = await openPageOver(
        tester,
        _film,
        downloads,
        starter: starter,
      );
      await pressPlay(tester);
      expect(find.text(_outOfReach), findsOneWidget);
      expect(page.navigator.launches, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('whose file never comes says so after ten seconds without a '
        'network', (tester) async {
      final downloads = _Downloads()
        ..save(_film)
        ..slow = Completer();
      final page = await openPageOver(tester, _film, downloads);
      page.network.say(isUp: false);
      await pressPlay(tester);
      await tester.pump(const Duration(milliseconds: 9900));
      expect(find.text('Opening…'), findsOneWidget);
      expect(find.text(_outOfReach), findsNothing);
      await tester.pump(const Duration(milliseconds: 1200));
      await letLand(tester);
      expect(find.text('Opening…'), findsNothing);
      expect(find.text(_outOfReach), findsOneWidget);
      expect(page.navigator.launches, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('in several copies plays the saved one by Play, and the links '
        'of another that is picked', (tester) async {
      final film = _inCopies();
      final downloads = _Downloads()..save(film, film.item.episodes![1]);
      final page = await openPageOver(
        tester,
        film,
        downloads,
        window: const Size(390, 1600),
      );
      await pressPlay(tester);
      expect(files(page), [_file]);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('1080p'));
      await letLand(tester);
      expect(files(page), [_file, null]);
      expect(
        page.navigator.launches.last.videoUrl,
        film.item.episodes!.first.url,
      );
    });

    testWidgets('of episodes plays the saved one from its file, and the others '
        'from their links', (tester) async {
      final series = skyLoaded(
        title: 'Hollow Peak',
        type: MultimediaContentType.series,
        episodes: episodesOf(3),
      );
      final downloads = _Downloads()..save(series, series.item.episodes![1]);
      final page = await openPageOver(tester, series, downloads);
      await tester.tap(findStop('title-episode-1-1'));
      await letLand(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(findStop('title-episode-1-2'));
      await letLand(tester);
      expect(files(page), [null, _file]);
      expect(page.navigator.launches.last.episode?.episode, 2);
    });
  });

  group('a TMDB title', () {
    for (final preset in [_phone, _tv]) {
      testWidgets('that is saved has Play first, from the first frame, with '
          'nobody on: ${preset.name}', (tester) async {
        final downloads = _Downloads()..save(_tmdbFilm);
        final page = await openPageOver(
          tester,
          _tmdbFilm,
          downloads,
          preset: preset,
          land: false,
        );
        expect(findStop(_play), findsOneWidget);
        final place = tester.getRect(findStop(_play));
        final find = tester.getRect(findStop(_find));
        await page.land();
        await letLand(tester);
        expect(tester.getRect(findStop(_play)), place);
        expect(tester.getRect(findStop(_find)), find);
        if (preset == _tv) {
          expect(focusedStopId(), _play);
          await press(tester, 'O');
          await letLand(tester);
        } else {
          await pressPlay(tester);
        }
        expect(files(page), [_file]);
      });
    }

    for (final (name, failure, other) in [
      ('without a key', const TmdbNoKey(), 'Enter a TMDB key'),
      ('with a key that is refused', const TmdbRefused(), 'Enter a TMDB key'),
      ('whose details fail', const TmdbNotFound(), 'Retry'),
    ]) {
      for (final isSaved in [true, false]) {
        testWidgets(
          '$name leads to Downloads ${isSaved ? 'when' : 'only when'} '
          'it is saved: $isSaved',
          (tester) async {
            final downloads = _Downloads();
            if (isSaved) downloads.save(_tmdbFilm);
            final page = await openPageOver(
              tester,
              _tmdbFilm,
              downloads,
              land: false,
            );
            await page.fail(failure);
            await letLand(tester);
            expect(
              {
                for (final offer in TitleOffer.values)
                  if (findStop(offer.stop).evaluate().isNotEmpty)
                    offer.labelOf(lookupAppLocalizations(const Locale('en'))),
              },
              {other, if (isSaved) 'Go to Downloads'},
            );
          },
        );
      }
    }

    testWidgets("a provider's film leads to Downloads too when its site fails, "
        'only when it is saved', (tester) async {
      for (final isSaved in [true, false]) {
        final downloads = _Downloads();
        if (isSaved) downloads.save(_film);
        final page = await openPageOver(tester, _film, downloads, land: false);
        await page.fail(
          const ExtensionTimedOut(skyPlugin, Duration(seconds: 90)),
        );
        await letLand(tester);
        expect(findStop('title-retry'), findsOneWidget);
        expect(
          findStop('title-downloads'),
          isSaved ? findsOneWidget : findsNothing,
        );
      }
    });

    testWidgets(
      "a provider's film leads to Downloads also when its load ended in a site "
      'check, under the box, and without one',
      (tester) async {
        for (final isSaved in [true, false]) {
          for (final state in [
            null,
            HostCheckState.needsPerson,
            HostCheckState.blocked,
          ]) {
            final downloads = _Downloads();
            if (isSaved) downloads.save(_film);
            final page = await openPageOver(
              tester,
              _film,
              downloads,
              land: false,
            );
            final now = clock.now();
            if (state != null) {
              page.checks
                ..put(
                  HostCheck(
                    host: 'vega.test',
                    state: state,
                    since: now,
                    metAt: now,
                    sources: page.checks.readSources.last!,
                  ),
                )
                ..emit();
              await letLand(tester);
            }
            await page.fail(const ExtensionNeedsPerson(skyPlugin, 'vega.test'));
            await letLand(tester);
            final (box, block) = state == null
                ? (findsNothing, findsOneWidget)
                : (findsOneWidget, findsNothing);
            expect(find.byType(SiteChecksBox), box);
            expect(find.byType(NfEmptyState), block);
            expect(findStop('title-verify'), block);
            expect(findStop('title-retry'), findsOneWidget);
            expect(
              findStop('title-downloads'),
              isSaved ? findsOneWidget : findsNothing,
            );
          }
        }
      },
    );

    testWidgets('that is saved while its page is open gets no Play', (
      tester,
    ) async {
      final downloads = _Downloads();
      await openPageOver(tester, _tmdbFilm, downloads);
      expect(findStop(_play), findsNothing);
      downloads.save(_tmdbFilm);
      await letLand(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(findStop(_play), findsNothing);
    });

    testWidgets('keeps Play where an episode is saved that Play does not play, '
        'and Play opens the links of its own', (tester) async {
      for (final isOn in [true, false]) {
        final episodes = tmdbEpisodesAt(1001, 1, 3);
        final downloads = _Downloads()..save(_tmdbSeries, episodes[1]);
        final page = await openPageOver(
          tester,
          _tmdbSeries,
          downloads,
          prepare: (page) {
            if (isOn) page.calls.switchOn(scrapers: 2);
          },
        );
        expect(findStop(_play), findsOneWidget);
        page.service.episodeLoads.single.answer(episodes);
        await letLand(tester);
        await tester.pump(const Duration(milliseconds: 400));
        expect(findStop(_play), findsOneWidget);
        await pressPlay(tester);
        await tester.pump(const Duration(milliseconds: 400));
        expect(downloads.asked, 0);
        expect(page.navigator.launches, isEmpty);
        expect(
          isOn
              ? find.byType(SourcesPanelHeader)
              : find.descendant(
                  of: find.byKey(const ValueKey('nf.toast')),
                  matching: find.text('Add a provider to start watching'),
                ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 10));
      }
    });

    testWidgets('that is out of reach says so and opens its links', (
      tester,
    ) async {
      final downloads = _Downloads()..lose(_tmdbFilm);
      final page = await openPageOver(
        tester,
        _tmdbFilm,
        downloads,
        prepare: (page) => page.calls.switchOn(scrapers: 2),
      );
      await pressPlay(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_outOfReach), findsOneWidget);
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
      expect(page.navigator.launches, isEmpty);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('plays a saved episode where it is pressed, and its menu has '
        'both the file and the links', (tester) async {
      final episodes = tmdbEpisodesAt(1001, 1, 3);
      final downloads = _Downloads()..save(_tmdbSeries, episodes[1]);
      final page = await openPageOver(
        tester,
        _tmdbSeries,
        downloads,
        prepare: (page) => page.calls.switchOn(scrapers: 2),
      );
      makeRoomForSources(tester);
      page.service.episodeLoads.single.answer(episodes);
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(findStop('title-episode-1-2'));
      await letLand(tester);
      expect(files(page), [_file]);
      expect(find.byType(SourcesPanelHeader), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await tester.longPress(findStop('title-episode-1-2'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NfMenuRow, 'Play'), findsOneWidget);
      await tester.tap(find.widgetWithText(NfMenuRow, 'Search for sources'));
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SourcesPanelHeader), findsOneWidget);
      expect(files(page), [_file]);
    });
  });

  testWidgets('an episode whose file is slow says so itself, and Play keeps '
      'its words', (tester) async {
    final episodes = tmdbEpisodesAt(1001, 1, 3);
    final downloads = _Downloads()
      ..save(_tmdbSeries, episodes[1])
      ..slow = Completer();
    final page = await openPageOver(
      tester,
      _tmdbSeries,
      downloads,
      prepare: (page) => page.calls.switchOn(scrapers: 2),
    );
    makeRoomForSources(tester);
    page.service.episodeLoads.single.answer(episodes);
    await letLand(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(findStop('title-episode-1-2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final opening = find.text('Opening…');
    expect(opening, findsOneWidget);
    expect(
      find.descendant(of: findStop('title-episode-1-2'), matching: opening),
      findsOneWidget,
    );
    downloads.slow!.complete();
    await letLand(tester);
    expect(files(page), [_file]);
    expect(opening, findsNothing);
  });

  group('a Stremio title', () {
    testWidgets('that is saved plays its file, and asks no add-on, also where '
        'none has its links', (tester) async {
      for (final isAlone in [true, false]) {
        final downloads = _Downloads()..save(_stremioFilm);
        final page = await openPageOver(
          tester,
          _stremioFilm,
          downloads,
          prepare: (page) => page.own.own = isAlone ? null : cinema,
        );
        await pressPlay(tester);
        expect(files(page), [_file]);
        expect(page.own.asks.where((ask) => ask.runs), isEmpty);
      }
    });

    testWidgets(
      'that is saved plays its file, also when Play is pressed before '
      'that is known and its add-on never answers',
      (tester) async {
        for (final isSaved in [true, false]) {
          final downloads = _Downloads()..untold = Completer();
          if (isSaved) downloads.save(_stremioFilm);
          final page = await openPageOver(
            tester,
            _stremioFilm,
            downloads,
            prepare: (page) => page.own.own = cinema,
          );
          await tester.tap(findStop(_play));
          await tester.pump(const Duration(milliseconds: 200));
          expect(files(page), isEmpty);
          downloads.untold!.complete();
          await letLand(tester);
          expect(files(page), isSaved ? [_file] : isEmpty);
          if (isSaved) continue;
          const address = 'https://cdn.test/own.m3u8';
          page.own.asks.lastWhere((ask) => ask.runs).answer([
            stremioStream(cinema, address),
          ]);
          await letLand(tester);
          await tester.pump(const Duration(milliseconds: 300));
          expect(files(page), [address]);
          await tester.pump(const Duration(seconds: 2));
        }
      },
    );

    testWidgets('that no add-on of its own has links for shows no button until '
        'it is known what is saved', (tester) async {
      for (final isSaved in [true, false]) {
        final downloads = _Downloads()..untold = Completer();
        if (isSaved) downloads.save(_stremioFilm);
        await openPageOver(
          tester,
          _stremioFilm,
          downloads,
          land: false,
          prepare: (page) => page.own.own = null,
        );
        expect(findStop(_play), findsNothing);
        expect(findStop(_find), findsNothing);
        downloads.untold!.complete();
        await letLand(tester);
        expect(findStop(_play), isSaved ? findsOneWidget : findsNothing);
        expect(findStop(_find), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
      }
    });

    testWidgets('that is saved has the focus on Play, and nothing moves for '
        'it', (tester) async {
      final downloads = _Downloads()
        ..save(_stremioFilm)
        ..untold = Completer();
      final page = await openPageOver(
        tester,
        _stremioFilm,
        downloads,
        preset: _tv,
        land: false,
        prepare: (page) => page.own.own = null,
      );
      downloads.untold!.complete();
      await letLand(tester);
      final place = tester.getRect(findStop(_find));
      expect(focusedStopId(), _play);
      await page.land();
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(focusedStopId(), _play);
      expect(tester.getRect(findStop(_find)), place);
    });

    testWidgets('of episodes, of which another is saved than Play plays, keeps '
        'its buttons where they are', (tester) async {
      final series = stremioLoaded(
        type: 'series',
        id: 'tt1',
        videos: [
          for (final n in [1, 2])
            StremioVideo(id: 'tt1:1:$n', title: '$n', season: 1, episode: n),
        ],
      );
      final downloads = _Downloads()..save(series, series.item.episodes![1]);
      final page = await openPageOver(
        tester,
        series,
        downloads,
        land: false,
        prepare: (page) => page.own.own = null,
      );
      final places = [
        for (final stop in [_play, _find]) tester.getRect(findStop(stop)),
      ];
      await page.land();
      await letLand(tester);
      expect([
        for (final stop in [_play, _find]) tester.getRect(findStop(stop)),
      ], places);
    });

    testWidgets('opened to play, with its card out, plays its own links', (
      tester,
    ) async {
      final downloads = _Downloads()..lose(_stremioFilm);
      final page = await openPageOver(
        tester,
        _stremioFilm,
        downloads,
        autoPlay: true,
        prepare: (page) => page.own.own = cinema,
      );
      await tester.pump(const Duration(milliseconds: 300));
      const address = 'https://cdn.test/own.m3u8';
      page.own.asks.lastWhere((ask) => ask.runs).answer([
        stremioStream(cinema, address),
      ]);
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(files(page), [address]);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('opened to play plays its file, also when it lands before that '
        'is known to be saved', (tester) async {
      final downloads = _Downloads()
        ..save(_stremioFilm)
        ..untold = Completer();
      final page = await openPageOver(
        tester,
        _stremioFilm,
        downloads,
        autoPlay: true,
        prepare: (page) => page.own.own = null,
      );
      expect(page.navigator.launches, isEmpty);
      downloads.untold!.complete();
      await letLand(tester);
      expect(files(page), [_file]);
    });

    testWidgets('that is out of reach says so and plays its own links', (
      tester,
    ) async {
      final downloads = _Downloads()..lose(_stremioFilm);
      final page = await openPageOver(
        tester,
        _stremioFilm,
        downloads,
        prepare: (page) => page.own.own = cinema,
      );
      await pressPlay(tester);
      expect(find.text(_outOfReach), findsOneWidget);
      expect(find.text('Opening…'), findsOneWidget);
      expect(downloads.asked, 1);
      const address = 'https://cdn.test/own.m3u8';
      page.own.asks.lastWhere((ask) => ask.runs).answer([
        stremioStream(cinema, address),
      ]);
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(files(page), [address]);
      expect(downloads.asked, 1);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('opened to play plays its file', (tester) async {
      final downloads = _Downloads()..save(_stremioFilm);
      final page = await openPageOver(
        tester,
        _stremioFilm,
        downloads,
        autoPlay: true,
        prepare: (page) => page.own.own = null,
      );
      await letLand(tester);
      expect(files(page), [_file]);
    });

    testWidgets('opened to play plays its file, also where the history answers '
        'late', (tester) async {
      final row = rowOf(_stremioFilm.item.url, null);
      final history = FakeHistory(row: row)..row.hold();
      final page = await openPageOver(
        tester,
        _stremioFilm,
        _Downloads()..save(_stremioFilm),
        autoPlay: true,
        history: history,
        prepare: (page) => page.own.own = null,
      );
      expect(findStop(_play), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 700));
      // It waits for the place to go on from.
      expect(files(page), isEmpty);
      history.row.letGo();
      await letLand(tester);
      expect(files(page), [_file]);
    });

    testWidgets('whose details do not come leads to Downloads, and to no '
        'add-on, which stood there at no time', (tester) async {
      for (final preset in [_phone, _tv]) {
        final page = await openPageOver(
          tester,
          _stremioFilm,
          _Downloads()..save(_stremioFilm),
          preset: preset,
          land: false,
          prepare: (page) {
            page.own
              ..own = null
              ..addons = 0;
            page.network.say(isUp: false);
          },
        );
        final addons = findStop(TitleOffer.addons.stop);
        expect(findStop(_play), findsOneWidget);
        expect(addons, findsNothing);
        await page.fail(const TmdbNotFound());
        await tester.pumpAndSettle();
        expect(addons, findsNothing, reason: preset.name);
        expect(findStop(TitleOffer.downloads.stop), findsOneWidget);
      }
    });
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart'
    show ExternalPlayerWords;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfProgressBar;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/sources/source_row.dart' show SourceReach;
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/network_buffer.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/panel_finders.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The panel as the screen drives it: Options opens the panel and the viewer
/// selects a tab. A pick reaches the engine, and a failover updates the panel
/// that is already up. The panel's own behaviour is pinned under presentation/;
/// this file is about the wiring between the two.
///
/// An episode advance under an open panel is the one moment every input the
/// panel reads changes media at once, so most of what is here is about that.
///
/// A probe is made slow with `runWithClient` and a client that holds its
/// requests. A dead candidate refuses the probe's ranged GET - the client
/// throws - and answers the HEAD it falls back to with a 4xx. A live one
/// answers like a media server, serving the range: a plain 200 to a ranged
/// request says the server ignores ranges, which the row calls "Can't seek",
/// and a body the probe reads is a stream under flutter_test's fake async.
///
/// History with a position and a length for named episode URLs, so the panel
/// has something real to read. Everything else answers zero, as [NoHistory].
class _SeededHistory extends NoHistory {
  _SeededHistory({required this.positions, required this.durations});

  final Map<String, int> positions;
  final Map<String, int> durations;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => switch (episode) {
    Episode(:final url) => (
      positionMs: positions[url] ?? 0,
      durationMs: durations[url] ?? 0,
      updatedAtMs: 0,
    ),
    null => null,
  };
}

/// Episodes marked watched by hand from the details screen. An explicit mark
/// is the answer `isWatched` returns before it looks at a position at all.
class _MarkedWatched extends QuietEpisodeWatch {
  _MarkedWatched(this.urls);

  final Set<String> urls;

  @override
  bool? getExplicitState(String mainUrl, Episode episode) =>
      urls.contains(episode.url) ? true : null;
}

/// What three episodes are called. A name that is only a number is none.
const _names = ['Ebb', 'Flood', 'Slack water'];

/// The episode row whose title mentions [needle]. A title is built from the
/// number and the name (`2. Flood`), so a test that means "the row for episode 2"
/// cannot match on the raw name.
Finder _episodeRow(String needle) =>
    panelRowsThat((row) => row.name.contains(needle));

/// The value of the progress bar across the foot of [needle]'s still, or null
/// when that row has none.
double? _rowBar(WidgetTester tester, String needle) {
  expect(_episodeRow(needle), findsOneWidget);
  final bars = tester
      .widgetList<NfProgressBar>(
        find.descendant(
          of: _episodeRow(needle),
          matching: find.byType(NfProgressBar, skipOffstage: false),
        ),
      )
      .toList();
  expect(bars.length, lessThanOrEqualTo(1), reason: 'one bar per row at most');
  return bars.isEmpty ? null : bars.single.value;
}

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(() {
    installEngineMocks();
  });
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  /// Bare paths, so the resolver's health probe answers without a socket.
  const streams = <StreamResult>[
    StreamResult(url: '/sources/alpha.mkv', source: 'Alpha', providerName: 'A'),
    StreamResult(url: '/sources/beta.mkv', source: 'Beta', providerName: 'B'),
    StreamResult(url: '/sources/gamma.mkv', source: 'Gamma', providerName: 'C'),
  ];

  /// The source playing fails again and again until [done]. A source that
  /// has played is reopened after each of the 1, 2, 4 and 8 s back-offs - a
  /// local file can't be checked - and its fifth failure fails over; one that
  /// never played fails over at once (spec 2).
  Future<void> failUntil(WidgetTester tester, bool Function() done) async {
    var position = 1600;
    for (var i = 0; i < 12 && !done(); i++) {
      position += 100;
      await sendEvent(tester, snapshot(state: 'error', position: position));
      await tester.pump(const Duration(seconds: 8));
      await settle(tester);
    }
  }

  /// Opens the panel from the bottom bar, the way a remote does, and waits
  /// out the slide-in.
  Future<void> openFromBar(WidgetTester tester, String tooltip) async {
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    // The tests' letters are wide: the tab may lie beyond the panel's edge.
    await tester.ensureVisible(find.text(tooltip));
    await settle(tester);
    await tester.tap(find.text(tooltip));
    await settle(tester);
    expect(find.byKey(PlayerKeys.panel), findsOneWidget);
  }

  /// Whether whatever holds focus is inside the panel.
  ///
  /// The alternative is the enclosing route scope, where focus lands when
  /// every row that could hold it unmounts. A remote cannot get out of that
  /// state, and the player's focus rules forbid it.
  bool focusInPanel() => focusedWithin(PlayerKeys.panel) != null;

  /// The titles of every source row the open panel is showing: none while it
  /// is on another tab.
  List<String> sourceRows(WidgetTester tester) =>
      find
          .byKey(
            PlayerKeys.panelBody(PlayerPanelTab.sources),
            skipOffstage: false,
          )
          .evaluate()
          .isEmpty
      ? const <String>[]
      : panelRows(tester);

  /// A two-episode show whose first episode is handed in already resolved and
  /// whose second has to be resolved through a plugin. The episode swap is the
  /// one place the panel's inputs change media underneath it.
  final firstEpisode = Episode(
    name: 'Ep 01',
    url: 'https://example.com/e1.mp4',
    season: 1,
    episode: 1,
  );
  final nextEpisode = Episode(
    name: 'Ep 02',
    url: 'https://example.com/e2.mp4',
    season: 1,
    episode: 2,
  );
  final show = MultimediaItem(
    title: 'Show',
    url: 'https://example.com/show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
    episodes: [firstEpisode, nextEpisode],
    // Matched by name against the plugins the extension manager lists, which
    // is how the next episode gets resolved at all.
    provider: _FakePlugin.pluginName,
  );

  /// The same three candidates over http, so that their health probe goes
  /// through the client the test installs and can be held in flight.
  const probedStreams = <StreamResult>[
    StreamResult(
      url: 'https://cdn.test/alpha.mkv',
      source: 'Alpha',
      providerName: 'A',
    ),
    StreamResult(
      url: 'https://cdn.test/beta.mkv',
      source: 'Beta',
      providerName: 'B',
    ),
    StreamResult(
      url: 'https://cdn.test/gamma.mkv',
      source: 'Gamma',
      providerName: 'C',
    ),
  ];

  /// What the plugin answers for the second episode. Bare paths again, so its
  /// probe needs no socket.
  const nextStreams = <StreamResult>[
    StreamResult(url: '/sources/delta.mkv', source: 'Delta', providerName: 'D'),
    StreamResult(
      url: '/sources/epsilon.mkv',
      source: 'Epsilon',
      providerName: 'E',
    ),
  ];

  /// The second episode's candidates over http, so that its probe is the one
  /// held in flight.
  const probedNextStreams = <StreamResult>[
    StreamResult(
      url: 'https://cdn.test/delta.mkv',
      source: 'Delta',
      providerName: 'D',
    ),
    StreamResult(
      url: 'https://cdn.test/epsilon.mkv',
      source: 'Epsilon',
      providerName: 'E',
    ),
  ];

  /// The show playing its first episode, with the disk lookup every advance
  /// opens with held shut so the advance can be looked at halfway through.
  ///
  /// The first episode's links are handed over, unless [handedOver] is false:
  /// then the plugin answers for it too, and its links are checked three at
  /// once.
  ///
  /// Hands back a getter: the download service is built the first time the
  /// advance reads it, which is after this returns.
  Future<GatedDownloads Function()> pumpShow(
    WidgetTester tester, {
    List<StreamResult> episodeOne = streams,
    List<StreamResult> episodeTwo = nextStreams,
    bool handedOver = true,
  }) async {
    late GatedDownloads downloads;
    await pumpPlayer(
      tester,
      item: show,
      episode: firstEpisode,
      videoUrl: firstEpisode.url,
      preloadedStreams: handedOver ? episodeOne : null,
      overrides: [
        downloadServiceProvider.overrideWith(
          (ref) => downloads = GatedDownloads(ref),
        ),
        extensionManagerProvider.overrideWith(
          () => _FakeExtensions(
            _FakePlugin(<String, List<StreamResult>>{
              if (!handedOver) firstEpisode.url: episodeOne,
              nextEpisode.url: episodeTwo,
            }),
          ),
        ),
      ],
    );
    return () => downloads;
  }

  /// Whether whatever holds focus is one of the player's controls - a bar
  /// button or the key sink, not the route scope behind them.
  bool focusOnControls() =>
      focusedWithin(PlayerKeys.controls) != null ||
      FocusManager.instance.primaryFocus?.debugLabel == PlayerKeys.keySinkFocus;

  testWidgets(
    'an episode advance under an open panel drops the finished episode\'s '
    'sources instead of leaving them to be picked',
    variant: texturePlatform,
    (tester) async {
      final downloads = await pumpShow(tester);
      await sendFirstFrame(tester);
      final l10n = await english();

      await openFromBar(tester, l10n.sources);
      expect(sourceRows(tester), <String>['Alpha', 'Beta', 'Gamma']);
      expect(panelRowsOn(tester), <String>['Alpha']);

      // The episode runs out with the panel still up and the next one starts
      // resolving, which for a torrent takes minutes. The near-end position is
      // load-bearing: an ending with no numbers behind it is a truncated
      // stream, which the screen fails over rather than advancing on.
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);

      expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
      expect(
        sourceRows(tester),
        isEmpty,
        reason:
            'the keep-previous rule is about a re-resolve of the same media. '
            'Kept across an advance it left the viewer reading the finished '
            'episode\'s source list, with no tick on it, and a pick there '
            'acted on media that is no longer playing',
      );
      expect(panelText('Alpha'), findsNothing);
      expect(
        focusInPanel(),
        isTrue,
        reason:
            'the tab the viewer was on went away with the list, so the panel '
            'has to hand focus to the one that replaced it. Falling back to '
            'the route scope is the one state the player\'s focus rules '
            'forbid, and on a remote it is a dead panel',
      );

      // The new episode's own list arrives and the tab comes back with it, so
      // nothing is stranded: a remote has rows to land on again.
      downloads().gate.complete();
      await settle(tester);

      expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
      expect(sourceRows(tester), <String>['Delta', 'Epsilon']);
      expect(panelRowsOn(tester), <String>['Delta']);
      expect(focusInPanel(), isTrue, reason: 'and again when it comes back');

      // Its picture brings controls of its own. They stay away until the panel
      // has gone, as those did that opened it.
      await sendEvent(tester, snapshot(position: 9000));
      await settle(tester);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
      expect(filmControls(tester).mode.value, ChromeMode.hidden);
      expect(focusInPanel(), isTrue);

      await sendBack(tester);
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(filmControls(tester).mode.value, ChromeMode.full);
      expect(focusOnControls(), isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a probe still in flight from the finished episode cannot chip the new '
    'episode\'s rows',
    variant: texturePlatform,
    (tester) async {
      // Alpha answers at once, so the first episode opens on it; Beta and
      // Gamma are held, which is what a real probe against a slow CDN does -
      // the resolve returns the moment the best candidate is known and the
      // losing probes keep running for seconds behind it.
      final held = Completer<void>();
      final client = MockClient((request) async {
        // Alpha, and the next episode's own two, answer at once.
        for (final instant in const <String>['alpha', 'delta', 'epsilon']) {
          if (request.url.path.contains(instant)) {
            return http.Response(
              '',
              206,
              headers: {
                'content-type': 'video/x-matroska',
                'content-range': 'bytes 0-1023/1048576',
              },
            );
          }
        }
        await held.future;
        // A refused ranged GET sends the probe on to a HEAD, and a 4xx there
        // is how a dead candidate reads on the wire.
        if (request.method == 'HEAD') return http.Response('', 404);
        throw http.ClientException('refused', request.url);
      });

      await http.runWithClient(() async {
        // The next episode's sources are real links, not bare paths: a path
        // is a local file the probe cannot look at, so its row would say
        // Unknown whatever a stray probe claimed - and prove nothing here.
        final downloads = await pumpShow(
          tester,
          episodeOne: probedStreams,
          episodeTwo: probedNextStreams,
          handedOver: false,
        );
        await sendFirstFrame(tester);
        final l10n = await english();
        await openFromBar(tester, l10n.sources);
        expect(sourceRows(tester), <String>['Alpha', 'Beta', 'Gamma']);
        expect(
          sourceReaches(tester),
          [SourceReach.reachable, SourceReach.checking, SourceReach.checking],
          reason:
              'Beta and Gamma are still being probed, which is the point: a '
              'ring turns on their rows',
        );

        // The episode ends under the open panel and the next one resolves.
        // Two candidates, both instantly healthy, so what a row knows from here
        // on is what this episode's own probe found. The near-end
        // position is load-bearing: an ending with no numbers behind it is a
        // truncated stream, which the screen fails over rather than advancing
        // on.
        await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
        await sendEvent(tester, snapshot(state: 'ended'));
        downloads().gate.complete();
        await settle(tester);
        expect(sourceRows(tester), <String>['Delta', 'Epsilon']);
        const both = [SourceReach.reachable, SourceReach.reachable];
        expect(
          sourceReaches(tester),
          both,
          reason: 'the one that plays says that in place of "Reachable"',
        );

        // Now the finished episode's probes answer. They are keyed by index
        // into a list that is not on screen any more.
        held.complete();
        await settle(tester);

        expect(
          sourceReaches(tester),
          both,
          reason:
              'a probe belongs to the resolve that asked for it. Index 1 of '
              'the previous episode\'s candidates is not index 1 of this '
              'one\'s, and marking it unreachable says the new source is dead',
        );
        expect(sourceRows(tester), <String>['Delta', 'Epsilon']);

        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets(
    'the next episode\'s own candidates hold the Sources tab through its '
    'probe, and a pick there plays that row',
    variant: texturePlatform,
    (tester) async {
      // The window that reaches both halves of the keep-previous rule: the
      // next episode's candidate list is known and its probe has not answered,
      // so the tab has rows for a remote to land on and nothing resolved
      // behind them to switch away from.
      final held = Completer<void>();
      final client = MockClient((request) async {
        await held.future;
        if (request.method == 'HEAD') return http.Response('', 404);
        throw http.ClientException('refused', request.url);
      });

      await http.runWithClient(() async {
        final downloads = await pumpShow(tester, episodeTwo: probedNextStreams);
        await sendFirstFrame(tester);
        final l10n = await english();

        await openFromBar(tester, l10n.sources);
        // A minute from the end, then end of media. An ending with no numbers
        // behind it is a truncated stream, which the screen fails over rather
        // than advancing on.
        await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
        await sendEvent(tester, snapshot(state: 'ended'));
        downloads().gate.complete();
        await settle(tester);

        expect(
          sourceRows(tester),
          <String>['Delta', 'Epsilon'],
          reason:
              'the candidates arrive before the resolution, and the list '
              'stands from then on. Emptied here, the focused row would '
              'unmount and nothing in the panel would hold focus',
        );
        expect(sourceReaches(tester), [
          SourceReach.checking,
          SourceReach.checking,
        ], reason: 'a ring turns on each while it is looked at');
        expect(
          panelRowsOn(tester),
          isEmpty,
          reason: 'nothing is playing, so no row wears the tick',
        );
        final opened = engineOpens().length;

        await tester.tap(panelText('Epsilon'));
        await settle(tester);

        // The list on screen is this resolve's own, so the row the viewer
        // chose means what it says: the check ends on it rather than the
        // press doing nothing until the probe decides for them.
        expect(
          engineOpens(),
          hasLength(opened + 1),
          reason: 'a pick during the check ends it on that row',
        );
        expect(engineOpens().last.url, 'https://cdn.test/epsilon.mkv');

        // Let the resolve finish so no probe is left in flight.
        held.complete();
        await settle(tester);

        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets(
    'a torrent session holds the server, and lets go of it when it leaves',
    variant: texturePlatform,
    (tester) async {
      // The server stops when its last holder lets go, not when this
      // player goes: an external player may still be playing from it.
      final torrents = _FakeTorrents();
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(
            url: 'magnet:?xt=urn:btih:film',
            source: 'Torrent 1080p',
            providerName: 'T',
          ),
        ],
        overrides: [torrentServiceProvider.overrideWithValue(torrents)],
      );
      await sendFirstFrame(tester);
      expect(torrents.holds, <String>['hold']);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(torrents.holds, <String>['hold', 'release']);
    },
  );

  testWidgets(
    'a torrent hands TorrServer the size the viewer picked, split to keep '
    'some of it behind the playhead',
    variant: texturePlatform,
    (tester) async {
      // TorrServer holds a torrent's pieces and the player reads them through
      // it, so both get a buffer, and a size the viewer picked is meant for
      // both.
      final torrents = _FakeTorrents();
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(
            url: 'magnet:?xt=urn:btih:film',
            source: 'Torrent 1080p',
            providerName: 'T',
          ),
        ],
        settings: const PlayerSettings(bufferOverrideMb: 256),
        overrides: [torrentServiceProvider.overrideWithValue(torrents)],
      );
      await sendFirstFrame(tester);

      expect(torrents.cacheMb, 256, reason: 'the size picked, not a constant');
      expect(
        torrents.readAheadPercent,
        torrentReadAheadPercent(256),
        reason: 'and the split that leaves a backward window behind it',
      );
      // The remainder is what a step back is played from.
      final behindMb = 256 * (100 - torrents.readAheadPercent!) / 100;
      expect(
        behindMb,
        greaterThanOrEqualTo(8),
        reason: 'enough for the ten second step the seek controls take',
      );
      expect(
        torrents.calls,
        <String>['buffer', 'url'],
        reason:
            "the sizes reach the service before the torrent is added: "
            "TorrServer's write drops every torrent it holds",
      );

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );

  testWidgets(
    "on Auto a torrent's cache comes from the buffer rule, and a film over "
    'HTTP sends TorrServer nothing',
    variant: texturePlatform,
    (tester) async {
      final torrents = _FakeTorrents();
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(
            url: 'magnet:?xt=urn:btih:film',
            source: 'Torrent 1080p',
            providerName: 'T',
          ),
        ],
        overrides: [torrentServiceProvider.overrideWithValue(torrents)],
      );
      await sendFirstFrame(tester);

      // 172 MB wanted (180 s at 1080p's 8 Mbit/s), rounded up to a step
      // within the harness device's 256 MB cap.
      expect(torrents.cacheMb, 256);
      await sendEvent(tester, snapshot(state: 'paused'));
      await tester.pumpWidget(const SizedBox());

      final none = _FakeTorrents();
      await pumpPlayer(
        tester,
        overrides: [torrentServiceProvider.overrideWithValue(none)],
      );
      await sendFirstFrame(tester);
      expect(none.cacheMb, isNull);

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );

  testWidgets(
    'a hand-picked pack file drops season and episode from the subtitle '
    'search target',
    variant: texturePlatform,
    (tester) async {
      final torrents = _FakeTorrents();
      await pumpPlayer(
        tester,
        item: show,
        episode: firstEpisode,
        videoUrl: firstEpisode.url,
        preloadedStreams: const <StreamResult>[
          StreamResult(
            url: 'magnet:?xt=urn:btih:pack',
            source: 'Torrent Pack',
            providerName: 'T',
          ),
        ],
        overrides: [
          torrentServiceProvider.overrideWithValue(torrents),
          // The show names a plugin, so resolution asks the extension
          // manager for it - and the real one reads the extension runtimes.
          extensionManagerProvider.overrideWith(
            () => _FakeExtensions(
              _FakePlugin(const <String, List<StreamResult>>{}),
            ),
          ),
        ],
      );
      await sendFirstFrame(tester);
      final l10n = await english();

      // Opened first and left up: the file list arrives from the three-second
      // poll, and the bars would have hidden themselves by then.
      await openFromBar(tester, l10n.subtitles);
      expect(
        find.byKey(PlayerKeys.panelBody(PlayerPanelTab.subtitles)),
        findsOneWidget,
      );
      // What the search page under this tab searches for.
      var target = playerHooks(tester).debugPanelData.value.subtitleTarget;
      expect(
        (target?.season, target?.episode),
        (1, 1),
        reason: 'the URL match says episode one is playing, and it is',
      );

      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await pressPanelTab(tester, PlayerPanelTab.files);
      await settle(tester);
      expect(panelText(nameInParts('Behind the scenes.mkv')), findsOneWidget);

      // The viewer picks a file out of the pack that names no episode. What is
      // playing is now whatever that file is - not the episode the URL match
      // named - so a subtitle search scoped to S01E01 would be scoped to the
      // wrong episode.
      await tester.tap(panelText(nameInParts('Behind the scenes.mkv')));
      await settle(tester);
      expect(
        find.byKey(PlayerKeys.panel),
        findsNothing,
        reason: 'closed on pick',
      );

      // The pick reopens the engine on the new file, so the chrome only comes
      // back once that file has produced a frame.
      await sendEvent(tester, snapshot(position: 2000));
      await settle(tester);
      expect(
        torrents.calls.where((call) => call == 'buffer'),
        hasLength(1),
        reason:
            'a pack file is served by the torrent already loaded: it '
            'hands TorrServer nothing',
      );

      await openFromBar(tester, l10n.subtitles);
      target = playerHooks(tester).debugPanelData.value.subtitleTarget;
      expect(target?.title, 'Show', reason: 'the show is still the show');
      expect(
        (target?.season, target?.episode),
        (null, null),
        reason:
            'a hand-picked pack file may not be the episode the screen '
            'thinks is playing, so the search is scoped to the show rather '
            'than to an episode it cannot vouch for',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  // The pack is one source, whichever of its files plays.
  testWidgets(
    'after a hand-picked pack file, the next episode goes on from the pack',
    variant: texturePlatform,
    (tester) async {
      final pack = StreamResult(
        url: 'magnet:?xt=urn:btih:pack',
        source: 'Torrent Pack 720p',
        providerName: 'T',
        quality: 720,
        bingeGroup: 'pack-720',
        subtitles: [
          SubtitleFile(url: 'https://cdn.test/one.srt', label: 'English'),
        ],
      );
      await pumpPlayer(
        tester,
        item: show,
        episode: firstEpisode,
        videoUrl: firstEpisode.url,
        preloadedStreams: [pack],
        overrides: [
          torrentServiceProvider.overrideWithValue(_FakeTorrents()),
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
          extensionManagerProvider.overrideWith(
            () => _FakeExtensions(
              _FakePlugin(<String, List<StreamResult>>{
                nextEpisode.url: const <StreamResult>[
                  StreamResult(
                    url: '/sources/other-1080.mkv',
                    source: 'Other 1080p',
                    quality: 1080,
                    bingeGroup: 'other-1080',
                  ),
                  StreamResult(
                    url: '/sources/pack-720.mkv',
                    source: 'Pack 720p',
                    quality: 720,
                    bingeGroup: 'pack-720',
                  ),
                ],
              }),
            ),
          ),
        ],
      );
      await sendFirstFrame(tester);
      final l10n = await english();
      await openFromBar(tester, l10n.subtitles);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await pressPanelTab(tester, PlayerPanelTab.files);
      await settle(tester);
      await tester.tap(panelText(nameInParts('Behind the scenes.mkv')));
      await settle(tester);

      final picked = playerHooks(tester).debugPanelData.value.sources.single;
      expect(picked.url, 'http://127.0.0.1:9/pack/2');
      expect(picked.source, 'Torrent (Behind the scenes.mkv)');
      expect(
        picked.subtitles ?? const <SubtitleFile>[],
        isEmpty,
        reason: 'those were for the file before',
      );

      // Its end isn't the episode's, so nothing goes on by itself: the viewer
      // asks for the next one.
      await sendFirstFrame(tester);
      playerHooks(tester).debugNext!();
      await settle(tester);

      expect(engineOpens().last.url, endsWith('/pack-720.mkv'));
      await tester.pumpWidget(const SizedBox());
    },
  );

  // A picture on screen is proof the check cannot beat: the source playing
  // reads reachable even where the probe never looked, as with a local file.
  testWidgets(
    'the source on screen never says it was not checked',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(url: '/sources/alpha.mkv', source: 'Alpha'),
          StreamResult(url: '/sources/beta.mkv', source: 'Beta'),
        ],
      );
      await sendFirstFrame(tester);
      final l10n = await english();
      await openFromBar(tester, l10n.sources);

      expect(panelRows(tester), <String>['Alpha', 'Beta']);
      expect(
        sourceReaches(tester),
        [SourceReach.reachable, SourceReach.notChecked],
        reason:
            'a local file nobody has played is still not checked, and the one '
            'that plays says so in place of "Reachable"',
      );
      expect(panelRowsOn(tester), <String>['Alpha']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Audio opens on Audio', variant: texturePlatform, (tester) async {
    await pumpPlayer(tester, preloadedStreams: streams);
    await sendFirstFrame(tester);
    final l10n = await english();

    await openFromBar(tester, l10n.audio);

    expect(find.text(l10n.noAudioTracksReported), findsOneWidget);
    expect(
      find.byKey(PlayerKeys.panelBody(PlayerPanelTab.sources)),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Episodes opens on Episodes', variant: texturePlatform, (
    tester,
  ) async {
    final episodes = List<Episode>.generate(
      3,
      (i) => Episode(
        name: _names[i],
        url: 'https://example.com/e${i + 1}.mp4',
        season: 1,
        episode: i + 1,
      ),
    );
    final show = MultimediaItem(
      title: 'Show',
      url: 'https://example.com/show',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: episodes,
      provider: 'Remote',
    );
    await pumpPlayer(
      tester,
      item: show,
      episode: episodes[1],
      videoUrl: episodes[1].url,
    );
    await sendFirstFrame(tester);
    final l10n = await english();

    await openFromBar(tester, l10n.episodes);

    expect(
      find.byKey(PlayerKeys.panelBody(PlayerPanelTab.episodes)),
      findsOneWidget,
    );
    expect(find.textContaining('Ebb'), findsOneWidget);
    expect(find.textContaining('Slack water'), findsOneWidget);
    expect(
      panelRowsOn(tester).single,
      contains('Flood'),
      reason: 'the episode playing carries the tick',
    );

    await tester.pumpWidget(const SizedBox());
  });

  // The only test that proves the panel's watched marks are wired up.
  // The panel's own tests hand `episodeProgress` straight to it, so they pass
  // whether or not anything in the app ever supplies one. The screen is the
  // only possible supplier: the panel reads neither of the two stores itself.
  testWidgets(
    'the Episodes tab reads the real stores through the screen',
    variant: texturePlatform,
    (tester) async {
      final episodes = List<Episode>.generate(
        3,
        (i) => Episode(
          name: _names[i],
          url: 'https://example.com/e${i + 1}.mp4',
          season: 1,
          episode: i + 1,
        ),
      );
      final show = MultimediaItem(
        title: 'Show',
        url: 'https://example.com/show',
        posterUrl: '',
        contentType: MultimediaContentType.series,
        episodes: episodes,
        provider: 'Remote',
      );
      await pumpPlayer(
        tester,
        item: show,
        // Episode one plays, so neither seeded row is the current one - the
        // tab suppresses the bar and the dim on whatever is playing.
        episode: episodes[0],
        videoUrl: episodes[0].url,
        overrides: [
          historyRepositoryProvider.overrideWithValue(
            _SeededHistory(
              positions: <String, int>{episodes[1].url: 300000},
              durations: <String, int>{episodes[1].url: 1000000},
            ),
          ),
          episodeWatchRepositoryProvider.overrideWithValue(
            _MarkedWatched(<String>{episodes[2].url}),
          ),
        ],
      );
      await sendFirstFrame(tester);
      final l10n = await english();

      await openFromBar(tester, l10n.episodes);

      expect(
        _rowBar(tester, 'Flood'),
        moreOrLessEquals(0.3, epsilon: 0.001),
        reason: 'three tenths of a stored episode, read through the screen',
      );
      expect(_rowBar(tester, 'Ebb'), isNull, reason: 'nothing stored');
      expect(
        _rowBar(tester, 'Slack water'),
        1,
        reason: 'marked watched by hand outranks any position',
      );
      // The bar shows it, and a screen reader is told.
      expect(
        find.bySemanticsLabel(RegExp('Slack water.*${l10n.watched}')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the Now playing tick follows a failover while the panel is open',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: streams);
      await sendFirstFrame(tester);
      final l10n = await english();

      await openFromBar(tester, l10n.sources);
      expect(panelRowsOn(tester), <String>['Alpha']);

      // The source keeps failing: reopened after each back-off, then given
      // up on for the next. The panel is a route above the screen and never
      // re-opened; the tick has to come to it.
      await failUntil(tester, () => !panelRowsOn(tester).contains('Alpha'));

      expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
      expect(panelRowsOn(tester), <String>['Beta']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  /// Whether whatever holds focus is one of the opening card's rows or
  /// buttons.
  bool focusOnStartup() => focusedWithin(PlayerKeys.startupView) != null;

  /// The source the panel was opened over can't be played any further, so the
  /// next one opens. The opening card is back under the panel.
  Future<void> reopenUnderPanel(WidgetTester tester) async {
    await pumpPlayer(tester, preloadedStreams: streams);
    await sendFirstFrame(tester);
    final l10n = await english();
    await openFromBar(tester, l10n.sources);
    expect(focusInPanel(), isTrue);

    await failUntil(
      tester,
      () => find.byKey(PlayerKeys.startupView).evaluate().isNotEmpty,
    );
    expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
    expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
  }

  testWidgets(
    'a reopen under an open panel leaves the remote in the panel',
    variant: texturePlatform,
    (tester) async {
      await reopenUnderPanel(tester);
      expect(
        focusInPanel(),
        isTrue,
        reason:
            'the opening card\'s list takes the remote when it comes up on a '
            'television - under a panel that is still up, which leaves the '
            'viewer pressing keys at a list they cannot see',
      );

      // The picture comes back, and with it the controls, whose play/pause a
      // television lands on.
      await sendEvent(tester, snapshot(position: 9000));
      await settle(tester);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(
        focusInPanel(),
        isTrue,
        reason: 'nor the play/pause behind the panel',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Back from a panel left up through a reopen hands the remote to the '
    'controls',
    variant: texturePlatform,
    (tester) async {
      await reopenUnderPanel(tester);
      await sendEvent(tester, snapshot(position: 9000));
      await settle(tester);

      await sendBack(tester);
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(
        focusOnControls(),
        isTrue,
        reason:
            'the button that opened the panel was rebuilt with the controls, '
            'so focus has nothing to go back to; left on the route scope, a '
            'remote has nothing to move from',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Back from the panel while the source is opening again hands the remote '
    'to the opening card',
    variant: texturePlatform,
    (tester) async {
      await reopenUnderPanel(tester);

      await sendBack(tester);
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(focusOnStartup(), isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a failure under an open panel leaves the remote in the panel, and Back '
    'hands it to Retry',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: streams);
      await sendFirstFrame(tester);
      final l10n = await english();
      await openFromBar(tester, l10n.sources);

      // Every candidate dies; the screen fails with the panel still up.
      await failUntil(
        tester,
        () => find.text(l10n.playerStartupTryAgain).evaluate().isNotEmpty,
      );
      expect(find.text(l10n.playerStartupTryAgain), findsWidgets);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget, reason: 'still up');
      expect(focusInPanel(), isTrue, reason: 'Retry waits for the panel');

      await sendBack(tester);
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(
        focusedWithin(PlayerKeys.startupView),
        isNotNull,
        reason: 'Retry is the one thing left to press',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a source pick from the panel reaches the engine and the panel closes',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: streams);
      await sendFirstFrame(tester);
      final l10n = await english();

      await openFromBar(tester, l10n.sources);
      final opened = engineOpens().length;

      await tester.tap(panelText('Gamma'));
      await settle(tester);

      expect(
        find.byKey(PlayerKeys.panel),
        findsNothing,
        reason: 'closed first',
      );
      final sources = engineOpens();
      expect(sources.length, opened + 1, reason: 'one open for the pick');
      expect(sources.last.url, contains('gamma'));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the failed stage takes the tick off, and re-picking the dead source '
    'retries instead of doing nothing',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: streams);
      await sendFirstFrame(tester);
      final l10n = await english();

      // Opened while the first source is playing, and left up: the panel is a
      // route above the screen, so the failure has to reach it.
      await openFromBar(tester, l10n.sources);
      expect(panelRowsOn(tester), <String>['Alpha']);

      // Every candidate dies: Alpha, which had played, after its back-off
      // reopens; the others at once. Then the screen fails.
      await failUntil(
        tester,
        () => find.text(l10n.playerStartupTryAgain).evaluate().isNotEmpty,
      );
      expect(
        find.text(l10n.playerStartupTryAgain),
        findsOneWidget,
        reason: 'the ladder ran out and the failure frame is behind the panel',
      );

      // Nothing is playing, so nothing may wear the tick: the candidate that
      // just died is still in _attemptIndex, and publishing it would badge a
      // dead source 'Now playing' and anchor the remote on it.
      expect(
        find.byKey(PlayerKeys.panelBody(PlayerPanelTab.sources)),
        findsOneWidget,
        reason: 'still up',
      );
      expect(sourceRows(tester), <String>['Alpha', 'Beta', 'Gamma']);
      expect(
        panelRowsOn(tester),
        isEmpty,
        reason: 'no source is playing in the failed stage',
      );
      expect(find.text(l10n.playerNowPlaying), findsNothing);

      // Picking the candidate the ladder died on is a deliberate 'try that one
      // again', not a press that closes the panel and does nothing at all.
      await tester.tap(panelText('Gamma'));
      await settle(tester);

      expect(
        find.byKey(PlayerKeys.panel),
        findsNothing,
        reason: 'closed first',
      );
      expect(
        find.text(l10n.playerStartupTryAgain),
        findsNothing,
        reason: 'the pick left the failed stage and opened the source again',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    "the start-up view shows the torrent's peers while it prepares",
    variant: texturePlatform,
    (tester) async {
      final torrents = _FakeTorrents()
        ..holdUrl = Completer<void>()
        ..status = <dynamic, dynamic>{
          'active_peers': 12,
          'total_peers': 80,
          'download_speed': 1400000,
          'loaded_size': 24000000,
        };
      await pumpPlayer(
        tester,
        preloadedStreams: const <StreamResult>[
          StreamResult(
            url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
            source: 'Torrent 1080p',
            providerName: 'T',
          ),
        ],
        overrides: [torrentServiceProvider.overrideWithValue(torrents)],
      );
      final l10n = await english();
      expect(
        find.text(l10n.playerPreparingTorrent),
        findsOneWidget,
        reason: 'until there are numbers',
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text(l10n.playerPreparingTorrent), findsNothing);
      expect(
        find.text('12/80 peers · 1.4 MB/s · 24 MB loaded'),
        findsOneWidget,
        reason: "the 3 s poll's numbers, before any frame",
      );

      torrents.holdUrl!.complete();
      // The open goes on to its setSource before the engine can report.
      await settle(tester);
      await sendFirstFrame(tester);
      expect(find.textContaining(' peers · '), findsNothing);
      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );
}

/// A plugin that answers `loadStreams` from a table.
///
/// The next episode has no preloaded streams - they belong to the first one -
/// so without a plugin an advance can only resolve a direct URL, which is a
/// one-source list and no Sources tab at all.
class _FakePlugin extends SkyStreamProvider {
  _FakePlugin(this.streamsByUrl);

  static const String pluginName = 'Fake Plugin';

  final Map<String, List<StreamResult>> streamsByUrl;

  @override
  String get packageName => 'fake.plugin';
  @override
  String get name => pluginName;

  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => streamsByUrl[url] ?? const <StreamResult>[];
}

/// The extension manager with one plugin in it and no JS engine behind it.
class _FakeExtensions extends ExtensionManager {
  _FakeExtensions(this.plugin);

  final SkyStreamProvider plugin;

  @override
  List<SkyStreamProvider> build() => <SkyStreamProvider>[plugin];
}

/// A torrent server with one pack in it: two episodes, and a file that is none.
///
/// Implemented rather than extended: the real service is a singleton with a
/// private constructor, and standing one up would start a real server.
class _FakeTorrents implements TorrentService {
  /// What the player asked the server to hold, so a test can check that the
  /// viewer's buffer setting reaches TorrServer.
  int? cacheMb;
  int? readAheadPercent;

  /// The service calls, in order: `buffer` and `url`.
  final List<String> calls = <String>[];

  /// When set, the stream URL waits for it: "Preparing torrent…" stays up.
  Completer<void>? holdUrl;

  /// What the status poll answers.
  Map<dynamic, dynamic> status = <dynamic, dynamic>{
    'title': 'Pack',
    'stat_string': 'Seeding',
    'file_stats': <dynamic>[
      <dynamic, dynamic>{'id': 0, 'path': 'Pack/S01E01.mkv', 'length': 10},
      <dynamic, dynamic>{'id': 1, 'path': 'Pack/S01E02.mkv', 'length': 20},
      <dynamic, dynamic>{
        'id': 2,
        'path': 'Pack/Behind the scenes.mkv',
        'length': 20,
      },
    ],
  };

  @override
  void bufferForNextStart({
    required int cacheMb,
    required int readAheadPercent,
  }) {
    calls.add('buffer');
    this.cacheMb = cacheMb;
    this.readAheadPercent = readAheadPercent;
  }

  @override
  TorrentSettings? takeStartSettings() => null;

  @override
  String? get serverUrl => null;

  @override
  Future<TorrentStatus?> getCurrentStatus() async =>
      TorrentStatus.fromMap(status);

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async {
    calls.add('url');
    await holdUrl?.future;
    return 'http://127.0.0.1:9/pack/0';
  }

  @override
  Future<String?> getStreamUrlForFileIndex(int index) async =>
      'http://127.0.0.1:9/pack/$index';

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  /// The holds taken and let go, in order: `hold` and `release`.
  final List<String> holds = <String>[];

  @override
  Future<TorrentHold> hold(String holder) async {
    holds.add('hold');
    return TorrentHold.forTesting(holder);
  }

  @override
  Future<void> release(TorrentHold claim) async => holds.add('release');

  @override
  ExternalPlayerWords Function()? externalWords;

  @override
  Future<bool> holdExternal() async => true;

  @override
  bool get holdsExternal => false;

  @override
  Future<void> releaseExternal() async {}
}

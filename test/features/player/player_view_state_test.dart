/// The one value the player's screen draws from.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show VideoFit;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

const _source = StreamResult(
  url: 'https://a.test/x',
  source: 'A',
  providerName: 'A',
);

PlayerCapabilities _on(PlayerFormFactor form) => PlayerCapabilities.resolve(
  platform: TargetPlatform.android,
  form: form,
  obeysOrientationRequests: true,
);

void main() {
  final item = MultimediaItem(title: 'Hollow Peak', url: 'u', posterUrl: '');
  final episode = Episode(name: 'One', url: 'e1', season: 1, episode: 1);
  // One instance: SkipSegment has no ==, and the session hands the view the
  // same list object.
  final segments = [
    SkipSegment(startTime: 0, endTime: 60, type: SkipType.intro),
  ];

  // The collections are new ones each time, as the session copies them.
  PlayerViewState build() =>
      PlayerViewState.initial(
        item: item,
        capabilities: _on(PlayerFormFactor.phone),
      ).copyWith(
        startup: PlayerStartupModel(
          sources: List.of(const [_source]),
          probes: Map.of(const {0: ProbeOutcome.healthy}),
          failedRows: Set.of(const {1}),
          playedRows: Set.of(const {0}),
          currentIndex: 0,
          awaitingFirstOpen: false,
        ),
        skipSegments: [...segments],
      );

  test('states built from equal collections are equal', () {
    expect(build(), build());
    expect(build().hashCode, build().hashCode);
    expect(
      build().copyWith(startup: build().startup.copyWith(failedRows: {0, 1})),
      isNot(build()),
    );
  });

  test('what is new may be the figures of a torrent alone', () {
    TorrentStatus status(int seeds) => TorrentStatus(
      title: 'Film',
      status: 'Torrent working',
      downloadSpeed: 0,
      uploadSpeed: 0,
      seeds: seeds,
      peers: 1,
      totalSize: 1,
      bytesRead: 0,
      loadedBytes: 0,
      data: const {},
    );
    final before = build().copyWith(torrentStatus: status(1));
    final after = before.copyWith(torrentStatus: status(2));
    expect(before.sameButFigures(after), isTrue);
    expect(before.sameButFigures(after.copyWith(hasNext: true)), isFalse);
    // That there is a torrent brings its buttons.
    expect(build().sameButFigures(after), isFalse);
    expect(after.sameButFigures(build()), isFalse);
  });

  test('a player that has just opened looks for links', () {
    final view = PlayerViewState.initial(
      item: item,
      episode: episode,
      capabilities: _on(PlayerFormFactor.unknown),
    );
    expect((view.item, view.episode), (item, episode));
    expect((view.stage, view.pictureUp), (PlayerStage.resolving, false));
    expect(view.startup, const PlayerStartupModel());
    expect(view.startup.awaitingFirstOpen, isTrue);
  });

  test('a state that differs in one thing is another state', () {
    final others = <String, PlayerViewState>{
      'stage': build().copyWith(stage: PlayerStage.failed),
      'notice': build().copyWith(notice: const ReconnectingNotice()),
      'failure': build().copyWith(failure: const NeverStartedFailure()),
      'failReason': build().copyWith(
        failReason: (source: _source, failure: const NeverStartedFailure()),
      ),
      'pictureUp': build().copyWith(pictureUp: true),
      'isLive': build().copyWith(isLive: true),
      'skipSegments': build().copyWith(
        skipSegments: [...segments, ...segments],
      ),
      'upNext': build().copyWith(upNext: episode),
      'upNextPasses': build().copyWith(upNextPasses: 2),
      'ended': build().copyWith(ended: EndedKind.finished),
      'resumeHint': build().copyWith(
        resumeHint: const ResumePoint(
          position: Duration(minutes: 1),
          total: Duration(hours: 1),
        ),
      ),
      'otherPlace': build().copyWith(
        otherPlace: const ResumePoint(
          position: Duration(minutes: 1),
          total: Duration(hours: 1),
        ),
      ),
      'torrentStatus': build().copyWith(
        torrentStatus: TorrentStatus.fromMap(const <dynamic, dynamic>{}),
      ),
      'torrentFileLabel': build().copyWith(torrentFileLabel: 'e1.mkv'),
      'item': build().copyWith(
        item: MultimediaItem(title: 'Another', url: 'v', posterUrl: ''),
      ),
      'episode': build().copyWith(episode: episode),
      'hasNext': build().copyWith(hasNext: true),
      'hasPrevious': build().copyWith(hasPrevious: true),
      'canSeek': build().copyWith(canSeek: false),
      'fit': build().copyWith(fit: VideoFit.crop),
      'inPip': build().copyWith(inPip: true),
      'pipBeside': build().copyWith(pipBeside: true),
      'isFullscreen': build().copyWith(isFullscreen: true),
      'rotationHeld': build().copyWith(rotationHeld: true),
      'capabilities': build().copyWith(capabilities: _on(PlayerFormFactor.tv)),
      for (final MapEntry(:key, :value) in <String, PlayerStartupModel>{
        'sources': build().startup.copyWith(sources: [_source, _source]),
        'probes': build().startup.copyWith(probes: {0: ProbeOutcome.trying}),
        'playedRows': build().startup.copyWith(playedRows: {}),
        'currentIndex': build().startup.copyWith(currentIndex: 1),
        'awaitingFirstOpen': build().startup.copyWith(awaitingFirstOpen: true),
        'isTorrent': build().startup.copyWith(isTorrent: true),
        'pluginName': build().startup.copyWith(pluginName: 'Plugin'),
        'linksAskedAt': build().startup.copyWith(linksAskedAt: DateTime(2026)),
      }.entries)
        key: build().copyWith(startup: value),
    };
    for (final MapEntry(:key, :value) in others.entries) {
      expect(value, isNot(build()), reason: key);
    }
  });
}

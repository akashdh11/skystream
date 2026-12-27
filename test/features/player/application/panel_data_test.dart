// What the player tells its options panel: which tabs there are, and which of it
// is news.
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/domain/torrent_files.dart';

List<StreamResult> _sources() => [
  for (final name in ['1080p', '720p'])
    StreamResult(url: 'https://a.test/$name', source: name),
];

/// The server's own ids, none of them a place in the list.
List<TorrentFile> _packFiles(int count) => [
  for (var i = 0; i < count; i++)
    TorrentFile(
      index: 3 + 4 * i,
      name: 'Pack.S01E${i + 1}.mkv',
      sizeBytes: 700 * 1024 * 1024,
    ),
];

Episode _episode(int number) => Episode(
  name: 'Episode $number',
  url: 'https://series.test/$number',
  season: 1,
  episode: number,
);

void main() {
  group('availablePanelTabs', () {
    Set<PlayerPanelTab> tabs({
      int sourceCount = 0,
      int episodeCount = 0,
      int fileCount = 0,
      int qualityCount = 0,
    }) => availablePanelTabs(
      sourceCount: sourceCount,
      episodeCount: episodeCount,
      fileCount: fileCount,
      qualityCount: qualityCount,
    );

    test('Audio and Subtitles are there with nothing else at all', () {
      expect(tabs(), <PlayerPanelTab>{
        PlayerPanelTab.audio,
        PlayerPanelTab.subtitles,
      });
    });

    test('one source is a source list: the tab is a chance to fail over', () {
      expect(tabs(sourceCount: 0), isNot(contains(PlayerPanelTab.sources)));
      expect(tabs(sourceCount: 1), contains(PlayerPanelTab.sources));
      expect(tabs(sourceCount: 2), contains(PlayerPanelTab.sources));
    });

    test('one episode is a film, so no Episodes tab', () {
      expect(tabs(episodeCount: 0), isNot(contains(PlayerPanelTab.episodes)));
      expect(
        tabs(episodeCount: 1),
        isNot(contains(PlayerPanelTab.episodes)),
        reason: 'a one-row Episodes list is a dead D-pad stop',
      );
      expect(tabs(episodeCount: 2), contains(PlayerPanelTab.episodes));
    });

    test('one file is not a pack, so no Files tab', () {
      expect(tabs(fileCount: 0), isNot(contains(PlayerPanelTab.files)));
      expect(
        tabs(fileCount: 1),
        isNot(contains(PlayerPanelTab.files)),
        reason: 'a one-row Files list is a dead D-pad stop',
      );
      expect(tabs(fileCount: 2), contains(PlayerPanelTab.files));
    });

    test('one quality is not a choice, so no Quality tab', () {
      expect(tabs(sourceCount: 1), isNot(contains(PlayerPanelTab.quality)));
      expect(
        tabs(sourceCount: 1, qualityCount: 1),
        isNot(contains(PlayerPanelTab.quality)),
        reason: 'a one-row Quality list is a dead D-pad stop',
      );
      expect(
        tabs(sourceCount: 1, qualityCount: 2),
        contains(PlayerPanelTab.quality),
      );
    });

    test('Quality comes right after Sources', () {
      expect(PlayerPanelTab.values.take(2), [
        PlayerPanelTab.sources,
        PlayerPanelTab.quality,
      ]);
    });

    test('the boundaries are the same ones PanelData reads', () {
      // The panel strip and the bottom bar both come through this getter, so
      // the thresholds have to hold on the value type too.
      expect(
        PanelData(
          episodes: <Episode>[_episode(1)],
          files: _packFiles(1),
          qualityLadder: const <int>[720],
        ).tabs,
        <PlayerPanelTab>{PlayerPanelTab.audio, PlayerPanelTab.subtitles},
      );
      expect(
        PanelData(
          sources: _sources().take(1).toList(),
          episodes: <Episode>[_episode(1), _episode(2)],
          files: _packFiles(2),
          qualityLadder: const <int>[1080, 720],
        ).tabs,
        PlayerPanelTab.values.toSet(),
      );
    });
  });

  test('links are told apart by their list, files by what they are', () {
    final a = _sources(), b = _sources();
    expect(PanelData(sources: a), PanelData(sources: a));
    expect(PanelData(sources: a).hashCode, PanelData(sources: a).hashCode);
    expect(PanelData(sources: a), isNot(PanelData(sources: b)));
    expect(PanelData(files: _packFiles(3)), PanelData(files: _packFiles(3)));
    expect(
      PanelData(files: _packFiles(3)),
      isNot(PanelData(files: _packFiles(4))),
    );
  });

  // The torrent is asked every three seconds.
  test('the same said again is no news', () {
    final links = _sources();
    PanelData made({int at = 0}) => PanelData(
      sources: links,
      currentSourceIndex: at,
      probes: Map.of(const {0: ProbeOutcome.healthy}),
      episodes: [_episode(1), _episode(2)],
      currentEpisode: _episode(1),
      files: _packFiles(2),
      currentFileIndex: 3,
    );
    var told = 0;
    final data = ValueNotifier(made())..addListener(() => told++);
    addTearDown(data.dispose);
    data.value = made();
    expect(told, 0);
    data.value = made(at: 1);
    expect(told, 1);
  });
}

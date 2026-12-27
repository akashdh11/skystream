import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/player/presentation/view_models/player_labels.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the player's screen puts into words, asked without a screen: the top
/// bar, the startup view and the ended card.
void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  MultimediaItem item(String title, MultimediaContentType type) =>
      MultimediaItem(title: title, url: 'u', posterUrl: '', contentType: type);
  Episode ep(int s, int e, String name) =>
      Episode(name: name, url: 'e$s$e', season: s, episode: e);
  final series = item('Hollow Peak', MultimediaContentType.series);
  final film = item('Neon Ronin', MultimediaContentType.movie);
  String? episodeLine({
    required MultimediaItem item,
    required Episode? episode,
  }) => playerTitle(l10n, item: item, episode: episode).rest;

  test('only a series and an anime play as episodes', () {
    expect(
      MultimediaContentType.values.where((t) => isEpisodicItem(item('x', t))),
      [MultimediaContentType.series, MultimediaContentType.anime],
    );
  });

  test('the top bar names show, numbers and episode, dropping zeros and '
      'repeats', () {
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(1, 3, 'Whiteout')),
      'Hollow Peak · S1 E3 · Whiteout',
    );
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(0, 0, 'Pilot')),
      'Hollow Peak · Pilot',
    );
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(0, 3, 'Whiteout')),
      'Hollow Peak · Whiteout',
    );
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(1, 0, 'Pilot')),
      'Hollow Peak · Pilot',
    );
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(1, 2, 'Hollow Peak')),
      'Hollow Peak · S1 E2',
    );
    expect(
      playerChromeTitle(l10n, item: series, episode: ep(1, 2, 'S1 E2')),
      'Hollow Peak · S1 E2',
    );
    expect(
      playerChromeTitle(l10n, item: film, episode: ep(1, 1, 'Full Movie')),
      'Neon Ronin',
    );
    expect(
      playerChromeTitle(
        l10n,
        item: series,
        episode: ep(1, 3, 'Whiteout'),
        torrentFileLabel: 'Neon.Ronin.E12.mkv',
      ),
      'Neon.Ronin.E12.mkv',
    );
  });

  test(
    'the episode in the title is numbers and name, and nothing for a film',
    () {
      expect(
        episodeLine(item: series, episode: ep(1, 3, 'Whiteout')),
        'S1 E3 · Whiteout',
      );
      expect(episodeLine(item: series, episode: ep(1, 3, '')), 'S1 E3');
      expect(episodeLine(item: film, episode: ep(1, 1, 'Full Movie')), isNull);
    },
  );

  test('a card has the name of an episode, its numbers, or the series', () {
    expect(
      episodeCardTitle(l10n, item: series, episode: ep(1, 4, 'The Hollow')),
      'The Hollow',
    );
    expect(
      episodeCardTitle(l10n, item: series, episode: ep(1, 4, '')),
      'S1 E4',
    );
    expect(episodeCardTitle(l10n, item: series, episode: ep(0, 4, '')), 'E4');
    expect(
      episodeCardTitle(l10n, item: series, episode: ep(0, 0, '')),
      'Hollow Peak',
    );
    expect(
      episodeCardTitle(l10n, item: series, episode: ep(1, 0, '')),
      'Hollow Peak',
    );
  });

  group('a number that is only the place in the list', () {
    Episode placed(int s, int e, String name) => Episode(
      name: name,
      url: 'p$s$e',
      season: s,
      episode: e,
      numberIsPlace: true,
    );

    test('says nothing beside a name', () {
      final episode = placed(1, 3, 'Whiteout');
      expect(
        playerChromeTitle(l10n, item: series, episode: episode),
        'Hollow Peak · Whiteout',
      );
      expect(episodeLine(item: series, episode: episode), 'Whiteout');
      expect(nextEpisodeButtonLabel(l10n, episode), 'Next');
    });

    test('stands in for a missing name', () {
      for (final name in ['', ' ', 'S1 E3']) {
        final episode = placed(1, 3, name);
        expect(
          playerChromeTitle(l10n, item: series, episode: episode),
          'Hollow Peak · S1 E3',
          reason: '"$name"',
        );
        expect(
          episodeLine(item: series, episode: episode),
          'S1 E3',
          reason: '"$name"',
        );
      }
      expect(
        playerChromeTitle(
          l10n,
          item: series,
          episode: placed(1, 3, 'Hollow Peak'),
        ),
        'Hollow Peak · S1 E3',
      );
      expect(nextEpisodeButtonLabel(l10n, placed(1, 4, '')), 'Next S1 E4');
      expect(nextEpisodeButtonLabel(l10n, placed(0, 4, ' ')), 'Next E4');
    });
  });

  test('the episode in the title never says a number that is none', () {
    expect(
      episodeLine(item: series, episode: ep(0, 3, 'Whiteout')),
      'Whiteout',
    );
    expect(episodeLine(item: series, episode: ep(0, 0, '')), isNull);
  });

  test('Next carries the numbers it has', () {
    expect(nextEpisodeButtonLabel(l10n, ep(1, 4, 'x')), 'Next S1 E4');
    expect(nextEpisodeButtonLabel(l10n, ep(0, 4, 'x')), 'Next E4');
    expect(nextEpisodeButtonLabel(l10n, ep(0, 0, 'x')), 'Next');
    expect(nextEpisodeButtonLabel(l10n, ep(1, 0, 'x')), 'Next');
  });

  test(
    'a blank name is no name, and without an episode the series is left',
    () {
      final blank = ep(1, 3, ' ');
      expect(
        playerChromeTitle(l10n, item: series, episode: blank),
        'Hollow Peak · S1 E3',
      );
      expect(episodeLine(item: series, episode: blank), 'S1 E3');
      expect(episodeCardTitle(l10n, item: series, episode: blank), 'S1 E3');

      expect(
        playerChromeTitle(l10n, item: series, episode: null),
        'Hollow Peak',
      );
      expect(episodeLine(item: series, episode: null), isNull);
      expect(
        episodeCardTitle(l10n, item: series, episode: null),
        'Hollow Peak',
      );
    },
  );

  test(
    'a torrent says its peers, speed and size only while it is prepared',
    () {
      final status = TorrentStatus.fromMap(const <String, Object>{
        'active_peers': 12,
        'total_peers': 80,
        'download_speed': 1.4e6,
        'loaded_size': 24000000,
      });
      String? line({
        required TorrentStatus? status,
        bool attemptIsTorrent = true,
        bool pictureUp = false,
        bool failed = false,
      }) => torrentPeersLine(
        l10n,
        status: status,
        attemptIsTorrent: attemptIsTorrent,
        pictureUp: pictureUp,
        failed: failed,
      );

      expect(line(status: status), '12/80 peers · 1.4 MB/s · 24 MB loaded');
      // All three from the first poll on, before there is anything to count.
      expect(
        line(status: TorrentStatus.fromMap(const <String, Object>{})),
        '0/0 peers · 0 B/s · 0 B loaded',
      );
      expect(line(status: null), isNull);
      expect(line(status: status, attemptIsTorrent: false), isNull);
      expect(line(status: status, pictureUp: true), isNull);
      expect(line(status: status, failed: true), isNull);
    },
  );

  test('a startup row says what its check found, and how playing it goes', () {
    const sources = <StreamResult>[
      StreamResult(url: 'https://a.test/1', source: 'A', providerName: 'Hub'),
      StreamResult(url: 'https://b.test/2', source: 'B'),
      StreamResult(url: 'https://c.test/3', source: 'C'),
    ];
    List<StartupRow> rows({required int? current, required bool pictureUp}) =>
        startupRows(
          sources: sources,
          probes: const {0: ProbeOutcome.unhealthy, 1: ProbeOutcome.healthy},
          playedRows: const {0},
          failedRows: const {0},
          currentIndex: current,
          pictureUp: pictureUp,
        );

    // A row that has shown a picture was reached, whatever its check said.
    const first = StartupRow(
      label: 'A',
      provider: 'Hub',
      reachability: SourceReachability.reachable,
      playState: SourcePlayState.failed,
    );
    const third = StartupRow(
      label: 'C',
      reachability: SourceReachability.notChecked,
    );
    StartupRow second(SourcePlayState playState) => StartupRow(
      label: 'B',
      reachability: SourceReachability.reachable,
      playState: playState,
    );

    expect(rows(current: 1, pictureUp: false), [
      first,
      second(SourcePlayState.opening),
      third,
    ]);
    expect(rows(current: 1, pictureUp: true), [
      first,
      second(SourcePlayState.playing),
      third,
    ]);
    expect(rows(current: null, pictureUp: false), [
      first,
      second(SourcePlayState.untried),
      third,
    ]);
  });

  test('a row has what people choose by, each said once', () {
    StartupRow row(StreamResult stream) => startupRows(
      sources: [stream],
      probes: const {},
      playedRows: const {},
      failedRows: const {},
      currentIndex: null,
      pictureUp: false,
    ).single;
    StartupRow says(
      String label, {
      String? provider,
      String? detail,
      int? height,
      int? bytes,
      int? seeders,
    }) => StartupRow(
      label: label,
      provider: provider,
      detail: detail,
      height: height,
      bytes: bytes,
      seeders: seeders,
      reachability: SourceReachability.notChecked,
    );
    const megabyte = 1024 * 1024;

    expect(
      row(
        const StreamResult(
          url: 'https://a.test/1',
          source: 'Mirror 1080p 700 MB 12 seeds',
          providerName: 'Hub',
        ),
      ),
      says(
        'Mirror 1080p',
        provider: 'Hub',
        height: 1080,
        bytes: 700 * megabyte,
        seeders: 12,
      ),
    );
    expect(
      row(const StreamResult(url: 'https://a.test/1', source: '1080p')),
      says('1080p'),
      reason: 'the label is the quality',
    );
    expect(
      row(
        const StreamResult(
          url: 'https://a.test/1',
          source: 'Mirror 1080p 700 MB',
          fileName: 'Film.Trailer.1080p.mkv',
        ),
      ),
      says(
        'Film.Trailer.1080p.mkv',
        detail: 'Mirror',
        height: 1080,
        bytes: 700 * megabyte,
      ),
      reason: "a file's name goes first, and the label under it",
    );
  });
}

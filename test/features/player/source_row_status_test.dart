import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

/// Two facts about each source row, kept apart on purpose: what the
/// reachability check found, and what happened when the source was played.
///
/// They used to be merged into one status, with playing winning - so the row
/// being opened stopped saying it was reachable, and read as less proven than
/// the rows below it that had passed the same check.
void main() {
  const http = StreamResult(url: 'https://cdn.example/film.m3u8', source: 'A');

  group('reachability', () {
    SourceReachability reach(
      ProbeOutcome? probe, {
      StreamResult stream = http,
    }) => sourceReachabilityOf(stream, probe);

    test('a source nobody has checked is not checked', () {
      expect(reach(null), SourceReachability.notChecked);
    });

    test('is what the check found', () {
      expect(reach(ProbeOutcome.trying), SourceReachability.checking);
      expect(reach(ProbeOutcome.healthy), SourceReachability.reachable);
      expect(reach(ProbeOutcome.unhealthy), SourceReachability.unreachable);
      expect(reach(ProbeOutcome.gone), SourceReachability.gone);
    });

    // Both answered, so neither is "reachable" and nothing more: one plays only
    // from its start, and the other is a web page rather than a video.
    test('says when a source cannot be sought in, or is not a video', () {
      expect(reach(ProbeOutcome.unseekable), SourceReachability.unseekable);
      expect(reach(ProbeOutcome.notVideo), SourceReachability.notVideo);
    });

    // The check answers these without looking, so "reachable" would be a claim
    // nobody made: a magnet with no seeders passes it.
    test(
      'torrents and local files are not checked even when the check passed',
      () {
        for (final url in <String>[
          'magnet:?xt=urn:btih:abc',
          'https://tracker.example/pack.torrent',
          '/downloads/film.mkv',
        ]) {
          expect(
            reach(
              ProbeOutcome.healthy,
              stream: StreamResult(url: url, source: 'Torrent'),
            ),
            SourceReachability.notChecked,
            reason: url,
          );
        }
      },
    );
  });

  // Playing a source is stronger evidence than any request about it: a row
  // that has shown a picture reads reachable, whatever the probe said - or
  // could not say, for a torrent.
  group('reachability once a source has played', () {
    test('is reachable, even where the probe got no answer', () {
      expect(
        sourceReachabilityOf(http, ProbeOutcome.unhealthy, hasPlayed: true),
        SourceReachability.reachable,
      );
    });

    test('is reachable for a torrent the probe cannot look at', () {
      expect(
        sourceReachabilityOf(
          const StreamResult(url: 'magnet:?xt=urn:btih:abc', source: 'T'),
          null,
          hasPlayed: true,
        ),
        SourceReachability.reachable,
      );
    });

    // Playing it proves it answers, not that its server will seek - which is
    // exactly what a viewer wonders about while it plays.
    test('still cannot be sought in when its server ignores ranges', () {
      expect(
        sourceReachabilityOf(http, ProbeOutcome.unseekable, hasPlayed: true),
        SourceReachability.unseekable,
      );
    });
  });

  // "Unknown" is StreamResult's placeholder for a source whose plugin named no
  // provider - which every JS plugin's stream is. Printed, it put "Unknown ·"
  // in front of every row.
  group('two sources in one sentence', () {
    StreamResult link(String source, {String? from, String host = 'a.test'}) =>
        StreamResult(
          url: 'https://$host/film.mp4',
          source: source,
          providerName: from ?? 'Unknown',
        );

    test('go by who found them', () {
      expect(
        namesThatDiffer(link('1080p', from: 'Cedar'), link('X', from: 'Maple')),
        ('Cedar', 'Maple'),
      );
    });

    test('or by their labels, where that is one and the same', () {
      expect(
        namesThatDiffer(
          link('Server 2 · 2.1 GB', from: 'Cedar'),
          link('Server 1', from: 'Cedar'),
        ),
        ('Server 2', 'Server 1'),
      );
      expect(
        namesThatDiffer(link('Server 2'), link('Server 1', from: 'Cedar')),
        ('Server 2', 'Server 1'),
      );
    });

    test('or by their sites, where a label says nothing or is too long', () {
      const long = 'Harbour.Lights.2026.1080p.WEB-DL.DDP5.1.H.264-GROUP';
      for (final (one, other) in [('1080p', '1080p'), (long, 'Server 1')]) {
        expect(namesThatDiffer(link(one), link(other, host: 'b.test')), (
          'a.test',
          'b.test',
        ));
      }
      // There is nothing else to tell them apart.
      expect(namesThatDiffer(link(long), link('Server 1')).$2, 'Server 1');
    });
  });

  group('the provider a row names', () {
    test('is none for the placeholder or a blank', () {
      expect(sourceProvider(const StreamResult(url: 'u', source: 's')), isNull);
      expect(
        sourceProvider(
          const StreamResult(url: 'u', source: 's', providerName: '  '),
        ),
        isNull,
      );
    });

    test('is the provider when one was named', () {
      expect(
        sourceProvider(
          const StreamResult(url: 'u', source: 's', providerName: 'Lumentrio'),
        ),
        'Lumentrio',
      );
    });
  });

  group('the row label', () {
    test('is the source alone when no provider was named', () {
      expect(
        sourceRowLabel(const StreamResult(url: 'u', source: 'PodCloud 1080p')),
        'PodCloud 1080p',
      );
    });

    // Two files of one provider are told apart by it, and a line is cut at its
    // end.
    test('leads with the name, before the provider when there is one', () {
      String label(String source) => sourceRowLabel(
        StreamResult(url: 'u', source: source, providerName: 'Lumentrio'),
      );
      expect(label('trailer_512kb (mp4)'), 'trailer_512kb (mp4) · Lumentrio');
      expect(label('Lumentrio 1080p'), 'Lumentrio 1080p');
      expect(label(' '), 'Lumentrio');
    });
  });

  test("a row's one line has the label, and not the file's name", () {
    const named = StreamResult(
      url: 'u',
      source: '1080p · 2.1 GB',
      fileName: 'Film.Trailer.1080p.mkv',
      providerName: 'Lumentrio',
    );
    expect(sourceRowLabel(named), '1080p · 2.1 GB · Lumentrio');
  });

  group('play state', () {
    SourcePlayState play({
      bool isCurrent = false,
      bool hasPicture = false,
      bool failed = false,
    }) => sourcePlayStateOf(
      isCurrent: isCurrent,
      hasPicture: hasPicture,
      failed: failed,
    );

    test('a source nobody has opened is untried', () {
      expect(play(), SourcePlayState.untried);
    });

    test('the source being opened is opening until it has a picture', () {
      expect(play(isCurrent: true), SourcePlayState.opening);
      expect(play(isCurrent: true, hasPicture: true), SourcePlayState.playing);
    });

    test('a source that would not play has failed', () {
      expect(play(failed: true), SourcePlayState.failed);
    });

    // A viewer re-picking a source that failed earlier is trying it again.
    test('a failed source picked again is opening, not failed', () {
      expect(play(isCurrent: true, failed: true), SourcePlayState.opening);
    });
  });
}

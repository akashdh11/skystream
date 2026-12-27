/// A film that the device can't keep up with: the viewer is told once for a
/// source, and where something lighter is.
library;

import 'dart:async' show Completer;

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart'
    show activeProviderProvider;
import 'package:skystream/features/player/domain/picture_drops.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart'
    show installEngineMocks, removeEngineMocks, settle;

StreamResult _source(String label, {String type = 'mp4'}) => StreamResult(
  url: 'https://site.test/${label.replaceAll(' ', '-')}.$type',
  source: label,
);

TrackInfo _video(int height) => TrackInfo(
  ref: TrackRef(TrackType.video, 'v$height'),
  label: '${height}p',
  width: height * 16 ~/ 9,
  height: height,
);

/// Is asked for links, and never answers.
class _Slow extends SkyStreamProvider {
  int asked = 0;

  @override
  String get name => 'Slow';
  @override
  String get packageName => 'test.slow';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) {
    asked++;
    return Completer<List<StreamResult>>().future;
  }
}

void main() {
  late FilmSession film;
  var (dropped, shown) = (0, 0);

  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<void> begin(
    WidgetTester tester, {
    List<StreamResult>? links,
    EngineCapabilities capabilities = FakePlayerEngine.everything,
    Episode? episode,
    List<Override> overrides = const [],
  }) async {
    (dropped, shown) = (0, 0);
    film = FilmSession(
      PlayerFormFactor.phone,
      episode: episode,
      provider: 'Slow',
      overrides: overrides,
      links: links ?? [_source('One 1080p'), _source('Two 1080p')],
      capabilities: capabilities,
    )..make();
    await film.play(tester);
    expect(film.session.sawFrames, isTrue, reason: 'or nothing is counted');
  }

  /// Time goes by, in which the engine drops [lost] pictures and shows [drawn]
  /// in every five seconds.
  Future<void> goesOn(
    WidgetTester tester, {
    int windows = 1,
    int lost = 60,
    int drawn = 60,
  }) async {
    for (var i = 0; i < windows; i++) {
      dropped += lost;
      shown += drawn;
      film.engine.statsNow = PlaybackStats(
        droppedFrames: dropped,
        renderedFrames: shown,
      );
      await playFor(tester, PictureDrops.window);
    }
  }

  testWidgets('it is said after ten seconds, once', (tester) async {
    await begin(tester);
    // The first question only tells where the count stands.
    await goesOn(tester, windows: 2);
    expect(film.toasts, isEmpty);
    await goesOn(tester);
    expect(film.toasts, const [TooHeavyNotice(null)]);

    final asked = film.engine.statsAsked;
    await goesOn(tester, windows: 6);
    expect(film.toasts, hasLength(1));
    expect(film.engine.statsAsked, asked, reason: 'nobody asks after that');
    await film.dispose(tester);
  });

  testWidgets('a film that plays well is left alone', (tester) async {
    await begin(tester);
    await goesOn(tester, windows: 8, lost: 5, drawn: 115);
    expect(film.engine.statsAsked, 8);
    expect(film.toasts, isEmpty);
    await film.dispose(tester);
  });

  testWidgets('nobody is told, or asked, while the film stands still', (
    tester,
  ) async {
    await begin(tester);
    await goesOn(tester, windows: 2);
    await report(tester, film.engine, paused: true);
    final asked = film.engine.statsAsked;
    expect(asked, 2);
    await goesOn(tester, windows: 4);
    expect(film.engine.statsAsked, asked);
    expect(film.toasts, isEmpty);

    // And the ten seconds begin anew.
    await report(tester, film.engine);
    await goesOn(tester, windows: 2);
    expect(film.toasts, isEmpty);
    await goesOn(tester);
    expect(film.toasts, hasLength(1));
    await film.dispose(tester);
  });

  testWidgets('a film that is hurried drops pictures on purpose', (
    tester,
  ) async {
    await begin(tester);
    await film.engine.setRate(2);
    await settle(tester);
    expect(film.session.playback.value.rate, 2);
    await goesOn(tester, windows: 5);
    expect(film.toasts, isEmpty);
    await film.dispose(tester);
  });

  for (final (where, goes, comes) in [
    (
      'in a small window',
      () => film.engine.send(const PipChanged(true)),
      () => film.engine.send(const PipChanged(false)),
    ),
    (
      'off the screen',
      () => film.session.onAppLifecycle(AppLifecycleState.hidden),
      () => film.session.onAppLifecycle(AppLifecycleState.resumed),
    ),
  ]) {
    testWidgets('nobody is told, or asked, $where', (tester) async {
      await begin(tester);
      await goesOn(tester, windows: 2);
      expect(film.engine.statsAsked, 2);
      goes();
      await settle(tester);
      await goesOn(tester, windows: 4);
      expect(film.session.playback.value.moving, isTrue);
      expect(film.engine.statsAsked, 2);
      expect(film.toasts, isEmpty);

      comes();
      await settle(tester);
      await goesOn(tester, windows: 3);
      expect(film.toasts, hasLength(1));
      await film.dispose(tester);
    });
  }

  testWidgets('nor over the wait for the next episode', (tester) async {
    final slow = _Slow();
    await begin(
      tester,
      episode: firstEpisode,
      overrides: [activeProviderProvider.overrideWithValue(slow)],
    );
    await goesOn(tester, windows: 2);
    film.session.next();
    await settle(tester);
    expect(slow.asked, 1);
    expect(film.session.pictureUp, isFalse);
    final asked = film.engine.statsAsked;
    await goesOn(tester, windows: 3);
    expect(film.engine.statsAsked, asked);
    expect(film.toasts, isEmpty);
    await film.dispose(tester);
  });

  testWidgets('an engine that counts nothing is never asked', (tester) async {
    await begin(
      tester,
      // Without the headers it would need a proxy, which no test has.
      capabilities: const EngineCapabilities(
        name: 'plain',
        headers: HeaderSupport.all,
      ),
    );
    await goesOn(tester, windows: 5);
    expect(film.engine.statsAsked, 0);
    expect(film.toasts, isEmpty);
    await film.dispose(tester);
  });

  testWidgets('a lower quality of the source is the first way out', (
    tester,
  ) async {
    await begin(tester, links: [_source('One 1080p'), _source('Two 720p')]);
    film.engine.setTracks([_video(1080), _video(720), _video(480)]);
    await settle(tester);
    await goesOn(tester, windows: 3);
    expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.quality)]);
    await film.dispose(tester);
  });

  group('in automatic quality', () {
    const at = Duration(minutes: 20);
    const lowered = LighterQualityNotice(1080, tooHeavy: 2160);
    int opened() => opens(film.engine).length;
    int? cap() => film.engine.lastPreferences?.maxVideoHeight;
    List<String> asked() => [
      for (final call in film.engine.calls)
        if (call.startsWith('track:video:')) call.split(':').last,
    ];

    /// A stream whose picture has [height] lines, out of these qualities.
    Future<void> beginAt(
      WidgetTester tester,
      int height, {
      List<int> of = const [2160, 1080, 480],
      String type = 'm3u8',
    }) async {
      await begin(
        tester,
        links: [
          _source('One 1080p', type: type),
          _source('Two 1080p', type: type),
        ],
      );
      film.engine.setTracks([for (final height in of) _video(height)]);
      await settle(tester);
      await report(tester, film.engine, height: height, position: at);
    }

    /// The picture changes to [height] lines, [seconds] after [at].
    Future<void> shows(WidgetTester tester, int height, int seconds) => report(
      tester,
      film.engine,
      height: height,
      position: at + Duration(seconds: seconds),
    );

    testWidgets('it goes down to 1080p first, and then says it', (
      tester,
    ) async {
      await beginAt(tester, 2160);
      final before = opened();
      await goesOn(tester, windows: 3);
      expect(asked(), ['v1080']);
      expect(film.toasts, isEmpty, reason: 'the 4K picture is still up');
      await shows(tester, 1080, 17);
      expect(film.toasts, const [lowered]);
      // The film plays on: no start-up view, and nothing to find again.
      expect(opened(), before);
      expect(film.session.pictureUp, isTrue);

      // That is too much as well.
      await goesOn(tester, windows: 3);
      expect(asked(), ['v1080']);
      expect(film.toasts.skip(1), const [
        TooHeavyNotice(PlayerPanelTab.quality),
      ]);
      expect(opened(), before);
      await film.dispose(tester);
    });

    testWidgets('nobody judges it before its picture is up', (tester) async {
      await beginAt(tester, 2160);
      await goesOn(tester, windows: 3);
      // An engine plays out what it has loaded: 100 s of 4K.
      await goesOn(tester, windows: 20);
      expect(film.toasts, isEmpty);
      await shows(tester, 1080, 117);
      expect(film.toasts, const [lowered]);
      await goesOn(tester, windows: 8, lost: 0, drawn: 120);
      expect(film.toasts, hasLength(1));
      await film.dispose(tester);
    });

    testWidgets('where the picture never changes, only the words come', (
      tester,
    ) async {
      await beginAt(tester, 2160);
      await goesOn(tester, windows: 3 + 24);
      expect(film.toasts, isEmpty);
      await goesOn(tester, windows: 6);
      expect(asked(), ['v1080']);
      expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.quality)]);
      await film.dispose(tester);
    });

    testWidgets('it stays there when the engine lists its tracks again', (
      tester,
    ) async {
      await beginAt(tester, 2160);
      await goesOn(tester, windows: 3);
      film.engine.setTracks([_video(2160), _video(1080)]);
      await settle(tester);
      expect(asked(), ['v1080']);
      await film.dispose(tester);
    });

    testWidgets('the next source is opened with it, and chooses by itself', (
      tester,
    ) async {
      await beginAt(tester, 2160);
      await goesOn(tester, windows: 3);
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(cap(), 1080);
      film.engine.setTracks([_video(2160), _video(1080), _video(720)]);
      await settle(tester);
      expect(asked(), ['v1080'], reason: 'the first source alone was asked');
      expect(film.toasts, isEmpty, reason: 'it never came down in the first');
      await film.dispose(tester);
    });

    testWidgets('whoever wants more can pick it, and Auto is lower again', (
      tester,
    ) async {
      await beginAt(tester, 2160);
      await goesOn(tester, windows: 3);
      film.session.pickQuality(2160);
      await settle(tester);
      film.session.pickQuality(null);
      await settle(tester);
      expect(asked(), ['v1080', 'v2160', 'v1080']);
      await film.dispose(tester);
    });

    testWidgets('what the viewer picked is left alone, until Auto is back', (
      tester,
    ) async {
      await beginAt(tester, 1080);
      film.session.pickQuality(2160);
      await settle(tester);
      await shows(tester, 2160, 1);
      await goesOn(tester, windows: 3);
      expect(asked(), ['v2160']);
      expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.quality)]);

      film.session.pickQuality(null);
      await settle(tester);
      await goesOn(tester, windows: 3);
      expect(asked(), ['v2160', 'auto', 'v1080']);
      await shows(tester, 1080, 40);
      expect(film.toasts.skip(1), const [lowered]);
      await film.dispose(tester);
    });

    testWidgets('it says so at once where nothing is as low', (tester) async {
      await beginAt(tester, 2160, of: const [2160, 1440]);
      await goesOn(tester, windows: 3);
      expect(asked(), isEmpty);
      expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.quality)]);
      await film.dispose(tester);
    });

    testWidgets('and in one file, whose pictures may be of two films', (
      tester,
    ) async {
      await beginAt(tester, 2160, type: 'mkv');
      await goesOn(tester, windows: 3);
      expect(asked(), isEmpty);
      expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.quality)]);
      await film.dispose(tester);
    });

    for (final (where, atEdge, goesDown) in [
      ('behind its edge the words come at once', false, false),
      ('at its edge it goes down', true, true),
    ]) {
      testWidgets('a live channel: $where', (tester) async {
        await beginAt(tester, 2160);
        await report(
          tester,
          film.engine,
          height: 2160,
          position: at,
          window: (Duration.zero, const Duration(hours: 1)),
          behindLive: atEdge ? Duration.zero : const Duration(minutes: 40),
          atLiveEdge: atEdge,
        );
        await goesOn(tester, windows: 3);
        expect(asked(), goesDown ? ['v1080'] : isEmpty);
        expect(film.toasts, hasLength(goesDown ? 0 : 1));
        await film.dispose(tester);
      });
    }

    testWidgets('and so does a channel without a window', (tester) async {
      await beginAt(tester, 2160);
      film.engine.emit(film.engine.current.copyWith(isLive: true));
      await settle(tester);
      await goesOn(tester, windows: 3);
      expect(asked(), ['v1080']);
      await film.dispose(tester);
    });
  });

  group('a decoder that can\'t take what automatic quality chose', () {
    const at = Duration(minutes: 20);
    int? cap() => film.engine.lastPreferences?.maxVideoHeight;
    List<String> opened() => opens(film.engine);

    /// Which of the two sources is open.
    int row() => film.session.attemptStreamUrl!.contains('One') ? 0 : 1;

    Future<void> beginWith(
      WidgetTester tester, {
      List<int> of = const [2160, 1080, 480],
      int height = 2160,
      String type = 'm3u8',
    }) async {
      await begin(
        tester,
        links: [
          _source('One', type: type),
          _source('Two', type: type),
        ],
      );
      film.engine.setTracks([for (final height in of) _video(height)]);
      await settle(tester);
      await report(tester, film.engine, height: height, position: at);
      expect(cap(), isNull);
      film.engine.calls.clear();
    }

    Future<void> fails(
      WidgetTester tester, {
      FailureKind kind = FailureKind.decoder,
    }) async {
      film.engine.fail(kind);
      await settle(tester);
    }

    testWidgets('gets the same source in 1080p, at its place, and then the '
        'viewer hears why', (tester) async {
      await beginWith(tester);
      await fails(tester);
      expect(opened(), hasLength(1));
      expect(row(), 0);
      expect(opens(film.engine).last, contains('@${at.inMilliseconds}'));
      expect(cap(), 1080);
      expect(film.toasts, isEmpty);

      film.engine.setTracks([_video(2160), _video(1080), _video(480)]);
      await settle(tester);
      await report(tester, film.engine, height: 1080, position: at);
      expect(film.toasts, const [LighterQualityNotice(1080, tooHeavy: 2160)]);

      // The next source won't find a better decoder.
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(cap(), 1080);
      await film.dispose(tester);
    });

    testWidgets(
      'gets another source where 1080p fails too, and that one may be '
      'as tall as it likes',
      (tester) async {
        await beginWith(tester);
        await fails(tester);
        await fails(tester);
        expect(row(), 1);
        expect(opened(), hasLength(2));
        expect(cap(), isNull);
        expect(film.toasts, isEmpty);
        await film.dispose(tester);
      },
    );

    testWidgets('keeps to 1080p when the line breaks before its picture', (
      tester,
    ) async {
      await begin(tester, links: [_source('One', type: 'm3u8')]);
      film.engine.setTracks([_video(2160), _video(1080)]);
      await settle(tester);
      await report(tester, film.engine, height: 2160, position: at);
      await fails(tester);
      expect(cap(), 1080);
      film.engine.calls.clear();
      await fails(tester, kind: FailureKind.network);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opened(), hasLength(1));
      expect(cap(), 1080);
      await report(tester, film.engine, height: 1080, position: at);
      expect(film.toasts, const [LighterQualityNotice(1080, tooHeavy: 2160)]);
      await film.dispose(tester);
    });

    testWidgets('and when its link runs out before that, with the new one', (
      tester,
    ) async {
      await begin(
        tester,
        links: [_source('One', type: 'm3u8')],
        overrides: [
          linkReloadProvider.overrideWithValue(
            ({
              required item,
              required episode,
              required videoUrl,
              required playing,
              required quietly,
              required scope,
            }) async => const [
              StreamResult(
                url: 'https://site.test/One.m3u8?new',
                source: 'One',
              ),
            ],
          ),
        ],
      );
      film.engine.setTracks([_video(2160), _video(1080)]);
      await settle(tester);
      await report(tester, film.engine, height: 2160, position: at);
      await fails(tester);
      film.engine.calls.clear();
      await fails(tester, kind: FailureKind.expired);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opened().single, contains('One.m3u8?new'));
      expect(cap(), 1080);
      await report(tester, film.engine, height: 1080, position: at);
      expect(film.toasts, const [LighterQualityNotice(1080, tooHeavy: 2160)]);
      await film.dispose(tester);
    });

    testWidgets('nobody is told of a taller one that was never on', (
      tester,
    ) async {
      await beginWith(tester, height: 1080);
      await fails(tester);
      expect(cap(), 1080);
      await report(tester, film.engine, height: 1080, position: at);
      expect(film.toasts, isEmpty);
      expect(film.session.adaptiveMaxHeight, 1080);
      await film.dispose(tester);
    });

    testWidgets('and no words about it once the viewer has picked one', (
      tester,
    ) async {
      await beginWith(tester);
      await fails(tester);
      film.session.pickQuality(480);
      await settle(tester);
      await report(tester, film.engine, height: 480, position: at);
      expect(film.toasts, isEmpty);
      expect(film.session.adaptiveMaxHeight, isNull);
      await film.dispose(tester);
    });

    testWidgets('gets it before the qualities are known, and keeps no limit '
        'where nothing was taller', (tester) async {
      await beginWith(tester, of: const []);
      await fails(tester);
      expect((row(), cap()), (0, 1080));
      film.engine.setTracks([_video(1080), _video(720)]);
      await settle(tester);
      await report(tester, film.engine, height: 1080, position: at);
      expect(film.toasts, isEmpty);

      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(cap(), isNull);
      await film.dispose(tester);
    });

    for (final (what, of, type, kind, pick) in [
      (
        'where nothing is taller',
        const [1080, 720],
        'm3u8',
        FailureKind.decoder,
        null,
      ),
      (
        'where nothing is as low',
        const [2160, 1440],
        'm3u8',
        FailureKind.decoder,
        null,
      ),
      ('in one file', const [2160, 1080], 'mkv', FailureKind.decoder, null),
      (
        'after another failure',
        const [2160, 1080],
        'm3u8',
        FailureKind.source,
        null,
      ),
      (
        'where the viewer picked it',
        const [2160, 1080],
        'm3u8',
        FailureKind.decoder,
        2160,
      ),
    ]) {
      testWidgets('leads to the next source at once $what', (tester) async {
        await beginWith(tester, of: of, type: type, height: of.first);
        if (pick != null) {
          film.session.pickQuality(pick);
          await settle(tester);
        }
        await fails(tester, kind: kind);
        expect(row(), 1);
        expect(film.session.adaptiveMaxHeight, isNull);
        await film.dispose(tester);
      });
    }
  });

  testWidgets('or else another source of a lower one', (tester) async {
    await begin(tester, links: [_source('One 1080p'), _source('Two 720p')]);
    await goesOn(tester, windows: 3);
    expect(film.toasts, const [TooHeavyNotice(PlayerPanelTab.sources)]);
    await film.dispose(tester);
  });

  testWidgets('another source is told of again, the same one is not', (
    tester,
  ) async {
    await begin(tester);
    await goesOn(tester, windows: 3);
    expect(film.toasts, hasLength(1));

    film.session.pickSource(1, onTrial: false);
    await settle(tester);
    await report(tester, film.engine);
    await goesOn(tester, windows: 3);
    expect(film.toasts, hasLength(2));

    film.session.pickSource(0, onTrial: false);
    await settle(tester);
    await report(tester, film.engine);
    await goesOn(tester, windows: 4);
    expect(film.toasts, hasLength(2));
    await film.dispose(tester);
  });
}

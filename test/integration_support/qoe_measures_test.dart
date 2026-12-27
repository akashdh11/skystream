import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/player/qoe_measures.dart';

/// Readings once a second from [from] to [to] (ms on the trace's clock): the
/// count grows by 24 a second (24 fps) up to [frozenAt], then stands still.
List<PictureSample> readings(int from, int to, {int? frozenAt}) => [
  for (var t = from; t <= to; t += 1000)
    (
      t: t,
      pos: t - 1500,
      decoded: 24 * ((frozenAt == null || t < frozenAt ? t : frozenAt) ~/ 1000),
    ),
];

TimedEvent event(
  String kind,
  int t, [
  Map<String, Object?> fields = const {},
]) => (kind: kind, t: t, fields: fields);

ServedRequest request(
  int t, {
  String method = 'GET',
  String path = '/hls/master.m3u8?qoe=drop20-hls-1',
  int status = 206,
  String range = 'bytes=0-',
  double taken = 1,
}) => (
  t: t,
  method: method,
  path: path,
  status: status,
  range: range,
  taken: taken,
);

/// A value the controller published at [t] on the trace's clock.
PlayerSample sample(
  int t,
  int pos, {
  String state = 'playing',
  bool stalled = false,
}) => (t: t, state: state, pos: pos, stalled: stalled);

/// A raw report the event tap saw at [t].
NativeReport report(int t, int pos, {String state = 'playing'}) =>
    (t: t, state: state, pos: pos);

void main() {
  group('pictureMotion', () {
    test('steady playback stands still no longer than between readings', () {
      final motion = pictureMotion(readings(0, 10000), from: 3000, end: 10000);
      expect(motion.frozenMs, 1000);
      expect(motion.movingAtEnd, isTrue);
    });

    test('a picture frozen under running audio is still at the end', () {
      // Part 2's macOS drop20-hls: the picture froze 15.6 s after the cut at
      // 10 s, and the audio carried the clock to the end of the window.
      final pictures = readings(8000, 85000, frozenAt: 25000);
      final motion = pictureMotion(pictures, from: 10000, end: 85000);
      expect(motion.frozenMs, 60000);
      expect(motion.movingAtEnd, isFalse);
    });

    test('where no pictures are counted, a position that moves stands in for '
        'them, and a jump to where a source opens again does not', () {
      final pictures = <PictureSample>[];
      void read(int t, int pos, {required bool moving}) => pictures.add((
        t: t,
        pos: pos,
        decoded: standInCount(pictures, moving: moving, pos: pos),
      ));
      for (var t = 0; t <= 5000; t += 1000) {
        read(t, t, moving: true);
      }
      read(6000, 0, moving: false); // the source failed
      read(7000, 5000, moving: false); // and opens where it was
      read(15000, 5000, moving: false);
      read(16000, 5100, moving: true);
      read(17000, 6100, moving: true);
      final motion = pictureMotion(pictures, from: 3000, end: 17000);
      expect(motion.frozenMs, 11000);
      expect(motion.movingAtEnd, isTrue);
    });

    test('a reopened media counting from 0 again is new pictures', () {
      final pictures = [
        ...readings(8000, 32000, frozenAt: 24000),
        (t: 33000, pos: 0, decoded: 0),
        (t: 34000, pos: 22000, decoded: 12),
        (t: 35000, pos: 23000, decoded: 36),
        (t: 36000, pos: 24000, decoded: 60),
      ];
      final motion = pictureMotion(pictures, from: 10000, end: 36000);
      expect(motion.frozenMs, 10000);
      expect(motion.movingAtEnd, isTrue);
    });

    test('a backend with no counts cannot be judged', () {
      final motion = pictureMotion(
        const [(t: 9000, pos: 7500, decoded: 216)],
        from: 10000,
        end: 85000,
      );
      expect(motion.frozenMs, isNull);
      expect(motion.movingAtEnd, isNull);
    });
  });

  test('lastPicturePosition is where the picture last moved before a time', () {
    final pictures = readings(8000, 40000, frozenAt: 25000);
    expect(lastPicturePosition(pictures, before: 26000), 23500);
    expect(lastPicturePosition(pictures, before: 7000), isNull);
  });

  test('failureNoticed is the first failure, wait or check after the cut', () {
    final events = [
      event('error', 5000, {'sign': 'stalled'}),
      event('open', 26050, {'reason': 'retry'}),
      event('check', 26100, {'kind': 'network'}),
      event('wait', 26200, {'label': 'reconnecting'}),
    ];
    expect(failureNoticed(events, cut: 10000), 26100);
    expect(failureNoticed(const [], cut: 10000), isNull);
  });

  test('recoveryOf reports what recovery did after the cut', () {
    final events = [
      event('reopen', 9000, {'reason': 'step-down', 'keptPicture': true}),
      event('error', 26000, {'detail': 'x', 'sign': 'videoStarved'}),
      event('check', 26100, {'sourceIndex': 0, 'kind': 'network'}),
      event('wait', 26200, {'label': 'reconnecting', 'positionMs': 23500}),
      event('check', 32100, {
        'sourceIndex': 0,
        'kind': 'answers',
        'status': 206,
      }),
      event('waitEnd', 32100, {'ms': 5900}),
      event('reopen', 32150, {'reason': 'retry', 'keptPicture': true}),
    ];
    expect(recoveryOf(events, cut: 10000), <String, Object?>{
      'reopens': [
        {'afterCutMs': 22150, 'reason': 'retry', 'keptPicture': true},
      ],
      'waits': [
        {'afterCutMs': 16200, 'label': 'reconnecting', 'ms': 5900},
      ],
      'checks': [
        {
          'afterCutMs': 16100,
          'sourceIndex': 0,
          'kind': 'network',
          'status': null,
        },
        {
          'afterCutMs': 22100,
          'sourceIndex': 0,
          'kind': 'answers',
          'status': 206,
        },
      ],
      'failovers': <Object?>[],
      'gaveUp': null,
      'signs': ['videoStarved'],
    });
  });

  test('reopenAfterServer is the first media request the server answered', () {
    const threshold = 1030300;
    final requests = [
      request(threshold - 500),
      request(threshold + 300, range: checkRange),
      request(threshold + 400, method: 'HEAD'),
      request(threshold + 500, status: 503),
      request(threshold + 600, path: '/prog.mp4?qoe=other'),
      request(threshold + 1700, path: '/hls/v1080/seg004.ts', status: 200),
      request(threshold + 1400),
    ];
    expect(
      reopenAfterServer(requests, threshold: threshold, pathPrefix: '/hls/'),
      1400,
    );
    expect(
      reopenAfterServer(requests, threshold: threshold, pathPrefix: '/live/'),
      isNull,
    );
  });

  group('skippedMs', () {
    PictureSample at(int t, int pos) => (t: t, pos: pos, decoded: t);

    test('is nothing for a film that plays, stands and plays on', () {
      expect(
        skippedMs([
          at(0, 0),
          at(1000, 1010),
          at(2400, 2000),
          at(3000, 3000),
          for (var t = 4000; t < 30000; t += 1000) at(t, 3000),
          at(30000, 3900),
        ], cut: 0),
        0,
      );
    });

    test('is what the position went further than the clock', () {
      final leap = [at(0, 0), at(1000, 1000), at(2000, 14000), at(3000, 15000)];
      expect(skippedMs(leap, cut: 0), 12000);
      expect(skippedMs(leap, cut: 2500), 0);
    });
  });

  group('outageMeasures', () {
    // The device began the trace at 1,000,000 on its clock; the server's
    // clock reads 250 ms ahead of the device's; the cut is 10 s in.
    Map<String, Object?> measure({
      required List<PictureSample> pictures,
      required List<TimedEvent> events,
      List<ServedRequest> requests = const [],
      String media = 'hls',
      String pathPrefix = '/hls/',
    }) => outageMeasures(
      pictures: pictures,
      statusSeen: {'reconnecting'},
      events: events,
      requests: requests,
      cut: 10000,
      end: 85000,
      traceEpochMs: 1000000,
      serverOffsetMs: 250,
      outageStartMs: 1010300,
      outageMs: 20000,
      media: media,
      pathPrefix: pathPrefix,
    );

    final recovered = [
      event('reopen', 9000, {'reason': 'step-down', 'keptPicture': true}),
      event('error', 26000, {'detail': 'x', 'sign': 'videoStarved'}),
      event('wait', 26200, {'label': 'reconnecting'}),
      event('waitEnd', 31250, {'ms': 5050}),
      event('open', 31300, {'reason': 'retry', 'startAtMs': 23000}),
      event('reopen', 31300, {'reason': 'retry', 'keptPicture': true}),
    ];

    test('times a reopen from when the server answered again', () {
      final m = measure(
        pictures: [
          ...readings(8000, 31000, frozenAt: 25000),
          ...readings(33000, 85000),
        ],
        events: recovered,
        requests: [
          request(1031000, range: checkRange),
          request(1031700),
        ],
      );
      expect(m['reopenAfterServerMs'], 1400);
      expect(m['spotOffMs'], -500);
      expect(m['pictureFrozenMs'], 8000);
      expect(m['pictureFrozeAfterCutMs'], 15000);
      expect(m['pictureMovingAtEnd'], isTrue);
      expect(m['statusSeen'], ['reconnecting']);
      expect(m['stepDowns'], [-1000]);
      expect(m['media'], 'hls');
      expect(m['outageMs'], 20000);
    });

    test('times a reopen from the failure when it was noticed later', () {
      // A file plays its buffer out 51 s after the cut, long after the 20 s
      // drop ended: its reopen is timed from that false end.
      final m = measure(
        pictures: readings(8000, 85000, frozenAt: 61000),
        events: [
          event('error', 61000, {'sign': 'falseEnd'}),
          event('check', 61050, {'kind': 'answers'}),
          event('open', 62100, {'reason': 'retry', 'startAtMs': 59400}),
        ],
        requests: [request(1062550, path: '/prog.mp4?qoe=drop20-mp4-1')],
        media: 'file',
        pathPrefix: '/prog.mp4',
      );
      expect(m['reopenAfterServerMs'], 1300);
      expect(m['spotOffMs'], -100);
    });

    test('a step-down after the recovery is not the reopen judged', () {
      // The emulators' decoders step a rendition down again once the
      // recovery plays: that open starts wherever playback is by then.
      final m = measure(
        pictures: [
          ...readings(8000, 31000, frozenAt: 25000),
          ...readings(33000, 85000),
        ],
        events: [
          ...recovered,
          event('open', 45000, {'reason': 'step-down', 'startAtMs': 37000}),
          event('reopen', 45000, {'reason': 'step-down', 'keptPicture': true}),
        ],
        requests: [request(1031700)],
      );
      expect(m['spotOffMs'], -500);
      expect(m['stepDowns'], [-1000, 35000]);
    });

    test('a stall ridden out has no reopen to time and no spot', () {
      final m = measure(
        pictures: readings(8000, 85000),
        events: const [],
        requests: [request(1031700)],
      );
      expect(m['reopenAfterServerMs'], isNull);
      expect(m['spotOffMs'], isNull);
      expect(m['reopens'], isEmpty);
    });

    test('a live reopen starts at the live edge, so it has no spot', () {
      final m = measure(
        pictures: readings(8000, 85000, frozenAt: 18000),
        events: recovered,
        media: 'live',
        pathPrefix: '/live/',
      );
      expect(m['spotOffMs'], isNull);
    });
  });

  group('stallIntervals and visibleStalls', () {
    // Part 2's Ubuntu stall20-hls (p2-fix-linux-ab-base1): one stall of 10.5 s
    // and two flashes of 0 and 1 ms while the clock stepped a second; the
    // old count read 3.
    final ubuntu = [
      sample(11000, 5000),
      sample(12000, 6000, stalled: true),
      sample(22508, 6100),
      sample(30000, 13000, stalled: true),
      sample(30000, 14000),
      sample(31000, 14000, stalled: true),
      sample(31001, 15001),
    ];

    test('each stretch the flag was up, with its start and length', () {
      expect(stallIntervals(ubuntu, now: 40000), [
        (start: 12000, ms: 10508),
        (start: 30000, ms: 0),
        (start: 31000, ms: 1),
      ]);
    });

    test('a stall still up at the end is closed there', () {
      final open = [sample(1000, 900), sample(2000, 1000, stalled: true)];
      expect(stallIntervals(open, now: 5000), [(start: 2000, ms: 3000)]);
      expect(stallIntervals(open, until: 4000, now: 5000), [
        (start: 2000, ms: 2000),
      ]);
    });

    test('a window keeps the stretches that begin inside it', () {
      expect(stallIntervals(ubuntu, from: 25000, until: 30500, now: 40000), [
        (start: 30000, ms: 0),
      ]);
    });

    test('a viewer sees stalls of 250 ms or more; shorter ones flash', () {
      expect(visibleStalls(stallIntervals(ubuntu, now: 40000)), (
        count: 1,
        ms: 10508,
        flashes: 2,
      ));
    });

    test('a link that only flashed has no visible stall', () {
      // Part 2's Windows drop20-hls (p2-fix-windows-ab-base1): eleven flashes
      // of 1-64 ms, which the old count read as eleven stalls.
      const flashes = [7, 15, 64, 2, 1, 4, 3, 29, 2, 2, 1];
      final intervals = [
        for (final (i, ms) in flashes.indexed)
          (start: 10000 + i * 5000, ms: ms),
      ];
      expect(visibleStalls(intervals), (count: 0, ms: 0, flashes: 11));
    });

    test('the floor can be moved', () {
      expect(
        visibleStalls(const [
          (start: 0, ms: 300),
          (start: 5000, ms: 900),
        ], minMs: 500),
        (count: 1, ms: 900, flashes: 1),
      );
    });
  });

  group('waitsForPicture', () {
    // connrate-4k on the Mac, 24 December: the flag was up for 510 ms, and the
    // picture stood still for 8.9 s.
    final mac = [
      event('open', -190),
      event('firstFrame', 12296),
      event('stall', 19330),
      event('open', 19801),
      event('reopen', 19801),
      event('stallEnd', 19840),
      event('firstFrame', 28261),
    ];

    test('a stall that ends in a new open lasts until its first picture', () {
      expect(
        waitsForPicture(const [(start: 19357, ms: 510)], mac, now: 103983),
        [(start: 19357, ms: 8904)],
      );
    });

    test('a new open without a stall before it is a wait', () {
      expect(waitsForPicture(const [], mac, now: 103983), [
        (start: 19801, ms: 8460),
      ]);
    });

    test('a new open that shows no picture is a wait until now', () {
      expect(waitsForPicture(const [], mac.take(6).toList(), now: 25000), [
        (start: 19801, ms: 5199),
      ]);
    });

    test('stalls the engine rides out stay as they are', () {
      const stalls = [(start: 5508, ms: 6671), (start: 18044, ms: 6432)];
      expect(waitsForPicture(stalls, const [], now: 90000), stalls);
    });

    test('a stall once the new open has its picture is another wait', () {
      const stalls = [(start: 19357, ms: 510), (start: 40000, ms: 700)];
      expect(waitsForPicture(stalls, mac, now: 103983), [
        (start: 19357, ms: 8904),
        (start: 40000, ms: 700),
      ]);
    });

    test('nothing before the start counts', () {
      const stalls = [(start: 5508, ms: 6671)];
      expect(waitsForPicture(stalls, mac, from: 20000, now: 103983), isEmpty);
    });
  });

  group('motionStartMs', () {
    test('an HLS start counts from when the picture began to move', () {
      // The first report came 560 ms into the film: the picture had been
      // moving for 0.56 s when the suite saw it.
      expect(
        motionStartMs(ttffMs: 1940, firstPosMs: 560, startAtMs: 0, live: false),
        1380,
      );
    });

    test('a resume counts from its own start', () {
      expect(
        motionStartMs(
          ttffMs: 900,
          firstPosMs: 180400,
          startAtMs: 180000,
          live: false,
        ),
        500,
      );
    });

    test('a first position below the start corrects nothing', () {
      expect(
        motionStartMs(
          ttffMs: 800,
          firstPosMs: 179000,
          startAtMs: 180000,
          live: false,
        ),
        800,
      );
    });

    test('a first report further on than the time to it is no start', () {
      expect(
        motionStartMs(
          ttffMs: 900,
          firstPosMs: 181000,
          startAtMs: 0,
          live: false,
        ),
        isNull,
      );
    });

    test('a live start has no correction, and no time none', () {
      expect(
        motionStartMs(
          ttffMs: 1500,
          firstPosMs: 30000,
          startAtMs: 0,
          live: true,
        ),
        isNull,
      );
      expect(
        motionStartMs(ttffMs: null, firstPosMs: 0, startAtMs: 0, live: false),
        isNull,
      );
    });
  });

  group('seekLanding', () {
    test('the first published pair near the target that moves on', () {
      final samples = [
        sample(10000, 30000),
        sample(10250, 40000),
        sample(10500, 40000, state: 'buffering'),
        sample(11500, 40000, stalled: true),
        sample(11750, 40250),
      ];
      expect(seekLanding(samples, from: 10000, target: 40000), (1500, 40000));
      expect(
        seekLanding(samples, from: 10000, target: 40000, until: 11600),
        isNull,
      );
    });

    test('an HLS seek may land up to a segment early', () {
      final samples = [
        sample(10000, 30000),
        sample(12000, 36000),
        sample(13000, 37000),
      ];
      expect(seekLanding(samples, from: 10000, target: 40000, early: 7000), (
        2000,
        36000,
      ));
      expect(seekLanding(samples, from: 10000, target: 40000), isNull);
    });
  });

  group('engineResume', () {
    // What an engine of the port says of a seek to 70 s: the target at once,
    // waiting, and then once more when the picture is up.
    final reports = [
      report(9000, 9000),
      report(10010, 70000, state: 'buffering'),
      report(10400, 69960),
    ];

    test('the first report that plays at the target is the resume', () {
      expect(engineResume(reports, seekAt: 10000, target: 70000, now: 12000), (
        resumeMs: 400,
        landedOffMs: -40,
      ));
    });

    test('a report is no resume before it has stood for its time', () {
      expect(
        engineResume(reports, seekAt: 10000, target: 70000, now: 11199),
        isNull,
      );
      expect(
        engineResume(reports, seekAt: 10000, target: 70000, now: 11200),
        isNotNull,
      );
    });

    test('a report that is taken back is no resume, the next one is', () {
      final wavering = [
        ...reports,
        report(10900, 70500, state: 'buffering'),
        report(11600, 70500),
        report(12000, 70900),
      ];
      expect(engineResume(wavering, seekAt: 10000, target: 70000, now: 13000), (
        resumeMs: 1600,
        landedOffMs: 500,
      ));
    });

    test('neither the place it came from nor a late one counts', () {
      final elsewhere = [
        report(10100, 10100),
        report(10600, 60000),
        report(26000, 70000),
      ];
      ({int resumeMs, int landedOffMs})? resumed({
        int early = 1500,
        int watchMs = 15000,
      }) => engineResume(
        elsewhere,
        seekAt: 10000,
        target: 70000,
        now: 30000,
        early: early,
        watchMs: watchMs,
      );
      expect(resumed(), isNull);
      expect(resumed(early: 10000), (resumeMs: 600, landedOffMs: -10000));
      expect(resumed(watchMs: 20000), (resumeMs: 16000, landedOffMs: 0));
    });
  });

  group('longestWait', () {
    final reports = [
      report(1000, 0, state: 'buffering'),
      report(3000, 0),
      report(20000, 17000, state: 'buffering'),
      report(20200, 17000, state: 'buffering'),
      report(21500, 17000),
      report(30000, 25500, state: 'buffering'),
      report(30400, 25500),
    ];

    test('is the longest stretch between waiting and playing again', () {
      expect(longestWait(reports, from: 10000, until: 40000), 1500);
      expect(longestWait(reports, from: 25000, until: 40000), 400);
      expect(longestWait(reports, from: 31000, until: 40000), 0);
    });

    test(
      'a wait still open counts to the end, an older one from the start',
      () {
        expect(
          longestWait(reports.take(3).toList(), from: 10000, until: 24000),
          4000,
        );
        expect(longestWait(reports, from: 2500, until: 5000), 500);
        expect(longestWait(const [], from: 0, until: 5000), 0);
      },
    );
  });

  group('pictureRate', () {
    test('counts the new pictures of a stretch over its time', () {
      final all = readings(0, 10000);
      expect(pictureRate(all, from: 2000, until: 8000), 24);
      expect(pictureRate(all, from: 2500, until: 3500), isNull);
      expect(
        pictureRate(readings(0, 10000, frozenAt: 5000), from: 0, until: 10000),
        12,
      );
    });

    test('a count that begins again goes on from there', () {
      final reopened = [
        (t: 0, pos: 0, decoded: 240),
        (t: 1000, pos: 1000, decoded: 264),
        (t: 2000, pos: 2000, decoded: 12),
        (t: 3000, pos: 3000, decoded: 36),
      ];
      expect(pictureRate(reopened, from: 0, until: 3000), 20);
    });
  });

  group('settled', () {
    final moving = [for (var t = 0; t <= 10000; t += 250) sample(t, 5000 + t)];

    test('playing and moving', () {
      expect(settled(moving, now: 10000), isTrue);
    });

    test('not within a second of the start-up view', () {
      expect(settled(moving, now: 10000, lastStartupViewAt: 9500), isFalse);
      expect(settled(moving, now: 10000, lastStartupViewAt: 8900), isTrue);
    });

    test('not while the position stands still', () {
      final still = [
        ...moving,
        sample(10250, 15000),
        sample(11000, 15000),
        sample(11750, 15000),
      ];
      expect(settled(still, now: 11750), isFalse);
    });

    test('not while stalled or paused', () {
      final stalled = [...moving, sample(10250, 15250, stalled: true)];
      expect(settled(stalled, now: 10250), isFalse);
      final paused = [...moving, sample(10250, 15250, state: 'paused')];
      expect(settled(paused, now: 10250), isFalse);
    });

    test('not with nothing published lately', () {
      expect(settled(moving, now: 13000), isFalse);
    });
  });

  group('scenarioSelected', () {
    test('every default row when nothing is named', () {
      expect(scenarioSelected('start-mp4-8M', only: '', skip: ''), isTrue);
    });

    test('a row run only when asked runs only when named', () {
      expect(
        scenarioSelected('torrent-sintel', only: '', skip: '', whenAsked: true),
        isFalse,
      );
      expect(
        scenarioSelected(
          'torrent-sintel',
          only: 'torrent-sintel',
          skip: '',
          whenAsked: true,
        ),
        isTrue,
      );
    });

    test('only the named rows, and the warm-up', () {
      expect(
        scenarioSelected('seeks-mp4-8M', only: 'memory-4k', skip: ''),
        isFalse,
      );
      expect(
        scenarioSelected('memory-4k', only: 'memory-4k', skip: ''),
        isTrue,
      );
      expect(scenarioSelected('warmup', only: 'memory-4k', skip: ''), isTrue);
    });

    test('a skipped row never runs, named or not', () {
      expect(
        scenarioSelected(
          'memory-4k',
          only: '',
          skip: 'memory-mp4-30M,memory-4k',
        ),
        isFalse,
      );
      expect(
        scenarioSelected('memory-4k', only: 'memory-4k', skip: 'memory-4k'),
        isFalse,
      );
      expect(
        scenarioSelected('start-mp4-8M', only: '', skip: 'memory-4k'),
        isTrue,
      );
    });

    test('names are read without the spaces around them', () {
      expect(
        scenarioSelected('memory-4k', only: 'warmup, memory-4k', skip: ''),
        isTrue,
      );
    });
  });

  test('stepDownPending: a step-down still opening, until its picture', () {
    final events = [
      event('open', 0, {'reason': 'first', 'startAtMs': 0}),
      event('firstFrame', 1800),
      event('open', 10400, {'reason': 'step-down', 'startAtMs': 9000}),
      event('reopen', 10400, {'reason': 'step-down', 'keptPicture': true}),
    ];
    expect(stepDownPending(events), isTrue);
    expect(stepDownPending([...events, event('firstFrame', 12900)]), isFalse);
    expect(stepDownPending(events.take(2).toList()), isFalse);
  });

  group('trackSwitch', () {
    test('a pick settles on the track that the engine makes again', () {
      // The picked rendition's track goes and comes again under a new id 0.7 s
      // after the pick.
      final ids = [
        (t: -500, id: 1),
        (t: 300, id: 1),
        (t: 600, id: 2),
        (t: 1270, id: null),
        (t: 1300, id: 11),
        (t: 4000, id: 11),
      ];
      expect(trackSwitch(ids, at: 0, before: 1, until: 8000), (
        switchedMs: 600,
        settledMs: 1300,
        to: 11,
      ));
    });

    test('a file switches once', () {
      final ids = [(t: 0, id: 1), (t: 400, id: 2), (t: 3000, id: 2)];
      expect(trackSwitch(ids, at: 100, before: 1, until: 8100), (
        switchedMs: 300,
        settledMs: 300,
        to: 2,
      ));
    });

    test('an id is whatever the engine calls its track', () {
      final ids = [(t: 0, id: 'a:1'), (t: 400, id: 'a:2')];
      expect(trackSwitch(ids, at: 100, before: 'a:1', until: 8100), (
        switchedMs: 300,
        settledMs: 300,
        to: 'a:2',
      ));
    });

    test('a pick that changed nothing', () {
      final ids = [(t: 0, id: 1), (t: 3000, id: 1)];
      expect(trackSwitch(ids, at: 100, before: 1, until: 8100), (
        switchedMs: null,
        settledMs: null,
        to: 1,
      ));
    });
  });

  group('awayMeasures', () {
    // B's probe-home: Home 1.1 s after the trigger was asked, back with
    // `am start` 20 s later; paused 2.7 s after Home, nothing decoded while
    // away, playing again 4.4 s after the return at the same spot.
    final samples = [
      for (var t = 16000; t <= 19500; t += 250) sample(t, t - 6000),
      sample(19800, 13500, state: 'paused'),
      sample(41500, 13500),
      sample(41700, 13750),
      sample(41950, 14000),
    ];
    final pictures = [
      for (var t = 16000; t <= 50000; t += 1000)
        (
          t: t,
          pos: 0,
          decoded:
              24 * (t < 19800 ? t : (t < 41700 ? 19800 : t - 21900)) ~/ 1000,
        ),
    ];

    test('home: paused, nothing decoded away, back at the spot', () {
      final m = awayMeasures(
        samples: samples,
        pictures: pictures,
        events: [
          event('memory', 20000, {'residentMb': 600}),
          event('lifecycle', 17300, {'state': 'inactive'}),
          event('lifecycle', 17350, {'state': 'hidden'}),
          event('lifecycle', 17400, {'state': 'paused'}),
          event('lifecycle', 37600, {'state': 'resumed'}),
        ],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['pausedAfterMs'], 2700);
      expect(m['movingAgainMs'], 4400);
      expect(m['spotOffMs'], 0);
      expect(m['picturesAway'], 0);
      expect(m['eventsAfterCut'], [
        'lifecycle',
        'lifecycle',
        'lifecycle',
        'lifecycle',
      ]);
      expect(m['reopens'], isEmpty);
    });

    test("a call's end that reopens shows in the events", () {
      // B's probe-call (finding 1, before its fix): a fault said after the
      // return, a check and a reopen.
      final m = awayMeasures(
        samples: samples,
        pictures: pictures,
        events: [
          event('error', 37590, {'detail': 'x', 'sign': 'pausedUnasked'}),
          event('check', 37740, {
            'sourceIndex': 0,
            'kind': 'answers',
            'status': 206,
          }),
          event('reopen', 38600, {'reason': 'retry', 'keptPicture': true}),
        ],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['eventsAfterCut'], ['error', 'check', 'reopen']);
      expect(m['signs'], ['pausedUnasked']);
      expect(m['reopens'], [
        {'afterCutMs': 22600, 'reason': 'retry', 'keptPicture': true},
      ]);
    });

    test('a picture that kept moving while away counts its pictures', () {
      // PiP: playback goes on in the small window.
      final moving = [
        for (var t = 16000; t <= 50000; t += 250) sample(t, t - 6000),
      ];
      final decoding = [
        for (var t = 16000; t <= 50000; t += 1000)
          (t: t, pos: 0, decoded: 24 * t ~/ 1000),
      ];
      final m = awayMeasures(
        samples: moving,
        pictures: decoding,
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['pausedAfterMs'], isNull);
      expect(m['movingAgainMs'], 200);
      expect(m['spotOffMs'], 0);
      // From leaving to the return: 19 readings' worth at 24 a second.
      expect(m['picturesAway'], 24 * 19);
    });

    test("a source's 0 before it plays is not where playback moved from", () {
      // One opened again may say 0 until it plays, then moves from its
      // segment's start. Read from that 0, the film came back the whole
      // position early.
      final m = awayMeasures(
        samples: [
          for (var t = 16000; t <= 19500; t += 250) sample(t, t - 6000),
          sample(19800, 13500, state: 'paused'),
          sample(38000, 0, state: 'opening'),
          sample(42000, 12000),
          sample(42250, 12250),
        ],
        pictures: const [],
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['movingAgainMs'], 4700);
      expect(m['spotOffMs'], -1500);
    });

    test('a source opened again: the spot is where playback moves from', () {
      final m = awayMeasures(
        samples: [
          sample(19800, 13500, state: 'paused'),
          sample(38000, 0, state: 'opening'),
          for (var t = 42000; t <= 46000; t += 250) sample(t, t - 30000),
        ],
        pictures: const [],
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['spotOffMs'], -1500);
    });

    test('a resume that stalls again has its spot where it first moved', () {
      // The phone's call row (P1 Part 5): back where it left, then playback
      // that stands still now and then.
      final m = awayMeasures(
        samples: [
          sample(19800, 8787, state: 'paused'),
          sample(38000, 8787),
          sample(38250, 9037),
          sample(38500, 9037, state: 'buffering'),
          sample(40500, 9037),
          sample(40750, 9287),
          for (var t = 41000; t <= 50000; t += 250) sample(t, t - 31713),
        ],
        pictures: const [],
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['spotOffMs'], 0);
    });

    test('a backend with no counts cannot say what was decoded', () {
      final m = awayMeasures(
        samples: samples,
        pictures: const [],
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 50000,
        shownAtEnd: 13500,
      );
      expect(m['picturesAway'], isNull);
    });

    test(
      'paused all along: how far off it ended, and how long it was watched',
      () {
        final paused = [
          sample(15000, 13500, state: 'paused'),
          sample(38000, 13500, state: 'paused'),
          sample(41000, 12000, state: 'paused'),
        ];
        final m = awayMeasures(
          samples: paused,
          pictures: const [],
          events: const [],
          cut: 16000,
          leaveAt: 17100,
          returnAt: 37300,
          end: 62000,
          shownAtEnd: 12000,
        );
        expect(m['movingAgainMs'], isNull);
        expect(m['spotOffMs'], isNull);
        expect(m['endOffMs'], -1500);
        expect(m['afterReturnMs'], 24700);
      },
    );

    test('nothing said before the return: no telling how far off it ended', () {
      final m = awayMeasures(
        samples: const [],
        pictures: const [],
        events: const [],
        cut: 16000,
        leaveAt: 17100,
        returnAt: 37300,
        end: 62000,
        shownAtEnd: 12000,
      );
      expect(m['endOffMs'], isNull);
      expect(m['afterReturnMs'], 24700);
    });
  });

  group('a ladder row', () {
    test("dashHeightsById: each video Representation's id, to its height", () {
      const mpd = """
<MPD type="dynamic">
  <AdaptationSet id="0" contentType="video">
    <Representation id="0" mimeType="video/mp4" width="1920" height="1080">
      <SegmentTemplate media="chunk-stream\$RepresentationID\$-\$Number%05d\$.m4s"/>
    </Representation>
    <Representation id="1" mimeType="video/mp4" width="1280" height="720"/>
    <Representation id="2" mimeType="video/mp4" width="854" height="480"/>
  </AdaptationSet>
  <AdaptationSet id="1" contentType="audio">
    <Representation id="3" mimeType="audio/mp4" bandwidth="128000"/>
  </AdaptationSet>
</MPD>
""";
      expect(dashHeightsById(mpd), {'0': 1080, '1': 720, '2': 480});
    });

    test('firstStepDown: when the first step-down opened, or null', () {
      final events = [
        event('open', 0, {'reason': 'initial'}),
        event('firstFrame', 900),
        event('open', 12000, {'reason': 'step-down'}),
        event('open', 30000, {'reason': 'quality'}),
        event('open', 41000, {'reason': 'step-down'}),
      ];
      expect(firstStepDown(events), 12000);
      expect(firstStepDown(events.take(2).toList()), isNull);
    });

    test('timelineSegments: what the first timeline lists, repeats too', () {
      const mpd = """
<Representation id="0"><SegmentTemplate><SegmentTimeline>
  <S t="0" d="51200" r="4" />
  <S d="25600" />
</SegmentTimeline></SegmentTemplate></Representation>
<Representation id="3"><SegmentTemplate><SegmentTimeline>
  <S t="0" d="191488" r="9" />
</SegmentTimeline></SegmentTemplate></Representation>
""";
      expect(timelineSegments(mpd), 6);
      expect(timelineSegments('<MPD></MPD>'), 0);
    });

    test(
      'renditionSegments: the video segments served, in order, as heights',
      () {
        final served = [
          request(1, path: '/live/master.m3u8?qoe=live-hls-ladder-1'),
          request(2, path: '/live/1080/index.m3u8'),
          request(3, path: '/live/1080/seg00004.ts', status: 200),
          request(4, path: '/live/480/seg00005.ts', status: 200),
          request(5, path: '/live/init-stream0.m4s', status: 200),
          request(6, path: '/live/chunk-stream0-00007.m4s', status: 200),
          request(7, path: '/live/chunk-stream3-00007.m4s', status: 200),
          request(8, path: '/dash/chunk-stream1-00002.m4s', status: 200),
          request(9, path: '/live/720/seg00006.ts', status: 404),
          request(10, method: 'HEAD', path: '/live/720/seg00006.ts'),
          request(11, path: '/live/720/seg00004.ts', taken: 0.21),
          request(12, path: '/live/480/seg00007.ts', taken: 0.9),
        ];
        expect(
          renditionSegments(
            served,
            dashHeights: const {'0': 1080, '1': 720, '2': 480},
          ),
          [1080, 480, 1080, 720, 480],
          reason:
              'playlists, init segments, audio, a 404, a HEAD and one only '
              'looked into are no video segment',
        );
        expect(renditionSegments(served), [
          1080,
          480,
          480,
        ], reason: 'no manifest read: no DASH segment has a height');
      },
    );

    group(
      'playedSegments, a ladder of three qualities from its opening on',
      () {
        // Each segment asked for: its quality, its number, and the share taken.
        List<int> played(List<(int, int, double)> asked) => playedSegments(
          [
            for (final (i, (height, number, taken)) in asked.indexed)
              request(
                i,
                path: '/live/$height/seg000$number.ts',
                status: 200,
                taken: taken,
              ),
          ],
          ladder: const [1080, 720, 480],
        );

        test('leaves out the look at the same segment of each quality', () {
          expect(
            played([(1080, 3, 1), (720, 3, 1), (480, 3, 1), (1080, 4, 1)]),
            [1080, 1080],
          );
          expect(
            played([(1080, 3, 1), (720, 3, 0.2), (480, 3, 1), (1080, 4, 1)]),
            [1080, 1080],
            reason: 'it hung up on one of them',
          );
          expect(
            played([(1080, 3, 1), (720, 4, 1), (480, 4, 1), (1080, 4, 1)]),
            [1080, 1080],
            reason: 'the live list moved on between two looks',
          );
          expect(
            played([(1080, 3, 0.3), (720, 3, 1), (480, 3, 1), (720, 4, 1)]),
            [720],
            reason: 'the first was only looked into as well',
          );
        });

        test('counts what plays below the top behind the look', () {
          expect(
            played([
              (1080, 3, 1),
              (720, 3, 1),
              (480, 3, 1),
              (480, 4, 1),
              (480, 5, 1),
              (1080, 6, 1),
            ]),
            [1080, 480, 480, 1080],
          );
        });

        test('counts every segment where the player changes its quality', () {
          // Media3 goes through a ladder at one segment each.
          expect(
            played([(1080, 3, 1), (480, 4, 1), (720, 5, 1), (1080, 6, 1)]),
            [1080, 480, 720, 1080],
          );
          expect(
            played([(1080, 3, 1), (720, 4, 1), (480, 5, 1), (1080, 6, 1)]),
            [1080, 720, 480, 1080],
          );
          expect(
            played([(1080, 3, 1), (480, 4, 1), (1080, 5, 1), (720, 6, 1)]),
            [1080, 480, 1080, 720],
          );
          expect(
            played([(1080, 3, 1), (480, 4, 1), (720, 4, 1), (1080, 5, 1)]),
            [1080, 480, 720, 1080],
            reason: 'AVPlayer takes a segment again when it climbs',
          );
          expect(played([(1080, 3, 1), (720, 4, 1)]), [1080, 720]);
        });

        test('knows the look of a DASH stream too', () {
          expect(
            playedSegments(
              [
                for (final (i, (id, number)) in const [
                  (0, 3),
                  (3, 3),
                  (1, 3),
                  (2, 3),
                  (0, 4),
                  (3, 4),
                  (2, 5),
                ].indexed)
                  request(
                    i,
                    path: '/dash/chunk-stream$id-0000$number.m4s',
                    status: 206,
                    taken: 1,
                  ),
              ],
              ladder: const [1080, 720, 480],
              dashHeights: const {'0': 1080, '1': 720, '2': 480},
            ),
            [1080, 1080, 480],
            reason: 'stream 3 is the sound',
          );
        });
      },
    );

    test('tallestLoadedBy: the best picture loaded up to a moment', () {
      final served = [
        request(1, path: '/uhd/1080/seg000.ts', status: 200),
        request(2, path: '/uhd/2160/seg000.ts', status: 200),
        request(9, path: '/uhd/1080/seg003.ts', status: 200),
      ];
      expect(
        tallestLoadedBy(served, 1),
        1080,
        reason: 'an engine may begin lower and go up at once',
      );
      expect(
        tallestLoadedBy(served, 9),
        2160,
        reason:
            'the player says that it went down only when the lower picture is '
            'up, so that one is loaded by then',
      );
      expect(tallestLoadedBy(served, 0), isNull);
    });
  });

  group('header measures (P2 Part 1)', () {
    final rows = <Object?>[
      {
        't': 1,
        'method': 'GET',
        'path': '/hls/master.m3u8?qoe=x',
        'status': 302,
        'ua': 'Mozilla/5.0 X',
        'cookies': ['qoe'],
        'origin': 'http://qoe.test',
        'why': 'redirect',
      },
      {
        't': 2,
        'method': 'GET',
        'path': '/hls/master.m3u8?qoe=x&sig=1',
        'status': 200,
        'ua': 'Mozilla/5.0 X',
        'cookies': ['qoe'],
        'origin': 'http://qoe.test',
        'why': null,
      },
      {
        't': 3,
        'method': 'GET',
        'path': '/hls/v1080/seg000.ts',
        'status': 403,
        'ua': 'Mozilla/5.0 X',
        'cookies': <String>[],
        'origin': null,
        'why': 'require:Origin',
      },
      {
        't': 4,
        'method': 'GET',
        'path': '/hls/v1080/seg000.ts',
        'status': 200,
        'ua': 'Dart/3.13 (dart:io)',
        'cookies': ['qoe'],
        'origin': 'http://qoe.test',
        'why': null,
      },
      {
        't': 5,
        'method': 'GET',
        'path': '/hls/v1080/seg001.ts',
        'status': 503,
        'ua': 'Mozilla/5.0 X',
        'cookies': ['qoe'],
        'origin': 'http://qoe.test',
        'why': 'injected',
      },
    ];

    test('each request with its agent, cookie names, origin and why', () {
      final r = headeredRequestsOf(rows)[2];
      expect(
        (r.t, r.method, r.path, r.status, r.ua, r.origin, r.why),
        (
          3,
          'GET',
          '/hls/v1080/seg000.ts',
          403,
          'Mozilla/5.0 X',
          null,
          'require:Origin',
        ),
      );
      expect(r.cookies, isEmpty);
      expect(headeredRequestsOf(rows)[1].cookies, ['qoe']);
    });

    test('a request refused for a missing header is counted under it', () {
      expect(headerMeasures(headeredRequestsOf(rows))['refused'], {
        'require:Origin': 1,
      });
    });

    test('the agents a row met, each once, in order', () {
      expect(headerMeasures(headeredRequestsOf(rows))['userAgents'], [
        'Mozilla/5.0 X',
        'Dart/3.13 (dart:io)',
      ]);
    });

    // Which request each agent came with: what a stray agent was is in the
    // row, not in a server log nobody keeps (p2post-macos's Dart agent).
    test("each agent's first request is named", () {
      expect(
        headerMeasures(headeredRequestsOf(rows))['agentFirst'],
        containsPair('Dart/3.13 (dart:io)', startsWith('GET /')),
      );
      expect(
        (headerMeasures(headeredRequestsOf(rows))['agentFirst'] as Map).keys,
        ['Mozilla/5.0 X', 'Dart/3.13 (dart:io)'],
      );
    });

    test('media served are the segments answered 200 or 206', () {
      final m = headerMeasures(headeredRequestsOf(rows));
      expect((m['requests'], m['mediaServed'], m['redirects']), (5, 1, 1));
    });

    test('a segment refused and never served again is lost', () {
      expect(segmentsLost(headeredRequestsOf(rows), hasSeekPictures: true), 1);
    });

    test('a segment served on a later try is not', () {
      expect(
        segmentsLost(
          headeredRequestsOf(rows.take(4).toList()),
          hasSeekPictures: true,
        ),
        0,
      );
    });

    int lost(List<(String, int)> asked, {bool hasSeekPictures = true}) =>
        segmentsLost(
          headeredRequestsOf([
            for (final (path, status) in asked)
              {...rows.last! as Map, 'path': path, 'status': status},
          ]),
          hasSeekPictures: hasSeekPictures,
        );

    test('a segment that came in another quality is not', () {
      expect(
        lost([
          ('/hls/v1080/seg002.ts', 503),
          ('/hls/v720/seg002.ts', 200),
          ('/hls/v720/seg003.ts', 503),
          ('/hls/v480/seg003.ts?a=1', 200),
        ]),
        0,
      );
      expect(
        lost([('/hls/v1080/seg002.ts', 503), ('/hls/v720/seg003.ts', 200)]),
        1,
      );
      expect(
        lost([('/hls/aud_eng/seg002.ts', 503), ('/hls/v720/seg002.ts', 200)]),
        1,
        reason: 'the sound is another piece',
      );
    });

    test('one that the row jumped away from is not', () {
      expect(
        lost([
          ('/hls/aud_eng/seg002.ts', 503),
          ('/hls/v1080/seg003.ts', 200),
          ('/hls/aud_eng/seg002.ts', 503),
          ('/hls/aud_eng/seg010.ts', 200),
          ('/hls/aud_eng/seg011.ts', 200),
        ]),
        0,
      );
    });

    test(
      'one that the player went past is, also while it still asks for it',
      () {
        expect(
          lost([
            ('/hls/v1080/seg002.ts', 503),
            ('/hls/v720/seg003.ts', 200),
            ('/hls/v1080/seg002.ts', 503),
            ('/hls/v720/seg004.ts', 200),
            ('/hls/v720/seg010.ts', 200),
          ]),
          1,
        );
      },
    );

    // The seek bar's pictures read the film by themselves on phones and
    // tablets: its list once more, then single pieces in halving order, each
    // asked for once, until the first refusal. No film is lost with that one.
    // The numbers are those of burst503-hls on a phone.
    const film = [
      ('/hls/master.m3u8?qoe=1', 200),
      ('/hls/v480/index.m3u8', 200),
      ('/hls/v480/seg032.ts', 503),
      ('/hls/v480/seg032.ts', 200),
      ('/hls/v480/seg098.ts', 200),
      ('/hls/v480/seg099.ts', 200),
    ];
    const pictures = [
      ('/hls/master.m3u8?qoe=1', 200),
      ('/hls/v480/index.m3u8', 200),
      ('/hls/v480/seg000.ts', 200),
      ('/hls/v480/seg004.ts', 200),
      ('/hls/v480/seg062.ts', 503),
    ];

    test('one that the pictures of the seek bar were refused is not', () {
      expect(lost([...film, ...pictures]), 0);
      expect(
        lost([
          ...film,
          ...pictures,
          ('/hls/v480/seg063.ts', 200),
          ('/hls/v480/seg064.ts', 200),
        ]),
        0,
        reason: 'the film went to the next piece later, by a jump',
      );
    });

    // burst503-hls on a phone, too: the film was refused piece 20 when the row
    // jumped away from it, and a picture asked for piece 21 six seconds later.
    test('one that the row jumped away from is not, whatever the pictures of '
        'the seek bar ask for', () {
      const jumped = [
        ('/hls/master.m3u8?qoe=1', 200),
        ('/hls/v720/seg019.ts', 200),
        ('/hls/v720/seg020.ts', 503),
        ('/hls/v720/seg020.ts', 503),
        ('/hls/v480/seg026.ts', 200),
        ('/hls/v480/seg027.ts', 200),
      ];
      const seen = [
        ('/hls/master.m3u8?qoe=1', 200),
        ('/hls/v480/seg054.ts', 200),
        ('/hls/v480/seg021.ts', 200),
        ('/hls/v480/seg028.ts', 200),
        ('/hls/v480/seg079.ts', 200),
      ];
      expect(lost([...jumped, ...seen]), 0);
      expect(lost([...jumped, ...seen, ('/hls/v480/seg012.ts', 503)]), 0);
      expect(
        lost([...jumped, ...seen], hasSeekPictures: false),
        1,
        reason: 'a TV has no pictures, so the film went on there',
      );
      expect(
        lost([
          ...jumped,
          ...seen,
          ('/hls/v480/seg029.ts', 503),
          ('/hls/v480/seg030.ts', 200),
        ]),
        1,
        reason: 'the film goes on beside them, and loses one',
      );
      expect(
        lost([
          ...jumped,
          ...seen,
          ('/hls/v480/seg021.ts', 200),
          ('/hls/v480/seg022.ts', 200),
        ]),
        1,
        reason: 'the row came back, and the film went on behind it',
      );
    });

    test("the film's own is lost all the same beside the pictures", () {
      expect(
        lost([...film, ('/hls/v480/seg062.ts', 503)]),
        1,
        reason: 'nothing read the list anew',
      );
      expect(
        lost([...film, ...pictures], hasSeekPictures: false),
        1,
        reason: 'a TV has no pictures on its seek bar',
      );
      expect(
        lost([
          ...film,
          ...pictures,
          ('/hls/v480/seg070.ts', 200),
          ('/hls/v480/seg071.ts', 503),
          ('/hls/v480/seg072.ts', 200),
        ]),
        1,
        reason: 'the pictures were refused one, the film lost another',
      );
      expect(
        lost([
          ...film,
          ...pictures.take(4),
          ('/hls/v480/seg070.ts', 200),
          ('/hls/aud_eng/seg070.ts', 200),
          ('/hls/v480/seg071.ts', 503),
          ('/hls/v480/seg072.ts', 200),
        ]),
        1,
        reason: 'it follows the piece before it, as a film does',
      );
      expect(
        lost([...film, ...pictures, ('/hls/v480/seg062.ts', 503)]),
        1,
        reason: 'the film asked for it as well',
      );
      expect(
        lost([...film, film.first, ...pictures]),
        1,
        reason: 'a list that comes again and again tells nothing',
      );
    });

    test('every answer of 400 and up is counted by its why', () {
      final requests = headeredRequestsOf([
        ...rows,
        {'t': 6, 'method': 'GET', 'path': '/prog.mp4', 'status': 416},
      ]);
      expect(refusedBy(requests), {
        'require:Origin': 1,
        'injected': 1,
        '416': 1,
      });
    });
  });

  test("questions to the server's DNS service for one name", () {
    const name = 'qoe-origin.invalid';
    expect(
      lookupsOf([
        {
          'path': '/dns-query',
          'dns': {'name': name, 'type': 1},
        },
        {
          'path': '/dns-query',
          'dns': {'name': name, 'type': 28},
        },
        {
          'path': '/dns-query',
          'dns': {'name': 'other.invalid', 'type': 1},
        },
        {'path': '/a.ts', 'dns': null},
        'no row',
      ], name),
      2,
    );
  });

  test('a playlist gets whole addresses for all that it names', () {
    expect(
      withWholeAddresses('''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",URI="aud/index.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO="a"
v1080/index.m3u8

http://other.test/a.m3u8
''', Uri.parse('http://qoe.test:1/r/tag/hls/master.m3u8?qoe=tag')),
      '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",URI="http://qoe.test:1/r/tag/hls/aud/index.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1,AUDIO="a"
http://qoe.test:1/r/tag/hls/v1080/index.m3u8

http://other.test/a.m3u8
''',
    );
  });

  test("a child process's time, as macOS and Linux write it", () {
    const said = '''
    1     0:09.55 /sbin/launchd
   88     0:07.00 /usr/bin/java
  417     1:02.34 /Applications/A B.app/Contents/Home/bin/java
  417     0:00.01 /bin/ps
  418  01:00:05 java
  419 no time java
''';
    int? of(int parent) => childCpuMs(said, parent: parent, command: 'java');
    expect(of(417), 62340);
    expect(of(418), 3605000);
    expect(of(419), isNull);
    expect(of(1), isNull);
  });

  test("a child's processor time on Linux", () {
    const stat =
        '812 (java) S 417 417 417 0 -1 4194304 5 0 0 0 6123 111 0 0 20 0 31 0 9';
    expect(statCpuMs(stat, parent: 417, command: 'java'), 62340);
    expect(statCpuMs(stat, parent: 418, command: 'java'), isNull);
    expect(statCpuMs(stat, parent: 417, command: 'jav'), isNull);
    expect(statCpuMs('', parent: 417, command: 'java'), isNull);
    expect(
      statCpuMs(
        stat.replaceFirst('(java)', '(a) (b c)'),
        parent: 417,
        command: 'a) (b c',
      ),
      62340,
    );
  });
}

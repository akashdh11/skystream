import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/core/logger/app_logger.dart' show appLogRing, talker;

/// The `Home cached:` lines talker's history holds, in the order they were
/// logged.
List<String> _homeCachedLines() => [
  for (final data in talker.history)
    if (data.message case final message?
        when message.startsWith('Home cached:'))
      message,
];

void main() {
  /// A container for the test, with [overrides], disposed when the test ends.
  ProviderContainer containerWith([List<Override> overrides = const []]) {
    final container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    return container;
  }

  // The tests that move time build their timeline inside the `fakeAsync`
  // callback, with `newStopwatch: clock.stopwatch`. The tear-off binds the
  // clock that is current where it is taken, so one taken outside the callback
  // would bind the real clock.
  test(
    'marks keep their first time and their order',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 12));
      t.mark(StartupMarks.binding);
      a.elapse(const Duration(milliseconds: 30));
      t.mark(StartupMarks.preferences);
      t.mark(StartupMarks.binding);
      expect(t.order, [StartupMarks.binding, StartupMarks.preferences]);
      expect(t[StartupMarks.binding], const Duration(milliseconds: 12));
    }),
  );
  test(
    'the summary names each mark once, in whole milliseconds',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 412));
      t.mark(StartupMarks.firstFrame);
      expect(t.summary(), 'firstFrame 412 ms');
    }),
  );
  test('every mark name is namespaced for the timeline', () {
    expect(StartupMarks.all, hasLength(10));
    expect(
      StartupMarks.all.every((m) => m.startsWith('skystream.startup.')),
      isTrue,
    );
  });
  test('the default stopwatch is monotonic: a wall clock stepped back or forward moves no mark', () {
    var wall = DateTime.utc(2026, 11, 5, 12);
    withClock(Clock(() => wall), () {
      final t = StartupTimeline();
      wall = wall.subtract(const Duration(hours: 1));
      t.mark(StartupMarks.binding);
      wall = wall.add(const Duration(hours: 3));
      t.mark(StartupMarks.preferences);
      for (final m in [StartupMarks.binding, StartupMarks.preferences]) {
        expect(
          t[m],
          allOf(
            greaterThanOrEqualTo(Duration.zero),
            lessThan(const Duration(minutes: 1)),
          ),
        );
      }
    });
  });
  test(
    'a first mark emits one timeline event with its time since bootstrap; a repeat emits none',
    () => fakeAsync((a) {
      final events = <(String, Map<String, Object?>?)>[];
      final t = StartupTimeline(
        newStopwatch: clock.stopwatch,
        instant: (name, {arguments}) => events.add((name, arguments)),
      );
      a.elapse(const Duration(milliseconds: 12));
      t.mark(StartupMarks.binding);
      t.mark(StartupMarks.binding);
      expect(events, hasLength(1));
      expect(events.single.$1, StartupMarks.binding);
      expect(events.single.$2, {'sinceBootstrapUs': '12000'});
    }),
  );

  // Beyond the brief's five. Each test pins a clause they leave unchecked.
  test(
    'StartupMarks.all keeps the names 1J reads, in the order they are listed',
    () {
      expect(StartupMarks.all, [
        'skystream.startup.bootstrap',
        'skystream.startup.binding',
        'skystream.startup.errorCapture',
        'skystream.startup.deviceFacts',
        'skystream.startup.preferences',
        'skystream.startup.runApp',
        'skystream.startup.firstFrame',
        'skystream.startup.migration',
        'skystream.startup.database',
        'skystream.startup.firstIdle',
      ]);
    },
  );
  test(
    'a mark is read at its own full name, and an unmade one reads as null',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 5));
      t.mark(StartupMarks.runApp);
      expect(t['skystream.startup.runApp'], const Duration(milliseconds: 5));
      expect(t[StartupMarks.firstFrame], isNull);
      expect(t['runApp'], isNull, reason: 'the short name is not a key');
    }),
  );
  test(
    'each timeline counts from its own start',
    () => fakeAsync((a) {
      final first = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 50));
      final second = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 10));
      first.mark(StartupMarks.binding);
      second.mark(StartupMarks.binding);
      expect(first[StartupMarks.binding], const Duration(milliseconds: 60));
      expect(second[StartupMarks.binding], const Duration(milliseconds: 10));
    }),
  );
  test('each timeline makes its own stopwatch, and starts it at once', () {
    final made = <Stopwatch>[];
    Stopwatch newStopwatch() {
      final stopwatch = Stopwatch();
      made.add(stopwatch);
      return stopwatch;
    }

    StartupTimeline(newStopwatch: newStopwatch);
    StartupTimeline(newStopwatch: newStopwatch);
    expect(made, hasLength(2));
    expect(made.first, isNot(same(made.last)));
    expect(made.every((stopwatch) => stopwatch.isRunning), isTrue);
  });
  test(
    'a repeated mark adds nothing to the summary and moves nothing',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 20));
      t.mark(StartupMarks.binding);
      a.elapse(const Duration(milliseconds: 20));
      t.mark(StartupMarks.binding);
      expect(t[StartupMarks.binding], const Duration(milliseconds: 20));
      expect(t.order, [StartupMarks.binding]);
      expect(t.summary(), 'binding 20 ms');
    }),
  );
  test(
    'every first mark emits its own event, named by the mark',
    () => fakeAsync((a) {
      final events = <(String, Map<String, Object?>?)>[];
      final t = StartupTimeline(
        newStopwatch: clock.stopwatch,
        instant: (name, {arguments}) => events.add((name, arguments)),
      );
      a.elapse(const Duration(milliseconds: 12));
      t.mark(StartupMarks.binding);
      a.elapse(const Duration(milliseconds: 30));
      t.mark(StartupMarks.preferences);
      expect(events.map((e) => e.$1), [
        StartupMarks.binding,
        StartupMarks.preferences,
      ]);
      expect(events.map((e) => e.$2), [
        {'sinceBootstrapUs': '12000'},
        {'sinceBootstrapUs': '42000'},
      ]);
    }),
  );
  test(
    'order and summary follow the order the marks were made',
    () => fakeAsync((a) {
      // The first idle moment may come before the import and the data layer are
      // done, which is not the order StartupMarks.all lists them in.
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 410));
      t.mark(StartupMarks.firstFrame);
      a.elapse(const Duration(milliseconds: 2000));
      t.mark(StartupMarks.firstIdle);
      a.elapse(const Duration(milliseconds: 690));
      t.mark(StartupMarks.migration);
      a.elapse(const Duration(milliseconds: 60));
      t.mark(StartupMarks.database);
      expect(t.order, [
        StartupMarks.firstFrame,
        StartupMarks.firstIdle,
        StartupMarks.migration,
        StartupMarks.database,
      ]);
      expect(
        t.summary(),
        'firstFrame 410 ms · firstIdle 2410 ms · '
        'migration 3100 ms · database 3160 ms',
      );
    }),
  );
  test(
    'the summary lists every mark in order, joined by middle dots',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      var elapsedMs = 0;
      // deviceFacts and preferences are marked together, so they read the same.
      for (final (name, atMs) in [
        (StartupMarks.bootstrap, 0),
        (StartupMarks.binding, 12),
        (StartupMarks.errorCapture, 15),
        (StartupMarks.deviceFacts, 80),
        (StartupMarks.preferences, 80),
        (StartupMarks.runApp, 120),
        (StartupMarks.firstFrame, 410),
        (StartupMarks.migration, 520),
        (StartupMarks.database, 700),
        (StartupMarks.firstIdle, 2640),
      ]) {
        a.elapse(Duration(milliseconds: atMs - elapsedMs));
        elapsedMs = atMs;
        t.mark(name);
      }
      expect(t.order, StartupMarks.all);
      expect(
        t.summary(),
        'bootstrap 0 ms · binding 12 ms · errorCapture 15 ms · '
        'deviceFacts 80 ms · preferences 80 ms · runApp 120 ms · '
        'firstFrame 410 ms · migration 520 ms · database 700 ms · '
        'firstIdle 2640 ms',
      );
    }),
  );
  test(
    'the summary drops a part of a millisecond; the time itself keeps it',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(microseconds: 412999));
      t.mark(StartupMarks.firstFrame);
      expect(t.summary(), 'firstFrame 412 ms');
      expect(
        t[StartupMarks.firstFrame],
        const Duration(microseconds: 412999),
        reason: '1J reports the time in fractions of a millisecond',
      );
    }),
  );
  test(
    'a name outside the namespace is listed as it is',
    () => fakeAsync((a) {
      final t = StartupTimeline(newStopwatch: clock.stopwatch);
      a.elapse(const Duration(milliseconds: 7));
      t.mark('custom.step');
      expect(t.order, ['custom.step']);
      expect(t.summary(), 'custom.step 7 ms');
    }),
  );
  test('a timeline with no marks has an empty summary', () {
    final t = StartupTimeline();
    expect(t.order, isEmpty);
    expect(t.summary(), isEmpty);
  });

  // Plan 3E (Ruling 3E-22): startup.home_cached_ms's mark, Home's first frame
  // of saved rows, and its line, the process's age added.
  test('homeCached is not among all', () {
    expect(StartupMarks.homeCached, 'skystream.startup.homeCached');
    expect(
      StartupMarks.all,
      isNot(contains(StartupMarks.homeCached)),
      reason: 'a launch with no snapshot never makes it',
    );
  });
  test(
    'markAt makes a first mark at the time given, and elapsed reads the time '
    'since the timeline was made',
    () => fakeAsync((a) {
      final events = <(String, Map<String, Object?>?)>[];
      final t = StartupTimeline(
        newStopwatch: clock.stopwatch,
        instant: (name, {arguments}) => events.add((name, arguments)),
      );
      expect(t.elapsed, Duration.zero);
      a.elapse(const Duration(milliseconds: 40));
      expect(t.elapsed, const Duration(milliseconds: 40));
      // A time before now, as a frame's raster end read after its batch came.
      t.markAt(StartupMarks.homeCached, const Duration(milliseconds: 25));
      a.elapse(const Duration(milliseconds: 10));
      // A repeat moves nothing, and adds no event, as mark()'s does.
      t.markAt(StartupMarks.homeCached, const Duration(milliseconds: 45));
      t.mark(StartupMarks.homeCached);
      expect(t[StartupMarks.homeCached], const Duration(milliseconds: 25));
      expect(events.map((e) => e.$1), [StartupMarks.homeCached]);
      expect(events.map((e) => e.$2), [
        {'sinceBootstrapUs': '25000'},
      ]);
      expect(t.elapsed, const Duration(milliseconds: 50));
      // A mark made now reads the time markAt would be given now.
      t.mark(StartupMarks.binding);
      expect(t[StartupMarks.binding], const Duration(milliseconds: 50));
      expect(t.order, [StartupMarks.homeCached, StartupMarks.binding]);
    }),
  );
  test(
    'reportHomeCached logs Home cached: +n ms once, as soon as both the mark '
    'and sinceProcessStart are known, whichever comes last, and no line while '
    "either isn't",
    () {
      // Talker's lines kept off the console; its history read, then emptied.
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() {
        debugPrint = printing;
        talker.cleanHistory();
        appLogRing.clear();
      });
      talker.cleanHistory();
      fakeAsync((a) {
        // The mark first, then the process's age (M22).
        final marked = StartupTimeline(newStopwatch: clock.stopwatch);
        reportHomeCached(marked);
        expect(_homeCachedLines(), isEmpty, reason: 'neither is known');
        marked.markAt(
          StartupMarks.homeCached,
          const Duration(milliseconds: 1500, microseconds: 999),
        );
        reportHomeCached(marked);
        expect(_homeCachedLines(), isEmpty, reason: 'the mark alone');
        marked.sinceProcessStart = const Duration(milliseconds: 420);
        reportHomeCached(marked);
        expect(_homeCachedLines(), [
          'Home cached: +1920 ms',
        ], reason: 'the whole milliseconds of the age plus the mark');
        reportHomeCached(marked);
        expect(_homeCachedLines(), hasLength(1), reason: 'once a timeline');

        // The process's age first, then the mark.
        final aged = StartupTimeline(newStopwatch: clock.stopwatch);
        aged.sinceProcessStart = const Duration(milliseconds: 300);
        reportHomeCached(aged);
        expect(_homeCachedLines(), hasLength(1), reason: 'the age alone');
        a.elapse(const Duration(milliseconds: 1000));
        aged.mark(StartupMarks.homeCached);
        reportHomeCached(aged);
        reportHomeCached(aged);
        expect(_homeCachedLines(), [
          'Home cached: +1920 ms',
          'Home cached: +1300 ms',
        ]);
      });
    },
  );

  test(
    'without an override, the provider throws and names what to override',
    () {
      final container = containerWith();
      expect(
        () => container.read(startupTimelineProvider),
        throwsA(
          predicate<Object>(
            (e) => '$e'.contains(
              'startupTimelineProvider is overridden at start-up',
            ),
          ),
        ),
      );
    },
  );
  test('overridden with a timeline, the provider hands out that one', () {
    final timeline = StartupTimeline();
    final container = containerWith([
      startupTimelineProvider.overrideWithValue(timeline),
    ]);
    expect(container.read(startupTimelineProvider), same(timeline));
  });
  test('the provider is kept alive when nobody listens', () async {
    // Not overridden: a provider that start-up overrides with a value is kept
    // whatever its own setting is. This one throws, so it is listened to with
    // an error handler, which keeps the error from being reported as unhandled.
    final container = containerWith();
    container
        .listen(startupTimelineProvider, (_, _) {}, onError: (_, _) {})
        .close();
    await container.pump();
    expect(container.read(startupTimelineProvider.exists), isTrue);
  });
}

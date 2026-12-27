// The CloudStream loaded set's bookkeeping (plan 2F-4, Ruling 2F-5).
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

ExtensionId _id(String n) =>
    ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$n');

void main() {
  late DateTime now;
  late CloudStreamLoadPolicy policy;
  final a = _id('A'), b = _id('B'), c = _id('C'), d = _id('D');

  void tick(Duration by) => now = now.add(by);

  setUp(() {
    now = DateTime.utc(2026, 11, 12, 9);
    policy = CloudStreamLoadPolicy(maxLoaded: 3, clock: Clock(() => now));
  });

  void loadAll(List<ExtensionId> ids) {
    for (final id in ids) {
      policy.loaded(id);
      tick(const Duration(seconds: 1));
    }
  }

  test('the limits are 6, 12 and 24', () {
    expect(cloudStreamLoadedPluginLimit(RamClass.low), 6);
    expect(cloudStreamLoadedPluginLimit(RamClass.mid), 12);
    expect(cloudStreamLoadedPluginLimit(RamClass.high), 24);
  });

  test('empty follows loaded and unloaded', () {
    expect(policy.empty, isTrue);
    policy.loaded(a);
    policy.loaded(b);
    expect(policy.empty, isFalse);
    policy.unloaded(a);
    expect(policy.empty, isFalse);
    policy.unloaded(b);
    expect(policy.empty, isTrue);
  });

  group('evictFor', () {
    test('returns nothing while there is room', () {
      loadAll([a, b]);
      expect(policy.evictFor(c), isEmpty);
    });

    test('the least recently used goes first', () {
      loadAll([a, b, c]);
      expect(policy.evictFor(d), [a]);
    });

    test('brings the count to maxLoaded - 1, oldest first', () {
      policy = CloudStreamLoadPolicy(maxLoaded: 2, clock: Clock(() => now));
      loadAll([a, b, c]);
      expect(policy.evictFor(d), [a, b]);
    });

    test('touched refreshes', () {
      loadAll([a, b, c]);
      policy.touched(a);
      expect(policy.evictFor(d), [b]);
    });

    test('touched for a plugin not loaded is never returned', () {
      loadAll([a, b, c]);
      policy.touched(d);
      expect(policy.evictFor(_id('E')), [a]);
      tick(const Duration(minutes: 11));
      expect(policy.idleExpired(), isNot(contains(d)));
      expect(policy.idleExpired(), [a, b, c]);
      expect(policy.onCritical(), isNot(contains(d)));
    });

    test('ties in recency keep load order', () {
      policy.loaded(a);
      policy.loaded(b);
      policy.loaded(c);
      expect(policy.evictFor(d), [a]);
    });

    test('the full order at maxLoaded 1 keeps load order on ties', () {
      policy = CloudStreamLoadPolicy(maxLoaded: 1, clock: Clock(() => now));
      policy.loaded(a);
      policy.loaded(b);
      policy.loaded(c);
      expect(policy.evictFor(d), [a, b, c]);
    });

    test('never returns the incoming plugin', () {
      policy = CloudStreamLoadPolicy(maxLoaded: 1, clock: Clock(() => now));
      loadAll([a, b]);
      expect(policy.evictFor(a), [b]);
    });

    test('returns fewer when the rest are busy, and the count may pass', () {
      loadAll([a, b, c]);
      policy.callStarted(a);
      policy.sessionOpened(b);
      expect(policy.evictFor(d), [c]);
      policy.callStarted(c);
      expect(policy.evictFor(d), isEmpty);
    });
  });

  group('in use', () {
    test('a call in flight, an open screen, or pending links (extractor)', () {
      loadAll([a, b, c]);
      expect(policy.inUse(a), isFalse);
      policy.callStarted(a);
      expect(policy.inUse(a), isTrue);
      policy.callEnded(a);
      expect(policy.inUse(a), isFalse);
      policy.sessionOpened(b);
      expect(policy.inUse(b), isTrue);
      policy.sessionClosed(b);
      expect(policy.inUse(b), isFalse);

      policy.linksStarted();
      expect(policy.inUse(c), isFalse);
      policy.markExtractorOnly(c, true);
      expect(policy.inUse(c), isTrue);
      expect(policy.inUse(a), isFalse);
      policy.linksEnded();
      expect(policy.inUse(c), isFalse);
      policy.linksStarted();
      policy.markExtractorOnly(c, false);
      expect(policy.inUse(c), isFalse);
    });

    test('counts nest', () {
      loadAll([a]);
      policy.callStarted(a);
      policy.callStarted(a);
      policy.callEnded(a);
      expect(policy.inUse(a), isTrue);
      policy.callEnded(a);
      expect(policy.inUse(a), isFalse);
    });

    test('an end without a start is ignored, and asserts in debug', () {
      loadAll([a]);
      expect(() => policy.callEnded(a), throwsAssertionError);
      expect(() => policy.sessionClosed(a), throwsAssertionError);
      expect(() => policy.linksEnded(), throwsAssertionError);
      policy.callStarted(a);
      expect(policy.inUse(a), isTrue);
    });

    test('a call plus a session protects until both end', () {
      policy = CloudStreamLoadPolicy(maxLoaded: 2, clock: Clock(() => now));
      loadAll([a, b]);
      policy.callStarted(a);
      policy.sessionOpened(a);
      tick(const Duration(hours: 1));
      expect(policy.evictFor(c), [b]);
      policy.callEnded(a);
      expect(policy.inUse(a), isTrue);
      expect(policy.onCritical(), [b]);
      expect(policy.idleExpired(), [b]);
      policy.sessionClosed(a);
      expect(policy.inUse(a), isFalse);
    });

    test('nested sessions keep it in use', () {
      loadAll([a]);
      policy.sessionOpened(a);
      policy.sessionOpened(a);
      policy.sessionClosed(a);
      expect(policy.inUse(a), isTrue);
      expect(policy.onCritical(), isEmpty);
      policy.sessionClosed(a);
      expect(policy.inUse(a), isFalse);
    });

    test('overlapping loadLinks keep extractors in use until both end', () {
      loadAll([a, b]);
      policy.markExtractorOnly(a, true);
      policy.linksStarted();
      policy.linksStarted();
      policy.linksEnded();
      expect(policy.inUse(a), isTrue);
      expect(policy.inUse(b), isFalse);
      expect(policy.onCritical(), [b]);
      policy.linksEnded();
      expect(policy.inUse(a), isFalse);
    });

    test('an extractor with a call in flight stays in use after links end', () {
      loadAll([a]);
      policy.markExtractorOnly(a, true);
      policy.linksStarted();
      policy.callStarted(a);
      policy.linksEnded();
      expect(policy.inUse(a), isTrue);
    });

    test('busy plugins are never chosen by any of the three', () {
      loadAll([a, b, c]);
      policy.callStarted(a);
      policy.sessionOpened(b);
      policy.markExtractorOnly(c, true);
      policy.linksStarted();
      tick(const Duration(hours: 1));
      expect(policy.evictFor(d), isEmpty);
      expect(policy.idleExpired(), isEmpty);
      expect(policy.onCritical(), isEmpty);
    });
  });

  group('idle', () {
    test('holds at 9:59 and returns at 10:00', () {
      policy.loaded(a);
      tick(const Duration(minutes: 9, seconds: 59));
      expect(policy.idleExpired(), isEmpty);
      tick(const Duration(seconds: 1));
      expect(policy.idleExpired(), [a]);
    });

    test('touched and the end of a call restart the time', () {
      loadAll([a, b]);
      tick(const Duration(minutes: 9));
      policy.touched(a);
      policy.callStarted(b);
      tick(const Duration(minutes: 5));
      policy.callEnded(b);
      tick(const Duration(minutes: 6));
      expect(policy.idleExpired(), [a]);
    });
  });

  test('an extractor held through a long loadLinks is not idle at its end', () {
    policy.loaded(a);
    policy.markExtractorOnly(a, true);
    policy.linksStarted();
    tick(const Duration(minutes: 30));
    expect(policy.idleExpired(), isEmpty);
    policy.linksEnded();
    expect(policy.idleExpired(), isEmpty);
    tick(const Duration(minutes: 10));
    expect(policy.idleExpired(), [a]);
  });

  test('onCritical returns every loaded plugin not in use', () {
    loadAll([a, b, c]);
    policy.callStarted(b);
    expect(policy.onCritical(), [a, c]);
    policy.unloaded(a);
    expect(policy.onCritical(), [c]);
  });

  group('loads under way (Ruling 2F-93)', () {
    test('a plugin loading is in use, and its idle time starts at its '
        'end', () {
      policy.loadStarted(a);
      expect(policy.inUse(a), isTrue);
      policy.loaded(a);
      tick(const Duration(hours: 1));
      expect(policy.idleExpired(), isEmpty);
      expect(policy.onCritical(), isEmpty);
      policy.loadEnded(a);
      expect(policy.inUse(a), isFalse);
      expect(policy.idleExpired(), isEmpty, reason: 'its time starts now');
      tick(const Duration(minutes: 10));
      expect(policy.idleExpired(), [a]);
      expect(() => policy.loadEnded(a), throwsAssertionError);
    });

    test('evictFor counts the loads under way, and a reload of a loaded '
        'plugin once', () {
      loadAll([a, b]);
      policy.loadStarted(c);
      expect(policy.evictFor(d), [a], reason: 'a, b and c leave no room');
      policy.loadStarted(a);
      expect(policy.evictFor(d), [
        b,
      ], reason: 'a reloads: three, counted once, and in use');
    });

    test('fits: room under the cap, counting the loads under way, or enough '
        'not in use to make it', () {
      loadAll([a, b]);
      expect(policy.fits(d), isTrue, reason: 'two of three');
      policy.loadStarted(c);
      expect(policy.fits(d), isTrue, reason: 'a can make room');
      policy.callStarted(a);
      policy.sessionOpened(b);
      expect(policy.fits(d), isFalse, reason: 'every one is in use');
      policy.callEnded(a);
      expect(policy.fits(d), isTrue);
      policy.loadStarted(_id('E'));
      expect(
        policy.fits(d),
        isFalse,
        reason: 'four of three: one not in use is not enough',
      );
    });

    test('a plugin kept in use only by calls that linger past their grace '
        '(their callers gave up, and the engine has not answered) holds no room '
        'under the cap, and is never chosen; one use more and it counts again '
        '(Ruling 2F-101)', () {
      loadAll([a, b, c]);
      policy
        ..callStarted(a)
        ..callLingers(a);
      expect(policy.inUse(a), isTrue);
      expect(policy.fits(d), isTrue, reason: 'b and c: room for d');
      expect(policy.evictFor(d), isEmpty);
      policy.loaded(d);
      expect(policy.overCap(), isEmpty, reason: 'b, c and d: at the cap');
      policy.callStarted(a);
      expect(policy.overCap(), [b], reason: 'a fresh call: a counts again');
      policy
        ..callEnded(a)
        ..lingerEnded(a)
        ..callEnded(a);
      expect(policy.overCap(), [b], reason: 'idle now, and counted');
    });

    test('extractor-only plugins kept in use only by the links of a lingering '
        'loadLinks hold no room under the cap; pending links of a live one '
        'make them count (Ruling 2F-101)', () {
      final e = _id('E');
      loadAll([a, b, c, e]);
      policy
        ..sessionOpened(e)
        ..markExtractorOnly(b, true)
        ..markExtractorOnly(c, true)
        ..linksStarted()
        ..callStarted(a)
        ..callLingers(a, links: true);
      expect(policy.fits(d), isTrue, reason: 'only e holds room');
      expect(policy.onCritical(), isEmpty, reason: 'all four in use');
      policy.linksStarted();
      expect(policy.fits(d), isFalse, reason: 'live links: b, c and e');
      policy.linksEnded();
      expect(policy.fits(d), isTrue);
      policy
        ..lingerEnded(a, links: true)
        ..linksEnded()
        ..callEnded(a);
      expect(policy.fits(d), isTrue, reason: 'idle now: room is made');
      expect(policy.evictFor(d), [b, c]);
    });

    test('overCap names the least recently used not in use, enough to bring '
        'what is loaded or loading back to the cap', () {
      loadAll([a, b, c, d]);
      expect(policy.overCap(), [a]);
      policy.callStarted(a);
      expect(policy.overCap(), [b], reason: 'a is in use');
      policy.loadStarted(_id('E'));
      expect(policy.overCap(), [b, c]);
      policy.unloaded(b);
      policy.unloaded(c);
      expect(policy.overCap(), isEmpty);
    });
  });
}

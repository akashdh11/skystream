import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/application/slow_hosts.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart'
    show SlowWay;
import 'package:skystream/features/player/data/proxy/speed_trial.dart'
    show TrialResult;

import '../../../app/support/test_preferences.dart' show testPreferences;
import '../support/slow_host_findings.dart';

RemoteSource _film(
  String url, {
  MediaType type = MediaType.progressive,
  String? interceptor,
}) => RemoteSource(
  uri: Uri.parse(url),
  mediaType: type,
  interceptorHandle: interceptor,
);

void main() {
  late List<String> measured;
  late TrialResult? finds;
  late List<(String, SlowWay)> told;
  late SlowHosts hosts;
  final rests = ValueNotifier(false);

  setUp(() {
    measured = [];
    finds = kSlowsEach;
    told = [];
    hosts = SlowHosts((
      source, {
      required at,
      required lasts,
      required within,
    }) async {
      measured.add('${source.uri} $at');
      return finds;
    }, reads: (source, way) => told.add(('${source.uri}', way)));
  });

  Future<void> ask(
    RemoteSource source, {
    double at = 0,
    Duration lasts = const Duration(hours: 1),
  }) => hosts.ask(source, at: at, lasts: lasts, downloadRests: rests);

  test('what was found counts once it is taken: then for every film of that '
      'server, and for no other', () async {
    final film = _film('https://a.test/1.mp4');
    expect(hosts.takes(film), isFalse);
    await ask(film, at: 0.5);
    expect(measured, ['https://a.test/1.mp4 0.5']);
    expect(hosts.knows(film), isFalse);
    expect(hosts.takes(_film('https://b.test/1.mp4')), isFalse);
    expect(told, isEmpty);

    expect(hosts.takes(film), isTrue);
    expect(told, [
      ('https://a.test/1.mp4', kSlowsEach.wayFor(const Duration(hours: 1))),
    ]);
    expect(hosts.takes(film), isFalse, reason: 'it is known by now');
    expect(hosts.knows(film), isTrue);
    expect(hosts.knows(_film('https://a.test/2.mkv')), isTrue);
    expect(hosts.knows(_film('https://a.test:8443/2.mkv')), isFalse);
    expect(hosts.knows(_film('https://b.test/1.mp4')), isFalse);
  });

  test(
    'a server is asked until what was found is taken, or holds no more',
    () async {
      final film = _film('https://a.test/1.mp4');
      final start = DateTime(2026);
      bool asked(int seconds) => withClock(
        Clock.fixed(start.add(Duration(seconds: seconds))),
        () => hosts.isAsked(film),
      );
      expect(asked(0), isFalse);
      final answer = withClock(Clock.fixed(start), () => ask(film));
      expect(asked(0), isTrue);
      await answer;
      expect(asked(59), isTrue, reason: 'it is there to be taken');
      expect(asked(60), isFalse);
      withClock(Clock.fixed(start), () => hosts.takes(film));
      expect(asked(0), isFalse);

      // It has nothing better to give.
      finds = null;
      final other = _film('https://b.test/1.mp4');
      await withClock(Clock.fixed(start), () => ask(other));
      expect(
        withClock(Clock.fixed(start), () => hosts.isAsked(other)),
        isFalse,
      );
    },
  );

  test('it asks what the film comes with as the trial begins, and only then: '
      'what brings no more than that is no better way', () async {
    var asked = 0;
    Future<void> askWith(String url, Future<int?> Function() comesWith) =>
        hosts.ask(
          _film(url),
          at: 0,
          lasts: const Duration(hours: 1),
          downloadRests: rests,
          comesWith: () {
            asked++;
            expect(measured, hasLength(asked - 1), reason: 'before the trial');
            return comesWith();
          },
        );
    await askWith('https://a.test/1.mp4', () async => 3000000);
    expect(hosts.takes(_film('https://a.test/1.mp4')), isFalse);
    await askWith('https://a.test/2.mp4', () async => 1000000);
    expect(asked, 1, reason: 'the server rests after a no');

    await askWith('https://b.test/1.mp4', () async => 1000000);
    expect(hosts.takes(_film('https://b.test/1.mp4')), isTrue);
    await askWith('https://c.test/1.mp4', () async => null);
    expect(hosts.takes(_film('https://c.test/1.mp4')), isTrue);
    // One that never says it holds nothing up.
    await askWith('https://d.test/1.mp4', () => Completer<int?>().future);
    expect(hosts.takes(_film('https://d.test/1.mp4')), isTrue);
  });

  test('what nobody has taken within a minute is forgotten, and may be asked '
      'again', () async {
    final film = _film('https://a.test/1.mp4');
    final start = DateTime(2026);
    Future<T> after<T>(int seconds, FutureOr<T> Function() what) async =>
        withClock(
          Clock.fixed(start.add(Duration(seconds: seconds))),
          () async => what(),
        );
    await after(0, () => ask(film));
    await after(30, () => ask(film));
    expect(measured, hasLength(1));
    expect(await after(60, () => hosts.takes(film)), isFalse);
    expect(hosts.knows(film), isFalse);
    await after(61, () => ask(film));
    expect(measured, hasLength(2));
    expect(await after(62, () => hosts.takes(film)), isTrue);
  });

  test('a no holds for five minutes, for the whole server, and so does not '
      'knowing', () async {
    const shared = TrialResult(length: 1 << 40, one: 1000, three: 1500);
    final start = DateTime(2026);
    Future<void> askAfter(Duration time, String url) =>
        withClock(Clock.fixed(start.add(time)), () => ask(_film(url)));
    for (final (server, found) in [('c', shared), ('d', null)]) {
      finds = found;
      final before = measured.length;
      await askAfter(Duration.zero, 'https://$server.test/1.mp4');
      await askAfter(const Duration(minutes: 4), 'https://$server.test/1.mp4');
      expect(measured, hasLength(before + 1));
      expect(hosts.takes(_film('https://$server.test/1.mp4')), isFalse);
    }
    measured.clear();
    await askAfter(Duration.zero, 'https://a.test/1.mp4');
    await askAfter(const Duration(minutes: 4), 'https://a.test/2.mp4');
    expect(measured, hasLength(1));
    await askAfter(const Duration(minutes: 4), 'https://b.test/1.mp4');
    expect(measured, hasLength(2));
    await askAfter(const Duration(minutes: 5), 'https://a.test/2.mp4');
    expect(measured, hasLength(3));
    expect(hosts.knows(_film('https://a.test/1.mp4')), isFalse);
  });

  test('a no of a line that stood still on the way is asked once more, by a '
      'film that stands, and then holds like any other', () async {
    final film = _film('https://a.test/1.mp4');
    final start = DateTime(2026);
    Future<void> asks(
      int seconds,
      TrialResult? found, {
      Duration? within,
      bool opens = false,
    }) {
      finds = found;
      return withClock(
        Clock.fixed(start.add(Duration(seconds: seconds))),
        () => hosts.ask(
          film,
          at: 0,
          lasts: const Duration(hours: 1),
          within: within,
          opens: opens,
          downloadRests: rests,
        ),
      );
    }

    const unsure = TrialResult(
      length: 1 << 40,
      one: 1000,
      three: 1500,
      isUnsure: true,
    );
    await asks(0, unsure);
    await asks(4, unsure);
    expect(measured, hasLength(1), reason: 'its connections make up for it');
    await asks(10, unsure, within: const Duration(seconds: 4));
    expect(measured, hasLength(1), reason: 'the film plays');
    await asks(20, unsure);
    expect(measured, hasLength(2));
    await asks(26, unsure);
    await asks(319, unsure);
    expect(measured, hasLength(2), reason: 'twice is enough');

    // Also where neither of the two was by a film that stood.
    const some = Duration(seconds: 8);
    hosts = SlowHosts((
      source, {
      required at,
      required lasts,
      required within,
    }) async {
      measured.add('$within');
      return finds;
    }, reads: toldNobody);
    measured.clear();
    await asks(0, unsure, within: some, opens: true);
    await asks(10, unsure, within: some);
    await asks(20, unsure);
    expect(measured, ['$some', '$some']);
    measured.clear();
    await asks(310, unsure);
    // The film came to itself. This is one of an hour later.
    await asks(4000, unsure);
    await asks(4010, unsure);
    expect(measured, hasLength(3));
    await asks(4020, unsure);
    expect(measured, hasLength(3));
  });

  test('a server whose line stood still is measured anew after five '
      'minutes', () async {
    final film = _film('https://a.test/1.mp4');
    final start = DateTime(2026);
    Future<void> asks(int seconds, TrialResult? found) {
      finds = found;
      return withClock(
        Clock.fixed(start.add(Duration(seconds: seconds))),
        () => ask(film),
      );
    }

    await asks(0, const TrialResult.unsure());
    await asks(10, const TrialResult.unsure());
    await asks(309, const TrialResult.unsure());
    expect(measured, hasLength(2));
    // After that it begins anew.
    measured.clear();
    await asks(320, const TrialResult.unsure());
    await asks(325, kSlowsEach);
    expect(measured, hasLength(2));
    expect(
      withClock(
        Clock.fixed(start.add(const Duration(seconds: 326))),
        () => hosts.takes(film),
      ),
      isTrue,
    );
  });

  test('one that had too little time on a line that stood still too is '
      'measured again once there is no such limit', () async {
    final film = _film('https://a.test/1.mp4');
    finds = const TrialResult.unsure();
    var after = Duration.zero;
    Future<void> asks({Duration? within, bool opens = false}) => withClock(
      Clock.fixed(DateTime(2026).add(after += const Duration(seconds: 9))),
      () => hosts.ask(
        film,
        at: 0,
        lasts: const Duration(hours: 1),
        within: within,
        opens: opens,
        downloadRests: rests,
      ),
    );
    const some = Duration(seconds: 8);
    await asks(within: some, opens: true);
    await asks(within: some, opens: true);
    expect(measured, hasLength(1));
    await asks(within: some);
    await asks(within: some);
    expect(measured, hasLength(2));
    await asks();
    await asks();
    expect(measured, hasLength(3));
  });

  test('a way that a line has given that stood still is as good as any '
      'other', () async {
    final film = _film('https://a.test/1.mp4');
    finds = const TrialResult(
      length: 1 << 40,
      one: 1000,
      three: 3000,
      isUnsure: true,
    );
    await ask(film);
    expect(hosts.takes(film), isTrue);
    expect(hosts.knows(film), isTrue);
  });

  test('what was cut short while a film opened is measured again once that has '
      'shown its picture, and then only for one that stands', () async {
    final film = _film('https://a.test/1.mp4');
    finds = null;
    Future<void> asks({Duration? within, bool opens = false}) => hosts.ask(
      film,
      at: 0,
      lasts: const Duration(hours: 1),
      within: within,
      opens: opens,
      downloadRests: rests,
    );
    const some = Duration(seconds: 8);
    await withClock(Clock.fixed(DateTime(2026)), () async {
      await asks(within: some, opens: true);
      await asks(within: some, opens: true);
      expect(measured, hasLength(1));
      await asks(within: some);
      expect(measured, hasLength(2));
      await asks(within: some);
      expect(measured, hasLength(2));
      await asks();
      expect(measured, hasLength(3));
      await asks();
      expect(measured, hasLength(3));
    });
  });

  test('a trial ends with its film, and only while it runs', () async {
    final film = _film('https://a.test/1.mp4');
    final answer = Completer<TrialResult?>();
    final ended = <String>[];
    hosts = SlowHosts(
      (source, {required at, required lasts, required within}) => answer.future,
      ends: (source) => ended.add('${source.uri}'),
      reads: toldNobody,
    );
    hosts.leave(film);
    expect(ended, isEmpty);
    final asked = ask(film);
    hosts.leave(_film('https://b.test/1.mp4'));
    expect(ended, isEmpty);
    hosts.leave(film);
    expect(ended, ['https://a.test/1.mp4']);
    answer.complete(null);
    await asked;
    hosts.leave(film);
    expect(ended, hasLength(1));
  });

  test('a server that the proxy has taken back is no slow one any more, and is '
      'not measured again for five minutes', () async {
    final film = _film('https://a.test/1.mp4');
    final answers = [Completer<bool>(), Completer<bool>()];
    var checks = 0;
    hosts = SlowHosts(
      (source, {required at, required lasts, required within}) async {
        measured.add('${source.uri}');
        return finds;
      },
      reads: toldNobody,
      still: (_, {required lasts}) => answers[checks++].future,
    );
    await hosts.check(film, lasts: const Duration(hours: 1));
    expect(checks, 0, reason: 'nobody has called it slow');
    final start = DateTime(2026);
    await withClock(Clock.fixed(start), () async {
      await ask(film);
      expect(hosts.takes(film), isTrue);
      final first = hosts.check(film, lasts: const Duration(hours: 1));
      await hosts.check(film, lasts: const Duration(hours: 1));
      expect(checks, 1, reason: 'one question at a time');
      answers[0].complete(true);
      await first;
      expect(hosts.knows(film), isTrue);
    });
    await withClock(
      Clock.fixed(start.add(const Duration(minutes: 9))),
      () async {
        answers[1].complete(false);
        await hosts.check(film, lasts: const Duration(hours: 1));
        expect(hosts.knows(film), isFalse);
        await ask(film);
        expect(measured, hasLength(1));
      },
    );
    await withClock(
      Clock.fixed(start.add(const Duration(minutes: 14))),
      () => ask(film),
    );
    expect(measured, hasLength(2));
  });

  test('one that had too little time to be measured is measured again once '
      'there is no such limit', () async {
    final film = _film('https://a.test/1.mp4');
    final limits = <Duration?>[];
    hosts = SlowHosts((
      _, {
      required at,
      required lasts,
      required within,
    }) async {
      limits.add(within);
      return within == null ? kSlowsEach : null;
    }, reads: toldNobody);
    const little = Duration(seconds: 4);
    Future<void> askWithin(Duration? within) => hosts.ask(
      film,
      at: 0,
      lasts: const Duration(hours: 1),
      downloadRests: rests,
      within: within,
    );
    await askWithin(little);
    await askWithin(little);
    expect(limits, [little]);
    await askWithin(null);
    expect(limits, [little, null]);
    expect(hosts.takes(film), isTrue);
    await askWithin(null);
    expect(limits, hasLength(2));
  });

  test(
    'what was found while a download came to rest counts for nothing',
    () async {
      final film = _film('https://a.test/1.mp4');
      final answers = [Completer<TrialResult?>(), Completer<TrialResult?>()];
      var asked = 0;
      hosts = SlowHosts(
        (_, {required at, required lasts, required within}) =>
            answers[asked++].future,
        reads: toldNobody,
      );
      final first = ask(film);
      rests.value = true;
      addTearDown(() => rests.value = false);
      answers[0].complete(kSlowsEach);
      await first;
      expect(hosts.takes(film), isFalse);

      final second = ask(film);
      expect(asked, 2, reason: 'it needs no five minutes');
      answers[1].complete(kSlowsEach);
      await second;
      expect(hosts.takes(film), isTrue);
    },
  );

  test('it is for a film in one file from the web', () async {
    // What a plugin has put behind the app's proxy counts as its server's.
    final proxy = LocalProxyService.instance;
    await proxy.ensureStarted();
    addTearDown(proxy.shutdown);
    final given = _film(proxy.getProxyUrl('https://a.test/1.mp4'));
    expect(isLoopback(given.uri), isTrue);
    expect(hosts.canHelp(given), isTrue);
    await ask(given);
    expect(hosts.takes(given), isTrue);
    expect(hosts.knows(_film('https://a.test/1.mp4')), isTrue);
    expect(hosts.knows(given), isTrue);
    expect(SlowHosts.serverBehind(given.uri), 'a.test:443');
    expect(
      SlowHosts.serverBehind(Uri.parse('http://b.test:81/1.mp4')),
      'b.test:81',
    );

    for (final other in [
      _film('https://a.test/1.m3u8', type: MediaType.hls),
      _film('https://a.test/1.mpd', type: MediaType.dash),
      _film('https://a.test/1.mp4', interceptor: 'cs3:1'),
      _film(proxy.serveM3u8('#EXTM3U')),
      // TorrServer's.
      _film('http://127.0.0.1:8090/stream'),
    ]) {
      expect(hosts.canHelp(other), isFalse, reason: '$other');
      expect(hosts.knows(other), isFalse, reason: '$other');
      await ask(other);
      expect(hosts.takes(other), isFalse, reason: '$other');
    }
    expect(measured, hasLength(1));
  });

  group('what is known for a week', () {
    late Preferences preferences;
    final film = _film('https://a.test/1.mp4');

    /// The app after a start.
    SlowHosts starts() => SlowHosts(
      (source, {required at, required lasts, required within}) async {
        measured.add('${source.uri} $at');
        return finds;
      },
      reads: (source, way) => told.add(('${source.uri}', way)),
      still: (source, {required lasts}) async => false,
      known: KnownServers(preferences),
    );

    setUp(() async {
      preferences = await testPreferences({});
      hosts = starts();
    });

    test(
      'a slow server is read the better way from the first film on',
      () async {
        await ask(film);
        expect(hosts.takes(film), isTrue);
        final (_, way) = told.single;
        told.clear();
        hosts = starts();
        final next = _film('https://a.test/2.mp4');
        expect(hosts.knows(next), isTrue);
        expect(told, [('https://a.test/2.mp4', way)]);
        // The proxy is told once.
        expect(hosts.knows(film), isTrue);
        expect(told, hasLength(1));
        expect(hosts.knows(_film('https://b.test/1.mp4')), isFalse);
      },
    );

    test('one where that has not helped is none at the next start', () async {
      await ask(film);
      expect(hosts.takes(film), isTrue);
      await hosts.check(film, lasts: const Duration(hours: 1));
      expect(hosts.knows(film), isFalse);
      expect(starts().knows(film), isFalse);
    });

    test('a server that has refused two trials in a row beside nothing but the '
        'film takes one request at a time', () async {
      var now = DateTime(2026);
      await withClock(Clock(() => now), () async {
        Future<void> refuses({required bool isFirst}) async {
          finds = TrialResult.refused(isFirst: isFirst);
          now = now.add(const Duration(minutes: 5));
          await ask(film);
        }

        await refuses(isFirst: true);
        // This one says that it takes two.
        await refuses(isFirst: false);
        await refuses(isFirst: true);
        expect(measured, hasLength(3));
        await refuses(isFirst: true);
        expect(measured, hasLength(4));
        for (final app in [hosts, starts()]) {
          hosts = app;
          await refuses(isFirst: true);
        }
        expect(measured, hasLength(4));
        expect(hosts.takes(film), isFalse);
      });
    });

    test('one that has let a trial in between takes more, also where the line '
        'stood still then', () async {
      var now = DateTime(2026);
      await withClock(Clock(() => now), () async {
        const isRefused = TrialResult.refused(isFirst: true);
        for (final found in [
          isRefused,
          const TrialResult(
            length: 1 << 40,
            one: 1000,
            three: 1500,
            isUnsure: true,
          ),
          isRefused,
          null,
        ]) {
          finds = found;
          await ask(film);
          now = now.add(const Duration(minutes: 5));
        }
        expect(measured, hasLength(4));
      });
    });

    test('a server that has refused a trial rests, and one that takes one '
        'request at a time gets none', () async {
      finds = const TrialResult.refused();
      var now = DateTime(2026);
      await withClock(Clock(() => now), () async {
        await ask(film);
        expect(hosts.takes(film), isFalse);
        await ask(film);
        expect(measured, hasLength(1));
        now = now.add(const Duration(minutes: 5));
        await ask(film);
        expect(measured, hasLength(2));
        KnownServers(preferences)
            .keepHabit('a.test:443', ServerHabit.oneAtATime, isSo: true);
        hosts = starts();
        now = now.add(const Duration(minutes: 5));
        await ask(film);
        expect(measured, hasLength(2));
        // One of another server says nothing of it.
        await ask(_film('https://b.test/1.mp4'));
        expect(measured, hasLength(3));
        now = now.add(const Duration(days: 7));
        await ask(film);
        expect(measured, hasLength(4));
      });
    });
  });

  group('of what connections bring it is told', () {
    const lasts = Duration(seconds: 1000);

    /// The way for a film that needs 2,600 a second.
    SlowWay? way(double one, double? three) =>
        TrialResult(length: 2600000, one: one, three: three).wayFor(lasts);

    test('several at once where they add up, and one is too little', () {
      expect(
        way(1000, 3000),
        const SlowWay(inPieces: true, one: 1000, need: 2600),
      );
      expect(way(1000, 2200)?.inPieces, isTrue);
      expect(way(1000, 2100), isNull, reason: 'they share a line');
    });

    test('never in pieces where they bring no more than the film had: as on a '
        'phone on 29 December 2026, whose film lost most of its share of the '
        'line to them', () {
      const onThePhone = TrialResult(length: 2600000, one: 195, three: 439);
      expect(onThePhone.wayFor(lasts, had: 500), isNull);
      expect(onThePhone.wayFor(lasts)?.inPieces, isTrue);
      // Where a server slows each one, the film had as much as one of them.
      const slowed = TrialResult(length: 2600000, one: 1000, three: 3000);
      for (final had in [0, 900, 1100, 2000]) {
        expect(slowed.wayFor(lasts, had: had)?.inPieces, isTrue);
      }
      expect(slowed.wayFor(lasts, had: 2001), isNull);
      // What one connection is enough for has nothing to do with it.
      const good = TrialResult(length: 2600000, one: 3900);
      expect(good.wayFor(lasts, had: 3900)?.inPieces, isFalse);
    });

    test('never in pieces where a new connection is all that it needs', () {
      expect(
        way(3900, null),
        const SlowWay(inPieces: false, one: 3900, need: 2600),
      );
      // However well they would add up.
      expect(way(3900, 11700)?.inPieces, isFalse);
      expect(way(3800, 11400)?.inPieces, isTrue);
    });

    test('by their sum alone where nobody knows how long the film is', () {
      const found = TrialResult(length: 2600000, one: 9000, three: 27000);
      expect(
        found.wayFor(Duration.zero),
        const SlowWay(inPieces: true, one: 9000),
      );
    });
  });
}

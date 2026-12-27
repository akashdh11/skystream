// What is remembered of servers: for how long, how many, and that nobody can
// read which they are.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show ProxyReason;
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/data/proxy/several_reads.dart'
    show SlowWay;

import '../../app/support/test_preferences.dart' show testPreferences;

const _films = 'films.example:443';
const _other = 'other.example:443';
const _one = ServerHabit.oneAtATime, _ends = ServerHabit.wantsEnds;
const _way = SlowWay(inPieces: true, one: 400000, need: 2600000);

void main() {
  late DateTime now;
  setUp(() => now = DateTime(2026, 12, 27));

  Future<Preferences> kept([String? written]) =>
      testPreferences({PrefKeys.playerKnownServers.name: ?written});

  T at<T>(DateTime time, T Function() what) =>
      withClock(Clock.fixed(time), what);

  test('all that was seen of a server is there at the next start, and says '
      'nothing of another', () async {
    final preferences = await kept();
    at(now, () {
      KnownServers(preferences)
        ..keepWay(_films, _way)
        ..keepHabit(_films, _one, isSo: true)
        ..keepHabit(_films, _ends, isSo: true)
        ..keepProxied(_films, ProxyReason.tls);
      final again = KnownServers(preferences);
      expect(again.habits, {
        serverKeyOf(_films): {_one, _ends},
      });
      expect(again.wayOf(_films), _way);
      expect(again.has(_films, _one), isTrue);
      expect(again.proxiedFor(_films), ProxyReason.tls);
      expect(again.wayOf(_other), isNull);
      expect(again.has(_other, _one), isFalse);
      expect(again.proxiedFor(_other), isNull);
    });
  });

  test('a way without a need is there as it was, and one that says how long a '
      'request takes to get going', () async {
    final preferences = await kept();
    for (final way in const [
      SlowWay(inPieces: false, one: 5e6),
      SlowWay(inPieces: true, one: 1e6, start: Duration(milliseconds: 40)),
      SlowWay(inPieces: true, one: 1e6, need: 2e6, start: Duration.zero),
    ]) {
      at(now, () => KnownServers(preferences).keepWay(_films, way));
      expect(at(now, () => KnownServers(preferences).wayOf(_films)), way);
    }
  });

  test('it holds for a week, also while the app runs', () async {
    final preferences = await kept();
    final known = KnownServers(preferences);
    at(now, () => known.keepWay(_films, _way));
    final late = now.add(const Duration(days: 6, hours: 23));
    final over = now.add(const Duration(days: 7));
    for (final servers in [known, at(late, () => KnownServers(preferences))]) {
      expect(at(late, () => servers.wayOf(_films)), _way);
      expect(at(over, () => servers.wayOf(_films)), isNull);
    }
    expect(at(over, () => KnownServers(preferences).wayOf(_films)), isNull);
  });

  test('the same seen again changes nothing, and something new begins the week '
      'anew', () async {
    final preferences = await kept();
    final known = KnownServers(preferences);
    at(now, () => known.keepWay(_films, _way));
    final written = preferences.peek(PrefKeys.playerKnownServers);
    final later = now.add(const Duration(days: 5));
    at(later, () => known.keepWay(_films, _way));
    expect(preferences.peek(PrefKeys.playerKnownServers), written);
    at(later, () => known.keepHabit(_films, _one, isSo: true));
    final then = now.add(const Duration(days: 9));
    expect(at(then, () => known.has(_films, _one)), isTrue);
  });

  test('what turns out otherwise is forgotten, and the rest stays', () async {
    final preferences = await kept();
    at(now, () {
      final known = KnownServers(preferences)
        ..keepWay(_films, _way)
        ..keepHabit(_films, _one, isSo: true)
        ..keepWay(_films, null);
      expect(known.wayOf(_films), isNull);
      expect(known.has(_films, _one), isTrue);
      known.keepHabit(_films, _one, isSo: false);
    });
    expect(preferences.peek(PrefKeys.playerKnownServers), isNull);
  });

  test('a server refuses one kind of names at most: the new one takes the '
      "other's place, and the week begins anew", () async {
    final preferences = await kept();
    final known = KnownServers(preferences);
    const browsers = ServerHabit.refusesBrowsers;
    const others = ServerHabit.onlyBrowsers;
    at(now, () {
      known
        ..keepHabit(_films, _one, isSo: true)
        ..keepHabit(_films, browsers, isSo: true);
      expect(known.habitOfNames(_films), browsers);
      expect(known.habitOfNames(_other), isNull);
    });
    final later = now.add(const Duration(days: 5));
    at(later, () => known.keepHabit(_films, others, isSo: true));
    final then = now.add(const Duration(days: 9));
    final again = at(then, () => KnownServers(preferences));
    expect(at(then, () => again.habits), {
      serverKeyOf(_films): {_one, others},
    });
    expect(at(then, () => again.habitOfNames(_films)), others);
    at(then, () => again.keepHabit(_films, others, isSo: false));
    expect(at(then, () => again.habitOfNames(_films)), isNull);
    expect(at(then, () => again.has(_films, _one)), isTrue);
  });

  test('that a check has tried both names holds for a minute, and is never '
      'written down', () async {
    final preferences = await kept();
    final known = KnownServers(preferences);
    at(now, () => known.triedNames(_films));
    final soon = now.add(const Duration(seconds: 59));
    expect(at(soon, () => known.hasTriedNames(_films)), isTrue);
    expect(at(soon, () => known.hasTriedNames(_other)), isFalse);
    final later = now.add(const Duration(minutes: 1));
    expect(at(later, () => known.hasTriedNames(_films)), isFalse);
    expect(preferences.peek(PrefKeys.playerKnownServers), isNull);
  });

  test('all habits are there at once for a week, and one that a later version '
      'wrote is left out', () async {
    final known = KnownServers(
      await kept(
        jsonEncode({
          serverKeyOf(_films): {
            'seen': now.millisecondsSinceEpoch,
            'habits': ['wantsEnds', 'wantsMusic', 3],
          },
        }),
      ),
    );
    expect(at(now, () => known.habits), {
      serverKeyOf(_films): {_ends},
    });
    expect(at(now.add(const Duration(days: 7)), () => known.habits), isEmpty);
  });

  test('no name of a server is written down', () async {
    final preferences = await kept();
    at(
      now,
      () => KnownServers(preferences).keepHabit(_films, _one, isSo: true),
    );
    expect(
      preferences.peek(PrefKeys.playerKnownServers),
      matches(
        RegExp(
          r'^\{"[0-9a-f]{16}":\{"seen":\d+,"habits":\["oneAtATime"\]\}\}$',
        ),
      ),
    );
  });

  test('only what an engine cannot learn is kept of the reasons', () async {
    final preferences = await kept();
    at(now, () {
      for (final reason in ProxyReason.values) {
        KnownServers(preferences).keepProxied(reason.name, reason);
      }
      final again = KnownServers(preferences);
      expect(
        ProxyReason.values.where((it) => again.proxiedFor(it.name) != null),
        [ProxyReason.tls],
      );
    });
  });

  test('of 201, the one that was seen longest ago has gone', () async {
    final preferences = await kept();
    at(now, () {
      final known = KnownServers(preferences);
      for (var i = 0; i <= KnownServers.most; i++) {
        known.keepHabit('$i.example:443', _one, isSo: true);
      }
      final again = KnownServers(preferences);
      expect(again.has('0.example:443', _one), isFalse);
      expect(again.has('1.example:443', _one), isTrue);
      expect(again.has('200.example:443', _one), isTrue);
    });
  });

  test('what somebody else has written there is left out', () async {
    for (final written in [
      'no json',
      '[]',
      '{"a":1}',
      '{"a":{"seen":"today","habits":["oneAtATime"]}}',
      '{"a":{"seen":9e99,"habits":["oneAtATime"]}}',
      '{"a":{"seen":${1 << 62},"habits":["oneAtATime"]}}',
      jsonEncode({
        'a': {
          'seen': DateTime(2026, 12, 27).millisecondsSinceEpoch,
          'way': 'x',
          'proxy': 7,
          'habits': 'oneAtATime',
        },
      }),
    ]) {
      final known = KnownServers(await kept(written));
      expect(at(now, () => (known.has(_films, _one), known.wayOf(_films))), (
        false,
        null,
      ), reason: written);
    }
  });
}

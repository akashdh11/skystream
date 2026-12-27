// What is remembered of titles that turned out to be channels: for how long, how
// many, and that nobody can read which they are.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/known_channels.dart';

import '../../app/support/test_preferences.dart' show testPreferences;

const _title = 'https://channels.example/seven';
const _page = 'https://channels.example/seven/evening';

void main() {
  final now = DateTime(2026, 12, 28);

  T at<T>(DateTime time, T Function() what) =>
      withClock(Clock.fixed(time), what);

  test('a channel is known at the next start, under no name that anybody can '
      'read, and none of its title\'s others with it', () async {
    final preferences = await testPreferences();
    at(now, () {
      KnownChannels(preferences).keep(_title, _page);
      final again = KnownChannels(preferences);
      expect(again.has(_title, _page), isTrue);
      expect(again.has('Another', _page), isFalse);
      expect(again.has(_title, '$_page/other'), isFalse);
    });
    final written = preferences.peek(PrefKeys.playerKnownChannels)!;
    expect(written, isNot(contains('example')));
    expect(written, isNot(contains('seven')));
  });

  test('it is known for a month after it was live last', () async {
    final preferences = await testPreferences();
    final known = KnownChannels(preferences);
    at(now, () => known.keep(_title, _page));
    final later = now.add(KnownChannels.holds - const Duration(days: 1));
    at(later, () => known.keep(_title, _page));
    final last = later.add(KnownChannels.holds - const Duration(minutes: 1));
    final over = later.add(KnownChannels.holds);
    expect(at(last, () => known.has(_title, _page)), isTrue);
    expect(at(over, () => known.has(_title, _page)), isFalse);
    // And nothing is left of it from then on.
    expect(preferences.peek(PrefKeys.playerKnownChannels), isNull);
  });

  test('nothing is kept while the watch history is off, and all is gone when '
      'that is cleared', () async {
    final preferences = await testPreferences();
    final known = KnownChannels(preferences);
    await preferences.set(PrefKeys.watchHistoryEnabled, false);
    at(now, () => known.keep(_title, _page));
    expect(preferences.peek(PrefKeys.playerKnownChannels), isNull);
    await preferences.set(PrefKeys.watchHistoryEnabled, true);
    at(now, () => known.keep(_title, _page));
    expect(at(now, () => known.has(_title, _page)), isTrue);
    await preferences.set(PrefKeys.playerKnownChannels, null);
    expect(at(now, () => known.has(_title, _page)), isFalse);
  });

  test('a film after all is forgotten, and nothing is left of it', () async {
    final preferences = await testPreferences();
    at(now, () {
      KnownChannels(preferences)
        ..keep(_title, _page)
        ..forget(_title, _page);
      expect(KnownChannels(preferences).has(_title, _page), isFalse);
    });
    expect(preferences.peek(PrefKeys.playerKnownChannels), isNull);
  });

  test('it goes with its title, whatever the title has kept', () async {
    final preferences = await testPreferences();
    final known = KnownChannels(preferences);
    at(now, () {
      known
        ..titlesGone([_title])
        ..keep(_title, _title)
        ..keep(_title, _page)
        ..keep('Another', _page)
        ..titlesGone(['Nobody knows it', _title]);
      expect(known.has(_title, _title), isFalse);
      expect(known.has(_title, _page), isFalse);
      expect(known.has('Another', _page), isTrue);
      known.titlesGone(null);
    });
    expect(preferences.peek(PrefKeys.playerKnownChannels), isNull);
  });

  test('the one that was seen longest ago goes first', () async {
    final preferences = await testPreferences();
    at(now, () {
      final known = KnownChannels(preferences);
      for (var at = 0; at <= KnownChannels.most; at++) {
        known.keep(_title, '$at');
        // The first is seen again, so the second is the oldest.
        if (at == 1) known.keep(_title, '0');
      }
      expect(known.has(_title, '1'), isFalse);
      expect(known.has(_title, '0'), isTrue);
      expect(known.has(_title, '${KnownChannels.most}'), isTrue);
    });
  });

  for (final written in ['', 'no json', '[]', '{"a":"b"}']) {
    test('what nobody can read is nothing: "$written"', () async {
      final known = KnownChannels(
        await testPreferences({PrefKeys.playerKnownChannels.name: written}),
      );
      expect(at(now, () => known.has(_title, _page)), isFalse);
    });
  }
}

// The delays of the sound that are remembered: for which film, how many, and
// when they are written down.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/features/player/application/audio_delays.dart';

import '../../../app/support/test_preferences.dart' show testPreferences;

const _late = Duration(milliseconds: 300);
const _title = 'https://a.test/title?token=private';

StreamResult _link(String name, {String provider = 'Cloud'}) => StreamResult(
  url: 'https://a.test/$name',
  source: name,
  providerName: provider,
);
final _cloud = _link('Film 1080p');

void main() {
  Future<(AudioDelays, Preferences)> open([Object? written]) async {
    final preferences = await testPreferences({
      PrefKeys.playerAudioDelays.name: ?written,
    });
    return (AudioDelays(preferences), preferences);
  }

  test(
    'one is there again for the same title from the same provider in the same '
    'quality, whatever the link is called, and nowhere else',
    () async {
      final (delays, preferences) = await open();
      delays
        ..keep(_title, _link('S01E01 1080p 1.4 GB'), _late)
        ..close();
      final again = AudioDelays(preferences);
      expect(again.of(_title, _link('S01E02 1080p 900 MB')), _late);
      expect(again.of(_title, _link('S01E02 720p')), Duration.zero);
      expect(
        again.of(_title, _link('S01E01 1080p 1.4 GB', provider: 'Other')),
        Duration.zero,
      );
      expect(again.of('https://a.test/other', _cloud), Duration.zero);
    },
  );

  test('nothing of the address is written down', () async {
    final (delays, preferences) = await open();
    delays
      ..keep(_title, _cloud, -_late)
      ..close();
    expect(
      preferences.peek(PrefKeys.playerAudioDelays),
      matches(RegExp(r'^\{"[0-9a-f]{16}":-300\}$')),
    );
  });

  test('none takes it out', () async {
    final (delays, preferences) = await open();
    delays
      ..keep(_title, _cloud, _late)
      ..close()
      ..keep(_title, _cloud, Duration.zero)
      ..close();
    expect(preferences.peek(PrefKeys.playerAudioDelays), isNull);
  });

  test('of 201, the one that was set longest ago has gone', () async {
    final (delays, preferences) = await open();
    for (var i = 0; i < AudioDelays.most; i++) {
      delays.keep('title $i', _cloud, _late);
    }
    // The first is set anew, so the second is the oldest.
    delays
      ..keep('title 0', _cloud, _late * 2)
      ..keep('one more', _cloud, _late)
      ..close();
    final again = AudioDelays(preferences);
    expect(again.of('title 0', _cloud), _late * 2);
    expect(again.of('title 1', _cloud), Duration.zero);
    expect(again.of('title 2', _cloud), _late);
    expect(again.of('one more', _cloud), _late);
  });

  testWidgets('a key that stays down is written once, when it is let go', (
    tester,
  ) async {
    final (delays, preferences) = await open();
    String? written() => preferences.peek(PrefKeys.playerAudioDelays);
    for (var step = 1; step <= 5; step++) {
      delays.keep(_title, _cloud, _late * step);
      await tester.pump(const Duration(milliseconds: 300));
      expect(written(), isNull);
    }
    expect(delays.of(_title, _cloud), _late * 5, reason: 'read before that');
    await tester.pump(const Duration(seconds: 1));
    expect(written(), endsWith(':1500}'));
  });

  test('what nobody can read counts for nothing', () async {
    for (final text in ['', 'no json', '[1,2]', '{"a":"b"}']) {
      final (delays, _) = await open(text);
      expect(delays.of(_title, _cloud), Duration.zero, reason: text);
    }
  });
}

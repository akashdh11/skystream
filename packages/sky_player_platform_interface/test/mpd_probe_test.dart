import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

MpdSummary parsed(String fixture) =>
    MpdProbe.parse(File('test/fixtures/mpd/$fixture.mpd').readAsStringSync());

/// A manifest whose one track has these `default_KID`s.
String withKids(List<String> kids) =>
    '''
<dash:MPD xmlns:dash="urn:mpeg:dash:schema:mpd:2011" type="static">
  <dash:Period>
    <dash:AdaptationSet>
      ${[for (final kid in kids) '<dash:ContentProtection cenc:default_KID="$kid"/>'].join()}
    </dash:AdaptationSet>
  </dash:Period>
</dash:MPD>''';

void main() {
  test('a film: one period, and no keys', () {
    expect(
      parsed('static_single_period_template'),
      const MpdSummary(isLive: false, periodCount: 1, defaultKids: {}),
    );
  });

  test('a live stream with two periods', () {
    expect(
      parsed('dynamic_two_periods_timeline'),
      const MpdSummary(isLive: true, periodCount: 2, defaultKids: {}),
    );
  });

  test('the key IDs of every track', () {
    expect(parsed('segment_base_cenc_two_kids').defaultKids, {
      '10000000100010001000100000000001',
      '20000000200020002000200000000002',
    });
  });

  group('a key ID', () {
    const one = '1ABCDEF0-1000-1000-1000-100000000001';
    const two = '2abcdef0-2000-2000-2000-200000000002';
    const zeros = '00000000-0000-0000-0000-000000000000';
    const plainOne = '1abcdef0100010001000100000000001';
    const plainTwo = '2abcdef0200020002000200000000002';

    test('is lowercase and has no dashes, whatever the prefix', () {
      expect(MpdProbe.parse(withKids([one])).defaultKids, {plainOne});
    });

    test('may share its attribute with others', () {
      expect(MpdProbe.parse(withKids(['$one\n $two'])).defaultKids, {
        plainOne,
        plainTwo,
      });
    });

    test('counts once, however many tracks use it', () {
      expect(MpdProbe.parse(withKids([one, one.toLowerCase()])).defaultKids, {
        plainOne,
      });
    });

    test('of zeros names no key', () {
      expect(MpdProbe.parse(withKids([zeros, two])).defaultKids, {plainTwo});
      expect(MpdProbe.parse(withKids([zeros])).defaultKids, isEmpty);
    });
  });

  test('text that is not an MPD is refused', () {
    for (final text in [
      '',
      '#EXTM3U',
      '<html></html>',
      '<html><MPD type="dynamic"></MPD></html>',
      '<MPD type="static"><Period>',
      '<MPD type="static"><Period></MPD>',
    ]) {
      expect(() => MpdProbe.parse(text), throwsFormatException, reason: text);
    }
  });
}

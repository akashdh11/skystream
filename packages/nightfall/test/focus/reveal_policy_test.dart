import 'package:flutter/animation.dart' show Cubic;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

void main() {
  test('a reveal glides for 240 ms on Cubic(0.2, 0, 0, 1), and a run is moves under 150 ms apart', () {
    expect(kFocusRevealDuration, const Duration(milliseconds: 240));
    expect(
      kFocusRevealCurve,
      isA<Cubic>()
          .having((c) => c.a, 'a', 0.2)
          .having((c) => c.b, 'b', 0.0)
          .having((c) => c.c, 'c', 0.0)
          .having((c) => c.d, 'd', 1.0),
    );
    expect(kRepeatWindow, const Duration(milliseconds: 150));
  });

  test(
    'reveal policies are values: equal when they ask for the same reveal',
    () {
      final policies = <RevealPolicy>[
        const RevealPolicy.focusLine(0.30),
        const RevealPolicy.focusLine(0.5),
        const RevealPolicy.browseKeyline(48),
        const RevealPolicy.browseKeyline(0),
        const RevealPolicy.centreIfClipped(),
        const RevealPolicy.pageStart(),
        const RevealPolicy.centre(),
        const RevealPolicy.nearPageStart(27),
        const RevealPolicy.nearPageStart(48),
        const RevealPolicy.nearPageStart(27, stays: false),
      ];
      // Built at run time, so not the same objects as the constants.
      RevealPolicy line(double fraction) => RevealPolicy.focusLine(fraction);
      RevealPolicy keyline(double dp) => RevealPolicy.browseKeyline(dp);
      RevealPolicy near(double inset) => RevealPolicy.nearPageStart(inset);
      expect(line(0.3), policies[0]);
      expect(line(0.3).hashCode, policies[0].hashCode);
      expect(line(0.31), isNot(policies[0]));
      expect(keyline(48), policies[2]);
      expect(keyline(48).hashCode, policies[2].hashCode);
      expect(near(27), policies[7]);
      expect(near(27).hashCode, policies[7].hashCode);
      for (var i = 0; i < policies.length; i++) {
        for (var j = 0; j < policies.length; j++) {
          expect(policies[i] == policies[j], i == j, reason: '$i == $j');
        }
      }
    },
  );

  test('reveal policies name themselves as they are written', () {
    expect(
      '${const RevealPolicy.focusLine(0.3)}',
      'RevealPolicy.focusLine(0.3)',
    );
    expect(
      '${const RevealPolicy.browseKeyline(48)}',
      'RevealPolicy.browseKeyline(48.0)',
    );
    expect(
      '${const RevealPolicy.centreIfClipped()}',
      'RevealPolicy.centreIfClipped()',
    );
    expect('${const RevealPolicy.pageStart()}', 'RevealPolicy.pageStart()');
    expect(
      '${const RevealPolicy.nearPageStart(27)}',
      'RevealPolicy.nearPageStart(27.0)',
    );
    expect(
      '${const RevealPolicy.nearPageStart(27, stays: false)}',
      'RevealPolicy.nearPageStart(27.0, stays: false)',
    );
    expect('${const RevealPolicy.centre()}', 'RevealPolicy.centre()');
  });

  test(
    'a focus line is part of the viewport; no keyline or inset is negative',
    () {
      for (final fraction in [-0.1, 1.1, double.nan]) {
        expect(
          () => RevealPolicy.focusLine(fraction),
          throwsAssertionError,
          reason: '$fraction',
        );
      }
      for (final fraction in [0.0, 1.0]) {
        expect(RevealPolicy.focusLine(fraction), isA<RevealPolicy>());
      }
      for (final dp in [-1.0, double.nan]) {
        expect(
          () => RevealPolicy.browseKeyline(dp),
          throwsAssertionError,
          reason: '$dp',
        );
        expect(
          () => RevealPolicy.nearPageStart(dp),
          throwsAssertionError,
          reason: '$dp',
        );
      }
    },
  );
}

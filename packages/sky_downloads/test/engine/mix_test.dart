// A random mix of films, orders and faults, as `support/mix.dart` draws it.
//
// A seed gives the same orders each time, but not the same timing, so a race
// needs many plays. For those, in this package's folder:
//
//     MIX='1001 400 1' dart test test/engine/mix_test.dart
//
// plays 400 seeds from 1001 on, once each, in about a minute and a half. While
// the fault was in the code, that showed two writers for one journal once, and
// '1292 1 200' showed them 13 and 37 times.
@Timeout(Duration(minutes: 15))
library;

import 'dart:io';

import 'package:test/test.dart';

import '../support/mix.dart';

void main() {
  final [first, count, times] = [
    for (final number in (Platform.environment['MIX'] ?? '1001 36 1').split(
      ' ',
    ))
      int.parse(number),
  ];

  test('whatever is ordered and whatever fails, each film arrives whole and '
      'nothing else stays', () async {
    final all = [
      for (var i = 0; i < times; i++)
        for (var seed = first; seed < first + count; seed++) seed,
    ];
    final wrong = <String>[];
    var next = 0;
    Future<void> playSome() async {
      while (next < all.length) {
        final seed = all[next++];
        final log = <String>[];
        final what = await playMix(seed, log);
        if (what.isEmpty) continue;
        wrong.add('Seed $seed: ${what.join('; ')}');
        // The first two say how it came to that.
        if (wrong.length <= 2) printOnFailure('$seed\n${log.join('\n')}');
      }
    }

    await [for (var i = 0; i < 6; i++) playSome()].wait;
    expect(wrong, isEmpty);
  });
}

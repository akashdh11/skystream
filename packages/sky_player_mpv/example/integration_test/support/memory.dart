import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'trial.dart';

/// An app opens a player for each film, and its memory may not grow with them.
final memory = [
  Check('ten players one after the other leave no memory behind', minutes: 3, (
    it,
  ) async {
    final left = <int>[];
    for (var i = 0; i < 10; i++) {
      await _filmWithAPlayerOfItsOwn(it);
      left.add(_left('$i'));
    }
    final grown = left.sublist(7).reduce(min) - left.sublist(1, 4).reduce(min);
    expect(grown, lessThan(30), reason: '$left');
    return {'megabytes': left.last, 'grown': grown};
  }),
];

/// Plays the film's beginning with a new player, and waits until that is gone.
Future<void> _filmWithAPlayerOfItsOwn(Trial it) async {
  final one = Trial(it.newPlayer);
  try {
    await one.open('prog.mp4');
    await one.untilAt(0);
    await one.playsOn(3);
  } finally {
    await one.end();
  }
  await waitFor(3000);
}

/// How many megabytes the app has, and tells what they are made of.
///
/// Linux knows which are Dart's, and they don't count there: this is a debug
/// build, whose profiler alone fills 18 MB in these ten films.
int _left(String when) {
  final all = ProcessInfo.currentRss >> 20;
  final kinds = <String, int>{};
  if (Platform.isLinux) {
    var kind = '';
    for (final line in File('/proc/self/smaps').readAsLinesSync()) {
      final words = line.split(RegExp(' +'));
      if (RegExp(r'^[0-9a-f]+-[0-9a-f]+$').hasMatch(words.first)) {
        final from = int.parse(words.first.split('-').first, radix: 16);
        final name = words.skip(5).join(' ');
        kind = switch (name) {
          // glibc gives a thread's own heap an address that divides by 64 MB.
          '' => from % (64 << 20) == 0 ? 'arena' : 'anonymous',
          _ when name.startsWith('[anon:') => name,
          _ when name.startsWith('[') => name,
          _ when name.contains('libmpv') => 'libmpv',
          _ when name.startsWith('/dev/') || name.startsWith('/memfd') =>
            name.split(RegExp('[0-9 ]')).first,
          _ => 'files',
        };
      } else if (words.first == 'Rss:') {
        kinds[kind] = (kinds[kind] ?? 0) + int.parse(words[1]);
      }
    }
  }
  final most = kinds.entries.where((it) => it.value > 2048).toList()
    ..sort((a, b) => b.value - a.value);
  // The one who runs it collects these lines.
  // ignore: avoid_print
  print(
    'NP04 memory after $when: $all MB, '
    '${[for (final it in most) '${it.key} ${it.value >> 10}'].join(', ')}',
  );
  var dart = 0;
  for (final MapEntry(:key, :value) in kinds.entries) {
    if (key.startsWith('[anon:dart-')) dart += value;
  }
  return all - (dart >> 10);
}

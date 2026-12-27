import 'dart:convert';
import 'dart:io';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

const _mb = 1024 * 1024;

void main() {
  test("the engine's numbers are the plan's", () {
    const it = EngineLimits();
    // R3 and the brief on 5B-7
    expect(it.isolateStays, const Duration(seconds: 30));
    expect(it.deathsMost, 3);
    expect(it.surprisesMost, 3);
    // R5
    expect(it.syncEvery, const Duration(seconds: 5));
    expect(it.syncBytes, 16 * _mb);
    // R6
    expect(it.renameWithin, const Duration(seconds: 10));
    // R7
    expect(it.firstLookBytes, 1024);
    // As much as the app's own link test reads of a page.
    expect(it.pageLookBytes, 16 * 1024);
    expect(it.compareBytes, 64 * 1024);
    expect(it.compareFurther, [16 * _mb, 256 * _mb]);
    expect(it.clipShare, 0.5);
    expect(it.startsOverMost, 3);
    expect(it.goesBackMost, 10);
    // R8
    expect(it.pieceBytes, 8 * _mb);
    expect(it.severalFromBytes, 32 * _mb);
    expect(it.connectionsInAll, 16);
    expect(it.connectionsInAllOnWeakTv, 4);
    expect(it.stretchBytes, 256 * 1024);
    // Plan 5D, R8 and R9.
    expect(it.aheadBytes, 64 * _mb);
    expect(it.aheadBytesOnWeakTv, 16 * _mb);
    expect(it.partBytesMost, 64 * _mb);
    expect(it.damagedMost, 3);
    // R11
    expect(it.roomBytes, 4 * _mb);
    // R9
    expect(it.cutPause, const Duration(seconds: 1));
    expect(it.cutPauseMost, const Duration(minutes: 1));
    expect(it.cutFarBytes, 16 * _mb);
    expect(it.noNetworkAgain, const Duration(minutes: 2));
    expect(it.noInternetWaits, const [Duration(minutes: 2)]);
    expect(it.otherNetworkQuiet, const Duration(seconds: 5));
    // As agreed with the player: it says its word again every 30 seconds.
    expect(it.makesWayFor, const Duration(seconds: 90));
    expect(it.comesBackEvery, const Duration(seconds: 30));
    expect(it.noInternetMost, const Duration(days: 1));
    expect(
      [for (final wait in it.busyWaits) wait.inMinutes],
      [1, 2, 5, 10, 15],
    );
    expect(it.siteWaitMost, const Duration(hours: 1));
    expect(it.triesMost, 8);
    expect(it.connectWithin, const Duration(seconds: 30));
    expect(it.answerWithin, const Duration(seconds: 30));
    expect(it.quietMost, const Duration(seconds: 30));
    expect(it.slowWithin, const Duration(minutes: 5));
    expect(it.slowBytes, _mb);
    expect(it.writeWithin, const Duration(minutes: 1));
    // R10, R11 and the port's ticks
    expect(it.hopsMost, 10);
    expect(it.fat32MostBytes, 4294967295);
    expect(it.tickEvery, const Duration(milliseconds: 500));
    expect(it.speedOver, const Duration(seconds: 5));
    expect(it.timeLeftAfter, const Duration(seconds: 10));
  });

  test("without a screen, only the waits for a network are others (plan 5C, "
      'R4 and R7)', () {
    const it = EngineLimits.withoutScreen;
    expect(it.noNetworkAgain, Duration.zero);
    expect(
      [for (final wait in it.noInternetWaits) wait.inMinutes],
      [2, 5, 10, 15, 30],
    );
    expect(it.begunMost, 3);
    final others = {...it.toPlain()}
      ..remove('noNetworkAgain')
      ..remove('noInternetWaits');
    final plan = const EngineLimits().toPlain();
    expect(others, {for (final name in others.keys) name: plan[name]});
  });

  test('every number crosses to another isolate, and comes back', () {
    final plain = const EngineLimits().toPlain();
    // A number that was added to the class and forgotten here would be the
    // plan's again on the other side, whatever a test had asked for.
    final fields = RegExp(r'^  final [\w<>]+ (\w+);', multiLine: true)
        .allMatches(File('lib/src/limits.dart').readAsStringSync())
        .map((match) => match[1]);
    expect(plain.keys, unorderedEquals(fields));

    for (final name in plain.keys) {
      final other = switch (plain[name]) {
        final int count => count + 1,
        final double share => share / 2,
        final List<Object?> list => [...list, 7],
        _ => fail(name),
      };
      final sent = {...plain, name: other};
      final back = EngineLimits.fromPlain(jsonDecode(jsonEncode(sent)));
      expect(back.toPlain(), sent, reason: name);
      expect(back, isNot(const EngineLimits()), reason: name);
      expect(back, EngineLimits.fromPlain(sent), reason: name);
      expect(back.hashCode, EngineLimits.fromPlain(sent).hashCode);
    }
    expect(
      EngineLimits.fromPlain(const <String, Object?>{}),
      const EngineLimits(),
    );
  });

  test('what is no number is not read', () {
    for (final wrong in <Object?>[
      null,
      7,
      {'syncBytes': 'many'},
      {'syncBytes': -1},
      {
        'busyWaits': [60, null],
      },
    ]) {
      expect(
        () => EngineLimits.fromPlain(wrong),
        throwsA(isA<NotReadable>()),
        reason: '$wrong',
      );
    }
  });
}

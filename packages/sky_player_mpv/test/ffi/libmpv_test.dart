import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/libmpv.dart';
import 'package:sky_player_mpv/src/ffi/node_codec.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

import 'real_mpv.dart';

void main() {
  test('a library that is not libmpv is refused at once', () {
    // The running program: a library without mpv's functions.
    expect(() => LibMpv(DynamicLibrary.process()), throwsArgumentError);
  });

  group('a real libmpv', skip: skipWithoutLibmpv, () {
    late LibMpv mpv;
    late Pointer<MpvHandle> handle;
    setUp(() {
      mpv = LibMpv.open(realLibmpv);
      handle = mpv.create();
      expect(mpv.initialize(handle), MpvError.success);
    });
    tearDown(() => mpv.terminateDestroy(handle));

    test('refuses a request below zero', () {
      using((arena) {
        final name = 'pause'.toNativeUtf8(allocator: arena);
        final value = encodeNode(true, arena).cast<Void>();
        expect(
          mpv.commandNodeAsync(handle, 1, encodeNode([null], arena)),
          MpvError.invalidParameter,
        );
        // mpv has no format with this number.
        expect(
          mpv.setPropertyAsync(handle, 2, name, 99, value),
          MpvError.propertyFormat,
        );
        expect(
          mpv.getPropertyAsync(handle, 3, name, 99),
          MpvError.propertyFormat,
        );
        expect(
          mpv.observeProperty(handle, 4, name, 99),
          MpvError.propertyFormat,
        );
      });
    });

    test('takes back what is observed', () {
      using((arena) {
        final name = 'pause'.toNativeUtf8(allocator: arena);
        for (final id in [-1, -1, 6]) {
          mpv.observeProperty(handle, id, name, MpvFormat.node);
        }
        expect(mpv.unobserveProperty(handle, -1), 2);
        expect(mpv.unobserveProperty(handle, -1), 0);
      });
    });

    test('waits as long as it is told to while nothing happens', () {
      while (mpv.waitEvent(handle, 0.25).ref.eventId != MpvEventId.none) {}
      final clock = Stopwatch()..start();
      expect(mpv.waitEvent(handle, 0.25).ref.eventId, MpvEventId.none);
      expect(clock.elapsedMilliseconds, inInclusiveRange(240, 5000));
    });
  });
}

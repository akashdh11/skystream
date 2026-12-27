// The app is plain Flutter, but this reaches for a libmpv of its own.
// ignore_for_file: implementation_imports
import 'dart:io';

import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/ffi_mpv_client.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// The path of the libmpv to test with. Empty if there is none.
final _libmpv = Platform.environment['SKY_MPV_LIBRARY'] ?? '';

/// Why the tests that need a real libmpv are skipped, or false.
final Object skipWithoutLibmpv = _libmpv.isEmpty
    ? 'Set SKY_MPV_LIBRARY to the path of a libmpv, 0.42 or newer.'
    : false;

/// A player on a real mpv that shows and plays nothing.
PlayerEngine newRealPlayer(void Function(MpvClient mpv) onMpv) =>
    MpvPlayerEngine(
      MpvEngineConfig(
        clientFactory: (options) async {
          final plan = planLibmpv(
            const MpvEngineConfig(),
            MpvHostInfo.current(),
          );
          final mpv = await FfiMpvClient.start(
            MpvLibraryPlan(
              // No other one, or a wrong path would go unnoticed.
              candidates: [_libmpv],
              platformOptions: plan.platformOptions,
              lcNumeric: plan.lcNumeric,
              missingText: plan.missingText,
              tooOldText: plan.tooOldText,
            ),
            options: {...options, 'vo': 'null', 'ao': 'null'},
            logLevel: 'warn',
          );
          onMpv(mpv);
          return mpv;
        },
      ),
    );

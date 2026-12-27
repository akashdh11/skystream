/// How much room a drive has for a film (plan 5B, R11).
library;

import 'dart:io' show Platform;
import 'dart:isolate' show Isolate;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show DriveRoom, roomOnLinux, roomOnWindows, unknownRoom;

part 'free_space.g.dart';

/// What only the system itself can say of the device's drives, from the runners
/// of Android, iOS and macOS:
///
/// - `room`, with the path of a folder that is there: a map with `free`, the
///   bytes this app may still write there, and `largestFile`, how large one file
///   may be; either is missing when the system doesn't say it.
/// - `ownFolder`, on Android alone: the current user's shared storage, which is
///   `/storage/emulated/0` for the first user of a device and not for the
///   others.
/// - `hasFolderWindow`, on Android alone: whether the system has a window for
///   choosing a folder.
const MethodChannel storageChannel = MethodChannel('skystream/storage');

/// What stays free on a drive beside every film: the app and the system need to
/// write something too.
const int kRoomToSpare = 200 * 1024 * 1024;

/// Asks how much room a drive has.
class FreeSpace {
  FreeSpace({
    String? system,
    this.limit = const Duration(seconds: 3),
    @visibleForTesting this._onWindows = _askWindows,
    @visibleForTesting this._onLinux = roomOnLinux,
  }) : _system = system ?? Platform.operatingSystem;

  final String _system;

  /// How long the answer is waited for: a drive that is gone can hold it up for
  /// minutes.
  final Duration limit;

  final Future<DriveRoom> Function(String folder) _onWindows;
  final Future<DriveRoom> Function(String folder) _onLinux;

  /// The room on the drive of [folder], which has to be there. Whatever isn't
  /// said within [limit] is unknown, and this never throws: nobody is kept from
  /// a download because the system has no answer.
  Future<DriveRoom> at(String folder) async {
    try {
      return await switch (_system) {
        'windows' => _onWindows(folder),
        'linux' => _onLinux(folder),
        _ => _askRunner(folder),
      }.timeout(limit);
    } on Object {
      return unknownRoom;
    }
  }

  static Future<DriveRoom> _askRunner(String folder) async {
    final answer = await storageChannel.invokeMapMethod<String, Object?>(
      'room',
      folder,
    );
    int? count(String name) => switch (answer?[name]) {
      final int count when count >= 0 => count,
      _ => null,
    };
    return (free: count('free'), largestFile: count('largestFile'));
  }

  static Future<DriveRoom> _askWindows(String folder) =>
      Isolate.run(() => roomOnWindows(folder));
}

/// Whether a film of [size] bytes has room on a drive with [room], beside
/// [promised], what the others that go on by themselves still need there. What
/// nobody knows is no reason against it.
bool hasRoomFor(int size, {required DriveRoom room, int promised = 0}) =>
    switch (room.free) {
      final free? => size + promised + kRoomToSpare <= free,
      null => true,
    };

/// Whether a drive with [room] can hold one file of [size] bytes.
bool canHold(int size, {required DriveRoom room}) => switch (room.largestFile) {
  final largest? => size <= largest,
  null => true,
};

@Riverpod(keepAlive: true)
FreeSpace freeSpace(Ref ref) => FreeSpace();

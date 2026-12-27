// What this app costs the device in memory.
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';

final _system = DynamicLibrary.process();
final _malloc = _system
    .lookupFunction<
      Pointer<Uint8> Function(Size),
      Pointer<Uint8> Function(int)
    >('malloc');
final _free = _system
    .lookupFunction<
      Void Function(Pointer<Uint8>),
      void Function(Pointer<Uint8>)
    >('free');

/// The app's memory in MB. The resident size is no measure, for a system that is
/// short of memory takes pages away and brings them back as it likes.
final class Memory {
  Memory._(this.footprint, this.held, this.beside);

  /// What the system holds against the app.
  final int footprint;

  /// What is in use. Malloc keeps what is freed, and macOS leaves that with an
  /// app until somebody needs it, so there the footprint rises though nothing is
  /// lost.
  final int held;

  /// What is [held] beside pictures. macOS takes those of a window away and
  /// brings them back as it likes, 16 MB at a time.
  final int beside;

  /// The middle of five looks, since for a moment after a large block has gone
  /// the system still counts it.
  static Future<Memory> now() async {
    final looks = <({int footprint, int held, int pictures})>[];
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      looks.add((await const SkyPlayerDarwinDiagnostics().memory())!);
    }
    return Memory._(
      middle(looks.map((it) => it.footprint)) >> 20,
      middle(looks.map((it) => it.held)) >> 20,
      middle(looks.map((it) => it.held - it.pictures)) >> 20,
    );
  }

  @override
  String toString() => '$held/$footprint';
}

int middle(Iterable<int> all) => (all.toList()..sort())[all.length ~/ 2];

/// Takes [bytes] past every engine, from malloc or [mapped] by the system
/// itself, and writes to each page: only then a page counts.
Pointer<Uint8> take(int bytes, {bool mapped = false}) {
  const readAndWrite = 3, ownAndEmpty = 0x1002, pageSize = 4096;
  final memory = mapped
      ? _map(nullptr, bytes, readAndWrite, ownAndEmpty, -1, 0)
      : _malloc(bytes);
  for (var i = 0; i < bytes; i += pageSize) {
    memory[i] = 1;
  }
  return memory;
}

void giveBack(Pointer<Uint8> memory, int bytes, {bool mapped = false}) =>
    mapped ? _unmap(memory, bytes) : _free(memory);

final _map = _system
    .lookupFunction<
      Pointer<Uint8> Function(Pointer<Void>, Size, Int, Int, Int, Int64),
      Pointer<Uint8> Function(Pointer<Void>, int, int, int, int, int)
    >('mmap');
final _unmap = _system
    .lookupFunction<
      Int Function(Pointer<Uint8>, Size),
      int Function(Pointer<Uint8>, int)
    >('munmap');

/// What the engines hold, counted from outside of them. A small loss shows here
/// and in no reading in MB.
final class Holdings {
  Holdings._(this._counts, this._files, this.sockets);

  /// How many of each: a class's objects, mpv's threads.
  final Map<String, int> _counts;

  /// AetherEngine's. An app that was ended leaves its own behind, and the next
  /// ones find them for an hour.
  final Set<String> _files;

  /// The app's own, such as `50000>443`, or `50000>0` for one that listens.
  final List<String> sockets;

  static Future<Holdings> now() async {
    final it = (await const SkyPlayerDarwinDiagnostics().remains())!;
    final files = {
      for (final folder in Directory.systemTemp.listSync())
        if (folder is Directory && folder.path.contains('/aether-'))
          for (final file in folder.listSync(recursive: true).whereType<File>())
            file.path,
    };
    return Holdings._(
      {
        ...it.objects,
        for (final name in _threads)
          name: it.threads.where((it) => it == name).length,
      },
      files,
      it.sockets,
    );
  }

  static const _threads = ['demux', 'vo'];
  static const _session = 'SkyPlayerCore.PlayerSession';
  static const _aether = 'AetherEngine';

  /// What a film needs on each route: there while it plays, and gone behind it.
  static const _film = {
    'aether.loopback': [
      _session,
      '$_aether.NativeAVPlayerHost',
      '$_aether.HLSVideoEngine',
      '$_aether.Demuxer',
      '$_aether.AVIOReader',
      '$_aether.HLSLocalServer',
      '$_aether.SegmentCache',
    ],
    'aether.software': [
      _session,
      '$_aether.SoftwarePlaybackHost',
      '$_aether.Demuxer',
      '$_aether.AVIOReader',
    ],
    'aether.bypass': [_session, '$_aether.NativeAVPlayerHost'],
    'mpv': [_session, ..._threads],
  };

  void expectFilm(String route, Holdings before) {
    for (final it in _film[route]!) {
      expect(_counts[it] ?? 0, isPositive, reason: 'nobody finds a $it');
    }
    if (route == 'aether.loopback') {
      expect(_files.difference(before._files), isNotEmpty);
    }
  }

  /// What is left of films on any route, and the files and servers that weren't
  /// there [before].
  Map<String, int> ofFilms(Holdings before) => {
    for (final it in {for (final all in _film.values) ...all})
      if (_counts[it] case final count? when count > 0) it: count,
    if (_files.difference(before._files).length case final more when more > 0)
      'files': more,
    if (_servers - before._servers case final more when more > 0)
      'servers': more,
  };

  int get _servers => sockets.where((it) => it.endsWith('>0')).length;

  int get ofPlayers => _counts['SkyPlayerCore.DarwinPlayer'] ?? 0;

  /// What there is more of than in [other].
  Map<String, int> moreThan(Holdings other) => {
    for (final MapEntry(:key, :value) in _counts.entries)
      if (value > (other._counts[key] ?? 0)) key: value,
    if (sockets.length > other.sockets.length) 'sockets': sockets.length,
  };
}

import 'dart:async';
import 'dart:ffi';
import 'dart:io' show pid;
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:skystream/app/discord/discord_line.dart';

/// Windows' own calls for a named pipe. None of them waits.
abstract interface class PipeCalls {
  /// The pipe [path], or null when nobody listens there, or somebody who isn't
  /// signed in here: each person on a computer can open a pipe of any name.
  int? open(String path);

  /// How many bytes there are to read, or null when the other end has gone.
  int? waiting(int pipe);

  /// At most [count] of them, or null when it can't be read.
  Uint8List? read(int pipe, int count);

  /// How many of [bytes] the pipe took, or null when it can't be written to.
  int? write(int pipe, Uint8List bytes);

  void close(int pipe);
}

/// Discord's pipe on Windows.
///
/// Dart has sockets and no pipes, and its files wait for an answer: a pipe that is
/// being read takes nothing meanwhile. So this looks ten times a second whether
/// something has come, for as long as a film is shown there.
final class WindowsPipe implements DiscordPipe {
  WindowsPipe._(this._calls, this._pipe) {
    _turns = Timer.periodic(turn, (_) => _look());
  }

  static WindowsPipe? open(String path, {@visibleForTesting PipeCalls? calls}) {
    final used = calls ?? _Kernel();
    final pipe = used.open(path);
    return pipe == null ? null : WindowsPipe._(used, pipe);
  }

  static const Duration turn = Duration(milliseconds: 100);

  final PipeCalls _calls;
  final int _pipe;
  late final Timer _turns;
  final _said = StreamController<List<int>>();
  bool _isClosed = false;

  /// What the pipe hadn't room for yet.
  var _unsent = Uint8List(0);

  @override
  Stream<List<int>> get said => _said.stream;

  @override
  void send(Uint8List frame) {
    if (_isClosed) return;
    _unsent = _unsent.isEmpty
        ? frame
        : Uint8List.fromList([..._unsent, ...frame]);
    _push();
  }

  void _push() {
    if (_unsent.isEmpty) return;
    final taken = _calls.write(_pipe, _unsent);
    if (taken == null) return close();
    _unsent = Uint8List.sublistView(_unsent, taken);
  }

  void _look() {
    _push();
    if (_isClosed) return;
    final count = _calls.waiting(_pipe);
    if (count == 0) return;
    // What is left comes with the next look.
    final bytes = count == null
        ? null
        : _calls.read(_pipe, min(count, DiscordLine.longestFrame));
    if (bytes == null || bytes.isEmpty) return close();
    _said.add(bytes);
  }

  /// What the pipe had no room for goes with it: Discord takes the film away when its
  /// line ends.
  @override
  void close() {
    if (_isClosed) return;
    _isClosed = true;
    _turns.cancel();
    _calls.close(_pipe);
    unawaited(_said.close());
  }
}

final class _Kernel implements PipeCalls {
  _Kernel() : _library = DynamicLibrary.open('kernel32.dll');

  final DynamicLibrary _library;

  late final _create = _library
      .lookupFunction<
        IntPtr Function(
          Pointer<Utf16>,
          Uint32,
          Uint32,
          Pointer<Void>,
          Uint32,
          Uint32,
          IntPtr,
        ),
        int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');
  late final _setState = _library
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint32>, Pointer<Void>, Pointer<Void>),
        int Function(int, Pointer<Uint32>, Pointer<Void>, Pointer<Void>)
      >('SetNamedPipeHandleState');
  late final _peek = _library
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Void>,
          Uint32,
          Pointer<Void>,
          Pointer<Uint32>,
          Pointer<Void>,
        ),
        int Function(
          int,
          Pointer<Void>,
          int,
          Pointer<Void>,
          Pointer<Uint32>,
          Pointer<Void>,
        )
      >('PeekNamedPipe');
  late final _read = _library
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Void>,
        ),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('ReadFile');
  late final _write = _library
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Void>,
        ),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('WriteFile');
  late final _close = _library
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

  late final _serverSession = _library
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('GetNamedPipeServerSessionId');
  late final _sessionOf = _library
      .lookupFunction<
        Int32 Function(Uint32, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('ProcessIdToSessionId');

  /// Whether the program that opened [pipe] runs in this person's own session.
  bool _isOfThisSession(int pipe, Arena arena) {
    final its = arena<Uint32>();
    final ours = arena<Uint32>();
    return _serverSession(pipe, its) != 0 &&
        _sessionOf(pid, ours) != 0 &&
        its.value == ours.value;
  }

  @override
  int? open(String path) => using((arena) {
    const readAndWrite = 0xC0000000;
    const existing = 3;
    // Whoever listens there can't act in this person's name
    // (SECURITY_SQOS_PRESENT with SECURITY_ANONYMOUS, which is 0).
    const nobodysName = 0x00100000;
    final pipe = _create(
      path.toNativeUtf16(allocator: arena),
      readAndWrite,
      0,
      nullptr,
      existing,
      nobodysName,
      0,
    );
    if (pipe == 0 || pipe == -1) return null;
    // A full pipe takes what it has room for, and says how much (PIPE_NOWAIT).
    final withoutWaiting = arena<Uint32>()..value = 1;
    if (!_isOfThisSession(pipe, arena) ||
        _setState(pipe, withoutWaiting, nullptr, nullptr) == 0) {
      _close(pipe);
      return null;
    }
    return pipe;
  });

  @override
  int? waiting(int pipe) => using((arena) {
    final count = arena<Uint32>();
    return _peek(pipe, nullptr, 0, nullptr, count, nullptr) == 0
        ? null
        : count.value;
  });

  @override
  Uint8List? read(int pipe, int count) => using((arena) {
    final bytes = arena<Uint8>(count);
    final got = arena<Uint32>();
    return _read(pipe, bytes, count, got, nullptr) == 0
        ? null
        : Uint8List.fromList(bytes.asTypedList(got.value));
  });

  @override
  int? write(int pipe, Uint8List bytes) => using((arena) {
    final native = arena<Uint8>(bytes.length)
      ..asTypedList(bytes.length).setAll(0, bytes);
    final taken = arena<Uint32>();
    return _write(pipe, native, bytes.length, taken, nullptr) == 0
        ? null
        : taken.value;
  });

  @override
  void close(int pipe) => _close(pipe);
}

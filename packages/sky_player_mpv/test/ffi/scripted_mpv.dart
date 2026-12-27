import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/libmpv.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';
import 'package:sky_player_mpv/src/ffi/node_codec.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

/// A libmpv in Dart. It plays nothing: it writes down what is called, and tells
/// what a test has put into its script.
final class ScriptedMpv extends Fake implements LibMpv {
  final _arena = Arena();

  /// The handle of the one mpv there is.
  static const handle = 0x5ca1e;

  /// Every call but [waitEvent], in order, in a few words.
  final List<String> calls = [];

  /// How long each [waitEvent] was ready to wait.
  final List<double> waits = [];

  int version = oldestMpvApi;

  /// Whether [create] gives an mpv.
  bool canBeMade = true;

  /// What the calls give back that mpv refuses, by the first word of what
  /// [calls] says of them. The last code stays.
  final Map<String, List<int>> codes = {};

  /// What [waitEvent] gives, one after the other. At its end mpv quits.
  final List<Pointer<MpvEventStruct>> _script = [];

  void free() => _arena.releaseAll();

  /// Has mpv tell nothing at one wait.
  void nothing() => _tell(MpvEventId.none);

  void event(int id) => _tell(id);

  /// Has mpv tell that a film is over.
  void filmOver() => _tell(MpvEventId.endFile, data: _arena<MpvEventEndFile>());

  void change(String name, Object? value, {int observer = 0}) => _tell(
    MpvEventId.propertyChange,
    request: observer,
    data: _property(name, value),
  );

  void answer(int id) => _tell(MpvEventId.setPropertyReply, request: id);

  void readAnswer(int id, String name, Object? value) => _tell(
    MpvEventId.getPropertyReply,
    request: id,
    data: _property(name, value),
  );

  /// A property with a value that can't be read.
  void unreadable(int kind, String name, {int request = 0}) {
    final bytes = _arena<MpvByteArray>()..ref.size = -1;
    _tell(
      kind,
      request: request,
      data: _property(name, null)
        ..ref.data =
            (_arena<MpvNode>()
                  ..ref.format = MpvFormat.byteArray
                  ..ref.u.bytes = bytes)
                .cast(),
    );
  }

  void _tell(int id, {int request = 0, Pointer<NativeType>? data}) =>
      _script.add(
        _arena<MpvEventStruct>()
          ..ref.eventId = id
          ..ref.replyUserdata = request
          ..ref.data = (data ?? nullptr).cast(),
      );

  Pointer<MpvEventProperty> _property(String name, Object? value) =>
      _arena<MpvEventProperty>()
        ..ref.name = name.toNativeUtf8(allocator: _arena)
        ..ref.format = MpvFormat.node
        ..ref.data = encodeNode(value, _arena).cast();

  int _call(String what) {
    calls.add(what);
    final codes = this.codes[what.split(' ').first] ?? const [0];
    return codes.length > 1 ? codes.removeAt(0) : codes.single;
  }

  @override
  get clientApiVersion =>
      () => version;

  @override
  get clientName =>
      (mpv) => 'main'.toNativeUtf8(allocator: _arena);

  @override
  get create => () {
    _call('create');
    return canBeMade ? Pointer.fromAddress(handle) : nullptr;
  };

  @override
  get initialize =>
      (mpv) => _call('initialize');

  @override
  get terminateDestroy =>
      (mpv) => _call('free');

  @override
  get setOptionString =>
      (mpv, name, value) =>
          _call('option ${name.toDartString()}=${value.toDartString()}');

  @override
  get requestLogMessages =>
      (mpv, level) => _call('log ${level.toDartString()}');

  @override
  get commandNodeAsync =>
      (mpv, id, command) => _call('command $id ${decodeNode(command.ref)}');

  @override
  get setPropertyAsync =>
      (mpv, id, name, format, value) => _call('set $id ${name.toDartString()}');

  @override
  get getPropertyAsync =>
      (mpv, id, name, format) => _call('get $id ${name.toDartString()}');

  @override
  get observeProperty =>
      (mpv, id, name, format) => _call('observe $id ${name.toDartString()}');

  @override
  get unobserveProperty =>
      (mpv, id) => _call('unobserve $id');

  @override
  get waitEvent => (mpv, seconds) {
    waits.add(seconds);
    if (_script.isEmpty) event(MpvEventId.shutdown);
    return _script.removeAt(0);
  };
}

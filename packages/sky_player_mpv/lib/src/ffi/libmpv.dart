import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'structs.dart';

/// The functions of libmpv that the engine calls, as `client.h` has them.
///
/// Only the four requests ([commandNodeAsync], [setPropertyAsync],
/// [getPropertyAsync] and [observeProperty]) are for the isolate that draws the
/// app: they leave something for mpv to do and return. The others may wait for
/// mpv.
///
/// An int below zero is one of `MpvError`.
///
/// Not final, since the tests have one in Dart.
interface class LibMpv {
  /// The library with this [path], or one the system finds by its name. Throws
  /// an [ArgumentError] if it can't be loaded, or is not libmpv.
  LibMpv.open(String path) : this(DynamicLibrary.open(path));

  /// Throws an [ArgumentError] if [library] is not libmpv.
  LibMpv(DynamicLibrary library)
    : clientApiVersion = library
          .lookupFunction<UnsignedLong Function(), int Function()>(
            'mpv_client_api_version',
          ),
      clientName = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<MpvHandle>),
            Pointer<Utf8> Function(Pointer<MpvHandle>)
          >('mpv_client_name'),
      create = library
          .lookupFunction<
            Pointer<MpvHandle> Function(),
            Pointer<MpvHandle> Function()
          >('mpv_create'),
      initialize = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>),
            int Function(Pointer<MpvHandle>)
          >('mpv_initialize'),
      terminateDestroy = library
          .lookupFunction<
            Void Function(Pointer<MpvHandle>),
            void Function(Pointer<MpvHandle>)
          >('mpv_terminate_destroy'),
      setOptionString = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Pointer<Utf8>, Pointer<Utf8>),
            int Function(Pointer<MpvHandle>, Pointer<Utf8>, Pointer<Utf8>)
          >('mpv_set_option_string'),
      commandNodeAsync = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Uint64, Pointer<MpvNode>),
            int Function(Pointer<MpvHandle>, int, Pointer<MpvNode>)
          >('mpv_command_node_async'),
      setPropertyAsync = library
          .lookupFunction<
            Int32 Function(
              Pointer<MpvHandle>,
              Uint64,
              Pointer<Utf8>,
              Int32,
              Pointer<Void>,
            ),
            int Function(
              Pointer<MpvHandle>,
              int,
              Pointer<Utf8>,
              int,
              Pointer<Void>,
            )
          >('mpv_set_property_async'),
      getPropertyAsync = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Uint64, Pointer<Utf8>, Int32),
            int Function(Pointer<MpvHandle>, int, Pointer<Utf8>, int)
          >('mpv_get_property_async'),
      observeProperty = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Uint64, Pointer<Utf8>, Int32),
            int Function(Pointer<MpvHandle>, int, Pointer<Utf8>, int)
          >('mpv_observe_property'),
      unobserveProperty = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Uint64),
            int Function(Pointer<MpvHandle>, int)
          >('mpv_unobserve_property'),
      requestLogMessages = library
          .lookupFunction<
            Int32 Function(Pointer<MpvHandle>, Pointer<Utf8>),
            int Function(Pointer<MpvHandle>, Pointer<Utf8>)
          >('mpv_request_log_messages'),
      waitEvent = library
          .lookupFunction<
            Pointer<MpvEventStruct> Function(Pointer<MpvHandle>, Double),
            Pointer<MpvEventStruct> Function(Pointer<MpvHandle>, double)
          >('mpv_wait_event');

  // None is a leaf call: while one runs, no isolate of the app can collect its
  // garbage, and `waitEvent` runs for as long as nothing happens.

  /// The version of the client API: `major << 16 | minor`.
  final int Function() clientApiVersion;

  /// mpv's name for this client.
  final Pointer<Utf8> Function(Pointer<MpvHandle> mpv) clientName;

  /// Makes an mpv, which doesn't run yet. Null if `LC_NUMERIC` isn't "C".
  final Pointer<MpvHandle> Function() create;

  /// Starts it. Some options can only be set before that. Never call it twice:
  /// mpv then ends the whole process (player/main.c:347), though client.h
  /// promises an error.
  final int Function(Pointer<MpvHandle> mpv) initialize;

  /// Ends it and waits until it has gone. Nobody may use the handle after that.
  final void Function(Pointer<MpvHandle> mpv) terminateDestroy;

  final int Function(
    Pointer<MpvHandle> mpv,
    Pointer<Utf8> name,
    Pointer<Utf8> value,
  )
  setOptionString;

  /// Runs a command: an array of its name and its arguments, or what
  /// `encodeNamedCommand` makes. The answer is an event with the same `id`.
  final int Function(Pointer<MpvHandle> mpv, int id, Pointer<MpvNode> command)
  commandNodeAsync;

  /// Sets a property. `value` points to a value in `format`, one of [MpvFormat].
  /// The answer is an event with the same `id`.
  final int Function(
    Pointer<MpvHandle> mpv,
    int id,
    Pointer<Utf8> name,
    int format,
    Pointer<Void> value,
  )
  setPropertyAsync;

  /// Reads a property. The answer is an event with the same `id`.
  final int Function(
    Pointer<MpvHandle> mpv,
    int id,
    Pointer<Utf8> name,
    int format,
  )
  getPropertyAsync;

  /// Has mpv tell a property's value, now and after each change.
  final int Function(
    Pointer<MpvHandle> mpv,
    int id,
    Pointer<Utf8> name,
    int format,
  )
  observeProperty;

  /// Takes back every [observeProperty] with this `id`.
  final int Function(Pointer<MpvHandle> mpv, int id) unobserveProperty;

  /// Has mpv send the lines of its log from `level` up.
  final int Function(Pointer<MpvHandle> mpv, Pointer<Utf8> level)
  requestLogMessages;

  /// Waits up to `seconds` for the next event. If none comes, its id is
  /// [MpvEventId.none]. mpv takes an event back at the next call. Only one
  /// thread may wait.
  final Pointer<MpvEventStruct> Function(Pointer<MpvHandle> mpv, double seconds)
  waitEvent;
}

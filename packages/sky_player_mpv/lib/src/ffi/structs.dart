import 'dart:ffi';

import 'package:ffi/ffi.dart';

// The C types of mpv's client.h (mpv 0.42, client API 2.6), as far as the engine
// uses them.

/// The kinds of value (`enum mpv_format`).
abstract final class MpvFormat {
  /// No value.
  static const none = 0;

  static const string = 1;

  /// A bool.
  static const flag = 3;

  static const int64 = 4;

  /// C's `double`.
  static const float64 = 5;

  /// Any of the others: an [MpvNode], which says which.
  static const node = 6;

  static const nodeArray = 7;
  static const nodeMap = 8;
  static const byteArray = 9;
}

/// The kinds of event (`enum mpv_event_id`).
abstract final class MpvEventId {
  /// Not an event: mpv has nothing to tell now.
  static const none = 0;

  static const shutdown = 1;
  static const logMessage = 2;
  static const getPropertyReply = 3;
  static const setPropertyReply = 4;
  static const commandReply = 5;
  static const startFile = 6;
  static const endFile = 7;
  static const fileLoaded = 8;
  static const clientMessage = 16;

  /// The picture or the sound comes in another form now.
  static const videoReconfig = 17;
  static const audioReconfig = 18;

  static const seek = 20;
  static const playbackRestart = 21;
  static const propertyChange = 22;
  static const queueOverflow = 24;
}

/// `mpv_handle`: a running mpv. Only libmpv looks inside.
final class MpvHandle extends Opaque {}

/// `mpv_node`: one value of any kind.
final class MpvNode extends Struct {
  external MpvNodeValue u;

  /// One of [MpvFormat]. It says which field of [u] holds the value.
  @Int32()
  external int format;
}

/// The union in an [MpvNode].
final class MpvNodeValue extends Union {
  external Pointer<Utf8> string;

  @Int32()
  external int flag;

  @Int64()
  external int int64;

  @Double()
  external double float64;

  /// For an array and for a map.
  external Pointer<MpvNodeList> list;

  external Pointer<MpvByteArray> bytes;
}

/// `mpv_node_list`: what is in an array or a map.
final class MpvNodeList extends Struct {
  @Int32()
  external int num;

  external Pointer<MpvNode> values;

  /// The key of each value. An array has none.
  external Pointer<Pointer<Utf8>> keys;
}

/// `mpv_byte_array`.
final class MpvByteArray extends Struct {
  external Pointer<Void> data;

  @Size()
  external int size;
}

/// `mpv_event`.
final class MpvEventStruct extends Struct {
  /// One of [MpvEventId].
  @Int32()
  external int eventId;

  /// For the answer to a request: zero and above is success, below it is one of
  /// `MpvError`.
  @Int32()
  external int error;

  /// The number the request was sent with.
  @Uint64()
  external int replyUserdata;

  /// The struct that goes with [eventId], or null.
  external Pointer<Void> data;
}

/// `mpv_event_property`: a property that has changed or was asked for.
final class MpvEventProperty extends Struct {
  external Pointer<Utf8> name;

  /// One of [MpvFormat]: the one that was asked for, or [MpvFormat.none] when
  /// there is no value. [data] is not valid then.
  @Int32()
  external int format;

  external Pointer<Void> data;
}

/// `mpv_event_log_message`.
final class MpvEventLogMessage extends Struct {
  external Pointer<Utf8> prefix;
  external Pointer<Utf8> level;

  /// One line, with its line break.
  external Pointer<Utf8> text;

  /// [level] as a number.
  @Int32()
  external int logLevel;
}

/// `mpv_event_start_file`.
final class MpvEventStartFile extends Struct {
  @Int64()
  external int playlistEntryId;
}

/// `mpv_event_end_file`.
final class MpvEventEndFile extends Struct {
  /// See `MpvEndFileReason`.
  @Int32()
  external int reason;

  /// One of `MpvError`.
  @Int32()
  external int error;

  @Int64()
  external int playlistEntryId;

  /// The first of the entries that took this one's place. Only valid when there
  /// are any: see [playlistInsertNumEntries].
  @Int64()
  external int playlistInsertId;

  @Int32()
  external int playlistInsertNumEntries;
}

/// `mpv_event_client_message`.
final class MpvEventClientMessage extends Struct {
  @Int32()
  external int numArgs;

  external Pointer<Pointer<Utf8>> args;
}

/// `mpv_event_command`: what a command answers.
final class MpvEventCommand extends Struct {
  external MpvNode result;
}

import 'package:meta/meta.dart';

import 'mpv_client.dart';
import 'mpv_error.dart';

/// Something mpv tells. [MpvClient] says in which order they arrive.
@immutable
sealed class MpvEvent {
  const MpvEvent();
}

/// The value of a property that [MpvClient.observeProperty] asked for.
final class MpvPropertyChange extends MpvEvent {
  const MpvPropertyChange(this.name, this.value);

  final String name;

  /// Null when the property has no value now.
  final Object? value;
}

/// A line of mpv's log, without its line break.
final class MpvLogMessage extends MpvEvent {
  const MpvLogMessage({
    required this.prefix,
    required this.level,
    required this.text,
  });

  /// The part of mpv that wrote it, such as `curl` or `ffmpeg/demuxer`.
  final String prefix;

  /// `fatal`, `error`, `warn` or `info`.
  final String level;

  final String text;
}

/// A message to this client, such as those of bound keys.
final class MpvClientMessage extends MpvEvent {
  const MpvClientMessage(this.args);

  final List<String> args;
}

/// mpv begins to load a file.
final class MpvStartFile extends MpvEvent {
  const MpvStartFile(this.entryId);

  /// The file's entry in mpv's playlist, which the answer to `loadfile` named.
  final int entryId;
}

/// The file is open: its duration and its tracks can be read.
final class MpvFileLoaded extends MpvEvent {
  const MpvFileLoaded();
}

/// A seek has begun. Not only `seek` makes one: so do a file's own `start`, a
/// change of `hwdec`, `frame-back-step` and more.
///
/// mpv resets `paused-for-cache` and `cache-buffering-state` with it and tells
/// nobody. So the client asks for both before the next [MpvSettled], and tells
/// what is new.
final class MpvSeek extends MpvEvent {
  const MpvSeek();
}

/// Playback goes on from here: a file has begun to play, or a seek has landed.
/// After `drop-buffers` it comes without an [MpvSeek] before it.
///
/// With `cache-pause-initial` the film can still stand for a while after it, with
/// `paused-for-cache` true, until enough of it has come.
final class MpvPlaybackRestart extends MpvEvent {
  const MpvPlaybackRestart();
}

/// A file has ended, or didn't even begin to play.
final class MpvEndFile extends MpvEvent {
  const MpvEndFile({
    required this.entryId,
    required this.reason,
    this.error = MpvError.success,
    this.replacedBy,
  });

  /// The same as in the file's [MpvStartFile].
  final int entryId;

  final MpvEndFileReason reason;

  /// One of [MpvError]. Only [MpvEndFileReason.error] has one.
  final int error;

  /// After [MpvEndFileReason.redirect] the entry mpv starts next, the first of
  /// those that took this one's place. Null if the playlist was empty.
  final int? replacedBy;
}

/// Why a file ended.
enum MpvEndFileReason {
  /// It is over. A network that broke off can look the same.
  eof,

  /// A command ended it: `stop`, or a `loadfile` that replaced it.
  stop,

  /// mpv was told to quit.
  quit,

  /// It couldn't be loaded or played.
  error,

  /// It was a playlist. mpv goes on with what is in it: see
  /// [MpvEndFile.replacedBy].
  redirect,

  /// One this package doesn't know.
  unknown;

  /// From the number in mpv's `client.h`.
  static MpvEndFileReason fromCode(int code) => switch (code) {
    0 => eof,
    2 => stop,
    3 => quit,
    4 => error,
    5 => redirect,
    _ => unknown,
  };
}

/// mpv had more to tell than it could keep, and some events are lost. The landing
/// of a seek or an end may be among them, so the engine counts this mpv as lost.
final class MpvQueueOverflow extends MpvEvent {
  const MpvQueueOverflow();
}

/// mpv has nothing more to tell for now.
///
/// It closes each batch of answers and events. By then everything has arrived
/// that changed or was logged along with the events before it and the requests
/// answered before it. What goes on changing follows, with another one behind it.
///
/// An answer has one after it too, so whoever asks mpv for something at each of
/// them never comes to rest.
final class MpvSettled extends MpvEvent {
  const MpvSettled();
}

/// mpv has quit, and nobody here asked it to. The client frees what is left of it
/// by itself. This is the last event of all: no [MpvSettled] follows.
final class MpvShutdown extends MpvEvent {
  const MpvShutdown();
}

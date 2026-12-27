import 'dart:ffi';

import 'package:meta/meta.dart';

import '../client/mpv_event.dart';
import 'node_codec.dart';
import 'structs.dart';

/// mpv's answer to a request.
@immutable
final class MpvReply {
  const MpvReply({required this.id, required this.error, this.value});

  /// The number the request was sent with.
  final int id;

  /// Below zero mpv refused, and this is one of `MpvError`.
  final int error;

  /// What was read, or what a command answered. Null for most commands.
  final Object? value;
}

/// What an event of libmpv says: an [MpvEvent], an [MpvReply], or null for one
/// the engine has no use for.
///
/// Ask for every property as [MpvFormat.node], and observe it as that. In any
/// other format its value is null here, as if it had none.
///
/// All of it is a copy, since mpv takes the event back at the next call.
Object? decodeEvent(MpvEventStruct event) => switch (event.eventId) {
  MpvEventId.shutdown => const MpvShutdown(),
  MpvEventId.logMessage => _decodeLogMessage(
    event.data.cast<MpvEventLogMessage>().ref,
  ),
  MpvEventId.getPropertyReply => MpvReply(
    id: event.replyUserdata,
    error: event.error,
    value: _decodeValue(event.data.cast<MpvEventProperty>().ref),
  ),
  MpvEventId.setPropertyReply => MpvReply(
    id: event.replyUserdata,
    error: event.error,
  ),
  MpvEventId.commandReply => MpvReply(
    id: event.replyUserdata,
    error: event.error,
    value: decodeNode(event.data.cast<MpvEventCommand>().ref.result),
  ),
  MpvEventId.startFile => MpvStartFile(
    event.data.cast<MpvEventStartFile>().ref.playlistEntryId,
  ),
  MpvEventId.endFile => _decodeEndFile(event.data.cast<MpvEventEndFile>().ref),
  MpvEventId.fileLoaded => const MpvFileLoaded(),
  MpvEventId.clientMessage => _decodeClientMessage(
    event.data.cast<MpvEventClientMessage>().ref,
  ),
  MpvEventId.seek => const MpvSeek(),
  MpvEventId.playbackRestart => const MpvPlaybackRestart(),
  MpvEventId.propertyChange => _decodePropertyChange(
    event.data.cast<MpvEventProperty>().ref,
  ),
  MpvEventId.queueOverflow => const MpvQueueOverflow(),
  _ => null,
};

MpvPropertyChange _decodePropertyChange(MpvEventProperty property) =>
    MpvPropertyChange(decodeText(property.name), _decodeValue(property));

/// Null for a property without a value: its format is [MpvFormat.none].
Object? _decodeValue(MpvEventProperty property) =>
    property.format == MpvFormat.node
    ? decodeNode(property.data.cast<MpvNode>().ref)
    : null;

MpvLogMessage _decodeLogMessage(MpvEventLogMessage line) {
  final text = decodeText(line.text);
  return MpvLogMessage(
    prefix: decodeText(line.prefix),
    level: decodeText(line.level),
    text: text.endsWith('\n') ? text.substring(0, text.length - 1) : text,
  );
}

MpvEndFile _decodeEndFile(MpvEventEndFile end) {
  final reason = MpvEndFileReason.fromCode(end.reason);
  return MpvEndFile(
    entryId: end.playlistEntryId,
    reason: reason,
    error: end.error,
    replacedBy:
        reason == MpvEndFileReason.redirect && end.playlistInsertNumEntries > 0
        ? end.playlistInsertId
        : null,
  );
}

MpvClientMessage _decodeClientMessage(MpvEventClientMessage message) =>
    MpvClientMessage([
      for (var i = 0; i < message.numArgs; i++) decodeText(message.args[i]),
    ]);

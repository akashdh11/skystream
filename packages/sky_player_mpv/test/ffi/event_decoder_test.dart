import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/event_decoder.dart';
import 'package:sky_player_mpv/src/ffi/node_codec.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

// The events are filled the way libmpv does it, with client.h's own numbers.
void main() {
  late Arena arena;
  setUp(() => arena = Arena());
  tearDown(() => arena.releaseAll());

  /// What the decoder makes of an event.
  Object? decode(
    int id, {
    int error = 0,
    int request = 0,
    Pointer<NativeType>? data,
  }) => decodeEvent(
    arena<MpvEventStruct>().ref
      ..eventId = id
      ..error = error
      ..replyUserdata = request
      ..data = (data ?? nullptr).cast(),
  );

  MpvReply reply(
    int id, {
    int error = 0,
    int request = 0,
    Pointer<NativeType>? data,
  }) => decode(id, error: error, request: request, data: data)! as MpvReply;

  Pointer<Utf8> text(String value) => value.toNativeUtf8(allocator: arena);

  /// 0xff is never UTF-8.
  Pointer<Utf8> badText() => (arena<Uint8>(2)..value = 0xff).cast();

  Pointer<MpvEventProperty> property(
    String name,
    int format, [
    Pointer<NativeType>? data,
  ]) => arena<MpvEventProperty>()
    ..ref.name = text(name)
    ..ref.format = format
    ..ref.data = (data ?? nullptr).cast();

  /// A property as mpv sends one that was asked for as a node.
  Pointer<MpvEventProperty> node(String name, Object? value) =>
      property(name, 6, encodeNode(value, arena));

  test('a property change with a node value decodes to Dart values', () {
    const tracks = [
      {'id': 1, 'type': 'audio', 'lang': 'hi', 'selected': true},
      {'id': 2, 'type': 'audio', 'lang': 'en', 'selected': false},
    ];
    final change =
        decode(22, data: node('track-list', tracks))! as MpvPropertyChange;
    expect(change.name, 'track-list');
    expect(change.value, tracks);
  });

  test('an unavailable property decodes to null', () {
    final change =
        decode(22, data: property('time-pos', 0))! as MpvPropertyChange;
    expect(change.name, 'time-pos');
    expect(change.value, isNull);
  });

  test('a property that was not asked for as a node has no value', () {
    // One that took the data for a node all the same would find a 7 here.
    final flag = property('pause', 3, encodeNode(7, arena));
    expect((decode(22, data: flag)! as MpvPropertyChange).value, isNull);
    expect(reply(3, data: flag).value, isNull);
  });

  MpvLogMessage line(Pointer<Utf8> written) =>
      decode(
            2,
            data: arena<MpvEventLogMessage>()
              ..ref.prefix = text('curl')
              ..ref.level = text('error')
              ..ref.text = written
              ..ref.logLevel = 20,
          )!
          as MpvLogMessage;

  test('a log line loses its newline', () {
    final error = line(text('HTTP error 403\n'));
    expect(error.prefix, 'curl');
    expect(error.level, 'error');
    expect(error.text, 'HTTP error 403');
    // Only the one mpv puts behind each line.
    expect(line(text('two\nlines\n\n')).text, 'two\nlines\n');
    expect(line(text('none')).text, 'none');
    expect(line(text('\n')).text, isEmpty);
  });

  test('a log line that is not UTF-8 still arrives', () {
    expect(line(badText()).text, '\ufffd');
  });

  test('a start-file carries its entry', () {
    final start =
        decode(6, data: arena<MpvEventStartFile>()..ref.playlistEntryId = 3)!
            as MpvStartFile;
    expect(start.entryId, 3);
  });

  MpvEndFile end(
    int reason, {
    int error = 0,
    int insertId = 0,
    int inserted = 0,
  }) =>
      decode(
            7,
            data: arena<MpvEventEndFile>()
              ..ref.reason = reason
              ..ref.error = error
              ..ref.playlistEntryId = 3
              ..ref.playlistInsertId = insertId
              ..ref.playlistInsertNumEntries = inserted,
          )!
          as MpvEndFile;

  test('an end-file carries its reason, its error and its entry', () {
    final failed = end(4, error: -13);
    expect(failed.entryId, 3);
    expect(failed.reason, MpvEndFileReason.error);
    expect(failed.error, MpvError.loadingFailed);
    expect(failed.replacedBy, isNull);

    final over = end(0);
    expect(over.reason, MpvEndFileReason.eof);
    expect(over.error, MpvError.success);
  });

  test('a redirect names the entry that takes its place', () {
    expect(end(5, insertId: 4, inserted: 2).replacedBy, 4);
    // An empty playlist puts nothing there.
    expect(end(5).replacedBy, isNull);
    // client.h: another reason may use the same fields for something else.
    expect(end(0, insertId: 4, inserted: 2).replacedBy, isNull);
  });

  test('a command reply carries its id and result', () {
    final done = arena<MpvEventCommand>()
      ..ref.result = encodeNode({'playlist_entry_id': 2}, arena).ref;
    final answer = reply(5, request: 41, data: done);
    expect(answer.id, 41);
    expect(answer.error, MpvError.success);
    expect(answer.value, {'playlist_entry_id': 2});
  });

  test('a read answers its value, a write only that it is done', () {
    final read = reply(3, request: 7, data: node('duration', 62.5));
    expect((read.id, read.error, read.value), (7, 0, 62.5));
    final write = reply(4, request: 8);
    expect((write.id, write.error, write.value), (8, 0, null));
  });

  test('a refused request carries its error and no value', () {
    // client.h says a failed read has the format NONE and no data. mpv 0.42
    // sends an empty node.
    for (final data in [property('duration', 0), node('duration', null)]) {
      final read = reply(3, request: 7, error: -10, data: data);
      expect((read.id, read.error, read.value), (7, -10, null));
    }
    final write = reply(4, request: 8, error: -7);
    expect((write.id, write.error, write.value), (8, -7, null));
    final command = reply(
      5,
      request: 9,
      error: -12,
      data: arena<MpvEventCommand>()..ref.result.format = 0,
    );
    expect((command.id, command.error, command.value), (9, -12, null));
  });

  test('a client message carries its arguments', () {
    MpvClientMessage message(List<Pointer<Utf8>> args) {
      final list = arena<Pointer<Utf8>>(args.length);
      for (final (i, arg) in args.indexed) {
        list[i] = arg;
      }
      return decode(
            16,
            data: arena<MpvEventClientMessage>()
              ..ref.numArgs = args.length
              ..ref.args = list,
          )!
          as MpvClientMessage;
    }

    expect(message([text('key'), text(''), text('ಕ'), badText()]).args, [
      'key',
      '',
      'ಕ',
      '\ufffd',
    ]);
    expect(message([]).args, isEmpty);
  });

  test('an event that has nothing more to it is only told', () {
    expect(decode(1), isA<MpvShutdown>());
    expect(decode(8), isA<MpvFileLoaded>());
    expect(decode(20), isA<MpvSeek>());
    expect(decode(21), isA<MpvPlaybackRestart>());
    expect(decode(24), isA<MpvQueueOverflow>());
  });

  test('unknown events are dropped', () {
    // No event, idle, tick, the pictures' or the sound's new format, a hook,
    // and one that a later mpv may have.
    for (final id in [0, 11, 14, 17, 18, 25, 99]) {
      expect(decode(id), isNull, reason: 'event $id');
    }
    // By this one the reader knows that the queue is empty.
    expect(MpvEventId.none, 0);
  });
}

import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/structs.dart';

// The numbers are what a C compiler makes of client.h (mpv 0.42) for 64-bit
// Windows, Linux and macOS: the same on all of them.
void main() {
  test('struct sizes match client.h on 64-bit', () {
    expect(sizeOf<MpvNode>(), 16);
    expect(sizeOf<MpvNodeList>(), 24);
    expect(sizeOf<MpvByteArray>(), 16);
    expect(sizeOf<MpvEventStruct>(), 24);
    expect(sizeOf<MpvEventProperty>(), 24);
    expect(sizeOf<MpvEventLogMessage>(), 32);
    expect(sizeOf<MpvEventStartFile>(), 8);
    expect(sizeOf<MpvEventEndFile>(), 32);
    expect(sizeOf<MpvEventClientMessage>(), 16);
    expect(sizeOf<MpvEventCommand>(), 16);
  });

  // Two fields that changed places would pass every test that writes a struct
  // and reads it back. So this one reads the same memory by C's offsets too.
  test('every field lies where client.h has it', () {
    using((arena) {
      final memory = arena<Uint8>(32);
      for (var i = 0; i < 32; i++) {
        memory[i] = i;
      }
      int at32(int offset) => (memory + offset).cast<Int32>().value;
      int at64(int offset) => (memory + offset).cast<Int64>().value;

      final node = memory.cast<MpvNode>().ref;
      expect(node.format, at32(8));
      final value = node.u;
      expect(
        (value.flag, value.int64, value.float64),
        (at32(0), at64(0), memory.cast<Double>().value),
      );
      expect(
        (value.string.address, value.list.address, value.bytes.address),
        (at64(0), at64(0), at64(0)),
      );

      final list = memory.cast<MpvNodeList>().ref;
      expect(
        (list.num, list.values.address, list.keys.address),
        (at32(0), at64(8), at64(16)),
      );

      final bytes = memory.cast<MpvByteArray>().ref;
      expect((bytes.data.address, bytes.size), (at64(0), at64(8)));

      final event = memory.cast<MpvEventStruct>().ref;
      expect(
        (event.eventId, event.error, event.replyUserdata, event.data.address),
        (at32(0), at32(4), at64(8), at64(16)),
      );

      final property = memory.cast<MpvEventProperty>().ref;
      expect(
        (property.name.address, property.format, property.data.address),
        (at64(0), at32(8), at64(16)),
      );

      final line = memory.cast<MpvEventLogMessage>().ref;
      expect(
        (line.prefix.address, line.level.address, line.text.address),
        (at64(0), at64(8), at64(16)),
      );
      expect(line.logLevel, at32(24));

      final start = memory.cast<MpvEventStartFile>().ref;
      expect(start.playlistEntryId, at64(0));

      final end = memory.cast<MpvEventEndFile>().ref;
      expect(
        (end.reason, end.error, end.playlistEntryId),
        (at32(0), at32(4), at64(8)),
      );
      expect(
        (end.playlistInsertId, end.playlistInsertNumEntries),
        (at64(16), at32(24)),
      );

      final message = memory.cast<MpvEventClientMessage>().ref;
      expect((message.numArgs, message.args.address), (at32(0), at64(8)));

      final command = memory.cast<MpvEventCommand>().ref;
      expect(
        (command.result.u.int64, command.result.format),
        (at64(0), at32(8)),
      );
    });
  });
}

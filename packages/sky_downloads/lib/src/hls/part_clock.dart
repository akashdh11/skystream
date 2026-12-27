import 'dart:typed_data';

import 'byte_work.dart';
import 'joiner.dart';
import 'mp4_boxes.dart';
import 'ts_packets.dart';

/// What the clock of a stream says where [part] begins, in ticks of 1/90,000 s
/// that begin anew after [tsClock], or null when nothing in it says that.
///
/// The beginning of the part is enough, also when it ends in the middle of
/// something.
int? clockOf(StreamPart part) {
  try {
    final time = switch (part.head) {
      final head? when !isTsHead(head) => _inMp4(part.bytes, Mp4Head(head)),
      _ => _inTs(part.bytes),
    };
    return time == null ? null : time % tsClock;
  } on JoinFault {
    return null;
  } on RangeError {
    return null;
  }
}

/// The earliest time that a track begins with.
int? _inTs(Uint8List bytes) {
  final firsts = <int, int>{};
  for (final at in tsPackets(bytes, tsStart(bytes))) {
    final packet = TsPacket(bytes, at);
    if (packet.time case final time?) {
      firsts.putIfAbsent(packet.pid, () => time);
    }
  }
  if (firsts.isEmpty) return null;
  return firsts.values.reduce((a, b) => tsLater(a, b) < 0 ? a : b);
}

int? _inMp4(Uint8List bytes, Mp4Head head) {
  // Only up to the first of them: what follows can be cut.
  for (final box in mp4Boxes(mp4Start(bytes))) {
    if (box.type != 'moof') continue;
    int? first;
    for (final run in box.inside.where((it) => it.type == 'traf')) {
      final id = run.at(const ['tfhd']).bytes.u32(4);
      final clock = run.maybe('tfdt')?.bytes;
      final track = head.tracks.where((it) => it.id == id).firstOrNull;
      if (clock == null || track == null) continue;
      final time = inScale(
        clock[0] == 0 ? clock.u32(4) : clock.u64(4),
        from: track.scale,
        to: 90000,
      );
      if (first == null || time < first) first = time;
    }
    return first;
  }
  return null;
}

import 'dart:math' as math;
import 'dart:typed_data';

import 'byte_work.dart';

/// The length of a packet of a transport stream.
const int tsPacketLength = 188;

/// Where the clock of a transport stream begins anew: after 26.5 hours.
const int tsClock = 1 << 33;

/// How much a time [a] on that clock is behind [b]; below 0 when it is before.
int tsLater(int a, int b) =>
    (a - b + (tsClock >> 1)) % tsClock - (tsClock >> 1);

/// Whether [head], the header of a stream's parts, is that of a transport stream:
/// packets with its tables. That of an mp4 begins with the length of a box.
bool isTsHead(Uint8List head) => head.isNotEmpty && head[0] == 0x47;

/// Where the next packet of [bytes] begins, from [from] on. One byte 0x47 isn't
/// enough: a picture's header has it too, behind which some sites hide a part.
/// The end of [bytes] when there is none, or none before [until].
int tsStart(Uint8List bytes, {int from = 0, int? until}) {
  final length = bytes.length;
  bool isPacket(int at) => bytes[at] == 0x47;
  for (var at = from; at < (until ?? length); at++) {
    if (!isPacket(at)) continue;
    final rest = length - at;
    final count = math.min(5, rest ~/ tsPacketLength);
    if (count == 0 || count < 3 && rest % tsPacketLength != 0) continue;
    final isStart = Iterable<int>.generate(count - 1)
        .every((k) => isPacket(at + (k + 1) * tsPacketLength));
    if (isStart) return at;
  }
  return length;
}

/// Where each packet of [bytes] begins, from [from] on. Rubbish in between is
/// passed over.
Iterable<int> tsPackets(Uint8List bytes, int from) sync* {
  var at = from;
  while (true) {
    final next = at + tsPacketLength;
    if (next > bytes.length) return;
    if (bytes[at] != 0x47) {
      at = tsStart(bytes, from: at);
      continue;
    }
    if (next < bytes.length && bytes[next] != 0x47) {
      // Rubbish follows, or this is some already: then a packet begins in it.
      final start = tsStart(bytes, from: at + 1, until: next);
      if (start < next) {
        at = start;
        continue;
      }
    }
    yield at;
    at = next;
  }
}

/// The packet that begins at [at] in [of].
extension type TsPacket._(({Uint8List of, int at}) _it) {
  TsPacket(Uint8List of, int at) : this._((of: of, at: at));

  Uint8List get _of => _it.of;
  int get _at => _it.at;

  /// The number of the track that it belongs to.
  int get pid => _of.u16(_at + 1) & 0x1FFF;
  set pid(int value) => _of.put16(_at + 1, _of.u16(_at + 1) & 0xE000 | value);

  /// Whether a table or a stretch of a track begins in it.
  bool get isFirst => _of[_at + 1] & 0x40 != 0;
  bool get hasBody => _of[_at + 3] & 0x10 != 0;

  /// Whether it only fills a gap.
  bool get isGap => pid == 0x1FFF;

  int get counter => _of[_at + 3] & 15;
  set counter(int value) => _of[_at + 3] = _of[_at + 3] & 0xF0 | value & 15;

  bool get _hasExtra => _of[_at + 3] & 0x20 != 0;

  /// Where its body begins, from the packet's own start.
  int get _body => 4 + (_hasExtra ? 1 + _of[_at + 4] : 0);

  Uint8List get body =>
      _of.cut(_at + math.min(_body, tsPacketLength), _at + tsPacketLength);

  /// Where the times of the stretch stand that begins in it, or null.
  int? get _times {
    if (!isFirst || !hasBody || _body + 14 > tsPacketLength) return null;
    final at = _at + _body;
    if (!_of.has(const [0, 0, 1], at) || _timeless.contains(_of[at + 3])) {
      return null;
    }
    return _of[at + 7] & 0x80 == 0 ? null : at + 9;
  }

  static const Set<int> _timeless = {
    ...{0xBC, 0xBE, 0xBF, 0xF0, 0xF1, 0xF2, 0xF8, 0xFF},
  };

  /// Whether that stretch also says when it is decoded. That comes before it is
  /// shown.
  bool _hasBoth(int times) => _of[times - 2] & 0x40 != 0;

  /// When the stretch that begins in it is decoded, or null.
  int? get time => switch (_times) {
    null => null,
    final at => _time(_hasBoth(at) ? at + 5 : at),
  };

  /// Moves all times in it by [by].
  void shift(int by) {
    if (by == 0) return;
    if (_hasExtra && _of[_at + 4] > 6 && _of[_at + 5] & 0x10 != 0) {
      final at = _at + 6;
      final clock = (_of.u32(at) << 1 | _of[at + 4] >> 7) + by;
      final value = clock % tsClock;
      _of.put32(at, value >> 1);
      _of[at + 4] = (value & 1) << 7 | _of[at + 4] & 0x7F;
    }
    if (_times case final at?) {
      putTsTime(_of, at, _time(at) + by);
      if (_hasBoth(at)) putTsTime(_of, at + 5, _time(at + 5) + by);
    }
  }

  int _time(int at) =>
      (_of[at] >> 1 & 7) << 30 |
      _of[at + 1] << 22 |
      (_of[at + 2] >> 1) << 15 |
      _of[at + 3] << 7 |
      _of[at + 4] >> 1;
}

/// Writes [time] at [at], where the high half of the first byte stays.
void putTsTime(Uint8List to, int at, int time) {
  final value = time % tsClock;
  to
    ..[at] = to[at] & 0xF1 | value >> 29 & 14
    ..[at + 1] = value >> 22
    ..[at + 2] = value >> 14 & 254 | 1
    ..[at + 3] = value >> 7
    ..[at + 4] = value << 1 & 254 | 1;
}

/// [body], a table or a stretch of a track, in packets for [pid]. Their counters
/// are still to be set.
Uint8List tsPacketsOf(int pid, Uint8List body) {
  const room = tsPacketLength - 4;
  final count = (body.length + room - 1) ~/ room;
  final packets = Uint8List(count * tsPacketLength);
  for (var k = 0; k < count; k++) {
    final at = k * tsPacketLength;
    final part = body.cut(k * room, math.min((k + 1) * room, body.length));
    packets
      ..[at] = 0x47
      ..put16(at + 1, (k == 0 ? 0x4000 : 0) | pid)
      ..[at + 3] = 0x10;
    final gap = room - part.length;
    if (gap > 0) {
      packets
        ..[at + 3] = 0x30
        ..[at + 4] = gap - 1;
      if (gap > 1) packets.fillRange(at + 6, at + 4 + gap, 0xFF);
    }
    packets.setRange(at + 4 + gap, at + tsPacketLength, part);
  }
  return packets;
}

/// The check that ends a table.
int tsCheck(Uint8List table) {
  var check = 0xFFFFFFFF;
  for (final byte in table) {
    check = check << 8 & 0xFFFFFFFF ^ _checks[check >> 24 ^ byte];
  }
  return check;
}

final List<int> _checks = [
  for (var byte = 0; byte < 256; byte++)
    Iterable<int>.generate(8).fold(
      byte << 24,
      (it, _) =>
          (it & 0x80000000 != 0 ? it << 1 ^ 0x04C11DB7 : it << 1) & 0xFFFFFFFF,
    ),
];

enum TsKind { picture, sound, other }

/// A track, as the table of tracks names it.
final class TsTrack {
  const TsTrack(this.type, this.pid, this.says);

  factory TsTrack.fromPlain(Object? plain) => switch (plain) {
    [final int type, final int pid, final List<Object?> says] => TsTrack(
      type,
      pid,
      Uint8List.fromList(says.cast<int>()),
    ),
    _ => throw const FormatException(),
  };

  final int type;
  final int pid;

  /// Its descriptors: its language, and what an uncommon type means.
  final Uint8List says;

  TsKind get kind => switch (type) {
    1 || 2 || 0x10 || 0x1B || 0x24 => TsKind.picture,
    3 || 4 || 0x0F || 0x11 || 0x81 || 0x87 => TsKind.sound,
    // Europe's way for Dolby and DTS.
    6 when _tags.any(const {0x6A, 0x7A, 0x7B, 0x7C}.contains) => TsKind.sound,
    _ => TsKind.other,
  };

  /// Where each descriptor begins and ends.
  Iterable<(int, int)> get _each sync* {
    for (var at = 0; at + 1 < says.length;) {
      final end = math.min(at + 2 + says[at + 1], says.length);
      yield (at, end);
      at = end;
    }
  }

  Iterable<int> get _tags => _each.map((it) => says[it.$1]);

  /// The three letters of its language, or null when it names none.
  String? get language {
    for (final (at, end) in _each) {
      if (says[at] != 0x0A || end - at < 5) continue;
      final code = String.fromCharCodes(says.cut(at + 2, at + 5)).toLowerCase();
      return code == 'und' ? null : code;
    }
    return null;
  }

  /// All descriptors but those of the kind [tag].
  List<int> saysWithout(int tag) => [
    for (final (at, end) in _each)
      if (says[at] != tag) ...says.cut(at, end),
  ];

  List<Object?> toPlain() => [
    type,
    pid,
    [...says],
  ];
}

/// The two tables that say what a transport stream holds.
final class TsProgram {
  const TsProgram({
    required this.pid,
    required this.clockPid,
    required this.tracks,
    required this.list,
    required this.head,
  });

  /// Those of the part [bytes], whose packets begin at [start]. Null when it has
  /// none.
  static TsProgram? of(Uint8List bytes, int start) {
    final list = _table(bytes, start, 0);
    if (list == null) return null;
    int? pid;
    for (var at = 8; pid == null && at < list.length - 4; at += 4) {
      if (list.u16(at) != 0) pid = list.u16(at + 2) & 0x1FFF;
    }
    final table = pid == null ? null : _table(bytes, start, pid);
    if (table == null) return null;
    var at = 12 + (table.u16(10) & 0xFFF);
    final head = table.cut(0, at);
    final tracks = <TsTrack>[];
    while (at < table.length - 4) {
      final length = table.u16(at + 3) & 0xFFF;
      tracks.add(
        TsTrack(
          table[at],
          table.u16(at + 1) & 0x1FFF,
          table.sublist(at + 5, at + 5 + length),
        ),
      );
      at += 5 + length;
    }
    return TsProgram(
      pid: pid!,
      clockPid: table.u16(8) & 0x1FFF,
      tracks: tracks,
      list: list,
      head: head,
    );
  }

  /// The first whole table of [pid].
  static Uint8List? _table(Uint8List bytes, int start, int pid) {
    var got = BytesBuilder();
    for (final at in tsPackets(bytes, start)) {
      final packet = TsPacket(bytes, at);
      if (packet.pid != pid || !packet.hasBody) continue;
      final body = packet.body;
      if (packet.isFirst) {
        if (body.isEmpty || 1 + body[0] > body.length) continue;
        got = BytesBuilder()..add(body.cut(1 + body[0]));
      } else if (got.isNotEmpty) {
        got.add(body);
      }
      if (got.length <= 3) continue;
      final table = got.toBytes();
      final length = 3 + (table.u16(1) & 0xFFF);
      if (table.length >= length) return table.sublist(0, length);
    }
    return null;
  }

  /// Where the table of tracks is.
  final int pid;

  /// Which track carries the clock.
  final int clockPid;
  final List<TsTrack> tracks;

  /// The table that names [pid], as it is.
  final Uint8List list;

  /// The table of tracks up to its first track.
  final Uint8List head;
}

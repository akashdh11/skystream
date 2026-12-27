import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../hls/byte_work.dart';
import '../hls/hls_list.dart';
import '../hls/joiner.dart';
import '../hls/mp4_boxes.dart';
import '../hls/ts_packets.dart';

/// A frame or a moment of sound that can be known again: [number] stands in it,
/// and [time] is when it is decoded.
typedef Moment = ({int number, int time, bool isKey});

Moment moment(int number, int time, {bool isKey = true}) =>
    (number: number, time: time, isKey: isKey);

Uint8List _bodyOf(int number, int length) => Uint8List.fromList([
  ...[0xA5, number >> 16 & 255, number >> 8 & 255, number & 255],
  for (var k = 4; k < length; k++) (number * 7 + k) & 255,
]);

int _numberOf(Uint8List body) => body[1] << 16 | body[2] << 8 | body[3];

// -- Transport streams --------------------------------------------------------

/// A track of a small transport stream.
final class SmallTrack {
  const SmallTrack(
    this.pid,
    this.moments, {
    this.type = 0x1B,
    this.says = const [],
  });

  final int pid;
  final List<Moment> moments;
  final int type;
  final List<int> says;
}

/// One part, with its tables in front and its [tracks] one frame each in turn.
Uint8List smallTs(
  List<SmallTrack> tracks, {
  int tables = 0x1000,
  int counter = 0,
  bool hasTables = true,
  bool hasClock = true,
}) {
  final out = BytesBuilder();
  final counters = <int, int>{};
  void put(int pid, Uint8List packets) {
    for (var at = 0; at < packets.length; at += tsPacketLength) {
      final packet = TsPacket(packets, at);
      counters[pid] = packet.counter = (counters[pid] ?? counter - 1) + 1;
    }
    out.add(packets);
  }

  Uint8List table(List<int> body) {
    final whole = Uint8List.fromList(body)..put16(1, 0xB000 | body.length + 1);
    final check = Uint8List(4)..put32(0, tsCheck(whole));
    return Uint8List.fromList([0, ...whole, ...check]);
  }

  if (hasTables) {
    put(
      0,
      tsPacketsOf(
        0,
        table([
          0,
          0,
          0,
          0,
          1,
          0xC1,
          0,
          0,
          0,
          1,
          0xE0 | tables >> 8,
          tables & 255,
        ]),
      ),
    );
    final first = tracks.first.pid;
    put(
      tables,
      tsPacketsOf(
        tables,
        table([
          ...[
            2,
            0,
            0,
            0,
            1,
            0xC1,
            0,
            0,
            0xE0 | first >> 8,
            first & 255,
            0xF0,
            0,
          ],
          for (final track in tracks) ...[
            ...[track.type, 0xE0 | track.pid >> 8, track.pid & 255],
            ...[0xF0, track.says.length, ...track.says],
          ],
        ]),
      ),
    );
  }
  final longest = tracks.map((it) => it.moments.length).fold(0, math.max);
  for (var k = 0; k < longest; k++) {
    for (final track in tracks) {
      if (k >= track.moments.length) continue;
      final (:number, :time, isKey: _) = track.moments[k];
      final body = _bodyOf(number, 300);
      final head = Uint8List.fromList(const [
        ...[0, 0, 1, 0xE0, 0, 0, 0x80, 0xC0, 10],
        ...[0x31, 0, 1, 0, 1, 0x11, 0, 1, 0, 1],
      ]);
      putTsTime(head, 9, time + 3600);
      putTsTime(head, 14, time);
      put(
        track.pid,
        tsPacketsOf(track.pid, Uint8List.fromList([...head, ...body])),
      );
    }
  }
  return out.takeBytes();
}

/// What a joined transport stream holds of each track, and that its counters go
/// on. Each table has to be right.
({Map<int, List<Moment>> tracks, List<int> order, TsProgram program}) readTs(
  Uint8List file,
) {
  final counters = <int, int>{};
  final tracks = <int, List<Moment>>{};
  final order = <int>[];
  if (file.length % tsPacketLength != 0) throw StateError('half a packet');
  for (var at = 0; at < file.length; at += tsPacketLength) {
    if (file[at] != 0x47) throw StateError('no packet at $at');
    final packet = TsPacket(file, at);
    final pid = packet.pid;
    if (counters[pid] case final last? when packet.counter != (last + 1) & 15) {
      throw StateError('the counter of $pid is ${packet.counter}, after $last');
    }
    counters[pid] = packet.counter;
    if (packet.time case final time?) {
      final body = packet.body;
      (tracks[pid] ??= []).add(moment(_numberOf(body.cut(9 + body[8])), time));
      order.add(pid);
    }
  }
  final program = TsProgram.of(file, 0)!;
  final whole = Uint8List.fromList(program.list);
  if (tsCheck(whole) != 0) throw StateError('a wrong check');
  return (tracks: tracks, order: order, program: program);
}

// -- mp4 ----------------------------------------------------------------------

/// A track of a small mp4.
final class SmallMp4Track {
  const SmallMp4Track(
    this.id,
    this.kind, {
    this.scale = 1000,
    this.format = 'avc1',
    this.edits = const [],
    this.what = 1,
    this.language = 'und',
    this.bits,
    this.aac,
  });

  final int id;
  final String kind;
  final int scale;
  final String format;

  /// Length by the film's scale (1000), and where it begins.
  final List<(int, int)> edits;

  /// Something that a decoder is made for.
  final int what;

  final String language;

  /// The bits a second that an encoder says it has used.
  final int? bits;

  /// Which kind of AAC it is, as a decoder is told: 2 is the plain one, and 5
  /// one that stores half of the pitches.
  final int? aac;

  /// What a decoder is made for, as files have it.
  Uint8List get _entry => mp4Box(format, [
    mp4Numbers([0, 1, 0, 0, what, 0, scale << 16]),
    if (bits case final bits?) ...[
      if (kind == 'vide') Uint8List(50),
      mp4Box('btrt', [
        mp4Numbers([0, bits * 2, bits]),
      ]),
    ],
    if (aac case final aac?)
      mp4Box('esds', [
        Uint8List.fromList([
          ...[0, 0, 0, 0, 3, 0x80, 0x80, 0x16, 0, 1, 0, 4, 17, 0x40, 0x15],
          ...[0, 0, 0, 0, 0, 0, bits ?? 0, 0, 0, 0, bits ?? 0],
          ...[5, 2, aac << 3 | 1, 0x90],
        ]),
      ]),
  ]);
}

Uint8List smallMp4Head(List<SmallMp4Track> tracks) {
  Uint8List bytes(List<int> values) => Uint8List.fromList(values);
  return Uint8List.fromList([
    ...mp4Box('ftyp', [bytes('iso6\x00\x00\x00\x00iso6'.codeUnits)]),
    ...mp4Box('moov', [
      mp4Box('mvhd', [
        mp4Numbers([0, 0, 0, 1000, 0, ...List.filled(19, 0), 9]),
      ]),
      for (final track in tracks)
        mp4Box('trak', [
          mp4Box('tkhd', [
            mp4Numbers([7, 0, 0, track.id, ...List.filled(17, 0)]),
          ]),
          if (track.edits.isNotEmpty)
            mp4Box('edts', [
              mp4Box('elst', [
                mp4Numbers([
                  0,
                  track.edits.length,
                  for (final (length, from) in track.edits) ...[
                    ...[length, from & 0xFFFFFFFF, 0x10000],
                  ],
                ]),
              ]),
            ]),
          mp4Box('mdia', [
            mp4Box('mdhd', [
              mp4Numbers([
                ...[0, 0, 0, track.scale, 0],
                track.language.codeUnits.fold(
                      0,
                      (sum, letter) => sum << 5 | letter - 96,
                    ) <<
                    16,
              ]),
            ]),
            mp4Box('hdlr', [
              mp4Numbers(const [0, 0]),
              bytes(track.kind.codeUnits),
              mp4Numbers(const [0, 0, 0, 0]),
            ]),
            mp4Box('minf', [
              mp4Box('stbl', [
                mp4Box('stsd', [
                  mp4Numbers(const [0, 1]),
                  track._entry,
                ]),
              ]),
            ]),
          ]),
        ]),
      mp4Box('mvex', [
        for (final track in tracks)
          mp4Box('trex', [
            mp4Numbers([0, track.id, 1, 40, 60, 0]),
          ]),
      ]),
    ]),
  ]);
}

/// A fragment with a run of [tracks] each: samples of 40 units and 60 bytes, or
/// as many as [sizes] says for a track. One that was cut out of a file can say
/// where it has stood there, at [base].
/// Pictures that come out of turn are shown [late], later than it is their turn.
Uint8List smallFragment(
  Map<int, List<Moment>> tracks, {
  bool isBare = false,
  int? base,
  Map<int, int> late = const {},
  Map<int, int> sizes = const {},
}) {
  int sizeOf(int id) => sizes[id] ?? 60;
  Uint8List head(int dataAt) {
    var at = dataAt;
    return mp4Box('moof', [
      mp4Box('mfhd', [
        mp4Numbers(const [0, 1]),
      ]),
      for (final MapEntry(key: id, value: moments) in tracks.entries)
        mp4Box('traf', [
          mp4Box('tfhd', [
            mp4Numbers([
              (base == null ? 0x20000 : 1) | (sizes[id] == null ? 0 : 0x10),
              id,
              if (base != null) ...[0, base],
              ?sizes[id],
            ]),
          ]),
          mp4Box('tfdt', [
            Uint8List(12)
              ..[0] = 1
              ..put64(4, moments.first.time),
          ]),
          mp4Box('trun', [
            mp4Numbers([
              (isBare ? 1 : 0x401) | (late[id] == null ? 0 : 0x800),
              moments.length,
              (at += sizeOf(id) * moments.length) - sizeOf(id) * moments.length,
              for (final it in moments) ...[
                if (!isBare) it.isKey ? 0x2000000 : 0x1010000,
                ?late[id],
              ],
            ]),
          ]),
        ]),
    ]);
  }

  return Uint8List.fromList([
    ...head(head(0).length + 8),
    ...mp4Box('mdat', [
      for (final MapEntry(key: id, value: moments) in tracks.entries)
        for (final it in moments) _bodyOf(it.number, sizeOf(id)),
    ]),
  ]);
}

/// What a joined mp4 holds.
final class ReadMp4 {
  /// Throws at a gap in a track, unless it [mayHaveGaps].
  ReadMp4(this.file, {this.mayHaveGaps = false}) {
    for (final box in mp4Boxes(file)) {
      switch (box.type) {
        case 'moov':
          head = Mp4Head(file.sublist(0, box.end));
        case 'sidx':
          index = _indexOf(box);
        case 'moof':
          _read(box);
        case 'mdat':
          _expectFull(box);
      }
      boxes.add(box);
    }
  }

  final Uint8List file;
  final bool mayHaveGaps;
  final List<Mp4Box> boxes = [];
  late final Mp4Head head;
  ({int scale, List<({int at, int time, bool isKey})> rows})? index;

  /// The samples of each track with the time each is shown or heard at, in which
  /// fragment each lies, and where its bytes begin.
  final Map<int, List<Moment>> tracks = {};
  final Map<int, List<int>> fragmentsOf = {}, placesOf = {};
  int fragments = 0;

  /// When the next sample of each track is due.
  final Map<int, int> _due = {};

  /// How much of a track lies before the film's beginning.
  int _early(int track) => head.tracks
      .firstWhere((it) => it.id == track)
      .box
      .at(const ['edts', 'elst'])
      .bytes
      .u64(16);

  /// How long the film is, by its header.
  int get length => head.movie.at(const ['mvex', 'mehd']).bytes.u64(4);

  static ({int scale, List<({int at, int time, bool isKey})> rows}) _indexOf(
    Mp4Box box,
  ) {
    final bytes = box.bytes;
    var at = box.end + bytes.u64(20);
    var time = 0;
    return (
      scale: bytes.u32(8),
      rows: [
        for (var k = 0; k < bytes.u16(30); k++)
          (
            at: (at += bytes.u32(32 + 12 * k)) - bytes.u32(32 + 12 * k),
            time: (time += bytes.u32(36 + 12 * k)) - bytes.u32(36 + 12 * k),
            isKey: bytes.u32(40 + 12 * k) == 0x90000000,
          ),
      ],
    );
  }

  /// From where to where the bytes of each run lie, of the fragment that was read
  /// last.
  final List<({int from, int to})> _runs = [];

  /// Throws when the runs leave something out of [data], or name it twice.
  void _expectFull(Mp4Box data) {
    var at = data.body;
    for (final (:from, :to)
        in _runs..sort((a, b) => a.from.compareTo(b.from))) {
      if (from != at) throw StateError('a run from $from on, not from $at');
      at = to;
    }
    if (at != data.end) throw StateError('nobody names what lies from $at on');
    _runs.clear();
  }

  void _read(Mp4Box fragment) {
    fragments++;
    if (fragment.at(const ['mfhd']).bytes.u32(4) != fragments) {
      throw StateError('a wrong number of a fragment');
    }
    final there = <int>{};
    for (final box in fragment.inside.where((it) => it.type == 'traf')) {
      final head = box.at(const ['tfhd']).bytes;
      if (!there.add(head.u32(4))) {
        throw StateError('a track twice in one: Media3 plays the last only');
      }
      final says = head.u32(0);
      var time = box.at(const ['tfdt']).bytes.u64(4);
      for (final Mp4Box(bytes: run) in box.inside.where(
        (it) => it.type == 'trun',
      )) {
        final how = run.u32(0);
        var at = 12;
        int next() => run.u32((at += 4) - 4);
        var data = fragment.start + run.u32(8);
        final from = data;
        for (var k = 0; k < run.u32(4); k++) {
          final length = how & 0x100 != 0 ? next() : head.u32(8);
          final size = next();
          final flags = next();
          final late = how & 0x800 != 0 ? next().toSigned(32) : 0;
          if (time != (_due[head.u32(4)] ?? 0) && !mayHaveGaps) {
            throw StateError('a gap: Apple would play all behind it too early');
          }
          (tracks[head.u32(4)] ??= []).add(
            moment(
              _numberOf(file.cut(data, data + size)),
              time + late - _early(head.u32(4)),
              isKey: flags & 0x10000 == 0,
            ),
          );
          (fragmentsOf[head.u32(4)] ??= []).add(fragments);
          (placesOf[head.u32(4)] ??= []).add(data);
          _due[head.u32(4)] = time += length;
          data += size;
        }
        _runs.add((from: from, to: data));
      }
      if (says & 0x20000 == 0) throw StateError('no base');
    }
  }
}

// -- Both ---------------------------------------------------------------------

/// Writes what [joiner] gives, as an engine does.
final class WrittenFile {
  WrittenFile(this.joiner) {
    _bytes.add(joiner.begin());
  }

  Joiner joiner;
  final GrowingBytes _bytes = GrowingBytes();
  final List<JoinedPlace> places = [];

  /// How long it is by now.
  int get length => _bytes.length;

  void picture(
    Uint8List part, {
    int stretch = 0,
    Duration at = Duration.zero,
    Duration gap = Duration.zero,
    Uint8List? head,
  }) {
    _add(
      joiner.addPicture(
        StreamPart(part, stretch: stretch, at: at, gap: gap, head: head),
      ),
    );
  }

  void _add(JoinedPart part) {
    _bytes.add(part.bytes);
    places.add(part.place);
  }

  void sound(
    int track,
    int index,
    Uint8List part, {
    int stretch = 0,
    Duration at = Duration.zero,
    Duration gap = Duration.zero,
    Uint8List? head,
  }) => joiner.addSound(
    track,
    index,
    StreamPart(part, stretch: stretch, at: at, gap: gap, head: head),
  );

  Uint8List finish() {
    final (:tail, :fill) = joiner.finish(places);
    _bytes.add(tail);
    final file = Uint8List.fromList(_bytes.take());
    final room = joiner.room;
    if (room.length != fill.length) throw StateError('other room is filled');
    for (final (:at, :bytes) in fill) {
      if (!room.contains((from: at, to: at + bytes.length))) {
        throw StateError('this was never kept free');
      }
      if (file.cut(at, at + bytes.length).skip(8).any((it) => it != 0)) {
        throw StateError('something lies there');
      }
      file.setAll(at, bytes);
    }
    return file;
  }
}

/// A part of a [SmallFilm], and what its list says of it.
typedef SmallPart = ({Uint8List bytes, HlsPart said});

SmallPart smallPart(
  Uint8List bytes,
  double seconds, {
  double missing = 0,
  bool isAfterBreak = false,
}) {
  Duration time(double seconds) =>
      Duration(microseconds: (seconds * 1000000).round());
  return (
    bytes: bytes,
    said: HlsPart(
      Uri.parse('http://a.test/part'),
      time: time(seconds),
      gap: time(missing),
      isAfterBreak: isAfterBreak,
    ),
  );
}

/// A film that goes through a joiner as an engine gives it: each sound part
/// right before the picture that it is heard with.
final class SmallFilm {
  const SmallFilm({
    required this.picture,
    this.sounds = const [],
    this.head,
    this.soundHead,
  });

  final List<SmallPart> picture;
  final List<List<SmallPart>> sounds;
  final Uint8List? head;
  final Uint8List? soundHead;

  /// The file that [make] gives a joiner for: a new one, or one that goes on
  /// from what is on the disk. With [isKilled] the app ends behind each part of
  /// the picture.
  Uint8List join(Joiner Function(Object? plain) make, {bool isKilled = false}) {
    HlsMedia listOf(List<SmallPart> parts) =>
        HlsMedia(parts: [for (final it in parts) it.said], isWhole: true);
    final main = listOf(picture);
    final beside = [for (final it in sounds) listOf(it)];
    StreamPart partOf(HlsMedia list, SmallPart it, int k, Uint8List? head) =>
        StreamPart(
          it.bytes,
          stretch: stretchesOf(
            list,
            picture: identical(list, main) ? null : main,
          )[k],
          at: startsOf(list)[k],
          gap: it.said.gap,
          head: head,
        );

    final file = WrittenFile(make(null));
    var from = 0;
    List<int>? soundsFrom;
    var isOver = false;
    while (!isOver) {
      isOver = !isKilled || from == picture.length;
      if (from > 0) {
        file.joiner = make(jsonDecode(jsonEncode(file.joiner.toPlain())));
        soundsFrom = [
          for (var k = 0; k < sounds.length; k++) file.joiner.soundFrom(k),
        ];
      }
      final order = joinOrder(main, beside, from: from, soundsFrom: soundsFrom);
      for (final (:sound, :part) in order) {
        if (sound != null) {
          file.joiner.addSound(
            sound,
            part,
            partOf(beside[sound], sounds[sound][part], part, soundHead),
          );
          continue;
        }
        file._add(
          file.joiner.addPicture(partOf(main, picture[part], part, head)),
        );
        from++;
        if (isKilled) break;
      }
    }
    return file.finish();
  }
}

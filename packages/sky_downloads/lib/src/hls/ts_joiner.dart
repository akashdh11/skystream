import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../plain.dart';
import 'byte_work.dart';
import 'joiner.dart';
import 'ts_packets.dart';

/// Joins the parts of a transport stream to one `.ts`.
///
/// The file has the tracks of its first part and one for each list of sound,
/// under the same numbers and on one clock from its beginning to its end.
final class TsJoiner implements Joiner {
  /// [languages] are those of the sound lists, in three letters, and [length] is
  /// how long the film plays.
  TsJoiner({required this._languages, required Duration length})
    : _length = length.inMilliseconds * 90,
      _sounds = [for (final _ in _languages) _Sound()];

  /// Goes on where [plain] stands ([toPlain]).
  factory TsJoiner.fromPlain(
    Object? plain, {
    required List<String?> languages,
    required Duration length,
  }) {
    final from = PlainReader(plain);
    final sounds = from.read<List<Object?>>('sounds');
    if (sounds.length != languages.length) throw const NotReadable();
    return TsJoiner(languages: languages, length: length)
      .._first = switch (from.maybe<Object>('first')) {
        null => null,
        final first => _First.fromPlain(first),
      }
      .._counters.addAll({
        for (final MapEntry(:key, :value)
            in from.read<Map<Object?, Object?>>('counters').entries)
          int.parse(key! as String): value! as int,
      })
      .._stretch = from.maybe('stretch')
      .._from = from.read('from')
      .._shift = from.read('shift')
      .._lead = from.read('lead')
      .._end = from.maybe('end')
      .._begin = from.read('begin')
      .._at = from.read('at')
      .._step = from.read('step')
      .._sounds = [for (final sound in sounds) _Sound.fromPlain(sound)];
  }

  final List<String?> _languages;

  /// In ticks of the clock, as all times here.
  final int _length;

  /// What the first part has, and with it the file.
  _First? _first;

  /// The last counter of each track in the file.
  final Map<int, int> _counters = {};

  /// The stretch of the picture's last part, and what its times are moved by.
  int? _stretch;
  int _shift = 0;

  /// The first stretch before that whose times are moved as much: over some
  /// breaks the clock simply goes on.
  int _from = 0;

  /// What the clock of the stretch says at the beginning of the list.
  int _lead = 0;

  /// When the picture's next frame is due, by the clock of that stretch, and how
  /// long the last one stood.
  int? _end;
  int _step = 3600;

  /// When the last part began, by that clock and by its list.
  int _begin = 0;
  int _at = 0;

  List<_Sound> _sounds;

  static const int _jump = jumpSeconds * 90000;

  /// By how much the clock may miss and still goes on.
  static const int _alike = 45000;

  static int _ticks(Duration time) => time.inMicroseconds * 9 ~/ 100;

  /// Whether a part that begins at [time] and [at] in its list isn't by the
  /// clock of the [last] one.
  static bool _isJump(int time, Duration at, _Last last) =>
      tsLater(time, last.end).abs() > _jump &&
      tsLater(time, last.begin + _ticks(at) - last.at).abs() > _jump;

  @override
  Uint8List begin() => Uint8List(0);

  @override
  List<({int from, int to})> get room => const [];

  @override
  int soundFrom(int track) => _sounds[track].part;

  @override
  Map<String, Object?> toPlain() => {
    'first': ?_first?.toPlain(),
    'counters': {
      for (final MapEntry(:key, :value) in _counters.entries) '$key': value,
    },
    'stretch': ?_stretch,
    'from': _from,
    'shift': _shift,
    'lead': _lead,
    'end': ?_end,
    'begin': _begin,
    'at': _at,
    'step': _step,
    'sounds': [for (final sound in _sounds) sound.toPlain()],
  };

  // -- The picture -----------------------------------------------------------

  @override
  JoinedPart addPicture(StreamPart part) => onBytes(() {
    final (:bytes, :start, :own, :hasOwn) = _read(part);
    final program = own ?? _first?.program;
    if (program == null) throw JoinFault.broken;
    final first = _first ?? _First(program, sounds: _sounds.length);
    final numbers = first.numbersOf(program);
    List<int> timesOf(int? pid) => [
      for (final at in tsPackets(bytes, start))
        if (TsPacket(bytes, at) case final packet when packet.pid == pid)
          ?packet.time,
    ];
    int? numberOf(TsKind kind) =>
        program.tracks.where((track) => track.kind == kind).firstOrNull?.pid;
    // The track whose times the part goes by.
    var leads = numberOf(TsKind.picture);
    var times = timesOf(leads);
    final hasPicture = times.isNotEmpty;
    if (!hasPicture) {
      // Behind the first one a part may have sound alone, as the last one often
      // does.
      if (_first == null) throw JoinFault.noPicture;
      if (_hasUnknown(bytes, start, program)) throw JoinFault.broken;
      leads = numberOf(TsKind.sound);
      times = timesOf(leads);
      if (times.isEmpty) {
        // One that nobody can read has nothing in it either: it was opened with
        // a wrong key, or its tables are missing.
        final isEmpty =
            hasOwn ||
            tsPackets(bytes, start).every((at) => TsPacket(bytes, at).isGap);
        return isEmpty ? _nothing : throw JoinFault.broken;
      }
    }
    // All of the film would be silent, although there is sound from here on.
    if (_sounds.isEmpty &&
        !first.program.tracks.any((it) => it.kind == TsKind.sound) &&
        program.tracks.any(
          (it) => it.kind == TsKind.sound && timesOf(it.pid).isNotEmpty,
        )) {
      throw JoinFault.anotherFormat;
    }
    _throwWhenSilent();
    // From here on nothing goes wrong any more.
    _first = first;
    final before = _stretch;
    _setClock(part, times.first);

    final out = GrowingBytes(bytes.length + bytes.length ~/ 8);
    final offsets = <int, int>{};
    for (final at in tsPackets(bytes, start)) {
      final packet = TsPacket(bytes, at);
      final pid = packet.pid;
      if (pid == leads && _sounds.isNotEmpty) {
        if (packet.time case final time?) _putSound(out, time + _shift);
      }
      if (pid == 0 || pid == program.pid) {
        if (!packet.isFirst) continue;
        _putTable(
          out,
          pid == 0 ? 0 : first.program.pid,
          pid == 0 ? first.program.list : _tracksTable(first),
        );
        continue;
      }
      final to = numbers[pid];
      if (to == null) continue;
      final put = _put(out, bytes.cut(at, at + tsPacketLength), to, by: _shift);
      // The part counts by itself, with its doubles and its gaps, and goes on
      // where the last one ended.
      final offset = offsets[pid] ??= switch (_counters[to]) {
        null => 0,
        final last => last + (put.hasBody ? 1 : 0) - put.counter,
      };
      put.counter += offset;
      _counters[to] = put.counter;
    }
    if (hasPicture && times.length > 1) {
      final step = (times.last - times[times.length - 2]) % tsClock;
      if (step < _jump) _step = step;
    }
    final end = (times.last + (hasPicture ? _step : 0)) % tsClock;
    // Sound alone can end before the picture did.
    if (hasPicture || _stretch != before || tsLater(end, _end!) > 0) _end = end;
    _putSound(out, _end! + _shift);
    for (final sound in _sounds) {
      sound.look(_end! + _shift);
    }
    return (
      bytes: out.take(),
      place: (length: out.length, time: 0, isKey: true),
    );
  });

  /// The bytes of [part], where its first packet begins, and the tables that it
  /// is read by. Where it [hasOwn] none, those of its header stand in front, and
  /// so in the file.
  static ({Uint8List bytes, int start, TsProgram? own, bool hasOwn}) _read(
    StreamPart part,
  ) {
    final bytes = part.bytes;
    final start = tsStart(bytes);
    if (start == bytes.length) throw JoinFault.broken;
    final own = TsProgram.of(bytes, start);
    final head = part.head;
    if (own != null || head == null) {
      return (bytes: bytes, start: start, own: own, hasOwn: own != null);
    }
    final all =
        (BytesBuilder(copy: false)
              ..add(head)
              ..add(bytes.cut(start)))
            .takeBytes();
    return (bytes: all, start: 0, own: TsProgram.of(all, 0), hasOwn: false);
  }

  /// Whether a stretch of a track begins in [bytes] that [program] doesn't name:
  /// then the tables are those of other parts.
  static bool _hasUnknown(Uint8List bytes, int start, TsProgram program) {
    final known = {for (final track in program.tracks) track.pid};
    return tsPackets(bytes, start).any((at) {
      final packet = TsPacket(bytes, at);
      return packet.time != null && !known.contains(packet.pid);
    });
  }

  static final JoinedPart _nothing = (
    bytes: Uint8List(0),
    place: (length: 0, time: 0, isKey: false),
  );

  /// Puts the times of [part], which begins at [time], on the file's clock.
  void _setClock(StreamPart part, int time) {
    final end = _end;
    final stretch = stretchOf(
      part.stretch,
      last: _stretch,
      isAfterJump:
          end != null &&
          _isJump(time, part.at, (begin: _begin, at: _at, end: end)),
    );
    _begin = time;
    _at = _ticks(part.at);
    if (stretch == _stretch) return;
    if (end == null) {
      // No player goes on where the clock begins anew in the middle of a file.
      _shift = time + _length > tsClock ? (_tenSeconds - time) % tsClock : 0;
      _from = stretch;
    } else {
      final shift = (end + _ticks(part.gap) + _shift - time) % tsClock;
      if (tsLater(shift, _shift).abs() > _alike) _from = stretch;
      _shift = shift;
    }
    _lead = (time - _ticks(part.at)) % tsClock;
    _stretch = stretch;
  }

  /// Ends a film that would go on in silence although there is sound for it.
  void _throwWhenSilent() {
    final end = _end;
    if (end == null) return;
    if (_sounds.any((sound) => sound.isLost(end + _shift))) {
      throw JoinFault.lostSound;
    }
  }

  static const int _tenSeconds = 10 * 90000;

  /// Writes [packet] with the number [pid] and its times moved [by] so much, and
  /// gives it back where it stands.
  TsPacket _put(
    GrowingBytes out,
    Uint8List packet,
    int pid, {
    required int by,
  }) {
    final at = out.add(packet);
    return TsPacket(out.data, at)
      ..shift(by)
      ..pid = pid;
  }

  void _count(TsPacket packet) {
    final last = _counters[packet.pid] ?? 15;
    packet.counter = last + (packet.hasBody ? 1 : 0);
    _counters[packet.pid] = packet.counter;
  }

  void _putTable(GrowingBytes out, int pid, Uint8List table) {
    const room = tsPacketLength - 4;
    final length = 1 + table.length;
    final body = Uint8List(length + -length % room)
      ..fillRange(length, length + -length % room, 0xFF)
      ..setRange(1, length, table);
    final at = out.add(tsPacketsOf(pid, body));
    for (var k = at; k < out.length; k += tsPacketLength) {
      _count(TsPacket(out.data, k));
    }
  }

  /// The table of tracks: the first part's, with the sound lists' behind it.
  Uint8List _tracksTable(_First first) {
    final table = BytesBuilder()..add(first.program.head);
    void add(TsTrack track, int pid, List<int> says) => table
      ..add([track.type, 0xE0 | pid >> 8, pid & 0xFF])
      ..add([0xF0 | says.length >> 8, says.length & 0xFF])
      ..add(says);
    for (final track in first.program.tracks) {
      add(track, track.pid, track.says);
    }
    for (final (k, sound) in _sounds.indexed) {
      final language = _languages[k];
      add(sound.track, first.sounds[k], [
        // The list knows the language better than the part.
        if (language != null && language.length == 3) ...[
          ...[_language, 4, ...language.codeUnits, 0],
          ...sound.track.saysWithout(_language),
        ] else
          ...sound.track.says,
      ]);
    }
    final all = table.takeBytes();
    all.put16(1, 0xB000 | all.length + 1);
    return (BytesBuilder()
          ..add(all)
          ..add(Uint8List(4)..put32(0, tsCheck(all))))
        .takeBytes();
  }

  // -- The sound beside it ---------------------------------------------------

  @override
  bool addSound(int track, int index, StreamPart part) => onBytes(() {
    final sound = _sounds[track];
    final (track: what, :units, :rest, :hasClock) = _unitsOf(part);
    // A track is of one kind from its beginning to its end.
    if (sound.isKnown && what.type != sound.track.type) {
      throw JoinFault.anotherFormat;
    }
    if (sound.bytes > 0 && sound.bytes + part.bytes.length > waitingMost) {
      throw JoinFault.lostSound;
    }
    final last = sound.came;
    final isNext =
        last != null &&
        last.part == index - 1 &&
        last.stretch >> 16 == part.stretch &&
        part.gap == Duration.zero;
    final _Begin begin;
    if (hasClock) {
      begin = (at: 0, isByList: false);
    } else if (last == null && index == sound.part && sound.begin != null) {
      // It comes again, after a kill.
      begin = sound.begin!;
    } else if (isNext) {
      begin = (at: last.when.end, isByList: last.isByList);
    } else {
      begin = (at: _ticks(part.at), isByList: true);
    }
    final stretch = stretchOf(
      part.stretch,
      last: last?.stretch ?? sound.stretch,
      isAfterJump:
          hasClock &&
          last != null &&
          _isJump(units.first.time, part.at, last.when),
    );
    if (!sound.isKnown) sound.track = what;
    void add(int time, int length, Uint8List packets) {
      final piece = _Piece(
        part: index,
        begin: begin,
        stretch: stretch,
        time: time,
        length: length,
        packets: packets,
      );
      if (sound.isNew(piece)) sound.add(piece);
    }

    // What goes on from the part before stands behind that one's last piece.
    if (rest.isNotEmpty && isNext && last.stretch == stretch) {
      add(last.time + 1, 0, rest);
    }
    for (final (:time, :length, :packets) in units) {
      add((begin.at + time) % tsClock, length, packets);
    }
    final (:time, :length, packets: _) = units.last;
    sound.came = (
      part: index,
      stretch: stretch,
      time: (begin.at + time) % tsClock,
      when: (
        begin: (begin.at + units.first.time) % tsClock,
        at: _ticks(part.at),
        end: (begin.at + time + length) % tsClock,
      ),
      isByList: begin.isByList,
    );
    return hasClock;
  });

  /// Writes all sound of the picture's stretch that comes before [time], on the
  /// file's clock.
  void _putSound(GrowingBytes out, int time) {
    while (true) {
      _Sound? next;
      int? pid;
      var least = 0;
      for (final (k, sound) in _sounds.indexed) {
        sound.dropBefore(_from);
        final first = sound.waiting.firstOrNull;
        if (first == null || first.stretch > _stretch!) continue;
        final later = tsLater(first.time + _byOf(first), time);
        if (later < least) {
          least = later;
          next = sound;
          pid = _first!.sounds[k];
        }
      }
      if (next == null) return;
      final piece = next.take();
      // Without a clock the packets count from the beginning of their part.
      final by = _byOf(piece) + piece.begin.at;
      for (var at = 0; at < piece.packets.length; at += tsPacketLength) {
        final packet = piece.packets.cut(at, at + tsPacketLength);
        _count(_put(out, packet, pid!, by: by));
      }
    }
  }

  /// What brings the time of [piece] onto the file's clock.
  int _byOf(_Piece piece) => _shift + (piece.begin.isByList ? _lead : 0);

  /// What the sound part [part] is, and its pieces with their times.
  static _Units _unitsOf(StreamPart part) {
    final bytes = part.bytes;
    final isPlain =
        bytes.has(_id3, 0) || bytes[0] == 0xFF || bytes.has(_ac3, 0);
    final all = isPlain ? _ofAdts(bytes) : _ofPackets(part);
    if (all.units.isEmpty) throw JoinFault.broken;
    return all;
  }

  static _Units _ofPackets(StreamPart part) {
    final (:bytes, :start, :own, hasOwn: _) = _read(part);
    final track = own?.tracks
        .where((track) => track.kind == TsKind.sound)
        .firstOrNull;
    if (track == null) throw JoinFault.broken;
    final found = <({int time, Uint8List packets})>[];
    // One room for all: each piece keeps no more than it has.
    final kept = GrowingBytes();
    var rest = Uint8List(0);
    int? time;
    void end() {
      final packets = kept.takeCopy();
      if (time case final time?) {
        found.add((time: time, packets: packets));
      } else {
        rest = packets;
      }
    }

    for (final at in tsPackets(bytes, start)) {
      final packet = TsPacket(bytes, at);
      if (packet.pid != track.pid) continue;
      if (packet.isFirst) {
        if (packet.time case final begins?) {
          end();
          time = begins;
        }
      }
      kept.add(bytes.cut(at, at + tsPacketLength));
    }
    end();
    var length = 0;
    return (
      track: track,
      units: [
        for (final (k, (:time, :packets)) in found.indexed)
          (
            time: time,
            length: length = k + 1 == found.length
                ? length
                : tsLater(found[k + 1].time, time).clamp(0, _jump),
            packets: packets,
          ),
      ],
      rest: rest,
      hasClock: true,
    );
  }

  /// Plain AAC frames, eight of them to a piece. The time of the first stands in
  /// a tag in front. Without that they count from 0.
  static _Units _ofAdts(Uint8List bytes) {
    var at = 0;
    int? said;
    while (bytes.has(_id3, at)) {
      final size =
          bytes[at + 6] << 21 |
          bytes[at + 7] << 14 |
          bytes[at + 8] << 7 |
          bytes[at + 9];
      // It can claim more than there is.
      final end = math.min(at + 10 + size, bytes.length);
      for (var i = at; i < end; i++) {
        if (bytes.has(_timeTag, i)) {
          said = bytes.u64(i + _timeTag.length) % tsClock;
          break;
        }
      }
      at = end;
    }
    // AC-3 and MP3 can come like this too, but nothing here makes pieces of
    // them. Read as AAC they would be noise.
    if (bytes.has(_ac3, at) || bytes[at] == 0xFF && bytes[at + 1] & 6 != 0) {
      throw JoinFault.anotherFormat;
    }
    final begins = said ?? 0;
    final frames = <({int time, Uint8List bytes})>[];
    var count = 0;
    var end = begins;
    while (at + 7 <= bytes.length) {
      if (bytes[at] != 0xFF || bytes[at + 1] & 0xF6 != 0xF0) {
        at++;
        continue;
      }
      final size =
          (bytes[at + 3] & 3) << 11 | bytes[at + 4] << 3 | bytes[at + 5] >> 5;
      if (size < 7 || frames.length == samplesMost) throw JoinFault.broken;
      final rate = _rates[bytes[at + 2] >> 2 & 15];
      frames.add((
        time: begins + count * 1024 * 90000 ~/ rate,
        bytes: bytes.cut(at, at + size),
      ));
      count += (bytes[at + 6] & 3) + 1;
      end = begins + count * 1024 * 90000 ~/ rate;
      at += size;
    }
    return (
      track: _adts,
      units: [
        for (var k = 0; k < frames.length; k += 8)
          (
            time: frames[k].time % tsClock,
            length:
                (k + 8 < frames.length ? frames[k + 8].time : end) -
                frames[k].time,
            packets: _pieceOf(frames[k].time, [
              for (final frame in frames.skip(k).take(8)) frame.bytes,
            ]),
          ),
      ],
      rest: Uint8List(0),
      hasClock: said != null,
    );
  }

  static Uint8List _pieceOf(int time, List<Uint8List> frames) {
    final length = frames.fold(0, (sum, it) => sum + it.length);
    final head = Uint8List.fromList(const [
      ...[0, 0, 1, 0xC0, 0, 0, 0x84, 0x80, 5],
      ...[0x21, 0, 1, 0, 1],
    ])..put16(4, length + 8);
    putTsTime(head, 9, time);
    final body = BytesBuilder(copy: false)..add(head);
    frames.forEach(body.add);
    return tsPacketsOf(0, body.takeBytes());
  }

  /// The descriptor of a language.
  static const int _language = 0x0A;

  static final TsTrack _adts = TsTrack(0x0F, 0, Uint8List(0));
  static final List<int> _id3 = 'ID3'.codeUnits;
  static const List<int> _ac3 = [0x0B, 0x77];
  static final List<int> _timeTag = [
    ...'com.apple.streaming.transportStreamTimestamp'.codeUnits,
    0,
  ];
  static const List<int> _rates = [
    ...[96000, 88200, 64000, 48000, 44100, 32000, 24000],
    ...[22050, 16000, 12000, 11025, 8000, 7350],
  ];

  @override
  JoinedEnd finish(Iterable<JoinedPlace> parts) {
    final out = GrowingBytes();
    // Half a second of sound may stand behind the last picture.
    if (_end case final end?) {
      _putSound(out, end + _shift + 45000);
      if (_sounds.any((sound) => sound.isLostAtEnd(_stretch!))) {
        throw JoinFault.lostSound;
      }
    }
    return (tail: out.take(), fill: const []);
  }
}

/// The first part's tracks, and the numbers of those that come beside them.
final class _First {
  _First(this.program, {required int sounds})
    : sounds = _free(program, sounds).toList();

  _First._(this.program, this.sounds);

  factory _First.fromPlain(Object plain) {
    final from = PlainReader(plain);
    Uint8List bytes(String name) =>
        Uint8List.fromList(from.read<List<Object?>>(name).cast<int>());
    return _First._(
      TsProgram(
        pid: from.read('pid'),
        clockPid: from.read('clock'),
        tracks: [
          for (final track in from.read<List<Object?>>('tracks'))
            TsTrack.fromPlain(track),
        ],
        list: bytes('list'),
        head: bytes('head'),
      ),
      from.read<List<Object?>>('sounds').cast<int>().toList(),
    );
  }

  final TsProgram program;

  /// The number of each sound list's track.
  final List<int> sounds;

  static Iterable<int> _free(TsProgram program, int count) {
    final used = {
      program.pid,
      program.clockPid,
      for (final track in program.tracks) track.pid,
    };
    final last = used.reduce((a, b) => a > b ? a : b);
    return [
      for (var pid = last + 1; pid < 0x1F00; pid++) pid,
      for (var pid = 0x20; pid < last; pid++)
        if (!used.contains(pid)) pid,
    ].take(count);
  }

  /// Which number each track of another part gets in the file: that of the same
  /// type and language, else that of the same type. One that the first part
  /// didn't have is left out.
  Map<int, int> numbersOf(TsProgram part) {
    final left = [...program.tracks];
    final others = [...part.tracks];
    final numbers = <int, int>{0x11: 0x11};
    void pair(bool Function(TsTrack one, TsTrack other) isSame) =>
        others.removeWhere((track) {
          final same = left.where((it) => isSame(it, track)).firstOrNull;
          if (same == null) return false;
          left.remove(same);
          numbers[track.pid] = same.pid;
          return true;
        });
    pair((a, b) => a.type == b.type && a.language == b.language);
    pair((a, b) => a.type == b.type);
    final isOther = others.any(
      (track) =>
          track.kind != TsKind.other && left.any((it) => it.kind == track.kind),
    );
    if (isOther) throw JoinFault.anotherFormat;
    // The clock can have a number of its own.
    numbers.putIfAbsent(part.clockPid, () => program.clockPid);
    return numbers;
  }

  Map<String, Object?> toPlain() => {
    'pid': program.pid,
    'clock': program.clockPid,
    'tracks': [for (final track in program.tracks) track.toPlain()],
    'list': [...program.list],
    'head': [...program.head],
    'sounds': sounds,
  };
}

/// What a part of sound is, and its pieces, by their times. [rest] are the
/// packets in front of them, which belong to the last piece of the part before.
typedef _Units = ({
  TsTrack track,
  List<({int time, int length, Uint8List packets})> units,
  Uint8List rest,
  bool hasClock,
});

/// When a part began, by its clock and by its list, and when it ended.
typedef _Last = ({int begin, int at, int end});

/// Where a part without a clock begins, else 0. That is by its list until one
/// with a clock has come.
typedef _Begin = ({int at, bool isByList});

/// A piece of sound: a few packets with one time in front.
final class _Piece {
  const _Piece({
    required this.part,
    required this.begin,
    required this.stretch,
    required this.time,
    required this.length,
    required this.packets,
  });

  final int part;
  final _Begin begin;
  final int stretch;
  final int time;
  final int length;
  final Uint8List packets;
}

/// One list of sound: what of it is in the file, and what waits for its picture.
final class _Sound {
  _Sound();

  _Sound.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    part = from.read('part');
    stretch = from.maybe('stretch');
    time = from.maybe('time');
    begin = switch (from.maybe<int>('begin')) {
      null => null,
      final at => (at: at, isByList: from.read('isByList')),
    };
    track = TsTrack.fromPlain(from.read<Object>('track'));
  }

  /// The last piece that was written: of which part, and when it began.
  int part = 0;
  int? stretch;
  int? time;
  _Begin? begin;

  TsTrack track = TsJoiner._adts;

  /// Whether [track] is that of a part.
  bool get isKnown => stretch != null || came != null;

  /// The last piece of the last part that came. After a kill it comes again.
  ({int part, int stretch, int time, _Last when, bool isByList})? came;

  final Queue<_Piece> waiting = Queue();

  /// How much waits.
  int bytes = 0;

  /// How long that was which was dropped since something was written.
  int _dropped = 0;

  /// Since when, on the file's clock, the first that waits does so.
  int? _stuckSince;
  _Piece? _first;

  /// Whether [piece] isn't written yet.
  bool isNew(_Piece piece) {
    final last = stretch;
    if (last == null || piece.stretch != last) {
      return last == null || piece.stretch > last;
    }
    return tsLater(piece.time, time!) > 0;
  }

  void add(_Piece piece) {
    waiting.add(piece);
    bytes += piece.packets.length;
  }

  _Piece _remove() {
    final piece = waiting.removeFirst();
    bytes -= piece.packets.length;
    return piece;
  }

  /// The next one, to be written.
  _Piece take() {
    final piece = _remove();
    part = piece.part;
    stretch = piece.stretch;
    time = piece.time;
    begin = piece.begin;
    _dropped = 0;
    return piece;
  }

  /// Drops what the stretches before [from] had too much of.
  void dropBefore(int from) {
    while (waiting.isNotEmpty && waiting.first.stretch < from) {
      _dropped += _remove().length;
    }
  }

  /// Notes what waits when the picture is at [end].
  void look(int end) {
    final first = waiting.firstOrNull;
    if (!identical(first, _first)) _stuckSince = first == null ? null : end;
    _first = first;
  }

  /// Whether the film goes on in silence at [end] though there is sound.
  bool isLost(int end) =>
      _dropped > TsJoiner._ticks(droppedMost) ||
      _stuckSince != null &&
          tsLater(end, _stuckSince!) > TsJoiner._ticks(stuckMost);

  /// The same when nothing comes behind the stretch [last].
  bool isLostAtEnd(int last) =>
      waiting
          .where((piece) => piece.stretch > last)
          .fold(_dropped, (sum, piece) => sum + piece.length) >
      TsJoiner._ticks(droppedMost);

  Map<String, Object?> toPlain() => {
    'part': part,
    'stretch': ?stretch,
    'time': ?time,
    if (begin case (:final at, :final isByList)) ...{
      'begin': at,
      'isByList': isByList,
    },
    'track': track.toPlain(),
  };
}

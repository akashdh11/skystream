import 'dart:math' as math;
import 'dart:typed_data';

import 'byte_work.dart';
import 'joiner.dart';

/// A box of an mp4: from [start] to [end] in [of], and what it holds from [body]
/// on.
final class Mp4Box {
  const Mp4Box(this.of, this.type, this.start, this.body, this.end);

  final Uint8List of;
  final String type;
  final int start;
  final int body;
  final int end;

  /// What it holds.
  Uint8List get bytes => of.cut(body, end);

  /// All of it.
  Uint8List get whole => of.cut(start, end);

  Iterable<Mp4Box> get inside => mp4Boxes(of, body, end);

  /// The first box [type] in it, or null.
  Mp4Box? maybe(String type) =>
      inside.where((box) => box.type == type).firstOrNull;

  /// The box at the end of [path], each in the one before it. Without it the
  /// file is none that a player opens.
  Mp4Box at(List<String> path) => path.fold(
    this,
    (box, type) => box.maybe(type) ?? (throw JoinFault.broken),
  );
}

/// The boxes of [bytes] between [from] and [to], one after another. One that
/// ends behind [to] was cut.
Iterable<Mp4Box> mp4Boxes(Uint8List bytes, [int from = 0, int? to]) sync* {
  final end = to ?? bytes.length;
  var at = from;
  while (at + 8 <= end) {
    var length = bytes.u32(at);
    var head = 8;
    if (length == 1) {
      length = bytes.u64(at + 8);
      head = 16;
    } else if (length == 0) {
      length = end - at;
    }
    if (length < head || length > end - at) throw JoinFault.broken;
    yield Mp4Box(
      bytes,
      String.fromCharCodes(bytes.cut(at + 4, at + 8)),
      at,
      at + head,
      at + length,
    );
    at += length;
  }
}

/// [bytes] from its first box on: some sites hide a part behind a picture's
/// header. Throws when there is none.
Uint8List mp4Start(Uint8List bytes) {
  final last = math.min(bytes.length - 8, _hiddenMost);
  for (var at = 0; at <= last; at++) {
    if (_first.any((type) => bytes.has(type, at + 4))) return bytes.cut(at);
  }
  throw JoinFault.broken;
}

/// How far a part is looked through for its first box.
const int _hiddenMost = 64 * 1024;

final List<List<int>> _first = [
  for (final type in const [
    ...['ftyp', 'styp', 'moov', 'moof', 'sidx'],
    ...['emsg', 'prft', 'free', 'skip', 'mdat'],
  ])
    type.codeUnits,
];

/// A box of [type] with [parts] one after another.
Uint8List mp4Box(String type, List<Uint8List> parts) {
  final length = parts.fold(8, (sum, part) => sum + part.length);
  final box = Uint8List(length)
    ..put32(0, length)
    ..setRange(4, 8, type.codeUnits);
  var at = 8;
  for (final part in parts) {
    box.setRange(at, at += part.length, part);
  }
  return box;
}

/// Numbers of four bytes, one after another.
Uint8List mp4Numbers(List<int> numbers) {
  final bytes = Uint8List(4 * numbers.length);
  for (final (k, number) in numbers.indexed) {
    bytes.put32(4 * k, number);
  }
  return bytes;
}

/// What the header of an mp4's parts says.
final class Mp4Head {
  factory Mp4Head(Uint8List bytes) {
    final boxes = mp4Boxes(mp4Start(bytes)).toList();
    final movie =
        boxes.where((box) => box.type == 'moov').firstOrNull ??
        (throw JoinFault.broken);
    final scale = _scaleOf(movie.at(const ['mvhd']));
    final tracks = [
      for (final box in movie.inside)
        if (box.type == 'trak') box,
    ];
    if (tracks.length > _tracksMost) throw JoinFault.broken;
    return Mp4Head._(
      boxes.where((box) => box.type == 'ftyp').firstOrNull,
      movie,
      scale,
      [for (final track in tracks) Mp4Track._of(track, movie, scale)],
    );
  }

  /// No film has more. A header can claim any number of them.
  static const int _tracksMost = 64;

  const Mp4Head._(this.kind, this.movie, this.scale, this.tracks);

  final Mp4Box? kind;
  final Mp4Box movie;

  /// How many units a second has in the film's own length.
  final int scale;
  final List<Mp4Track> tracks;

  /// That of an `mvhd` or an `mdhd`.
  static int _scaleOf(Mp4Box box) => box.bytes.u32(box.bytes[0] == 0 ? 12 : 20);
}

/// A track, as a header has it, and what its parts leave out.
final class Mp4Track {
  Mp4Track._({
    required this.box,
    required this.id,
    required this.kind,
    required this.scale,
    required this.late,
    required this.format,
    required this.language,
    required this.usual,
  });

  factory Mp4Track._of(Mp4Box box, Mp4Box movie, int movieScale) {
    final media = box.at(const ['mdia']);
    final about = media.at(const ['mdhd']);
    final scale = Mp4Head._scaleOf(about);
    if (scale == 0 || movieScale == 0) throw JoinFault.broken;
    final head = box.at(const ['tkhd']).bytes;
    final id = head.u32(head[0] == 0 ? 12 : 20);
    final usual = movie
        .at(const ['mvex'])
        .inside
        .where((it) => it.type == 'trex' && it.bytes.u32(4) == id)
        .firstOrNull;
    if (usual == null) throw JoinFault.broken;
    final kind = String.fromCharCodes(
      media.at(const ['hdlr']).bytes.cut(8, 12),
    );
    return Mp4Track._(
      box: box,
      id: id,
      kind: kind,
      scale: scale,
      late: _lateOf(box, scale, movieScale),
      format: _formatOf(media.at(const ['minf', 'stbl', 'stsd']).bytes, kind),
      language: _languageOf(about.bytes),
      usual: usual.bytes,
    );
  }

  final Mp4Box box;
  final int id;
  final String kind;
  final int scale;

  /// How much later than their own times its samples are shown: what its list of
  /// edits says, which the file doesn't keep.
  final int late;

  /// What a decoder is made for. Two stretches can only be one track when it is
  /// the same.
  final String format;

  /// In three letters, or null when it names none.
  final String? language;

  /// The body of its `trex`: what holds for each sample that says nothing.
  final Uint8List usual;

  bool get isPicture => kind == 'vide';
  bool get isSound => kind == 'soun';

  static int _lateOf(Mp4Box box, int scale, int movieScale) {
    final edits = box.maybe('edts')?.maybe('elst')?.bytes;
    if (edits == null) return 0;
    final isLong = edits[0] != 0;
    var late = 0;
    for (var k = 0; k < edits.u32(4); k++) {
      final at = 8 + k * (isLong ? 20 : 12);
      final length = isLong ? edits.u64(at) : edits.u32(at);
      final from = isLong ? edits.u64(at + 8) : edits.i32(at + 4);
      if (from >= 0) return late - from;
      // An empty edit: nothing is shown for so long.
      late += inScale(length, from: movieScale, to: scale);
    }
    return late;
  }

  static String _formatOf(Uint8List samples, String kind) {
    final type = String.fromCharCodes(samples.cut(12, 16));
    if (type == 'encv' || type == 'enca') throw JoinFault.protected;
    var mark = 0xcbf29ce484222325;
    void add(Uint8List bytes) {
      for (final byte in bytes) {
        mark = (mark ^ byte) * 0x100000001b3;
      }
    }

    const start = 8;
    final end = start + samples.u32(start);
    if (kind == 'soun') {
      // How many channels, and how many samples a second.
      add(samples.cut(start + 24, start + 36));
      // Old files have a few numbers more in front of the boxes.
      final more = samples[0] != 0
          ? 0
          : switch (samples.u16(start + 16)) {
              1 => 16,
              2 => 36,
              _ => 0,
            };
      final esds = _boxesIn(
        samples,
        start + 36 + more,
        end,
      ).where((it) => it.type == 'esds').firstOrNull;
      if (esds != null) add(_decoderOf(esds.bytes));
      return '$type ${mark.toRadixString(16)}';
    }
    final boxes = _boxesIn(samples, start + _pictureHead, end);
    if (boxes.isEmpty) {
      add(samples);
    } else {
      // An encoder's guess at the bits a second may differ.
      add(samples.cut(start + 4, start + _pictureHead));
      for (final box in boxes.where((it) => it.type != 'btrt')) {
        add(box.whole);
      }
      add(samples.cut(end));
    }
    return '$type ${mark.toRadixString(16)}';
  }

  /// The boxes of an entry, or none when they can't be read: then what the entry
  /// says itself has to do.
  static List<Mp4Box> _boxesIn(Uint8List samples, int from, int to) {
    if (from >= to || to > samples.length) return const [];
    try {
      return mp4Boxes(samples, from, to).toList();
    } on JoinFault {
      return const [];
    }
  }

  /// How long a picture's entry is in front of its boxes.
  static const int _pictureHead = 86;

  /// Which kind of sound the box [esds] has a decoder made for: AAC as it is, or
  /// one of those that only store half of the pitches. What it says of the bits
  /// a second is left out.
  static Uint8List _decoderOf(Uint8List esds) {
    // Each piece has its tag, its length in groups of seven bits, and itself.
    var at = 4;
    bool enters(int tag) {
      if (at >= esds.length || esds[at] != tag) return false;
      at++;
      while (at < esds.length && esds[at++] & 0x80 != 0) {}
      return true;
    }

    if (!enters(3) || at + 3 > esds.length) return Uint8List(0);
    final says = esds[at + 2];
    at += 3;
    if (says & 0x80 != 0) at += 2;
    if (says & 0x40 != 0 && at < esds.length) at += 1 + esds[at];
    if (says & 0x20 != 0) at += 2;
    if (!enters(4) || at >= esds.length) return Uint8List(0);
    final type = esds[at];
    at += 13;
    if (!enters(5) || at + 2 > esds.length) return Uint8List.fromList([type]);
    // Its kind, its rate and its channels stand in the first 13 bits.
    return Uint8List.fromList([type, esds[at], esds[at + 1] & 0xF8]);
  }

  static String? _languageOf(Uint8List about) {
    final code = about.u16(about[0] == 0 ? 20 : 32);
    final letters = [
      for (final by in const [10, 5, 0]) (code >> by & 31) + 96,
    ];
    if (letters.any((it) => it < 97 || it > 122)) return null;
    final language = String.fromCharCodes(letters);
    return language == 'und' ? null : language;
  }
}

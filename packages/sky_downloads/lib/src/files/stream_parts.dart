import 'dart:math' as math;
import 'dart:typed_data';

import '../hls/hls_list.dart';
import '../plain.dart';
import 'versioned_file.dart';

/// A sound that lies beside the picture: its list, and its language in three
/// letters when that is known.
typedef StreamSound = ({String? language, HlsMedia list});

/// What a stream's lists have said, once they were read and chosen from: the
/// file `parts.json` of a download (plan 5D, R1). From then on it counts, and no
/// list is needed to go on.
///
/// It holds addresses, and with them tokens. Nothing here shows one in a text.
final class StreamParts {
  StreamParts({
    required this.link,
    required this.picture,
    this.sounds = const [],
    this.bandwidth,
    this.isCarriedOn = false,
    String? id,
  }) : id = id ?? _drawn();

  /// What stands in [plain]. One without a part isn't readable.
  factory StreamParts.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return StreamParts(
      id: from.read('id'),
      link: from.read('link'),
      picture: _mediaFrom(from.read<Object>('picture')),
      sounds: [
        for (final sound in from.read<List<Object?>>('sounds'))
          (
            language: PlainReader(sound).maybe('language'),
            list: _mediaFrom(PlainReader(sound).read<Object>('list')),
          ),
      ],
      bandwidth: from.maybeCount('bandwidth'),
      isCarriedOn: from.maybe('isCarriedOn') ?? false,
    );
  }

  /// The version this app writes, and the newest it can read.
  static const int version = 1;

  /// What stands in [bytes], the ones of a `parts.json`.
  static FileRead<StreamParts> read(Uint8List? bytes) =>
      readVersioned(bytes, version: version, read: StreamParts.fromPlain);

  /// By what the journal knows this very list again. Another reading of the same
  /// link has another one.
  final String id;

  /// The mark of the link that it came from (`Recipe.linkMark`).
  final String link;

  final HlsMedia picture;

  /// The sound to fetch beside the picture, the first one first.
  final List<StreamSound> sounds;

  /// How many bits a second the list says that picture and sound have.
  final int? bandwidth;

  /// Whether the file was begun with the parts of another link.
  final bool isCarriedOn;

  /// Whether the parts have a header, as those of an mp4 do. A transport
  /// stream's can have one too, which only the header itself shows.
  bool get isMp4 => picture.parts.first.head != null;

  /// How long the film plays.
  late final Duration length = picture.length;

  /// How large the film is about, by what its lists say. Null when they say
  /// neither how fast it runs nor how long each part is.
  late final int? sizeGuess = switch (meantBits(bandwidth)) {
    // A list can claim days for each of its parts.
    final bits? => (bits / 8 * length.inMilliseconds / 1000).floor(),
    null => _rangesTogether,
  };

  int? get _rangesTogether {
    var sum = 0;
    for (final list in [picture, for (final sound in sounds) sound.list]) {
      for (final part in list.parts) {
        final range = part.range;
        if (range == null) return null;
        sum += range.length;
        if (sum > 1 << 50) return null;
      }
    }
    return sum;
  }

  /// Whether [other] cuts the same film in the same way, so that a file can go
  /// on with its parts: as many, each of which plays as long, with the same
  /// breaks between them and the sounds in the same languages. Lists round
  /// their times.
  bool cutsLike(StreamParts other) =>
      isMp4 == other.isMp4 &&
      sounds.length == other.sounds.length &&
      _isLike(picture, other.picture) &&
      [
        for (final (k, sound) in sounds.indexed)
          sound.language == other.sounds[k].language &&
              _isLike(sound.list, other.sounds[k].list),
      ].every((isSame) => isSame);

  static bool _isLike(HlsMedia a, HlsMedia b) {
    if (a.parts.length != b.parts.length) return false;
    for (var k = 0; k < a.parts.length; k++) {
      final one = a.parts[k], other = b.parts[k];
      if (one.isAfterBreak != other.isAfterBreak ||
          (one.gap - other.gap).abs() > _rounded ||
          (one.time - other.time).abs() > _rounded) {
        return false;
      }
    }
    return true;
  }

  /// The same parts, for a file that was begun with those of [before].
  StreamParts after(StreamParts before) => countedAs(
    before.id,
    isCarriedOn: before.isCarriedOn || before.link != link,
  );

  /// The same parts, for a file of their own.
  StreamParts begunAnew() => countedAs(_drawn());

  /// The same parts, as those that the journal counts by [id].
  StreamParts countedAs(String id, {bool isCarriedOn = false}) => StreamParts(
    id: id,
    link: link,
    picture: picture,
    sounds: sounds,
    bandwidth: bandwidth,
    isCarriedOn: isCarriedOn,
  );

  static const Duration _rounded = Duration(milliseconds: 50);

  /// The file's bytes.
  Uint8List toBytes() => versionedBytes(version, {
    'id': id,
    'link': link,
    'picture': _plainOf(picture),
    'sounds': [
      for (final (:language, :list) in sounds)
        {'language': ?language, 'list': _plainOf(list)},
    ],
    'bandwidth': ?bandwidth,
    if (isCarriedOn) 'isCarriedOn': true,
  });

  static String _drawn() {
    final source = math.Random.secure();
    return [for (var i = 0; i < 16; i++) source.nextInt(16).toRadixString(16)]
        .join();
  }

  @override
  String toString() =>
      'StreamParts(${picture.parts.length} parts, ${sounds.length} sounds)';
}

// -- A list as plain values ---------------------------------------------------
//
// A film has thousands of parts, and their addresses begin alike. So what they
// have in common stands once, and so do the keys and the headers.

Map<String, Object?> _plainOf(HlsMedia list) {
  final parts = list.parts;
  final start = _commonStart([for (final part in parts) '${part.address}']);
  final keys = _Once<String>();
  final heads = _Once<HlsHead>();
  return {
    'start': start,
    'parts': [
      for (final part in parts)
        [
          '${part.address}'.substring(start.length),
          part.time.inMicroseconds,
          part.gap.inMicroseconds,
          if (part.isAfterBreak) 1 else 0,
          if (part.head case final head?) heads.of(head) else null,
          _lockPlain(part.lock, keys),
          _rangePlain(part.range),
        ],
    ],
    'heads': [
      for (final head in heads.all)
        [
          '${head.address}',
          _lockPlain(head.lock, keys),
          _rangePlain(head.range),
        ],
    ],
    // Behind the others, which are still naming some.
    'keys': keys.all,
  };
}

HlsMedia _mediaFrom(Object? plain) {
  final from = PlainReader(plain);
  final start = from.read<String>('start');
  final keys = [
    for (final key in from.read<List<Object?>>('keys'))
      if (key is String) _addressFrom(key) else throw const NotReadable(),
  ];
  final heads = [
    for (final head in from.read<List<Object?>>('heads'))
      switch (head) {
        [final String address, final lock, final range] => HlsHead(
          _addressFrom(address),
          lock: _lockFrom(lock, keys),
          range: _rangeFrom(range),
        ),
        _ => throw const NotReadable(),
      },
  ];
  final parts = [
    for (final part in from.read<List<Object?>>('parts'))
      switch (part) {
        [
          final String rest,
          final int time,
          final int gap,
          final int isAfterBreak,
          final int? head,
          final lock,
          final range,
        ]
            when time >= 0 &&
                gap >= 0 &&
                (head == null || head >= 0 && head < heads.length) =>
          HlsPart(
            _addressFrom('$start$rest'),
            time: Duration(microseconds: time),
            gap: Duration(microseconds: gap),
            isAfterBreak: isAfterBreak == 1,
            head: head == null ? null : heads[head],
            lock: _lockFrom(lock, keys),
            range: _rangeFrom(range),
          ),
        _ => throw const NotReadable(),
      },
  ];
  if (parts.isEmpty) throw const NotReadable();
  return HlsMedia(parts: parts, isWhole: true);
}

String _commonStart(List<String> all) {
  var end = all.first.length;
  for (final one in all) {
    end = math.min(end, one.length);
    for (var i = 0; i < end; i++) {
      if (one.codeUnitAt(i) != all.first.codeUnitAt(i)) {
        end = i;
        break;
      }
    }
  }
  return all.first.substring(0, end);
}

/// Values that each stand once, by their number.
final class _Once<T extends Object> {
  final Map<T, int> _numbers = {};

  int of(T value) => _numbers[value] ??= _numbers.length;

  List<T> get all => [..._numbers.keys];
}

Uri _addressFrom(String text) {
  try {
    return Uri.parse(text);
  } on FormatException {
    // Its text would show the address.
    throw const NotReadable();
  }
}

List<Object?>? _lockPlain(HlsLock? lock, _Once<String> keys) => lock == null
    ? null
    : [
        keys.of('${lock.key}'),
        [for (final byte in lock.start!) byte.toRadixString(16).padLeft(2, '0')]
            .join(),
      ];

HlsLock? _lockFrom(Object? plain, List<Uri> keys) {
  switch (plain) {
    case null:
      return null;
    case [final int key, final String start]
        when key >= 0 && key < keys.length && _start.hasMatch(start):
      return HlsLock.key(
        keys[key],
        Uint8List.fromList([
          for (var i = 0; i < 32; i += 2)
            int.parse(start.substring(i, i + 2), radix: 16),
        ]),
      );
    case _:
      throw const NotReadable();
  }
}

final RegExp _start = RegExp(r'^[0-9a-f]{32}$');

List<int>? _rangePlain(HlsRange? range) =>
    range == null ? null : [range.from, range.length];

HlsRange? _rangeFrom(Object? plain) => switch (plain) {
  null => null,
  [final int from, final int length] when from >= 0 && length > 0 => (
    from: from,
    length: length,
  ),
  _ => throw const NotReadable(),
};

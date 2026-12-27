import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';

/// What an HLS list says, as far as saving a film needs it (plan 5D, R1).
///
/// It holds addresses, and with them tokens. Nothing here shows one in a text.
@immutable
sealed class HlsList {
  const HlsList();
}

/// A list of lists: one film in several sizes, and what goes with it.
final class HlsMaster extends HlsList {
  const HlsMaster({
    required this.pictures,
    required this.tracks,
    this.hasLostSound = false,
  });

  /// The sizes there are, as the list has them. Never empty.
  final List<HlsPicture> pictures;

  /// Sound and subtitles that the list names, also those that lie inside the
  /// picture's own parts.
  final List<HlsTrack> tracks;

  /// Whether it names sound at an address that nobody can ask. It isn't among
  /// the [tracks].
  final bool hasLostSound;

  @override
  String toString() =>
      'HlsMaster(${pictures.length} pictures, ${tracks.length} tracks)';
}

/// One size of a film. Some are sound alone ([hasPicture]).
final class HlsPicture {
  const HlsPicture(
    this.address, {
    this.bandwidth,
    this.average,
    this.width,
    this.height,
    this.codecs,
    this.sound,
    this.subtitles,
  });

  final Uri address;

  /// Bits a second at most, or null when the list doesn't say it.
  final int? bandwidth;

  /// Bits a second over the whole film, or null when the list doesn't say it.
  final int? average;
  final int? width;
  final int? height;

  /// The formats, as the list writes them: `avc1.640028,mp4a.40.2`.
  final String? codecs;

  /// The groups of [HlsMaster.tracks] that belong to it.
  final String? sound;
  final String? subtitles;

  /// Whether there is anything to see. A list that says nothing of it is
  /// believed.
  bool get hasPicture {
    if (height != null || codecs == null) return true;
    return codecs!
        .split(',')
        .any((codec) => _pictureCodec.hasMatch(codec.trim().toLowerCase()));
  }

  static final RegExp _pictureCodec = RegExp(
    '^(avc|hvc|hev|dvh|dva|dav|av01|vp0?[89]|mp4v|theora)',
  );

  @override
  String toString() => 'HlsPicture($width x $height, $bandwidth)';
}

enum HlsTrackKind { sound, subtitles }

/// Sound or subtitles beside the picture.
final class HlsTrack {
  const HlsTrack(
    this.kind, {
    required this.group,
    required this.name,
    this.language,
    this.address,
    this.isDefault = false,
    this.isForced = false,
    this.isDescribed = false,
  });

  final HlsTrackKind kind;

  /// Its group, empty for sound that is in none.
  final String group;
  final String name;

  /// As the list writes it: `en`, `eng`, `pt-BR`.
  final String? language;

  /// The track's own list. Null when it lies inside the picture's parts.
  final Uri? address;
  final bool isDefault;
  final bool isForced;

  /// Whether somebody in it tells what the picture shows, for those who can't
  /// see it.
  final bool isDescribed;

  @override
  String toString() => 'HlsTrack(${kind.name}, $language)';
}

/// The parts of one track, in the order of the film.
final class HlsMedia extends HlsList {
  const HlsMedia({
    required this.parts,
    required this.isWhole,
    this.isKeyFramesOnly = false,
  });

  final List<HlsPart> parts;

  /// Whether no more parts come. A stream that still goes on isn't.
  final bool isWhole;

  /// Whether it only has the pictures for a seek bar.
  final bool isKeyFramesOnly;

  /// How long its parts play.
  Duration get length =>
      parts.fold(Duration.zero, (sum, part) => sum + part.time);

  /// How far its clock goes: the same with what is missing in between.
  Duration get reach => parts.fold(length, (sum, part) => sum + part.gap);

  @override
  String toString() => 'HlsMedia(${parts.length} parts, $length)';
}

/// One part.
final class HlsPart {
  const HlsPart(
    this.address, {
    required this.time,
    this.gap = Duration.zero,
    this.range,
    this.lock,
    this.head,
    this.isAfterBreak = false,
  });

  final Uri address;

  /// How long it plays, by the list.
  final Duration time;

  /// How much of the film is missing in front of it, by the list.
  final Duration gap;

  /// The stretch of the file it is, or null for all of it.
  final HlsRange? range;

  /// What it is locked with, or null when it is open.
  final HlsLock? lock;

  /// The header that it needs in front, in an mp4.
  final HlsHead? head;

  /// Whether the list says that the film's clock or its tracks can begin anew
  /// here. They don't behind a mere [gap].
  final bool isAfterBreak;

  @override
  String toString() => 'HlsPart($time)';
}

/// A stretch of a file: [length] bytes from [from] on.
typedef HlsRange = ({int from, int length});

/// The header of an mp4's parts.
final class HlsHead {
  const HlsHead(this.address, {this.range, this.lock});

  final Uri address;
  final HlsRange? range;
  final HlsLock? lock;

  /// Two parts often have the same one.
  @override
  bool operator ==(Object other) =>
      other is HlsHead &&
      other.address == address &&
      other.range == range &&
      other.lock == lock;

  @override
  int get hashCode => Object.hash(address, range, lock);

  @override
  String toString() => 'HlsHead';
}

/// What a part is locked with.
final class HlsLock {
  const HlsLock.key(Uri this.key, Uint8List this.start) : isOpenable = true;

  /// A way that only the players of the big shops can open, or one that nobody
  /// here knows.
  const HlsLock.protected() : key = null, start = null, isOpenable = false;

  /// Where the key is: http, https, or `data:` with the key itself.
  final Uri? key;

  /// The start vector, 16 bytes.
  final Uint8List? start;

  /// Whether it is plain AES-128, whose key any player fetches.
  final bool isOpenable;

  @override
  bool operator ==(Object other) =>
      other is HlsLock &&
      other.key == key &&
      other.isOpenable == isOpenable &&
      _areSame(other.start, start);

  static bool _areSame(Uint8List? a, Uint8List? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(key, isOpenable, start?.last);

  @override
  String toString() => 'HlsLock(${isOpenable ? 'AES-128' : 'protected'})';
}

/// Why a text is no list that can be used.
enum HlsFault implements Exception {
  /// Something else, mostly a web page.
  noList,

  /// Longer than any film's: it was made to hurt, or it isn't a film.
  tooLong,

  /// It has nothing in it, or an address that leads nowhere.
  broken,
}

/// The most that a list may be: bytes of text, one line of it that has an
/// address, and parts.
const int hlsBytesMost = 8 * 1024 * 1024;
const int hlsLineMost = 16 * 1024;
const int hlsPartsMost = 30000;

/// The most that the addresses of its parts may take, when each of them begins
/// as the list's own does.
const int _addressesMost = 64 * 1024 * 1024;

/// In how many ways a film is locked at once. Each part looks at all of them.
const int _waysMost = 16;

/// How many pictures, sounds and subtitles a list may offer.
const int _choicesMost = 2000;

/// Reads an HLS list, or throws an [HlsFault]. [base] is where it came from,
/// after all redirects.
///
/// With [takesQuery] an address without a query of its own takes over the
/// [base]'s, where that says so.
///
/// Sites write them by hand, and players forgive much. So does this: only what
/// would make another film is a fault. What it doesn't know it passes over.
HlsList readHls(
  String text,
  Uri base, {
  bool Function(Uri address)? takesQuery,
}) {
  if (text.length > hlsBytesMost) throw HlsFault.tooLong;
  final lines = [
    for (final line in text.split(_lineEnd))
      if (line.trim() case final line when line.isNotEmpty) line,
  ];
  // Some forget the very first line, `#EXTM3U`.
  if (lines.isEmpty || !lines.first.startsWith('#EXT')) {
    throw HlsFault.noList;
  }
  final isTooLong = lines.any(
    (line) =>
        line.length > hlsLineMost &&
        (!line.startsWith('#') || _addressed.any(line.startsWith)),
  );
  // An address can take over all of the list's own, its query only so.
  final own = takesQuery == null ? base.replace(query: '') : base;
  final inherited = '${own.replace(fragment: '')}'.length;
  if (isTooLong || inherited * lines.length > _addressesMost) {
    throw HlsFault.tooLong;
  }
  // Its names would have to be put into the addresses, or they lead elsewhere.
  if (lines.any((line) => line.startsWith('#EXT-X-DEFINE'))) {
    throw HlsFault.broken;
  }
  final from = _Base(base, takesQuery);
  return lines.any((line) => line.startsWith(_picture))
      ? _master(lines, from)
      : _media(lines, from);
}

/// Where a list came from, and what its addresses take over of that.
final class _Base {
  const _Base(this.address, this._takesQuery);

  final Uri address;
  final bool Function(Uri address)? _takesQuery;

  Uri resolve(String text) {
    final to = address.resolve(text);
    final takes =
        address.query.isNotEmpty &&
        to.query.isEmpty &&
        (_takesQuery?.call(to) ?? false);
    return takes ? to.replace(query: address.query) : to;
  }
}

HlsMaster _master(List<String> lines, _Base base) {
  final pictures = <HlsPicture>[];
  final tracks = <HlsTrack>[];
  var hasLostSound = false;
  Map<String, String>? next;
  for (final line in lines) {
    if (pictures.length + tracks.length > _choicesMost) throw HlsFault.tooLong;
    if (line.startsWith(_picture)) {
      next = _attributes(line);
    } else if (line.startsWith('#EXT-X-MEDIA:')) {
      final says = _attributes(line);
      if (_track(says, base) case final track?) {
        tracks.add(track);
      } else if (_kindOf(says) == HlsTrackKind.sound) {
        hasLostSound = true;
      }
    } else if (!line.startsWith('#') && next != null) {
      final size = RegExp(r'^(\d+)\s*[xX]\s*(\d+)$')
          .firstMatch(next['RESOLUTION'] ?? '');
      final address = _maybeAddress(line, base);
      final says = next;
      next = null;
      // The others can still be fine.
      if (address == null) continue;
      pictures.add(
        HlsPicture(
          address,
          bandwidth: meantBits(int.tryParse(says['BANDWIDTH'] ?? '')),
          average: meantBits(int.tryParse(says['AVERAGE-BANDWIDTH'] ?? '')),
          width: int.tryParse(size?.group(1) ?? ''),
          height: int.tryParse(size?.group(2) ?? ''),
          codecs: _some(says['CODECS']),
          sound: _some(says['AUDIO']),
          subtitles: _some(says['SUBTITLES']),
        ),
      );
    }
  }
  if (pictures.isEmpty) throw HlsFault.broken;
  return HlsMaster(
    pictures: pictures,
    tracks: tracks,
    hasLostSound: hasLostSound,
  );
}

/// The [bits] a second that a list or an older reading of it says, or null when
/// nobody can mean them. No film has a gigabit.
int? meantBits(int? bits) =>
    bits == null || bits <= 0 || bits > 1000000000 ? null : bits;

HlsTrackKind? _kindOf(Map<String, String> says) =>
    switch (says['TYPE']?.toUpperCase()) {
      'AUDIO' => HlsTrackKind.sound,
      'SUBTITLES' => HlsTrackKind.subtitles,
      // Another angle of the picture, or captions inside it.
      _ => null,
    };

HlsTrack? _track(Map<String, String> says, _Base base) {
  final kind = _kindOf(says);
  // Sound is taken without its group too: a film without it would be silent.
  final group =
      _some(says['GROUP-ID']) ?? (kind == HlsTrackKind.sound ? '' : null);
  if (kind == null || group == null) return null;
  final own = _some(says['URI']);
  final address = own == null ? null : _maybeAddress(own, base);
  // Only sound can lie inside the picture's parts.
  if (address == null && (own != null || kind == HlsTrackKind.subtitles)) {
    return null;
  }
  bool isYes(String name) => says[name]?.toUpperCase() == 'YES';
  return HlsTrack(
    kind,
    group: group,
    name: _some(says['NAME']) ?? '',
    language: _some(says['LANGUAGE']),
    address: address,
    isDefault: isYes('DEFAULT'),
    isForced: isYes('FORCED'),
    isDescribed:
        says['CHARACTERISTICS']?.toLowerCase().contains('describes-video') ??
        false,
  );
}

HlsMedia _media(List<String> lines, _Base base) {
  final parts = <HlsPart>[];
  var isWhole = false;
  var isKeyFramesOnly = false;
  var isAfterBreak = false;
  // The number of the next part. It is the start vector where none is given.
  var number = 0;
  var time = Duration.zero;
  ({int? from, int length})? stretch;
  // Where the last stretch ended, by its file.
  Uri? lastFile;
  var lastEnd = 0;
  var isGap = false;
  var gap = Duration.zero;
  // One film can be locked in several ways at once, each for another player.
  final locks = <String, Map<String, String>>{};
  // The header's line, and what it is for all the parts behind it.
  Map<String, String>? head;
  var headLocks = <Map<String, String>>[];
  HlsHead? sameHead;
  // Thousands of parts can have the same key, and the same header.
  final shared = <String, Uri>{};
  Uri share(String text, {bool isKey = false}) =>
      shared[text] ??= _address(text, base, isKey: isKey);

  for (final line in lines) {
    if (!line.startsWith('#')) {
      final address = _address(line, base);
      HlsRange? range;
      if (stretch != null) {
        final from = stretch.from ?? (address == lastFile ? lastEnd : 0);
        if (from > _bytesMost) throw HlsFault.broken;
        range = (from: from, length: stretch.length);
        lastFile = address;
        lastEnd = from + stretch.length;
      }
      if (isGap) {
        // The site says itself that this one is missing.
        gap += time;
      } else {
        if (parts.length == hlsPartsMost) throw HlsFault.tooLong;
        parts.add(
          HlsPart(
            address,
            time: time,
            gap: gap,
            range: range,
            lock: _lock(locks.values, share, number: number),
            head: head == null
                ? null
                : sameHead ??= _head(head, headLocks, share, number: number),
            isAfterBreak: isAfterBreak && parts.isNotEmpty,
          ),
        );
        isAfterBreak = false;
        gap = Duration.zero;
      }
      number++;
      time = Duration.zero;
      stretch = null;
      isGap = false;
      continue;
    }
    final (tag, value) = switch (line.indexOf(':')) {
      -1 => (line, ''),
      final colon => (
        line.substring(0, colon),
        line.substring(colon + 1).trim(),
      ),
    };
    switch (tag) {
      case '#EXTINF':
        time = _time(value);
      case '#EXT-X-BYTERANGE':
        stretch = _stretch(value);
      case '#EXT-X-KEY':
        final says = _attributes(line);
        if (_isNone(says)) {
          locks.clear();
        } else {
          locks[_way(says)] = says;
          if (locks.length > _waysMost) throw HlsFault.tooLong;
        }
      case '#EXT-X-MAP':
        head = _attributes(line);
        headLocks = [...locks.values];
        sameHead = null;
      case '#EXT-X-DISCONTINUITY':
        isAfterBreak = true;
      case '#EXT-X-GAP':
        isGap = true;
      case '#EXT-X-MEDIA-SEQUENCE':
        number = int.tryParse(value) ?? 0;
      case '#EXT-X-ENDLIST':
        isWhole = true;
      case '#EXT-X-PLAYLIST-TYPE':
        isWhole = isWhole || value.toUpperCase() == 'VOD';
      case '#EXT-X-I-FRAMES-ONLY':
        isKeyFramesOnly = true;
    }
  }
  if (parts.isEmpty) throw HlsFault.broken;
  return HlsMedia(
    parts: parts,
    isWhole: isWhole,
    isKeyFramesOnly: isKeyFramesOnly,
  );
}

/// How long a part plays: `5.005,` or `5`. What isn't a time is none.
Duration _time(String value) {
  final seconds = double.tryParse(value.split(',').first.trim()) ?? 0;
  // A day in one part is no part of a film, and a number beyond that no time.
  if (!seconds.isFinite || seconds < 0 || seconds > 86400 * 2) {
    return Duration.zero;
  }
  return Duration(microseconds: (seconds * 1000000).round());
}

/// No file is longer. Beyond that the end of a stretch would run over.
const int _bytesMost = 1 << 50;

/// `1000@2000`: so many bytes, from there on. Without the second number it goes
/// on where the last one ended.
({int? from, int length})? _stretch(String value) {
  final numbers = value.replaceAll('"', '').split('@');
  final length = int.tryParse(numbers.first.trim());
  final from = numbers.length < 2 ? null : int.tryParse(numbers[1].trim());
  if (length == null ||
      length <= 0 ||
      length > _bytesMost ||
      (from ?? 0) < 0 ||
      (from ?? 0) > _bytesMost) {
    throw HlsFault.broken;
  }
  return (from: from, length: length);
}

HlsHead _head(
  Map<String, String> says,
  List<Map<String, String>> locks,
  Uri Function(String text, {bool isKey}) share, {
  required int number,
}) {
  final own = _some(says['URI']);
  if (own == null) throw HlsFault.broken;
  final stretch = switch (_some(says['BYTERANGE'])) {
    null => null,
    final value => _stretch(value),
  };
  return HlsHead(
    share(own),
    range: stretch == null
        ? null
        : (from: stretch.from ?? 0, length: stretch.length),
    // By the rules a locked header names its start vector. Where one doesn't,
    // players take the number of the first part behind it.
    lock: _lock(locks, share, number: number),
  );
}

HlsLock? _lock(
  Iterable<Map<String, String>> locks,
  Uri Function(String text, {bool isKey}) share, {
  required int number,
}) {
  if (locks.isEmpty) return null;
  for (final says in locks) {
    final key = _some(says['URI']);
    if (_way(says) != _identity ||
        says['METHOD']?.toUpperCase() != 'AES-128' ||
        key == null) {
      continue;
    }
    return HlsLock.key(
      share(key, isKey: true),
      _start(says['IV']) ?? _startOf(number),
    );
  }
  return const HlsLock.protected();
}

bool _isNone(Map<String, String> says) =>
    says['METHOD']?.toUpperCase() == 'NONE';

/// The way a key is handed out: `identity`, the plain one, when nothing is said.
String _way(Map<String, String> says) =>
    (_some(says['KEYFORMAT']) ?? _identity).toLowerCase();

/// `0x` and up to 32 digits.
Uint8List? _start(String? value) {
  final match = RegExp(
    r'^(?:0x)?([0-9a-f]{1,32})$',
    caseSensitive: false,
  ).firstMatch(value?.trim() ?? '');
  if (match == null) return null;
  final digits = match.group(1)!.padLeft(32, '0');
  return Uint8List.fromList([
    for (var i = 0; i < 32; i += 2)
      int.parse(digits.substring(i, i + 2), radix: 16),
  ]);
}

Uint8List _startOf(int number) {
  final start = Uint8List(16);
  ByteData.sublistView(start).setUint64(8, math.max(0, number));
  return start;
}

/// Where [text] leads from [base].
Uri _address(String text, _Base base, {bool isKey = false}) =>
    _maybeAddress(text, base, isKey: isKey) ?? (throw HlsFault.broken);

/// What [text] leads to from [base], or null when it is no address that can be
/// asked for.
///
/// One that leads to the list itself is none either: nothing of a film is there.
/// It would also take over the query, which [readHls] doesn't count.
Uri? _maybeAddress(String text, _Base base, {bool isKey = false}) {
  if (text.trim().isEmpty || text.startsWith('#')) return null;
  final Uri address;
  try {
    address = base.resolve(text);
  } on FormatException {
    return null;
  }
  final isFetched =
      (address.isScheme('http') || address.isScheme('https')) &&
      address.host.isNotEmpty;
  return isFetched || isKey && address.isScheme('data') ? address : null;
}

/// The attributes behind a tag's colon: `NAME=value,OTHER="a, b"`.
///
/// It goes over the [line] once, so that no line can hold it up.
Map<String, String> _attributes(String line) {
  final says = <String, String>{};
  // The place of [sign] from [from] on, or the end of the line.
  int next(String sign, int from) {
    final at = line.indexOf(sign, from);
    return at < 0 ? line.length : at;
  }

  var at = line.indexOf(':') + 1;
  while (at < line.length) {
    final equals = next('=', at);
    if (equals == line.length) break;
    // One without a value can stand in front of it.
    final name = line.substring(at, equals).split(',').last.trim();
    var from = equals + 1;
    while (from < line.length && line[from] == ' ') {
      from++;
    }
    final isQuoted = from < line.length && line[from] == '"';
    final end = next(isQuoted ? '"' : ',', isQuoted ? from + 1 : from);
    if (name.isNotEmpty) {
      says[name.toUpperCase()] = isQuoted
          ? line.substring(from + 1, end)
          : line.substring(from, end).trim();
    }
    at = next(',', end) + 1;
  }
  return says;
}

String? _some(String? value) => value == null || value.isEmpty ? null : value;

/// The tags that can have an address.
const List<String> _addressed = ['#EXT-X-KEY', '#EXT-X-MAP', '#EXT-X-MEDIA:'];

const String _picture = '#EXT-X-STREAM-INF:';
const String _identity = 'identity';
final RegExp _lineEnd = RegExp('\r\n|\n|\r');

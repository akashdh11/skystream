/// All the endings that a film can get here, each with its dot. A name is only
/// free when nothing has it with one of these, and a film without a known ending
/// is looked for by them.
const Set<String> kFilmEndings = {
  ...{'.mp4', '.m4v', '.mkv', '.webm', '.ts', '.m2ts', '.mts', '.avi', '.divx'},
  ...{'.mov', '.flv', '.wmv', '.asf', '.mpg', '.mpeg', '.vob', '.ogv', '.ogm'},
  ...{'.3gp', '.rm', '.rmvb'},
};

/// What a film's file name ends in when nothing says what it is.
const String _usual = '.mp4';

/// The ending of a film's file name, with its dot (plan 5B's R14): by the
/// film's [first] bytes, else by what the site says of it, else by an address
/// it came from, else `.mp4`.
///
/// The site says it by the name it gives the file, its header
/// `Content-Disposition`, and by the [type], its `Content-Type`. Many call every
/// film a mere stream of bytes, so the bytes come first. [addresses] are the
/// ones the film came by, the likeliest first.
///
/// Whatever a site or an address says, only a film's ending comes out of it:
/// never `.php`, and never `.exe`.
String endingOf(
  List<int> first, {
  String? type,
  String? disposition,
  Iterable<Uri> addresses = const [],
}) =>
    endingByBytes(first) ??
    _endingOfName(_nameIn(disposition)) ??
    _byType[type?.split(';').first.trim().toLowerCase()] ??
    addresses.map((it) => _endingOfName(_lastOf(it))).nonNulls.firstOrNull ??
    _usual;

/// The ending that a film's [first] bytes tell, or null when they are of no
/// kind known here. A kilobyte is enough, and less never does harm.
String? endingByBytes(List<int> first) {
  bool has(int at, String letters) => _has(first, at, letters.codeUnits);
  // MP4 and its family: boxes with a length and a name.
  if (has(4, 'ftyp')) {
    if (has(8, 'qt  ')) return '.mov';
    if (has(8, 'M4V')) return '.m4v';
    return has(8, '3g') ? '.3gp' : '.mp4';
  }
  if (_oldBoxes.any((name) => has(4, name))) return '.mp4';
  // Matroska and WebM, which is one that says so in its head.
  if (_has(first, 0, const [0x1a, 0x45, 0xdf, 0xa3])) {
    return _saysWebm(first) ? '.webm' : '.mkv';
  }
  if (has(0, 'RIFF') && has(8, 'AVI')) return '.avi';
  if (has(0, 'FLV\x01')) return '.flv';
  if (has(0, 'OggS')) return '.ogv';
  if (has(0, '.RMF')) return '.rm';
  if (_has(first, 0, _windowsMedia)) return '.wmv';
  if (_has(first, 0, const [0, 0, 1, 0xba]) ||
      _has(first, 0, const [0, 0, 1, 0xb3])) {
    return '.mpg';
  }
  if (_isEvery(first, 0x47, from: 0, step: 188)) return '.ts';
  // The same on a disc, with four bytes more to each packet.
  if (_isEvery(first, 0x47, from: 4, step: 192)) return '.m2ts';
  return null;
}

/// The boxes that an MP4 without the usual first one can begin with.
const List<String> _oldBoxes = ['moov', 'mdat', 'free', 'skip', 'wide'];

const List<int> _windowsMedia = [
  ...[0x30, 0x26, 0xb2, 0x75, 0x8e, 0x66, 0xcf, 0x11],
];

bool _has(List<int> bytes, int at, List<int> these) {
  if (bytes.length < at + these.length) return false;
  for (var i = 0; i < these.length; i++) {
    if (bytes[at + i] != these[i]) return false;
  }
  return true;
}

/// Whether the head of a Matroska file names the kind `webm`: the element
/// 0x4282, its length, and the word.
bool _saysWebm(List<int> first) {
  for (var at = 4; at < first.length - 1; at++) {
    if (first[at] == 0x42 && first[at + 1] == 0x82) {
      return _has(first, at + 3, 'webm'.codeUnits);
    }
  }
  return false;
}

/// Whether [byte] stands at [from] and at every [step] behind that, three times
/// at least. Once is chance.
bool _isEvery(
  List<int> bytes,
  int byte, {
  required int from,
  required int step,
}) {
  if (bytes.length <= from + 2 * step) return false;
  for (var at = from; at < bytes.length; at += step) {
    if (bytes[at] != byte) return false;
  }
  return true;
}

/// The endings by the types that sites use for them.
const Map<String, String> _byType = {
  'video/mp4': '.mp4',
  'application/mp4': '.mp4',
  'video/x-m4v': '.m4v',
  'video/x-matroska': '.mkv',
  'video/matroska': '.mkv',
  'video/mkv': '.mkv',
  'application/x-matroska': '.mkv',
  'video/webm': '.webm',
  'video/mp2t': '.ts',
  'video/x-msvideo': '.avi',
  'video/avi': '.avi',
  'video/msvideo': '.avi',
  'video/quicktime': '.mov',
  'video/x-flv': '.flv',
  'video/x-ms-wmv': '.wmv',
  'video/x-ms-asf': '.wmv',
  'video/mpeg': '.mpg',
  'video/ogg': '.ogv',
  'video/3gpp': '.3gp',
};

/// The film's ending that [name] has, or null.
String? _endingOfName(String? name) {
  final dot = name?.lastIndexOf('.') ?? -1;
  if (dot < 0) return null;
  final ending = name!.substring(dot).trimRight().toLowerCase();
  return kFilmEndings.contains(ending) ? ending : null;
}

final RegExp _plainName = RegExp(
  r'filename\s*=\s*(?:"([^"]*)"|([^;]*))',
  caseSensitive: false,
);

final RegExp _codedName = RegExp(
  r"filename\*\s*=\s*[^';]*'[^';]*'([^;]*)",
  caseSensitive: false,
);

/// The file name in a `Content-Disposition`. Its ending is ASCII, so it doesn't
/// matter in which alphabet the rest was written, or how badly.
String? _nameIn(String? disposition) {
  if (disposition == null) return null;
  final coded = _codedName.firstMatch(disposition)?[1];
  if (coded != null) return _decoded(coded.trim());
  final plain = _plainName.firstMatch(disposition);
  return plain == null ? null : _decoded((plain[1] ?? plain[2]!).trim());
}

/// The last piece of [address]'s path.
String _lastOf(Uri address) {
  final path = address.path;
  return _decoded(path.substring(path.lastIndexOf('/') + 1));
}

/// [text] with its escapes read, or as it is where they can't be.
String _decoded(String text) {
  try {
    return Uri.decodeComponent(text);
  } on ArgumentError {
    return text;
  } on FormatException {
    return text;
  }
}

/// Addresses with the percent-escapes their author wrote (plan NP-05).
///
/// Dart's [Uri] spells them its own way: `%2f` becomes `%2F`, and `%7e`
/// becomes `~`. OkHttp and the engines send what the site wrote, and a CDN that
/// signs an address's text (Akamai's tokens hold `acl=%2f*`) answers another
/// spelling with 403. So every address of a source becomes a [Uri]
/// here.
///
/// Dart never touches `%25`, the escape of the percent sign itself. So an
/// address with each `%` written `%25` ("shielded" below) comes through Dart's
/// parsing and resolving unharmed, and then gets its `%` back. In all but the
/// escapes it is what Dart makes of it: a letter that no address may hold is
/// escaped, and dot segments are taken out.
library;

/// [address] as a [Uri] whose text, path and query keep every escape as it is
/// written, or null when it can't be read.
///
/// Where Dart would change none, and for anything but http and https, this is
/// Dart's own [Uri].
Uri? parseAsWritten(String address) {
  if (dartRespells(address)) {
    final shielded = Uri.tryParse(_shieldAddress(address));
    if (shielded != null && _isKept(shielded)) return _unshielded(shielded);
  }
  return Uri.tryParse(address);
}

/// What [reference] leads to from [base]; both keep their escapes, as in
/// [parseAsWritten]. Null when it can't be read.
Uri? resolveAsWritten(Uri base, String reference) {
  try {
    if (base is _WrittenUri || !dartRespells(reference)) {
      return base.resolve(reference);
    }
    final text = '$base';
    final shielded = text.contains('%') ? Uri.parse(_shield(text)) : base;
    return _WrittenUri(shielded, text).resolve(reference);
  } on FormatException {
    return null;
  }
}

/// Whether Dart would write an escape in [text] another way: one with a small
/// letter in it, or one for a letter that needs none.
bool dartRespells(String text) {
  var at = text.indexOf('%');
  while (at >= 0) {
    final letter = _escaped(text, at);
    if (letter != null &&
        (text.codeUnitAt(at + 1) >= 0x61 ||
            text.codeUnitAt(at + 2) >= 0x61 ||
            _needsNoEscape(letter))) {
      return true;
    }
    at = text.indexOf('%', at + 1);
  }
  return false;
}

/// An http(s) address with an escape that Dart would write another way.
final class _WrittenUri implements Uri {
  _WrittenUri(this._shielded, this._text);

  final Uri _shielded;
  final String _text;

  /// For what is read out of the escapes, which is the same in any spelling.
  late final Uri _dart = Uri.parse(_text);

  @override
  String toString() => _text;

  @override
  int get hashCode => _text.hashCode;

  @override
  bool operator ==(Object other) => other is Uri && other.toString() == _text;

  @override
  String get authority => _unshield(_shielded.authority);
  @override
  String get userInfo => _unshield(_shielded.userInfo);
  @override
  String get path => _unshield(_shielded.path);
  @override
  String get query => _unshield(_shielded.query);
  @override
  String get fragment => _unshield(_shielded.fragment);

  @override
  List<String> get pathSegments => _dart.pathSegments;
  @override
  Map<String, String> get queryParameters => _dart.queryParameters;
  @override
  Map<String, List<String>> get queryParametersAll => _dart.queryParametersAll;

  @override
  String get scheme => _shielded.scheme;
  @override
  String get host => _shielded.host;
  @override
  int get port => _shielded.port;
  @override
  String get origin => _shielded.origin;
  @override
  bool get isAbsolute => _shielded.isAbsolute;
  @override
  bool get hasScheme => _shielded.hasScheme;
  @override
  bool get hasAuthority => _shielded.hasAuthority;
  @override
  bool get hasPort => _shielded.hasPort;
  @override
  bool get hasQuery => _shielded.hasQuery;
  @override
  bool get hasFragment => _shielded.hasFragment;
  @override
  bool get hasEmptyPath => _shielded.hasEmptyPath;
  @override
  bool get hasAbsolutePath => _shielded.hasAbsolutePath;
  @override
  bool isScheme(String scheme) => _shielded.isScheme(scheme);
  @override
  UriData? get data => _shielded.data;
  @override
  String toFilePath({bool? windows}) => _shielded.toFilePath(windows: windows);

  @override
  Uri resolve(String reference) {
    final to = _shielded.resolve(_shieldAddress(reference));
    return _isKept(to) ? _unshielded(to) : _dart.resolve(reference);
  }

  @override
  Uri resolveUri(Uri reference) => resolve('$reference');

  @override
  Uri removeFragment() =>
      hasFragment ? _unshielded(_shielded.removeFragment()) : this;

  /// Its dot segments are gone already.
  @override
  Uri normalizePath() => this;

  @override
  Uri replace({
    String? scheme,
    String? userInfo,
    String? host,
    int? port,
    String? path,
    Iterable<String>? pathSegments,
    String? query,
    Map<String, dynamic>? queryParameters,
    String? fragment,
  }) {
    // Dart writes out a list or a map, whose `%` are no escapes yet. It also
    // refuses a part that is given both ways.
    final made = Uri(
      scheme: 'http',
      host: 'h',
      path: path,
      pathSegments: pathSegments,
      query: query,
      queryParameters: queryParameters,
    );
    final newPath = pathSegments == null ? path : made.path;
    final newQuery = queryParameters == null ? query : made.query;
    final to = _shielded.replace(
      scheme: scheme,
      userInfo: userInfo == null ? null : _shield(userInfo),
      host: host,
      port: port,
      path: newPath == null ? null : _shieldAddress(newPath),
      query: newQuery == null ? null : _shield(newQuery),
      fragment: fragment == null ? null : _shield(fragment),
    );
    return _isKept(to) ? _unshielded(to) : Uri.parse(_unshield('$to'));
  }
}

/// Whether [shielded] keeps its escapes: it is an http(s) address, and its
/// host holds none, which are Dart's to read.
bool _isKept(Uri shielded) =>
    (shielded.isScheme('http') || shielded.isScheme('https')) &&
    shielded.host.isNotEmpty &&
    !shielded.host.contains('%');

/// The address that [shielded] stands for: Dart's own [Uri] where Dart leaves
/// its text alone.
Uri _unshielded(Uri shielded) {
  final text = shielded.toString();
  if (!text.contains('%')) return shielded;
  final written = _unshield(text);
  return dartRespells(written)
      ? _WrittenUri(shielded, written)
      : Uri.parse(written);
}

/// [text] with each `%` written `%25`. One that starts no escape is escaped
/// before that, as Dart does it.
String _shield(String text) {
  var at = text.indexOf('%');
  if (at < 0) return text;
  final out = StringBuffer();
  var copied = 0;
  while (at >= 0) {
    out
      ..write(text.substring(copied, at))
      ..write(_escaped(text, at) == null ? '%2525' : '%25');
    copied = at + 1;
    at = text.indexOf('%', copied);
  }
  out.write(text.substring(copied));
  return out.toString();
}

String _unshield(String text) => text.replaceAll('%25', '%');

/// [_shield] for an address, or a reference to one. Dart takes a dot segment
/// out also where it is written `%2e`, as browsers do, so those lose their
/// escapes.
String _shieldAddress(String address) {
  if (!_hasEscapedDot(address)) return _shield(address);
  final end = address.indexOf(RegExp('[?#]'));
  final path = end < 0 ? address : address.substring(0, end);
  final plain = path.replaceAllMapped(
    _escapedDots,
    (dots) => dots[0]!.length == 3 ? '.' : '..',
  );
  return _shield(plain + address.substring(path.length));
}

bool _hasEscapedDot(String text) {
  var at = text.indexOf('%');
  while (at >= 0) {
    if (_escaped(text, at) == 0x2E) return true;
    at = text.indexOf('%', at + 1);
  }
  return false;
}

/// A segment that is `.` or `..`, with an escape in it.
final RegExp _escapedDots = RegExp(
  r'(?<![^/\\])(?:\.?%2e|%2e\.|%2e%2e)(?![^/\\])',
  caseSensitive: false,
);

/// The letter that the escape at [at] stands for, null when that `%` starts
/// none.
int? _escaped(String text, int at) {
  if (at + 2 >= text.length) return null;
  final high = _hexDigit(text.codeUnitAt(at + 1));
  final low = _hexDigit(text.codeUnitAt(at + 2));
  return high < 0 || low < 0 ? null : high << 4 | low;
}

int _hexDigit(int letter) => switch (letter) {
  >= 0x30 && <= 0x39 => letter - 0x30,
  >= 0x41 && <= 0x46 => letter - 0x37,
  >= 0x61 && <= 0x66 => letter - 0x57,
  _ => -1,
};

/// `A`–`Z`, `a`–`z`, `0`–`9`, `-`, `.`, `_` and `~`.
bool _needsNoEscape(int letter) => switch (letter) {
  >= 0x41 && <= 0x5A || >= 0x61 && <= 0x7A || >= 0x30 && <= 0x39 => true,
  0x2D || 0x2E || 0x5F || 0x7E => true,
  _ => false,
};

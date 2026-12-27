/// Why a catalog's action, or one step of its pass, did not happen (Ruling
/// 2H-12): one sealed family, each with a stable [CatalogError.kind].
///
/// A cancel is never one: `ExtensionCancelled` passes through the fetcher and
/// the catalogs untyped (Ruling 2H-6).
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, publicHostOf, redactAndCut;

import '../model/extension_failure.dart';
import 'catalog_fault.dart';

/// Why a catalog's action, or a step of its pass, failed.
///
/// [subject] is safe to log: an `ExtensionId.label`, or a host, never an
/// address, which can hold a key. [cause] is what went wrong underneath, kept
/// as it came, for the code that handles the error; it is never logged.
///
/// [message] is the one text a row or a screen may keep (a repository's
/// `lastError`, say): a sentence about [subject], then what [cause] says
/// (but for [CatalogNeedsPerson], whose sentence says it all, and
/// [CatalogUnexpected], whose message is its cause's type alone).
/// - The cause's words come without the prefix of its type
///   (`SocketException: `, `Exception: `), and with every local path in them
///   (`/…`, `C:\…`) replaced by `<path>`, since a path can name the person's
///   account. A protocol-relative address (`//host/…`) in them is cut to its
///   host, as any other address is.
/// - Then secrets are removed, every address is cut to its host and the
///   whole is cut to 500 characters (`redactAndCut`).
///
/// [fault] is the same as data, for the page that tells a person, and
/// [stored] the text a row keeps of both.
///
/// A log line carries [subject] and [kind] alone.
@immutable
sealed class CatalogError implements Exception {
  const CatalogError({
    required this.system,
    required this.subject,
    this.cause,
    this._code,
    this._number,
    this._host,
  });

  /// The system whose catalog failed.
  final ExtensionSystem system;

  /// What failed, safe to log: an `ExtensionId.label`, or a host.
  final String subject;

  /// What went wrong underneath, as it came: a failure, an exception, or a
  /// text of the catalog's own. Null when the kind says it all.
  final Object? cause;

  final CatalogFaultCode? _code;
  final int? _number;
  final String? _host;

  CatalogErrorKind get _kind;

  /// The kind, stable across versions: the name of a [CatalogErrorKind].
  String get kind => _kind.name;

  /// Why, as data: the kind, and the code, the number and the host whoever
  /// made the error gave it. Its code is null where the reason isn't told
  /// apart yet.
  CatalogFault get fault =>
      CatalogFault(kind: _kind, code: _code, number: _number, host: _host);

  /// The text a row keeps of this error, a repository's `lastError` or a
  /// failure's message: [fault] and [message], which [catalogFaultOf] reads
  /// back.
  String get stored => fault.stored(message);

  /// The sentence the message starts with, about [subject].
  String get _sentence;

  /// Whether [message] goes on with what [cause] says.
  bool get _tellsCause => true;

  /// A short English text for a row or a screen, safe to keep: see the class
  /// doc.
  String get message {
    final cause = this.cause;
    final told = cause == null || !_tellsCause ? '' : _causeText(cause);
    return redactAndCut(told.isEmpty ? _sentence : '$_sentence: $told');
  }

  @override
  String toString() => '$kind: $message';
}

/// The kind of the failure a catalog stored as [stored], a repository's
/// `lastError` say, or null when it names none, or is null (plan 2J, Ruling
/// 2J-18): the kind of [catalogFaultOf].
String? catalogErrorKindOf(String? stored) =>
    stored == null ? null : catalogFaultOf(stored).kind?.name;

/// The address answered, but not with a repository, a collection, a manifest
/// or an add-on the system can read.
final class CatalogNotARepository extends CatalogError {
  const CatalogNotARepository({
    required super.system,
    required super.subject,
    super.cause,
    super.code,
    super.number,
    super.host,
  }) : otherSystem = null;

  /// What a person adds to [system] is [otherSystem]'s (plan 6C-R4).
  CatalogNotARepository.ofOtherSystem({
    required super.system,
    required super.subject,
    required ExtensionSystem this.otherSystem,
  }) : super(
         cause: "it is another system's, ${otherSystem.name}'s",
         code: CatalogFaultCode.otherSystem,
       );

  /// The system it belongs to, where that is known and is why.
  final ExtensionSystem? otherSystem;

  @override
  CatalogFault get fault => CatalogFault(
    kind: _kind,
    code: _code,
    number: _number,
    host: _host,
    otherSystem: otherSystem,
  );

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.notARepository;

  @override
  String get _sentence => '$subject is not a repository';
}

/// No answer came: the network failed, the call timed out, the host refused
/// or blocked the request, or answered a status that is no success.
final class CatalogUnreachable extends CatalogError {
  const CatalogUnreachable({
    required super.system,
    required super.subject,
    super.cause,
    super.code,
    super.number,
    super.host,
  });

  /// The error for [failure], which ended a fetch from [host], of an address
  /// that a person [typed] or not: its code, its number and its host are what
  /// [catalogReasonOf] reads in it.
  factory CatalogUnreachable.after(
    ExtensionFailure failure, {
    required ExtensionSystem system,
    required String subject,
    required String? host,
    bool typed = false,
  }) {
    final reason = catalogReasonOf(failure, host: host, typed: typed);
    return CatalogUnreachable(
      system: system,
      subject: subject,
      cause: failure,
      code: reason.code,
      number: reason.number,
      host: reason.host,
    );
  }

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.unreachable;

  @override
  String get _sentence => '$subject could not be reached';
}

/// A bot check stands in the way that only a person can pass, at the host
/// [subject] names. The sentence says it all, so the cause is not told.
final class CatalogNeedsPerson extends CatalogError {
  /// [subject] is the host the check stands on; what looks like a key in it
  /// gives way to `…` (`publicHostOf`), but in [hostToOpen].
  CatalogNeedsPerson({
    required super.system,
    required String subject,
    super.cause,
  }) : hostToOpen = subject,
       super(
         subject: publicHostOf(subject),
         code: CatalogFaultCode.needsPerson,
         host: subject,
       );

  /// The host as it is, for the page that opens the check, and for nothing
  /// else: it may hold a person's key, so it lives in memory alone. No text,
  /// [fault] or row has it; never show, log or store it.
  final String hostToOpen;

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.needsPerson;

  @override
  String get _sentence => '$subject needs you to open it and pass its check';

  @override
  bool get _tellsCause => false;
}

/// An answer, an archive or its unpacked files held more than [limitBytes]
/// (Ruling 2H-7).
final class CatalogTooLarge extends CatalogError {
  const CatalogTooLarge({
    required super.system,
    required super.subject,
    required this.limitBytes,
    super.cause,
  }) : super(code: CatalogFaultCode.tooLarge, number: limitBytes);

  /// Too large only beside what the system holds already: its listings
  /// together would pass [limitBytes].
  const CatalogTooLarge.noRoom({
    required super.system,
    required super.subject,
    required this.limitBytes,
    super.cause,
  }) : super(code: CatalogFaultCode.noRoom);

  /// The cap that was passed, in bytes.
  final int limitBytes;

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.tooLarge;

  @override
  String get _sentence => '$subject is over the $limitBytes-byte limit';
}

/// A plugin's archive that is broken, unsafe, or names another plugin
/// (Ruling 2H-7).
final class CatalogBadArchive extends CatalogError {
  /// [code] is its code: `badDownload`, or `wrongPlugin` for an
  /// archive that holds another plugin than the one listed.
  const CatalogBadArchive({
    required super.system,
    required super.subject,
    super.cause,
    CatalogFaultCode super.code = CatalogFaultCode.badDownload,
  });

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.badArchive;

  @override
  String get _sentence => '$subject is not a usable plugin archive';
}

/// A plugin this app cannot run: a version or a format it does not read.
final class CatalogIncompatible extends CatalogError {
  /// [code] is its code: `incompatible`, or `reservedName` for a
  /// plugin called like one of the app's own.
  const CatalogIncompatible({
    required super.system,
    required super.subject,
    super.cause,
    CatalogFaultCode super.code = CatalogFaultCode.incompatible,
  });

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.incompatible;

  @override
  String get _sentence => '$subject is not compatible with this app';
}

/// The address is already an active repository or add-on (Ruling 2H-11).
///
/// Its [fault] has no code, and never will: nothing failed. The page opens the
/// repository that is there already (plan 6C, §4), which [url] and [name] name.
final class CatalogAlreadyAdded extends CatalogError {
  const CatalogAlreadyAdded({
    required super.system,
    required super.subject,
    super.cause,
    this.url,
    this.name,
  });

  /// The address the repository that is there is stored at. It can hold a key:
  /// no text of this error tells it.
  final String? url;

  /// What that repository calls itself; null while nobody has read its list.
  final String? name;

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.alreadyAdded;

  @override
  String get _sentence => '$subject is already added';
}

/// The system is switched off, so the action is refused (Ruling 2H-15).
final class CatalogSystemOff extends CatalogError {
  const CatalogSystemOff({
    required super.system,
    required super.subject,
    super.cause,
  }) : super(code: CatalogFaultCode.systemOff);

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.systemOff;

  @override
  String get _sentence =>
      '$subject cannot be changed while ${system.name} is switched off';
}

/// The plugin asked for is not listed by the repository named.
final class CatalogNotListed extends CatalogError {
  const CatalogNotListed({
    required super.system,
    required super.subject,
    super.cause,
  }) : super(code: CatalogFaultCode.notListed);

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.notListed;

  @override
  String get _sentence => '$subject is not listed by its repository';
}

/// Two of a repository's plugins would share a file whose names differ only
/// in case (Ruling 2H-16).
final class CatalogNameClash extends CatalogError {
  const CatalogNameClash({
    required super.system,
    required super.subject,
    super.cause,
  }) : super(code: CatalogFaultCode.nameClash);

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.nameClash;

  @override
  String get _sentence =>
      "$subject's file name clashes with another's, ignoring case";
}

/// A throw that is no [CatalogError], wrapped by its type alone: its
/// [message] is the cause's type and nothing else, so no secret its text may
/// hold leaks (Ruling 2H-12).
final class CatalogUnexpected extends CatalogError {
  const CatalogUnexpected({
    required super.system,
    required super.subject,
    super.cause,
  });

  @override
  CatalogErrorKind get _kind => CatalogErrorKind.unexpected;

  /// A full disk is told apart here, once for every place that wraps a throw.
  @override
  CatalogFault get fault => CatalogFault(
    kind: _kind,
    code: isNoSpaceLeft(cause)
        ? CatalogFaultCode.noSpace
        : CatalogFaultCode.unexpected,
  );

  @override
  String get _sentence => '${cause.runtimeType}';

  @override
  bool get _tellsCause => false;
}

/// What [cause] says, in its own words, with every local path in it
/// replaced ([_withoutLocalPaths]): a failure's or a catalog error's
/// message, a format error's message without its source, a text as it is,
/// and anything else as its text without its type's prefix
/// ([_withoutTypePrefix]). Never throws.
String _causeText(Object cause) {
  final String text;
  switch (cause) {
    case String():
      text = cause;
    case CatalogError():
      text = cause.message;
    case ExtensionFailure():
      text = cause.message;
    case FormatException():
      text = cause.message;
    default:
      String told;
      try {
        told = '$cause';
      } on Object {
        told = Error.safeToString(cause);
      }
      text = _withoutTypePrefix(told);
  }
  return _withoutLocalPaths(text);
}

/// [text] without the prefix an error's text starts with: a type's name, a
/// colon and a space (`SocketException: `, `Exception: `), or Dart's words
/// for two of its errors (`Bad state: `, `Invalid argument(s): `). One
/// prefix, read once.
String _withoutTypePrefix(String text) {
  for (final words in const ['Bad state: ', 'Invalid argument(s): ']) {
    if (text.startsWith(words)) return text.substring(words.length);
  }
  var end = 0;
  while (end < text.length && _isNameUnit(text.codeUnitAt(end), end == 0)) {
    end++;
  }
  return end > 0 && text.startsWith(': ', end) ? text.substring(end + 2) : text;
}

/// Whether [unit] may stand in a type's name: a letter, `_` or `$`, or, past
/// the [first], a digit.
bool _isNameUnit(int unit, bool first) =>
    (unit >= 0x41 && unit <= 0x5A) ||
    (unit >= 0x61 && unit <= 0x7A) ||
    unit == 0x5F ||
    unit == 0x24 ||
    (!first && unit >= 0x30 && unit <= 0x39);

/// [text] with each local absolute path in it replaced by `<path>`: it can
/// name the person's account, which no stored message may. And each
/// protocol-relative address (`//host/…`) cut to its host, as
/// `redactAndCut` cuts any other address, which it does not know for one
/// (Ruling 2H-28).
///
/// Both start at the text's start or after a space, a quote, `(`, `[`, `=`
/// or `,`. So an address's own slashes, after a `:`, a `/` or a letter,
/// never start either.
/// - **An address** is `//` and a host: its user goes and its port stays,
///   and it runs to the next space, quote, `<` or `>`, as `redactAndCut`
///   reads one.
/// - **A path** starts with `/`, or with a drive letter, `:` and `\` or `/`.
///   A path after a quote runs to the closing quote, spaces and all; any
///   other, to the next space, quote, `)`, `]` or `,`.
///
/// The text is read once.
String _withoutLocalPaths(String text) {
  StringBuffer? out;
  var copied = 0;
  var at = 0;
  while (at < text.length) {
    if (_protocolRelative(text, at) case (:final host, :final end)) {
      (out ??= StringBuffer())
        ..write(text.substring(copied, at))
        ..write('//$host/…');
      copied = at = end;
      continue;
    }
    final start = _pathStart(text, at);
    if (start == 0) {
      at++;
      continue;
    }
    final before = at > 0 ? text.codeUnitAt(at - 1) : null;
    final quote = before == 0x27 || before == 0x22 ? before : null;
    var end = at + start;
    while (end < text.length && !_endsPath(text.codeUnitAt(end), quote)) {
      end++;
    }
    (out ??= StringBuffer())
      ..write(text.substring(copied, at))
      ..write('<path>');
    copied = at = end;
  }
  if (out == null) return text;
  return (out..write(text.substring(copied))).toString();
}

/// The protocol-relative address at [at] in [text], `//` and a host: the
/// host, its user taken off, and where the address ends. Null when none
/// starts there.
({String host, int end})? _protocolRelative(String text, int at) {
  if (!text.startsWith('//', at)) return null;
  if (at > 0 && !_beforesPath(text.codeUnitAt(at - 1))) return null;
  var end = at + 2;
  while (end < text.length && !_endsHost(text.codeUnitAt(end))) {
    end++;
  }
  if (end == at + 2) return null;
  final authority = text.substring(at + 2, end);
  while (end < text.length && !_endsAddress(text.codeUnitAt(end))) {
    end++;
  }
  return (host: authority.substring(authority.lastIndexOf('@') + 1), end: end);
}

/// Whether [unit] ends an address's host and port, as `redactAndCut` reads
/// them: what ends an address, or `/`, `\`, `?` or `#`.
bool _endsHost(int unit) =>
    _endsAddress(unit) ||
    unit == 0x2F ||
    unit == 0x5C ||
    unit == 0x3F ||
    unit == 0x23;

/// Whether [unit] ends an address, as `redactAndCut` reads one: a space, a
/// quote, `<` or `>`.
bool _endsAddress(int unit) =>
    _isSpace(unit) ||
    unit == 0x27 ||
    unit == 0x22 ||
    unit == 0x3C ||
    unit == 0x3E;

/// How long the start of a local path at [at] in [text] is: 1 for `/`, 3
/// for a drive's `C:\` or `C:/`, and 0 when none starts there. A `//` here
/// is no address, which [_protocolRelative] takes first, so it is a path
/// too (`///Users/…`).
int _pathStart(String text, int at) {
  if (at > 0 && !_beforesPath(text.codeUnitAt(at - 1))) return 0;
  final unit = text.codeUnitAt(at);
  if (unit == 0x2F) {
    if (at + 1 >= text.length) return 0;
    return _endsPath(text.codeUnitAt(at + 1), null) ? 0 : 1;
  }
  final letter =
      (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
  if (!letter || at + 2 >= text.length) return 0;
  final slash = text.codeUnitAt(at + 2);
  return text.codeUnitAt(at + 1) == 0x3A && (slash == 0x5C || slash == 0x2F)
      ? 3
      : 0;
}

/// Whether a local path may start right after [unit]: a space, a quote,
/// `(`, `[`, `=` or `,`.
bool _beforesPath(int unit) =>
    _isSpace(unit) ||
    unit == 0x27 ||
    unit == 0x22 ||
    unit == 0x28 ||
    unit == 0x5B ||
    unit == 0x3D ||
    unit == 0x2C;

/// Whether [unit] ends a local path: its [quote] when it started after one,
/// else a space, a quote, `)`, `]` or `,`.
bool _endsPath(int unit, int? quote) => quote != null
    ? unit == quote
    : _isSpace(unit) ||
          unit == 0x27 ||
          unit == 0x22 ||
          unit == 0x29 ||
          unit == 0x5D ||
          unit == 0x2C;

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D;

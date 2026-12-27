/// Why a catalog's action failed, as data (plan 6C-R3): a kind, and where it
/// is known a code, with a number and a host where they help. A page makes the
/// sentence of it, in the person's language; no English text is part of it.
///
/// It is stored in front of the error's own message ([CatalogFault.stored]),
/// so it survives a restart, a change of language and an older version of the
/// app, and [catalogFaultOf] reads it back.
library;

import 'dart:io' show FileSystemException, Platform;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, publicHostOf;
import 'package:sky_data/sky_data.dart' show isDataStoreFull;

import '../model/answer_shape.dart';
import '../model/extension_failure.dart';
import '../model/http_reason.dart';

/// The kinds of a catalog's errors, each a class of the family
/// (`CatalogError.kind` is its name). The names are stored, so they never
/// change.
enum CatalogErrorKind {
  notARepository,
  unreachable,
  needsPerson,
  tooLarge,
  badArchive,
  incompatible,
  alreadyAdded,
  systemOff,
  notListed,
  nameClash,
  unexpected,
}

/// Why it failed, told apart by what a person can do about it, not by where
/// the code failed (plan 6C, §6).
///
/// **The names are stored, so they never change,** and none is taken out: a
/// row of an older version may hold it. A new one may come: a version that
/// doesn't know it reads the kind alone.
enum CatalogFaultCode {
  /// Nothing was typed.
  empty,

  /// What was typed is neither a web address nor a code.
  badAddress,

  /// No repository has that code.
  unknownCode,

  /// The service that knows the codes turned the lookup away.
  codeServiceBusy,

  /// The address shows a web page.
  webPage,

  /// There is a file at the address, but no repository.
  notARepository,

  /// The file is damaged.
  broken,

  /// It lists nothing to install.
  emptyList,

  /// It lists more than the app follows; the number is the most it does.
  tooMany,

  /// No server goes by the host's name.
  noHost,

  /// No connection to the host came about, or it broke; with 511 the network
  /// wants a sign-in first.
  noConnection,

  /// The host took too long, or said that the request did, 408.
  timeout,

  /// No safe connection to the host could be made.
  insecure,

  /// 404 or 410, the number.
  notFound,

  /// 401, 403 or 451, the number, or a page that blocks this connection.
  refused,

  /// 429, the number.
  rateLimited,

  /// 500 to 599 but for 511, the number.
  serverError,

  /// The host wants a person to pass its check.
  needsPerson,

  /// It holds more than the app loads; the number is the most, in bytes.
  tooLarge,

  /// The system's repositories would be too large together.
  noRoom,

  /// The download is damaged.
  badDownload,

  /// The download is another extension than the one listed.
  wrongPlugin,

  /// It doesn't work with this version of the app.
  incompatible,

  /// Its repository no longer lists it.
  notListed,

  /// An installed extension uses the same folder name.
  nameClash,

  /// The system is switched off.
  systemOff,

  /// It is called like one of the player's own names
  /// (`kPlayerProviderNames`), which its titles would be taken for.
  reservedName,

  /// The device has no space left.
  noSpace,

  /// Its files are gone.
  filesMissing,

  /// It needs more memory than the device can give it.
  memory,

  /// It stopped answering.
  hung,

  /// It threw while it loaded.
  loadFailed,

  /// None of these. A number is the status a host answered with.
  unexpected,

  /// The address holds something else than it did: a collection where there was
  /// a repository, or the other way round.
  changedKind,

  /// The file is another system's, [CatalogFault.otherSystem]. Only a person's
  /// add says so (plan 6C-R4). **It is never stored:** a row says
  /// [notARepository] for it, and none is read back.
  otherSystem,

  /// The Wi-Fi wants a sign-in first. A page says so for as long as it does, in
  /// the place of what failed there ([mayWantSignIn]). **It is never stored:** a
  /// row says [noConnection] for it, and none is read back.
  signInWanted,
}

/// A failure as a page tells it: its [kind], and, where it is known, its
/// [code] with a [number] and a [host]. Equal by value.
///
/// It holds no address and no key, whatever it is made of: a host that is not
/// one alone is left out, and what looks like a key in one gives way to `…`
/// (`publicHostOf`).
@immutable
final class CatalogFault {
  CatalogFault({
    required this.kind,
    this.code,
    int? number,
    String? host,
    ExtensionSystem? otherSystem,
  }) : number = code == null || number == null || number < 0 ? null : number,
       host = code == null ? null : _hostAlone(host),
       otherSystem = code == CatalogFaultCode.otherSystem ? otherSystem : null;

  /// The class of the failure; null for a text that names none, as v2's.
  final CatalogErrorKind? kind;

  /// Null when it isn't known: stored before plan 6C, or by a newer version
  /// that knows more codes than this one.
  final CatalogFaultCode? code;

  /// What [code] counts: a status, a size in bytes, a most. Null without a
  /// code.
  final int? number;

  /// Where it failed: a host, with no port, user, path or query. Null without
  /// a code.
  final String? host;

  /// The system the file belongs to, or the address by its form. Null for every
  /// other code than [CatalogFaultCode.otherSystem].
  final ExtensionSystem? otherSystem;

  /// The text a row keeps of this failure, before [message], the error's own:
  /// `<kind>: [<code> <number> <host>] <message>`, without what isn't known,
  /// and `<kind>: <message>` with no code, as before plan 6C. The kind stands
  /// first, where an older version looks for it, and the code before
  /// everything that may be cut. [CatalogFaultCode.otherSystem] is written as
  /// [CatalogFaultCode.notARepository], which it is on this system's page, and
  /// [CatalogFaultCode.signInWanted] as [CatalogFaultCode.noConnection].
  String stored(String message) {
    final code = switch (this.code) {
      CatalogFaultCode.otherSystem => CatalogFaultCode.notARepository,
      CatalogFaultCode.signInWanted => CatalogFaultCode.noConnection,
      final code => code,
    };
    return [
      if (kind case final kind?) '${kind.name}:',
      if (code != null) '[${[code.name, ?number, ?host].join(' ')}]',
      message,
    ].join(' ');
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogFault &&
      other.kind == kind &&
      other.code == code &&
      other.number == number &&
      other.host == host &&
      other.otherSystem == otherSystem;

  @override
  int get hashCode => Object.hash(kind, code, number, host, otherSystem);

  @override
  String toString() {
    final said = [kind?.name, code?.name, ?number, ?host, ?otherSystem?.name];
    return 'CatalogFault(${said.join(' ')})';
  }
}

/// The failure [stored] tells of: a text [CatalogFault.stored] wrote, one of
/// a version before it, or one that v2 left. What it can't read it leaves out:
/// the code of a newer version, and any code whose brackets aren't written
/// exactly so, read as none, and a text without a kind as a fault without one.
/// It never throws.
CatalogFault catalogFaultOf(String stored) => _read(stored).fault;

/// The error's own message in [stored], without the fault in front of it: what
/// [CatalogFault.stored] was given. A text that names no kind is one itself.
/// It never throws.
String catalogMessageOf(String stored) => _read(stored).message;

({CatalogFault fault, String message}) _read(String stored) {
  for (final kind in CatalogErrorKind.values) {
    final start = '${kind.name}: ';
    if (!stored.startsWith(start)) continue;
    final said = _code.matchAsPrefix(stored, start.length);
    final code = said == null ? null : _codes[said[1]];
    final host = said?[3];
    final known = code != null && (host == null || _isHost(host));
    return (
      fault: known
          ? CatalogFault(
              kind: kind,
              code: code,
              number: int.tryParse(said![2] ?? ''),
              host: host,
            )
          : CatalogFault(kind: kind),
      message: stored.substring(said?.end ?? start.length),
    );
  }
  return (fault: CatalogFault(kind: null), message: stored);
}

/// The brackets of [CatalogFault.stored]: a name, a number, a host.
final RegExp _code = RegExp(
  r'\[([A-Za-z]{1,40})(?: ([0-9]{1,15}))?(?: ([^ \[\]]{1,253}))?\](?: |$)',
);

/// The codes a row may hold, by name.
final Map<String, CatalogFaultCode> _codes = {
  for (final code in CatalogFaultCode.values)
    if (code != CatalogFaultCode.otherSystem &&
        code != CatalogFaultCode.signInWanted)
      code.name: code,
};

/// A host's characters, and no more than DNS takes: a name, as `publicHostOf`
/// gives it too, or an IPv4 address, with a letter or a dot in it, so no number
/// is taken for one.
final RegExp _name = RegExp(r'^(?=.*[a-z.])[a-z0-9._~%…-]{1,253}$');

/// An IPv6 address, as `Uri.host` gives it: without its brackets.
final RegExp _ipv6 = RegExp(r'^[0-9a-f]*:[0-9a-f.]*:[0-9a-f:.]*$');

bool _isHost(String text) {
  final lower = text.toLowerCase();
  return _name.hasMatch(lower) || _ipv6.hasMatch(lower);
}

/// [host] when it is a host alone, without a piece that looks like a key; null
/// for anything else, and for one that is nothing but such pieces: a key that
/// was typed where an address belongs.
String? _hostAlone(String? host) {
  if (host == null || !_isHost(host)) return null;
  final public = publicHostOf(host.toLowerCase());
  return _letterOrDigit.hasMatch(public) ? public : null;
}

/// What a host has at least one of. An escaped letter has its digits, and an
/// IPv6 address too, but for `::`, which leads nowhere.
final RegExp _letterOrDigit = RegExp('[a-z0-9]');

/// The code of a host's answer with [status], which was no success. One that
/// plan 6C's list doesn't name (400, say, or a redirect that leads nowhere) is
/// [CatalogFaultCode.unexpected]: its number says the rest. 511 is a network's
/// own: it wants a person to sign in to it first, and no host was reached.
CatalogFaultCode catalogCodeOfStatus(int status) => switch (status) {
  404 || 410 => CatalogFaultCode.notFound,
  408 => CatalogFaultCode.timeout,
  401 || 403 || 451 => CatalogFaultCode.refused,
  429 => CatalogFaultCode.rateLimited,
  511 => CatalogFaultCode.noConnection,
  >= 500 && < 600 => CatalogFaultCode.serverError,
  _ => CatalogFaultCode.unexpected,
};

/// The code of a repository's file, or of a plugin list, that is no JSON to its
/// end, by its [shape]: a web page, a file that opens as JSON and is damaged or
/// cut, one with nothing in it, or another kind of file.
CatalogFaultCode catalogCodeOfShape(ExtensionAnswerShape shape) =>
    switch (shape) {
      ExtensionAnswerShape.page => CatalogFaultCode.webPage,
      ExtensionAnswerShape.json ||
      ExtensionAnswerShape.empty => CatalogFaultCode.broken,
      ExtensionAnswerShape.other => CatalogFaultCode.notARepository,
    };

/// The code of an address that is none: [CatalogFaultCode.badAddress] for one a
/// person [typed], who can type another, and [CatalogFaultCode.broken] for one
/// out of a repository's file, which its owner alone can mend.
CatalogFaultCode catalogCodeOfNoAddress({required bool typed}) =>
    typed ? CatalogFaultCode.badAddress : CatalogFaultCode.broken;

/// Whether [host] holds a sign of ASCII that an address must escape, a space
/// say (`two%20words`): words that were taken for a host, which no host's name
/// has. Letters of other scripts are escaped too (`b%C3%BCcher.test`) and are
/// a name's own; so is the sign before an IPv6 address's network.
bool _isWords(String? host) =>
    host != null && !host.contains(':') && _escapedAscii.hasMatch(host);

final RegExp _escapedAscii = RegExp('%[0-7][0-9A-Fa-f]');

/// What [failure], which ended a catalog's fetch from [host], says of it: the
/// code, its number, and the host: that of the answer where one came, and the
/// one that failed where the network named it, [host] or one it redirected to.
///
/// Words that were taken for a host are no address, whatever failed: the app's
/// client has an error of its own for some of them, which says nothing of a
/// host. Their code is [catalogCodeOfNoAddress]'s, by whether the address was
/// [typed], and for a server's redirect it never was; no text of ours tells
/// them.
({CatalogFaultCode code, int? number, String? host}) catalogReasonOf(
  ExtensionFailure failure, {
  required String? host,
  bool typed = false,
}) => switch (failure) {
  _ when _isWords(host) => (
    code: catalogCodeOfNoAddress(typed: typed),
    number: null,
    host: null,
  ),
  ExtensionNetworkFailed(:final failedHost) when _isWords(failedHost) => (
    code: catalogCodeOfNoAddress(typed: false),
    number: null,
    host: null,
  ),
  ExtensionTimedOut() => (
    code: CatalogFaultCode.timeout,
    number: null,
    host: host,
  ),
  ExtensionNeedsPerson(host: final at) => (
    code: CatalogFaultCode.needsPerson,
    number: null,
    host: at,
  ),
  ExtensionBlocked(host: final at) => (
    code: CatalogFaultCode.refused,
    number: null,
    host: at,
  ),
  ExtensionNetworkFailed(:final int limitBytes) => (
    code: CatalogFaultCode.tooLarge,
    number: limitBytes,
    host: null,
  ),
  ExtensionNetworkFailed(:final reason, :final failedHost) => (
    code: switch (reason) {
      ExtensionHttpReason.noHost => CatalogFaultCode.noHost,
      ExtensionHttpReason.refused => CatalogFaultCode.noConnection,
      ExtensionHttpReason.timeout => CatalogFaultCode.timeout,
      ExtensionHttpReason.insecure => CatalogFaultCode.insecure,
      ExtensionHttpReason.other => CatalogFaultCode.unexpected,
    },
    number: null,
    host: failedHost ?? host,
  ),
  ExtensionHttpFailed(:final status, host: final at) => (
    code: catalogCodeOfStatus(status),
    number: status,
    host: at,
  ),
  _ => (code: CatalogFaultCode.unexpected, number: null, host: null),
};

/// Whether [error], a throw of the files or of the database, says that the
/// device has no space left, or this app no more of it, on [operatingSystem],
/// a `Platform.operatingSystem` name, this system's unless a test names
/// another.
///
/// For a file: `ENOSPC`, 28, or `EDQUOT`, 69 on Apple's systems and 122 on
/// Linux and Android; on Windows `ERROR_HANDLE_DISK_FULL`, 39,
/// `ERROR_DISK_FULL`, 112, or `ERROR_DISK_QUOTA_EXCEEDED`, 1295. For the
/// database: SQLite's own word for it ([isDataStoreFull]).
bool isNoSpaceLeft(Object? error, {String? operatingSystem}) => switch (error) {
  FileSystemException(:final osError?) => switch (operatingSystem ??
      Platform.operatingSystem) {
    'windows' => const {39, 112, 1295},
    'macos' || 'ios' => const {28, 69},
    _ => const {28, 122},
  }.contains(osError.errorCode),
  _ => isDataStoreFull(error),
};

/// Whether [fault], of a check, says that its host gave no answer: no such
/// host, no connection to it, none that is safe, or none in time. One that
/// answered was reached, whatever it said: 404, a web page, or 408, with which
/// the host itself says that the request took too long. A fault without a code
/// is of a version that told no more than that a host was unreachable.
bool isHostUnreached(CatalogFault fault) => switch (fault.code) {
  CatalogFaultCode.signInWanted ||
  CatalogFaultCode.noHost ||
  CatalogFaultCode.noConnection ||
  CatalogFaultCode.insecure => true,
  CatalogFaultCode.timeout => fault.number == null,
  null => fault.kind == null || fault.kind == CatalogErrorKind.unreachable,
  _ => false,
};

/// Whether a Wi-Fi that wants a sign-in first can lie behind [fault]: the host
/// gave no answer ([isHostUnreached]), or a web page came in its place, which is
/// what such a Wi-Fi answers with.
bool mayWantSignIn(CatalogFault fault) =>
    isHostUnreached(fault) || fault.code == CatalogFaultCode.webPage;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show DownloadProblem;

// Why a download of v2's failed, as far as the package's files say it for
// certain. The package keeps an exception: its type, the site's answer if there
// was one, and a text. On Android the text is Java's, which begins with the
// class of the error; on a desktop Dart's, with the system's number at its end;
// on iOS it is in the person's language and says nothing here.
//
// All the words are here, and nowhere else. The text itself is never kept: it
// can hold the site's answer or its address.

/// The answers of a site that refuses the link or no longer has the file.
const Set<int> _refusals = {401, 403, 404, 410};

/// The line. These come first: a network that the system forbids to the app is
/// a `SocketException` with "Permission denied" in it, and no folder.
final RegExp _lostLine = RegExp(
  // Android's, by the class at the start.
  r'^java\.net\.(?:Connect|NoRouteToHost|PortUnreachable|Socket|SocketTimeout'
  r'|UnknownHost)Exception\b'
  r'|^javax\.net\.ssl\.'
  // A desktop's, by the same.
  r'|^(?:ClientException with )?SocketException\b'
  r'|^(?:Handshake|Tls)Exception\b'
  r'|^ClientException: Connection '
  // Cut off in the middle of the film.
  '|unexpected end of stream',
);

final RegExp _noSpace = RegExp(
  'ENOSPC|No space left on device|There is not enough space on the disk'
  '|Insufficient space to store the file'
  // A desktop's own words are in its language: 28 on Linux and macOS, 112 on
  // Windows.
  r'|\berrno = (?:28|112)\)',
);

final RegExp _noAccess = RegExp(
  'EACCES|EPERM|Permission denied|Operation not permitted|Access is denied'
  r'|AccessDeniedException|\berrno = 13\)',
);

/// Why the download with [exception], as the package wrote it, failed. Null
/// when there is none, or when it doesn't say so for certain.
///
/// A lost line is [DownloadProblem.siteBusy]: whether it was the site or the
/// device's own network nobody can tell now, and the same link may work later.
@internal
DownloadProblem? v2ProblemOf(Object? exception) {
  if (exception is! Map<String, Object?>) return null;
  final code = exception['httpResponseCode'];
  if (code is int && code > 0) {
    return _refusals.contains(code) ? DownloadProblem.linkExpired : null;
  }
  if (exception['type'] == 'TaskConnectionException') {
    return DownloadProblem.siteBusy;
  }
  return switch (exception['description']) {
    final String text when _lostLine.hasMatch(text) => DownloadProblem.siteBusy,
    final String text when _noSpace.hasMatch(text) => DownloadProblem.noSpace,
    final String text when _noAccess.hasMatch(text) =>
      DownloadProblem.noPermission,
    _ => null,
  };
}

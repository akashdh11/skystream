import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:sky_data/src/import/v2_download_problems.dart';

/// The exception of a record or an entry, as the package writes one.
Map<String, Object?> exception(
  String type, {
  int code = -1,
  String description = '',
}) => {'type': type, 'httpResponseCode': code, 'description': description};

void main() {
  test('a site that refuses the link or has nothing there: a new link', () {
    for (final code in [401, 403, 404, 410]) {
      expect(
        v2ProblemOf(exception('TaskHttpException', code: code)),
        DownloadProblem.linkExpired,
        reason: '$code',
      );
    }
  });

  test(
    'any other answer of a site gives no reason, whatever its text says',
    () {
      for (final code in [400, 429, 500, 503]) {
        expect(
          v2ProblemOf(
            exception(
              'TaskHttpException',
              code: code,
              description: 'java.net.SocketException: ENOSPC Permission denied',
            ),
          ),
          isNull,
          reason: '$code',
        );
      }
    },
  );

  test('what the package calls a connection error is a lost line', () {
    expect(
      v2ProblemOf(exception('TaskConnectionException', description: 'any')),
      DownloadProblem.siteBusy,
    );
  });

  group('a text that says it for certain:', () {
    void says(DownloadProblem? problem, List<String> texts) {
      for (final type in ['TaskFileSystemException', 'TaskException']) {
        for (final text in texts) {
          expect(
            v2ProblemOf(exception(type, description: text)),
            problem,
            reason: '$type: $text',
          );
        }
      }
    }

    test('no space', () {
      says(DownloadProblem.noSpace, [
        // The package's own, before it writes a byte.
        'Insufficient space to store the file to be downloaded',
        // Android, while it writes and while it copies.
        'java.io.IOException: write failed: ENOSPC (No space left on device)',
        'java.nio.file.FileSystemException: /a/b -> /c/d: No space left on '
            'device',
        // Linux and macOS, also in another language.
        "FileSystemException: writeFrom failed, path = '/a/b' (OS Error: No "
            'space left on device, errno = 28)',
        "FileSystemException: writeFrom failed, path = '/a/b' (OS Error: Auf "
            'dem Gerät ist kein Speicherplatz mehr verfügbar, errno = 28)',
        // Windows, also in another language.
        r"FileSystemException: writeFrom failed, path = 'C:\a' (OS Error: "
            'There is not enough space on the disk., errno = 112)',
        r"FileSystemException: writeFrom failed, path = 'C:\a' (OS Error: Es "
            'steht nicht genug Speicherplatz auf dem Datenträger zur '
            'Verfügung., errno = 112)',
      ]);
    });

    test('no access', () {
      says(DownloadProblem.noPermission, [
        'java.io.FileNotFoundException: /a/b: open failed: EACCES (Permission '
            'denied)',
        'java.io.IOException: EPERM (Operation not permitted)',
        'java.nio.file.AccessDeniedException: /a/b',
        "PathAccessException: Cannot open file, path = '/a/b' (OS Error: "
            'Operation not permitted, errno = 1)',
        "PathAccessException: Cannot open file, path = '/a/b' (OS Error: "
            'Keine Berechtigung, errno = 13)',
        r"PathAccessException: Cannot open file, path = 'C:\a' (OS Error: "
            'Access is denied., errno = 5)',
      ]);
    });

    test('the line', () {
      says(DownloadProblem.siteBusy, [
        'java.net.ProtocolException: unexpected end of stream',
        'java.io.IOException: unexpected end of stream on Connection',
        'java.net.UnknownHostException: Unable to resolve host "films.example"',
        'java.net.ConnectException: Failed to connect to films.example',
        'java.net.SocketException: Connection reset',
        'java.net.SocketTimeoutException: timeout',
        'java.net.NoRouteToHostException: No route to host',
        'java.net.PortUnreachableException: ECONNREFUSED',
        'javax.net.ssl.SSLHandshakeException: Handshake failed',
        'javax.net.ssl.SSLException: Read error',
        "SocketException: Failed host lookup: 'films.example' (OS Error: No "
            'address associated with hostname, errno = 7)',
        "ClientException with SocketException: Failed host lookup: "
            "'films.example' (OS Error: nodename nor servname provided, "
            'errno = 8), uri=https://films.example/a',
        'ClientException: Connection closed while receiving data, '
            'uri=https://films.example/a',
        'HandshakeException: Handshake error in client (OS Error: '
            'CERTIFICATE_VERIFY_FAILED)',
        'TlsException: Failure trusting builtin roots',
      ]);
    });

    test('a network the system forbids is the line, not the folder', () {
      says(DownloadProblem.siteBusy, [
        'java.net.SocketException: socket failed: EPERM (Operation not '
            'permitted)',
        'SocketException: Connection failed (OS Error: Permission denied, '
            'errno = 13)',
      ]);
    });

    test('nothing else does', () {
      says(null, [
        '',
        'None',
        'java.net.MalformedURLException: no protocol',
        'java.net.URISyntaxException: Illegal character',
        'java.net.ProtocolException: Too many follow-up requests: 21',
        'java.io.IOException: read failed: EIO (I/O error)',
        "FileSystemException: Cannot open file, path = '/a/b' (OS Error: No "
            'such file or directory, errno = 2)',
        'Failed to enqueue chunk task with id 1',
        'Cannot resume: ETag is not identical, or is weak',
        'the text of a java.net.SocketException: inside another',
      ]);
    });
  });

  test('no exception, or a strange one, gives no reason', () {
    expect(v2ProblemOf(null), isNull);
    expect(v2ProblemOf('TaskConnectionException'), isNull);
    expect(v2ProblemOf(const <String, Object?>{}), isNull);
    expect(
      v2ProblemOf(const {
        'type': 5,
        'httpResponseCode': '403',
        'description': ['EACCES'],
      }),
      isNull,
    );
  });
}

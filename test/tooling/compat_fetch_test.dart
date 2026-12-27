// Plan 2K, Task 2K-6: the compatibility set's pins, and the tool that fetches
// and checks the set (Ruling 2K-5; tool/compat/fetch.dart).
//
// Nothing here reaches a real host. A loopback server plays the two
// repositories, a RawAddress points the tool at it, and a fake head stands in
// for `git ls-remote`. The listings, files and pins are Dart strings and
// bytes, never files under test/ (the owner's rule: no third-party extension
// in the repository). Each run of the command line has a root of its own,
// laid out as the repository is: its pins at tool/compat/pins.yaml, its set in
// build/compat.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import '../../tool/compat/fetch.dart' show gitHead, runFetch;
import '../../tool/compat/src/compat_fetch.dart';
import '../../tool/compat/src/compat_pins.dart';

/// The repositories the server plays.
const _cs = 'cs/extensions';
const _nuvio = 'nuvio/providers';

/// The pins' commits: the CloudStream build and its source, and the Nuvio
/// template's.
final _builds = 'a' * 40;
final _master = 'b' * 40;
final _commit = 'c' * 40;

/// The two pinned plugins' files.
final _alpha = utf8.encode('the Alpha plugin, version 3');
final _beta = utf8.encode('the Beta plugin, version 7');

/// The template, and its blob as `git hash-object` names it.
final _template = utf8.encode('hello\n');
const _templateBlob = 'ce013625030ba8dba906f756967f9e9ca394464a';

/// Bytes of the template's size that are not the template, and their blob.
final _otherTemplate = utf8.encode('hellO\n');
const _otherTemplateBlob = '4b32b59cf6f008703c95a6d2284f027e6ef86b54';

String _hash(List<int> bytes) => '${sha256.convert(bytes)}';

/// Pins of AlphaProvider at version 3 and BetaProvider at 7, and the
/// template, over the server's repositories, in the committed file's form.
String _pins({int templateSize = 6}) =>
    '''
cloudstream:
  repository: $_cs
  listing: {ref: builds, path: plugins.json}
  builds: $_builds
  master: $_master
  plugins:
    - {internalName: AlphaProvider, version: 3, fileSize: ${_alpha.length}, sha256: ${_hash(_alpha)}}
    - {internalName: BetaProvider, version: 7, fileSize: ${_beta.length}, sha256: ${_hash(_beta)}}
nuvio:
  repository: $_nuvio
  commit: $_commit
  path: providers/_template.js
  size: $templateSize
  blob: $_templateBlob
''';

/// A listing entry for [name] at [version], describing [bytes], its file at
/// [url].
Map<String, Object?> _entry(
  String name,
  int version,
  List<int> bytes,
  Uri url,
) => {
  'internalName': name,
  'name': name,
  'version': version,
  'fileSize': bytes.length,
  'fileHash': 'sha256-${_hash(bytes)}',
  'url': '$url',
};

/// The repositories, played by a loopback server.
final class _Repos {
  _Repos(this.server);

  final TestHttpServer server;

  /// Where a repository's file is on the server.
  Uri raw(String repository, String ref, String path) =>
      server.base.resolve('$repository/$ref/$path');

  /// Serves [bytes] at [path].
  void serve(String path, List<int> bytes) =>
      server.route('/$path', (request) async {
        request.response.add(bytes);
        await request.response.close();
      });

  /// Serves [bytes] as [name]'s file on builds, and gives its listing entry
  /// at [version], describing [listed], or the bytes themselves.
  Map<String, Object?> plugin(
    String name,
    int version,
    List<int> bytes, {
    List<int>? listed,
  }) {
    serve('$_cs/builds/$name.cs3', bytes);
    return _entry(
      name,
      version,
      listed ?? bytes,
      raw(_cs, 'builds', '$name.cs3'),
    );
  }

  /// Serves [entries] as the listing at [ref], or on builds.
  void listing(List<Map<String, Object?>> entries, {String? ref}) => serve(
    '$_cs/${ref ?? 'builds'}/plugins.json',
    utf8.encode(jsonEncode(entries)),
  );

  /// Serves [bytes] as the template at [commit], or at the pins' commit.
  void template(List<int> bytes, {String? commit}) =>
      serve('$_nuvio/${commit ?? _commit}/providers/_template.js', bytes);

  /// Serves the pins' plugins and template as they were pinned: the listing
  /// live on builds, and at the build's commit, as pin reads it.
  void asPinned() {
    final entries = [
      plugin('AlphaProvider', 3, _alpha),
      plugin('BetaProvider', 7, _beta),
    ];
    listing(entries);
    listing(entries, ref: _builds);
    template(_template);
  }

  /// The paths asked for so far, in order.
  List<String> get asked => [for (final r in server.requests) r.path];
}

/// A folder of its own, deleted after the test.
Directory _folder() {
  final dir = Directory.systemTemp.createTempSync('compat_fetch');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

/// A root laid out as the repository is, with [pins] at
/// tool/compat/pins.yaml.
Directory _root(String pins) {
  final root = _folder();
  File(p.join(root.path, 'tool', 'compat', 'pins.yaml'))
    ..createSync(recursive: true)
    ..writeAsStringSync(pins);
  return root;
}

/// The set's folder under [root]: build/compat.
Directory _setOf(Directory root) =>
    Directory(p.join(root.path, 'build', 'compat'));

/// The names in [dir], sorted.
List<String> _names(Directory dir) =>
    [for (final entity in dir.listSync()) p.basename(entity.path)]..sort();

/// The fetched set in [dir], read with the tool's reader.
FetchedSet _fetched(Directory dir) =>
    FetchedSet.parse(File(p.join(dir.path, 'fetched.json')).readAsStringSync());

/// A head that a fetch never asks for.
Future<String> _noHead(String repository, String ref) async =>
    fail('fetch asked git for $repository $ref');

void main() {
  late TestHttpServer server;
  late _Repos repos;
  late HttpClient client;

  setUp(() async {
    server = await TestHttpServer.start();
    repos = _Repos(server);
    client = HttpClient();
  });
  tearDown(() async {
    client.close(force: true);
    await server.close();
  });

  // Runs the command line on [root], against the server unless [raw] says
  // else, with the tool's own bounds unless a case shortens them.
  Future<({int code, String out, String err})> run(
    List<String> args,
    Directory root, {
    RawAddress? raw,
    Future<String> Function(String repository, String ref)? head,
    FetchPatience patience = const FetchPatience(),
    Duration headPatience = const Duration(seconds: 60),
  }) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runFetch(
      args,
      out: out,
      err: err,
      root: root,
      raw: raw ?? repos.raw,
      client: client,
      head: head ?? _noHead,
      patience: patience,
      headPatience: headPatience,
    );
    return (code: code, out: '$out', err: '$err');
  }

  test('a file whose bytes match its pin is pinned, kept as '
      '<internalName>.cs3, and fetched.json says so', () async {
    repos.asPinned();
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'pinned',
      'version': 3,
      'file': 'AlphaProvider.cs3',
      'size': _alpha.length,
      'hash': _hash(_alpha),
    });
    expect(
      File(p.join(out.path, 'AlphaProvider.cs3')).readAsBytesSync(),
      _alpha,
    );
    expect(_names(out), [
      'AlphaProvider.cs3',
      'BetaProvider.cs3',
      '_template.js',
      'fetched.json',
    ]);
    final written = _fetched(out);
    expect(written.toJson(), set.toJson());
    expect(written.rows.map((row) => row.state), [
      FetchState.pinned,
      FetchState.pinned,
      FetchState.pinned,
    ]);
    expect(written.ok, isTrue);
  });

  test("a file rebuilt at the same version, matching the listing's own hash "
      "but not the pin's, is kept as rebuilt; exit 0", () async {
    final rebuilt = utf8.encode('the Alpha plugin, version 3, built again');
    repos
      ..listing([
        repos.plugin('AlphaProvider', 3, rebuilt),
        repos.plugin('BetaProvider', 7, _beta),
      ])
      ..template(_template);
    final root = _root(_pins());
    final result = await run(['fetch'], root);
    expect(result.code, 0, reason: result.err);
    final dir = _setOf(root);
    expect(
      File(p.join(dir.path, 'AlphaProvider.cs3')).readAsBytesSync(),
      rebuilt,
    );
    final alpha = _fetched(dir).rows.first;
    expect(alpha.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'rebuilt',
      'version': 3,
      'file': 'AlphaProvider.cs3',
      'size': rebuilt.length,
      'hash': _hash(rebuilt),
      'reason': 'rebuilt at the same version',
    });
    expect(alpha.hash, isNot(_hash(_alpha)));
    expect(_fetched(dir).ok, isTrue);
    expect(result.out, contains('AlphaProvider: rebuilt'));
  });

  test('a listing at another version is moved on: no file kept, the row says '
      're-pin; exit 1', () async {
    repos
      ..listing([
        repos.plugin('AlphaProvider', 4, _alpha),
        repos.plugin('BetaProvider', 7, _beta),
      ])
      ..template(_template);
    final root = _root(_pins());
    final result = await run(['fetch'], root);
    expect(result.code, 1, reason: result.err);
    final dir = _setOf(root);
    expect(_names(dir), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
    final set = _fetched(dir);
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'movedOn',
      'version': 4,
      'reason': 'moved on: re-pin',
    });
    expect(set.ok, isFalse);
    // Its file is never asked for.
    expect(repos.asked, isNot(contains('/$_cs/builds/AlphaProvider.cs3')));
    expect(result.out, contains('re-pin'));
  });

  test('a plugin gone from the listing is missing; exit 1', () async {
    repos
      ..listing([repos.plugin('AlphaProvider', 3, _alpha)])
      ..template(_template);
    final root = _root(_pins());
    final result = await run(['fetch'], root);
    expect(result.code, 1, reason: result.err);
    final dir = _setOf(root);
    expect(_names(dir), ['AlphaProvider.cs3', '_template.js', 'fetched.json']);
    final rows = _fetched(dir).rows;
    expect(rows.map((row) => row.state), [
      FetchState.pinned,
      FetchState.missing,
      FetchState.pinned,
    ]);
    expect(rows[1].toJson(), {
      'system': 'cloudstream',
      'name': 'BetaProvider',
      'state': 'missing',
      'reason': 'gone from the listing',
    });
  });

  test("bytes that match neither the listing's size nor its hash are failed, "
      'and no part file is left', () async {
    final cut = utf8.encode('the Alpha plug');
    repos
      ..listing([
        repos.plugin('AlphaProvider', 3, cut, listed: _alpha),
        repos.plugin('BetaProvider', 7, _beta),
      ])
      ..template(_template);
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'size': cut.length,
      'hash': _hash(cut),
      'reason': 'size or hash matches neither the pin nor the listing',
    });
    expect(repos.asked, contains('/$_cs/builds/AlphaProvider.cs3'));
    expect(_names(out), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
    expect(set.ok, isFalse);
  });

  test('with nothing reachable every row is failed, naming the host, no part '
      'file is left, fetched.json is still written; exit 1', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    Uri nowhere(String repository, String ref, String path) => Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: port,
      path: '/$repository/$ref/$path',
    );
    final root = _root(_pins());
    final result = await run(['fetch'], root, raw: nowhere);
    expect(result.code, 1, reason: result.err);
    final dir = _setOf(root);
    expect(_names(dir), ['fetched.json']);
    final rows = _fetched(dir).rows;
    expect(rows.map((row) => (row.system, row.name)), [
      ('cloudstream', 'AlphaProvider'),
      ('cloudstream', 'BetaProvider'),
      ('nuvio', 'providers/_template.js'),
    ]);
    for (final row in rows) {
      expect(row.state, FetchState.failed, reason: row.name);
      expect(
        row.reason,
        'could not reach 127.0.0.1 (SocketException)',
        reason: row.name,
      );
      expect((row.file, row.size, row.hash), (null, null, null));
    }
    expect(result.out, contains('127.0.0.1'));
  });

  test('a download that breaks off fails its row, naming the host, and leaves '
      'no part file', () async {
    // Alpha's file and the template each promise 100 bytes, send 10, and
    // hang up: a network that drops mid-download.
    Future<void> breakOff(HttpRequest request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket
        ..add(ascii.encode('HTTP/1.1 200 OK\r\ncontent-length: 100\r\n\r\n'))
        ..add(List.filled(10, 0x61));
      await socket.flush();
      socket.destroy();
    }

    repos.listing([
      repos.plugin('AlphaProvider', 3, _alpha),
      repos.plugin('BetaProvider', 7, _beta),
    ]);
    server
      ..route('/$_cs/builds/AlphaProvider.cs3', breakOff)
      ..route('/$_nuvio/$_commit/providers/_template.js', breakOff);
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'could not read from 127.0.0.1 (HttpException)',
    });
    expect(set.rows.last.toJson(), {
      'system': 'nuvio',
      'name': 'providers/_template.js',
      'state': 'failed',
      'reason': 'could not read from 127.0.0.1 (HttpException)',
    });
    expect(
      repos.asked,
      containsAll([
        '/$_cs/builds/AlphaProvider.cs3',
        '/$_nuvio/$_commit/providers/_template.js',
      ]),
    );
    expect(_names(out), ['BetaProvider.cs3', 'fetched.json']);
  });

  test('a 404 or a 500 fails its row by its status, naming the host; exit '
      '1', () async {
    repos.listing([
      // Alpha's file is where the server routes nothing: a 404.
      _entry('AlphaProvider', 3, _alpha, repos.raw(_cs, 'builds', 'Gone.cs3')),
      repos.plugin('BetaProvider', 7, _beta),
    ]);
    // The template's own bytes, under a 500.
    server.route('/$_nuvio/$_commit/providers/_template.js', (request) async {
      request.response
        ..statusCode = HttpStatus.internalServerError
        ..add(_template);
      await request.response.close();
    });
    final root = _root(_pins());
    final result = await run(['fetch'], root);
    expect(result.code, 1, reason: result.err);
    final dir = _setOf(root);
    final rows = _fetched(dir).rows;
    expect(rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'HTTP 404 from 127.0.0.1',
    });
    expect(rows.last.toJson(), {
      'system': 'nuvio',
      'name': 'providers/_template.js',
      'state': 'failed',
      'reason': 'HTTP 500 from 127.0.0.1',
    });
    expect(_names(dir), ['BetaProvider.cs3', 'fetched.json']);
  });

  test('a host that never answers fails its row once the answer wait is over, '
      'naming the host; exit 1', () async {
    repos.asPinned();
    // Alpha's file: the request is read, and never answered.
    server.route(
      '/$_cs/builds/AlphaProvider.cs3',
      (request) => Completer<void>().future,
    );
    final root = _root(_pins());
    final result = await run(
      ['fetch'],
      root,
      patience: const FetchPatience(answer: Duration(seconds: 1)),
    );
    expect(result.code, 1, reason: result.err);
    final dir = _setOf(root);
    final rows = _fetched(dir).rows;
    expect(rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'could not reach 127.0.0.1 (TimeoutException)',
    });
    expect(rows.skip(1).map((row) => row.state), [
      FetchState.pinned,
      FetchState.pinned,
    ]);
    expect(_names(dir), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('a host that stalls mid-file fails its row once the gap wait is over, '
      'naming the host, and leaves no part file', () async {
    repos.asPinned();
    // Alpha's file: its first 5 bytes, then nothing, the connection held.
    server.route('/$_cs/builds/AlphaProvider.cs3', (request) async {
      request.response
        ..contentLength = _alpha.length
        ..add(_alpha.sublist(0, 5));
      await request.response.flush();
      await Completer<void>().future;
    });
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
      patience: const FetchPatience(gap: Duration(seconds: 1)),
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'could not read from 127.0.0.1 (TimeoutException)',
    });
    expect(_names(out), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('a host that trickles a file, each piece inside the gap wait, fails its '
      'row at the whole-file deadline, and leaves no part file', () async {
    repos.asPinned();
    // Alpha's own bytes, one every 100 ms: the whole would take 2.7 s, and
    // no gap is longer than 100 ms.
    server.route('/$_cs/builds/AlphaProvider.cs3', (request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      var gone = false;
      socket.listen(
        null,
        onDone: () => gone = true,
        onError: (Object _) => gone = true,
      );
      try {
        socket.add(
          ascii.encode(
            'HTTP/1.1 200 OK\r\ncontent-length: ${_alpha.length}\r\n\r\n',
          ),
        );
        for (final byte in _alpha) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (gone) break;
          socket.add([byte]);
          await socket.flush();
        }
      } on SocketException {
        // The client hung up mid-write.
      } finally {
        socket.destroy();
      }
    });
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
      patience: const FetchPatience(
        gap: Duration(seconds: 5),
        file: Duration(seconds: 1),
      ),
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'could not read from 127.0.0.1 (TimeoutException)',
    });
    expect(_names(out), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('the whole-file deadline counts from the asking, not the answer: a '
      'file answered late fails its row at the deadline, though from the '
      'answer it would have come in time', () async {
    repos.asPinned();
    // Alpha's file: the answer 1.5 s after the asking, inside the answer
    // wait, with all but the last byte, and that byte 2.25 s later, inside
    // the gap wait. Counted from the asking, the 3 s deadline falls before
    // the last byte (3.75 s); counted from the answer, after it (4.5 s).
    server.route('/$_cs/builds/AlphaProvider.cs3', (request) async {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final socket = await request.response.detachSocket(writeHeaders: false);
      var gone = false;
      socket.listen(
        null,
        onDone: () => gone = true,
        onError: (Object _) => gone = true,
      );
      try {
        socket
          ..add(
            ascii.encode(
              'HTTP/1.1 200 OK\r\ncontent-length: ${_alpha.length}\r\n\r\n',
            ),
          )
          ..add(_alpha.sublist(0, _alpha.length - 1));
        await socket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 2250));
        if (!gone) {
          socket.add(_alpha.sublist(_alpha.length - 1));
          await socket.flush();
        }
      } on SocketException {
        // The client hung up mid-write.
      } finally {
        socket.destroy();
      }
    });
    final out = _folder();
    final set = await fetchSet(
      CompatPins.parse(_pins()),
      out,
      raw: repos.raw,
      client: client,
      patience: const FetchPatience(
        answer: Duration(seconds: 10),
        gap: Duration(seconds: 10),
        file: Duration(seconds: 3),
      ),
    );
    expect(set.rows.first.toJson(), {
      'system': 'cloudstream',
      'name': 'AlphaProvider',
      'state': 'failed',
      'version': 3,
      'reason': 'could not read from 127.0.0.1 (TimeoutException)',
    });
    expect(_names(out), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('the Nuvio template is fetched at its commit and checked by its size '
      'and git blob hash', () async {
    repos
      ..asPinned()
      // The branch has moved on: a fetch at the branch would keep this.
      ..serve(
        '$_nuvio/template/providers/_template.js',
        utf8.encode('the branch, moved on\n'),
      );
    final out = _folder();
    Future<FetchedSet> fetch({int templateSize = 6}) => fetchSet(
      CompatPins.parse(_pins(templateSize: templateSize)),
      out,
      raw: repos.raw,
      client: client,
    );

    var template = (await fetch()).rows.last;
    expect(template.toJson(), {
      'system': 'nuvio',
      'name': 'providers/_template.js',
      'state': 'pinned',
      'file': '_template.js',
      'size': 6,
      'hash': _templateBlob,
    });
    expect(File(p.join(out.path, '_template.js')).readAsBytesSync(), _template);
    expect(repos.asked, contains('/$_nuvio/$_commit/providers/_template.js'));
    expect(
      repos.asked,
      isNot(contains('/$_nuvio/template/providers/_template.js')),
    );

    // Other bytes of the same size: the blob tells them apart.
    repos.template(_otherTemplate);
    template = (await fetch()).rows.last;
    expect(template.toJson(), {
      'system': 'nuvio',
      'name': 'providers/_template.js',
      'state': 'failed',
      'size': 6,
      'hash': _otherTemplateBlob,
      'reason': 'size or blob differs from the pin',
    });
    expect(_names(out), isNot(contains('_template.js')));

    // The template's own bytes, under a pin of another size.
    repos.template(_template);
    template = (await fetch(templateSize: 7)).rows.last;
    expect(template.state, FetchState.failed);
    expect(template.reason, 'size or blob differs from the pin');
    expect(_names(out), [
      'AlphaProvider.cs3',
      'BetaProvider.cs3',
      'fetched.json',
    ]);
  });

  test("a folder holding anything but a fetched set's own files is refused, "
      'and nothing is written; exit 2', () async {
    repos.asPinned();
    final root = _root(_pins());

    // A folder of someone else's: a file and no fetched.json.
    final dir = _setOf(root)..createSync(recursive: true);
    File(p.join(dir.path, 'notes.txt')).writeAsStringSync('mine');
    var result = await run(['fetch'], root);
    expect(result.code, 2);
    expect(result.err, contains('notes.txt'));
    expect(result.out, isEmpty);
    expect(_names(dir), ['notes.txt']);
    expect(File(p.join(dir.path, 'notes.txt')).readAsStringSync(), 'mine');

    // A fetched set, with a file beside it that the set does not name.
    final other = Directory(p.join(root.path, 'other'))..createSync();
    final earlier = FetchedSet(DateTime.utc(2026, 11, 21), const [
      FetchedRow(
        system: 'nuvio',
        name: 'providers/_template.js',
        state: FetchState.pinned,
        file: '_template.js',
        size: 6,
        hash: _templateBlob,
      ),
    ]).toJson();
    File(p.join(other.path, 'fetched.json')).writeAsStringSync(earlier);
    File(p.join(other.path, '_template.js')).writeAsBytesSync(_template);
    File(p.join(other.path, 'Stray.cs3')).writeAsBytesSync(_alpha);
    result = await run(['fetch', '--out', other.path], root);
    expect(result.code, 2);
    expect(result.err, contains('Stray.cs3'));
    expect(_names(other), ['Stray.cs3', '_template.js', 'fetched.json']);
    expect(
      File(p.join(other.path, 'fetched.json')).readAsStringSync(),
      earlier,
    );

    // A file where the folder should be.
    final file = File(p.join(root.path, 'a-file'))..writeAsStringSync('mine');
    result = await run(['fetch', '--out', file.path], root);
    expect(result.code, 2);
    expect(file.readAsStringSync(), 'mine');

    expect(repos.asked, isEmpty);
    expect(_names(root), ['a-file', 'build', 'other', 'tool']);
    expect(_names(Directory(p.join(root.path, 'build'))), ['compat']);
    expect(_names(dir), ['notes.txt']);
  });

  test('an unusable command line is refused, and nothing is written or '
      'asked; exit 2', () async {
    repos.asPinned();
    final root = _root(_pins());
    for (final args in [
      <String>[],
      ['fetsh'],
      ['fetch', 'now'],
      ['fetch', '--out'],
      ['fetch', '--out', 'a', '--out', 'b'],
      ['fetch', '--into', 'a'],
      ['pin', '--out='],
    ]) {
      final result = await run(args, root);
      expect(result.code, 2, reason: '$args');
      expect(result.out, isEmpty, reason: '$args');
      expect(result.err, contains('Usage:'), reason: '$args');
    }
    expect(repos.asked, isEmpty);
    expect(_names(root), ['tool']);
    expect(
      File(p.join(root.path, 'tool', 'compat', 'pins.yaml')).readAsStringSync(),
      _pins(),
    );
  });

  // The source breaks its lines where its placeholders sit, so the printed
  // lines are what this case reads.
  test('--help gives the bounds in a paragraph of their own, its lines filled '
      'evenly', () async {
    final result = await run(['--help'], _root(_pins()));
    expect(result.code, 0, reason: result.err);
    expect(
      result.out,
      contains(
        '\n\n'
        'A host gets 60 s to answer, and 60 s between two pieces of a file; a whole\n'
        'file must come within 120 s of the asking. git gets 60 s for each head.\n'
        '\n',
      ),
    );
  });

  test("an earlier fetch's files are deleted before the new fetch", () async {
    repos.asPinned();
    final root = _root(_pins());
    expect((await run(['fetch'], root)).code, 0);
    final dir = _setOf(root);
    expect(_names(dir), [
      'AlphaProvider.cs3',
      'BetaProvider.cs3',
      '_template.js',
      'fetched.json',
    ]);

    // Alpha has moved on. The listing's handler looks at the folder as the
    // new fetch asks for it.
    List<String>? asTheFetchBegan;
    server.route('/$_cs/builds/plugins.json', (request) async {
      asTheFetchBegan = _names(dir);
      request.response.write(
        jsonEncode([
          _entry(
            'AlphaProvider',
            4,
            _alpha,
            repos.raw(_cs, 'builds', 'AlphaProvider.cs3'),
          ),
          _entry(
            'BetaProvider',
            7,
            _beta,
            repos.raw(_cs, 'builds', 'BetaProvider.cs3'),
          ),
        ]),
      );
      await request.response.close();
    });
    final result = await run(['fetch'], root);
    expect(result.code, 1, reason: result.err);
    expect(asTheFetchBegan, isEmpty);
    expect(_names(dir), ['BetaProvider.cs3', '_template.js', 'fetched.json']);
    expect(_fetched(dir).rows.first.state, FetchState.movedOn);
  });

  test('pin writes the current entries as a pins file to --out and stdout, '
      'and never to tool/compat/pins.yaml', () async {
    // Since the pins: a new build, Alpha rebuilt and Beta at version 8, and a
    // new commit of the template's.
    final builds = 'd' * 40;
    final master = 'e' * 40;
    final commit = 'f' * 40;
    final alpha = utf8.encode('the Alpha plugin, version 3, built again');
    final beta = utf8.encode('the Beta plugin, version 8');
    repos
      ..listing([
        _entry('AlphaProvider', 3, alpha, repos.raw(_cs, builds, 'A.cs3')),
        _entry('BetaProvider', 8, beta, repos.raw(_cs, builds, 'B.cs3')),
        _entry('GammaProvider', 1, _beta, repos.raw(_cs, builds, 'G.cs3')),
      ], ref: builds)
      ..template(_otherTemplate, commit: commit);
    final heads = {
      (_cs, 'builds'): builds,
      (_cs, 'master'): master,
      (_nuvio, 'template'): commit,
    };
    Future<String> head(String repository, String ref) async =>
        heads[(repository, ref)] ?? fail('no head for $repository $ref');
    final root = _root(_pins());
    final committed = File(p.join(root.path, 'tool', 'compat', 'pins.yaml'));
    final proposal = p.join(root.path, 'proposal.yaml');

    final result = await run(['pin', '--out', proposal], root, head: head);
    expect(result.code, 0, reason: result.err);
    expect(result.out, File(proposal).readAsStringSync());
    final pins = CompatPins.parse(result.out);
    expect((pins.buildsCommit, pins.masterCommit), (builds, master));
    expect(pins.plugins, [
      CloudStreamPin(
        internalName: 'AlphaProvider',
        version: 3,
        fileSize: alpha.length,
        sha256: _hash(alpha),
      ),
      CloudStreamPin(
        internalName: 'BetaProvider',
        version: 8,
        fileSize: beta.length,
        sha256: _hash(beta),
      ),
    ]);
    expect(
      (pins.nuvioCommit, pins.nuvioSize, pins.nuvioBlob),
      (commit, 6, _otherTemplateBlob),
    );
    expect(
      (
        pins.cloudStreamRepository,
        pins.listingRef,
        pins.listingPath,
        pins.nuvioRepository,
        pins.nuvioPath,
      ),
      (_cs, 'builds', 'plugins.json', _nuvio, 'providers/_template.js'),
    );
    // It reads the entries, never the plugins' files.
    expect(repos.asked, [
      '/$_cs/$builds/plugins.json',
      '/$_nuvio/$commit/providers/_template.js',
    ]);
    expect(committed.readAsStringSync(), _pins());

    // Told to write the committed pins, it refuses before it asks anything,
    // and writes nothing.
    final refused = await run(
      ['pin', '--out', 'tool/compat/pins.yaml'],
      root,
      head: head,
    );
    expect(refused.code, 2);
    expect(refused.out, isEmpty);
    expect(refused.err, contains('tool/compat/pins.yaml'));
    expect(repos.asked, hasLength(2));
    expect(committed.readAsStringSync(), _pins());
  });

  test('with no --out, pin writes build/compat-pins.proposed.yaml, outside '
      "the set's folder, so a fetch after it still runs", () async {
    repos.asPinned();
    final heads = {
      (_cs, 'builds'): _builds,
      (_cs, 'master'): _master,
      (_nuvio, 'template'): _commit,
    };
    final root = _root(_pins());
    final pinned = await run(
      ['pin'],
      root,
      head: (repository, ref) async =>
          heads[(repository, ref)] ?? fail('no head for $repository $ref'),
    );
    expect(pinned.code, 0, reason: pinned.err);
    final proposal = File(
      p.join(root.path, 'build', 'compat-pins.proposed.yaml'),
    );
    expect(proposal.readAsStringSync(), pinned.out);
    // Nothing has moved since the pins, so it proposes the pins themselves.
    expect(pinned.out, CompatPins.parse(_pins()).toYaml());
    expect(p.isWithin(_setOf(root).path, proposal.path), isFalse);

    final fetched = await run(['fetch'], root);
    expect(fetched.code, 0, reason: fetched.err);
    expect(_names(_setOf(root)), [
      'AlphaProvider.cs3',
      'BetaProvider.cs3',
      '_template.js',
      'fetched.json',
    ]);
    expect(proposal.readAsStringSync(), pinned.out);
    expect(
      File(p.join(root.path, 'tool', 'compat', 'pins.yaml')).readAsStringSync(),
      _pins(),
    );
  });

  // Ruling 2K-58 (m2): the device suites read the fetched set, never the
  // pins, so a new pin reaches them only through a fetch after it.
  test("pin's closing line says to fetch the set again once its proposal is "
      'copied in', () async {
    repos.asPinned();
    final heads = {
      (_cs, 'builds'): _builds,
      (_cs, 'master'): _master,
      (_nuvio, 'template'): _commit,
    };
    final pinned = await run(
      ['pin'],
      _root(_pins()),
      head: (repository, ref) async =>
          heads[(repository, ref)] ?? fail('no head for $repository $ref'),
    );
    expect(pinned.code, 0, reason: pinned.err);
    expect(
      pinned.err,
      'Wrote build/compat-pins.proposed.yaml: review it, then copy it into '
      'tool/compat/pins.yaml, and fetch the set again.\n',
    );
  });

  test("--help says to fetch the set again once pin's proposal is copied "
      'in', () async {
    final result = await run(['--help'], _root(_pins()));
    expect(result.code, 0, reason: result.err);
    expect(
      result.out,
      contains('and copy into tool/compat/pins.yaml, and fetch the set again.'),
    );
  });

  test('pin refuses an output that links to tool/compat/pins.yaml, at its '
      'default path or at --out, and writes nothing; exit 2', () async {
    repos.asPinned();
    final heads = {
      (_cs, 'builds'): _builds,
      (_cs, 'master'): _master,
      (_nuvio, 'template'): _commit,
    };
    Future<String> head(String repository, String ref) async =>
        heads[(repository, ref)] ?? fail('no head for $repository $ref');
    File pinsOf(Directory root) =>
        File(p.join(root.path, 'tool', 'compat', 'pins.yaml'));

    // Each in a root of its own: a link at the default output, and a link at
    // a path --out names.
    final byDefault = _root(_pins());
    final proposal = Link(
      p.join(byDefault.path, 'build', 'compat-pins.proposed.yaml'),
    )..createSync(pinsOf(byDefault).path, recursive: true);
    final atOut = _root(_pins());
    final mine = Link(p.join(atOut.path, 'mine.yaml'))
      ..createSync(pinsOf(atOut).path);
    final results = [
      await run(['pin'], byDefault, head: head),
      await run(['pin', '--out', 'mine.yaml'], atOut, head: head),
    ];

    expect([for (final result in results) result.code], [2, 2]);
    for (final result in results) {
      expect(result.out, isEmpty);
      expect(result.err, contains('tool/compat/pins.yaml'));
    }
    expect(pinsOf(byDefault).readAsStringSync(), _pins());
    expect(pinsOf(atOut).readAsStringSync(), _pins());
    // Neither asked anything, and both links are as they were.
    expect(repos.asked, isEmpty);
    expect(proposal.targetSync(), pinsOf(byDefault).path);
    expect(mine.targetSync(), pinsOf(atOut).path);
  });

  // The pins' own file under another name, which no path tells apart, only
  // the file's identity (Ruling 2K-39). ln makes the link, so the case skips
  // Windows (Ruling 2K-45, m6).
  test('pin refuses an output that is a hard link to tool/compat/pins.yaml, '
      'and writes nothing; exit 2', () async {
    repos.asPinned();
    final heads = {
      (_cs, 'builds'): _builds,
      (_cs, 'master'): _master,
      (_nuvio, 'template'): _commit,
    };
    Future<String> head(String repository, String ref) async =>
        heads[(repository, ref)] ?? fail('no head for $repository $ref');
    final root = _root(_pins());
    final pins = File(p.join(root.path, 'tool', 'compat', 'pins.yaml'));
    final hard = p.join(root.path, 'hard.yaml');
    final linked = Process.runSync('ln', [pins.path, hard]);
    expect(linked.exitCode, 0, reason: '${linked.stderr}');

    final result = await run(['pin', '--out', 'hard.yaml'], root, head: head);
    expect(result.code, 2);
    expect(result.out, isEmpty);
    expect(result.err, contains('tool/compat/pins.yaml'));
    expect(pins.readAsStringSync(), _pins());
    // It asked nothing, and the link is as it was.
    expect(repos.asked, isEmpty);
    expect(FileSystemEntity.identicalSync(hard, pins.path), isTrue);
  }, skip: Platform.isWindows ? 'ln makes the hard link' : null);

  test(
    'pin gives up on a head git does not give in time, naming the remote, and '
    'writes nothing; exit 1',
    () async {
      repos.asPinned();
      final root = _root(_pins());
      final result = await run(
        ['pin'],
        root,
        // No head ever comes.
        head: (repository, ref) => Completer<String>().future,
        headPatience: const Duration(milliseconds: 300),
      );
      expect(result.code, 1, reason: result.err);
      expect(result.out, isEmpty);
      expect(
        result.err,
        contains('git ls-remote timed out on github.com/$_cs after 300 ms'),
      );
      expect(repos.asked, isEmpty);
      expect(_names(root), ['tool']);
      expect(
        File(p.join(root.path, 'tool', 'compat', 'pins.yaml'))
            .readAsStringSync(),
        _pins(),
      );
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  // Past the head's bound the tool kills git, which leaves git's HTTP helper
  // behind, and the helper would linger on a stalled connection: git's own
  // low-speed bound ends it (Ruling 2K-39). A script stands in for git: it
  // notes the bound, the prompt switch and its arguments, and gives two
  // heads, the branch's and a longer name's.
  test("pin's git ls-remote runs under git's low-speed bound, 1 byte a "
      'second for 60 s, and never prompts; the head is the line naming the '
      'branch', () async {
    final bin = _folder();
    final seen = File(p.join(bin.path, 'seen'));
    final git = File(p.join(bin.path, 'git'))
      ..writeAsStringSync(
        '#!/bin/sh\n'
        'echo "\$GIT_HTTP_LOW_SPEED_LIMIT \$GIT_HTTP_LOW_SPEED_TIME '
        '\$GIT_TERMINAL_PROMPT" > "${seen.path}"\n'
        'echo "\$@" >> "${seen.path}"\n'
        r"printf '%s\trefs/heads/builds-old\n%s\trefs/heads/builds\n' "
        "'$_master' '$_builds'\n",
      );
    final made = Process.runSync('chmod', ['+x', git.path]);
    expect(made.exitCode, 0, reason: '${made.stderr}');

    expect(await gitHead(_cs, 'builds', executable: git.path), _builds);
    expect(seen.readAsLinesSync(), [
      '1 60 0',
      'ls-remote --exit-code ${Uri.https('github.com', '/$_cs')} '
          'refs/heads/builds',
    ]);
  }, skip: Platform.isWindows ? 'a shell script stands in for git' : null);

  test('the committed pins parse: five plugins and the template, and no '
      'address in the file', () {
    final text = File('tool/compat/pins.yaml').readAsStringSync();
    final pins = CompatPins.parse(text);
    expect(pins.cloudStreamRepository, 'recloudstream/extensions');
    expect(pins.plugins.map((pin) => pin.internalName), [
      'DailymotionProvider',
      'InternetArchiveProvider',
      'InvidiousProvider',
      'TwitchProvider',
      'YoutubeProvider',
    ]);
    expect(pins.nuvioRepository, 'yoruix/nuvio-providers');
    expect(pins.nuvioPath, 'providers/_template.js');
    // In the form pin writes, so a proposal's diff is its changes alone.
    expect(pins.toYaml(), text);
    for (final address in [
      '://',
      'http',
      'www.',
      'github',
      '.com',
      'jsdelivr',
    ]) {
      expect(text, isNot(contains(address)), reason: address);
    }
  });
}

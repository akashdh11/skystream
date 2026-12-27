import 'dart:io' show FileSystemException, OSError;
import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAndCut;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionFailureKinds, ExtensionFailureStore;
import 'package:sky_extensions/sky_extensions.dart';

/// Every code by the name rows hold. A name here never changes and never goes:
/// rows of people's databases are read by it. A new code is added at the end.
const _codeNames = [
  'empty',
  'badAddress',
  'unknownCode',
  'codeServiceBusy',
  'webPage',
  'notARepository',
  'broken',
  'emptyList',
  'tooMany',
  'noHost',
  'noConnection',
  'timeout',
  'insecure',
  'notFound',
  'refused',
  'rateLimited',
  'serverError',
  'needsPerson',
  'tooLarge',
  'noRoom',
  'badDownload',
  'wrongPlugin',
  'incompatible',
  'notListed',
  'nameClash',
  'systemOff',
  'reservedName',
  'noSpace',
  'filesMissing',
  'memory',
  'hung',
  'loadFailed',
  'unexpected',
  'changedKind',
  // Never stored: see "another system's file".
  'otherSystem',
  // Never stored: see "a Wi-Fi's sign-in".
  'signInWanted',
];

/// The codes that no row holds.
const _unstored = {CatalogFaultCode.otherSystem, CatalogFaultCode.signInWanted};

/// The codes a row may hold.
final _storedCodes = [
  for (final code in CatalogFaultCode.values)
    if (!_unstored.contains(code)) code,
];

/// The kinds by the name rows hold, as [_codeNames].
const _kindNames = [
  'notARepository',
  'unreachable',
  'needsPerson',
  'tooLarge',
  'badArchive',
  'incompatible',
  'alreadyAdded',
  'systemOff',
  'notListed',
  'nameClash',
  'unexpected',
];

/// The reader of the version before plan 6C, as it was: what an older app
/// makes of a row this one wrote.
String? _olderKindOf(String stored) {
  for (final kind in _kindNames) {
    if (stored.startsWith('$kind: ')) return kind;
  }
  return null;
}

/// A made-up key, as a path, a query, a user part or a host's label holds one.
const _key = 'a1s2d3f4g5h6j7k8';

/// Whether [text] holds the made-up key, for an expectation that prints none.
bool _leaks(Object? text) => '$text'.contains(_key);

void main() {
  test('the names of the codes and the kinds are the ones rows hold', () {
    expect([for (final code in CatalogFaultCode.values) code.name], _codeNames);
    expect([for (final kind in CatalogErrorKind.values) kind.name], _kindNames);
  });

  group('the stored form', () {
    test('reads back as the fault it was made of, for every code, and an '
        'older version reads its kind', () {
      for (final code in _storedCodes) {
        for (final (number, host) in const [
          (null, null),
          (404, null),
          (null, 'a.test'),
          (503, 'cdn.a.test'),
          (0, '::1'),
          (4194304, '10.0.0.1'),
        ]) {
          for (final kind in CatalogErrorKind.values) {
            final fault = CatalogFault(
              kind: kind,
              code: code,
              number: number,
              host: host,
            );
            final stored = fault.stored('a.test could not be reached');
            expect(catalogFaultOf(stored), fault);
            expect(_olderKindOf(stored), kind.name);
            expect(catalogErrorKindOf(stored), kind.name);
          }
        }
      }
    });

    test('is written as the plan has it', () {
      expect(
        CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.serverError,
          number: 503,
          host: 'a.test',
        ).stored('skystream:a.test could not be reached'),
        'unreachable: [serverError 503 a.test] '
        'skystream:a.test could not be reached',
      );
      expect(
        CatalogFault(
          kind: CatalogErrorKind.unexpected,
          code: CatalogFaultCode.noSpace,
        ).stored('FileSystemException'),
        'unexpected: [noSpace] FileSystemException',
      );
      expect(
        CatalogFault(kind: CatalogErrorKind.nameClash).stored('a clashes'),
        'nameClash: a clashes',
        reason: 'no code: as before',
      );
    });

    // The store redacts and cuts each text it is given, so the code must come
    // through that, whatever its host is called, and a text too long.
    test('comes out of the store with its code, however long its message and '
        'whatever its host is called', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final failures = ExtensionFailureStore(db);
      final long = '${'a-label-of-some-length.' * 10}test';
      for (final host in [
        'a.test',
        'token.test',
        'api-key.test',
        'my.secret.test',
        'auth.password.test',
        'cookie.test',
        'bearer.basic.test',
        'cafe:1234::1',
        long,
      ]) {
        final fault = CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.noConnection,
          number: 61,
          host: host,
        );
        expect(fault.host, host);
        const id = ExtensionId(ExtensionSystem.skystream, 'com.example.alpha');
        await failures.record(
          id,
          ExtensionFailureKinds.update,
          fault.stored('x: ${'long ' * 200}'),
        );
        final row = (await failures.list()).single;
        expect(row.message.length, lessThanOrEqualTo(500));
        expect(catalogFaultOf(row.message), fault, reason: host);
      }
    });

    test('no name of a code or a kind is one the redaction reads as a '
        "credential's", () {
      for (final name in {..._codeNames, ..._kindNames}) {
        expect(redactAndCut('$name=value'), '$name=value');
        expect(redactAndCut('$name: a-value-of-some-length'), contains('a-'));
      }
    });
  });

  group('reading what is stored', () {
    test("today's texts and v2's have no code, and v2's no kind", () {
      for (final kind in CatalogErrorKind.values) {
        for (final message in [
          'skystream:a.test could not be reached: HTTP 503 from a.test',
          'a.test needs you to open it and pass its check',
          'StateError',
          '',
        ]) {
          expect(
            catalogFaultOf('${kind.name}: $message'),
            CatalogFault(kind: kind),
          );
        }
      }
      for (final text in [
        'skystream:a.test could not be reached',
        'files missing',
        'Exception: Failed to load repository',
        'DioException [connection error]: SocketException',
        'HTTP 404',
        'unreachable',
        'unreachable:no space',
        '[noHost a.test] a text without a kind',
        ' unreachable: [noHost] x',
        '',
      ]) {
        expect(catalogFaultOf(text), CatalogFault(kind: null), reason: text);
      }
    });

    test("another system's file is stored as no repository, and never read "
        'back as anything else', () {
      for (final other in [null, ...ExtensionSystem.values]) {
        final stored = CatalogFault(
          kind: CatalogErrorKind.notARepository,
          code: CatalogFaultCode.otherSystem,
          otherSystem: other,
        ).stored('a.test is not a repository');
        expect(
          stored,
          'notARepository: [notARepository] a.test is not a repository',
        );
      }
      expect(
        catalogFaultOf('notARepository: [otherSystem] a.test is not one'),
        CatalogFault(kind: CatalogErrorKind.notARepository),
      );
    });

    test("a newer version's code reads as none, its number and host too", () {
      for (final brackets in [
        '[otherSystem nuvio]',
        '[somethingNew 12 a.test]',
        '[noHost a.test more]',
        '[noHost 12 13 a.test]',
        '[NoHost a.test]',
        '[nohost]',
      ]) {
        expect(
          catalogFaultOf('unreachable: $brackets a.test could not be reached'),
          CatalogFault(kind: CatalogErrorKind.unreachable),
          reason: brackets,
        );
      }
    });

    test('brackets not written so are read as none, never as an address', () {
      for (final brackets in [
        '[',
        '[]',
        '[ ]',
        '[noHost',
        '[noHost ]',
        '[noHost  a.test]',
        '[noHost -5 a.test]',
        '[noHost 99999999999999999999999 a.test]',
        '[noHost a.test:8443]',
        '[noHost a.test/$_key]',
        '[noHost a.test?k=$_key]',
        '[noHost $_key@a.test]',
        '[noHost https://a.test]',
        '[noHost a.test]glued',
        '[noHost ${'a' * 300}.test]',
      ]) {
        final read = catalogFaultOf('unreachable: $brackets x');
        expect(
          read == CatalogFault(kind: CatalogErrorKind.unreachable),
          isTrue,
          reason: 'one of the malformed brackets was read',
        );
      }
    });

    test('nothing makes it throw', () {
      final random = Random(6);
      final pieces = [
        'unreachable: ', '[', ']', ' ', 'noHost', 'timeout', '404', 'a.test', //
        ':',
        '\u0000',
        '\uD800',
        '\u{1F600}',
        '\n',
        'x' * 700,
        '-',
        '%',
        '9' * 40,
      ];
      for (var i = 0; i < 5000; i++) {
        final text = [
          for (var j = random.nextInt(9); j >= 0; j--)
            pieces[random.nextInt(pieces.length)],
        ].join();
        expect(() => catalogFaultOf(text), returnsNormally);
      }
    });
  });

  group('a fault holds', () {
    test('a host alone: with a port, a user, a path or a query it is none', () {
      CatalogFault at(String? host) => CatalogFault(
        kind: CatalogErrorKind.unreachable,
        code: CatalogFaultCode.noHost,
        host: host,
      );
      expect(at('A.Test').host, 'a.test');
      expect(at('fe80::1').host, 'fe80::1');
      expect(at('xn--bcher-kva.test').host, 'xn--bcher-kva.test');
      for (final odd in [
        null,
        '',
        '12345',
        'a.test:80',
        'a b.test',
        'a.test]',
        'https://a.test',
        'a.test/$_key',
        'a.test?k=$_key',
        'us3r:$_key@a.test',
        'a.test#$_key',
      ]) {
        expect(at(odd).host == null, isTrue, reason: 'an odd host was kept');
      }
    });

    test("no piece of a host that looks like a person's key", () {
      final fault = CatalogFault(
        kind: CatalogErrorKind.unreachable,
        code: CatalogFaultCode.timeout,
        host: '$_key.addon.test',
      );
      expect(fault.host == '….addon.test', isTrue);
      expect(_leaks(fault) || _leaks(fault.stored('x')), isFalse);
      // Nor one that some other hand stored.
      final read = catalogFaultOf('unreachable: [timeout $_key.addon.test] x');
      expect(read == fault, isTrue);
      // Its own form is read back as it is.
      expect(catalogFaultOf(fault.stored('x')) == fault, isTrue);
    });

    test('no host of which nothing is left but the marks of its keys', () {
      for (final typed in [
        '$_key.',
        '$_key.$_key',
        '$_key.$_key.$_key',
        '::',
      ]) {
        final fault = CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.noHost,
          host: typed,
        );
        expect(fault.host == null, isTrue, reason: 'no word of a host is left');
      }
      expect(
        catalogFaultOf('unreachable: [noHost ….….…] x').host == null,
        isTrue,
      );
    });

    test('no host at all where a key was typed alone, and the code stays', () {
      final fault = CatalogFault(
        kind: CatalogErrorKind.unreachable,
        code: CatalogFaultCode.noHost,
        host: _key,
      );
      expect(fault.host, isNull);
      expect(_leaks(fault) || _leaks(fault.stored('x')), isFalse);
      for (final stored in [
        fault.stored('x'),
        'unreachable: [noHost $_key] x',
      ]) {
        expect(catalogFaultOf(stored) == fault, isTrue);
      }
    });

    test('no number and no host without a code, and no number below 0', () {
      final bare = CatalogFault(
        kind: CatalogErrorKind.unreachable,
        number: 5,
        host: 'a.test',
      );
      expect((bare.number, bare.host), (null, null));
      expect(
        CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: CatalogFaultCode.unexpected,
          number: -1,
        ).number,
        isNull,
      );
    });
  });

  test("the error's own words come back from what is stored", () {
    for (final kind in [null, ...CatalogErrorKind.values]) {
      for (final code in [null, ..._storedCodes]) {
        for (final message in ['', 'It failed: HTTP 404', '[odd] words']) {
          // With no code nothing tells such words from a fault.
          if (code == null && message.startsWith('[')) continue;
          final fault = CatalogFault(
            kind: kind,
            code: kind == null ? null : code,
            number: 404,
            host: 'a.test',
          );
          final stored = fault.stored(message);
          expect(catalogMessageOf(stored), message, reason: stored);
          expect(catalogFaultOf(stored), fault, reason: stored);
        }
      }
    }
    // A newer version's code goes too, and v2's text is its own words.
    expect(catalogMessageOf('unreachable: [tooFar 3 a.test] It is'), 'It is');
    expect(catalogMessageOf('Exception: [x] It is'), 'Exception: [x] It is');
    expect(catalogMessageOf(''), '');
  });

  test('a status goes by what a person can do about it', () {
    for (final (code, statuses) in const [
      (CatalogFaultCode.notFound, [404, 410]),
      (CatalogFaultCode.refused, [401, 403, 451]),
      (CatalogFaultCode.timeout, [408]),
      (CatalogFaultCode.rateLimited, [429]),
      // A network that wants a sign-in first.
      (CatalogFaultCode.noConnection, [511]),
      (CatalogFaultCode.serverError, [500, 502, 503, 522, 599]),
      // Plan 6C's list names none of these.
      (CatalogFaultCode.unexpected, [0, 301, 304, 400, 405, 418, 600, 999]),
    ]) {
      for (final status in statuses) {
        expect(catalogCodeOfStatus(status), code, reason: '$status');
      }
    }
  });

  test('a host is out of reach when it gave no answer, and by no other '
      'fault', () {
    bool isOut(CatalogFaultCode? code, {int? number, CatalogErrorKind? kind}) =>
        isHostUnreached(CatalogFault(kind: kind, code: code, number: number));
    expect(
      [
        for (final code in CatalogFaultCode.values)
          if (isOut(code, kind: CatalogErrorKind.unreachable)) code,
      ],
      const [
        CatalogFaultCode.noHost,
        CatalogFaultCode.noConnection,
        CatalogFaultCode.timeout,
        CatalogFaultCode.insecure,
        CatalogFaultCode.signInWanted,
      ],
    );
    expect(isOut(CatalogFaultCode.timeout, number: 408), isFalse);
    // The network's own word, before any host.
    expect(isOut(CatalogFaultCode.noConnection, number: 511), isTrue);
    // Rows of before plan 6C, and v2's.
    expect(isOut(null, kind: CatalogErrorKind.unreachable), isTrue);
    expect(isOut(null), isTrue);
    expect(isOut(null, kind: CatalogErrorKind.notARepository), isFalse);
  });

  test("a Wi-Fi's sign-in may lie behind a host that gave no answer and a web "
      'page in its place, and behind nothing that a host said itself', () {
    expect(
      {
        for (final code in CatalogFaultCode.values)
          if (mayWantSignIn(CatalogFault(kind: null, code: code))) code,
      },
      {
        CatalogFaultCode.noHost,
        CatalogFaultCode.noConnection,
        CatalogFaultCode.timeout,
        CatalogFaultCode.insecure,
        CatalogFaultCode.webPage,
        CatalogFaultCode.signInWanted,
      },
    );
    expect(
      mayWantSignIn(
        CatalogFault(kind: null, code: CatalogFaultCode.timeout, number: 408),
      ),
      isFalse,
    );
  });

  test(
    "a Wi-Fi's sign-in is a page's word for now: a row says that there was no "
    'connection',
    () {
      final stored = CatalogFault(
        kind: CatalogErrorKind.unreachable,
        code: CatalogFaultCode.signInWanted,
      ).stored('x');
      expect(catalogFaultOf(stored).code, CatalogFaultCode.noConnection);
      expect(
        catalogFaultOf(stored.replaceAll('noConnection', 'signInWanted')).code,
        isNot(CatalogFaultCode.signInWanted),
      );
    },
  );

  test('each failure of a fetch has its code, its number and its host', () {
    const id = ExtensionId(ExtensionSystem.stremio, 'https://a.test/m.json');
    ExtensionNetworkFailed by(ExtensionHttpReason reason) =>
        ExtensionNetworkFailed(id, 'x', reason: reason);
    for (final (failure, code, number, host) in [
      (
        const ExtensionTimedOut(id, Duration(seconds: 30)),
        CatalogFaultCode.timeout,
        null,
        'a.test',
      ),
      (by(ExtensionHttpReason.noHost), CatalogFaultCode.noHost, null, 'a.test'),
      (
        by(ExtensionHttpReason.refused),
        CatalogFaultCode.noConnection,
        null,
        'a.test',
      ),
      (
        by(ExtensionHttpReason.timeout),
        CatalogFaultCode.timeout,
        null,
        'a.test',
      ),
      (
        by(ExtensionHttpReason.insecure),
        CatalogFaultCode.insecure,
        null,
        'a.test',
      ),
      (
        by(ExtensionHttpReason.other),
        CatalogFaultCode.unexpected,
        null,
        'a.test',
      ),
      (
        const ExtensionNetworkFailed(
          id,
          'x',
          reason: ExtensionHttpReason.noHost,
          failedHost: 'files.test',
        ),
        CatalogFaultCode.noHost,
        null,
        'files.test',
      ),
      (
        const ExtensionNetworkFailed(id, 'x', limitBytes: 1024),
        CatalogFaultCode.tooLarge,
        1024,
        null,
      ),
      (
        const ExtensionBlocked(id, 'end.test'),
        CatalogFaultCode.refused,
        null,
        'end.test',
      ),
      (
        const ExtensionNeedsPerson(id, 'end.test'),
        CatalogFaultCode.needsPerson,
        null,
        'end.test',
      ),
      (
        const ExtensionHttpFailed(id, 429, 'end.test'),
        CatalogFaultCode.rateLimited,
        429,
        'end.test',
      ),
      (
        const ExtensionFailed(id, "the add-on's answer could not be read"),
        CatalogFaultCode.unexpected,
        null,
        null,
      ),
    ]) {
      expect(
        CatalogUnreachable.after(
          failure,
          system: id.system,
          subject: id.label,
          host: 'a.test',
        ).fault,
        CatalogFault(
          kind: CatalogErrorKind.unreachable,
          code: code,
          number: number,
          host: host,
        ),
        reason: '$failure',
      );
    }
  });

  test('words that were taken for a host are no address, whatever failed, and '
      'are not told', () {
    const words = 'two%20words';
    const source = ExtensionId(ExtensionSystem.nuvio, 'https://a.test');
    CatalogFault after(
      String host, {
      required bool typed,
      ExtensionHttpReason? reason,
      String? failedHost,
    }) => CatalogUnreachable.after(
      reason == null
          ? const ExtensionTimedOut(source, Duration(seconds: 30))
          : ExtensionNetworkFailed(
              source,
              'it failed',
              reason: reason,
              failedHost: failedHost,
            ),
      system: ExtensionSystem.nuvio,
      subject: 'nuvio:a.test',
      host: host,
      typed: typed,
    ).fault;
    CatalogFault fault(CatalogFaultCode code, [String? host]) => CatalogFault(
      kind: CatalogErrorKind.unreachable,
      code: code,
      host: host,
    );

    for (final reason in [null, ...ExtensionHttpReason.values]) {
      expect(
        after(words, typed: true, reason: reason),
        fault(CatalogFaultCode.badAddress),
        reason: '$reason',
      );
      // An address in a repository's file is its owner's to mend.
      expect(
        after(words, typed: false, reason: reason),
        fault(CatalogFaultCode.broken),
        reason: '$reason',
      );
    }
    expect(
      after('$words.test', typed: true, reason: ExtensionHttpReason.other),
      fault(CatalogFaultCode.badAddress),
    );
    // So is one a server sent the request on to: nobody typed that.
    expect(
      after(
        'a.test',
        typed: true,
        reason: ExtensionHttpReason.noHost,
        failedHost: '$words.test',
      ),
      fault(CatalogFaultCode.broken),
    );
    // Letters of other scripts are escaped too, and so is the sign before an
    // IPv6 address's network.
    for (final host in ['b%C3%BCcher.test', 'fe80::1%25en0']) {
      expect(
        after(host, typed: true, reason: ExtensionHttpReason.noHost).code,
        CatalogFaultCode.noHost,
        reason: host,
      );
    }
  });

  test('a full disk is told by the number its system gives it, and by no '
      "other system's", () {
    FileSystemException failed(int errno) =>
        FileSystemException('Cannot write', '/tmp/x', OSError('', errno));
    for (final (system, full, others) in const [
      ('android', [28, 122], [69, 112, 39, 5, 13]),
      ('linux', [28, 122], [69, 112, 39, 5, 13]),
      ('ios', [28, 69], [122, 112, 39, 5, 13]),
      ('macos', [28, 69], [122, 112, 39, 5, 13]),
      ('windows', [39, 112, 1295], [28, 69, 122, 5]),
    ]) {
      for (final errno in full) {
        expect(
          isNoSpaceLeft(failed(errno), operatingSystem: system),
          isTrue,
          reason: '$system $errno',
        );
      }
      for (final errno in others) {
        expect(
          isNoSpaceLeft(failed(errno), operatingSystem: system),
          isFalse,
          reason: '$system $errno',
        );
      }
    }
    expect(isNoSpaceLeft(const FileSystemException('no number')), isFalse);
    expect(isNoSpaceLeft(StateError('No space left on device')), isFalse);
    expect(isNoSpaceLeft(null), isFalse);
  });

  test('an error a full disk ended says so, with the same message as any '
      'other throw', () {
    // 28 is a full disk on every system the tests run on.
    const error = CatalogUnexpected(
      system: ExtensionSystem.skystream,
      subject: 'skystream:a.test',
      cause: FileSystemException('Cannot write', '/x', OSError('', 28)),
    );
    expect(error.message, 'FileSystemException');
    expect('$error', 'unexpected: FileSystemException');
    expect(error.stored, 'unexpected: [noSpace] FileSystemException');
    expect(error.fault.code, CatalogFaultCode.noSpace);
  });

  test("a load that failed in the app's own code keeps the sentence for the "
      "log, and gives a page no words of the extension's", () {
    const id = ExtensionId(ExtensionSystem.nuvio, 'orbit/a');
    final said = loadFaultOf(
      storedLoadFailure(const ExtensionFailed(id, 'x is not defined')),
    );
    expect(said.fault.code, CatalogFaultCode.loadFailed);
    expect(said.words, 'x is not defined');
    final row = storedLoadFailure(
      const ExtensionFailed(id, 'the file is empty', isOurs: true),
    );
    expect(row, contains('the file is empty'));
    final ours = loadFaultOf(row);
    expect(ours.fault.code, CatalogFaultCode.unexpected);
    expect(ours.words, isNull);
  });

  test("a load failure's words are its own, without the calls that led to "
      'it', () {
    String? wordsOf(String message) =>
        loadFaultOf(storedLoadFault(CatalogFaultCode.loadFailed, message))
            .words;
    expect(
      wordsOf(
        'Error: No address\n'
        '    at <anonymous> (<compile>:53:29)\n'
        '    at <eval> (<eval>:1:458)\n',
      ),
      'Error: No address',
    );
    expect(
      wordsOf(
        'java.lang.IllegalStateException: No address\n'
        '\tat made.up.Provider.load(Provider.kt:12)\n'
        'Caused by: java.io.IOException\n',
      ),
      'java.lang.IllegalStateException: No address',
    );
    // Android's class loader names its files, and the row cuts them anywhere.
    expect(
      wordsOf(
        "Didn't find class \"made.up.Provider\" on path: DexPathList[[zip file "
        '"/data/user/0/made.up/files/plugins/A',
      ),
      'Didn\'t find class "made.up.Provider"',
    );
    // What it says itself in two lines, or of a place, stays.
    for (final own in [
      'No film on path: /films',
      'No answer at a.test',
      'No address.\nLook at its page.',
      'atlas is missing\natlas 2 is needed',
      'at least one address (of three) has to answer',
    ]) {
      expect(wordsOf(own), own);
    }
    expect(wordsOf('\n    at <eval> (<eval>:1:2)'), isNull);
  });
}

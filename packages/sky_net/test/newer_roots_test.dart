import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  late Directory system;
  late List<String> trusted;

  setUp(() async {
    system = await Directory.systemTemp.createTemp('roots');
    trusted = [];
  });
  tearDown(() => system.delete(recursive: true));

  void ask({bool isAndroid = true}) => trustNewerRoots(
    isAndroid: isAndroid,
    isWindows: false,
    systemRoots: system.path,
    trust: (pem) => trusted.add(ascii.decode(pem)),
  );

  /// Android names a root's file by a hash of its subject.
  void has(String hash) =>
      File('${system.path}/$hash.0').writeAsStringSync('a root');

  test("an Android without Let's Encrypt's roots gets them", () {
    ask();
    expect(trusted, newerRoots.values);
  });

  test('one that has them is left alone', () {
    has('6187b673');
    has('8794b4e3');
    ask();
    expect(trusted, isEmpty);
  });

  test('one that has the first alone gets the second', () {
    has('6187b673');
    ask();
    expect(trusted, [newerRoots['8794b4e3']]);
  });

  test('other systems bring their own', () {
    ask(isAndroid: false);
    expect(trusted, isEmpty);
  });

  group('Windows', () {
    void askWindows(String list) => trustNewerRoots(
      isAndroid: false,
      isWindows: true,
      mozillaRoots: list,
      trust: (pem) => trusted.add(ascii.decode(pem)),
    );

    test("gets Mozilla's list beside its own few roots", () {
      final list = File('${system.path}/cacert.pem')
        ..writeAsStringSync('the list');
      askWindows(list.path);
      expect(trusted, ['the list']);
    });

    test('starts without it too', () {
      askWindows('${system.path}/nothing.pem');
      expect(trusted, isEmpty);
    });

    test("the list has the roots that TMDB's certificate leads to", () {
      final list = File('assets/roots/cacert.pem').readAsStringSync();
      for (final root in [
        'Amazon Root CA 1',
        'Starfield Services Root Certificate Authority - G2',
        'GTS Root R4',
        'ISRG Root X1',
        'SSL.com TLS ECC Root CA 2022',
      ]) {
        expect(list, contains('\n$root\n='), reason: root);
      }
      SecurityContext().setTrustedCertificates('assets/roots/cacert.pem');
    });

    test('the list is in the Windows build alone', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(
        pubspec,
        contains('    - path: assets/roots/\n      platforms: [windows]\n'),
      );
    });
  });

  test("one that can't be trusted keeps nothing else from starting", () {
    trustNewerRoots(
      isAndroid: true,
      systemRoots: system.path,
      trust: (pem) {
        trusted.add(ascii.decode(pem));
        throw const TlsException('there already');
      },
    );
    expect(trusted, newerRoots.values);
  });

  test('dart:io can read them', () {
    for (final pem in newerRoots.values) {
      SecurityContext().setTrustedCertificatesBytes(ascii.encode(pem));
    }
  });
}

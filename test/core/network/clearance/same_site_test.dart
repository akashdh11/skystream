// Which addresses are on one site, so that what signs in to one may go to the
// other.
//
// `Clearance.instance` is the process's, so the test of the time before it is
// set up comes first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

void _expectSame(bool same, List<(String, String)> pairs) {
  for (final (a, b) in pairs) {
    final (first, second) = (Uri.parse(a), Uri.parse(b));
    expect(Clearance.instance.sameSite(first, second), same, reason: '$a $b');
    expect(Clearance.instance.sameSite(second, first), same, reason: '$b $a');
  }
}

/// Addresses with no host are on no site, not even on one with themselves.
const _nowhere = [
  ('magnet:?xt=urn:btih:abc', 'magnet:?xt=urn:btih:abc'),
  ('file:///sdcard/a.mkv', 'file:///sdcard/a.vtt'),
  ('file:///sdcard/a.mkv', 'https://a.example/en.vtt'),
];

void main() {
  test('before the clearance is set up only the same host counts', () {
    expect(
      Clearance.instance.isReady,
      isFalse,
      reason: 'this test runs before the rest set the clearance up',
    );
    _expectSame(true, [
      ('https://cdn.a.example/x', 'http://CDN.a.example:81/y'),
    ]);
    _expectSame(false, [
      ('https://cdn.a.example/x', 'https://subs.a.example/y'),
      ('https://a.example/x', 'https://b.example/y'),
      ..._nowhere,
    ]);
  });

  group('once it is', () {
    setUpAll(() {
      final store = ClearanceStore();
      final siteKeys = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );
      Clearance.instance.debugUse(
        store: store,
        siteKeys: siteKeys,
        solver: ClearanceSolver(store: store, siteKeys: siteKeys),
      );
    });

    test('a site is a domain with all its hosts', () {
      _expectSame(true, [
        ('https://cdn.a.example/x', 'http://subs.a.example:81/y'),
        ('https://a.example/x', 'https://www.a.example/y'),
        ('https://cdn.a.co.uk/x', 'https://subs.a.co.uk/y'),
      ]);
      _expectSame(false, [
        ('https://a.example/x', 'https://b.example/y'),
        ('https://a.example/x', 'https://a.example.b.example/y'),
        // Two owners under one public suffix.
        ('https://a.co.uk/x', 'https://b.co.uk/y'),
        ('https://a.pages.dev/x', 'https://b.pages.dev/y'),
      ]);
    });

    test('an IP address is one of its own', () {
      _expectSame(true, [
        ('http://192.168.1.5:8096/x', 'http://192.168.1.5:9000/y'),
      ]);
      _expectSame(false, [
        ('http://192.168.1.5/x', 'http://192.168.1.6/y'),
        ('http://127.0.0.1:81/x', 'https://a.example/y'),
      ]);
    });

    test('an address with no host is on none', () {
      _expectSame(false, _nowhere);
    });
  });
}

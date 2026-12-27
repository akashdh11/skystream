// Plan 5B (Task 5B-8; 5B-R10): what a film is asked with, over the app's own
// clearances. Every address and cookie is made up.
//
// `Clearance.instance` is the process's, so the test of the time before it is
// set up comes first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

class _Solver extends ClearanceSolver {
  _Solver({required super.store, required super.siteKeys});

  SolveResult result = SolveResult.cleared;
  final asked = <Uri>[];

  /// Where the last solve was told to file its check.
  Uri? filedAs;

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    // Nobody waits in front of a download, so no sheet may open for it.
    expect(personWaiting, isFalse);
    asked.add(url);
    this.filedAs = filedAs;
    return SolveOutcome(result);
  }
}

SavedLink _link(String address, [Map<String, String> headers = const {}]) =>
    SavedLink(address: Uri.parse(address), site: '', headers: headers);

void main() {
  const sites = DownloadSites();
  final film = Uri.parse('https://cdn.a.example/film.mkv');

  test('before the clearances are there, a film is asked for with its own '
      'headers, and a check is not solved', () async {
    expect(Clearance.instance.isReady, isFalse);
    expect(sites.siteOf(film), 'cdn.a.example');
    expect(sites.cookiesFor(film), isEmpty);
    expect(await sites.solve(film), isFalse);
    expect(
      sites.headersFor(_link('$film', {'Referer': 'https://a.example/'})),
      {'Referer': 'https://a.example/', 'User-Agent': kDefaultBrowserUserAgent},
    );
  });

  group('with them', () {
    late _Solver solver;
    setUpAll(() {
      final store = ClearanceStore();
      final siteKeys = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );
      solver = _Solver(store: store, siteKeys: siteKeys);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: siteKeys,
        solver: solver,
      );
      store.recordSolve(
        'a.example',
        cookies: const [
          StoredCookie(name: 'check', value: 'made-up', domain: '.a.example'),
        ],
        agent: 'made up browser',
        url: 'https://a.example/',
      );
    });

    test('a site is a domain with all its hosts', () {
      expect(sites.siteOf(film), 'a.example');
      expect(sites.siteOf(Uri.parse('https://x.b.co.uk/1')), 'b.co.uk');
    });

    test("the bot check's cookies go along with the link's own, and its "
        "browser's name, unless the link has one", () {
      expect(sites.cookiesFor(film), {'check': 'made-up'});
      final headers = sites.headersFor(_link('$film', {'Cookie': 'login=1'}));
      expect(headers, {
        'Cookie': 'login=1; check=made-up',
        'User-Agent': 'made up browser',
      });
      expect(sites.headersFor(_link('$film', {'user-agent': 'own'})), {
        'user-agent': 'own',
        'Cookie': 'check=made-up',
      });
      expect(sites.cookiesFor(Uri.parse('https://b.example/1')), isEmpty);
    });

    test('what signs in goes to the same site alone, and to no less safe '
        'connection', () {
      bool isHome(String from, String to) =>
          sites.isHome(Uri.parse(from), Uri.parse(to));
      expect(isHome('https://a.example/f', 'https://subs.a.example/s'), isTrue);
      expect(isHome('http://a.example/f', 'http://subs.a.example/s'), isTrue);
      expect(isHome('http://a.example/f', 'https://a.example/s'), isTrue);
      expect(isHome('https://a.example/f', 'http://a.example/s'), isFalse);
      expect(isHome('https://a.example/f', 'https://b.example/s'), isFalse);
    });

    test('only a check that was cleared is solved', () async {
      for (final result in SolveResult.values) {
        solver.result = result;
        expect(await sites.solve(film), result == SolveResult.cleared);
      }
      expect(solver.asked, everyElement(film));
      // The film's address can hold a token, and the checks are kept in clear.
      expect(solver.filedAs, Uri.parse('https://cdn.a.example/'));
    });
  });
}

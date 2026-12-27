// 1G Ruling 36: `SiteKeys.load()` reads the bundled Public Suffix List and
// parses it off the calling isolate. Start-up starts the load before the first
// frame, so neither the decode nor the parse may run on the UI isolate.
//
// The load runs in an isolate, which only real time completes, so these are
// plain tests, not widget tests. That the work is off the calling isolate is
// not tested by time: on a development machine the list parses in about 5 ms
// warm, under a frame either way, so no stall test can tell the two apart.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'load reads the bundled list as parse does: tenants of a hosting platform '
    "apart, and a site's hosts together",
    () async {
      final loaded = await SiteKeys.load();
      final parsed = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );

      expect(loaded.siteOf('a.pages.dev'), 'a.pages.dev');
      expect(loaded.siteOf('b.pages.dev'), 'b.pages.dev');
      expect(
        [
          loaded.siteOf('www.example.co.uk'),
          loaded.siteOf('cdn.example.co.uk'),
        ],
        ['example.co.uk', 'example.co.uk'],
      );
      for (final host in [
        'a.pages.dev',
        'x.a.pages.dev',
        'www.example.co.uk',
        'foo.bar.ck',
        'a.www.ck',
        'user.github.io',
      ]) {
        expect(loaded.siteOf(host), parsed.siteOf(host), reason: host);
      }
    },
  );
}

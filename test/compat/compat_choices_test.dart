// The row drivers' two choices (plan 2K, Task 2K-8's fix round; Ruling
// 2K-40: integration_test/compat/compat_rows.dart), as the drivers make
// them:
// - the title a row opens: of a search's titles with a name and an
//   address, the first whose name holds the row's pick, in any case, else
//   the first. An item with no name or no address, as Twitch's search puts
//   first, is no title to open; Internet Archive's film comes after an
//   unrelated show, so its row picks it;
// - what a sources check counts of a call that ended without a failure:
//   its links, and with none, a failure when links are expected, or a pass
//   with no count when they are not (a live channel that may be offline,
//   and the Nuvio template, which answers none).
//
// Pure Dart: no server and no runtime. offline_rows_test.dart drives a
// SkyStream row through the pick, and a Nuvio row through the count.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;

import '../../integration_test/compat/compat_row.dart';
import '../../integration_test/compat/compat_rows.dart'
    show linksCounted, titleToOpen;

/// A search's title: its name and its address.
typedef _Title = (String name, String address);

/// The title a row given [pick] opens of [titles].
_Title? _open(List<_Title> titles, {String? pick}) =>
    titleToOpen(titles, pick: pick, name: (t) => t.$1, address: (t) => t.$2);

void main() {
  test('a row opens the first title whose name holds its pick, in any case, '
      "over an earlier one that doesn't", () {
    const titles = <_Title>[
      ('Unrelated show', '/show/1'),
      ('His Girl Friday (1940)', '/film/2'),
      ('His Girl Friday, restored', '/film/3'),
    ];
    expect(_open(titles, pick: 'HIS GIRL friday'), titles[1]);
    expect(_open(titles, pick: 'restored'), titles[2]);
  });

  test('a title with no name or no address is skipped, whatever the pick, and '
      'a search of such titles alone has none to open', () {
    const titles = <_Title>[
      ('', '/no/name'),
      ('A music channel', ''),
      ('  ', '/blank/name'),
      ('Live music', '/channel/1'),
    ];
    expect(_open(titles), titles[3]);
    expect(
      _open(titles, pick: 'channel'),
      titles[3],
      reason: 'the one holding the pick has no address',
    );
    expect(_open(const [('', ''), ('', '/x'), ('Name', ' ')]), isNull);
    expect(_open(const []), isNull);
  });

  test('with no pick, or one no title holds, a row opens the first title with '
      'a name and an address', () {
    const titles = <_Title>[('', ''), ('First', '/1'), ('Second', '/2')];
    expect(_open(titles), titles[1]);
    expect(_open(titles, pick: 'Third'), titles[1]);
    expect(_open(titles, pick: ''), titles[1], reason: 'an empty pick');
  });

  test('a sources call that ends without a failure counts its links; with '
      'none, it fails when links are expected, and passes with no count when '
      'they are not', () async {
    // As the CloudStream and Nuvio drivers count a sources check.
    Future<CompatResult> sources(int links, {required bool expected}) async {
      final row = CompatRow(
        ExtensionSystem.cloudstream,
        'TwitchProvider',
        checks: const {CompatCheck.sources},
      );
      await row.run(
        CompatCheck.sources,
        () async => List.filled(links, 'link'),
        count: (found) => linksCounted(found.length, linksExpected: expected),
        none: 'the title gave no link',
      );
      return row.results[CompatCheck.sources]!;
    }

    Matcher passed(int? count) =>
        isA<CompatPassed>().having((r) => r.count, 'count', count);

    expect(await sources(2, expected: true), passed(2));
    expect(await sources(2, expected: false), passed(2));
    expect(
      await sources(0, expected: false),
      passed(null),
      reason: 'a live channel may be offline: its line has no count',
    );
    expect(
      await sources(0, expected: true),
      isA<CompatFailed>().having(
        (r) => r.reason,
        'reason',
        'the title gave no link',
      ),
    );
  });
}

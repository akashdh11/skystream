/// The order of another episode's links once a link was playing (plan 4A,
/// Task 4A-1b; contract 3): whoever plays 1080p, since their line or their
/// screen carries no more, is not given 4K by Next.
library;

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// A link known by [name], which [_order] reads back.
StreamResult _link(
  String name, {
  String provider = 'Other',
  int? quality,
  String label = 'Server',
  String? group,
  String? finder,
}) => StreamResult(
  url: 'https://cdn.test/$name',
  source: label,
  providerName: provider,
  quality: quality,
  bingeGroup: group,
  finder: finder == null ? null : ExtensionId(ExtensionSystem.stremio, finder),
);

/// The names of [ranked]'s links, the closest to [playing] first.
List<String> _order(List<StreamResult> ranked, StreamResult playing) => [
  for (final link in closestFirst(ranked, playing: playing))
    Uri.parse(link.url).pathSegments.single,
];

void main() {
  test('the same binge group, then the source at the same height, then the '
      'rest of the source, then everyone else', () {
    final ranked = [
      _link('other', quality: 1080, group: 'other-1080'),
      _link('source-720', provider: 'Mine', quality: 720),
      _link('source-1080', provider: 'Mine', quality: 1080, group: 'mine-hdr'),
      _link('release', provider: 'Mine', quality: 1080, group: 'mine-1080'),
    ];
    expect(
      _order(
        ranked,
        _link('now', provider: 'Mine', quality: 1080, group: 'mine-1080'),
      ),
      ['release', 'source-1080', 'source-720', 'other'],
    );
    // A link of no group has no release to look for.
    expect(_order(ranked, _link('now', provider: 'Mine', quality: 1080)), [
      'source-1080',
      'release',
      'source-720',
      'other',
    ]);
  });

  test('a link known to be higher goes after all others, whatever its '
      'source', () {
    expect(
      _order([
        _link('source-2160', provider: 'Mine', quality: 2160),
        _link('other-1440', quality: 1440),
        _link('source-1080', provider: 'Mine', quality: 1080),
        _link('other-480', quality: 480),
        _link('source-720', provider: 'Mine', quality: 720),
      ], _link('now', provider: 'Mine', quality: 1080)),
      ['source-1080', 'source-720', 'other-480', 'source-2160', 'other-1440'],
    );
  });

  test('the same binge group comes first, from another source too, but its '
      'higher links go behind everything that is no higher', () {
    final playing = _link(
      'now',
      provider: 'Mine',
      quality: 1080,
      group: 'release',
    );
    expect(
      _order([
        _link('source-1080', provider: 'Mine', quality: 1080),
        _link('release', quality: 1080, group: 'release'),
      ], playing),
      ['release', 'source-1080'],
    );
    // The add-on's group spans heights, and only its 4K has the next episode.
    expect(
      _order([
        _link('other-2160', quality: 2160),
        _link('release-2160', quality: 2160, group: 'release'),
        _link('source-2160', provider: 'Mine', quality: 2160),
        _link('other-480', quality: 480),
      ], playing),
      ['other-480', 'release-2160', 'source-2160', 'other-2160'],
    );
  });

  group('the source', () {
    test('is the add-on or the scraper, not the server inside it', () {
      expect(
        _order([
          _link('server-1-720', provider: 'A · 1', quality: 720, finder: 'a'),
          _link('b-1080', provider: 'A · 1', quality: 1080, finder: 'b'),
          _link('server-2', provider: 'A · 2', quality: 1080, finder: 'a'),
        ], _link('now', provider: 'A · 1', quality: 1080, finder: 'a')),
        ['server-2', 'server-1-720', 'b-1080'],
      );
    });

    test("is the provider's name where one of the two has no finder, as a "
        "provider's own links have none", () {
      final ranked = [
        _link('other', quality: 1080, finder: 'a'),
        _link('named', provider: 'Mine', quality: 1080, finder: 'b'),
        _link('bare', provider: 'Mine', quality: 1080),
      ];
      StreamResult playing(String? finder) =>
          _link('now', provider: 'Mine', quality: 1080, finder: finder);
      expect(_order(ranked, playing(null)), ['named', 'bare', 'other']);
      expect(_order(ranked, playing('a')), ['other', 'bare', 'named']);
    });
  });

  test('each group keeps the usual order', () {
    final ranked = [
      _link('higher-1', quality: 2160),
      _link('other-1', quality: 480),
      _link('source-1', provider: 'Mine', quality: 480),
      _link('height-1', provider: 'Mine', quality: 1080),
      _link('release-1', group: 'release'),
      _link('higher-2', provider: 'Mine', quality: 1440),
      _link('other-2', quality: 1080),
      _link('source-2', provider: 'Mine', quality: 720),
      _link('height-2', provider: 'Mine', quality: 1080),
      _link('release-2', group: 'release'),
      _link('higher-3', provider: 'Mine', quality: 2160),
      _link('higher-4', quality: 2160, group: 'release'),
    ];
    final playing = _link(
      'now',
      provider: 'Mine',
      quality: 1080,
      group: 'release',
    );
    final order = [
      'release-1',
      'release-2',
      'height-1',
      'height-2',
      'source-1',
      'source-2',
      'other-1',
      'other-2',
      // Those that are higher, in the same groups.
      'higher-4',
      'higher-2',
      'higher-3',
      'higher-1',
    ];
    expect(_order(ranked, playing), order);
    // The list it was given is another caller's: it stays as it was.
    expect(ranked.first.url, endsWith('higher-1'));
    expect(_order(List.unmodifiable(ranked), playing), order);
  });

  group('heights', () {
    test('are compared as tiers, read from the label where a link gives '
        'none', () {
      expect(
        _order([
          _link('label-4k', provider: 'Mine', label: 'Server 2 · 4K'),
          _link('label-720', provider: 'Mine', label: '720p WEB'),
          _link('label-1080', provider: 'Mine', label: 'Full HD'),
          // The tier of 1080p, and its label is not what counts.
          _link('height-1072', provider: 'Mine', quality: 1072, label: '4K'),
        ], _link('now', provider: 'Mine', label: 'Server 1 · 1080p')),
        ['label-1080', 'height-1072', 'label-720', 'label-4k'],
      );
    });

    test('a link of unknown height is not taken for a higher one', () {
      expect(
        _order([
          _link('other-2160', quality: 2160),
          _link('other-unknown'),
          _link('source-unknown', provider: 'Mine'),
          _link('source-1080', provider: 'Mine', quality: 1080),
        ], _link('now', provider: 'Mine', quality: 1080)),
        ['source-1080', 'source-unknown', 'other-unknown', 'other-2160'],
      );
    });

    test('when the playing one is unknown, nothing is known to be higher, and '
        "the source's own unknown ones stand closest", () {
      expect(
        _order([
          _link('other-2160', quality: 2160),
          _link('source-2160', provider: 'Mine', quality: 2160),
          _link('other-unknown'),
          _link('source-unknown', provider: 'Mine'),
        ], _link('now', provider: 'Mine')),
        ['source-unknown', 'source-2160', 'other-2160', 'other-unknown'],
      );
    });

    test('an adaptive link has none, whatever its label says: it plays what '
        'the line carries', () {
      expect(
        _order([
          _link('other-2160', quality: 2160),
          _link('adaptive', quality: 0, label: 'Auto (4K)'),
        ], _link('now', provider: 'Mine', quality: 1080)),
        ['adaptive', 'other-2160'],
      );
      expect(
        _order([
          _link('source-2160', provider: 'Mine', quality: 2160),
          _link('adaptive', provider: 'Mine', quality: 0),
        ], _link('now', provider: 'Mine', quality: 0, label: 'Auto (1080p)')),
        ['adaptive', 'source-2160'],
      );
    });
  });

  test('a blank binge group is none', () {
    for (final blank in ['', ' ']) {
      expect(
        _order([
          _link('other', quality: 1080, group: blank),
          _link('source', provider: 'Mine', quality: 1080),
        ], _link('now', provider: 'Mine', quality: 1080, group: blank)),
        ['source', 'other'],
        reason: '"$blank"',
      );
    }
  });

  // Whoever waits for the next episode's links stops at such a one.
  test("a link is close enough when it is the source's own and not known to be "
      "higher, and is then before everyone else's", () {
    final now = _link('now', finder: 'mine', provider: 'P', quality: 1080);
    for (final (link, isClose) in [
      (_link('same', finder: 'mine', provider: 'Q', quality: 1072), true),
      (_link('lower', finder: 'mine', quality: 480), true),
      (_link('unknown', finder: 'mine'), true),
      (_link('adaptive', finder: 'mine', quality: 0), true),
      (_link('higher', finder: 'mine', quality: 2160), false),
      (_link('labelled', finder: 'mine', label: '4K'), false),
      (_link('other', finder: 'other', provider: 'P', quality: 1080), false),
      (_link('no-finder', provider: 'P', quality: 1080), true),
    ]) {
      final name = Uri.parse(link.url).pathSegments.single;
      expect(isCloseEnough(link, playing: now), isClose, reason: name);
      if (!isClose) continue;
      expect(
        _order([
          _link('best', finder: 'best', quality: 1080),
          _link('best-2160', finder: 'best', quality: 2160),
          link,
        ], now).first,
        name,
      );
    }
    // Nothing is known to be higher than a link of unknown height.
    final unknown = _link('now', finder: 'mine');
    final high = _link('high', finder: 'mine', quality: 2160);
    expect(isCloseEnough(high, playing: unknown), isTrue);
  });

  test('with nothing playing, or no links, there is nothing to order', () {
    final ranked = [_link('a', quality: 2160), _link('b', quality: 720)];
    expect(closestFirst(ranked), same(ranked));
    expect(closestFirst(const [], playing: ranked.first), isEmpty);
  });
}

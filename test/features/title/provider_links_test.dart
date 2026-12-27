// Plan 4E (Task 4E-5): the links of a provider as a person picks among them:
// their order, their names, and which of them will do.
//
// Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show QualityPreference;
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

StreamResult _link(String source, {int? quality, String? url}) => StreamResult(
  url: url ?? 'https://cdn.test/${source.hashCode}.mkv',
  source: source,
  quality: quality,
);

const _anything = LinkPurpose(title: 'Select source', icon: NfIcons.play);

/// A purpose that takes no link whose address holds "bad".
final _picky = LinkPurpose(
  title: _l10n.titleSelectSource,
  icon: NfIcons.play,
  problem: (link) => link.url.contains('bad') ? "It can't be used." : null,
  noneWillDo: 'None.',
);

List<String> _labels(
  List<StreamResult> found, {
  QualityPreference? preference,
  LinkPurpose purpose = _anything,
}) => [
  for (final (:link, problem: _) in ProviderLinks(
    found,
    preference: preference,
  ).arrangedFor(purpose))
    link.labelIn(_l10n),
];

String? _detail(String source, {int? quality, String? url}) =>
    ProviderLink(_link(source, quality: quality, url: url), 1).detailIn(_l10n);

void main() {
  group('the order', () {
    final found = [
      _link('4K', quality: 2160),
      _link('480p', quality: 480),
      _link('Auto', quality: 0),
      _link('1080p', quality: 1080),
      _link('1080p, again', quality: 1080),
      _link('What is it'),
    ];

    test('is the player\'s, equal ones as the provider sent them, and hides '
        'none', () {
      expect(_labels(found, preference: QualityPreference.q1080), [
        '1080p',
        '1080p, again',
        'Source 3',
        '480p',
        '4K',
        'What is it',
      ]);
    });

    test(
      'is the provider\'s without a setting, or with none that can be read',
      () {
        for (final preference in [null, QualityPreference.any]) {
          expect(_labels(found, preference: preference), [
            '4K',
            '480p',
            'Source 3',
            '1080p',
            '1080p, again',
            'What is it',
          ]);
        }
      },
    );

    test('has those that won\'t do last, each part in the player\'s order', () {
      final mixed = [
        _link('A 480p', quality: 480, url: 'https://cdn.test/bad/1'),
        _link('B 480p', quality: 480),
        _link('C 1080p', quality: 1080, url: 'https://cdn.test/bad/2'),
        _link('D 1080p', quality: 1080),
      ];
      expect(
        _labels(mixed, preference: QualityPreference.q1080, purpose: _picky),
        ['D 1080p', 'B 480p', 'C 1080p', 'A 480p'],
      );
      expect(
        [
          for (final entry in ProviderLinks(mixed).arrangedFor(_picky))
            entry.problem,
        ],
        [null, null, "It can't be used.", "It can't be used."],
      );
    });
  });

  test('a link is called what its provider calls it, else by its place in what '
      'was sent, whatever the order is', () {
    final found = [
      _link('  Kestrel '),
      _link('', quality: 480),
      _link('auto', quality: 1080),
      _link('Kestrel'),
    ];
    for (final (preference, labels) in [
      (null, ['Kestrel', 'Source 2', 'Source 3', 'Kestrel']),
      (QualityPreference.q1080, ['Source 3', 'Source 2', 'Kestrel', 'Kestrel']),
    ]) {
      expect(_labels(found, preference: preference), labels);
    }
  });

  test('its second line is its height, if its name doesn\'t say that, and its '
      'host, and never more of the address', () {
    const url = 'https://www.cdn.test/one.mkv?token=not-to-be-seen';
    expect(_detail('Kestrel', quality: 1080, url: url), '1080p · cdn.test');
    expect(_detail('Kestrel', quality: 2160, url: url), '4K · cdn.test');
    expect(_detail('Kestrel 720p', quality: 720, url: url), 'cdn.test');
    // A server's name, and no height.
    expect(_detail('HD-1', quality: 1080, url: url), '1080p · cdn.test');
    for (final none in [null, 0]) {
      expect(_detail('Kestrel', quality: none, url: url), 'cdn.test');
    }
    expect(_detail('Kestrel', url: 'magnet:?xt=urn:btih:0123'), 'Torrent');
    expect(_detail('Kestrel', url: 'https://a.test/b.torrent'), 'Torrent');
    // What the app hands out itself says nothing.
    expect(_detail('Kestrel', url: 'http://127.0.0.1:90/a.m3u8'), isNull);
    expect(_detail('Kestrel', url: 'nothing'), isNull);
  });

  test('another one is there when it leads elsewhere and will do', () {
    final one = _link('One', url: 'https://cdn.test/1');
    final again = _link('Again', url: 'https://cdn.test/1');
    final bad = _link('Bad', url: 'https://cdn.test/bad');
    final two = _link('Two', url: 'https://cdn.test/2');
    expect(ProviderLinks([one, again, bad]).hasAnother(one, _picky), isFalse);
    expect(ProviderLinks([one, bad]).hasAnother(one, _anything), isTrue);
    expect(ProviderLinks([one, bad, two]).hasAnother(one, _picky), isTrue);
  });
}

// Each system's version rule (plan 2H-2, Ruling 2H-4), and v2's rule for two
// spellings of one repository's address.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test('highestIntAbove takes the highest version strictly above', () {
    expect(highestIntAbove(3, [2, 4, 5]), 5);
    expect(highestIntAbove(3, [5, 4]), 5);
    expect(highestIntAbove(5, [5, 4]), isNull);
    expect(highestIntAbove(5, const []), isNull);
  });

  test('nuvioVersionChanged counts any difference, a downgrade too', () {
    expect(nuvioVersionChanged('1.0', '1.0.0'), isFalse);
    expect(nuvioVersionChanged('v1.0', '1.0'), isFalse);
    expect(nuvioVersionChanged('1.2', '1.1'), isTrue);
    expect(nuvioVersionChanged('1.1', '1.2'), isTrue);
  });

  test('stremioUpdated needs a stored version, and another text', () {
    expect(stremioUpdated(null, '1'), isFalse);
    expect(stremioUpdated('1', '1'), isFalse);
    expect(stremioUpdated('1', '1.1'), isTrue);
  });

  // v2's spellings, copied from
  // test/features/extensions/plugin_update_source_test.dart: one
  // repository's address spelled two ways is one repository; another scheme,
  // port, path, query or fragment is another address.
  group('sameAddress', () {
    const same = <(String, String)>[
      ('HTTPS://a.test/repo.json', 'https://a.test/repo.json'),
      ('https://A.Test/repo.json', 'https://a.test/repo.json'),
      ('https://a.test:443/repo.json', 'https://a.test/repo.json'),
      ('http://a.test:80/repo.json', 'http://a.test/repo.json'),
      ('https://a.test/%7Erepo.json', 'https://a.test/~repo.json'),
      ('https://a.test/r%c3%a9po.json', 'https://a.test/r%C3%A9po.json'),
      ('https://a.test/repo/', 'https://a.test/repo'),
      (' https://a.test/repo.json ', 'https://a.test/repo.json'),
    ];
    const different = <(String, String)>[
      ('http://a.test/repo.json', 'https://a.test/repo.json'),
      ('https://a.test:8443/repo.json', 'https://a.test/repo.json'),
      ('https://a.test/Repo.json', 'https://a.test/repo.json'),
      ('https://a.test/repo.json?v=2', 'https://a.test/repo.json'),
      ('https://a.test/repo.json?v=2', 'https://a.test/repo.json?v=3'),
      ('https://a.test/repo.json#main', 'https://a.test/repo.json'),
      ('https://b.test/repo.json', 'https://a.test/repo.json'),
    ];

    test('when only the spelling differs', () {
      for (final (one, other) in same) {
        expect(sameAddress(one, other), isTrue, reason: '$one | $other');
        expect(sameAddress(other, one), isTrue, reason: '$other | $one');
      }
      // v2's own case: a pin spelled another way still matches.
      expect(
        sameAddress(
          'HTTPS://A.TEST:443/repo.json/',
          'https://a.test/repo.json',
        ),
        isTrue,
      );
    });

    test('not when the address differs', () {
      for (final (one, other) in different) {
        expect(sameAddress(one, other), isFalse, reason: '$one | $other');
        expect(sameAddress(other, one), isFalse, reason: '$other | $one');
      }
    });
  });
}

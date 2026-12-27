import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('the names the player writes itself are reserved, in any case and with '
      'spaces around them', () {
    for (final name in ['Local', 'Remote', 'Torrent', 'Unknown', 'Add-on']) {
      for (final spelling in [
        name,
        name.toLowerCase(),
        name.toUpperCase(),
        ' $name',
        '$name\t',
        '\u00A0$name\n',
      ]) {
        expect(isReservedProviderName(spelling), isTrue, reason: '"$spelling"');
      }
      expect(kPlayerProviderNames, contains(name));
    }
  });

  test('a name that only holds one of them is free', () {
    for (final name in [
      'com.test.remote',
      'Remote.films',
      'Remote Films',
      'Locals',
      'Addon',
      'Add on',
      '',
      ' ',
    ]) {
      expect(isReservedProviderName(name), isFalse, reason: '"$name"');
    }
  });
}

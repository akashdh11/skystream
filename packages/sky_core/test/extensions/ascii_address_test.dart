import 'package:sky_core/sky_core.dart' show asciiAddressOf;
import 'package:test/test.dart';

void main() {
  for (final (typed, known) in [
    (
      'https://bücher.example/repo.json',
      'https://xn--bcher-kva.example/repo.json',
    ),
    ('https://BÜCHER.example', 'https://xn--bcher-kva.example'),
    ('bücher.example', 'xn--bcher-kva.example'),
    ('https://faß.example/ü?q=ö#ä', 'https://xn--fa-hia.example/ü?q=ö#ä'),
    ('https://пример.example:8080/', 'https://xn--e1afmkfd.example:8080/'),
    (
      'stremio://日本語.example/manifest.json',
      'stremio://xn--wgv71a119e.example/manifest.json',
    ),
    ('https://日本語。example/a', 'https://xn--wgv71a119e.example/a'),
    ('https://me@münchen.example/', 'https://me@xn--mnchen-3ya.example/'),
    ('https://a.café.example/', 'https://a.xn--caf-dma.example/'),
    ('https://💡.example/', 'https://xn--ds8h.example/'),
  ]) {
    test('$typed is asked for as $known', () {
      expect(asciiAddressOf(typed), known);
    });
  }

  for (final same in [
    '',
    'https://films.example/ü',
    'bücher',
    'films.example/ü',
    'ein Büchlein',
    'これは。文です',
    'https://',
  ]) {
    test('"$same" stays as it is', () => expect(asciiAddressOf(same), same));
  }
}

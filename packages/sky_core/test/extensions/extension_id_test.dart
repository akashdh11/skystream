import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('an id is its system and its id, and two alike are equal', () {
    const a = ExtensionId(ExtensionSystem.cloudstream, 'Example');
    const b = ExtensionId(ExtensionSystem.cloudstream, 'Example');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const ExtensionId(ExtensionSystem.skystream, 'Example')));
    expect(a, isNot(const ExtensionId(ExtensionSystem.cloudstream, 'example')));
  });

  test('the key is the system name, a colon and the id', () {
    expect(
      const ExtensionId(
        ExtensionSystem.stremio,
        'https://addon.invalid/manifest.json',
      ).key,
      'stremio:https://addon.invalid/manifest.json',
    );
    expect(const ExtensionId(ExtensionSystem.nuvio, 'x').toString(), 'nuvio:x');
  });

  test('a Stremio id with a key in its path labels and prints as its host', () {
    const id = ExtensionId(
      ExtensionSystem.stremio,
      'https://addon.invalid:8080/realdebrid=KEY123/manifest.json',
    );
    expect(id.label, 'stremio:addon.invalid');
    expect(id.toString(), 'stremio:addon.invalid');
    expect(id.key, contains('KEY123'));
  });

  test('a non-URL id keeps its key as label and string', () {
    const id = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
    expect(id.label, id.key);
    expect(id.toString(), 'skystream:com.example.plugin');
  });

  test('the systems are the four, in this order', () {
    expect(ExtensionSystem.values.map((s) => s.name), [
      'skystream',
      'cloudstream',
      'nuvio',
      'stremio',
    ]);
  });

  test('an id with an authority labels as its host, whatever its scheme', () {
    const id = ExtensionId(
      ExtensionSystem.stremio,
      'stremio://addon.invalid/sekretkey/manifest.json',
    );
    expect(id.label, 'stremio:addon.invalid');
    expect('$id', isNot(contains('sekretkey')));
  });

  test("a label leaves out a person's key in the address's host", () {
    const key = 'a1s2d3f4g5h6j7k8';
    const id = ExtensionId(
      ExtensionSystem.stremio,
      'https://$key.addon.invalid/manifest.json',
    );
    expect(id.label == 'stremio:….addon.invalid', isTrue);
    // Nor in one that doesn't parse as an address, for what stands where its
    // port should.
    const odd = ExtensionId(
      ExtensionSystem.stremio,
      'https://$key.addon.invalid:80a/manifest.json',
    );
    expect(odd.label == 'stremio:https://….addon.invalid:…/…', isTrue);
  });

  test('a label tells nothing that stands beside a broken address', () {
    const key = 'a1s2d3f4g5h6j7k8';
    for (final (id, label) in [
      ('https://us3r:$key/manifest.json', 'https://…/…'),
      ('$key https://a.test:x/$key and $key', 'https://a.test:…/…'),
      ('https://{"k":"$key"}/manifest.json', 'https://…/…'),
      (
        r'https:\/\/a.test:x\/'
            '$key',
        r'https:\/\/a.test:…\/…',
      ),
    ]) {
      expect(
        ExtensionId(ExtensionSystem.stremio, id).label == 'stremio:$label',
        isTrue,
        reason: label,
      );
    }
    for (final id in ['https:/manifest.json?$key', 'https:/$key', '://$key']) {
      expect(
        ExtensionId(ExtensionSystem.stremio, id).label == 'stremio',
        isTrue,
      );
    }
    // An id that is no address is what it is.
    const scraper = ExtensionId(ExtensionSystem.nuvio, 'my:films/v2');
    expect(scraper.label, 'nuvio:my:films/v2');
  });
}

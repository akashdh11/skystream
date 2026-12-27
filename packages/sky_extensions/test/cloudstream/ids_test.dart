// CloudStream provider ids and episode tokens (plan 2F-3, Ruling 2F-9).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  const plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Test');

  group('CloudStreamProviderId', () {
    test('format gives cs3:<slug>/<internalName>/<providerName>', () {
      expect(
        CloudStreamProviderId.format(plugin, 'Test Provider'),
        'cs3:a1b2c3d4e5/Test/Test Provider',
      );
    });

    test('parse round-trips format, provider names with a slash too', () {
      for (final name in [
        'Test',
        'Anime / Dub',
        'ü 🎬',
        'Part: One',
        'cs3:x',
      ]) {
        final id = CloudStreamProviderId.format(plugin, name);
        expect(CloudStreamProviderId.parse(id), (plugin, name));
      }
    });

    test('parse refuses an id that is not cs3: and one without a provider', () {
      expect(CloudStreamProviderId.parse('skystream:a/b/c'), isNull);
      expect(CloudStreamProviderId.parse('a1b2c3d4e5/Test/Provider'), isNull);
      expect(CloudStreamProviderId.parse('cs3:'), isNull);
      expect(CloudStreamProviderId.parse('cs3:a1b2c3d4e5'), isNull);
      expect(CloudStreamProviderId.parse('cs3:a1b2c3d4e5/Test'), isNull);
      expect(CloudStreamProviderId.parse('cs3:a1b2c3d4e5/Test/'), isNull);
      expect(CloudStreamProviderId.parse('cs3:/Test/Provider'), isNull);
      expect(CloudStreamProviderId.parse('cs3:a1b2c3d4e5//Provider'), isNull);
      expect(CloudStreamProviderId.parse('cs3:a:b'), isNull);
      expect(CloudStreamProviderId.parse('cs3:cs3:a/b/c'), isNotNull);
    });
  });

  group('CloudStreamTokens', () {
    test('episode tokens carry any data there and back', () {
      for (final data in ['/watch/1', '{"id": 1, "ep": "ü 🎬"}', '']) {
        final token = CloudStreamTokens.episode(data);
        expect(token, startsWith('cs3data:'));
        expect(CloudStreamTokens.decodeEpisode(token), (
          data: data,
          torrent: false,
        ));
        expect(CloudStreamTokens.isTorrent(token), isFalse);
      }
    });

    test('torrent tokens are marked', () {
      final token = CloudStreamTokens.torrent('magnet:?xt=urn:btih:abc');
      expect(token, startsWith('cs3torrent:'));
      expect(CloudStreamTokens.isTorrent(token), isTrue);
      expect(CloudStreamTokens.decodeEpisode(token), (
        data: 'magnet:?xt=urn:btih:abc',
        torrent: true,
      ));
    });

    test('anything else is left as it is', () {
      expect(CloudStreamTokens.decodeEpisode('https://x.test/1'), (
        data: 'https://x.test/1',
        torrent: false,
      ));
    });
  });
}

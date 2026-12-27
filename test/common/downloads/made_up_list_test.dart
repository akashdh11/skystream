// Plan 5D (Task 5D-4; R1): playlists that an extension has written itself. Every
// address and token is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/made_up_list.dart';
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

const _parts = '''
#EXTM3U
#EXT-X-TARGETDURATION:4
#EXTINF:4,
https://cdn.site.test/1.ts?token=made-up-4711
#EXTINF:4,
https://cdn.site.test/2.ts?token=made-up-4711
#EXT-X-ENDLIST
''';

const _sizes = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
https://cdn.site.test/low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720
https://other.test/high.m3u8
''';

StreamResult _link(String url) => StreamResult(url: url, source: 'Server');

void main() {
  final proxy = LocalProxyService.instance;
  setUp(proxy.startServer);
  tearDown(proxy.shutdown);

  test('one is read from our own proxy, and stands for the site of its first '
      'address', () async {
    final link = _link(proxy.serveM3u8(_parts));
    expect(isMadeUp(link), isTrue);
    final list = (await readMadeUp(link))!;
    expect(list.text, _parts);
    expect(list.first.host, 'cdn.site.test');
    expect(list.first.path, '/1.ts');

    final sizes = await readMadeUp(_link(proxy.serveM3u8(_sizes)));
    expect(sizes!.first.path, '/low.m3u8');
  });

  test('none that names no address of its own, that is no list, or that is '
      'gone', () async {
    for (final text in [
      _parts.replaceAll('https://cdn.site.test/', ''),
      'nothing of the kind',
      '',
    ]) {
      expect(await readMadeUp(_link(proxy.serveM3u8(text))), isNull);
    }
    final address = Uri.parse(proxy.serveM3u8(_parts));
    final gone = address.replace(path: '/1_1.m3u8');
    expect(isMadeUp(_link('$gone')), isTrue);
    expect(await readMadeUp(_link('$gone')), isNull);
  });

  test('any other link is not one, and nobody is asked', () async {
    for (final url in [
      'https://cdn.site.test/main.m3u8',
      proxy.getProxyUrl('https://cdn.site.test/main.m3u8'),
      'http://127.0.0.1:1/1_1.m3u8?t=old',
      'magnet:?xt=urn:btih:0',
      '',
    ]) {
      expect(isMadeUp(_link(url)), isFalse);
      expect(await readMadeUp(_link(url)), isNull);
    }
  });

  test('its text shows none of it', () async {
    final list = await readMadeUp(_link(proxy.serveM3u8(_parts)));
    expect('$list', 'MadeUpList(hidden)');
  });
}

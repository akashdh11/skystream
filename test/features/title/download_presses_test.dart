// Which link the next episode takes by itself (all in 3.0, line 1). Every address
// is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadId;
import 'package:skystream/features/title/application/download_presses.dart';
import 'package:skystream/features/title/application/provider_links.dart';

ProviderLink _link(String source, {int? quality, String host = 'a.test'}) =>
    ProviderLink(
      StreamResult(
        url: 'https://$host/$source-$quality.mkv',
        source: source,
        quality: quality,
      ),
      1,
    );

DownloadId _episode(int n, [String title = 'glass']) => DownloadId(title, '$n');

void main() {
  late DownloadPresses presses;
  setUp(() => presses = DownloadPresses());

  void pick(int episode, ProviderLink link) =>
      presses.begun(_episode(episode), link.stream, isChosen: true);

  test('the one with the same name and height', () {
    pick(1, _link('Two', quality: 720));
    final links = [
      _link('One', quality: 720),
      _link('Two', quality: 1080),
      _link('Two', quality: 720, host: 'b.test'),
    ];
    expect(presses.usualIn(_episode(2), links), links[2]);
    expect(presses.usualIn(_episode(2), links.sublist(0, 2)), isNull);
    expect(presses.usualIn(_episode(2, 'other'), links), isNull);
  });

  test('of several that are called alike the one from the same host, and none '
      'where that says nothing', () {
    pick(1, _link('Two', host: 'b.test'));
    final a = _link('Two'), b = _link('Two', host: 'b.test');
    expect(presses.usualIn(_episode(2), [a, b]), b);
    expect(presses.usualIn(_episode(2), [a, _link('Two')]), isNull);
    expect(
      presses.usualIn(_episode(2), [b, _link('Two', host: 'b.test')]),
      isNull,
    );
  });

  test('none for an episode that began with it before, nor after an Undo', () {
    final link = _link('Two');
    pick(1, link);
    expect(presses.usualIn(_episode(1), [link]), isNull);
    expect(presses.usualIn(_episode(2), [link]), link);
    presses.begun(_episode(2), link.stream, isChosen: false);
    expect(presses.usualIn(_episode(2), [link]), isNull);
    expect(presses.usualIn(_episode(3), [link]), link);
    presses.undone(_episode(2));
    expect(presses.usualIn(_episode(3), [link]), isNull);
  });

  test('a link without a name is nobody\'s usual one', () {
    pick(1, _link('Two'));
    pick(2, _link('auto'));
    expect(presses.usualIn(_episode(3), [_link('Two'), _link('auto')]), isNull);
  });
}

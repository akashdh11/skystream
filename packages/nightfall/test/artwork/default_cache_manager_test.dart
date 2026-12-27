// The one place outside `NfArtwork` that touches `CachedNetworkImageProvider`:
// it makes the app's artwork cache the one that every `CachedNetworkImage`
// uses, the player's included (1F-8).

import 'package:cached_network_image/cached_network_image.dart'
    show CachedNetworkImageProvider;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show setDefaultArtworkCacheManager;

import '../support/artwork_fixtures.dart' show barrelExports;
import '../support/fake_cache_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // This test runs first, and the order matters: once a manager is set, the
  // provider's own default is never built, whoever reads it, so a call that
  // read the default first would show only here.
  test('the manager it is given is the one a CachedNetworkImage uses unless '
      'it brings its own, the last one given wins, and the library\'s own '
      'cache, on the device\'s storage, is never built', () async {
    // The library's default cache starts by asking where the temporary
    // directory is.
    const storage = MethodChannel('plugins.flutter.io/path_provider');
    final asked = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storage, (call) async {
      asked.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storage, null));

    final first = FakeArtworkCacheManager();
    final second = FakeArtworkCacheManager();
    setDefaultArtworkCacheManager(first);
    await pumpEventQueue();
    expect(asked, isEmpty);
    expect(CachedNetworkImageProvider.defaultCacheManager, same(first));
    setDefaultArtworkCacheManager(second);
    expect(CachedNetworkImageProvider.defaultCacheManager, same(second));
  });

  // The file is exported with a `show` list, as the other artwork files are.
  test(
    'the barrel exports setDefaultArtworkCacheManager, with a show list',
    () {
      expect(barrelExports()['src/artwork/default_cache_manager.dart'], {
        'setDefaultArtworkCacheManager',
      });
    },
  );
}

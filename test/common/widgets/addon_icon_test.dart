// Plan 3S (Task 3S-9; SRCH-23): an add-on's icon, as it stands beside the
// add-on's name. It fills the square it is given with the add-on's own picture,
// the whole of it, or with the puzzle piece the app has for an add-on that
// lists none or whose picture can't be shown. A screen reader hears nothing of
// it: the name is beside it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfArtworkScope,
        NfIcons,
        PassThroughArtworkUrlResolver;
import 'package:skystream/common/widgets/addon_icon.dart';

import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';

void main() {
  setUpAll(loadAppTestFonts);

  Future<SilentCacheManager> pump(WidgetTester tester, String? url) async {
    final cache = SilentCacheManager();
    await pumpAppScreen(
      tester,
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: cache,
        child: Center(
          child: SizedBox.square(dimension: 16, child: AddonIcon(url)),
        ),
      ),
    );
    return cache;
  }

  testWidgets("it is the add-on's picture, whole, in the square it is given", (
    tester,
  ) async {
    const url = 'https://img.test/films.png';
    final cache = await pump(tester, url);
    final picture = find.byType(NfArtwork);
    expect(tester.getSize(picture), const Size.square(16));
    final NfArtwork(:kind, :fit) = tester.widget<NfArtwork>(picture);
    expect((kind, fit), (ArtworkKind.logo, BoxFit.contain));
    expect(cache.askedUrls, [url]);
    expect(find.byIcon(NfIcons.puzzle), findsNothing);
    expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
  });

  testWidgets('with no picture it is the puzzle piece, as large', (
    tester,
  ) async {
    final cache = await pump(tester, null);
    final glyph = find.byIcon(NfIcons.puzzle);
    final drawn = tester.getRect(glyph);
    expect(drawn.width, closeTo(16, 0.01));
    expect(drawn.height, closeTo(16, 0.01));
    expect(find.byType(NfArtwork), findsNothing);
    expect(cache.asked, isEmpty);
    expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
  });

  testWidgets("it is the puzzle piece too where the picture can't be shown, "
      'until the add-on gives another', (tester) async {
    await pump(tester, 'https://img.test/broken.png');
    tester.widget<NfArtwork>(find.byType(NfArtwork)).onFailed!();
    await tester.pump();
    expect(find.byIcon(NfIcons.puzzle), findsOneWidget);
    expect(find.byType(NfArtwork), findsNothing);
    await pump(tester, 'https://img.test/films.png');
    expect(find.byType(NfArtwork), findsOneWidget);
    expect(find.byIcon(NfIcons.puzzle), findsNothing);
  });
}

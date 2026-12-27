// Settings' title on a phone held upright: as high as the titles of its pages and as
// Library's, so that no title jumps on the way from a tab into a page or to another
// tab.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeader;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/pump_router_app.dart';

void main() {
  final english = AppLocalizationsEn();

  testWidgets('stands as high as the titles of its pages and as Library\'s', (
    tester,
  ) async {
    tester.view.viewPadding = const FakeViewPadding(top: 47 * 3);
    addTearDown(tester.view.resetViewPadding);
    final app = await pumpRouterApp(tester, location: '/settings');
    await tester.pumpAndSettle();
    double middleOf(String title, {Type of = NfPageHeader}) => tester
        .getCenter(
          find.descendant(of: find.byType(of), matching: find.text(title)),
        )
        .dy;

    final tab = middleOf(english.settings);
    for (final (page, title) in [
      ('general', english.general),
      ('player', english.player),
      ('network', english.network),
    ]) {
      app.router.go('/settings/$page');
      await tester.pumpAndSettle();
      expect(middleOf(title), moreOrLessEquals(tab), reason: page);
      app.router.go('/settings');
      await tester.pumpAndSettle();
    }
    app.router.go('/library');
    await tester.pumpAndSettle();
    expect(middleOf(english.library, of: LibraryScreen), moreOrLessEquals(tab));
    expect(tester.takeException(), isNull);
  });
}

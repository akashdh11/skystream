// The bar with what plays on the TV, over the navigation of a phone's Home. The
// masters are drawn on ARM Linux alone (`tool/goldens.sh`); a Mac skips them.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/app/remote/remote_overrides.dart';
import 'package:skystream/features/remote/presentation/remote_bar.dart';

import '../../features/remote/support/remote_pages.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';

void main() {
  setUpAll(loadAppTestFonts);

  for (final direction in TextDirection.values) {
    testWidgets('golden: the bar over the pill, ${direction.name}', (
      tester,
    ) async {
      await pumpRouterApp(
        tester,
        textDirection: direction,
        overrides: [
          ...remoteOverrides(),
          ...phoneOverrides(FakeSession(playingRemote), devices: [pairedTv]),
        ],
      );
      await tester.pumpAndSettle();
      // The time after which a phone asks what plays.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(RemoteBar), findsOneWidget);
      await expectLater(
        find.byType(WidgetsApp).first,
        matchesGoldenFile('goldens/remote_bar_${direction.name}.png'),
      );
    }, skip: skipGoldens);
  }
}

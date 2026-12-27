// Task 1G-14 (decision 98, 1G Ruling 25): a TV launch restored into the player
// over a tab, through the app's own root. 1E's tv_shell_focus_test covers the
// same restore under 1E's harness; this one runs it on `SkyStreamApp`, its
// builder chain and the real router, with the player replaced by the stand-in.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, MultimediaItem, PlayerLaunch;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, applyPreset, expectFocus, press;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;

import '../support/player_probe.dart';
import 'support/app_test_overrides.dart';

/// A TV with 2 GB.
const _tvFacts = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

/// A one-item clip, as the router's own tests open it.
final _launch = PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: '', provider: 'X'),
  videoUrl: 'v',
);

void main() {
  testWidgets(
    "TV: a restore into the player over a tab with no stop lands on the tab's rail item, through the app's own root",
    (tester) async {
      applyPreset(tester, FormFactorPreset.tv);
      await pumpApp(tester, facts: _tvFacts, realRouter: true);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Navigator).first),
      );
      unawaited(
        container.read(appRouterProvider).push(kPlayerPath, extra: _launch),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
      await tester.restartAndRestore(); // the codec saved a marker only, so the restored player leaves (1E Ruling 43)
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsNothing);
      expectFocus('rail.home'); // not on the hidden branch route's scope, where go_router's defaults would put it
      await press(tester, 'D');
      expectFocus('rail.explore');
    },
  );
}

// The player route host with the player's real surroundings: the app's theme,
// scroll behaviour, traversal policy and focus rule, and the metrics of the
// view. It waits for the data the player reads. A page that the player opens
// over itself has the player's own surroundings. What the host gives the player
// and what stays the app's is in player_route_host_scopes_test.dart, and the
// ways out when there is nothing to play are in
// player_route_host_leave_test.dart.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        InputModality,
        NfScrollBehavior,
        NfSpinner,
        NfTheme,
        SpatialTraversalPolicy;
import 'package:sky_player_platform_interface/testing.dart'
    show FakePlayerEngine;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press, pumpNf;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

// The player's own fakes (read-only: this test edits no player file).
import '../../features/player/vlc_screen_harness.dart';
import 'support/player_host_harness.dart';

class _Popup extends PopupRoute<void> {
  _Popup(this.page);
  final WidgetBuilder page;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'popup';
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Builder(builder: page);
}

void main() {
  testWidgets(
    'the player stands in the app\'s theme, traversal and scroll behaviour, with the view\'s metrics',
    (tester) async {
      final contexts = <BuildContext>[];
      await pumpHost(tester, seen: contexts.add);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      final c = contexts.last;
      final home = tester.element(find.text('open', skipOffstage: false));
      expect(
        Theme.of(c),
        // Round the button's words is a theme of its own.
        Theme.of(tester.element(find.byType(TextButton, skipOffstage: false))),
      );
      expect(FocusTraversalGroup.of(c), isA<SpatialTraversalPolicy>());
      expect(FocusTraversalGroup.of(c), same(FocusTraversalGroup.of(home)));
      expect(ScrollConfiguration.of(c).runtimeType, NfScrollBehavior);
      expect(
        (MediaQuery.sizeOf(c), MediaQuery.paddingOf(c).top),
        (const Size(960, 540), 0.0),
      );
      expect([
        ScaffoldMessenger.maybeOf(c),
        Navigator.maybeOf(c),
        AppLocalizations.of(c),
      ], everyElement(isNotNull));
    },
  );
  testWidgets(
    'the player shows focus as the app does, and the app\'s strategy stands while it is open and after',
    (tester) async {
      late BuildContext c;
      await pumpHost(
        tester,
        seen: (x) => c = x,
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(
        LogicalKeyboardKey.enter,
      ); // a keyboard user opens it
      await tester.pumpAndSettle();
      expect(InputModality.of(c).focusVisible, isTrue);
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.highlightStrategy,
        FocusHighlightStrategy.alwaysTraditional,
      );
      await tester.tap(find.text('open')); // a mouse user opens it
      await tester.pumpAndSettle();
      expect(InputModality.of(c).focusVisible, isFalse);
    },
  );
  testWidgets(
    'the real PlayerScreen builds inside the host and leaves cleanly',
    (tester) async {
      installEngineMocks();
      addTearDown(removeEngineMocks);
      await pumpNf(
        tester,
        PlayerRouteHost(launch: hostLaunch),
        above: hostScope(
          playerOverrides([
            playerEngineBuilderProvider.overrideWithValue(FakePlayerEngine.new),
          ], profile: const DeviceProfile(isTv: true)),
        ),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
        localizationsDelegates: hostL10n.delegates,
        supportedLocales: hostL10n.locales,
      );
      await settle(tester);
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: texturePlatform,
  );
  testWidgets(
    'the player waits for its data and shows only a spinner until then',
    (tester) async {
      final ready = Completer<void>();
      var built = 0;
      await pumpNf(
        tester,
        PlayerRouteHost(launch: hostLaunch),
        above: hostScope([
          playerDataReadyProvider.overrideWith((ref) => ready.future),
          playerScreenBuilderProvider.overrideWithValue((l) {
            built++;
            return const SizedBox.expand();
          }),
        ]),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
        localizationsDelegates: hostL10n.delegates,
        supportedLocales: hostL10n.locales,
      );
      expect([built, find.byType(NfSpinner).evaluate().length], [0, 1]);
      ready.complete();
      await tester.pump();
      await tester.pump();
      expect([built, find.byType(NfSpinner).evaluate().length], [1, 0]);
    },
  );
  testWidgets(
    'what the player opens over itself has the player\'s theme and focus',
    (tester) async {
      final contexts = <BuildContext>[];
      await pumpHost(tester, seen: contexts.add);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      late BuildContext popup;
      unawaited(
        Navigator.of(contexts.last).push(
          _Popup((c) {
            popup = c;
            return const SizedBox.shrink();
          }),
        ),
      );
      await tester.pumpAndSettle();
      // They are built below the root Overlay, beside the host and not in it:
      // whatever the host put round the player, they would be without.
      final player = contexts.last;
      expect(Theme.of(popup), Theme.of(player));
      expect(
        FocusTraversalGroup.of(popup),
        same(FocusTraversalGroup.of(player)),
      );
    },
  );
}

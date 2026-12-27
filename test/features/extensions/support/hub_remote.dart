// A TV's remote over an extension hub, in the app's own router and shell (plan
// 6C-11). After each frame it asks what a person would see: one stop has the
// focus, and once nothing glides any more it lies wholly inside the safe area.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, SafeStartDecision;
import 'package:sky_test/sky_test.dart' as remote show hold, press;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, focusedStopId;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/extensions.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/pump_router_app.dart';
import 'hub_fakes.dart';

/// Where a TV shows everything, in dp: 48 in from its sides, 27 from its top and
/// its foot (Android TV's overscan).
const Rect tvSafeArea = Rect.fromLTRB(48, 27, 960 - 48, 540 - 27);

/// A 4K television of the kind that isn't low on memory, or with [low] one that
/// is.
DeviceFacts tvFacts({bool low = false}) => DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: low,
  is32BitUserland: false,
  totalRamMb: low ? 1000 : 4000,
);

/// The controller of the hub on the screen.
HubController hubOf(WidgetTester tester) {
  final page = find.byType(ExtensionHubPage);
  return ProviderScope.containerOf(tester.element(page)).read(
    hubControllerProvider(tester.widget<ExtensionHubPage>(page).hub).notifier,
  );
}

final class HubRemote {
  HubRemote._(this.tester, this.app);

  final WidgetTester tester;
  final RouterHarness app;

  /// Opens the app at [location] over [stage], with the focus on Settings' list
  /// as after a start, and shows it for as long as its first frames take. [prefs]
  /// are the person's settings, by the names they are stored under.
  static Future<HubRemote> open(
    WidgetTester tester,
    HubStage stage, {
    String location = '/settings/skystream',
    TextDirection textDirection = TextDirection.ltr,
    ValueNotifier<Locale>? locale,
    SafeStartDecision decision = SafeStartDecision.normal,
    bool low = false,
    Map<String, Object> prefs = const {},
    List<Override> more = const [],
  }) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      textDirection: textDirection,
      location: location,
      locale: locale,
      overrides: [
        ...stage.overrides(
          await testPreferences(prefs),
          decision: decision,
          facts: tvFacts(low: low),
        ),
        ...more,
      ],
    );
    final hub = HubRemote._(tester, app);
    await hub.settle();
    return hub;
  }

  /// The stop that has the focus.
  String get at => focusedStopId() ?? 'nothing';

  /// The box of what has the focus, on the screen.
  Rect get seen {
    final box =
        FocusManager.instance.primaryFocus!.context!.findRenderObject()!
            as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// One frame, [after] the last; and what it leaves is looked at.
  Future<void> frame([
    Duration after = const Duration(milliseconds: 16),
  ]) async {
    await tester.pump(after);
    look();
  }

  /// As many frames as a glide and an overlay's way in take.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await frame(const Duration(milliseconds: 50));
    }
  }

  /// Fails unless a person sees where they are.
  void look() {
    final stop = focusedStopId();
    expect(stop, isNotNull, reason: 'the focus is on no stop');
    final box = seen;
    if (SchedulerBinding.instance.transientCallbackCount > 0) {
      // On its way, with the page or the panel that it is on.
      return;
    }
    // A panel lies closer to the side, as the kit draws it.
    final over = ModalRoute.of(FocusManager.instance.primaryFocus!.context!)!;
    final safe = Rect.fromLTRB(
      over is NfOverlayRoute ? 24 : tvSafeArea.left,
      tvSafeArea.top,
      960 - (over is NfOverlayRoute ? 24 : 48),
      tvSafeArea.bottom,
    ).inflate(0.01);
    expect(
      safe.contains(box.topLeft) && safe.contains(box.bottomRight),
      isTrue,
      reason: '$stop is at $box, not wholly inside $tvSafeArea',
    );
  }

  /// Puts the focus on the stop [stop] of the page on top; the arrows go there
  /// when it is a row that isn't built.
  Future<void> place(String stop) async {
    final route = FocusManager.instance.primaryFocus!.context!;
    InputModalityScope.revealFocus(route);
    final engine = FocusEngine.of(route);
    final key = FocusMemory.routeKeyOf(route);
    if (!engine.focusStop(key, stop)) {
      const control = '.control';
      if (at.endsWith(control)) {
        engine.focusStop(key, at.substring(0, at.length - control.length));
        await frame();
      }
      for (final arrow in ['D', 'U']) {
        for (String? last; at != stop && at != last;) {
          last = at;
          await remote.press(tester, arrow);
          await frame();
        }
      }
    }
    await settle();
    expect(at, stop, reason: '$stop is not there');
  }

  /// Presses [keys] one after the other, as `press` names them, and lets each
  /// come to rest.
  Future<void> press(String keys) async {
    for (final key in keys.replaceAll(' ', '').split('')) {
      await remote.press(tester, key);
      look();
      await settle();
    }
  }

  /// Presses [key] and says where the focus went.
  Future<String> to(String key) async {
    await press(key);
    return at;
  }

  /// Holds [key] for [repeats], at a remote's own pace.
  Future<void> hold(
    String key, {
    required int repeats,
    Future<void> Function(Duration)? wait,
  }) => remote.hold(
    tester,
    key,
    repeats: repeats,
    initialDelay: const Duration(milliseconds: 400),
    wait: wait,
  );

  /// A Back that Android gives the app without a key, as it does from its
  /// thirteenth version on.
  Future<void> systemBack() async {
    await tester.binding.handlePopRoute();
    look();
    await settle();
  }

  /// Types [query] into the field [stop] as the TV's own keyboard hands it over:
  /// the field itself takes no key there.
  Future<void> type(String stop, String query) async {
    final field = tester.widget<NfTextField>(
      find.byWidgetPredicate((it) => it is NfTextField && it.stopId == stop),
    );
    field.controller.text = query;
    field.onChanged!(query);
    await settle();
  }

  /// The page's scroll: that of the list the stop [stop] lies in.
  ScrollPosition scrollOf(Type page) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(page),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;
}

/// What the screen suites of Home, its synced row, Explore and Search share of
/// their steps: how a run waits, presses, taps, clicks and reads where focus
/// is. [SuiteSteps] is for all four, [HomeSuiteSteps] for the two that walk
/// Home's page; each suite's run mixes them in, and keeps what is its own.
///
/// Every wait is bounded, and looks again every 100 ms, pumping, so none races
/// the frame that brings what it waits for (Ruling 3E-57(c)).
library;

import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FormFactor, NfBottomPill, NfIcons;
import 'package:sky_test/sky_test.dart' show findStop, focusedStopId, press;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show homeSnapshotStoreProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;

import 'device_steps.dart' show pumpUntil;

/// How long a wait pumps before it looks again.
const _step = Duration(milliseconds: 100);

/// How long a press's focus is waited for.
const _focusBound = Duration(seconds: 10);

/// The mouse whose wheel turns, apart from the pointers the test's own
/// gestures take.
const _wheelPointer = 900;

/// The steps every screen suite takes.
mixin SuiteSteps {
  /// What drives the app.
  WidgetTester get tester;

  // -- Waiting ----------------------------------------------------------------

  /// Pumps until [done] holds (`pumpUntil`). At [within] it fails, naming
  /// [what] it waited for, the texts on screen, and where focus is.
  Future<void> until(
    bool Function() done,
    String what, {
    Duration within = const Duration(seconds: 30),
  }) async {
    try {
      await pumpUntil(tester, done, timeout: within, reason: what);
    } on TestFailure catch (failure) {
      throw TestFailure(
        '${failure.message ?? ''} Focus is on '
        '${focusedStopId() ?? 'no stop'}.',
      );
    }
  }

  /// Pumps until [done] holds, or for [within]: whether it came.
  Future<bool> settle(bool Function() done, Duration within) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed >= within) return false;
      await tester.pump(_step);
    }
    return true;
  }

  /// Pumps for [time].
  Future<void> dwell(Duration time) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < time) {
      await tester.pump(_step);
    }
  }

  // -- Focus and keys ---------------------------------------------------------

  /// Waits up to 10 s for focus on [stop], then expects it there, for [why].
  Future<void> focusOn(String stop, String why) async {
    await settle(() => focusedStopId() == stop, _focusBound);
    expect(focusedStopId(), stop, reason: why);
  }

  /// Presses [key], then [focusOn].
  Future<void> move(String key, String stop, String why) async {
    await press(tester, key);
    await focusOn(stop, why);
  }

  /// Whether focus is on a stop of the TV rail's, `rail.<tab>`.
  bool onRail() => focusedStopId()?.startsWith('rail.') ?? false;

  /// The field the primary focus is in, the one macOS's text input sends its
  /// selectors to; else null.
  EditableTextState? focusedEditable() {
    final focus = FocusManager.instance.primaryFocus;
    return focus?.context?.findAncestorStateOfType<EditableTextState>();
  }

  /// Esc as a Mac delivers it (Ruling 3G-136; Ruling 3F-39, N12): the key,
  /// as the framework hears it, then, when the framework has left its down
  /// unhandled with a field focused, the `cancelOperation:` that macOS's
  /// text input sends that field for such a key, then a frame.
  ///
  /// On macOS, Flutter's text editing shortcuts leave Esc in a focused
  /// `EditableText` to the platform (`_macDisablingTextShortcuts` in
  /// `DefaultTextEditingShortcuts`). The field maps the selector to
  /// `DismissIntent` (`intentForMacOSSelector`) and invokes it from the
  /// primary focus (`EditableTextState.performSelector`). A key the framework
  /// leaves unhandled goes on to the platform. flutter_test answers such a
  /// key with the selector only through its own text input
  /// (`MacOSTestTextInputKeyHandler`), which a device's live binding leaves
  /// unregistered (`registerTestTextInput`): so the suite sends the selector
  /// as the platform would, and only then. With no field focused the framework
  /// takes Esc itself, and nothing more is sent.
  Future<void> macEsc() async {
    final handled = await tester.sendKeyEvent(
      LogicalKeyboardKey.escape,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.escape,
    );
    if (Platform.isMacOS && !handled && !tester.testTextInput.isRegistered) {
      focusedEditable()?.performSelector('cancelOperation:');
    }
    await tester.pump();
  }

  // -- Touch and mouse --------------------------------------------------------

  /// Taps the stop [id] once a tap at its centre reaches it.
  Future<void> tapStop(String id) async {
    final stop = findStop(id);
    await until(
      () => stop.hitTestable().evaluate().isNotEmpty,
      'the stop $id to take a tap',
    );
    await tester.tap(stop);
    await tester.pump();
  }

  /// A click of the mouse's primary button at [at].
  Future<void> click(Offset at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    await mouse.down(at);
    await mouse.up();
    await mouse.removePointer();
    await tester.pump();
  }

  /// The mouse's wheel turned at [at], [dy] dp down.
  Future<void> wheel(Offset at, double dy) async {
    final pointer = TestPointer(_wheelPointer, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.addPointer(location: at));
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
    await tester.sendEventToBinding(pointer.removePointer());
    await tester.pump();
  }

  // -- What shows -------------------------------------------------------------

  /// A phone's steps need it held upright (Ruling 3E-65, m3): held sideways,
  /// its chrome is the short window's top pill, not the bottom pill the steps
  /// use. Checked as soon as the target is known, before the start's install
  /// and load, which a phone held sideways would spend for nothing (Ruling
  /// 3E-67, the final re-review's N3).
  void expectUpright() {
    final form = FormFactor.of(tester.element(find.byType(AppShell)));
    expect(
      form.orientation,
      Orientation.portrait,
      reason:
          "the phone's steps need the phone held upright, where its chrome is "
          'the bottom pill, and it is held sideways (${form.windowSize}): '
          'turn it upright, with auto-rotate off, and run the suite again',
    );
  }

  /// The phone's bottom pill, as the shell built it last.
  NfBottomPill bottomPill() =>
      tester.widget<NfBottomPill>(find.byType(NfBottomPill));

  /// Whether [surface]'s one widget is on a route that is current, its
  /// transition in done.
  bool opened(Finder surface) {
    final found = surface.evaluate();
    if (found.isEmpty) return false;
    final route = ModalRoute.of(found.first);
    return route != null &&
        route.isCurrent &&
        (route.animation?.isCompleted ?? true);
  }

  /// Whether [finder]'s first widget is on a route at rest: current, its
  /// transition done; or on none.
  bool routeAtRest(Finder finder) {
    final found = finder.evaluate();
    if (found.isEmpty) return false;
    final route = ModalRoute.of(found.first);
    return route == null ||
        (route.isCurrent && (route.animation?.isCompleted ?? true));
  }

  /// Whether a ⋯, More options (`NfIcons.more`), shows on [card]: its centre
  /// inside the card's box.
  bool moreOn(Finder card) {
    if (card.evaluate().isEmpty) return false;
    final box = tester.getRect(card);
    for (final element in find.byIcon(NfIcons.more).evaluate()) {
      final render = element.renderObject;
      if (render is RenderBox &&
          render.hasSize &&
          box.contains(render.localToGlobal(render.size.center(Offset.zero)))) {
        return true;
      }
    }
    return false;
  }
}

/// The steps the suites over Home's page take besides.
mixin HomeSuiteSteps on SuiteSteps {
  /// The app's container.
  ProviderContainer get container;

  /// The chosen provider's id in the Home-providers view, once chosen.
  String get providerId;

  /// Home's page: the scroll view keyed `PageStorageKey('home')`, its own
  /// `Scrollable`, the first under it.
  Finder get pageScrollable => find
      .descendant(
        of: find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byKey(const PageStorageKey<String>('home')),
        ),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Home's page's offset.
  double pageOffset() =>
      tester.state<ScrollableState>(pageScrollable).position.pixels;

  /// Waits for the snapshot Home's feed saved of the chosen provider's home
  /// once it landed, which the drop restores, within 30 s.
  Future<void> snapshotSaved() async {
    final store = container.read(homeSnapshotStoreProvider);
    final clock = Stopwatch()..start();
    while (await store.read(providerId) == null) {
      if (clock.elapsed >= const Duration(seconds: 30)) {
        throw TestFailure(
          "Timed out after 30 s waiting for the snapshot Home's feed saves "
          'once its home has landed.',
        );
      }
      await tester.pump(_step);
    }
  }

  /// From Search's page back to Home through the rail: Back to the rail's
  /// Search item, Down to Home, and OK.
  Future<void> tvBackHome() async {
    await move(
      'B',
      'rail.search',
      "Back from Search's page moves focus to the rail's Search item",
    );
    await move('D', 'rail.home', 'Down on the rail reaches Home');
    await press(tester, 'O');
    await until(
      () => find.byType(HomeScreen).evaluate().isNotEmpty,
      'Home shown again',
    );
  }
}

/// How far [at] lies from the nearest corner of [box].
double cornerGap(Rect box, Offset at) => [
  box.topLeft,
  box.topRight,
  box.bottomLeft,
  box.bottomRight,
].map((corner) => (corner - at).distance).reduce(math.min);

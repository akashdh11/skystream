import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodCall, PhysicalKeyboardKey, SystemChannels;
import 'package:flutter/widgets.dart'
    show FocusManager, FocusNode, ScrollPosition;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusStop;

/// A key of the remote: what the framework reads it as, and which key of the
/// keyboard it comes from.
typedef _RemoteKey = ({
  LogicalKeyboardKey logical,
  PhysicalKeyboardKey physical,
});

/// The keys [press] and [hold] know, by their letter.
///
/// Every key names its physical key. A profile build has no debug names, and
/// the test framework looks up a physical key that is not given by its debug
/// name (`event_simulation.dart:689-693`), so a device suite could not send a
/// key that named none. The arrows and Menu name the keys that lookup finds in
/// a debug build, so a host test sends the same events with them. Select is
/// sent from the Enter key and Go Back from the Escape key; the framework has
/// no physical key on file for Go Back.
const Map<String, _RemoteKey> _remote = {
  'L': (
    logical: LogicalKeyboardKey.arrowLeft,
    physical: PhysicalKeyboardKey.arrowLeft,
  ),
  'R': (
    logical: LogicalKeyboardKey.arrowRight,
    physical: PhysicalKeyboardKey.arrowRight,
  ),
  'U': (
    logical: LogicalKeyboardKey.arrowUp,
    physical: PhysicalKeyboardKey.arrowUp,
  ),
  'D': (
    logical: LogicalKeyboardKey.arrowDown,
    physical: PhysicalKeyboardKey.arrowDown,
  ),
  'O': (
    logical: LogicalKeyboardKey.select,
    physical: PhysicalKeyboardKey.enter,
  ),
  'B': (
    logical: LogicalKeyboardKey.goBack,
    physical: PhysicalKeyboardKey.escape,
  ),
  'M': (
    logical: LogicalKeyboardKey.contextMenu,
    physical: PhysicalKeyboardKey.contextMenu,
  ),
};

/// The physical key [press] and [hold] send for each letter they know: the key
/// of the keyboard that the remote's key comes from.
///
/// The D-pad driver's own tests read it, to check that every key names one. It
/// is not part of the driver, and the library does not export it.
@visibleForTesting
Map<String, PhysicalKeyboardKey> get remotePhysicalKeys => {
  for (final MapEntry(:key, :value) in _remote.entries) key: value.physical,
};

/// Whether [press] sends Back as Android 13 and later do to an app that takes
/// the system's own Back (`enableOnBackInvokedCallback`): as that alone, once
/// the button is up, and never as a key.
///
/// False unless a run says otherwise, which then goes that way with all of its
/// presses: `flutter test --dart-define=SKY_SYSTEM_BACK=true`.
const bool kSystemBack = bool.fromEnvironment('SKY_SYSTEM_BACK');

/// Presses the keys of a remote in turn, as an Android TV sends them.
///
/// [keys] has one letter for each press: `L`, `R`, `U` and `D` are the arrows,
/// `O` is OK (Select), `B` is Back (Go Back) and `M` is Menu. Spaces are
/// skipped, so `'R D L'` is three presses. The arrows are the sides of the
/// screen, in right-to-left as well. Any other letter throws an
/// [ArgumentError], before the first key is sent.
///
/// A press is the key going down and coming up. The keys are Android's whatever
/// platform the test runs as.
///
/// Back goes on to the system when no widget used the key as it went down, as
/// on a device: once the key is up, the app gets the `popRoute` message that
/// the engine sends for it, and the route on top is popped. A widget that
/// handles Go Back keeps it. On the first route there is nothing to pop, and
/// the app is asked to exit with `SystemNavigator.pop`; a test sees that by
/// mocking `SystemChannels.platform`. With [systemBack] Back is the system's
/// alone, and no widget gets a key for it ([kSystemBack]).
///
/// Each press is followed by a frame and then by [between]: the frame draws
/// what the key did, and the time passes after it. A test that needs presses a
/// set time apart passes that time as [between].
Future<void> press(
  WidgetTester tester,
  String keys, {
  Duration between = const Duration(milliseconds: 50),
  bool systemBack = kSystemBack,
}) async {
  final pressed = _parse(keys);
  for (final key in pressed) {
    final isBack = key.logical == LogicalKeyboardKey.goBack;
    final used =
        !(isBack && systemBack) &&
        await tester.sendKeyEvent(
          key.logical,
          platform: 'android',
          physicalKey: key.physical,
        );
    if (isBack && !used) await _popRoute(tester);
    await tester.pump();
    await tester.pump(between);
  }
}

/// Holds [key], one of the letters [press] knows, while it repeats [repeats]
/// times, and then lets it go.
///
/// This is what a remote sends for a button held down: the key going down, a
/// first repeat [initialDelay] later, a repeat each [interval] after that for
/// as long as it stays down, and the key coming up. With no [initialDelay],
/// the first repeat comes [interval] after the key goes down too. A remote
/// held on Android repeats first after its key-repeat timeout, 400 ms, and
/// then every 50 ms (`ViewConfiguration.java:84`, `:97` and `:102`, Android
/// 36.1 sources), so `initialDelay: const Duration(milliseconds: 400)` with the
/// default [interval] is its cadence. The keys are Android's whatever platform
/// the test runs as.
///
/// Without [wait], each event is followed by a frame and then by the time to
/// the next: [initialDelay] after the key goes down, and [interval] after each
/// repeat and after the key comes up.
///
/// With [wait], nothing pumps, and the time between the events is what [wait]
/// takes: the key goes down, then `wait(initialDelay ?? interval)`, each repeat
/// is followed by `wait(interval)`, and then the key comes up. A host test
/// passes a [wait] that takes no time; a device suite passes one that waits in
/// real time, so the frames drawn are the app's own.
///
/// Anything but one key throws an [ArgumentError]. Only the key events are
/// sent: holding `B` pops nothing.
Future<void> hold(
  WidgetTester tester,
  String key, {
  required int repeats,
  Duration interval = const Duration(milliseconds: 50),
  Duration? initialDelay,
  Future<void> Function(Duration)? wait,
}) async {
  final held = _remote[key];
  if (held == null) {
    throw ArgumentError.value(
      key,
      'key',
      'is not one key: use one of ${_remote.keys.join(' ')}',
    );
  }
  // The time after an event: the wait alone, or else a frame and then the time.
  Future<void> after(Duration time) async {
    if (wait != null) return wait(time);
    await tester.pump();
    await tester.pump(time);
  }

  await tester.sendKeyDownEvent(
    held.logical,
    platform: 'android',
    physicalKey: held.physical,
  );
  await after(initialDelay ?? interval);
  for (var i = 0; i < repeats; i++) {
    await tester.sendKeyRepeatEvent(
      held.logical,
      platform: 'android',
      physicalKey: held.physical,
    );
    await after(interval);
  }
  await tester.sendKeyUpEvent(
    held.logical,
    platform: 'android',
    physicalKey: held.physical,
  );
  // A hold with a wait ends as the key comes up; one that pumps draws the
  // release and lets the interval pass, as it always has.
  if (wait == null) await after(interval);
}

/// Sends the app what the engine sends when Android asks it to go back: a
/// `popRoute` call on the navigation channel, which the framework turns into a
/// pop of the route on top, or into an exit from the app when there is none.
Future<void> _popRoute(WidgetTester tester) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        const MethodCall('popRoute'),
      ),
      (_) {},
    );

/// The keys [keys] names, or an [ArgumentError] naming the first letter that
/// is not a key.
List<_RemoteKey> _parse(String keys) {
  final parsed = <_RemoteKey>[];
  for (final rune in keys.runes) {
    final letter = String.fromCharCode(rune);
    if (letter == ' ') continue;
    final key = _remote[letter];
    if (key == null) {
      throw ArgumentError.value(
        keys,
        'keys',
        'has "$letter", which is not a key: use ${_remote.keys.join(' ')} and spaces',
      );
    }
    parsed.add(key);
  }
  return parsed;
}

/// The id of the stop that has focus, or null when none has.
///
/// A stop has focus when its node does: it is the node of the primary focus, or
/// the primary focus is inside it. The id is that of the innermost such stop.
String? focusedStopId() {
  for (
    FocusNode? node = FocusManager.instance.primaryFocus;
    node != null;
    node = node.parent
  ) {
    final id = FocusStop.idOf(node);
    if (id != null) return id;
  }
  return null;
}

/// Fails unless the stop whose id is [stopId] has focus.
///
/// The failure says where focus is: "expected focus on a3, but it is on a1" when
/// another stop has it. When focus is in no stop, it names the node that has it,
/// by its debug label or else its type, as in "expected focus on a3, but it is
/// on Root Focus Scope, which is in no stop". It says "on nothing" only when no
/// node has focus.
void expectFocus(String stopId) {
  final actual = focusedStopId();
  if (actual != stopId) {
    fail(
      'expected focus on $stopId, but it is on ${actual ?? _focusInNoStop()}',
    );
  }
}

/// Finds the [FocusStop] whose id is [id], as [focusedStopId] and
/// [expectFocus] name it: the stop a control of the kit builds round itself,
/// or a `TestStop`.
///
/// As any finder does, it passes over a stop that is offstage, inside an
/// `Offstage` or on a route that is not active, unless [skipOffstage] is
/// false. A check that a stop is not built at all passes false.
Finder findStop(String id, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) => widget is FocusStop && widget.id == id,
      description: 'the focus stop "$id"',
      skipOffstage: skipOffstage,
    );

/// The node of the focus stop [id], wherever it is in the focus tree, or
/// null when no node in the tree is that stop's.
///
/// It looks at every node under the root scope, so it finds a stop that
/// [findStop] passes over as offstage, as on a page under another, or a
/// pill's item under a page pushed over the shell. A check of the node, as
/// whether it can take focus, reads it there.
FocusNode? stopNode(String id) {
  for (final node in FocusManager.instance.rootScope.descendants) {
    if (FocusStop.idOf(node) == id) return node;
  }
  return null;
}

/// Sends Tab until the stop whose id is [stopId] has focus, as a keyboard
/// reaches it, each press followed by a frame, and fails, naming the stop and
/// where focus is, when [max] presses have not got it there. A stop that has
/// focus already takes no press.
///
/// Tab is the keyboard's Tab key, physical key and all, as [press] sends its
/// keys, so a device suite may send it as a host test does.
Future<void> tabTo(WidgetTester tester, String stopId, {int max = 20}) async {
  for (var i = 0; i < max && focusedStopId() != stopId; i++) {
    await tester.sendKeyEvent(
      LogicalKeyboardKey.tab,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.tab,
    );
    await tester.pump();
  }
  final actual = focusedStopId();
  if (actual != stopId) {
    fail(
      'expected focus on $stopId within $max presses of Tab, but it is on '
      '${actual ?? _focusInNoStop()}',
    );
  }
}

/// Every offset [position] takes from now on, in turn: [ScrollPosition.pixels]
/// each time the position tells its listeners of a change. The listener is
/// taken off as the test tears down, so nothing more is noted once it has
/// ended, however long the position lives.
List<double> recordOffsets(ScrollPosition position) {
  final offsets = <double>[];
  void note() => offsets.add(position.pixels);
  position.addListener(note);
  addTearDown(() => position.removeListener(note));
  return offsets;
}

/// Where focus is when it is in no stop: "nothing", or the node that has it.
String _focusInNoStop() {
  final node = FocusManager.instance.primaryFocus;
  if (node == null) return 'nothing';
  final label = node.debugLabel;
  final name = label == null || label.isEmpty ? '${node.runtimeType}' : label;
  return '$name, which is in no stop';
}

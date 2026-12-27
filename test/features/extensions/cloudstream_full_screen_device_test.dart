// What the plain host's full screen asks of the device (plan 2F-10, Ruling
// 2F-72; v2's `FullScreenDevice`, extension_full_screen.dart:30-63, :220-227
// and :271-282 at f5523ae0). While a plugin's full-screen window shows, the
// device is asked for what that window wants: the bars hidden, the screen kept
// on when it asks, and an iPhone turned as it asks. It is asked again whenever
// that changes and on a return from the background while a full-screen window
// shows, and given back once, whichever way the full screen goes. The form
// overlay asks nothing.
//
// The device is a fake that records what it is asked: the app's own, which
// does the asking, is test/app/extensions/system_full_screen_device_test.dart.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiSession, CloudStreamUiWindow;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/extensions/application/cloudstream_full_screen_device.dart';
import 'package:skystream/features/extensions/presentation/show_cloudstream_screen.dart';

import '../../support/app_golden.dart';
import 'support/cloudstream_ui_fakes.dart';

const _page = ValueKey<String>('page');

/// A device that records what it is asked, each call a line.
final class _Device implements CloudStreamFullScreenDevice {
  _Device(this._calls);

  final List<String> _calls;

  @override
  Future<void> enter({
    required bool keepScreenOn,
    List<DeviceOrientation>? orientations,
  }) async {
    final turned = orientations == null
        ? 'free'
        : orientations.map((orientation) => orientation.name).join('+');
    _calls.add('enter $keepScreenOn $turned');
  }

  @override
  Future<void> leave() async => _calls.add('leave');
}

/// A session showing [windows], as the engine's JSON gives them.
CloudStreamUiSession _session(
  FakeUiApi api,
  List<Map<String, Object?>> windows,
) {
  final session = CloudStreamUiSession.test(
    api,
    windows: [for (final json in windows) CloudStreamUiWindow.fromJson(json)],
  );
  addTearDown(session.dispose);
  return session;
}

/// Opens [session]'s screen on a page laid out like [preset], its full
/// screens asking devices that record into [calls].
Future<void> _open(
  WidgetTester tester,
  CloudStreamUiSession session,
  List<String> calls, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  await pumpAppScreen(
    tester,
    const SizedBox.expand(key: _page),
    preset: preset,
    overrides: [
      cloudStreamFullScreenDevicesProvider.overrideWithValue(
        () => _Device(calls),
      ),
    ],
  );
  unawaited(showCloudStreamScreen(tester.element(find.byKey(_page)), session));
  await _run(tester);
}

/// Runs half a second of frames: an overlay's entrance or exit.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A full-screen game: [id], wanting the screen on when [keepScreenOn], and
/// turned as [orientation] says.
Map<String, Object?> _game(
  String id, {
  bool keepScreenOn = false,
  int? orientation,
}) => windowJson(
  id,
  textNode(1, 'Game'),
  fullScreen: true,
  keepScreenOn: keepScreenOn,
  orientation: orientation,
);

void main() {
  setUpAll(loadAppTestFonts);

  late FakeUiApi api;
  late List<String> calls;
  setUp(() {
    api = FakeUiApi();
    calls = [];
  });

  testWidgets('the full screen asks for what its window wants as it opens, '
      'and gives it back as it goes; the form overlay asks nothing', (
    tester,
  ) async {
    final settings = windowJson('w1', textNode(9, 'Settings'));
    final session = _session(api, [settings]);
    await _open(tester, session, calls);
    expect(calls, isEmpty, reason: 'the form overlay');
    session.receive(uiEvent(1, [settings, _game('w2', keepScreenOn: true)]));
    await _run(tester);
    expect(calls, ['enter true free']);
    session.receive(uiEvent(1, [settings]));
    await _run(tester);
    expect(calls, ['enter true free', 'leave']);
  });

  testWidgets('it asks again when what the window wants changes, and only '
      'then; a dialog over the window asks nothing more', (tester) async {
    final session = _session(api, [_game('w1')]);
    await _open(tester, session, calls);
    session.receive(uiEvent(1, [_game('w1')]));
    await _run(tester);
    expect(calls, ['enter false free'], reason: 'the same wants');
    session.receive(
      uiEvent(1, [_game('w1'), windowJson('w2', textNode(20, 'Paused'))]),
    );
    await _run(tester);
    expect(calls, ['enter false free'], reason: 'the window under the dialog');
    session.receive(uiEvent(1, [_game('w1', keepScreenOn: true)]));
    await _run(tester);
    expect(calls, ['enter false free', 'enter true free']);
  });

  testWidgets('back from the background it asks again; the screen ending '
      'gives the device back', (tester) async {
    final session = _session(api, [_game('w1', keepScreenOn: true)]);
    await _open(tester, session, calls);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, ['enter true free', 'enter true free']);
    session.receive(uiClosed(1));
    await _run(tester);
    expect(calls, ['enter true free', 'enter true free', 'leave']);
  });

  testWidgets('a return from the background while the screen is ending, its '
      'windows gone, asks nothing, and the end still gives the device back, '
      'once (N3)', (tester) async {
    final session = _session(api, [_game('w1', keepScreenOn: true)]);
    await _open(tester, session, calls);
    // The engines publish no windows a moment before they end a screen.
    session.receive(uiEvent(1, const []));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    session.receive(uiClosed(1));
    await _run(tester);
    expect(calls, ['enter true free', 'leave']);
  });

  testWidgets('on an iPhone a window that asks for landscape turns it, one '
      'that asks for portrait holds it upright, and one that asks nothing '
      'leaves it to the device', (tester) async {
    final session = _session(api, [_game('w1', orientation: 0)]);
    await _open(tester, session, calls);
    session.receive(uiEvent(1, [_game('w1', orientation: 1)]));
    await _run(tester);
    session.receive(uiEvent(1, [_game('w1')]));
    await _run(tester);
    expect(calls, [
      'enter false landscapeLeft+landscapeRight',
      'enter false portraitUp',
      'enter false free',
    ]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('an iPad is left to turn by itself', (tester) async {
    final session = _session(api, [_game('w1', orientation: 0)]);
    await _open(
      tester,
      session,
      calls,
      preset: FormFactorPreset.tabletPortrait,
    );
    expect(calls, ['enter false free']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('on an Android phone a window that asks for landscape is left '
      'to Android, which the plugin asked itself', (tester) async {
    final session = _session(api, [_game('w1', orientation: 0)]);
    await _open(tester, session, calls);
    expect(calls, ['enter false free']);
  });

  test('what an iPhone holds for each of Android\'s orientations', () {
    const landscape = [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ];
    const portrait = [DeviceOrientation.portraitUp];
    for (final requested in [0, 6, 8, 11]) {
      expect(cloudStreamOrientationsFor(requested), landscape);
    }
    for (final requested in [1, 7, 9, 12]) {
      expect(cloudStreamOrientationsFor(requested), portrait);
    }
    for (final requested in [null, -1, 2, 4, 10]) {
      expect(cloudStreamOrientationsFor(requested), isNull);
    }
  });
}

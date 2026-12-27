// From the gear of a CloudStream extension into the extension's own window and
// back, with a TV's remote (plan 6D, R10; Task 6D-7): over the page of all that
// is installed, and over the hub, in the app's own router, and in the frame that
// the app shows a window in. A test stands for
// the engine, and for the door to the windows (`extensionWindowsProvider`), whose
// own tests are in `test/common/extensions`.
//
// Every extension and host is made up.
import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfFullScreenSurface;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamUiSession, CloudStreamUiWindow;
import 'package:sky_test/sky_test.dart' show expectFocus, press;
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/features/extensions/application/cloudstream_screen_controller.dart'
    show cloudStreamPatience;
import 'package:skystream/features/extensions/extensions.dart'
    show showCloudStreamScreen;

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../domain/support/hub_shelf.dart';
import '../support/cloudstream_hub.dart';
import '../support/cloudstream_ui_fakes.dart';
import '../support/hub_fakes.dart';
import '../support/hub_remote.dart';

const _group = 'settings-cloudstream';
const _installed = '$_group-installed';
final _charlie = cloudIdOf('charlie');
final _row = '$_installed.${cloudTokenOf('charlie')}.open';
final _gear = '$_row.control';

/// Opens the page of all that is installed, or the hub ([onHub]), with three
/// extensions, the last of which has a window, and puts the focus on its first
/// row.
Future<(HubRemote, HubStage)> _open(
  WidgetTester tester, {
  bool onHub = false,
}) async {
  const names = ['alpha', 'bravo', 'charlie'];
  final stage = HubStage(
    system: ExtensionSystem.cloudstream,
    shelf: cloudStreamed(
      shelfOf(
        installed: [for (final name in names) installedOf(name, from: 'one')],
        repositories: [
          repositoryOf(
            'one',
            checkedAt: DateTime.now().toUtc(),
            items: [for (final name in names) itemOf(name)],
          ),
        ],
      ),
    ),
  );
  stage.cloudStream.hasWindow.value = {
    for (final name in names) cloudIdOf(name): name == 'charlie',
  };
  final remote = await HubRemote.open(
    tester,
    stage,
    location: '/settings/cloudstream${onHub ? '' : '/installed'}',
  );
  await remote.press('R');
  return (remote, stage);
}

/// Lets a window come or go. The page is looked at once it has gone: the frame's
/// button stands a little closer to the top than a page's stops may, and no stop
/// has the focus while a window that has ended goes.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Has a window of charlie's come over the page, as the app shows it: one that
/// the person [asked] for, or one that it opens by itself.
Future<(CloudStreamUiSession, FakeUiApi)> _show(
  WidgetTester tester,
  HubStage stage, {
  bool asked = true,
}) async {
  final door = stage.cloudStream.windows, api = FakeUiApi();
  final session = CloudStreamUiSession.test(
    api,
    plugin: _charlie,
    name: 'Charlie',
    windows: [
      CloudStreamUiWindow.fromJson(
        windowJson(
          'w1',
          column(1, [
            {'id': 2, 'kind': 'button', 'text': 'One', 'tappable': true},
          ]),
        ),
      ),
    ],
  );
  addTearDown(session.dispose);
  if (asked) {
    door.say(_charlie, const ExtensionWindowOpen(ExtensionWindowKind.settings));
    unawaited(
      session.done.then((_) {
        const ended = ExtensionWindowEnd.closed;
        door
          ..say(_charlie, const ExtensionWindowApplying(ended))
          ..say(_charlie, const ExtensionWindowApplied(ended));
      }),
    );
  }
  unawaited(showCloudStreamScreen(rootNavigatorKey.currentContext!, session));
  await _run(tester);
  expect(find.byType(NfFullScreenSurface), findsOneWidget);
  expectFocus('cs.node.2');
  return (session, api);
}

/// How a window ends.
typedef _End = Future<void> Function(
  WidgetTester tester,
  CloudStreamUiSession session,
  FakeUiApi api,
);

final Map<String, _End> _ends = {
  '×': (tester, session, api) async {
    await press(tester, 'U');
    expectFocus('cs.close');
    await press(tester, 'O');
    expect(api.sent, ['closeUi false']);
    session.receive(uiClosed(1));
  },
  'Back': (tester, session, api) async {
    await press(tester, 'B');
    expect(api.sent, hasLength(1));
    session.receive(uiClosed(1));
  },
  '"Force close"': (tester, session, api) async {
    api.holdCloses = true;
    await press(tester, 'U');
    expectFocus('cs.close');
    await press(tester, 'O');
    await tester.pump(cloudStreamPatience);
    await _run(tester);
    expect(find.widgetWithText(NfButton, 'Force close'), findsOneWidget);
    expectFocus('cs.close');
    await press(tester, 'O');
    expect(api.sent, ['closeUi false', 'closeUi true']);
    api.releaseCloses();
  },
  'an engine that stopped': (tester, session, api) async {
    session.receive(uiClosed(1, reason: 'unloaded'));
  },
};

void main() {
  setUpAll(loadAppTestFonts);

  for (final MapEntry(key: name, value: end) in _ends.entries) {
    testWidgets('from the gear into the window, and by $name back to the '
        'gear', (tester) async {
      final (remote, stage) = await _open(tester);
      await remote.place(_gear);
      final place = remote.seen;
      expect(await remote.to('O'), _gear);
      expect(stage.cloudStream.windows.asked, [
        (id: _charlie, kind: ExtensionWindowKind.settings),
      ]);
      final (session, api) = await _show(tester, stage);
      await end(tester, session, api);
      await _run(tester);
      expect(find.byType(NfFullScreenSurface), findsNothing);
      await remote.settle();
      expect(remote.at, _gear);
      expect(remote.seen, place);
      expect(await remote.to('L'), _row);
    });
  }

  testWidgets("from a detail's Settings and back to it", (tester) async {
    final (remote, stage) = await _open(tester);
    await remote.place(_row);
    expect(await remote.to('O'), '$_group-detail.settings');
    expect(await remote.to('O'), '$_group-detail.settings');
    final (session, api) = await _show(tester, stage);
    await _ends['×']!(tester, session, api);
    await _run(tester);
    expect(find.byType(NfFullScreenSurface), findsNothing);
    await remote.settle();
    expect(remote.at, '$_group-detail.settings');
  });

  for (final (page, stops) in [
    (
      'the hub',
      [
        '$_group.switch',
        '$_group.check',
        '$_group.installed.open',
        '$_group.${tokenOf('one')}.open',
      ],
    ),
    (
      'the page of all that is installed',
      ['$_installed.${cloudTokenOf('bravo')}.open', _gear],
    ),
  ]) {
    testWidgets('a window that Play opened comes over $page and leaves the '
        'person where they were', (tester) async {
      final (remote, stage) = await _open(tester, onHub: page == 'the hub');
      for (final stop in stops) {
        await remote.place(stop);
        final place = remote.seen;
        final (session, _) = await _show(tester, stage, asked: false);
        session.receive(uiClosed(1));
        await _run(tester);
        expect(find.byType(NfFullScreenSurface), findsNothing);
        await remote.settle();
        expect(remote.at, stop);
        expect(remote.seen, place);
      }
    });
  }
}

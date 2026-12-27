// What plays on the TV, over the navigation at the bottom of a phone's tabs: where
// the bar stands, what its two buttons do, the room the page and the toasts leave
// for it, and the way to it by the arrows.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        stopNode;
import 'package:skystream/app/remote/remote_overrides.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/remote/presentation/remote_bar.dart';
import 'package:skystream/features/remote/presentation/remote_screen.dart';

import '../../features/remote/support/remote_pages.dart';
import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/pump_router_app.dart';

const _film = 'remote-bar.film';
const _play = 'remote-bar.play';

/// The app on Home, with an episode on the TV that its phone steers.
Future<FakeSession> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final session = FakeSession(playingRemote);
  await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    overrides: [
      ...remoteOverrides(),
      ...phoneOverrides(session, devices: [pairedTv]),
    ],
  );
  await tester.pumpAndSettle();
  return session;
}

/// Lets the time pass after which a phone asks what plays.
Future<void> _asks(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

double _room(WidgetTester tester) =>
    ShellInsets.of(tester.element(find.byType(HomeScreen))).bottom;

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('it stands over the pill while something plays, and the page '
      'leaves its room', (tester) async {
    final session = await _pump(tester);
    expect(find.byType(RemoteBar), findsNothing);
    expect(_room(tester), 68);
    final pill = tester.getRect(findStop('nav.home'));

    await _asks(tester);
    final bar = tester.getRect(findStop(_film));
    expect(find.text('Glass Harbor'), findsOneWidget);
    expect(find.text('Playing on Living room TV'), findsOneWidget);
    expect(tester.getRect(findStop('nav.home')), pill, reason: 'the pill');
    // The pill is 60 dp high, 8 dp over the edge, and the bar 8 dp over it.
    expect(844 - bar.bottom, 76);
    expect(_room(tester), 68 + 8 + 60);

    session.becomes(connected());
    await _asks(tester);
    expect(find.byType(RemoteBar), findsNothing);
    expect(_room(tester), 68);
    expect(tester.getRect(findStop('nav.home')), pill, reason: 'the pill');
  });

  testWidgets('a press opens the remote, and Pause is a button of its own', (
    tester,
  ) async {
    final session = await _pump(tester);
    await _asks(tester);
    await tester.tap(findStop(_play));
    await tester.pumpAndSettle();
    expect(session.sent, [
      {'t': 'film', 'do': 'pause'},
    ]);
    expect(find.byType(RemoteScreen), findsNothing);
    await tester.tap(find.text('Glass Harbor'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RemoteScreen), findsOneWidget);
  });

  testWidgets('the arrows go from the pill up to it, and on into the page', (
    tester,
  ) async {
    await _pump(tester);
    await _asks(tester);
    stopNode('nav.home')!.requestFocus();
    await tester.pump();
    expectFocus('nav.home');
    await press(tester, 'U');
    expectFocus(_film);
    await press(tester, 'R');
    expectFocus(_play);
    await press(tester, 'D');
    expect(focusedStopId(), startsWith('nav.'));
    await press(tester, 'U');
    expect(focusedStopId(), startsWith('remote-bar.'));
    await press(tester, 'U');
    expect(
      focusedStopId(),
      isNot(anyOf(startsWith('nav.'), startsWith('remote'))),
    );
  });

  testWidgets('in large text it is higher, and cuts nothing at its foot', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester);
    await _asks(tester);
    final bar = tester.getRect(findStop(_film));
    expect(bar.height, greaterThan(60));
    expect(_room(tester), 68 + 8 + bar.height);
    // The whole line has no room any more, and the device's name does.
    expect(find.text('Playing on Living room TV'), findsNothing);
    final line = tester.getRect(find.text('Living room TV'));
    expect(line.bottom, lessThanOrEqualTo(bar.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('from right to left the picture stands on the right', (
    tester,
  ) async {
    await _pump(tester, textDirection: TextDirection.rtl);
    await _asks(tester);
    expect(
      tester.getCenter(findStop(_play)).dx,
      lessThan(tester.getCenter(find.text('Glass Harbor')).dx),
    );
  });

  for (final preset in [
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
  ]) {
    testWidgets('a pill at the top has none (${preset.name})', (tester) async {
      final session = await _pump(tester, preset: preset);
      await _asks(tester);
      expect(find.byType(RemoteBar), findsNothing);
      expect(session.watches, 0, reason: 'nobody is asked');
    });
  }
}

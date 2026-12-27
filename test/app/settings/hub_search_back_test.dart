// A Back out of the search of an extension hub, and of a repository's page, in
// the app's own router (plan 6C-11): it empties the search first, wherever on
// the page the focus is and with none at all, and takes nothing off the page
// from beside it.
import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, focusedStopId;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_results.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/hub_fakes.dart';
import '../../features/extensions/support/hub_pump.dart' show hubGroup, hubStop;
import '../../support/pump_router_app.dart';
import '../../support/system_back.dart';
import '../support/test_preferences.dart';

final String _token = tokenOf('one');

void main() {
  const hub = '/settings/skystream';
  final pages = {
    'the hub': (place: hub, group: hubGroup, page: ExtensionHubPage),
    "a repository's page": (
      place: '$hub/$_token',
      group: '$hubGroup-$_token',
      page: RepositoryPage,
    ),
  };

  Future<void> open(
    WidgetTester tester,
    FormFactorPreset preset,
    String place, {
    Size? window,
  }) async {
    final stage = HubStage(
      shelf: shelfOf(
        repositories: [
          repositoryOf(
            'one',
            title: 'Nimbus Official',
            checkedAt: DateTime.now(),
            items: [for (var i = 0; i < 20; i++) itemOf('b$i')],
          ),
        ],
      ),
    );
    await pumpRouterApp(
      tester,
      preset: preset,
      location: place,
      overrides: stage.overrides(
        await testPreferences(),
        facts: DeviceFacts(
          isTv: false,
          isDesktopOs: preset.isDesktopOs,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4000,
        ),
      ),
    );
    if (window != null) tester.view.physicalSize = window;
    await tester.pumpAndSettle();
  }

  /// A desktop's window with the list of the sections beside the page, but no
  /// room for a repository beside its hub: its page is a step on the way there.
  const oneStepIn = Size(1000, 800);

  /// The page, or what the search of the whole hub shows over it beside the
  /// repositories.
  final shown = find.byWidgetPredicate(
    (widget) =>
        widget is HubResults ||
        widget is RepositoryPage ||
        widget is ExtensionHubPage,
  );

  /// The field of a search that is open: on the page itself, or beside the
  /// repositories.
  final field = find.descendant(of: shown, matching: find.byType(EditableText));

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String group) async {
    // Beside the repositories a page has the search of the whole hub over it.
    final own = hubStop('$group.find');
    await tester.tap(own.evaluate().isEmpty ? hubStop('$hubGroup.find') : own);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'b7');
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).controller.text, 'b7');
  }

  /// Onto a row, past the search's own button, and the chips over a repository's
  /// rows.
  Future<void> toRow(WidgetTester tester) async {
    for (var i = 0; i < 4 && !'${focusedStopId()}'.endsWith('.open'); i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(focusedStopId(), endsWith('.open'));
  }

  // Null is Esc.
  for (final (preset, way) in [
    (FormFactorPreset.desktop, null),
    for (final way in SystemBack.values) ...[
      (FormFactorPreset.tabletLandscape, way),
      (FormFactorPreset.phonePortrait, way),
    ],
  ]) {
    Future<void> back(WidgetTester tester) =>
        way?.go(tester) ?? key(tester, LogicalKeyboardKey.escape);

    for (final MapEntry(key: name, value: at) in pages.entries) {
      testWidgets('after Enter, which leaves the focus on nothing, '
          '${way == null ? 'Esc' : 'a Back by ${way.name}'} empties the search '
          'of $name (${preset.name})', (tester) async {
        await open(tester, preset, at.place);
        await type(tester, at.group);
        await key(tester, LogicalKeyboardKey.enter);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNull);
        await back(tester);
        expect(find.byType(at.page), findsOneWidget);
        expect(field, findsNothing);
      });
    }
  }

  for (final MapEntry(key: name, value: at) in pages.entries) {
    testWidgets('Alt+← from a row of $name empties the search, and does no '
        'second step', (tester) async {
      await open(tester, FormFactorPreset.desktop, at.place, window: oneStepIn);
      await type(tester, at.group);
      await toRow(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await key(tester, LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      expect(find.byType(at.page), findsOneWidget);
      expect(field, findsNothing);
    });
  }

  for (final MapEntry(key: name, value: at) in pages.entries) {
    for (final where in ['the field', 'a row']) {
      testWidgets("the mouse's Back with the focus on $where of $name empties "
          'the search, and does no second step', (tester) async {
        await open(
          tester,
          FormFactorPreset.desktop,
          at.place,
          window: oneStepIn,
        );
        await type(tester, at.group);
        if (where == 'a row') await toRow(tester);
        final back = await tester.startGesture(
          tester.getCenter(shown.first),
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await back.up();
        await tester.pumpAndSettle();
        expect(find.byType(at.page), findsOneWidget);
        expect(field, findsNothing);
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
    }

    testWidgets('Esc while the name of a control shows empties the search of '
        '$name, and does no second step', (tester) async {
      await open(tester, FormFactorPreset.desktop, at.place, window: oneStepIn);
      await type(tester, at.group);
      // Enter leaves the focus on nothing; in the field Esc is the field's.
      await key(tester, LogicalKeyboardKey.enter);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
      final named = find.byType(Tooltip).hitTestable().first;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(named));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text(tester.widget<Tooltip>(named).message!), findsWidgets);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(at.page), findsOneWidget);
      expect(field, findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets("from the page's own Back, a Back empties the search first", (
    tester,
  ) async {
    final at = pages.values.last;
    await open(tester, FormFactorPreset.tabletPortrait, at.place);
    await type(tester, at.group);
    // Its focus shows from the first arrow on.
    await key(tester, LogicalKeyboardKey.arrowDown);
    final page = tester.element(find.byType(RepositoryPage));
    FocusEngine.of(page)
        .focusStop(FocusMemory.routeKeyOf(page), '${at.group}.back');
    await tester.pumpAndSettle();
    expect(focusedStopId(), '${at.group}.back');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(RepositoryPage), findsOneWidget);
    expect(field, findsNothing);
  });

  testWidgets('a Back in the frame that takes the focus beside the page is '
      'not lost', (tester) async {
    final at = pages.values.first;
    await open(tester, FormFactorPreset.tabletLandscape, at.place);
    await type(tester, at.group);
    // Onto a row of what is found, past the search's own button: from that one
    // Left goes back into the field.
    for (var i = 0; i < 4 && !'${focusedStopId()}'.endsWith('.open'); i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(focusedStopId(), endsWith('.open'));
    // Over the repositories, which stand between.
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedStopId(), startsWith('$hubGroup.'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(focusedStopId(), 'settings-list.skystream');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ExtensionHubPage), findsNothing);
  });
}

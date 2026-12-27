// "Delete their settings" after a repository was removed (plan 6C, 6C-14), as a
// person meets it: on a phone and a tablet in a toast, which works on once the
// page has gone; on a TV, whose toasts have no action, in the row that stands
// there still. After a removal on the repository's own page it is
// `repository_page_test`'s.
//
// Every name is made up.
import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart'
    show Size, StateSetter, StatefulBuilder, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

final String _one = tokenOf('one');
const _forgetOne = 'Delete its settings';
const _forget = 'Delete their settings';

/// Three extensions from `one`, beside `two`; [keeping] of them have settings.
/// The fake's removal takes them along, as the app's does.
HubStage _stageOf(Iterable<String> keeping) {
  final stage = HubStage();
  const goes = ['ash', 'bay', 'cove'];
  ShelfView shelf({required bool isThere}) => shelfOf(
    installed: [
      if (isThere)
        for (final id in goes) installedOf(id, from: 'one'),
      installedOf('dune', from: 'two'),
    ],
    repositories: [
      if (isThere)
        repositoryOf(
          'one',
          title: 'Nimbus Official',
          items: [for (final id in goes) itemOf(id)],
        ),
      repositoryOf('two', title: 'Harbour', items: [itemOf('dune')]),
    ],
  );
  stage.catalog
    ..keeping.addAll(keeping.map(idOf))
    ..onPlan = ((_) async => CatalogRemoval(goes: goes.map(idOf)))
    ..onRemove = (_) async =>
        scheduleMicrotask(() => stage.shelve(shelf(isThere: false)));
  return stage..shelve(shelf(isThere: true));
}

Future<void> _settle(WidgetTester tester) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what.last);
  await _settle(tester);
}

/// Removes the repository by its row's menu.
Future<void> _remove(WidgetTester tester) async {
  await tester.ensureVisible(hubStop(rowStop(_one)));
  await _settle(tester);
  await tester.longPress(hubStop(rowStop(_one)));
  await _settle(tester);
  await _tap(tester, find.text('Remove'));
  await _tap(tester, find.widgetWithText(NfButton, 'Remove'));
}

Future<void> _oneOf(WidgetTester tester, String stop) async {
  await press(tester, 'O');
  await _settle(tester);
  expectFocus(stop);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('none kept anything: no word of it', (tester) async {
    final stage = _stageOf(const []);
    await pumpHub(tester, stage);
    await _remove(tester);
    expect(stage.catalog.removed, hasLength(1));
    expect(stage.catalog.looks, 1);
    expect(find.text(_forgetOne), findsNothing);
    expect(rowSays(tester, _one), 'Nimbus Official | Removed');
    await _tap(tester, hubStop(rowStop(_one)));
    expect(find.text(_forgetOne), findsNothing);
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
  ]) {
    testWidgets('one of three did: the toast offers it, asks with the number, '
        'and says what went, on a ${preset.name}', (tester) async {
      final stage = _stageOf(['bay']);
      await pumpHub(tester, stage, preset: preset);
      await _remove(tester);
      await takePicture(tester, 'left-toast-${preset.name}');
      expect(find.text('1 provider left settings behind'), findsOneWidget);
      expect(
        rowSays(tester, _one),
        'Nimbus Official | Removed · 1 left settings behind',
      );

      await _tap(tester, find.text(_forgetOne));
      await takePicture(tester, 'left-question-${preset.name}');
      expect(find.text('Delete the settings of 1 provider?'), findsOneWidget);
      expect(
        find.text("Passwords go too. This can't be undone."),
        findsOneWidget,
      );
      await _tap(tester, find.widgetWithText(NfButton, 'Cancel'));
      expect(stage.catalog.forgotten, isEmpty);

      // The row offers it still.
      await _tap(tester, hubStop(rowStop(_one)));
      await takePicture(tester, 'left-menu-${preset.name}');
      await _tap(tester, find.text(_forgetOne));
      await _tap(tester, find.widgetWithText(NfButton, 'Delete'));
      expect(stage.catalog.forgotten, [idOf('bay')]);
      expect(find.text('Deleted the settings of 1 provider'), findsOneWidget);
      expect(rowSays(tester, _one), 'Nimbus Official | Removed');
    });
  }

  testWidgets('on a TV the row has it, and a remote does all of it', (
    tester,
  ) async {
    final stage = _stageOf(['ash', 'cove']);
    await pumpHub(tester, stage, preset: FormFactorPreset.tv);
    await tester.pumpAndSettle();
    final row = rowStop(_one);
    // The way there is the remote's too, and no longer than the page.
    for (var i = 0; i < 12 && focusedStopId() != row; i++) {
      await press(tester, 'D');
      await _settle(tester);
    }
    expectFocus(row);
    await press(tester, 'M');
    await _settle(tester);
    await press(tester, 'D');
    expectFocus('menu.1');
    await _oneOf(tester, 'confirm.cancel');
    await press(tester, 'R');
    await _oneOf(tester, row);
    expect(stage.catalog.removed, hasLength(1));
    // Its toast would have no action, and the row says all there is.
    expect(find.text('2 providers left settings behind'), findsNothing);
    expect(
      rowSays(tester, _one),
      'Nimbus Official | Removed · 2 left settings behind',
    );
    await takePicture(tester, 'left-row-tv');

    await _oneOf(tester, 'menu.0');
    expect(find.text(_forget), findsOneWidget);
    expect(find.text('2 providers left settings behind'), findsOneWidget);
    await _oneOf(tester, 'confirm.cancel');
    expect(find.text('Delete the settings of 2 providers?'), findsOneWidget);
    await takePicture(tester, 'left-question-tv');
    await press(tester, 'R');
    await _oneOf(tester, row);
    expect(stage.catalog.forgotten, [idOf('ash'), idOf('cove')]);
    expect(rowSays(tester, _one), 'Nimbus Official | Removed');
    expect(find.text('Deleted the settings of 2 providers'), findsOneWidget);
  });

  group('once the page has gone', () {
    /// The hub, until the test takes it away.
    Future<void Function()> pumpLeavable(
      WidgetTester tester,
      HubStage stage,
    ) async {
      var isThere = true;
      late StateSetter change;
      await pumpHub(
        tester,
        stage,
        page: StatefulBuilder(
          builder: (_, setState) {
            change = setState;
            return isThere ? const HubFrame() : const Text('Elsewhere');
          },
        ),
      );
      return () => change(() => isThere = false);
    }

    testWidgets('the toast does it all the same, also after the hub\'s '
        'controller', (tester) async {
      // A screen reader holds a toast that has an action.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final stage = _stageOf(['ash', 'bay', 'cove']);
      final leave = await pumpLeavable(tester, stage);
      await _remove(tester);
      final controller = hubControllerOf(tester);
      leave();
      await _settle(tester);
      await tester.pump(const Duration(minutes: 5));
      expect(find.text('Elsewhere'), findsOneWidget);
      expect(
        () => controller.removeData(idOf('ash')),
        throwsA(anything),
        reason: "the hub's controller has gone",
      );

      await _tap(tester, find.text(_forget));
      expect(find.text('Delete the settings of 3 providers?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(NfButton, 'Delete'));
      expect(stage.catalog.forgotten, hasLength(3));
      expect(find.text('Deleted the settings of 3 providers'), findsOneWidget);
    });

    testWidgets('and when it went before the repository had', (tester) async {
      final stage = _stageOf(['ash', 'bay']);
      final done = Completer<void>();
      final whenGone = stage.catalog.onRemove!;
      stage.catalog.onRemove = (url) async {
        await whenGone(url);
        await done.future;
      };
      final leave = await pumpLeavable(tester, stage);
      await _remove(tester);
      expect(find.text(_forget), findsNothing);
      leave();
      await _settle(tester);
      expect(find.text('Elsewhere'), findsOneWidget);
      done.complete();
      await _settle(tester);
      expect(find.text('2 providers left settings behind'), findsOneWidget);
      await _tap(tester, find.text(_forget));
      await _tap(tester, find.widgetWithText(NfButton, 'Delete'));
      expect(stage.catalog.forgotten, hasLength(2));
    });

    testWidgets('it asks of those that did not come back, and says what could '
        'not be done', (tester) async {
      final stage = _stageOf(['ash', 'bay', 'cove']);
      final leave = await pumpLeavable(tester, stage);
      await _remove(tester);
      leave();
      await _settle(tester);
      stage.catalog
        ..cameBack.add(idOf('ash'))
        ..onForget = (id) async {
          if (id == idOf('bay')) throw StateError('made up');
        };
      await _tap(tester, find.text(_forget));
      expect(find.text('Delete the settings of 2 providers?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(NfButton, 'Delete'));
      expect(stage.catalog.forgotten, [idOf('cove')]);
      expect(stage.catalog.keeping, {idOf('ash'), idOf('bay')});
      expect(
        find.text("Couldn't delete the settings of 1 provider"),
        findsOneWidget,
      );
      for (final line in stage.log) {
        expect(line, isNot(contains('bay')));
      }
    });

    testWidgets('all came back: it asks nothing, and says so', (tester) async {
      final stage = _stageOf(['ash']);
      await pumpHub(tester, stage);
      await _remove(tester);
      stage.catalog.cameBack.add(idOf('ash'));
      await _tap(tester, find.text(_forgetOne));
      expect(find.widgetWithText(NfButton, 'Delete'), findsNothing);
      expect(find.text('There are no settings left to delete'), findsOneWidget);
    });
  });

  testWidgets(
    'a second press, while the first still looks, asks nothing more',
    (tester) async {
      final stage = _stageOf(['ash']);
      await pumpHub(tester, stage);
      await _remove(tester);
      final looks = stage.catalog.looks, answer = Completer<void>();
      stage.catalog.onLook = () => answer.future;
      await _tap(tester, find.text(_forgetOne));
      await _tap(tester, hubStop(rowStop(_one)));
      await _tap(tester, find.text(_forgetOne));
      expect(stage.catalog.looks, looks + 1);
      answer.complete();
      await _settle(tester);
      expect(find.text('Delete the settings of 1 provider?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(NfButton, 'Cancel'));
      expect(find.text('Delete the settings of 1 provider?'), findsNothing);
    },
  );

  // In English only: no font of the tests has Hindi's or Kannada's letters, and
  // the boxes in their place are wider than they are.
  testWidgets('the row and the toast are whole on a phone of 360 dp', (
    tester,
  ) async {
    final stage = _stageOf(['ash', 'bay', 'cove']);
    await pumpHub(tester, stage, size: const Size(360, 780));
    await _remove(tester);
    await takePicture(tester, 'left-toast-360');
    for (final says in [
      'Removed · 3 left settings behind',
      '3 providers left settings behind',
      _forget,
    ]) {
      final text = tester.renderObject<RenderParagraph>(find.text(says));
      expect(text.didExceedMaxLines, isFalse, reason: says);
    }
  });
}

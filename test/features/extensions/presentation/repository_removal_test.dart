// The question before a repository goes (plan 6C-7, 6C-R15): it opens at once,
// says what the catalog's own rule says, follows what changes while it is open,
// and removes what it said or nothing.
import 'dart:async';

import 'package:flutter/widgets.dart'
    show Navigator, SizedBox, Text, ValueListenableBuilder, ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_page.dart';
import 'package:skystream/features/extensions/presentation/repository_removal.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../domain/support/hub_shelf.dart';
import '../support/detail_world.dart';
import '../support/hub_pump.dart';

Future<RepositoryRemoval> _ask(WidgetTester tester, String repository) {
  final page = tester.element(find.byType(ExtensionHubPage));
  return removeRepositoryAsking(
    page,
    ProviderScope.containerOf(page),
    hub: HubSystem.skystream,
    repository: tokenOf(repository),
    name: DetailWorld.titleOf(repository),
  );
}

/// What it says of the settings of those that go.
const _kept = ' The settings, passwords too, stay on this device.';

/// What the question says under its title.
String _body(WidgetTester tester) =>
    tester.widget<Text>(find.textContaining('Removes the repository')).data!;

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(NfButton, label));
  await settle(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('it says for each case what the catalog says', (tester) async {
    final world = DetailWorld(lists: {'a': '1', 'b': '1'});
    await pumpHub(tester, world.stage);
    final b = addressOf('b');
    for (final (plan, says) in [
      (
        CatalogRemoval(),
        'Removes the repository. Nothing is installed from it.',
      ),
      (
        CatalogRemoval(goes: [idOf('x')]),
        'Removes the repository and the 1 provider installed from it.$_kept',
      ),
      (
        CatalogRemoval(goes: [idOf('x'), idOf('y'), idOf('z')]),
        'Removes the repository and the 3 providers installed from it.$_kept',
      ),
      (
        CatalogRemoval(moves: [idOf('x'), idOf('y')], to: b),
        'Removes the repository. 2 providers stay and get their updates from '
            'Nimbus Official.',
      ),
      (
        CatalogRemoval(goes: [idOf('z')], moves: [idOf('x')], to: b),
        'Removes the repository and the 1 provider installed from it.$_kept '
            '1 provider stays and gets its updates from Nimbus Official.',
      ),
      (
        CatalogRemoval(stays: [idOf('x')]),
        'Removes the repository. 1 provider stays, but gets no more updates.',
      ),
      (
        CatalogRemoval(goes: [idOf('x')], collections: [b]),
        'Removes the repository and the 1 provider installed from it.$_kept '
            'Stops following Nimbus Official.',
      ),
    ]) {
      world.stage.catalog.onPlan = (_) async => plan;
      final end = _ask(tester, 'a');
      await settle(tester);
      expect(find.text('Remove Community Picks?'), findsOneWidget);
      expect(_body(tester), says);
      await _press(tester, 'Remove');
      expect(await end, (isGone: true, error: null, left: null));
      expect(world.stage.catalog.planned.last, plan);
      expect(world.stage.catalog.removed.last, addressOf('a'));
    }
  });

  testWidgets('it opens before the numbers are there, and follows them', (
    tester,
  ) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    final first = Completer<CatalogRemoval?>();
    world.stage.catalog.onPlan = (_) => first.future;
    final end = _ask(tester, 'a');
    await settle(tester);
    expect(_body(tester), 'Removes the repository.');
    first.complete(CatalogRemoval(goes: [idOf('x'), idOf('z')]));
    await settle(tester);
    expect(
      _body(tester),
      'Removes the repository and the 2 providers installed from it.$_kept',
    );

    // Something was removed elsewhere: the shelf tells it.
    world.stage.catalog.onPlan = (_) async => CatalogRemoval(goes: [idOf('z')]);
    world
      ..from = null
      ..tell();
    await settle(tester);
    expect(
      _body(tester),
      'Removes the repository and the 1 provider installed from it.$_kept',
    );
    await _press(tester, 'Cancel');
    expect(await end, (isGone: false, error: null, left: null));
    expect(world.stage.catalog.removed, isEmpty);
  });

  testWidgets('it reads one plan at a time, and says the numbers while the '
      'shelf goes on', (tester) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    var asked = 0, running = 0, most = 0;
    world.stage.catalog.onPlan = (_) async {
      final goes = [for (var i = 0; i <= asked; i++) idOf('x$i')];
      asked++;
      running++;
      if (running > most) most = running;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      running--;
      return CatalogRemoval(goes: goes);
    };
    final end = _ask(tester, 'a');
    await tester.pump();
    final bodies = <String>{};
    for (var i = 0; i < 20; i++) {
      world
        ..isNew = !world.isNew
        ..tell();
      await tester.pump(const Duration(milliseconds: 100));
      if (i > 5) bodies.add(_body(tester));
    }
    expect(most, 1, reason: '$asked readings, so many at once');
    expect(bodies, isNot(contains('Removes the repository.')));
    expect(bodies.length, greaterThan(2), reason: 'each answer is shown');
    // The last change was read as well, and nothing after it.
    await settle(tester);
    await settle(tester);
    final last = asked;
    expect(
      _body(tester),
      'Removes the repository and the $last providers installed from it.$_kept',
    );
    await settle(tester);
    expect(asked, last);
    await _press(tester, 'Cancel');
    await end;
  });

  testWidgets('an answer that was on its way never comes over what the removal '
      'said since', (tester) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    final late = Completer<CatalogRemoval?>();
    final now = CatalogRemoval(goes: [idOf('x')]);
    world.stage.catalog
      ..onPlan = ((_) => late.future)
      ..onRemove = (_) async {
        if (world.stage.catalog.planned.last != now) {
          throw CatalogRemovalChanged(now);
        }
      };
    final end = _ask(tester, 'a');
    await settle(tester);
    await _press(tester, 'Remove');
    late.complete(CatalogRemoval(goes: [idOf('x'), idOf('z')]));
    await settle(tester);
    expect(
      _body(tester),
      'Removes the repository and the 1 provider installed from it.$_kept',
    );
    await _press(tester, 'Remove');
    expect(await end, (isGone: true, error: null, left: null));
  });

  testWidgets('an older answer never comes over a newer one', (tester) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    final late = Completer<CatalogRemoval?>();
    world.stage.catalog.onPlan = (_) => late.future;
    final end = _ask(tester, 'a');
    await settle(tester);
    world.stage.catalog.onPlan = (_) async => CatalogRemoval(goes: [idOf('z')]);
    world
      ..from = null
      ..tell();
    await settle(tester);
    late.complete(CatalogRemoval(goes: [idOf('x'), idOf('z')]));
    await settle(tester);
    expect(
      _body(tester),
      'Removes the repository and the 1 provider installed from it.$_kept',
    );
    await _press(tester, 'Cancel');
    await end;
  });

  testWidgets(
    'pressed as something changed, it removes nothing, and asks again '
    'with what is so now',
    (tester) async {
      final world = DetailWorld(from: 'a');
      await pumpHub(tester, world.stage);
      final said = CatalogRemoval(goes: [idOf('x')]);
      final now = CatalogRemoval(goes: [idOf('x'), idOf('z')]);
      world.stage.catalog
        ..onPlan = ((_) async => said)
        ..onRemove = (_) async {
          if (world.stage.catalog.planned.last != now) {
            throw CatalogRemovalChanged(now);
          }
        };
      final end = _ask(tester, 'a');
      await settle(tester);
      await _press(tester, 'Remove');
      expect(
        _body(tester),
        'Something has changed meanwhile. Removes the repository and the 2 '
        'providers installed from it.$_kept',
      );
      await _press(tester, 'Remove');
      expect(await end, (isGone: true, error: null, left: null));
      expect(world.stage.catalog.planned, [said, now]);
    },
  );

  testWidgets('pressed before the numbers came, it says them first when '
      'something would go with it', (tester) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    final now = CatalogRemoval(goes: [idOf('x')]);
    world.stage.catalog
      ..onPlan = ((_) => Completer<CatalogRemoval?>().future)
      ..onRemove = (_) async {
        if (world.stage.catalog.planned.last != now) {
          throw CatalogRemovalChanged(now);
        }
      };
    final end = _ask(tester, 'a');
    await settle(tester);
    await _press(tester, 'Remove');
    expect(world.stage.catalog.planned, [CatalogRemoval()]);
    expect(
      _body(tester),
      'Removes the repository and the 1 provider installed from it.$_kept',
    );
    await _press(tester, 'Cancel');
    expect(await end, (isGone: false, error: null, left: null));
  });

  testWidgets('it removes though its page and the hub went long ago', (
    tester,
  ) async {
    final world = DetailWorld(from: 'a');
    final there = ValueNotifier(true);
    addTearDown(there.dispose);
    await pumpHub(
      tester,
      world.stage,
      page: ValueListenableBuilder(
        valueListenable: there,
        builder: (_, isThere, _) =>
            isThere ? const HubFrame() : const SizedBox.expand(),
      ),
    );
    final page = tester.element(find.byType(ExtensionHubPage));
    final end = removeRepositoryAsking(
      Navigator.of(page, rootNavigator: true).context,
      ProviderScope.containerOf(page),
      hub: HubSystem.skystream,
      repository: tokenOf('a'),
      name: DetailWorld.titleOf('a'),
    );
    await settle(tester);
    there.value = false;
    await settle(tester);
    expect(find.byType(ExtensionHubPage), findsNothing);
    await tester.pump(const Duration(minutes: 3));
    await _press(tester, 'Remove');
    expect(await end, (isGone: true, error: null, left: null));
    expect(world.stage.catalog.removed, [addressOf('a')]);
  });

  testWidgets('what went wrong is answered', (tester) async {
    final world = DetailWorld(from: 'a');
    await pumpHub(tester, world.stage);
    const error = CatalogUnreachable(
      system: ExtensionSystem.skystream,
      subject: 'a.test',
      code: CatalogFaultCode.timeout,
      host: 'a.test',
    );
    world.stage.catalog.onRemove = (_) async => throw error;
    final end = _ask(tester, 'a');
    await settle(tester);
    await _press(tester, 'Remove');
    expect(await end, (isGone: false, error: error, left: null));
  });
}

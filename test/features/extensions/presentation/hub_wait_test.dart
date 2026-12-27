// The wait for a row that was just added (`HubListPage.goTo`, plan 6C-10): it
// brings the person there once the shelf has read it, and only while the hub is
// still what they look at.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;

import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A page under the hub, as Settings' list is on a phone.
class _Under extends StatelessWidget {
  const _Under();

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: HubFrame()),
        ),
      ),
      child: const Text('to the hub'),
    ),
  );
}

ShelfView _with(List<String> names) =>
    shelfOf(repositories: [for (final name in names) repositoryOf(name)]);

Future<HubFrameState> _addNew(WidgetTester tester, HubStage stage) async {
  stage.catalog.onAdd = (_, _) async => CatalogRepositoryView(
    url: addressOf('new'),
    kind: 'repository',
    name: 'Orbit',
    position: 1,
    enabled: true,
  );
  await pumpHub(
    tester,
    stage,
    preset: FormFactorPreset.phonePortrait,
    page: const _Under(),
  );
  await tester.tap(find.text('to the hub'));
  await _settle(tester);
  final frame = tester.state<HubFrameState>(find.byType(HubFrame));
  await tester.tap(hubStop('$hubGroup.add-new'));
  await _settle(tester);
  await tester.enterText(
    find.byType(EditableText).last,
    'https://new.test/repo.json',
  );
  await tester.pump();
  await tester.tap(hubStop('form.add'));
  await _settle(tester);
  expect(find.byType(NfForm), findsNothing);
  expect(frame.opened, isEmpty, reason: 'the shelf has not read it yet');
  return frame;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('the row opens once the shelf has read it', (tester) async {
    final stage = HubStage(shelf: _with(['one']));
    final frame = await _addNew(tester, stage);
    stage.shelve(_with(['one', 'new']));
    await _settle(tester);
    expect(frame.opened, [tokenOf('new')]);
  });

  testWidgets('Back, and the shelf reads it while the hub still slides out: '
      'nothing opens', (tester) async {
    final stage = HubStage(shelf: _with(['one']));
    final frame = await _addNew(tester, stage);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(HubFrame), findsOneWidget, reason: 'it slides out');
    stage.shelve(_with(['one', 'new']));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await _settle(tester);
    expect(frame.opened, isEmpty);
  });

  testWidgets('a page came over the hub, and goes an hour later: nothing '
      'opens by itself', (tester) async {
    final stage = HubStage(shelf: _with(['one']));
    final frame = await _addNew(tester, stage);
    final navigator = Navigator.of(frame.context);
    navigator.push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const Scaffold(body: Text('a film')),
      ),
    );
    await _settle(tester);
    stage.shelve(_with(['one', 'new']));
    await _settle(tester);
    expect(frame.opened, isEmpty, reason: 'while it is covered');
    await tester.pump(const Duration(hours: 1));
    navigator.pop();
    await _settle(tester);
    expect(frame.opened, isEmpty, reason: 'as the person comes back');
  });

  testWidgets('a shelf that takes a minute opens nothing any more', (
    tester,
  ) async {
    final stage = HubStage(shelf: _with(['one']));
    final frame = await _addNew(tester, stage);
    await tester.pump(const Duration(minutes: 1));
    stage.shelve(_with(['one', 'new']));
    await _settle(tester);
    expect(frame.opened, isEmpty);
  });
}

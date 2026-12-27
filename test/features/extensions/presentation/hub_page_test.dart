// The extension hub as a page (plan 6C-6, §4 and §5): what stands in its first
// frame, what a step of a check builds, what never moves by itself, and how a
// finger, the keys and a screen reader use it. What stands on it for what is
// known is the domain's tests', and what it does is the controller's.
import 'dart:async';

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, ExtensionId, ExtensionSystem, SettingsPage;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, ExtensionRepository, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, threadTime;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart' show homeChoiceProvider;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders, homeProvidersProvider;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsBodyRow;
import 'package:skystream/features/extensions/application/address_in_hand.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubControllerProvider;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/domain/hub_search.dart'
    show HubFound, HubListing;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart'
    show HubTvBand;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart';
import '../../../support/builds.dart';
import '../../../support/fake_sign_in_probe.dart';
import '../domain/support/hub_shelf.dart';
import '../support/form_stage.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';
import '../support/hub_showcase.dart';

const _check = '$hubGroup.check';
const _search = '$hubGroup.search';

/// "Add repository" in the header; on the page of a TV, and of a hub with nothing
/// in it.
const _add = '$hubGroup.add-new', _addFirst = '$hubGroup.add';

/// What opens the search, in the header.
const _find = '$hubGroup.find';
const _detailClose = 'settings-skystream-detail.close';

/// "All installed", the hub's first row, and the row of the repository [name].
final Finder _all = hubStop(installedRow);
String _repository(String name) => rowStop(tokenOf(name));

/// The row of [extension] on the page of all that is installed.
String _stop(String extension) =>
    rowStop(extensionToken(extension), group: installedGroup);
Finder _row(String extension) => hubStop(_stop(extension));
Finder _control(String extension) => hubStop('${_stop(extension)}.control');
String _says(WidgetTester tester, String extension) =>
    rowSays(tester, extensionToken(extension), group: installedGroup);

/// The row of [extension] among what a search on the hub found: what is
/// installed, and what the repository [from] lists.
String _found(String extension) => rowStop(extensionToken(extension));
String _listed(String extension, {String from = 'one'}) =>
    rowStop(listedKey(from, extension));

/// [count] installed, called `a000` and so on, all of the repository `one`.
ShelfView _many(int count, {int fresh = 0, Duration age = _today}) {
  String nameOf(int at) => 'a${'$at'.padLeft(4, '0')}';
  return shelfOf(
    installed: [
      for (var i = 0; i < count; i++) installedOf(nameOf(i), from: 'one'),
    ],
    repositories: [
      repositoryOf(
        'one',
        checkedAt: ago(age),
        items: [
          for (var i = 0; i < count; i++) itemOf(nameOf(i)),
          for (var i = 0; i < fresh; i++)
            itemOf('n${'$i'.padLeft(4, '0')}', isNew: true),
        ],
      ),
    ],
  );
}

/// [count] repositories, called `r000` and so on, and those called [also], each
/// with one extension; nothing is installed.
ShelfView _repositories(int count, {List<String> also = const []}) => shelfOf(
  repositories: [
    for (final name in [for (var i = 0; i < count; i++) _nameOf(i), ...also])
      repositoryOf(name, checkedAt: ago(_today), items: [itemOf('x-$name')]),
  ],
);

String _nameOf(int at) => 'r${'$at'.padLeft(3, '0')}';

const Duration _today = Duration(hours: 2);

Future<void> _settle(WidgetTester tester) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ScrollPosition _scroll(WidgetTester tester, {Type page = ExtensionHubPage}) =>
    tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(page),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;

/// The person has the hub check its lists.
void _checkNow(WidgetTester tester) =>
    unawaited(hubControllerOf(tester).check());

Future<void> _type(WidgetTester tester, String text) async {
  await typeInSearch(tester, text);
  await _settle(tester);
}

String _typed(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

/// How big the box of each of the page's stops is, which takes the finger.
Map<String, Size> _targets(WidgetTester tester) => {
  for (final element in find.byType(FocusStop).evaluate())
    if ((element.widget as FocusStop).id case final id
        when id.startsWith(hubGroup))
      id: (element.renderObject! as RenderBox).size,
};

void main() {
  setUpAll(loadAppTestFonts);

  group('the first frame', () {
    testWidgets('before anything is read, still rows stand under the search, '
        'and nothing spins', (tester) async {
      final stage = HubStage();
      await pumpHub(tester, stage);
      expect(hubStop(_add), findsOneWidget);
      expect(hubStop(_search), findsNothing);
      expect(find.byType(NfSkeleton), findsWidgets);
      expect(find.byType(HubRowView), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(statusSays(tester), isEmpty);
    });

    testWidgets('how much is installed stands before the lists are read, and '
        'stays where it is as they come', (tester) async {
      final whole = _many(3);
      final stage = HubStage(
        shelf: ShelfView(installed: whole.installed, repositories: null),
      );
      await pumpHub(tester, stage);
      final before = tester.getRect(_all);
      expect(rowSays(tester, 'installed'), 'All installed | 3 providers');
      expect(find.byType(NfSkeleton), findsWidgets);

      stage.shelve(whole);
      await _settle(tester);
      expect(tester.getRect(_all), before);
      expect(find.byType(NfSkeleton), findsNothing);
      expect(hubStop(_repository('one')), findsOneWidget);
      expect(hubStop(_add), findsOneWidget);
    });

    testWidgets('of the page of all that is installed has its rows before the '
        'lists are read, and they stay where they are as these come', (
      tester,
    ) async {
      final whole = _many(3);
      final stage = HubStage(
        shelf: ShelfView(installed: whole.installed, repositories: null),
      );
      await pumpHub(tester, stage, page: installedPage());
      List<Rect> rows() => [
        for (final id in ['a0000', 'a0001', 'a0002']) tester.getRect(_row(id)),
      ];
      final before = rows();
      expect(find.byType(NfSkeleton), findsNothing);

      stage.shelve(whole);
      await _settle(tester);
      expect(rows(), before);
    });

    testWidgets('a hub with nothing in it says what to do first, with one '
        'button and no search', (tester) async {
      await pumpHub(tester, HubStage(shelf: shelfOf()));
      expect(find.text('Add a repository to get providers'), findsOneWidget);
      expect(hubStop(_addFirst), findsOneWidget);
      expect(hubStop(_find), findsNothing);
      expect(hubStop(_check), findsNothing);
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('an empty one stands from its first frame on where it stays, '
          'where the app knows already that nothing is installed, on a '
          '${preset.name}', (tester) async {
        final stage = HubStage();
        await pumpHub(
          tester,
          stage,
          preset: preset,
          more: [nothingIsInstalled],
        );
        expect(find.byType(NfSkeleton), findsNothing);
        expect(hubStop(_check), findsNothing);
        final before = tester.getRect(hubStop(_addFirst));

        stage.shelve(shelfOf());
        await _settle(tester);
        expect(tester.getRect(hubStop(_addFirst)), before);
      });
    }

    testWidgets('and what stands there after all comes as its shelf is read', (
      tester,
    ) async {
      final stage = HubStage();
      await pumpHub(tester, stage, more: [nothingIsInstalled]);
      expect(hubStop(_addFirst), findsOneWidget);

      stage.shelve(_many(2));
      await _settle(tester);
      expect(hubStop(_addFirst), findsNothing);
      expect(_all, findsOneWidget);
      expect(hubStop(_check), findsOneWidget);
    });

    testWidgets('and a shelf that can\'t be read says so', (tester) async {
      final stage = HubStage()..breakShelf(StateError('no'));
      await pumpHub(tester, stage, more: [nothingIsInstalled]);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(hubStop(_addFirst), findsNothing);
    });

    testWidgets('what to do first stands in the middle of the room left, and '
        'is read to its end at 200 % text', (tester) async {
      await pumpHub(tester, HubStage(shelf: shelfOf()));
      final page = tester.getRect(find.byType(CustomScrollView));
      final said = tester.getRect(find.byType(NfEmptyState));
      expect(said.center.dy, closeTo(page.center.dy, 40));

      await tester.pumpWidget(const SizedBox());
      await pumpHub(
        tester,
        HubStage(shelf: shelfOf()),
        size: const Size(360, 480),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(hubStop(_addFirst));
      await tester.pump();
      expect(hubStop(_addFirst).hitTestable(), findsOneWidget);
    });

    testWidgets('what could not be read says so, and Retry reads it again', (
      tester,
    ) async {
      final stage = HubStage()..breakShelf(StateError('no'));
      await pumpHub(tester, stage);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(find.textContaining('Add a repository'), findsNothing);
      expect(hubStop('$hubGroup.retry'), findsOneWidget);
      stage.shelve(_many(2));
      await tester.tap(hubStop('$hubGroup.retry'));
      await _settle(tester);
      expect(_all, findsOneWidget);
      expect(hubStop(_repository('one')), findsOneWidget);
    });

    testWidgets('without a repository there is no check to press for', (
      tester,
    ) async {
      final stage = HubStage(shelf: shelfOf(installed: [installedOf('alpha')]));
      await pumpHub(tester, stage);
      await _settle(tester);
      expect(_all, findsOneWidget);
      expect(hubStop(_check), findsNothing);
      expect(hubStop(_add), findsOneWidget);
    });

    testWidgets('a safe start keeps the list to look at, and offers nothing '
        'that would load', (tester) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage, decision: hubSafeStart);
      expect(_all, findsOneWidget);
      expect(hubStop(_repository('nimbus')), findsOneWidget);
      expect(hubStop(_check), findsNothing);
      expect(hubStop(_add), findsNothing);
      expect(find.byType(NfInfoNote), findsOneWidget);
      expect(stage.passes, isEmpty);

      await tester.pumpWidget(const SizedBox());
      await pumpHub(
        tester,
        stage,
        decision: hubSafeStart,
        page: installedPage(),
      );
      expect(_row('nimbus-movies'), findsOneWidget);
      expect(find.byType(NfInfoNote), findsOneWidget);
      expect(stage.passes, isEmpty);
    });
  });

  group('on a Wi-Fi that wants a sign-in', () {
    final l10n = AppLocalizationsEn();
    ShelfView lists({CatalogFault? fault}) => shelfOf(
      repositories: [
        repositoryOf('one', checkedAt: ago(_today), fault: fault),
        repositoryOf('two', checkedAt: ago(_today), items: [itemOf('alpha')]),
      ],
    );
    final noHost = faultOf(CatalogFaultCode.noHost, host: 'one.test');

    testWidgets('a list that did not come says so, and so does the line over '
        'all of them; its button opens it, and the hub checks again by itself '
        'once that is done', (tester) async {
      final wifi = FakeSignInProbe()..holds = true;
      final stage = HubStage(shelf: lists(fault: noHost));
      await pumpHub(
        tester,
        stage,
        more: [signInProbeProvider.overrideWithValue(wifi)],
      );
      await _settle(tester);
      expect(wifi.asks, 1);
      expect(rowSays(tester, tokenOf('one')), contains(l10n.extRepoFailed));
      final passes = stage.passes.length;

      wifi
        ..holds = false
        ..wanted = true
        ..land(wanted: true);
      await _settle(tester);
      expect(statusSays(tester), l10n.wifiSignInTitle);
      expect(rowSays(tester, tokenOf('one')), contains(l10n.wifiSignInTitle));
      expect(
        rowSays(tester, tokenOf('two')),
        isNot(contains(l10n.wifiSignInTitle)),
      );
      await tester.tap(hubStop('${_repository('one')}.control'));
      await _settle(tester);
      expect(wifi.opened, 1);
      expect(stage.passes, hasLength(passes));

      comeBackSignedIn(tester, wifi);
      await _settle(tester);
      expect(stage.passes, hasLength(passes + 1));
      stage.shelve(lists());
      stage.pass.end();
      await _settle(tester);
      expect(find.textContaining(l10n.wifiSignInTitle), findsNothing);
    });

    testWidgets('nobody is asked while every list came, or a host answered', (
      tester,
    ) async {
      final wifi = FakeSignInProbe(wanted: true);
      final stage = HubStage(shelf: lists());
      await pumpHub(
        tester,
        stage,
        more: [signInProbeProvider.overrideWithValue(wifi)],
      );
      await _settle(tester);
      stage.shelve(
        lists(fault: faultOf(CatalogFaultCode.notFound, number: 404)),
      );
      await _settle(tester);
      expect(wifi.asks, 0);
      expect(find.textContaining(l10n.wifiSignInTitle), findsNothing);
    });
  });

  group('a step', () {
    testWidgets('of a check builds the status line, and no row', (
      tester,
    ) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage);
      _checkNow(tester);
      await _settle(tester);
      stage.pass.checked(1, 4);
      await _settle(tester);
      expect(statusSays(tester), 'Checking 2 of 4 repositories…');

      final built = await builtBy(tester, () async {
        stage.pass.checked(2, 4);
      });
      expect(statusSays(tester), 'Checking 3 of 4 repositories…');
      expect(built.whereType<NfPageHeader>(), hasLength(1));
      expect(built.whereType<HubRowView>(), isEmpty);
      expect(built.whereType<ExtensionHubPage>(), isEmpty);
    });

    // What an update's step builds.
    Future<List<Widget>> updating(WidgetTester tester, HubStage stage) async {
      stage.pass.checked(3, 3);
      await _settle(tester);
      final built = <Widget>[];
      debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
      stage.pass.updating('nimbus-live', '8');
      await tester.pump();
      await tester.pump();
      debugOnRebuildDirtyWidget = null;
      return built;
    }

    testWidgets('of an update builds the status line, and no row', (
      tester,
    ) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
      _checkNow(tester);
      await _settle(tester);
      final built = await updating(tester, stage);
      expect(built.whereType<NfPageHeader>(), isNotEmpty);
      expect(built.whereType<HubRowView>(), isEmpty);
      expect(built.whereType<ExtensionHubPage>(), isEmpty);
    });

    testWidgets('of an update builds its own row alone on the page of all that '
        'is installed', (tester) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage, page: installedPage());
      unawaited(hubControllerOf(tester, page: RepositoryPage).check());
      await _settle(tester);
      final built = await updating(tester, stage);
      expect(
        [for (final row in built.whereType<HubRowView>()) row.rowKey],
        [extensionToken('nimbus-live')],
      );
      expect(built.whereType<RepositoryPage>(), isEmpty);
      expect(_says(tester, 'nimbus-live'), contains('8'));
    });

    testWidgets('of the clock that changes no word builds nothing', (
      tester,
    ) async {
      await pumpHub(tester, HubStage(shelf: showcase()));
      final built = await builtBy(
        tester,
        () => tester.pump(const Duration(minutes: 1)),
      );
      expect(built.whereType<HubRowView>(), isEmpty);
      expect(built.whereType<NfPageHeader>(), isEmpty);
    });
  });

  group('a list of 1,200', () {
    for (final (name, shelf, page) in [
      ('repositories', _repositories(1200), null),
      ('installed', _many(1200), installedPage()),
    ]) {
      testWidgets('$name is built a screen at a time, and goes on as it is '
          'scrolled', (tester) async {
        await pumpHub(tester, HubStage(shelf: shelf), page: page);
        final first = find.byType(HubRowView).evaluate().length;
        expect(first, inInclusiveRange(5, 16));
        final scroll = _scroll(
          tester,
          page: page == null ? ExtensionHubPage : RepositoryPage,
        );
        scroll.jumpTo(scroll.maxScrollExtent / 2);
        await tester.pump();
        expect(find.byType(HubRowView).evaluate().length, lessThan(20));
      });
    }
  });

  group('nothing moves by itself', () {
    for (final (what, page, before, after) in [
      (
        'repositories',
        null,
        _repositories(40),
        _repositories(40, also: ['a-first', 'a-second']),
      ),
      (
        'installed ones',
        installedPage(),
        _many(30),
        // Two that came from elsewhere, before the others in the order.
        shelfOf(
          installed: [
            installedOf('0-first', from: 'one'),
            installedOf('0-second', from: 'one'),
            ..._many(30).installed,
          ],
          repositories: _many(30).repositories,
        ),
      ),
    ]) {
      testWidgets('$what that come above what a person looks at leave it where '
          'it is', (tester) async {
        final stage = HubStage(shelf: before);
        await pumpHub(tester, stage, page: page);
        _scroll(
          tester,
          page: page == null ? ExtensionHubPage : RepositoryPage,
        ).jumpTo(900);
        await tester.pump();
        final looked = find.byType(HubRowView).at(3);
        final id = tester.widget<HubRowView>(looked).stopId;
        final at = tester.getTopLeft(hubStop(id));
        stage.shelve(after);
        await _settle(tester);
        expect(tester.getTopLeft(hubStop(id)).dy, closeTo(at.dy, 0.5));
      });
    }

    // The default is to keep the first row in sight, and what comes in under
    // that one would push the others down.
    for (final (how, rest)
        in <(String, Future<void> Function(WidgetTester tester, String stop))>[
          (
            'the mouse only rests',
            (tester, stop) async {
              final mouse = await tester.createGesture(
                kind: PointerDeviceKind.mouse,
              );
              addTearDown(mouse.removePointer);
              await mouse.addPointer(location: Offset.zero);
              await mouse.moveTo(tester.getCenter(hubStop(stop)));
              await tester.pump();
              expect(focusedStopId(), isNull);
            },
          ),
          (
            'a finger rests',
            (tester, stop) async {
              final finger = await tester.startGesture(
                tester.getCenter(hubStop(stop)),
              );
              addTearDown(finger.cancel);
              await tester.pump();
            },
          ),
          ('the focus is', (tester, stop) => focusOn(tester, stop)),
        ]) {
      testWidgets('a repository that comes in above the row on which $how '
          'leaves that row where it is', (tester) async {
        final stage = HubStage(shelf: _repositories(40));
        await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
        _scroll(tester).jumpTo(600);
        await tester.pump();
        // The fourth that is whole in sight.
        final top = tester.getRect(find.byType(ExtensionHubPage)).top;
        final at = [
          for (var i = 0; i < 40; i++)
            if (hubStop(_repository(_nameOf(i))).evaluate().isNotEmpty)
              if (tester.getRect(hubStop(_repository(_nameOf(i)))).top > top) i,
        ][3];
        final row = _repository(_nameOf(at));
        await rest(tester, row);
        final before = tester.getRect(hubStop(row));
        final over = tester.getRect(hubStop(_repository(_nameOf(at - 1))));

        final comes = '${_nameOf(at - 1)}-new';
        stage.shelve(_repositories(40, also: [comes]));
        await _settle(tester);
        expect(tester.getRect(hubStop(row)), before);
        // It stands between the two, and the one over it made room.
        expect(tester.getRect(hubStop(_repository(comes))), over);
        expect(
          tester.getRect(hubStop(_repository(_nameOf(at - 1)))).top,
          lessThan(over.top),
        );
      });
    }

    testWidgets('a search stays where the person scrolled it to, though they '
        'typed on and found the same', (tester) async {
      final stage = HubStage(shelf: _many(1, fresh: 40));
      final work = Completer<void>();
      stage.catalog.onInstall = (_, _) => work.future;
      await pumpHub(tester, stage);
      await _type(tester, 'n0');
      await _type(tester, 'n00');
      _scroll(tester).jumpTo(1200);
      await tester.pump();
      // One in the middle of the screen: what grows over the first whole row
      // moves the page, so that the person's rows stay.
      final row = tester
          .widgetList<HubRowView>(find.byType(HubRowView))
          .firstWhere((row) => tester.getTopLeft(hubStop(row.stopId)).dy > 300);
      final id = row.stopId;
      final at = tester.getTopLeft(hubStop(id));
      await tester.tap(hubStop('$id.control'));
      await _settle(tester);
      final installed = stage.catalog.installs.single.plugin;
      stage.plugins.put(installed.id, version: '1', from: 'one');
      work.complete();
      await _settle(tester);
      expect(rowSays(tester, row.rowKey), contains('Installed'));
      expect(_scroll(tester).pixels, 1200);
      expect(tester.getTopLeft(hubStop(id)), at);
    });

    for (final (how, touch) in <(String, Future<void> Function(WidgetTester))>[
      (
        'a finger',
        // It only goes down: what a tap opens would tell by itself.
        (tester) async {
          final finger = await tester.startGesture(tester.getCenter(_all));
          await finger.cancel();
        },
      ),
      (
        'an arrow key',
        (tester) async {
          await focusOn(tester, installedRow);
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        },
      ),
      (
        'a wheel',
        (tester) => tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(_all),
            scrollDelta: const Offset(0, 0.5),
          ),
        ),
      ),
    ]) {
      testWidgets('after a check what has gone leaves the page, and not once '
          '$how was at the page', (tester) async {
        ShelfView view({bool hasTwo = true}) => shelfOf(
          installed: [installedOf('alpha', from: 'one')],
          repositories: [
            for (final name in ['one', if (hasTwo) 'two'])
              repositoryOf(
                name,
                checkedAt: ago(_today),
                items: [itemOf(name == 'one' ? 'alpha' : 'zulu')],
              ),
          ],
        );
        Future<void> check({required bool touched}) async {
          final stage = HubStage(shelf: view());
          await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
          unawaited(hubControllerOf(tester).check());
          await _settle(tester);
          stage.pass.end();
          await tester.pump();
          await tester.pump();
          if (touched) await touch(tester);
          stage.shelve(view(hasTwo: false));
          await _settle(tester);
        }

        await check(touched: false);
        expect(hubStop(_repository('two')), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await check(touched: true);
        expect(rowSays(tester, tokenOf('two')), contains('Removed'));
      });
    }

    testWidgets('a check that begins and ends moves no row and keeps the '
        'focus on its button', (tester) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
      List<Rect> rows() => [
        tester.getRect(_all),
        tester.getRect(hubStop(_repository('nimbus'))),
      ];
      final at = rows();
      await focusOn(tester, _check);
      expectFocus(_check);
      await press(tester, 'O');
      await _settle(tester);
      expect(rows(), at);
      expectFocus(_check);
      stage.pass
        ..checked(3, 3)
        ..end(checked: 3);
      await _settle(tester);
      expect(rows(), at);
      expectFocus(_check);
      expect(_scroll(tester).pixels, 0);
    });

    testWidgets('Install turns into a spinner under the finger, and what it '
        'did stands in the same row', (tester) async {
      final stage = HubStage(shelf: _many(2, fresh: 2));
      final work = Completer<void>();
      stage.catalog.onInstall = (_, _) => work.future;
      stage.plugins.put('n0000', version: '1', from: 'one');
      await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
      await _type(tester, 'n0');
      final stop = _listed('n0000'), key = listedKey('one', 'n0000');
      final row = tester.getRect(hubStop(stop));
      await focusOn(tester, '$stop.control');
      await press(tester, 'O');
      await _settle(tester);
      expect(tester.getRect(hubStop(stop)), row);
      expectFocus('$stop.control');
      expect(rowSays(tester, key), contains('Installing'));

      work.complete();
      await _settle(tester);
      expect(tester.getRect(hubStop(stop)), row);
      expect(rowSays(tester, key), contains('Installed'));
      // The control is gone: its row has the focus now.
      expectFocus(stop);
    });

    // With [installed] of the three it lists.
    ShelfView some(List<String> installed) => shelfOf(
      installed: [for (final id in installed) installedOf(id, from: 'one')],
      repositories: [
        repositoryOf(
          'one',
          checkedAt: ago(_today),
          items: [itemOf('a'), itemOf('b'), itemOf('n', isNew: true)],
        ),
      ],
    );

    testWidgets(
      '"All installed" counts what is installed, and makes room for a '
      'line that says that nothing is',
      (tester) async {
        final stage = HubStage(shelf: some(['a', 'b']));
        await pumpHub(tester, stage, size: const Size(360, 800));
        Future<void> now(List<String> installed, String? line) async {
          stage.shelve(some(installed));
          await _settle(tester);
          expect(
            rowSays(tester, 'installed'),
            line == null ? isEmpty : 'All installed | $line',
          );
          expect(
            find.textContaining('Nothing installed yet'),
            line == null ? findsOneWidget : findsNothing,
          );
        }

        await now(['a', 'b'], '2 providers');
        await now(['a'], '1 provider');
        await now(['a', 'n'], '2 providers');
        await now([], null);
        await now(['b'], '1 provider');
      },
    );

    testWidgets('on the page of all that is installed a row stands, whatever '
        'becomes of it, until the person comes back', (tester) async {
      final stage = HubStage(shelf: some(['a', 'b']));
      await pumpHub(
        tester,
        stage,
        size: const Size(360, 800),
        page: const HubPanes(HubSystem.skystream, page: 'installed'),
      );
      await _settle(tester);
      final at = {
        for (final id in ['a', 'b']) id: tester.getRect(_row(id)),
      };
      Future<void> now(List<String> installed, List<String> gone) async {
        stage.shelve(some(installed));
        await _settle(tester);
        for (final id in ['a', 'b']) {
          expect(tester.getRect(_row(id)), at[id], reason: '$id of $installed');
          expect(
            _says(tester, id),
            gone.contains(id)
                ? contains('Removed')
                : isNot(contains('Removed')),
          );
        }
      }

      await now(['a'], ['b']);
      await now(['a', 'n'], ['b']);
      expect(_row('n'), findsOneWidget);
      await now([], ['a', 'b']);
      expect(find.byType(RepositoryPage), findsOneWidget);
      await now(['a'], ['b']);

      final panes = tester.state<HubPanesState>(find.byType(HubPanes));
      panes.show(null);
      await _settle(tester);
      panes.show('installed');
      await _settle(tester);
      expect(_row('a'), findsOneWidget);
      expect(_row('b'), findsNothing);
    });

    testWidgets('a row at a site\'s check is as high from Verify through the '
        'spinner and back, at 360 dp', (tester) async {
      final view = _many(2);
      final stage = HubStage(
        shelf: ShelfView(
          installed: [
            installedOf(
              'a0000',
              from: 'one',
              failure: failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.needsPerson,
                host: 'one.test',
              ),
            ),
            view.installed[1],
          ],
          repositories: view.repositories,
        ),
      )..siteCheck('one.test', HostCheckState.needsPerson, met: {'a0000'});
      final clears = Completer<bool>();
      stage.checks.verifyAnswer = (_) => clears.future;
      await pumpHub(
        tester,
        stage,
        size: const Size(360, 800),
        page: installedPage(),
      );
      final height = tester.getSize(_row('a0000')).height;
      expect(_says(tester, 'a0000'), contains('one.test'));

      await tester.tap(_control('a0000'));
      stage.siteCheck('one.test', HostCheckState.opening, met: {'a0000'});
      await _settle(tester);
      expect(stage.checks.verifyCalls, ['one.test']);
      expect(tester.getSize(_row('a0000')).height, height);

      stage.siteCheck('one.test', HostCheckState.needsPerson, met: {'a0000'});
      clears.complete(false);
      await _settle(tester);
      expect(tester.getSize(_row('a0000')).height, height);
      expect(_control('a0000'), findsOneWidget);
    });

    testWidgets("a site's check is wanted only while the hub is there to come "
        'back to', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            repositoryOf(
              'one',
              checkedAt: DateTime.now().subtract(const Duration(hours: 1)),
              fault: faultOf(CatalogFaultCode.needsPerson, host: 'one.test'),
            ),
          ],
        ),
      )..siteCheck('one.test', HostCheckState.needsPerson);
      final clears = Completer<bool>();
      stage.checks.verifyAnswer = (_) => clears.future;
      await pumpHub(tester, stage);
      final hub = hubControllerOf(tester);
      final rows = ProviderScope.containerOf(
        tester.element(find.byType(ExtensionHubPage)),
      ).read(hubControllerProvider(HubSystem.skystream)).rows;
      unawaited(hub.press(rows.repository('one')));
      await tester.pump();
      final isWanted = stage.checks.verifyWanted['one.test']!;
      expect(isWanted(), isTrue);

      final navigator = Navigator.of(
        tester.element(find.byType(ExtensionHubPage)),
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await _settle(tester);
      expect(isWanted(), isFalse, reason: 'a page covers the hub');
      navigator.pop();
      await _settle(tester);
      expect(isWanted(), isTrue, reason: 'and it went before the check came');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(isWanted(), isFalse, reason: 'the person left the hub');
      clears.complete(false);
      await tester.pump();
    });

    testWidgets('when the row with the focus goes, the next takes it, else the '
        'one before, else the search', (tester) async {
      ShelfView view(List<String> repositories) => shelfOf(
        installed: [installedOf('a')],
        repositories: [for (final name in repositories) repositoryOf(name)],
      );
      final stage = HubStage(shelf: view(['one', 'two']));
      await pumpHub(
        tester,
        stage,
        preset: FormFactorPreset.desktop,
        // Nothing is checked by itself then.
        decision: hubSafeStart,
      );
      Future<void> shelve(ShelfView shelf) async {
        stage.shelve(shelf);
        await _settle(tester);
        // What went stays for the visit, and the next one is without it.
        hubControllerOf(tester).endVisit();
        await _settle(tester);
      }

      // An arrow says that a page follows: of all that is installed, and of each.
      final arrows = find.byIcon(NfIcons.chevronForward);
      expect(arrows, findsNWidgets(3));
      await focusOn(tester, rowStop(tokenOf('one')));
      stage.shelve(view(['two']));
      await _settle(tester);
      expectFocus(rowStop(tokenOf('one')));
      expect(rowSays(tester, tokenOf('one')), contains('Removed'));
      expect(arrows, findsNWidgets(2));

      await shelve(view(['two']));
      expectFocus(rowStop(tokenOf('two')));
      await shelve(view([]));
      expectFocus(installedRow);
      await shelve(shelfOf(repositories: [repositoryOf('two')]));
      expectFocus(rowStop(tokenOf('two')));
    });

    testWidgets('a focus that shows on nothing here is given to nobody', (
      tester,
    ) async {
      final stage = HubStage(shelf: _many(2));
      await pumpHub(tester, stage);
      stage.shelve(shelfOf(installed: [installedOf('a0001', from: 'one')]));
      await _settle(tester);
      expect(focusedStopId(), isNull);
    });
  });

  group('the search', () {
    testWidgets('finds in what is installed and what is not, and Clear brings '
        'the hub back', (tester) async {
      await pumpHub(tester, HubStage(shelf: showcase()));
      expect(findSays(tester), 'Search 7 providers');
      await _type(tester, 'harbour');
      expect(_all, findsNothing);
      expect(hubStop(_found('nimbus-movies')), findsNothing);
      for (final stop in [
        _found('harbour-anime'),
        _repository('harbour'),
        _listed('harbour-classics', from: 'harbour'),
      ]) {
        expect(hubStop(stop), findsOneWidget, reason: stop);
      }

      await tester.tap(find.byIcon(NfIcons.close).first);
      await _settle(tester);
      expect(_typed(tester), isEmpty);
      expect(_all, findsOneWidget);
      expect(hubStop(_found('harbour-anime')), findsNothing);
    });

    testWidgets('that finds nothing says it, with a way back', (tester) async {
      await pumpHub(tester, HubStage(shelf: showcase()));
      await _type(tester, 'zeta');
      expect(find.byKey(const ValueKey('$hubGroup.no-match')), findsOneWidget);
      expect(find.byType(HubRowView), findsNothing);
      await tester.tap(hubStop('$hubGroup.clear'));
      await _settle(tester);
      expect(_typed(tester), isEmpty);
      expect(_all, findsOneWidget);
    });

    testWidgets('stays at the top as the list goes under it', (tester) async {
      await pumpHub(tester, HubStage(shelf: _repositories(40)));
      await _type(tester, 'x');
      final top = tester.getTopLeft(find.byType(ExtensionHubPage)).dy;
      _scroll(tester).jumpTo(700);
      await tester.pump();
      final field = tester.getRect(hubStop(_search));
      expect(field.top, closeTo(top, 1));
      // What stands in the header stays as well.
      expect(hubStop(_add).hitTestable(), findsOneWidget);
    });

    testWidgets(
      '/ and Ctrl+F go to it from anywhere, and / in it is a letter',
      (tester) async {
        await pumpHub(
          tester,
          HubStage(shelf: showcase()),
          preset: FormFactorPreset.desktop,
        );
        expect(hubStop(_search), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
        await _settle(tester);
        expectFocus(_search);
        expect(_typed(tester), isEmpty);

        await _type(tester, 'harbour');
        final used = await tester.sendKeyEvent(
          LogicalKeyboardKey.slash,
          character: '/',
        );
        expect(used, isFalse, reason: 'the field has it');

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await _settle(tester);
        expect(focusedStopId(), isNot(_search));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expectFocus(_search);
        final selection = tester
            .widget<EditableText>(find.byType(EditableText))
            .controller
            .selection;
        expect(selection, const TextSelection(baseOffset: 0, extentOffset: 7));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets('/ leaves the focus in the sheet that is open over the page', (
      tester,
    ) async {
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        preset: FormFactorPreset.desktop,
      );
      await _type(tester, 'harbour');
      await tester.tap(hubStop(_found('harbour-anime')));
      await _settle(tester);
      expect(hubStop(_detailClose), findsOneWidget);
      final focus = FocusManager.instance.primaryFocus;
      final used = await tester.sendKeyEvent(
        LogicalKeyboardKey.slash,
        character: '/',
      );
      await _settle(tester);
      expect(used, isFalse);
      expect(FocusManager.instance.primaryFocus, same(focus));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pump();
      expectFocus(_search);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('by touch, what was opened from a row gives it no keyboard as '
        'it closes', (tester) async {
      await pumpHub(tester, HubStage(shelf: showcase()));
      await tester.tap(hubStop(_find));
      await _settle(tester);
      await _type(tester, 'harbour');
      expect(tester.testTextInput.isVisible, isTrue);
      // Android closes the keyboard, and the field keeps its focus.
      tester.testTextInput.hide();
      await _settle(tester);
      expectFocus(_search);

      await tester.tap(hubStop(_found('harbour-anime')));
      await _settle(tester);
      expect(hubStop(_detailClose), findsOneWidget);
      await tester.tap(hubStop(_detailClose));
      await _settle(tester);
      expect(hubStop(_detailClose), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(focusedStopId(), isNot(_search));
    });

    testWidgets('Esc empties it, then leaves it for the first row', (
      tester,
    ) async {
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await _settle(tester);
      await _type(tester, 'harbour');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(_typed(tester), isEmpty);
      expectFocus(_search);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expectFocus(installedRow);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });

    testWidgets('a Back empties it before it leaves the page', (tester) async {
      await pumpHub(tester, HubStage(shelf: showcase()));
      await _type(tester, 'harbour');
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(find.byType(EditableText), findsNothing);
      expect(_all, findsOneWidget);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });

    testWidgets("a remote's Back empties it, and the next one goes to the "
        'section', (tester) async {
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      // As the TV's own entry hands it over: the field takes no key there.
      final field = tester.widget<NfTextField>(find.byType(NfTextField));
      field.controller.text = 'harbour';
      field.onChanged!('harbour');
      await _settle(tester);
      expect(_all, findsNothing);
      await focusOn(tester, _found('harbour-anime'));
      await press(tester, 'B');
      await _settle(tester);
      expect(_typed(tester), isEmpty);
      expect(focusedStopId(), startsWith(hubGroup));
      await press(tester, 'B');
      await _settle(tester);
      expectFocus('settings-list.skystream');
    });
  });

  group('shown and chosen', () {
    testWidgets('only shown, it asks nobody; chosen, it checks once', (
      tester,
    ) async {
      final stage = HubStage(shelf: _many(3, age: const Duration(days: 3)));
      await pumpHub(tester, stage, bare: true, chosen: false);
      await tester.pump(const Duration(seconds: 10));
      expect(stage.passes, isEmpty);

      tester.state<HubFrameState>(find.byType(HubFrame)).choose();
      await _settle(tester);
      expect(stage.passes, hasLength(1));
      stage.pass.end();
      await _settle(tester);
      expect(stage.passes, hasLength(1));
    });

    testWidgets('a page of its own is chosen as it comes', (tester) async {
      final stage = HubStage(shelf: _many(3, age: const Duration(days: 3)));
      await pumpHub(tester, stage);
      await _settle(tester);
      expect(stage.passes, hasLength(1));
      stage.pass.end();
      await _settle(tester);
    });
  });

  group('a person', () {
    testWidgets('pulls the page down to check, with a finger', (tester) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage);
      await tester.fling(_all, const Offset(0, 400), 1200);
      await _settle(tester);
      expect(stage.passes, hasLength(1));
      stage.pass.end();
      await _settle(tester);
    });

    testWidgets('is brought to Settings\' network page where the network is '
        'what is wrong', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            repositoryOf(
              'one',
              checkedAt: ago(_today),
              items: [itemOf('a')],
              fault: faultOf(
                CatalogFaultCode.noConnection,
                host: githubFileServer,
              ),
            ),
            // One that answered: else the page checks again by itself.
            repositoryOf('two', checkedAt: ago(_today)),
          ],
        ),
      );
      final navigator = await pumpHub(tester, stage);
      expect(find.text('Network'), findsOneWidget);
      await tester.tap(hubStop('${rowStop(tokenOf('one'))}.control'));
      await _settle(tester);
      expect(navigator.opened, [SettingsPage.network]);
      expect(stage.passes, isEmpty);
    });

    for (final (isOn, more) in [
      (false, ' If GitHub is blocked where you are, turn on GitHub proxy.'),
      (true, ''),
    ]) {
      testWidgets('hears from the Add form why GitHub was not reached, with '
          'the proxy ${isOn ? 'on' : 'off'}', (tester) async {
        final stage = HubStage(shelf: _many(1));
        stage.catalog.onAdd = (_, _) async => throw const CatalogUnreachable(
          system: ExtensionSystem.skystream,
          subject: 'skystream:$githubFileServer',
          code: CatalogFaultCode.noConnection,
          host: githubFileServer,
        );
        await pumpHub(
          tester,
          stage,
          prefs: {PrefKeys.githubProxyEnabled.name: isOn},
        );
        await tester.tap(hubStop(_add));
        await _settle(tester);
        await tester.enterText(
          find.byType(EditableText).last,
          'https://r.test/repo.json',
        );
        await tester.pump();
        await tester.tap(hubStop('form.add'));
        await _settle(tester);
        expect(
          find.text(
            "Couldn't connect to $githubFileServer. Check your connection, or "
            'try later.$more',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('switches an extension off and on, and uninstalls it, from its '
        'menu', (tester) async {
      final view = _many(2);
      final stage = HubStage(shelf: view);
      await pumpHub(tester, stage, page: installedPage());
      await tester.longPress(_row('a0000'));
      await _settle(tester);
      await tester.tap(find.text('Switch off'));
      await _settle(tester);
      expect(stage.catalog.switched, [(plugin: idOf('a0000'), enabled: false)]);
      stage.shelve(
        ShelfView(
          installed: [
            installedOf('a0000', from: 'one', enabled: false),
            view.installed[1],
          ],
          repositories: view.repositories,
        ),
      );
      await _settle(tester);
      expect(_says(tester, 'a0000'), contains('Off'));
      await tester.longPress(_row('a0000'));
      await _settle(tester);
      expect(find.text('Switch on'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await _settle(tester);
      await tester.tap(hubStop('confirm.ok'));
      await _settle(tester);
      expect(stage.catalog.uninstalled, [idOf('a0000')]);
    });

    testWidgets('has in its menu the name as it is read, also on a page that '
        'goes from right to left', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          installed: [installedOf('a0000', name: 'Nimbus+', from: 'one')],
          repositories: [
            repositoryOf('one', items: [itemOf('a0000', name: 'Nimbus+')]),
          ],
        ),
      );
      await pumpHub(
        tester,
        stage,
        locale: const Locale('ar'),
        page: installedPage(),
      );
      // The row's own, with its version behind it, and the menu's.
      final name = find.textContaining('\u2068Nimbus+\u2069');
      expect(name, findsOneWidget);
      await tester.longPress(_row('a0000'));
      await _settle(tester);
      expect(name, findsNWidgets(2));
      expect(find.text('Nimbus+'), findsNothing);
    });

    testWidgets('sets an extension up by its gear, which says that it was '
        'saved, on each device', (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final stage = HubStage(shelf: _many(2));
        stage.settings.know(has: {'a0000'}, none: {'a0001'});
        final form = FormStage(wholeForm(fields: [toggleField]));
        await pumpHub(
          tester,
          stage,
          preset: preset,
          page: installedPage(),
          more: form.overrides,
        );
        final gear = '${_stop('a0000')}.control';
        expect(hubStop(gear), findsOneWidget, reason: preset.name);
        expect(_control('a0001'), findsNothing);
        await focusOn(tester, gear, page: RepositoryPage);
        await press(tester, 'O');
        await _settle(tester);
        expectFocus(fieldStop(0));
        expect(find.textContaining('Settings · version'), findsOneWidget);
        await press(tester, 'O');
        await _settle(tester);
        await press(tester, 'D');
        await _settle(tester);
        if (focusedStopId() != saveStop) await press(tester, 'R');
        await _settle(tester);
        expectFocus(saveStop);
        await press(tester, 'O');
        await _settle(tester);
        expect(form.saves.single.values, {'hd': 'true'});
        expect(
          _says(tester, 'a0000'),
          contains('Settings saved'),
          reason: preset.name,
        );
        expectFocus(gear);
      }
    });

    testWidgets(
      "reaches a row's gear with a remote, and its detail's Settings, "
      'and comes back to the row',
      (tester) async {
        final stage = HubStage(shelf: _many(2));
        stage.settings.know(has: {'a0000'}, none: {'a0001'});
        final form = FormStage(wholeForm(fields: [toggleField]));
        await pumpHub(
          tester,
          stage,
          preset: FormFactorPreset.tv,
          page: installedPage(),
          more: form.overrides,
        );
        await focusOn(tester, _stop('a0000'), page: RepositoryPage);
        await press(tester, 'R');
        expectFocus('${_stop('a0000')}.control');
        await press(tester, 'L');
        expectFocus(_stop('a0000'));
        await press(tester, 'O');
        await _settle(tester);
        const settings = 'settings-skystream-detail.settings';
        expectFocus(settings);
        await press(tester, 'O');
        await _settle(tester);
        expectFocus(fieldStop(0));
        await press(tester, 'B');
        await _settle(tester);
        expectFocus(settings);
        await press(tester, 'B');
        await _settle(tester);
        expectFocus(_stop('a0000'));

        // One that has none offers none.
        await focusOn(tester, _stop('a0001'), page: RepositoryPage);
        await press(tester, 'O');
        await _settle(tester);
        expect(hubStop('settings-skystream-detail.enabled'), findsOneWidget);
        expect(hubStop(settings), findsNothing);
      },
    );

    testWidgets("is asked for by a row's menu while nobody knows of them", (
      tester,
    ) async {
      final stage = HubStage(shelf: _many(1));
      final form = FormStage(firstPart());
      await pumpHub(tester, stage, page: installedPage(), more: form.overrides);
      expect(_control('a0000'), findsNothing);
      await tester.longPress(_row('a0000'));
      await _settle(tester);
      expect(form.asked, 0, reason: 'a menu runs no script');
      await tester.tap(hubStop('menu.0'));
      await _settle(tester);
      expect(form.asked, 1);
      form.says(wholeForm());
      await _settle(tester);
      expect(find.text('There is nothing to set here.'), findsOneWidget);
      await tester.tap(hubStop(closeStop));
      await _settle(tester);
      expect(stage.settings.looked, 1);
    });

    testWidgets(
      "is asked before another repository's copy takes the place, and "
      'told that the settings stay for it',
      (tester) async {
        final stage = HubStage(
          shelf: shelfOf(
            installed: [installedOf('ember', name: 'Ember', from: 'one')],
            repositories: [
              repositoryOf('one', items: [itemOf('ember', name: 'Ember')]),
              repositoryOf(
                'two',
                title: 'Second Shelf',
                items: [itemOf('ember', name: 'Ember', version: '4')],
              ),
            ],
          ),
        );
        // What the store says of an ordinary copy.
        stage.catalog.homes[idOf('ember')] = addressOf('one');
        await pumpHub(tester, stage);
        await _type(tester, 'ember');
        final control = hubStop(
          '${rowStop(listedKey('two', 'ember'))}.control',
        );
        await tester.ensureVisible(control);
        await _settle(tester);
        await tester.tap(control);
        await tester.tap(control, warnIfMissed: false);
        await _settle(tester);
        expect(
          find.text('Install Ember from this repository?'),
          findsOneWidget,
        );
        expect(
          find.text(
            // Its name is its own choice, its place isn't.
            'The copy you have came from one (one.test). This installs version '
            '4 from Second Shelf (two.test) in its place, and from then on its '
            'updates come from Second Shelf (two.test) only.\n\n'
            'What you set in it, passwords too, stays with the copy you have '
            'now, and comes back if you go back. The new copy starts from '
            'scratch. '
            'Install it only if you trust Second Shelf (two.test).',
          ),
          findsOneWidget,
        );
        await tester.tap(hubStop('confirm.cancel'));
        await _settle(tester);
        expect(stage.catalog.installs, isEmpty);

        await tester.tap(control);
        await _settle(tester);
        await tester.tap(hubStop('confirm.ok'));
        await _settle(tester);
        expect(stage.catalog.installs.single.repositoryUrl, addressOf('two'));
      },
    );

    testWidgets('gets no menu from a row at work', (tester) async {
      final stage = HubStage(shelf: _many(2, fresh: 1));
      final work = Completer<void>();
      stage.catalog.onInstall = (_, _) => work.future;
      await pumpHub(tester, stage);
      await _type(tester, 'n0');
      final row = _listed('n0000');
      await tester.tap(hubStop('$row.control'));
      await _settle(tester);
      await tester.longPress(hubStop(row), warnIfMissed: false);
      await _settle(tester);
      expect(hubStop('menu.0'), findsNothing);
      work.complete();
      await _settle(tester);
    });

    testWidgets('walks the whole page with a remote, down and up, and gets the '
        'focus back from a menu', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          installed: [installedOf('a', from: 'two')],
          repositories: [
            for (final name in ['one', 'two', 'three'])
              repositoryOf(name, checkedAt: ago(_today), items: [itemOf('a')]),
          ],
        ),
      );
      await pumpHub(tester, stage, preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      // The one in use, then the others by name.
      final rows = [
        installedRow,
        for (final name in ['two', 'one', 'three']) _repository(name),
      ];
      final last = rows.last;
      Future<void> goes(String key, String to) async {
        await press(tester, key);
        await _settle(tester);
        expectFocus(to);
      }

      // The page had no row yet as the focus came to it: it went on to the first
      // one as they came.
      expectFocus(rows.first);
      for (final stop in rows.skip(1)) {
        await goes('D', stop);
      }
      await press(tester, 'M');
      await _settle(tester);
      expect(focusedStopId(), isNot(last));
      await goes('B', last);
      await goes('D', last);
      for (final stop in rows.reversed.skip(1)) {
        await goes('U', stop);
      }
      // The band over the rows: the search, and beside it what can be done.
      await goes('U', _search);
      await goes('R', _check);
      await goes('R', _addFirst);
      await goes('D', rows.first);
    });

    testWidgets(
      'finds every way on in a row\'s menu, with the reason over it',
      (tester) async {
        final stage = HubStage();
        needsAttention(stage);
        await pumpHub(tester, stage, page: installedPage());
        await tester.longPress(_row('nimbus-movies'));
        await _settle(tester);
        for (final (at, says) in [
          'Retry',
          'Settings',
          'Switch off',
          'Remove',
        ].indexed) {
          expect(
            find.descendant(of: hubStop('menu.$at'), matching: find.text(says)),
            findsOneWidget,
          );
        }
        expect(
          find.text("It can't be loaded"),
          findsNWidgets(2),
          reason: 'the row says it, and the menu over its items',
        );
      },
    );
  });

  group('for a screen reader', () {
    testWidgets('a row is one button, and its control another that names it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpHub(tester, HubStage(shelf: showcase()));
      await _type(tester, 'kids');
      expect(find.bySemanticsLabel('Install Nimbus Kids'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Nimbus Kids')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a check says that it began and what came of it, and not each '
        'list', (tester) async {
      final handle = tester.ensureSemantics();
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage);
      List<String> told() => [
        for (final one in tester.takeAnnouncements()) one.message,
      ];
      told();
      _checkNow(tester);
      await _settle(tester);
      stage.pass.checked(1, 3);
      await _settle(tester);
      expect(told(), hasLength(1), reason: 'that it began');
      stage.pass.checked(2, 3);
      await _settle(tester);
      expect(told(), isEmpty);
      stage.pass.end(checked: 3);
      await _settle(tester);
      expect(told(), [statusSays(tester)]);
      handle.dispose();
    });

    for (final (name, scale, locale) in [
      ('at 100 % text', 1.0, null),
      ('at 200 % text', 2.0, null),
      ('from the right to the left', 1.0, const Locale('ar')),
      ('in Hindi', 1.0, const Locale('hi')),
      ('in Kannada at 200 % text', 2.0, const Locale('kn')),
    ]) {
      testWidgets('$name nothing is cut off, and every target is 48 dp', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        // The hub, what a search finds in it, and all that is installed: with
        // how many rows of each have something to press at their end.
        for (final (page, query, controls, bar) in [
          (null, '', 2, [_find, _add]),
          (null, 'i', 4, [_search, _find, _add]),
          (installedPage(), '', 1, <String>[]),
        ]) {
          final stage = HubStage();
          needsAttention(stage);
          await tester.pumpWidget(const SizedBox());
          await pumpHub(
            tester,
            stage,
            size: const Size(360, 800),
            textScale: scale,
            locale: locale,
            page: page,
          );
          if (query.isNotEmpty) await _type(tester, query);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          // Further down a target may be half under the search, which the
          // guideline takes for a small one: each is measured whole.
          final measured = <String>{};
          final scroll = _scroll(
            tester,
            page: page == null ? ExtensionHubPage : RepositoryPage,
          );
          while (true) {
            for (final MapEntry(:key, value: size) in _targets(
              tester,
            ).entries) {
              measured.add(key);
              expect(size.width, greaterThanOrEqualTo(48), reason: key);
              expect(size.height, greaterThanOrEqualTo(48), reason: key);
            }
            if (scroll.pixels >= scroll.maxScrollExtent) break;
            scroll.jumpTo(
              (scroll.pixels + 500).clamp(0, scroll.maxScrollExtent),
            );
            await tester.pump();
          }
          expect(measured, containsAll(bar));
          expect(
            measured.where((id) => id.endsWith('.control')),
            hasLength(controls),
            reason: '$measured',
          );
        }
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });

  group('the line over the list', () {
    for (final (name, size, scale, locale) in [
      ('on a phone', const Size(360, 800), 1.0, null),
      ('on a phone in Hindi', const Size(360, 800), 1.0, const Locale('hi')),
      ('on a phone at 200 % text', const Size(360, 800), 2.0, null),
      ('on a desktop', const Size(1440, 900), 1.0, null),
    ]) {
      testWidgets('is as high whatever it says, $name', (tester) async {
        final stage = HubStage();
        await pumpHub(
          tester,
          stage,
          preset: size.width > 600
              ? FormFactorPreset.desktop
              : FormFactorPreset.phonePortrait,
          size: size,
          textScale: scale,
          locale: locale,
        );
        double height() => tester.getSize(find.byType(NfPageHeader)).height;
        final empty = height();
        void expectSame(String when) =>
            expect(height(), empty, reason: '$when: ${statusSays(tester)}');

        stage.shelve(showcase());
        await _settle(tester);
        expectSame('at rest');
        _checkNow(tester);
        await _settle(tester);
        stage.pass.checked(1, 3);
        await _settle(tester);
        expectSame('checking');
        stage.pass
          ..checked(3, 3)
          ..updating('nimbus-live', '8');
        await _settle(tester);
        expectSame('updating');
        stage.pass.end(updated: ['nimbus-live'], fresh: 4, checked: 3);
        await _settle(tester);
        expectSame('with news');
        needsAttention(stage);
        await _settle(tester);
        expectSame('with failures');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'leaves no room where nothing was added: "Add repository" stands '
      'in line with the name',
      (tester) async {
        final stage = HubStage(shelf: shelfOf());
        await pumpHub(tester, stage, preset: FormFactorPreset.desktop);
        await endPasses(tester, stage);
        await _settle(tester);
        final header = tester.widget<NfPageHeader>(find.byType(NfPageHeader));
        expect(header.subtitle, isNull);
        final name = find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.text(header.title!),
        );
        expect(
          tester.getCenter(hubStop('$hubGroup.add-new')).dy,
          closeTo(tester.getCenter(name).dy, 2),
        );
      },
    );

    testWidgets('has the time on a line of its own where both don\'t fit on '
        'one, and no dot then', (tester) async {
      final stage = HubStage(shelf: showcase());
      List<String> said() => tester
          .widget<Text>(find.byKey(const ValueKey('$hubGroup.check.status')))
          .textSpan!
          .toPlainText()
          .replaceAll('\u{A0}', ' ')
          .split('\n');
      await pumpHub(tester, stage, size: const Size(360, 800));
      await endPasses(tester, stage);
      await _settle(tester);
      final [head, age] = said();
      expect('$head$age', isNot(contains('·')));

      tester.view.physicalSize =
          const Size(840, 800) * tester.view.devicePixelRatio;
      await _settle(tester);
      expect(said(), ['$head · $age']);
    });
  });

  group('nobody\'s address', () {
    testWidgets('is in a widget, a label, a log line or a stop', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final stage = HubStage();
      void expectNothing(String page) {
        final tree = tester.binding.rootElement!.toStringDeep();
        final spoken = tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!
            .toStringDeep();
        for (final (where, text) in [
          ('the widgets', tree),
          ('the semantics', spoken),
          ('the log', stage.log.join('\n')),
        ]) {
          expect(text, isNot(contains('k3y7q2m9x')), reason: '$page, $where');
          expect(text, isNot(contains('repo.json')), reason: '$page, $where');
        }
      }

      needsAttention(stage);
      await pumpHub(tester, stage);
      await _type(tester, 'harbour');
      expectNothing('the results');
      await _type(tester, '');
      _checkNow(tester);
      await _settle(tester);
      stage.pass.end(
        checked: 3,
        failures: [
          const CatalogUnreachable(
            system: ExtensionSystem.skystream,
            subject: 'meadow.test',
            code: CatalogFaultCode.noHost,
            host: 'meadow.test',
          ),
        ],
      );
      await _settle(tester);
      expectNothing('the hub');
      await tester.pumpWidget(const SizedBox());
      await pumpHub(tester, stage, page: installedPage());
      await _settle(tester);
      expect(_row('nimbus-movies'), findsOneWidget);
      expectNothing('all that is installed');
      handle.dispose();
    });
  });

  group('the pictures', () {
    const sizes = {
      'phone': (FormFactorPreset.phonePortrait, Size(360, 800)),
      'tablet': (FormFactorPreset.tabletPortrait, Size(800, 1280)),
      'desktop': (FormFactorPreset.desktop, Size(1440, 900)),
    };
    final states = <String, HubStage Function()>{
      'full': () => HubStage(shelf: showcase()),
      'attention': () {
        final stage = HubStage();
        needsAttention(stage);
        return stage;
      },
      'first-run': () => HubStage(shelf: shelfOf()),
      'still': () => HubStage(
        shelf: ShelfView(installed: showcase().installed, repositories: null),
      ),
    };
    for (final MapEntry(key: where, value: (preset, size)) in sizes.entries) {
      for (final MapEntry(key: what, value: stageOf) in states.entries) {
        testWidgets('$what on a $where', (tester) async {
          final stage = stageOf();
          await pumpHub(tester, stage, preset: preset, size: size);
          await endPasses(tester, stage);
          expect(tester.takeException(), isNull);
          await takePicture(tester, '$where-$what');
        });
      }
    }

    for (final locale in ['hi', 'kn']) {
      testWidgets('on a phone in $locale', (tester) async {
        final stage = HubStage();
        needsAttention(stage);
        await pumpHub(
          tester,
          stage,
          size: const Size(360, 800),
          locale: Locale(locale),
        );
        await endPasses(tester, stage);
        expect(tester.takeException(), isNull);
        await takePicture(tester, 'phone-attention-$locale');
      });
    }

    testWidgets('of a check, a search and no match on a phone', (tester) async {
      final stage = HubStage(shelf: showcase());
      const size = Size(360, 800);
      await pumpHub(tester, stage, size: size);
      _checkNow(tester);
      await _settle(tester);
      stage.pass
        ..checked(3, 3)
        ..updating('nimbus-live', '8');
      await _settle(tester);
      await takePicture(tester, 'phone-updating');
      stage.pass
        ..updated('nimbus-live', '8')
        ..end(updated: ['nimbus-live'], checked: 3);
      await _settle(tester);
      await takePicture(tester, 'phone-updated');
      await _type(tester, 'harbour');
      await takePicture(tester, 'phone-search');
      await _type(tester, 'zeta');
      await takePicture(tester, 'phone-no-match');
    });
  });

  group('a repository that was added', () {
    // The hub, with the form's add answered by [answer], and "Add" pressed.
    Future<void> add(
      WidgetTester tester,
      HubStage stage,
      Future<CatalogRepositoryView> Function(String address) answer, {
      String address = 'https://new.test/k3y/repo.json',
    }) async {
      stage.catalog.onAdd = (address, _) => answer(address);
      final inHeader = hubStop(_add);
      await tester.tap(
        inHeader.evaluate().isEmpty ? hubStop(_addFirst) : inHeader,
      );
      await _settle(tester);
      await tester.enterText(find.byType(EditableText).last, address);
      await tester.pump();
      await tester.tap(hubStop('form.add'));
      await _settle(tester);
    }

    ShelfView withNew(int count) {
      final before = _many(count);
      return ShelfView(
        installed: before.installed,
        repositories: [
          ...before.repositories!,
          repositoryOf('new', title: 'Orbit', items: [itemOf('x')]),
          // They stand under it.
          for (var i = 0; i < 12; i++) repositoryOf('other$i'),
        ],
      );
    }

    // [count] repositories, those that the collection [brought] among them, and
    // the collection at their end.
    ShelfView withCollection(int count, {List<String> brought = const []}) =>
        shelfOf(
          repositories: [
            collectionOf('new'),
            ..._repositories(count, also: brought).repositories!,
          ],
        );

    // What an add of that collection answers.
    CatalogRepositoryView faraway({
      List<String> brought = const [],
      List<({String host, CatalogFault fault})> skipped = const [],
    }) => CatalogRepositoryView(
      url: addressOf('new'),
      kind: 'collection',
      name: 'Faraway',
      position: 1,
      enabled: true,
      brought: [for (final name in brought) addressOf(name)],
      skipped: skipped,
    );

    List<String> opened(WidgetTester tester) =>
        tester.state<HubFrameState>(find.byType(HubFrame)).opened;

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      testWidgets('is said once, and its page opens when the shelf has it · '
          '${preset.name}', (tester) async {
        final stage = HubStage(shelf: _many(40));
        await pumpHub(tester, stage, preset: preset, bare: true);
        await add(
          tester,
          stage,
          (address) async => CatalogRepositoryView(
            url: addressOf('new'),
            kind: 'repository',
            name: 'Orbit',
            position: 1,
            enabled: true,
            packages: [
              for (final id in ['x', 'y', 'z'])
                CatalogPackageView(
                  id: idOf(id),
                  name: id,
                  version: '1',
                  enabled: true,
                  isNew: false,
                  updateAvailable: false,
                ),
            ],
          ),
        );
        expect(find.byType(NfForm), findsNothing);
        expect(find.text('Added Orbit · 3 providers'), findsOneWidget);
        expect(opened(tester), isEmpty);

        // The shelf reads it a moment later.
        stage.shelve(withNew(40));
        await _settle(tester);
        expect(opened(tester), [tokenOf('new')]);
        // Once: what the shelf reads from then on opens nothing.
        stage.shelve(withNew(41));
        await _settle(tester);
        expect(opened(tester), hasLength(1));
        expect(tester.takeException(), isNull);
      });

      for (final (what, brought, lands) in [
        // The first of them in the list, not in the collection.
        (
          'brings repositories: the first of them comes into sight',
          ['r030-new', 'r020-new', 'r020-other'],
          'r020-new',
        ),
        ('brings none: its own row comes into sight', const <String>[], 'new'),
      ]) {
        testWidgets(
          'that is a collection has no page, and $what with the focus '
          '· ${preset.name}',
          (tester) async {
            final stage = HubStage(shelf: _repositories(40));
            await pumpHub(tester, stage, preset: preset, bare: true);
            await add(tester, stage, (_) async => faraway(brought: brought));
            expect(hubStop(_repository(lands)), findsNothing);

            stage.shelve(withCollection(40, brought: brought));
            await _settle(tester);
            final row = hubStop(_repository(lands));
            expectFocus(_repository(lands));
            expect(
              tester.getRect(row).bottom,
              lessThanOrEqualTo(preset.logicalSize.height),
            );
            expect(opened(tester), isEmpty);
            // On a phone the toast lies over a page's last row while it stands.
            await tester.pump(const Duration(seconds: 4));
            await _settle(tester);
            expect(row.hitTestable(), findsOneWidget);
            // From then on the page is the person's: nothing brings them back.
            _scroll(tester).jumpTo(0);
            stage.shelve(withCollection(41, brought: brought));
            await _settle(tester);
            expect(_scroll(tester).pixels, 0);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('that is a collection, and the first of all: a phone stands at '
        "the page's start as the repositories come, and as their lists do", (
      tester,
    ) async {
      final names = [for (var i = 0; i < 12; i++) _nameOf(i)];
      ShelfView there({required bool isRead}) => shelfOf(
        repositories: [
          for (final name in names)
            repositoryOf(
              name,
              checkedAt: isRead ? ago(_today) : null,
              items: isRead ? [itemOf('x-$name')] : null,
            ),
          collectionOf('new'),
        ],
      );
      final stage = HubStage(shelf: shelfOf());
      await pumpHub(tester, stage, bare: true);
      await add(tester, stage, (_) async => faraway(brought: names));
      for (final isRead in [false, true]) {
        stage.shelve(there(isRead: isRead));
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(_scroll(tester).pixels, 0, reason: '$isRead, frame $frame');
        }
        expect(hubStop(_repository(names.first)), findsOneWidget);
      }
      expect(_scroll(tester).maxScrollExtent, greaterThan(0));
      expect(opened(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens nothing once the person has gone on', (tester) async {
      final stage = HubStage(shelf: _repositories(40));
      await pumpHub(tester, stage, bare: true);
      await add(
        tester,
        stage,
        (_) async => CatalogRepositoryView(
          url: addressOf('new'),
          kind: 'repository',
          name: 'Orbit',
          position: 1,
          enabled: true,
        ),
      );
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -300),
      );
      await _settle(tester);
      expect(_scroll(tester).pixels, greaterThan(0));
      final row = hubStop(_repository(_nameOf(6)));
      final before = tester.getRect(row);
      stage.shelve(_repositories(40, also: ['new']));
      await _settle(tester);
      expect(opened(tester), isEmpty);
      expect(tester.getRect(row), before);
    });

    testWidgets(
      'the first of all opens its page from the page that asked for it',
      (tester) async {
        final stage = HubStage(shelf: shelfOf());
        await pumpHub(tester, stage, bare: true);
        await add(tester, stage, (_) async {
          // As in the app: the rows are written before the add has answered.
          stage.shelve(shelfOf(repositories: [repositoryOf('new')]));
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return CatalogRepositoryView(
            url: addressOf('new'),
            kind: 'repository',
            position: 0,
            enabled: true,
          );
        });
        expect(find.text('Added new.test · Lists nothing'), findsOneWidget);
        expect(opened(tester), [tokenOf('new')]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('one that was there already opens its page, and says so', (
      tester,
    ) async {
      final stage = HubStage(shelf: withNew(3));
      await pumpHub(tester, stage, bare: true);
      await add(
        tester,
        stage,
        (_) async => throw CatalogAlreadyAdded(
          system: ExtensionSystem.skystream,
          subject: 'skystream:new.test',
          url: addressOf('new'),
          name: 'Orbit',
        ),
      );
      expect(find.byType(NfForm), findsNothing);
      expect(find.text('Already added · Orbit'), findsOneWidget);
      expect(opened(tester), [tokenOf('new')]);
    });

    testWidgets('a collection says how many it brought', (tester) async {
      final five = [for (var i = 0; i < 5; i++) 'r$i'];
      final stage = HubStage(shelf: _many(1));
      await pumpHub(tester, stage);
      await add(tester, stage, (_) async => faraway(brought: five));
      expect(find.text('Added 5 repositories from Faraway'), findsOneWidget);
      stage.shelve(
        shelfOf(
          repositories: [
            for (final name in ['one', ...five]) repositoryOf(name),
            collectionOf('new'),
          ],
        ),
      );
      await _settle(tester);
      expectFocus(_repository(five.first));
    });

    testWidgets('a collection that brought two of four names the others, each '
        'with its reason, and then the first of the two has the focus', (
      tester,
    ) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            for (final name in ['one', 'r1', 'r2']) repositoryOf(name),
            collectionOf('new'),
          ],
        ),
      );
      await pumpHub(tester, stage);
      await add(
        tester,
        stage,
        (_) async => faraway(
          brought: ['r1', 'r2'],
          skipped: [
            (host: 'gone.test', fault: faultOf(CatalogFaultCode.notFound)),
            (
              host: 'slow.test',
              fault: faultOf(CatalogFaultCode.timeout, host: 'slow.test'),
            ),
          ],
        ),
      );
      expect(
        find.text('Added 2 of 4 repositories from Faraway'),
        findsOneWidget,
      );
      expect(find.text('gone.test'), findsOneWidget);
      expect(find.text('There is nothing at that address'), findsOneWidget);
      expect(find.text('slow.test'), findsOneWidget);
      expect(
        find.text('slow.test takes too long to answer. Try again later.'),
        findsOneWidget,
      );
      await tester.tap(find.text('OK'));
      await _settle(tester);
      expectFocus(_repository('r1'));
    });

    testWidgets('of what a collection could not bring from GitHub, the proxy '
        'is named once', (tester) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [repositoryOf('one'), collectionOf('new')],
        ),
      );
      await pumpHub(tester, stage);
      await add(
        tester,
        stage,
        (_) async => faraway(
          skipped: [
            for (var i = 0; i < 3; i++)
              (
                host: githubFileServer,
                fault: faultOf(
                  CatalogFaultCode.timeout,
                  host: githubFileServer,
                ),
              ),
          ],
        ),
      );
      expect(find.textContaining('GitHub proxy'), findsOneWidget);
    });

    testWidgets('that holds one repository now sends to the button it has', (
      tester,
    ) async {
      final stage = HubStage(
        shelf: shelfOf(
          repositories: [
            repositoryOf('one'),
            repositoryOf(
              'many',
              kind: ExtensionRepository.collectionKind,
              items: null,
              follows: 5,
              checkedAt: DateTime.now(),
              fault: faultOf(CatalogFaultCode.changedKind),
            ),
          ],
        ),
      );
      await pumpHub(tester, stage);
      await tester.tap(hubStop(_repository('many')));
      await _settle(tester);
      expect(
        find.text(
          'This address holds one repository now, not a list of them. Stop '
          'following it, then add it again.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(NfButton, 'Stop following'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
    });

    // Cancel, once its write had begun: it is there, and somebody says so.
    testWidgets('though its form was left is said by a toast, and nothing else '
        'of it changes the page', (tester) async {
      final stage = HubStage(shelf: withNew(3));
      await pumpHub(tester, stage, bare: true);
      final late = Completer<CatalogRepositoryView>();
      await add(tester, stage, (_) => late.future);
      await tester.tap(hubStop('form.cancel'));
      await _settle(tester);
      expect(stage.catalog.added.single.scope.isCancelled, isTrue);
      final before = _scroll(tester).pixels;
      late.complete(
        CatalogRepositoryView(
          url: addressOf('new'),
          kind: 'repository',
          name: 'Orbit',
          position: 1,
          enabled: true,
        ),
      );
      await _settle(tester);
      expect(find.text('Added Orbit · Lists nothing'), findsOneWidget);
      expect(_scroll(tester).pixels, before);
      expect(opened(tester), isEmpty);
      expect(stage.log.join('\n'), isNot(contains('k3y')));
    });

    testWidgets('no more, for its form was left in time, is not said', (
      tester,
    ) async {
      final stage = HubStage(shelf: withNew(3));
      await pumpHub(tester, stage);
      final late = Completer<CatalogRepositoryView>();
      await add(tester, stage, (_) => late.future);
      await tester.tap(hubStop('form.cancel'));
      await _settle(tester);
      late.completeError(
        const ExtensionCancelled(ExtensionId(ExtensionSystem.skystream, 'x')),
      );
      await _settle(tester);
      expect(find.textContaining('Added'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  // Home takes the first extension by itself, and Back leads from here to
  // Settings (plan 7B, Task 1).
  group('the extension that fills Home', () {
    HomeProvider provider(String id, String name) => HomeProvider(
      id: 'skystream:$id',
      plugin: ExtensionId(ExtensionSystem.skystream, id),
      name: name,
      registration: '1',
      state: SearchableState.ready,
    );
    final orbit = provider('orbit', 'Orbit'), reef = provider('reef', 'Reef');

    Future<(HubNavigator, Future<void> Function(HomeProvider))> open(
      WidgetTester tester, {
      Widget? page,
    }) async {
      final navigator = await pumpHub(
        tester,
        HubStage(shelf: _many(1)),
        page: page,
        more: [
          homeProvidersProvider.overrideWith(
            (_) => Stream.value(HomeProviders([orbit, reef])),
          ),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NfToastHost)),
      );
      // As the app's starter has it.
      final home = container.listen(homeProvidersProvider, (_, _) {});
      addTearDown(home.close);
      await _settle(tester);
      return (
        navigator,
        (HomeProvider one) async {
          await container.read(homeChoiceProvider.notifier).choose(one);
          await _settle(tester);
        },
      );
    }

    testWidgets('is said once, with the way to Home', (tester) async {
      final (navigator, choose) = await open(tester);
      await choose(orbit);
      expect(find.text('Home now shows Orbit'), findsOneWidget);
      await tester.tap(find.text('Home'));
      await _settle(tester);
      expect(navigator.tabs, [AppDestination.home]);
      await choose(reef);
      expect(find.textContaining('Home now shows'), findsNothing);
    });

    testWidgets('is said on the page of its repository', (tester) async {
      final (_, choose) = await open(
        tester,
        page: HubPanes(HubSystem.skystream, page: tokenOf('one')),
      );
      expect(find.byType(RepositoryPage), findsOneWidget);
      await choose(orbit);
      expect(find.text('Home now shows Orbit'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('is not said by a page that nobody sees', (tester) async {
      final (_, choose) = await open(
        tester,
        page: const TickerMode(enabled: false, child: HubFrame()),
      );
      await choose(orbit);
      expect(find.textContaining('Home now shows'), findsNothing);
    });

    // Both can be seen meanwhile, and each would say it.
    testWidgets('is not said by the page that another one comes over', (
      tester,
    ) async {
      final (_, choose) = await open(tester);
      final navigator = Navigator.of(
        tester.element(find.byType(ExtensionHubPage)),
      );
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            transitionDuration: const Duration(minutes: 1),
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ExtensionHubPage), findsOneWidget);
      await choose(orbit);
      expect(find.textContaining('Home now shows'), findsNothing);
    });

    // As in the app: the page lies on its tab's navigator, and what it opens
    // over itself on the one over the tabs.
    final inTab = Navigator(
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => const HubFrame()),
    );

    testWidgets('closes what lies over the page on the way to Home', (
      tester,
    ) async {
      final (navigator, choose) = await open(tester, page: inTab);
      final root = Navigator.of(
        tester.element(find.byType(ExtensionHubPage)),
        rootNavigator: true,
      );
      // Two, as a question over an extension's detail.
      for (var i = 0; i < 2; i++) {
        unawaited(
          root.push(
            RawDialogRoute<void>(pageBuilder: (_, _, _) => Text('over $i')),
          ),
        );
      }
      await _settle(tester);
      await choose(orbit);
      await tester.tap(find.text('Home'));
      await _settle(tester);
      expect(find.textContaining('over'), findsNothing);
      expect(navigator.tabs, [AppDestination.home]);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });

    testWidgets(
      'leaves nobody\'s changes behind: a form that has some asks, and '
      'the person stays',
      (tester) async {
        final (navigator, choose) = await open(tester, page: inTab);
        var asked = 0;
        unawaited(
          Navigator.of(
            tester.element(find.byType(ExtensionHubPage)),
            rootNavigator: true,
          ).push(
            RawDialogRoute<void>(
              pageBuilder: (_, _, _) => PopScope(
                canPop: false,
                onPopInvokedWithResult: (_, _) => asked++,
                child: const Text('a form'),
              ),
            ),
          ),
        );
        await _settle(tester);
        await choose(orbit);
        await tester.tap(find.text('Home'));
        await _settle(tester);
        expect(find.text('a form'), findsOneWidget);
        expect([asked, navigator.tabs], [1, isEmpty]);
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets('answers nothing for the person: a window that wants an answer '
        'stays, and so do they', (tester) async {
      final (navigator, choose) = await open(tester, page: inTab);
      unawaited(
        showNfDialog<void>(
          tester.element(find.byType(ExtensionHubPage)),
          dismissible: false,
          builder: (_) => const Text('a new version'),
        ),
      );
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await choose(orbit);
      await tester.tap(find.text('Home'));
      await _settle(tester);
      expect(find.text('a new version'), findsOneWidget);
      expect(navigator.tabs, isEmpty);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('the form that adds a repository', () {
    Widget at(ValueNotifier<String?> row) => ValueListenableBuilder(
      valueListenable: row,
      builder: (_, row, page) => SettingsBodyRow(row: row, child: page!),
      child: const HubFrame(),
    );

    testWidgets('opens by itself where Settings was asked for it, once', (
      tester,
    ) async {
      final row = ValueNotifier<String?>(ExtensionHubPage.addRow);
      addTearDown(row.dispose);
      await pumpHub(tester, HubStage(shelf: _many(1)), page: at(row));
      await _settle(tester);
      expect(find.byType(NfForm), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        isEmpty,
      );
      row.value = null;
      await tester.tap(hubStop('form.cancel'));
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
      row.value = ExtensionHubPage.addRow;
      await _settle(tester);
      expect(find.byType(NfForm), findsOneWidget);
    });

    testWidgets('has the address that waits, and is the only one', (
      tester,
    ) async {
      final row = ValueNotifier<String?>(null);
      addTearDown(row.dispose);
      const other = ValueKey<String>('other');
      final page = ValueNotifier<Widget>(const SizedBox(key: other));
      addTearDown(page.dispose);
      await pumpHub(
        tester,
        HubStage(shelf: _many(1)),
        page: ValueListenableBuilder(
          valueListenable: page,
          builder: (_, page, _) => page,
        ),
      );
      ProviderScope.containerOf(tester.element(find.byKey(other)))
          .read(addressInHandProvider)
          .leave(ExtensionSystem.skystream, 'https://r.test/k3y/repo.json');
      row.value = ExtensionHubPage.addRow;
      page.value = at(row);
      await _settle(tester);
      expect(find.byType(NfForm), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        'https://r.test/k3y/repo.json',
      );
      row.value = null;
      await tester.tap(hubStop('form.cancel'));
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
    });

    // It opened before anything on the page had the focus to come back to.
    for (final (name, shelf, starts) in [
      ('on its first row', _many(1), installedRow),
      ('on its button, with nothing there yet', shelfOf(), _addFirst),
    ]) {
      testWidgets('leaves a TV where the page starts: $name', (tester) async {
        final row = ValueNotifier<String?>(ExtensionHubPage.addRow);
        addTearDown(row.dispose);
        await pumpHub(
          tester,
          HubStage(shelf: shelf),
          preset: FormFactorPreset.tv,
          page: at(row),
        );
        await _settle(tester);
        expect(find.byType(NfForm), findsOneWidget);
        row.value = null;
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.byType(NfForm), findsNothing);
        expect(focusedStopId(), starts);
      });
    }

    testWidgets('does not under a safe start, which adds nothing', (
      tester,
    ) async {
      final row = ValueNotifier<String?>(ExtensionHubPage.addRow);
      addTearDown(row.dispose);
      await pumpHub(
        tester,
        HubStage(shelf: _many(1)),
        page: at(row),
        decision: hubSafeStart,
      );
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
    });
  });

  group('an address that waits for the hub', () {
    void leave(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(ExtensionHubPage)))
            .read(addressInHandProvider)
            .leave(ExtensionSystem.skystream, 'https://r.test/k3y/repo.json');

    testWidgets('opens the form as the hub becomes the place, and not while it '
        'is only looked at', (tester) async {
      final stage = HubStage(shelf: _many(1));
      await pumpHub(tester, stage, bare: true, chosen: false);
      leave(tester);
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
      tester.state<HubFrameState>(find.byType(HubFrame)).choose();
      await _settle(tester);
      expect(find.byType(NfForm), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        'https://r.test/k3y/repo.json',
      );
    });

    // Over a title page, the hub stays under the page of Settings that it sent
    // the person to.
    for (final (name, chosen) in [
      ('opens the form as the hub is back on the screen', true),
      (
        "waits where the hub that is back only shows beside Settings' list",
        false,
      ),
    ]) {
      testWidgets(name, (tester) async {
        await pumpHub(
          tester,
          HubStage(shelf: _many(1)),
          bare: true,
          chosen: chosen,
        );
        await _settle(tester);
        final hub = tester.element(find.byType(ExtensionHubPage));
        final (navigator, hand) = (
          Navigator.of(hub),
          ProviderScope.containerOf(hub).read(addressInHandProvider),
        );
        unawaited(
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        hand.leave(ExtensionSystem.skystream, 'https://r.test/k3y/repo.json');
        await _settle(tester);
        expect(find.byType(NfForm, skipOffstage: false), findsNothing);
        navigator.pop();
        await tester.pumpAndSettle();
        await _settle(tester);
        expect(find.byType(NfForm), chosen ? findsOneWidget : findsNothing);
        expect(
          hand.take(ExtensionSystem.skystream),
          chosen ? isNull : isNotNull,
        );
      });
    }

    testWidgets('is not taken by the page that sent the person to Network', (
      tester,
    ) async {
      final stage = HubStage(shelf: _many(1));
      stage.catalog.onAdd = (_, _) async => throw const CatalogUnreachable(
        system: ExtensionSystem.skystream,
        subject: 'skystream:$githubFileServer',
        code: CatalogFaultCode.noHost,
        host: githubFileServer,
      );
      final navigator = await pumpHub(tester, stage);
      await tester.tap(hubStop(_add));
      await _settle(tester);
      await tester.enterText(
        find.byType(EditableText).last,
        'https://r.test/a',
      );
      await tester.pump();
      await tester.tap(hubStop('form.add'));
      await _settle(tester);
      await tester.tap(hubStop('form.way'));
      await _settle(tester);
      expect(navigator.opened, [SettingsPage.network]);
      expect(find.byType(NfForm), findsNothing);
      // The keyboard goes, and the page hears of it.
      tester.view.viewInsets = FakeViewPadding.zero;
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
    });

    testWidgets('opens nothing under a safe start, which adds nothing', (
      tester,
    ) async {
      final stage = HubStage(shelf: _many(1));
      await pumpHub(
        tester,
        stage,
        bare: true,
        chosen: false,
        decision: hubSafeStart,
      );
      leave(tester);
      tester.state<HubFrameState>(find.byType(HubFrame)).choose();
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('"Add repository"', () {
    for (final (preset, hasLabel) in [
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.desktop, true),
    ]) {
      testWidgets('stands beside the search and opens the form, '
          '${hasLabel ? 'with its name' : 'as a plus that says its name'}, on a '
          '${preset.name}', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpHub(tester, HubStage(shelf: showcase()), preset: preset);
        final add = tester.getRect(hubStop(_add));
        final search = tester.getRect(hubStop(_find));
        expect(add.left, greaterThanOrEqualTo(search.right));
        expect(add.center.dy, closeTo(search.center.dy, 0.5));
        expect(
          find.text('Add repository'),
          hasLabel ? findsOneWidget : findsNothing,
        );
        expect(
          find.descendant(
            of: hubStop(_add),
            matching: find.byIcon(NfIcons.add),
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Add repository'), findsOneWidget);
        if (!hasLabel) {
          expect(
            tester
                .widget<NfIconButton>(
                  find.ancestor(
                    of: hubStop(_add),
                    matching: find.byType(NfIconButton),
                  ),
                )
                .tooltip,
            'Add repository',
          );
        }

        await tester.tap(hubStop(_add));
        await _settle(tester);
        expect(find.byType(NfForm), findsOneWidget);
        handle.dispose();
      });

      testWidgets('is not there in a safe start on a ${preset.name}', (
        tester,
      ) async {
        await pumpHub(
          tester,
          HubStage(shelf: showcase()),
          preset: preset,
          decision: hubSafeStart,
        );
        expect(hubStop(_find), findsOneWidget);
        expect(hubStop(_add), findsNothing);
        expect(find.byIcon(NfIcons.add), findsNothing);
      });
    }

    testWidgets("is in the band on a TV, and nowhere else; a safe start's band "
        'has none', (tester) async {
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        preset: FormFactorPreset.tv,
      );
      expect(hubStop(_addFirst), findsOneWidget);
      expect(
        find.ancestor(of: hubStop(_addFirst), matching: find.byType(HubTvBand)),
        findsOneWidget,
      );
      expect(find.byIcon(NfIcons.add), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        preset: FormFactorPreset.tv,
        decision: hubSafeStart,
      );
      expect(find.byType(HubTvBand), findsOneWidget);
      expect(hubStop(_addFirst), findsNothing);
    });
  });

  group('"All installed"', () {
    testWidgets('says how many extensions there are, and how many of them wait '
        'for the person', (tester) async {
      final stage = HubStage(shelf: showcase());
      await pumpHub(tester, stage);
      expect(rowSays(tester, 'installed'), 'All installed | 4 providers');
      needsAttention(stage);
      await _settle(tester);
      expect(
        rowSays(tester, 'installed'),
        'All installed | 4 providers · 1 needs attention',
      );
    });

    testWidgets('says how many have an update, but for those that are off, '
        'until one waits for the person', (tester) async {
      ShelfView shelf({ShelfFailure? failure}) => shelfOf(
        installed: [
          installedOf('a', from: 'one', offered: '2', failure: failure),
          installedOf('b', from: 'one', offered: '2'),
          installedOf('c', from: 'one', offered: '2', enabled: false),
          installedOf('d', from: 'one'),
        ],
        repositories: [
          repositoryOf(
            'one',
            checkedAt: ago(_today),
            items: [
              for (final id in ['a', 'b', 'c']) itemOf(id, version: '2'),
              itemOf('d'),
            ],
          ),
        ],
      );
      final stage = HubStage(shelf: shelf());
      await pumpHub(tester, stage);
      expect(
        rowSays(tester, 'installed'),
        'All installed | 4 providers · 2 updates available',
      );
      stage.shelve(
        shelf(
          failure: failureOf(
            ExtensionFailureKinds.update,
            CatalogFaultCode.serverError,
            attempts: 3,
          ),
        ),
      );
      await _settle(tester);
      expect(
        rowSays(tester, 'installed'),
        'All installed | 4 providers · 1 needs attention',
      );
    });

    testWidgets('opens the page of them all', (tester) async {
      await pumpHub(tester, HubStage(shelf: showcase()), bare: true);
      await tester.tap(_all);
      await _settle(tester);
      expect(tester.state<HubFrameState>(find.byType(HubFrame)).opened, [
        'installed',
      ]);

      await tester.pumpWidget(const SizedBox());
      await pumpHub(
        tester,
        HubStage(shelf: showcase()),
        page: const HubPanes(HubSystem.skystream),
      );
      await tester.tap(_all);
      await _settle(tester);
      expect(find.byType(RepositoryPage), findsOneWidget);
      for (final id in [
        'nimbus-movies',
        'nimbus-live',
        'harbour-anime',
        'harbour-shorts',
      ]) {
        expect(_row(id), findsOneWidget, reason: id);
      }
    });

    testWidgets('makes way for a line that says so when nothing is installed', (
      tester,
    ) async {
      await pumpHub(tester, HubStage(shelf: _repositories(2)));
      expect(_all, findsNothing);
      expect(
        find.text(
          'Nothing installed yet. Open a repository below to install '
          'providers.',
        ),
        findsOneWidget,
      );
      expect(hubStop(_repository(_nameOf(0))), findsOneWidget);
    });
  });

  group('the repositories', () {
    // Four, with an extension each, of which those of [used] are installed.
    ShelfView four(List<String> used) => shelfOf(
      installed: [for (final name in used) installedOf('x-$name', from: name)],
      repositories: [
        for (final name in ['cedar', 'ash', 'dune', 'birch'])
          repositoryOf(
            name,
            checkedAt: ago(_today),
            items: [itemOf('x-$name')],
          ),
      ],
    );

    // The captions and the repositories, from the top.
    List<String> said(WidgetTester tester) {
      final names = {
        for (final name in ['ash', 'birch', 'cedar', 'dune', 'many'])
          tokenOf(name): name,
      };
      final found = [
        for (final element in find.byType(NfRowCaption).evaluate())
          (
            tester.getTopLeft(find.byWidget(element.widget)).dy,
            (element.widget as NfRowCaption).text,
          ),
        for (final element in find.byType(HubRowView).evaluate())
          (
            tester.getTopLeft(find.byWidget(element.widget)).dy,
            names[(element.widget as HubRowView).rowKey]!,
          ),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      return [for (final (_, text) in found) text];
    }

    const before = [
      'In use · 2',
      'birch',
      'dune',
      'More repositories · 2',
      'ash',
      'cedar',
    ];

    testWidgets('that something is installed from stand first, and then the '
        'others, each A to Z', (tester) async {
      await pumpHub(tester, HubStage(shelf: four(['dune', 'birch'])));
      expect(said(tester), before);
    });

    testWidgets('are only "Repositories" while none of them is in use', (
      tester,
    ) async {
      await pumpHub(tester, HubStage(shelf: four([])));
      expect(said(tester), [
        'Repositories · 4',
        'ash',
        'birch',
        'cedar',
        'dune',
      ]);
    });

    testWidgets(
      'are as many as the number over them says, and a collection has '
      'its own',
      (tester) async {
        for (final used in [
          ['birch'],
          <String>[],
        ]) {
          final shelf = four(used);
          await pumpHub(
            tester,
            HubStage(
              shelf: shelfOf(
                installed: shelf.installed,
                repositories: [...?shelf.repositories, collectionOf('many')],
              ),
            ),
          );
          // Each number, and the rows that stand under it.
          final under = <String, int>{};
          var caption = '';
          for (final line in said(tester)) {
            if (line.contains(' · ')) {
              under[caption = line] = 0;
            } else {
              under[caption] = under[caption]! + 1;
            }
          }
          expect(
            under,
            used.isEmpty
                ? {'Repositories · 4': 4, 'Followed lists · 1': 1}
                : {
                    'In use · 1': 1,
                    'More repositories · 3': 3,
                    'Followed lists · 1': 1,
                  },
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets(
      'one that something is installed from now keeps its place while '
      'the hub is open, and stands with the others in use when it is opened '
      'again',
      (tester) async {
        final stage = HubStage(shelf: four(['dune', 'birch']));
        await pumpHub(tester, stage, page: const HubPanes(HubSystem.skystream));
        await _settle(tester);
        expect(said(tester), before);
        final row = tester.getRect(hubStop(_repository('ash')));

        // From its page, and back.
        final panes = tester.state<HubPanesState>(find.byType(HubPanes));
        panes.show(tokenOf('ash'));
        await _settle(tester);
        expect(find.byType(RepositoryPage), findsOneWidget);
        stage.shelve(four(['dune', 'birch', 'ash']));
        await _settle(tester);
        panes.show(null);
        await _settle(tester);
        expect(said(tester), before);
        expect(tester.getRect(hubStop(_repository('ash'))), row);
        expect(rowSays(tester, tokenOf('ash')), contains('1 of 1 installed'));

        // And one that nothing is installed from any more.
        stage.shelve(four(['dune', 'ash']));
        await _settle(tester);
        expect(said(tester), before);

        panes.leave();
        await _settle(tester);
        panes.comeBack();
        await _settle(tester);
        expect(said(tester), [
          'In use · 2',
          'ash',
          'dune',
          'More repositories · 2',
          'birch',
          'cedar',
        ]);
      },
    );
  });

  group('the layout', () {
    test('a collection stands below the repositories\' card, in one of its own '
        'under its own caption', () {
      final layout = HubLayout.of(
        rowsOf(
          shelfOf(
            repositories: [
              repositoryOf('one'),
              repositoryOf('two'),
              collectionOf('three'),
            ],
          ),
        ),
        list: HubList.hub,
        before: HubLayout.none,
      );
      expect(
        [
          for (final line in layout.lines)
            if (line.kind != HubLineKind.nothing) (line.id, line.place),
        ],
        [
          ('caption-repositories', NfRowPlace.only),
          (tokenOf('one'), NfRowPlace.first),
          (tokenOf('two'), NfRowPlace.last),
          ('caption-collections', NfRowPlace.only),
          (tokenOf('three'), NfRowPlace.only),
        ],
      );
    });

    for (final (name, rows, list) in [
      ('repositories', rowsOf(_repositories(1200)), HubList.hub),
      ('installed', installedRowsOf(_many(1200)), HubList.page),
    ]) {
      test(
        'of 1,200 $name is made in a fraction of a frame, each time the shelf '
        'or a pass changes',
        () {
          var least = const Duration(seconds: 1);
          var layout = HubLayout.none;
          for (var i = 0; i < 40; i++) {
            final took = threadTime(
              () => layout = HubLayout.of(rows, list: list, before: layout),
            );
            if (took < least) least = took;
          }
          printOnFailure('$least');
          expect(layout.lines.length, greaterThanOrEqualTo(1200));
          expect(least, lessThan(const Duration(milliseconds: 4)));
        },
      );
    }

    test('every line has an id of its own', () {
      final shelf = showcase();
      for (final (rows, list) in [
        (rowsOf(shelf), HubList.hub),
        (
          rowsOf(ShelfView(installed: shelf.installed, repositories: null)),
          HubList.hub,
        ),
        (
          rowsOf(
            shelf,
            found: HubFound(
              query: 'n',
              installed: [idOf('nimbus-live')],
              listed: [
                for (final from in ['nimbus', 'harbour'])
                  HubListing(
                    repository: tokenOf(from),
                    id: idOf('nimbus-kids'),
                    key: listedKey(from, 'nimbus-kids'),
                  ),
              ],
              repositories: [tokenOf('nimbus'), tokenOf('lantern')],
            ),
          ),
          HubList.results,
        ),
        (installedRowsOf(_many(40)), HubList.page),
      ]) {
        final layout = HubLayout.of(rows, list: list, before: HubLayout.none);
        final ids = [for (final line in layout.lines) line.id];
        expect(ids.length, greaterThan(4), reason: '$list');
        expect(ids.toSet(), hasLength(ids.length), reason: '$ids');
      }
    });
  });
}

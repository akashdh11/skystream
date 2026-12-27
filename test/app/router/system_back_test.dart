// Back closes what is on top, and only that, whichever way a person goes back
// (the owner's word of 27 December 2026: a gesture closed the page under a dialog,
// and left the dialog).
import 'dart:async' show unawaited;
import 'dart:io' show Directory, File;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ProviderSectionGrid, StremioTitle;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/app_page.dart';
import 'package:skystream/app/router/routes.dart' show kPlayerPath, kTitlePath;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/grid_fakes.dart';
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/system_back.dart';
import 'support/player_host_harness.dart' show hostLaunch;

/// A page in a tab, with the tab's first page under it.
const _page = '/settings/network', _tab = '/settings';

const _title = StremioTitle('movie', 'tt1', name: 'Arrival');

const _over = 'Over it';

Widget _content(BuildContext _) => const Text(_over);

/// Every way in which the kit lays something over a page, by the name of its
/// function. A new one belongs here too.
final _overlays = <String, void Function(BuildContext context)>{
  'showNfSheet': (context) =>
      unawaited(showNfSheet<void>(context, builder: _content)),
  'showNfDialog': (context) =>
      unawaited(showNfDialog<void>(context, builder: _content)),
  'showNfSideSheet': (context) =>
      unawaited(showNfSideSheet<void>(context, builder: _content)),
  'showNfTvPanel': (context) =>
      unawaited(showNfTvPanel<void>(context, builder: _content)),
  'showNfPopover': (context) =>
      unawaited(showNfPopover<void>(context, builder: _content)),
  'showNfFullScreen': (context) =>
      unawaited(showNfFullScreen<void>(context, builder: _content)),
  'showNfAdaptive': (context) => unawaited(
    showNfAdaptive<void>(
      context,
      intent: OverlayIntent.detail,
      builder: _content,
    ),
  ),
  'showNfForm': (context) =>
      unawaited(showNfForm<void>(context, title: 'A form', builder: _content)),
  'showNfAlert': (context) => unawaited(
    showNfAlert<void>(
      context,
      builder: (_) => NfAlert(
        title: _over,
        actions: [NfAlertAction(id: 'ok', label: 'OK', onPressed: () {})],
      ),
    ),
  ),
  'confirmNf': (context) =>
      unawaited(confirmNf(context, title: _over, confirmLabel: 'OK')),
  'showNfMenu': (context) => unawaited(
    showNfMenu<int>(
      context,
      title: 'A menu',
      actions: const [NfMenuAction(label: _over, value: 1)],
    ),
  ),
  'showNfPicker': (context) => unawaited(
    showNfPicker(
      context,
      title: 'A picker',
      options: const [NfPickerOption(_over), NfPickerOption('Another')],
    ),
  ),
  'showNfWindow': (context) => unawaited(
    showNfWindow<void>(
      context,
      title: 'A window',
      exit: NfWindowExit(
        label: 'Close',
        forceLabel: 'Force close',
        closing: ValueNotifier(false),
        forceAfter: const Duration(minutes: 1),
        onClose: () => Navigator.of(context, rootNavigator: true).pop(),
        onForce: () {},
      ),
      builder: _content,
    ),
  ),
};

void main() {
  Future<RouterHarness> pumpPage(WidgetTester tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.phonePortrait,
      location: _page,
    );
    await tester.pumpAndSettle();
    expect(app.location, _page);
    return app;
  }

  final page = find.byType(SettingsPlacePage, skipOffstage: false);

  test('every way to lay something over a page is tried here', () {
    final declared = RegExp(
      r'^Future<\S*> ([a-z]\w+)(?:<\w+>)?\(',
      multiLine: true,
    );
    final names = {
      for (final file in Directory(
        'packages/nightfall/lib/src/overlays',
      ).listSync().whereType<File>())
        for (final match in declared.allMatches(file.readAsStringSync()))
          match[1],
    };
    expect(_overlays.keys, unorderedEquals(names));
  });

  for (final back in SystemBack.values) {
    group('by ${back.name},', () {
      for (final MapEntry(key: name, value: open) in _overlays.entries) {
        testWidgets('$name closes, and the page under it holds still', (
          tester,
        ) async {
          final app = await pumpPage(tester);
          open(tester.element(page));
          await tester.pumpAndSettle();
          expect(find.text(_over), findsOneWidget);
          final rect = tester.getRect(page);
          await back.go(
            tester,
            halfway: () => expect(tester.getRect(page), rect),
          );
          expect(find.text(_over), findsNothing);
          expect(app.location, _page);
          // On top again, the page goes.
          await back.go(tester);
          expect(app.location, _tab);
        });
      }

      testWidgets('an alert that may not close stays, and so does the page '
          'under it', (tester) async {
        final app = await pumpPage(tester);
        unawaited(
          showNfAlert<void>(
            tester.element(page),
            builder: (_) => PopScope(
              canPop: false,
              child: NfAlert(
                title: _over,
                actions: [
                  NfAlertAction(id: 'ok', label: 'OK', onPressed: () {}),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await back.go(tester);
        expect(find.text(_over), findsOneWidget);
        expect(app.location, _page);
      });

      testWidgets(
        'a title over a page of a tab goes alone, and then the page',
        (tester) async {
          final app = await pumpPage(tester);
          unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
          await tester.pumpAndSettle();
          final places = [app.location];
          for (var i = 0; i < 2; i++) {
            await back.go(tester);
            places.add(app.location);
          }
          expect(places, [kTitlePath, _page, _tab]);
        },
      );

      testWidgets('an alert over a title over a page of a tab: one at a time', (
        tester,
      ) async {
        final app = await pumpPage(tester);
        unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
        await tester.pumpAndSettle();
        _overlays['showNfAlert']!(
          app.router.routerDelegate.navigatorKey.currentContext!,
        );
        await tester.pumpAndSettle();
        expect(find.text(_over), findsOneWidget);
        await back.go(tester);
        expect(find.text(_over), findsNothing);
        expect(app.location, kTitlePath);
        await back.go(tester);
        expect(app.location, _page);
      });

      testWidgets('the player over a grid goes alone, and then the grid', (
        tester,
      ) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        final navigator = app.container.read(appNavigatorProvider);
        final tab = app.location;
        unawaited(
          navigator.openGrid(
            const ProviderSectionGrid('home-providers', 'top'),
          ),
        );
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(40), more: false);
        await tester.pumpAndSettle();
        final grid = app.location;
        expect(grid, isNot(tab));
        unawaited(navigator.openPlayer(hostLaunch));
        await tester.pumpAndSettle();
        expect(find.byType(PlayerProbe), findsOneWidget);
        final places = [app.location];
        for (var i = 0; i < 2; i++) {
          await back.go(tester);
          places.add(app.location);
        }
        expect(places, [kPlayerPath, grid, tab]);
      });
    });
  }

  for (final (name, over, location) in [
    ('a page of a tab', page, _page),
    ('a title', find.byType(TitleScreen, skipOffstage: false), kTitlePath),
  ]) {
    for (final cancels in [false, true]) {
      testWidgets('a dialog that comes over $name while the finger is down '
          'stays, and the page goes back to its place, '
          '${cancels ? 'also when' : 'where'} the person '
          '${cancels ? 'thinks again' : 'lets go'}', (tester) async {
        final app = await pumpPage(tester);
        if (location == kTitlePath) {
          unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
          await tester.pumpAndSettle();
        }
        final rect = tester.getRect(over);
        final route = ModalRoute.of(tester.element(over))!;
        await SystemBack.swipe(tester);
        expect(tester.getRect(over), isNot(rect));
        _overlays['showNfDialog']!(tester.element(over));
        await tester.pump();
        await SystemBack.letGo(tester, cancels: cancels);
        await tester.pumpAndSettle();
        expect(find.text(_over), findsOneWidget);
        expect(app.location, location);
        expect(tester.getRect(over), rect);
        expect(route.animation!.value, 1);
        expect(route.navigator!.userGestureInProgress, isFalse);
        await SystemBack.gesture.go(tester);
        expect(find.text(_over), findsNothing);
        expect(app.location, location);
      });
    }
  }

  testWidgets('a Back of which Android tells no start closes what is on top, '
      'also after a gesture that the page took', (tester) async {
    final app = await pumpPage(tester);
    await SystemBack.swipe(tester);
    await SystemBack.letGo(tester, cancels: true);
    await tester.pumpAndSettle();
    expect(app.location, _page);
    _overlays['showNfDialog']!(tester.element(page));
    await tester.pumpAndSettle();
    await SystemBack.letGo(tester);
    await tester.pumpAndSettle();
    expect(find.text(_over), findsNothing);
    expect(app.location, _page);
    await SystemBack.letGo(tester);
    await tester.pumpAndSettle();
    expect(app.location, _tab);
  });

  testWidgets('every page is one that a gesture leaves alone under another', (
    tester,
  ) async {
    final app = await pumpPage(tester);
    unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
    await tester.pumpAndSettle();
    for (final under in [
      page,
      find.byType(AppShell, skipOffstage: false),
      find.byType(TitleScreen),
    ]) {
      expect(ModalRoute.of(tester.element(under))!.settings, isA<AppPage>());
    }
    // The rest have it from the same place. A route without it gets a page of
    // go_router's own, of which our code says nothing.
    final routes = RegExp(r'class (\w+) extends GoRouteData([^{]*)\{')
        .allMatches(File('lib/app/router/routes.dart').readAsStringSync());
    expect(routes, hasLength(greaterThan(9)));
    for (final route in routes) {
      expect(route[2], contains('NfRoutePage'), reason: route[1]);
    }
  });
}

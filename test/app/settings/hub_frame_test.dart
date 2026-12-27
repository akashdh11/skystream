// The pages of the extension systems in the app's own Settings: how their rows
// lie beside what the system draws at the window's edges, and that each page has
// a place of its own in its list.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfExtensionRow;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/extensions/extensions.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/detail_world.dart' show settle;
import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_fakes.dart' show HubStage;
import '../../features/extensions/support/hub_pump.dart';
import '../../features/extensions/support/stremio_stage.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_frame.dart' show settingsPageAt;

String _nameOf(int at) => 'r${'$at'.padLeft(2, '0')}';

/// Thirty repositories.
final _many = shelfOf(
  repositories: [for (var i = 0; i < 30; i++) repositoryOf(_nameOf(i))],
);

void main() {
  ScrollPosition scrollOf(WidgetTester tester, Type page) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(page),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  group('the rows keep clear of the bars at the sides, and the last one of the '
      'bar at the bottom', () {
    /// Looks at [page] on a phone that lies on one side, then on the other: a
    /// cutout, another bar and a home indicator, in dp. [more] is what the page
    /// leaves free under its last row beyond the usual gap.
    Future<void> look(WidgetTester tester, Type page, {double more = 0}) async {
      final ratio = tester.view.devicePixelRatio;
      final window = tester.view.physicalSize / ratio;
      addTearDown(tester.view.resetViewPadding);
      for (final (left, right, bottom) in [
        (47.0, 30.0, 21.0),
        (30.0, 59.0, 34.0),
      ]) {
        tester.view.viewPadding = FakeViewPadding(
          left: left * ratio,
          right: right * ratio,
          bottom: bottom * ratio,
        );
        await settle(tester);
        final scroll = scrollOf(tester, page);
        // A list knows its end only once it is there.
        do {
          scroll.jumpTo(scroll.maxScrollExtent);
          await tester.pump();
        } while (scroll.pixels < scroll.maxScrollExtent);
        final spacing = tester.element(find.byType(page)).nf.spacing;
        final rows = find.descendant(
          of: find.byType(page),
          matching: find.byType(NfExtensionRow),
        );
        final last = [
          for (var i = 0; i < rows.evaluate().length; i++)
            tester.getRect(rows.at(i)),
        ].reduce((a, b) => a.bottom > b.bottom ? a : b);
        final why = 'a cutout of $left';
        expect(last.left, closeTo(left + spacing.gutter, 0.01), reason: why);
        expect(
          last.right,
          closeTo(window.width - right - spacing.gutter, 0.01),
          reason: why,
        );
        expect(
          last.bottom,
          closeTo(window.height - bottom - spacing.s24 - more, 0.01),
          reason: why,
        );
      }
      expect(tester.takeException(), isNull);
    }

    testWidgets("on a hub's page", (tester) async {
      await pumpHub(
        tester,
        HubStage(shelf: _many),
        preset: FormFactorPreset.phoneLandscape,
      );
      await look(tester, ExtensionHubPage);
    });

    testWidgets("on Stremio's page", (tester) async {
      final stage = StremioStage(addons: manyAddons(12))
        ..lists(manyAddons(6, prefix: 'More'));
      await pumpHub(
        tester,
        stage.hub,
        page: settingsPageAt('stremio'),
        more: stage.more,
        preset: FormFactorPreset.phoneLandscape,
      );
      // The toast that names an add-on just added stands clear of its row.
      await look(tester, StremioPage, more: 64);
    });
  });

  testWidgets("another system's page starts at its top, and the first one is "
      'where it was left', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      location: '/settings?at=skystream',
      overrides: pageOverrides(shelf: _many),
    );
    await tester.pumpAndSettle();
    ScrollPosition scroll() => scrollOf(tester, ExtensionHubPage);
    bool shows(String system) =>
        hubStop('settings-$system.search').evaluate().isNotEmpty;
    expect(shows('skystream'), isTrue);
    await tester.drag(find.byType(ExtensionHubPage), const Offset(0, -300));
    await tester.pumpAndSettle();
    final left = scroll().pixels;
    expect(left, greaterThan(200));

    app.router.go('/settings?at=nuvio');
    await tester.pumpAndSettle();
    expect([shows('skystream'), shows('nuvio')], [false, true]);
    expect(scroll().pixels, 0);
    expect(scroll().maxScrollExtent, greaterThan(left));
    app.router.go('/settings?at=skystream');
    await tester.pumpAndSettle();
    expect([shows('skystream'), shows('nuvio')], [true, false]);
    expect(scroll().pixels, left);
  });
}

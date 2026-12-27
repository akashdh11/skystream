// Plan 4A (Task 4A-7a): the sources panel to a screen reader, from right to
// left, in long languages and at 200 % text, on every surface; and its
// pictures.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, skipGoldens;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/presentation/sources_details.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';

const _phone = FormFactorPreset.phonePortrait;
const _surfaces = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// Everything the panel can show at once: links, chips, and Details with a
/// failure.
Future<PanelPage> _full(
  WidgetTester tester, {
  required FormFactorPreset preset,
  Locale? locale,
  double scale = 1,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    locale: locale,
    scale: scale,
    title: tmdbLoaded(),
  );
  await page.addons(
    {
      addonA: linked,
      cinema: StremioQueryOutcome.empty,
      addonB: StremioQueryOutcome.failed,
    },
    [at(1080), at(720), stremioTorrent(addonA)],
    {addonB: ExtensionTimedOut(addonB.id, const Duration(seconds: 60))},
  );
  await page.settle();
  return page;
}

Future<void> _openDetails(WidgetTester tester, PanelPage page) async {
  if (page.isTv) {
    await keys(tester, 'UUO');
  } else {
    await tester.tap(findStop('sources-details'));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("a screen reader hears the panel's title as its name, the end "
      'of the search, and no tick of the counter', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await openPanel(tester, preset: _phone);
    expect(
      tester.getSemantics(find.text('Stremio Sources')),
      isSemantics(label: 'Stremio Sources', isHeader: true, namesRoute: true),
    );
    await page.addons({addonA: linked, addonB: pending}, [at(720)]);
    await page.settle();
    expect(
      tester.getSemantics(find.text('Asking add-ons… 1/2')),
      isSemantics(isLiveRegion: false),
    );
    await page.addons({addonA: linked, addonB: linked}, [at(720)]);
    await page.settle();
    expect(
      tester.getSemantics(find.text('1 source from 1 add-on')),
      isSemantics(isLiveRegion: true),
    );
    expect(tester.getSemantics(findStop('sources-refresh')).label, 'Refresh');
    expect(tester.getSemantics(findStop('sources-close')).label, 'Close');
    semantics.dispose();
  });

  testWidgets('a screen reader hears why there is nothing, and whose Retry it '
      'is', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await openPanel(tester, preset: _phone);
    await page.addons(
      {addonA: StremioQueryOutcome.empty, addonB: StremioQueryOutcome.failed},
      const [],
      {addonB: ExtensionTimedOut(addonB.id, const Duration(seconds: 60))},
    );
    await page.settle();
    expect(
      tester.getSemantics(
        find.text('No sources found. 1 of 2 add-ons failed.'),
      ),
      isSemantics(isLiveRegion: true),
    );
    await _openDetails(tester, page);
    expect(find.bySemanticsLabel('Retry · Addon B'), findsOneWidget);
    semantics.dispose();
  });

  for (final preset in _surfaces) {
    for (final locale in const [
      Locale('en'),
      Locale('hi'),
      Locale('kn'),
      Locale('ar'),
    ]) {
      testWidgets('${preset.name}, ${locale.languageCode}: everything fits, '
          'at 100 % and 200 % text', (tester) async {
        for (final scale in const [1.0, 2.0]) {
          final page = await _full(
            tester,
            preset: preset,
            locale: locale,
            scale: scale,
          );
          expect(find.byType(SourceCard), findsWidgets);
          await _openDetails(tester, page);
          expect(find.byType(SourcesDetailsPart), findsOneWidget);
          // The links keep some of the room.
          final window =
              tester.view.physicalSize.height / tester.view.devicePixelRatio;
          expect(
            tester.getSize(find.byType(SourceList)).height,
            greaterThan(window * 0.25),
          );
          // The empty state too.
          await tester.tap(findStop('sources-refresh'));
          await page.settle();
          await page.addons({addonA: StremioQueryOutcome.empty});
          await page.settle();
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('${preset.name}: from right to left the buttons are at the '
        'left, and the name at the right', (tester) async {
      await _full(tester, preset: preset, locale: const Locale('ar'));
      final list = tester.getRect(find.byType(SourceList));
      final refresh = tester.getRect(findStop('sources-refresh'));
      final details = tester.getRect(findStop('sources-details'));
      expect(refresh.center.dx, lessThan(list.center.dx));
      expect(details.center.dx, lessThan(list.center.dx));
      expect(details.left, greaterThanOrEqualTo(list.left));
    });
  }

  for (final preset in _surfaces) {
    for (final (name, details) in [('links', false), ('details', true)]) {
      testWidgets('golden: ${preset.name}, $name', (tester) async {
        final page = await _full(tester, preset: preset);
        if (details) await _openDetails(tester, page);
        await expectLater(
          find.byType(Overlay).first,
          matchesGoldenFile(
            'goldens/sources_panel_view_${preset.name}_$name.png',
          ),
        );
      }, skip: skipGoldens);
    }
  }
}

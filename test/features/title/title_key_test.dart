// The way from a title page to a TMDB key and back (plan 4D, "As built"; Ruling
// 6E-R11): from the button of a TMDB title and from the card of an anime. One form
// however fast OK is pressed, and with the key saved the title loads again and the
// focus is on the page, where a second OK does nothing.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTextField;
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show TmdbNoKey;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/accounts/service_check.dart'
    show ServiceAccepted;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/metadata/tmdb_key.dart'
    show tmdbKeyCheckProvider;

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// OK of a remote with no frame after it, as two presses in one long frame come.
Future<void> _ok(WidgetTester tester) => tester.sendKeyEvent(
  LogicalKeyboardKey.select,
  platform: 'android',
  physicalKey: PhysicalKeyboardKey.enter,
);

final _forms = find.byType(NfTextField, skipOffstage: false);

void main() {
  setUpAll(loadAppTestFonts);

  final anime = aniListLoaded(why: AniListNoSources.needsTmdbKey);
  for (final (what, title, stop, keys, next) in [
    ('the button of a TMDB title', tmdbLoaded(), 'title-key', 'U', 'title-'),
    (
      'the card of an anime',
      anime,
      'title-direct-links',
      'DRRR',
      'title-source.',
    ),
  ]) {
    /// The page on a TV with [stop] under the focus.
    Future<OpenPage> open(WidgetTester tester) async {
      final page = await openTitle(
        tester,
        title,
        preset: FormFactorPreset.tv,
        prepare: findsLinks,
        views: Stream.value(viewOf([skyEntry('com.example.one')])),
        more: [
          preferencesProvider.overrideWithValue(await testPreferences()),
          tmdbKeyCheckProvider.overrideWithValue(
            (key, {stopped}) async => const ServiceAccepted(),
          ),
        ],
      );
      addTearDown(() => TmdbConfig.setUserApiKey(null));
      title == anime ? await page.land() : await page.fail(const TmdbNoKey());
      // A provider has it, so that something beside the card can be pressed.
      for (final search in page.sources.searches) {
        search.answer([title.item.title]);
      }
      await letLand(tester);
      await tester.pumpAndSettle();
      for (final key in keys.split('')) {
        if (focusedStopId() != stop) await press(tester, key);
        await tester.pumpAndSettle();
      }
      expect(focusedStopId(), stop);
      return page;
    }

    testWidgets('$what: two OKs in one frame open one form', (tester) async {
      await open(tester);
      await _ok(tester);
      await _ok(tester);
      await tester.pumpAndSettle();
      expect(_forms, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_forms, findsNothing);
      expect(focusedStopId(), stop);
    });

    testWidgets(
      '$what: with the key saved the title loads again, and the focus '
      'stays on the page, where a second OK does nothing',
      (tester) async {
        final page = await open(tester);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(NfTextField), 'made-up');
        await tester.pumpAndSettle();
        for (var i = 0; i < 6 && focusedStopId() != 'form.save'; i++) {
          await press(tester, i < 3 ? 'D' : 'R');
          await tester.pumpAndSettle();
        }
        expect(focusedStopId(), 'form.save');
        await press(tester, 'O');
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(_forms, findsNothing);
        expect(page.service.loads, hasLength(2));
        final landed = focusedStopId();
        expect(landed, startsWith(next));
        await press(tester, 'O');
        await tester.pump(const Duration(milliseconds: 100));
        expect(page.navigator.pages, isEmpty);
        expect(page.navigator.targets, isEmpty);
        expect(page.calls.scopes, isEmpty);

        page.service.loads.last.answer(tmdbLoaded());
        await letLand(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(focusedStopId(), startsWith('title-'));
        await tester.pump(const Duration(seconds: 10));
      },
    );
  }
}

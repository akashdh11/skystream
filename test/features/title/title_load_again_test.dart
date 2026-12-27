// What a title's page keeps and what it tries again as its title loads anew, and
// what a screen reader hears of a load that ends in a site's check (plan 4B).
import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfArtwork;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionNetworkFailed;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _logo = 'https://img.test/logo.png';
const _art = 'https://img.test/backdrop.jpg';
const _host = 'vega.test';
const _text = 'A rescue pilot and a guide climb.';
const _gone = ExtensionNetworkFailed(skyPlugin, 'gone');

LoadedTitle _with(LoadedTitle of, {String? logo, String? art}) => LoadedTitle(
  of.item.copyWith(logoUrl: logo, bannerUrl: art, description: _text),
  of.origin,
  facts: of.facts,
);

LoadedTitle _series({String? logo, String? art}) => _with(
  skyLoaded(
    title: 'Hollow Peak',
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 24),
  ),
  logo: logo,
  art: art,
);

final _name = find.byKey(const ValueKey<String>('title-name'));

bool _nameShows(WidgetTester tester) => tester
    .widget<Visibility>(
      find.ancestor(of: _name, matching: find.byType(Visibility)).first,
    )
    .visible;

int _drawn(WidgetTester tester, String url) => tester
    .widgetList<NfArtwork>(find.byType(NfArtwork))
    .where((art) => art.url == url)
    .length;

Future<void> _meets(WidgetTester tester, OpenPage page) async {
  final now = clock.now();
  page.checks
    ..put(
      HostCheck(
        host: _host,
        state: HostCheckState.needsPerson,
        since: now,
        metAt: now,
        sources: page.checks.readSources.last!,
      ),
    )
    ..emit();
  await letLand(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.tv,
  ]) {
    testWidgets('a series without an episode that loads again keeps its name, '
        'its logo, its picture and its text, also when that fails: '
        '${preset.name}', (tester) async {
      final loaded = _with(
        tmdbLoaded(
          kind: TmdbKind.tv,
          id: 1001,
          title: 'Stand-in Series 1001',
          seasons: const [],
        ),
        logo: _logo,
        art: _art,
      );
      final page = await openTitle(tester, loaded, preset: preset);
      makeRoomForSources(tester);
      await page.land();
      await page.pictures.give(tester, _logo);
      expect(_nameShows(tester), isFalse, reason: 'its logo stands there');
      final stood = tester.getRect(_name);

      void expectKept(String when) {
        expect(_nameShows(tester), isFalse, reason: when);
        expect(tester.getRect(_name), stood, reason: when);
        expect(_drawn(tester, _logo), 1, reason: when);
        expect(_drawn(tester, _art), 1, reason: when);
      }

      await tester.tap(findStop('title-retry'));
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expectKept('while it loads');
      expect(find.text(_text), findsOneWidget);
      await page.fail(_gone);
      expectKept('once that failed');
      expect(findStop('title-retry'), findsOneWidget);
      expect(findStop('title-play'), findsNothing);
      // A TV says why in the text's place.
      expect(
        find.text(_text),
        preset == FormFactorPreset.tv ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('a picture that failed without a network comes once that is '
      'back', (tester) async {
    final loaded = _series(art: _art);
    final page = await openTitle(
      tester,
      loaded,
      seed: seedOf(loaded, backdropUrl: _art),
    );
    await page.pictures.refuse(tester, _art);
    expect(_drawn(tester, _art), 0);
    page.network.say(isUp: false);
    await page.fail(_gone);
    page.network.say(isUp: true);
    await letLand(tester);
    expect(page.service.loads, hasLength(2));
    expect(_drawn(tester, _art), 1);
    page.service.loads.last.answer(loaded);
    await letLand(tester);
    expect(_drawn(tester, _art), 1);
  });

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('a load that meets a check, and one that ends in it, are said '
        'aloud: ${preset.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final loaded = _series();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded),
        );
        String live() => [
          for (final node
              in find.semantics
                  .byPredicate((node) => node.flagsCollection.isLiveRegion)
                  .evaluate())
            node.label,
        ].join('|');
        expect(live(), isNot(contains('check')));
        await _meets(tester, page);
        final line = siteChecksLineOf(
          lookupAppLocalizations(const Locale('en')),
          tester.widget<SiteChecksBox>(find.byType(SiteChecksBox)).rows,
        );
        expect(line, isNotEmpty);
        expect(live(), contains(line));
        await page.fail(const ExtensionNeedsPerson(skyPlugin, _host));
        expect(find.byType(SiteChecksBox), findsOneWidget);
        expect(live(), contains(line));
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('a check left from before gives way to "You\'re offline": '
        '${preset.name}', (tester) async {
      final page = await openTitle(tester, _series(), preset: preset);
      await _meets(tester, page);
      await page.fail(const ExtensionNeedsPerson(skyPlugin, _host));
      expect(find.byType(SiteChecksBox), findsOneWidget);
      page.network.say(isUp: false);
      await tester.tap(findStop('title-retry'));
      await letLand(tester);
      await page.fail(_gone);
      expect(find.byType(SiteChecksBox), findsNothing);
      expect(findStop('title-downloads'), findsOneWidget);
    });
  }
}

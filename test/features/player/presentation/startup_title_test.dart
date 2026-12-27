// What opens, before the first picture: the title's logo as its page has shown it,
// or its name. Nothing is waited for, and no new address is asked. Every address is
// synthetic.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        ArtworkUrlResolver,
        FocusEngine,
        NfArtwork,
        NfArtworkScope,
        NfTheme,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show LaunchLogo;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/startup_rows.dart';
import 'package:skystream/features/player/presentation/screen/startup_title.dart';
import 'package:skystream/features/player/presentation/screen/startup_view.dart';
import 'package:skystream/features/player/presentation/screen/startup_words.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../title/support/page_view_support.dart' show PagePictures;

const _name = 'Hollow Peak';
const _episode = 'S1 E3 · Whiteout';
const _url = 'https://img.test/logo.png';
const _asked = {'Referer': 'https://site.test/'};

/// As the title's page has shown it: 300 dp wide, two and a half as wide as high.
const _logo = LaunchLogo(url: _url, headers: _asked, width: 300, shape: 2.5);

/// A site that has every picture in three widths.
final class _Widths implements ArtworkUrlResolver {
  const _Widths();

  static String at(int width) => '$_url?w=$width';

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) => at([200, 400, 800].firstWhere((it) => it >= physicalWidth));
}

Finder get _drawn => find.descendant(
  of: find.byType(StartupTitle),
  matching: find.byType(NfArtwork),
);

Future<void> _show(
  WidgetTester tester,
  BaseCacheManager pictures, {
  DeviceClass device = DeviceClass.phone,
  Size window = const Size(844, 390),
  String title = _name,
  String episode = _episode,
  LaunchLogo? logo = _logo,
  ArtworkUrlResolver resolver = const PassThroughArtworkUrlResolver(),
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view
    ..physicalSize = window
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    NfArtworkScope(
      resolver: resolver,
      cacheManager: pictures,
      child: MaterialApp(
        theme: NfTheme.build(device: device),
        locale: Locale(direction == TextDirection.rtl ? 'ar' : 'en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, page) => FocusEngine(
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: page!,
          ),
        ),
        home: PlayerFormFactorScope(
          form: switch (device) {
            DeviceClass.phone => PlayerFormFactor.phone,
            DeviceClass.tablet => PlayerFormFactor.tablet,
            DeviceClass.desktop => PlayerFormFactor.desktop,
            DeviceClass.tv => PlayerFormFactor.tv,
          },
          child: PlayerStartupView(
            key: PlayerKeys.startupView,
            title: title,
            episodeLine: episode,
            logo: logo,
            sourceName: 'Nimbus',
            rows: [
              for (var i = 0; i < 9; i++)
                StartupRow(
                  label: 'Mirror $i',
                  reachability: SourceReachability.reachable,
                  playState: i == 0
                      ? SourcePlayState.opening
                      : SourcePlayState.untried,
                ),
            ],
            currentIndex: 0,
            isTv: device == DeviceClass.tv,
            onPick: (_) {},
            onBack: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'the logo is asked for as the page did, and takes its place with no '
    'name before it',
    (tester) async {
      final pictures = PagePictures();
      await _show(tester, pictures);
      expect(
        find.text(_name),
        findsNothing,
        reason: 'the two never change places',
      );
      expect(find.text(_episode), findsOneWidget);
      expect(tester.widget<NfArtwork>(_drawn).headers, _asked);
      expect(pictures.asked, [_url]);
      final place = tester.getRect(_drawn);
      expect(place.width / place.height, moreOrLessEquals(2.5, epsilon: .01));

      await pictures.give(tester, _url, size: const Size(500, 200));
      await tester.pump(StartupTitle.patience);
      expect(tester.getRect(_drawn), place);
      expect(find.text(_name), findsNothing);
      // It is read out all the same.
      expect(
        find.bySemanticsLabel('Player, $_name · $_episode'),
        findsOneWidget,
      );
    },
  );

  testWidgets('the name stands there for a logo that fails, and stays', (
    tester,
  ) async {
    final pictures = PagePictures();
    await _show(tester, pictures);
    await pictures.refuse(tester, _url);
    expect(find.text(_name), findsOneWidget);
    expect(_drawn, findsNothing);
    await _show(tester, pictures, episode: 'S1 E4 · Thaw');
    expect(find.text(_name), findsOneWidget);
    expect(_drawn, findsNothing);
  });

  testWidgets('nothing waits for a logo that does not come', (tester) async {
    final pictures = PagePictures();
    await _show(tester, pictures);
    await tester.pump(
      StartupTitle.patience - const Duration(milliseconds: 100),
    );
    expect(find.text(_name), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(_name), findsOneWidget);
    await pictures.give(tester, _url, size: const Size(500, 200));
    expect(find.text(_name), findsOneWidget);
    expect(_drawn, findsNothing);
  });

  testWidgets(
    "another episode keeps the logo, and another title has its name",
    (tester) async {
      final pictures = PagePictures();
      await _show(tester, pictures);
      await pictures.give(tester, _url, size: const Size(500, 200));
      await _show(tester, pictures, episode: 'S1 E4 · Thaw');
      expect(_drawn, findsOneWidget);
      await _show(tester, pictures, title: 'Glass Harbor');
      expect(_drawn, findsNothing);
      expect(find.text('Glass Harbor'), findsOneWidget);
    },
  );

  testWidgets('of a site with several sizes it asks for the one that the page '
      'has fetched', (tester) async {
    // The page's place was small, and this one is large.
    const small = LaunchLogo(url: _url, width: 180, shape: 2.5);
    final pictures = PagePictures();
    await _show(
      tester,
      pictures,
      device: DeviceClass.desktop,
      window: const Size(1440, 810),
      logo: small,
      resolver: const _Widths(),
    );
    expect(tester.getSize(_drawn).width, greaterThan(200));
    expect(pictures.asked, [_Widths.at(200)]);
  });

  testWidgets(
    'a long name has two lines where there is room for them, with the '
    'episode under it',
    (tester) async {
      const long = 'The Long Way Round the Lighthouse at Glass Harbor';
      for (final (device, window) in const [
        (DeviceClass.phone, Size(844, 390)),
        (DeviceClass.phone, Size(390, 844)),
        (DeviceClass.tablet, Size(834, 1194)),
        (DeviceClass.desktop, Size(1440, 810)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        await _show(
          tester,
          PagePictures(),
          device: device,
          window: window,
          title: long,
          logo: null,
        );
        final name = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byType(StartupTitle),
            matching: find.text(long, findRichText: true),
          ),
        );
        expect(name.didExceedMaxLines, isFalse, reason: '$window');
        expect(name.maxLines, 2, reason: '$window');
        expect(find.text(_episode), findsOneWidget, reason: '$window');
      }
    },
  );

  for (final (what, device, window) in const [
    ('a phone held sideways', DeviceClass.phone, Size(844, 390)),
    ('a small phone held sideways', DeviceClass.phone, Size(640, 360)),
    ('an upright phone', DeviceClass.phone, Size(390, 844)),
    ('a small upright phone', DeviceClass.phone, Size(320, 568)),
    ('a tablet', DeviceClass.tablet, Size(1194, 834)),
    ('an upright tablet', DeviceClass.tablet, Size(834, 1194)),
    ('a computer', DeviceClass.desktop, Size(1440, 810)),
    ('a small window', DeviceClass.desktop, Size(480, 270)),
    ('a TV', DeviceClass.tv, Size(960, 540)),
  ]) {
    testWidgets(
      '$what: a logo of any shape, or the name, lies on nothing else',
      (tester) async {
        for (final shape in [.8, 2.5, 7.0, null]) {
          for (final direction in TextDirection.values) {
            for (final textScale in [1.0, 2.0]) {
              await _show(
                tester,
                PagePictures(),
                device: device,
                window: window,
                logo: shape == null
                    ? null
                    : LaunchLogo(url: _url, width: 300, shape: shape),
                textScale: textScale,
                direction: direction,
              );
              final reason = '$shape, ${direction.name}, $textScale';
              expect(tester.takeException(), isNull, reason: reason);
              final name = find.textContaining(_name);
              final has = [
                ..._drawn.evaluate(),
                ...name.evaluate(),
              ].map((it) => it.renderObject! as RenderBox);
              if (textScale == 1 && window.shortestSide >= 320) {
                expect(has, hasLength(1), reason: reason);
              }
              for (final box in has) {
                final rect = box.localToGlobal(Offset.zero) & box.size;
                expect(
                  box.size.height,
                  greaterThanOrEqualTo(20),
                  reason: reason,
                );
                for (final other in [
                  find.byType(StartupRows),
                  find.byType(StartupWords),
                  find.byKey(PlayerKeys.startupBack),
                ]) {
                  for (final it in other.evaluate()) {
                    final at = tester.getRect(find.byWidget(it.widget));
                    expect(
                      rect.deflate(.5).overlaps(at),
                      isFalse,
                      reason: '$reason: $rect on $at',
                    );
                  }
                }
              }
              await tester.pumpWidget(const SizedBox());
            }
          }
        }
      },
    );
  }
}

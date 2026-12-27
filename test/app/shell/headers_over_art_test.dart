// What stands on the big picture of Home and of Explore, with the shell round it
// (the owner, 26 December 2026: no black rim round it, "handle it like YouTube
// does"): the app's name, the header's controls, the status, the chips and the
// hero's own words read by the ground under them alone. Measured by the pixels over
// plain white pictures, the worst there are: words 4.5:1, large ones and signs 3:1,
// in every window class, at 100 and 200 % text and in both directions.
//
// The kit's nf_hero_scrim_test measures the hero alone, with more words.
// Every title, genre and id is made up.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show
        BaseCacheManager,
        FileInfo,
        FileResponse,
        FileSource,
        MemoryCacheSystem;
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfHero;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbListItem;
import 'package:sky_test/drawn_contrast.dart' show DrawnWindow;
import 'package:sky_test/over_art.dart' show drawFine, readOverArt;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_feed.dart' show HomeFeedPhase;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_feed.dart'
    show ExploreHeroShown, ExploreTmdbSlide, exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../common/home/support/home_fakes.dart' show alphaBase;
import '../../features/explore/support/explore_fakes.dart';
import '../../features/home/support/home_screen_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';

/// Every picture is a plain white one.
final class _White extends Fake implements BaseCacheManager {
  _White._(this._answer);

  final FileInfo Function(String url) _answer;

  static Future<_White> make(WidgetTester tester) async {
    const size = Size(400, 225);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
        .drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFFFFF));
    final drawn = recorder.endRecording();
    final file = await tester.runAsync(() async {
      final picture = await drawn.toImage(400, 225);
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      final file = await MemoryCacheSystem().createFile('white.png');
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
      return file;
    });
    drawn.dispose();
    return _White._(
      (url) => FileInfo(file!, FileSource.Cache, DateTime.utc(2100), url),
    );
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.value(_answer(url));

  @override
  Future<void> removeFile(String key) async {}
}

/// The windows: each with its preset and its system bar.
const List<(FormFactorPreset, Size, double)> _windows = [
  (FormFactorPreset.phonePortrait, Size(390, 844), 47),
  (FormFactorPreset.phonePortrait, Size(360, 640), 24),
  (FormFactorPreset.phoneLandscape, Size(844, 390), 0),
  // Half of an upright phone's split screen, under the shell's pill.
  (FormFactorPreset.phoneLandscape, Size(390, 400), 0),
  (FormFactorPreset.tabletPortrait, Size(744, 1133), 24),
  (FormFactorPreset.tabletLandscape, Size(1194, 834), 24),
  (FormFactorPreset.desktop, Size(600, 480), 0),
  (FormFactorPreset.desktop, Size(1000, 600), 0),
  (FormFactorPreset.desktop, Size(1440, 900), 0),
];

List<Override> _pages(FailureReason? failure) => [
  for (final override in homeScreenOverrides(
    choice: HomeChosen(alphaBase.id),
    view: const AsyncData(HomeProviders([alphaBase])),
    feed: rowsFeed(
      phase: failure == null ? HomeFeedPhase.loaded : HomeFeedPhase.failed,
      failure: failure,
      checkHost: failure == FailureReason.needsCheck ? 'site.test' : null,
    ),
    continueWatching: const [],
  ))
    // The router harness gives its own.
    if (override.origin != appNavigatorProvider) override,
  exploreFeedProvider.overrideWith(
    () => FixedExploreFeed(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          filters: const ExploreFilters(
            genre: ExploreGenre('28', 'Made-up Action'),
            year: 2020,
            rating: 7,
          ),
          hero: ExploreHeroShown([
            for (var n = 1; n <= 3; n++)
              ExploreTmdbSlide(
                item: TmdbListItem(
                  kind: TmdbKind.movie,
                  id: n,
                  title: 'Made-up film $n',
                  backdropUrl: 'https://img.test/$n.png',
                  voteAverage: 7.5,
                ),
                genres: const ['Made-up drama', 'Made-up comedy'],
              ),
          ]),
          rows: {0: exploreTmdbRow(6)},
        ),
      ),
    ),
  ),
];

void main() {
  setUpAll(loadAppTestFonts);

  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  for (final (preset, size, bar) in _windows) {
    testWidgets(
      'in ${size.width.round()}x${size.height.round()} (${preset.name}) every word and sign over the big picture of Home and Explore reads on a plain white one',
      (tester) async {
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final pictures = await _White.make(tester);
        final bad = <String>[];
        for (final (direction, scale, location, failure) in const [
          (TextDirection.ltr, 1.0, '/home', FailureReason.offline),
          (TextDirection.ltr, 2.0, '/home', FailureReason.needsCheck),
          (TextDirection.rtl, 1.0, '/home', null),
          (TextDirection.ltr, 1.0, '/explore', null),
          (TextDirection.ltr, 2.0, '/explore', null),
          (TextDirection.rtl, 1.0, '/explore', null),
        ]) {
          final why = '$location at $scale, ${direction.name}';
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pumpRouterApp(
            tester,
            preset: preset,
            textDirection: direction,
            location: location,
            overrides: _pages(failure),
            pictures: pictures,
          );
          final top = FakeViewPadding(top: bar * preset.devicePixelRatio);
          tester.view
            ..physicalSize = size * preset.devicePixelRatio
            ..padding = top
            ..viewPadding = top;
          await tester.pump();
          await drawFine(tester);
          final fine = FakeViewPadding(top: bar * tester.view.devicePixelRatio);
          tester.view
            ..padding = fine
            ..viewPadding = fine;
          for (var round = 0; round < 6; round++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 250));
          }
          expect(tester.takeException(), isNull, reason: why);

          final hero = tester.getRect(find.byType(NfHero));
          // It is the white picture that is measured: seen between the words above
          // and those below, if not much of it in a window as low as a card.
          final drawn = await DrawnWindow.of(tester);
          final end = direction == TextDirection.ltr
              ? hero.right - 4
              : hero.left + 4;
          expect(
            [
              for (var part = .1; part < .8; part += .05)
                drawn.luminanceAt(Offset(end, hero.top + hero.height * part)),
            ].reduce(math.max),
            greaterThan(hero.height < 300 ? .05 : .3),
            reason: why,
          );
          final read = await readOverArt(
            tester,
            find.byType(AppShell),
            within: hero.deflate(1),
          );
          expect(read.length, greaterThan(4), reason: why);
          bad.addAll([
            for (final (:what, :has, :needs) in read)
              // The app's name is a logo: 3 : 1, as a sign.
              if (has < (what.startsWith('"SkyStream"') ? 3 : needs))
                '$why: $what: ${has.toStringAsFixed(2)} of $needs',
          ]);
        }
        expect(bad, isEmpty);
      },
    );
  }
}

/// The kit's hero over a rail, set up as the app sets up a TV, for the perf
/// suites: the kit's hero-and-rails screen (plan 3C, Ruling 3C-25), which the
/// kit idle and decode suites run, and 3B's calibration shows at 1080p (D7).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:nightfall/nightfall.dart'
    show
        InitialFocus,
        NfHero,
        NfHeroAction,
        NfHeroActionKind,
        NfHeroSlide,
        NfIcons;

import 'kit_rail_screen.dart' show kitPerfApp, kitPerfRail;

/// Where first focus lands on a [KitHeroRailsPerfScreen].
enum KitHeroRailsFocus {
  /// The rail's first card, `'perf-rail.0'`: the hero rotates above it.
  rail,

  /// The hero's art, `'perf-hero.art'`: focus shown in the hero pauses it, and
  /// it lands before anything of the rotation is armed, so the hero fetches
  /// its own backdrop alone (Ruling 3C-31), as TV Home's first focus does
  /// (D6).
  hero,
}

/// A TV screen of the kit's hero, `'perf-hero'`, over one rail,
/// `'perf-rail'`, with nothing else of the app: a `CustomScrollView` in
/// [kitPerfApp].
///
/// The hero has [slides] slides. Slide `i` is titled `'Slide <i>'` and shows
/// the backdrop at `<posterBaseUrl>/backdrop/<i>.png`, with no logo
/// or meta row. Its actions are Play, the primary one, and More info, an icon
/// action, which do nothing, and so does a press of the art: they are there
/// to take focus, on a TV the art alone, whose card has no button (plan 3S,
/// decision 6). A screen reader hears its place as `'<n> of <count>'`. It
/// has no queue, so each backdrop is decoded at the art's box alone, at
/// [backdropDecodeScale] of its drawn width: whole unless given, and TV-low's
/// ¾ in `cache_cap_test`, which measures TV-low's cap with the backdrops TV-low
/// shows (plan 3E's lever 2, Ruling 3E-24).
///
/// The rail is [kitPerfRail], of [posters] cards. First focus is on the rail's
/// first card or on the hero's art, as [focus] says.
///
/// On a TV's 960 × 540 dp the hero, 280 dp, and the rail, 240, fit in the
/// view, so the page never scrolls, and first focus on the rail leaves the
/// whole hero in view to rotate. Anything more on the page would have the
/// engine reveal the rail by scrolling, and a hero under half in view pauses
/// (plan 3C, Ruling 3C-5).
class KitHeroRailsPerfScreen extends StatelessWidget {
  const KitHeroRailsPerfScreen({
    super.key,
    required this.posterBaseUrl,
    required this.cacheManager,
    this.slides = 2,
    this.posters = 20,
    this.focus = KitHeroRailsFocus.rail,
    this.backdropDecodeScale = 1,
  });

  /// Where the posters and backdrops are served (`PosterServer.baseUrl`),
  /// with no slash at the end.
  final String posterBaseUrl;

  /// Fetches the posters and backdrops and keeps them on disk:
  /// `perfCacheManager` in the suites.
  final BaseCacheManager cacheManager;

  /// How many slides the hero has: as many backdrops as the server serves.
  final int slides;

  /// How many cards the rail has, all of which it shows.
  final int posters;

  /// Where first focus lands.
  final KitHeroRailsFocus focus;

  /// The fraction of its drawn width each backdrop of the hero decodes at
  /// (`NfHero.backdropDecodeScale`): 1, whole, unless given.
  final double backdropDecodeScale;

  @override
  Widget build(BuildContext context) => kitPerfApp(
    cacheManager: cacheManager,
    home: Scaffold(
      body: InitialFocus(
        stopId: switch (focus) {
          KitHeroRailsFocus.rail => 'perf-rail.0',
          KitHeroRailsFocus.hero => 'perf-hero.art',
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: NfHero(
                id: 'perf-hero',
                slides: [
                  for (var i = 0; i < slides; i++)
                    NfHeroSlide(
                      key: 'slide-$i',
                      title: 'Slide $i',
                      backdropUrl: '$posterBaseUrl/backdrop/$i.png',
                    ),
                ],
                positionLabel: (number, count) => '$number of $count',
                actionsFor: _actions,
                onOpen: (_) {},
                backdropDecodeScale: backdropDecodeScale,
              ),
            ),
            SliverToBoxAdapter(
              child: kitPerfRail(posterBaseUrl: posterBaseUrl, cards: posters),
            ),
          ],
        ),
      ),
    ),
  );

  /// Every slide's actions: Play and More info, doing nothing.
  static List<NfHeroAction> _actions(int slide) => [
    NfHeroAction(
      id: 'play',
      label: 'Play',
      onPressed: () {},
      kind: NfHeroActionKind.primary,
      icon: NfIcons.play,
    ),
    NfHeroAction(
      id: 'info',
      label: 'More info',
      onPressed: () {},
      kind: NfHeroActionKind.icon,
      icon: NfIcons.info,
    ),
  ];
}

/// The kit's rail on its own, set up as the app sets up a TV, for the perf
/// suites: one row of poster cards whose art comes from a `PosterServer`. And
/// the TV app shell it stands in, [kitPerfApp], which the kit's other perf
/// screens share.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, CacheManager, Config;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        FocusEngine,
        FormFactorScope,
        InitialFocus,
        InputModalityScope,
        NfArtwork,
        NfArtworkScope,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfScrollBehavior,
        NfTextScaling,
        NfTheme,
        PassThroughArtworkUrlResolver,
        nfAppShortcuts;

/// The disk cache of the kit suites' posters: a plain [CacheManager] of its
/// own, not the app's, so a suite measures the kit alone. Each kit suite
/// empties it before it measures, so every run starts from an empty disk cache.
final CacheManager perfCacheManager = CacheManager(
  Config('perf_posters', maxNrOfCacheObjects: 200),
);

/// A TV app of [home] and nothing else of the app, for the kit's perf screens.
///
/// It sets what the app's `MaterialApp.router` sets that the kit reads: the TV
/// theme, Nightfall's scroll behaviour, the app's shortcuts, and a theme that
/// never animates. Its builder puts the kit's scopes of the app's builder chain
/// around the navigator, in the app's order: the form factor of a TV, the text
/// scaling, the input modality of a TV, the focus engine, and artwork from
/// [cacheManager] with URLs passed through as they are. A screen that shows the
/// app's own words gives their [localizationsDelegates].
Widget kitPerfApp({
  required BaseCacheManager cacheManager,
  required Widget home,
  List<LocalizationsDelegate<Object?>>? localizationsDelegates,
}) => MaterialApp(
  localizationsDelegates: localizationsDelegates,
  theme: NfTheme.build(device: DeviceClass.tv),
  scrollBehavior: const NfScrollBehavior(),
  shortcuts: nfAppShortcuts(),
  themeAnimationStyle: AnimationStyle.noAnimation,
  builder: (context, navigator) => FormFactorScope(
    isTv: true,
    isDesktopOs: false,
    child: NfTextScaling(
      child: InputModalityScope(
        television: true,
        child: FocusEngine(
          child: NfArtworkScope(
            resolver: const PassThroughArtworkUrlResolver(),
            cacheManager: cacheManager,
            child: navigator!,
          ),
        ),
      ),
    ),
  ),
  home: home,
);

/// The kit perf screens' rail, `'perf-rail'`, of [cards] poster cards, all of
/// which it shows.
///
/// Card `i` has the stop id `perf-rail.<i>` and its place `i` in the row, and
/// shows the poster at `<posterBaseUrl>/poster/<i>.png`. Its tap does nothing,
/// and is there so that the card takes focus.
Widget kitPerfRail({required String posterBaseUrl, required int cards}) =>
    NfRail(
      id: 'perf-rail',
      title: 'Perf rail',
      itemCount: cards,
      maxItems: cards,
      art: NfRailArt.poster,
      itemBuilder: (context, i) => NfPosterCard(
        stopId: 'perf-rail.$i',
        order: i,
        onTap: () {},
        title: 'Title $i',
        artwork: NfArtwork.expand(
          url: '$posterBaseUrl/poster/$i.png',
          kind: ArtworkKind.poster,
        ),
      ),
    );

/// A TV screen of one `NfRail` of [cards] poster cards, the first focused, with
/// nothing else of the app: [kitPerfRail] in [kitPerfApp].
class KitRailPerfScreen extends StatelessWidget {
  const KitRailPerfScreen({
    super.key,
    required this.posterBaseUrl,
    required this.cacheManager,
    this.cards = 50,
  });

  /// Where the posters are served (`PosterServer.baseUrl`), with no slash at
  /// the end.
  final String posterBaseUrl;

  /// Fetches the posters and keeps them on disk: [perfCacheManager] in the
  /// suites.
  final BaseCacheManager cacheManager;

  /// How many cards the rail has, all of which it shows.
  final int cards;

  @override
  Widget build(BuildContext context) => kitPerfApp(
    cacheManager: cacheManager,
    home: Scaffold(
      body: InitialFocus(
        stopId: 'perf-rail.0',
        child: kitPerfRail(posterBaseUrl: posterBaseUrl, cards: cards),
      ),
    ),
  );
}

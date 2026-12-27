/// Explore's hero (plan 3F, Ruling 3F-16): the kit's `NfHero` over the shown
/// mode's slides, in a slot of one height in every state.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfHero,
        NfHeroAction,
        NfHeroActionKind,
        NfHeroSlide,
        NfIcons,
        NfPullFill,
        NfSkeleton;
import 'package:sky_core/sky_core.dart' show MultimediaContentType, TitleTarget;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/hero_held.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed_state.dart'
    show ExploreNoSlides;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/hero_backdrop_scale.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_hero_message.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The hero's focus group, `explore-hero`, and the prefix of its stops: the
/// art (`explore-hero.art`), the one stop on a TV (plan 3S, decision 6), and
/// elsewhere its one action (`explore-hero.info`), and on a large window
/// previous, next and the pause toggle (Rulings 3F-16 and 3F-19; plan 3S, Task
/// 3S-3). The screen's key rule enters it by this id, as it does the page's
/// other bands.
const String exploreHeroGroup = 'explore-hero';

/// The id of a slide's one action, More info: its stop is
/// `explore-hero.info`.
const String _infoId = 'info';

/// Explore's hero (Ruling 3F-16; R3-18, SRCH-24, SRCH-25): the shown mode's
/// slides, one at a time, over the kit's `NfHero`, whose frame, change,
/// rotation and pauses are the kit's own (D6; Rulings 3C-2, 3C-8 and 3C-9).
///
/// ## Its slot
///
/// [heightOf] high in every state, the kit's hero's own. While [hero] loads, a
/// static `NfSkeleton.box` fills it in the art's frame, the kit's rule
/// (`NfHero.artFrameOf`; Ruling 3F-72): from edge to edge, and on a TV the card.
/// With no slide a card there says why, with Retry or Clear where either helps
/// ([ExploreHeroMessage]; plan 3S, decision 15). So the page under the hero never
/// moves (OV3 rule 5).
///
/// Off a TV the header lies over the art's top, and so do the chips. The words
/// keep clear of it ([topInset]).
///
/// While the hero loads, on every device, a screen reader hears "Loading" on
/// the slot, in a live region, as on Home's hero's skeleton: the hero loads
/// on its own, apart from the rows (Ruling 3F-73).
///
/// ## Its slides
///
/// One for each of [hero]'s slides, in order, each known by its title alone,
/// the target's query without its name: a slide the title language renames
/// keeps its key, and the hero keeps it shown. Nothing is written over its title
/// or its logo (the owner, 26 December 2026). Its title and art are the view's:
/// - **TMDB's:** the title in en-US, the list's backdrop and the details'
///   logo;
/// - **Anime's:** the title in the title language, the mapping's fanart else
///   AniList's banner, and the mapping's clear logo;
/// - **an add-on's:** the title, the background else the poster, and the logo
///   that its catalog gives (plan 3S, decision 20).
///
/// Its meta row (plan 3S, H5) is the type's word, Movie, Series or Anime, its
/// genres, up to three, its year, and its rating: TMDB's vote average,
/// `toStringAsFixed(1)`, which the view gives above 0 alone, and never in Anime
/// mode (SRCH-24, R-SRCH-01). An add-on's title has no rating either, and the
/// add-on's name comes first: the other modes name no provider, as the header
/// names the source.
///
/// ## Its one action
///
/// More info, the primary button (SRCH-25), which a TV's card doesn't have
/// (plan 3S, decision 6): it, a tap on the art and OK on it open the slide's
/// title. There is no Play and no Bookmark (R3-18). Up on the art is [onUp],
/// the screen's: past the chips, to the header's Search (Ruling 3F-19; plan 3S,
/// decision 13). Down on a TV's card is left to the engine, and is the
/// screen's to hear round the hero, for its key rule (Ruling 3F-47, R1).
///
/// ## Its ask
///
/// It asks the controller's `wantHero` after its first frame, and again after
/// the frame when [feedGeneration] or [mode] changes, never in a build: the
/// feed sets an idle hero loading at once, and Riverpod refuses a provider's
/// change while the tree builds, in `didUpdateWidget` too (Rulings 3F-36 and
/// 3F-39, N9). One ask waits for each frame at most, and a hero gone by then
/// asks nothing. The feed leaves a hero that isn't idle as it is, so an ask
/// after a return or a rebuild costs nothing.
///
/// The mode's change asks too, so a switch between two modes at the same
/// generation still asks the new mode's hero: the ask doesn't rest on the
/// feed handing out every generation from one counter (Ruling 3F-72, M4).
///
/// ## Its slide, kept
///
/// The key of the slide shown is written to the page's storage at each
/// change, under `explore.<mode>.hero.slide`, each mode its own, and a hero
/// built again starts on that slide while its title is still there, else on
/// the first. The kit's hero is keyed by the mode, so the mode chosen starts
/// on its own slide.
///
/// ## How large its backdrops are
///
/// The hero decodes its backdrops, and their precache, at the fraction of
/// their drawn width that [heroBackdropScaleOf] gives for the device and the
/// slot, as Home's does: ¾ on TV-low (plan 3E's lever 2), and on a phone and a
/// tablet no wider than 1,280 and 1,920 pixels (plan 3S, decision 8).
///
/// ## The kit's, left to it
///
/// Previous, next and the pause toggle stand after the dashes on a large window;
/// a smaller one has the pause toggle alone. There is no queue, which is Home's:
/// the hero is given no `queueLabel` (plan 3S, decision 7; H10). Under Reduce
/// Motion and a screen reader the hero holds still, with no toggle. On a TV the
/// slot spans the page from the rail's edge ([ShellInsets]), as Home's hero does
/// (Ruling 3C-37), and the card lies a gutter in from its ends.
class ExploreHero extends ConsumerStatefulWidget {
  /// The hero of [mode], showing [hero], at the mode's [feedGeneration].
  const ExploreHero({
    super.key,
    required this.mode,
    required this.hero,
    required this.feedGeneration,
    this.topInset = 0,
    this.wordsAboveFoot = 0,
    this.smallWordsAboveFoot = 0,
    required this.onUp,
  });

  /// The mode shown: where the slide shown is kept.
  final ExploreMode mode;

  /// What the hero shows: loading, its slides, or none.
  final ExploreHeroView hero;

  /// The shown mode's feed generation (`ExplorePage.feedGeneration`): the hero
  /// asks again when it moves (Ruling 3F-36).
  final int feedGeneration;

  /// How far down the hero its words keep clear of what lies over its top: the
  /// header, and the chips while they show (`ExploreHeaderLayout.insetOf`).
  final double topInset;

  /// How far down the hero the large and the small words end that lie over it with no
  /// ground of their own (`ExploreHeaderLayout.wordsAboveFoot`).
  final double wordsAboveFoot;
  final double smallWordsAboveFoot;

  /// Up on the art: moves focus where the screen wants it, and says whether it
  /// did (Ruling 3F-19). False leaves the key to the focus engine.
  final bool Function() onUp;

  /// The hero's slot on the page of [context], in every state, with [topInset]
  /// of its top under the header and the chips: as high as the kit's hero.
  static double heightOf(BuildContext context, {double topInset = 0}) =>
      NfHero.heightOf(context, contentTopInset: topInset);

  @override
  ConsumerState<ExploreHero> createState() => _ExploreHeroState();
}

class _ExploreHeroState extends ConsumerState<ExploreHero> {
  /// Whether an ask waits for the end of the frame.
  bool _askDue = false;

  /// The slides, and what they were made from: the hero and the strings. Made
  /// again only when one of them changes, so a build that changes none hands the
  /// kit the same list.
  List<NfHeroSlide> _slides = const [];
  ExploreHeroView? _slidesHero;
  AppLocalizations? _slidesL10n;

  @override
  void initState() {
    super.initState();
    _askAfterFrame();
  }

  @override
  void didUpdateWidget(ExploreHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.feedGeneration != oldWidget.feedGeneration ||
        widget.mode != oldWidget.mode) {
      _askAfterFrame();
    }
  }

  /// Asks the shown mode's hero once this frame is done (Ruling 3F-36), as
  /// the grid page asks for a page: never in a build, where the feed's change
  /// would be refused. An ask already due is the one; a hero gone by then asks
  /// nothing.
  void _askAfterFrame() {
    if (_askDue) return;
    _askDue = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _askDue = false;
      if (!mounted) return;
      ref.read(exploreControllerProvider.notifier).wantHero();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hero = widget.hero;
    final l10n = AppLocalizations.of(context)!;
    final device = context.nf.device;
    final height = ExploreHero.heightOf(context, topInset: widget.topInset);
    final art = Size(MediaQuery.sizeOf(context).width, height);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // How large the backdrops decode, by the device's facts, through the one
    // rule both heroes read (Ruling 3F-16).
    final backdropScale = ref.watch(
      deviceFactsProvider.select(
        (facts) => heroBackdropScaleOf(
          facts,
          device: device,
          art: art,
          devicePixelRatio: pixelRatio,
        ),
      ),
    );
    final Widget body;
    if (hero.loading) {
      // While it loads, the slot says so once, as Home's hero does (Ruling
      // 3F-73).
      body = Semantics(
        container: true,
        liveRegion: true,
        label: l10n.loading,
        child: _HeroSkeleton(height: height),
      );
    } else if (hero.slides.isEmpty) {
      final controller = ref.read(exploreControllerProvider.notifier);
      body = ExploreHeroMessage(
        why: hero.noSlides ?? ExploreNoSlides.nothingHere,
        group: exploreHeroGroup,
        topInset: widget.topInset,
        onRetry: controller.retryHero,
        onClear: controller.clearFilters,
        onUp: widget.onUp,
      );
    } else {
      final slides = _slidesOf(l10n);
      body = NfHero(
        // Each mode's own, so the mode chosen starts on its kept slide.
        key: ValueKey<ExploreMode>(widget.mode),
        id: exploreHeroGroup,
        slides: slides,
        positionLabel: l10n.homeSlidePosition,
        actionsFor: (index) => _actionsOf(hero.slides[index], l10n),
        onOpen: (index) => _open(hero.slides[index]),
        onUp: widget.onUp,
        onSlideChanged: (index) => _remember(slides[index]),
        initialSlide: _storedSlide(slides),
        onPausedChanged: (isHeld) =>
            ref.read(heroHeldProvider.notifier).remember(isHeld: isHeld),
        initiallyPaused: ref.read(heroHeldProvider),
        pauseLabel: l10n.homePauseSlideshow,
        playLabel: l10n.homePlaySlideshow,
        previousLabel: l10n.homePreviousSlide,
        nextLabel: l10n.homeNextSlide,
        contentTopInset: widget.topInset,
        wordsAboveFoot: widget.wordsAboveFoot,
        smallWordsAboveFoot: widget.smallWordsAboveFoot,
        backdropDecodeScale: backdropScale,
      );
    }
    final slot = SizedBox(height: height, child: body);
    if (device != DeviceClass.tv) return slot;
    // A TV's band spans the page, which starts at the rail's edge (Ruling
    // 3C-37).
    return Padding(
      padding: EdgeInsetsDirectional.only(start: ShellInsets.of(context).start),
      child: slot,
    );
  }

  /// The slides of [ExploreHero.hero], in [l10n]'s words: see the class doc.
  List<NfHeroSlide> _slidesOf(AppLocalizations l10n) {
    final hero = widget.hero;
    if (identical(l10n, _slidesL10n) && hero == _slidesHero) return _slides;
    _slidesHero = hero;
    _slidesL10n = l10n;
    return _slides = List.unmodifiable([
      for (final slide in hero.slides)
        NfHeroSlide(
          key: _keyOf(slide.target),
          title: slide.title,
          backdropUrl: slide.backdropUrl,
          logoUrl: slide.logoUrl,
          type: _typeWordOf(slide.type, l10n),
          genres: slide.genres.isEmpty ? null : slide.genres.join(' · '),
          year: slide.year?.toString(),
          rating: slide.rating?.toStringAsFixed(1),
          provider: slide.provider,
        ),
    ]);
  }

  /// The one action of [slide]: More info, the primary button, which opens
  /// its title (SRCH-25).
  List<NfHeroAction> _actionsOf(
    ExploreSlideView slide,
    AppLocalizations l10n,
  ) => [
    NfHeroAction(
      id: _infoId,
      label: l10n.homeMoreInfo,
      kind: NfHeroActionKind.primary,
      icon: NfIcons.info,
      onPressed: () => _open(slide),
    ),
  ];

  /// Opens [slide]'s title page.
  void _open(ExploreSlideView slide) => unawaited(
    ref
        .read(exploreControllerProvider.notifier)
        .open(
          TitleSeed(
            BrowseItem(
              title: slide.title,
              target: slide.target,
              backdropUrl: slide.backdropUrl,
              logoUrl: slide.logoUrl,
              type: slide.type,
              year: slide.year,
              score: slide.rating,
            ),
          ),
        ),
  );

  /// Where the page's storage keeps the key of the slide shown: each mode
  /// its own (Ruling 3F-16).
  String get _slideStorage => 'explore.${widget.mode.name}.hero.slide';

  /// Writes the key of [slide], which the hero now shows, to the page's
  /// storage.
  void _remember(NfHeroSlide slide) =>
      PageStorage.maybeOf(context)
          ?.writeState(context, slide.key, identifier: _slideStorage);

  /// The index among [slides] of the slide the page's storage keeps for the
  /// mode, else 0: where a hero built again starts.
  int _storedSlide(List<NfHeroSlide> slides) {
    final key = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _slideStorage);
    if (key is! String) return 0;
    final at = slides.indexWhere((slide) => slide.key == key);
    return at < 0 ? 0 : at;
  }
}

/// The skeleton that fills the hero's slot, [height] high, while it loads
/// (Ruling 3F-16): a static `NfSkeleton.box` in the kit's frame (Ruling 3C-8),
/// drawn by the kit's own rule, [NfHero.artFrameOf] (Ruling 3F-72). The box
/// itself is no stop and a screen reader skips it; its slot says that the hero
/// loads (Ruling 3F-73).
class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton({required this.height});

  /// The slot's height, [ExploreHero.heightOf].
  final double height;

  @override
  Widget build(BuildContext context) {
    final (:inset, :radius) = NfHero.artFrameOf(context);
    final box = NfSkeleton.box(
      width: double.infinity,
      height: height,
      radius: radius,
    );
    if (inset == 0) return NfPullFill(child: box);
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: inset),
      child: box,
    );
  }
}

/// A slide's key: its title's identity, [target]'s query without its name,
/// the same whatever the title language calls it.
String _keyOf(TitleTarget target) =>
    Uri(queryParameters: target.toQuery()..remove('name')).query;

/// The word of [type] in the meta row, Movie, Series or Anime (Ruling 3F-20),
/// or none for any other, as an add-on's channel has.
String? _typeWordOf(MultimediaContentType type, AppLocalizations l10n) =>
    switch (type) {
      MultimediaContentType.movie => l10n.movie,
      MultimediaContentType.series => l10n.series,
      MultimediaContentType.anime => l10n.anime,
      MultimediaContentType.livestream || MultimediaContentType.other => null,
    };

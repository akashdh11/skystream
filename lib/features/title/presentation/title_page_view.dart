import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureType;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show OverflowBoxFit, RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show Material, MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NavChrome,
        NfArtGround,
        NfButtonSize,
        NfChip,
        NfContext,
        NfFactsRow,
        NfFitLine,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfOverArt,
        NfPageHeader,
        NfPageHeaderPart,
        NfTintedGround,
        NfTitleBackdrop,
        NfTitleGround,
        NfTokens,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        ProviderTitle,
        StremioTitle,
        TmdbKind,
        TmdbTitle;
import 'package:skystream/common/widgets/bar_ground.dart';
import 'package:skystream/common/widgets/text_size.dart' show buttonHeightOf;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, ProviderOrigin, titleServiceProvider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/features/title/application/title_addition.dart'
    show TitleAddition;
import 'package:skystream/features/title/application/title_first.dart'
    show TitleFirst;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shelf.dart'
    show TitleShelfState;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart' show PlayThis;
import 'package:skystream/features/title/domain/title_extras.dart' show castOf;
import 'package:skystream/features/title/presentation/download_control.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show episodeStops;
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/scroll_place.dart';
import 'package:skystream/features/title/presentation/title_actions.dart';
import 'package:skystream/features/title/presentation/title_airing.dart';
import 'package:skystream/features/title/presentation/title_art.dart';
import 'package:skystream/features/title/presentation/title_aside.dart';
import 'package:skystream/features/title/presentation/title_detail_words.dart'
    show creditsOfTitle;
import 'package:skystream/features/title/presentation/title_direct_links.dart';
import 'package:skystream/features/title/presentation/title_extras_view.dart';
import 'package:skystream/features/title/presentation/title_find_actions.dart';
import 'package:skystream/features/title/presentation/title_hero.dart';
import 'package:skystream/features/title/presentation/title_section.dart'
    show TitleRowSizes;
import 'package:skystream/features/title/presentation/title_layouts.dart';
import 'package:skystream/features/title/presentation/title_sources_section.dart';
import 'package:skystream/features/title/presentation/title_states.dart';
import 'package:skystream/features/title/presentation/title_synopsis.dart';
import 'package:skystream/features/title/presentation/title_tint.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stops of Back, and of Bookmark beside it.
const String _backStop = 'title-back';
const String _barBookmarkStop = 'title-bar-bookmark';

/// The groups of the story and of the episodes beside it.
const String _storyGroup = 'title-story';
const String _paneGroup = 'title-pane';

/// Round the episodes' panel in a low window: how far it stands from the top and
/// the foot.
const double _panelMargin = 14;

/// How wide a wide window's picture is at the most: hardly one is sharp beyond
/// that.
const double _widestPicture = 2560;

/// The title page off a TV, in a window of any size ([TitleLayout]; plan 4B,
/// 4B-R4 and Tasks 4B-4, 4B-5 and 4B-7).
///
/// ## One column
///
/// The title's picture runs across the top, behind the status bar, with its
/// name and facts on it ([TitleHero]), then Play, which says how far the person
/// is, and Bookmark ([TitleActions]), who has it ([TitleSourcesSection]),
/// when the next episode airs ([TitleAiring]), what it is about
/// ([TitleSynopsis]), and [seasons] and [episodes]. A part with nothing to
/// say takes no room. All of it that the page's card knew stands from the first
/// frame, and stays where it is: what the title adds comes into the places kept
/// for it, and all that stands under the actions in one frame (4B-R3). Nothing
/// fades in.
///
/// A TMDB or an AniList title has "Find sources" among its buttons
/// ([TitleFindActions]), and after its sources what stands for its direct links
/// ([TitleDirectLinks]).
///
/// ## Two panes, and a wide page
///
/// The same parts, in the same order, but for who has the title: that comes after
/// what it is about, which stays beside the picture, and before when the next
/// episode airs, which nobody knows until the title is here. The picture lies
/// behind the page, down to the foot of the buttons, and goes away with the story
/// ([NfTitleBackdrop]). In two panes the episodes stand beside the story, with a
/// scroll of their own under their seasons; in a low window they are a panel. On
/// the wide page they follow the story, over the full width.
///
/// A window that is turned or dragged from one to another keeps every part: an
/// open text, a press that waits, what has the focus, and the first episode in
/// view, which comes to the top of the list, or under the page's bar. While the
/// list is at its start, the story stays where it was.
///
/// ## The header
///
/// Back floats over the story and stays while that scrolls, where the opening
/// page and the player have it too (`NfSizes.barMiddle`). Once the title's name
/// has gone under it, that name and Bookmark stand beside it on the page's own
/// colour, until the name is back (4B-R5). The header takes no room in the scroll,
/// so what gets the focus is never scrolled to lie under it. Its stops are
/// `title-back` and `title-bar-bookmark`.
///
/// ## Without a title
///
/// Whatever becomes of the load, what is known of the title stays. Without a
/// title there is no Play and no grey place, and [notice] says why, and what can
/// be done, where the episodes would be ([TitleSlot]; 4B-R11).
///
/// ## Keys
///
/// The end arrow goes from the story into the episodes, to the one last there or
/// the one Play plays, and the start arrow from them to where the person came
/// from. Page Up and Page Down scroll the pane that has the focus, else the
/// episodes'.
class TitlePageView extends ConsumerStatefulWidget {
  const TitlePageView({
    super.key,
    required this.page,
    required this.load,
    required this.known,
    required this.note,
    this.noteOffer,
    this.saved,
    required this.notice,
    required this.hasEpisodes,
    required this.onPlay,
    required this.onOffer,
    required this.seasons,
    required this.episodes,
    this.sources,
    this.first,
    this.links,
    this.onFind,
    this.dock,
  });

  final TitlePageKey page;

  final TitleViewState load;

  /// The title of [load], and while that loads it again, or failed to, the title
  /// as it was. Null when it has never loaded.
  final LoadedTitle? known;

  /// Why the title has nothing to play, or null.
  final String? note;

  /// What can be done about [note], or null.
  final TitleOffer? noteOffer;

  /// What the page says under its buttons while the title stands in as it was saved
  /// ([savedNoticeOf]), or null.
  final TitleNotice? saved;

  /// Why there is no title, or nothing in it, or null.
  final TitleNotice? notice;

  /// Whether the title has episodes, or will have them by what is known.
  final bool hasEpisodes;

  final VoidCallback onPlay;
  final ValueChanged<TitleOffer> onOffer;

  /// The title's seasons, as wide as the page, or null for none. In one column
  /// they may have their posters.
  final Widget Function({required bool isInColumn})? seasons;

  /// The title's episodes, a sliver, or null when it lists none.
  final Widget? episodes;

  /// Names the section of the title's sources, or null for a title without one.
  final GlobalKey<TitleSourcesSectionState>? sources;

  /// Which main buttons such a title or one of Stremio's has, or null until that
  /// is known: nothing stands under its facts until then, since all of it would
  /// move (`titleFirst`).
  final TitleFirst? first;

  /// What stands for its direct links, given whether that is beside its sources.
  final TitleDirectLinks Function({required bool isBeside})? links;

  /// Find sources was pressed.
  final VoidCallback? onFind;

  /// What is docked at the page's bottom, under all that scrolls, or null. Where
  /// it has no height the page is as without it.
  final Widget? dock;

  @override
  ConsumerState<TitlePageView> createState() => _TitlePageViewState();
}

class _TitlePageViewState extends ConsumerState<TitlePageView> {
  /// The hero's name, whose place the header asks.
  final _nameKey = GlobalKey();

  // The parts that another layout has elsewhere.
  final _artKey = GlobalKey();
  final _seasonsKey = GlobalKey();
  final _episodesKey = GlobalKey();
  final _slotKey = GlobalKey();
  final _textKey = GlobalKey();

  /// The story's scroll beside the episodes. Else it has the route's own, which
  /// the page keys and a tap on the status bar scroll.
  final _story = ScrollController();

  TitleLayout? _layout;

  /// Whether nothing stood under the page's notice when that came: it is in the middle
  /// of what is left of the page then, and stays there when TMDB sends a part of the
  /// title that goes under it. Null while there is no notice.
  bool? _isNoticeLast;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lay();
  }

  @override
  void didUpdateWidget(TitlePageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hasEpisodes != widget.hasEpisodes) _lay();
  }

  @override
  void dispose() {
    _story.dispose();
    super.dispose();
  }

  void _lay() {
    final was = _layout?.shape;
    final now = _layout = TitleLayout.of(
      MediaQuery.sizeOf(context),
      hasEpisodes: widget.hasEpisodes,
      gutter: context.nf.spacing.gutter,
      safe: _safeSides(context),
      fold: _foldOf(context),
      textScale: _textScaleOf(context),
    );
    if (was == null || was == now.shape) return;
    if (now.shape == TitleShape.panes && _isAmongEpisodes) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_story.hasClients) _story.jumpTo(0);
      });
    }
    _keepFocus();
  }

  /// Whether the page, as it was laid out last, is scrolled to its episodes.
  bool get _isAmongEpisodes {
    final list = _episodesKey.currentContext?.findRenderObject();
    return list is RenderSliver && list.constraints.scrollOffset > 0;
  }

  /// The window has another layout now: what has the focus keeps it there, by
  /// its stop, which has the same name in both. An episode may take a frame or
  /// two to be built where it is now.
  void _keepFocus() {
    if (!focusShowsIn<_TitlePageViewState>(this)) return;
    final had = stopIdOf(FocusManager.instance.primaryFocus);
    if (had == null) return;
    final engine = FocusEngine.of(context);
    void put(int tries) => afterFrameFocus(() {
      if (!mounted ||
          stopIdOf(FocusManager.instance.primaryFocus) == had ||
          engine.focusStop(widget.page.routeKey, had) ||
          tries == 1) {
        return;
      }
      put(tries - 1);
    }, requestFrame: true);
    put(3);
  }

  @override
  Widget build(BuildContext context) {
    final TitlePageView(:load, :notice, :known) = widget;
    final isLoading = load is! TitleLoaded && notice == null;
    final card = load.seed?.item, item = known?.item;
    final hasPoster = _layout!.sizes == TitleSizes.narrow;
    return FirstPicture(
      titleArtOf(card, item, isLoading: isLoading, hasPoster: hasPoster),
      isLoading: isLoading,
      builder: (picture, onFailed) => FirstPicture(
        hasPoster ? titlePostersOf(card, item) : const [],
        isLoading: isLoading,
        builder: (poster, onPosterFailed) => TitleTint(
          // The poster's own, once it is known that no picture lies over it.
          picture: picture ?? (isLoading && item == null ? null : poster),
          builder: (ground, onShown) => _buildOver(
            picture,
            onFailed,
            ground,
            onShown,
            poster: poster,
            onPosterFailed: onPosterFailed,
          ),
        ),
      ),
    );
  }

  /// Whether TMDB may still send the people of [title], a provider's, which stand
  /// beside its text in a very wide window: it came without any, there is a key, and
  /// neither it nor its extension is for adults.
  bool _mayGetPeople(LoadedTitle? title) =>
      title != null &&
      title.origin is ProviderOrigin &&
      castOf(title.item.cast, roleOf: (_) => null).isEmpty &&
      TitleAddition.mayCome(title) &&
      ref.watch(titleServiceProvider).mayAdd &&
      !ref.watch(widget.page.addition.select((added) => added.isRefused));

  /// The page over the title's [picture], or null for none, and over the soft colour
  /// of it or of the [poster] beside a phone's words, [ground]. Either has failed once
  /// [onFailed] or [onPosterFailed] is told, and is there once [onShown] is.
  Widget _buildOver(
    TitlePicture? picture,
    VoidCallback onFailed,
    ValueListenable<Color> ground,
    void Function(TitlePicture picture, Size size) onShown, {
    required TitlePicture? poster,
    required VoidCallback onPosterFailed,
  }) {
    final TitlePageView(:page, :load, :note, :notice, :seasons, :episodes) =
        widget;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final layout = _layout!;
    final TitleLayout(:shape, :sizes) = layout;
    final isPanes = shape == TitleShape.panes;
    final title = widget.known;
    final item = title?.item;
    final name = load.name ?? item?.title;
    final isLoading = load is! TitleLoaded && notice == null;
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    final foot = spacing.s24 + safe.bottom;
    final free = _safeSides(context);
    final sides = EdgeInsetsDirectional.only(
      start: free.start,
      end: isPanes ? 0 : free.end,
    );
    final gutter = sides.add(
      EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
    ) as EdgeInsetsDirectional;
    final clearTop = _headerFootOf(context) + spacing.s8;
    final route = PrimaryScrollController.maybeOf(context) ?? _story;
    final scroll = isPanes ? _story : route;
    final isPoster = picture?.kind == ArtworkKind.poster;
    final isOnArt =
        picture != null && _isUnderBack(context, isPoster: isPoster);
    final art = picture == null
        ? null
        : TitleArt(
            picture,
            // It stays the one it is when what is round it changes, as in a window
            // that is turned or dragged: another would come anew, out of grey.
            key: _artKey,
            page: page,
            onFailed: onFailed,
            onShown: onShown,
          );

    // How far down the page the picture goes that its colour lies under.
    final groundFoot = shape == TitleShape.column
        ? TitleHero.placesOf(context, layout, gutter).artHeight
        : _pictureFootOf(context);
    // What lies on that colour, and not on the picture.
    Widget onGround(Widget child) => NfTintedGround(child: child);

    final isFound = widget.sources != null;
    final isUndecided =
        widget.first == null && (isFound || page.target is StremioTitle);
    // Such a title's page says over its sources why there is nothing to tell.
    final hasNotice = isFound && item == null && notice != null;

    // In one column whoever has such a title comes before what it is about.
    final isTextUnder = isFound && shape == TitleShape.column;
    // Over them it would push them down as it comes.
    final isAiringUnder = isFound && !isTextUnder;
    final airing = item == null
        ? null
        : Padding(
            padding: gutter,
            child: TitleAiring(
              sent: item.nextAiring,
              sizes: sizes,
              gap: spacing.s24,
            ),
          );
    final hasCredits = page.target is! ProviderTitle;
    final aboutWidth = layout.aboutWidth;
    final aboutGutter = aboutWidth == null
        ? gutter
        : EdgeInsetsDirectional.only(start: gutter.start, end: spacing.gutter);
    // Beside it there may be more than in it.
    final textHeight = math.max(
      SynopsisSkeleton.heightOf(context, sizes, hasCredits: hasCredits),
      aboutWidth == null
          ? 0.0
          : TitleAside.placeOf(context, hasVoices: page.target is AniListTitle),
    );
    final text = isUndecided
        ? null
        : item != null
        ? ConstrainedBox(
            // Never lower than the grey shapes were, where sources stand under
            // them that a finger may be on its way to, or where TMDB may still
            // send who stands beside them. A provider's waits for nobody, but keeps
            // the room the grey shapes had where it may still send them.
            constraints: BoxConstraints(
              minHeight:
                  isAiringUnder ||
                      aboutWidth != null &&
                          (page.target is StremioTitle || _mayGetPeople(title))
                  ? spacing.s24 + textHeight
                  : 0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isAiringUnder) ?airing,
                SizedBox(height: spacing.s24),
                TitleSynopsis(
                  key: _textKey,
                  item: item,
                  sizes: sizes,
                  gutter: aboutGutter,
                  textWidth: aboutWidth ?? TitleSynopsis.plainWidth,
                  credits: title == null
                      ? const []
                      : creditsOfTitle(title, AppLocalizations.of(context)!),
                ),
              ],
            ),
          )
        : isLoading || hasNotice
        ? Padding(
            padding: gutter.add(EdgeInsets.only(top: spacing.s24)),
            child: isFound
                ? TitleTextPlace(
                    notice: notice,
                    height: textHeight,
                    onOffer: widget.onOffer,
                    child: SynopsisSkeleton(
                      sizes: sizes,
                      hasCredits: hasCredits,
                      textWidth: aboutWidth ?? TitleSynopsis.plainWidth,
                    ),
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(minHeight: textHeight),
                    child: SynopsisSkeleton(
                      sizes: sizes,
                      hasCredits: hasCredits,
                      textWidth: aboutWidth ?? TitleSynopsis.plainWidth,
                    ),
                  ),
          )
        : null;

    // Only the line of buttons goes on past the words, up to a poster that stands
    // beside them.
    Widget inWords(Widget child) => Padding(
      padding: EdgeInsetsDirectional.only(end: layout.spareWidth),
      child: child,
    );
    final spare = isPoster && aboutWidth != null
        ? (aboutWidth + spacing.gutter - spacing.s16 - layout.wordsWidth).clamp(
            0.0,
            layout.spareWidth,
          )
        : layout.spareWidth;
    // Where a list of episodes may still come beside the story, it brings a gutter,
    // and the buttons keep to what is left of the words then.
    final isSpareKept =
        layout.isBroad ||
        switch (page.target) {
          TmdbTitle(:final kind) => kind == TmdbKind.movie,
          StremioTitle(:final type) => type == 'movie',
          _ => false,
        };
    final buttonsSpare = isSpareKept || layout.spareWidth == 0
        ? spare
        : spare +
              math.max(
                0,
                layout.wordsWidth - (layout.storyWidth - gutter.horizontal),
              );
    Widget upToPoster(Widget child) => Padding(
      padding: EdgeInsetsDirectional.only(end: layout.spareWidth - spare),
      child: child,
    );

    // What there is to play, or what stands in its place.
    final hasSlot = isLoading || notice != null && !hasNotice;
    final hasExtras =
        title != null &&
        (TitleExtrasView.hasAny(title, page) ||
            // A provider's title can have nothing but what TMDB adds.
            title.origin is ProviderOrigin &&
                ref.watch(
                  page.addition.select(
                    (added) => added.addition?.hasParts ?? false,
                  ),
                ));
    _isNoticeLast = !hasSlot || notice == null
        ? null
        : _isNoticeLast ?? !hasExtras;
    final list = hasSlot
        ? TitleSlot(
            key: _slotKey,
            page: page,
            load: load,
            notice: notice,
            gutter: EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
            foot: foot,
            hasSeasonTiles: shape == TitleShape.column,
            isLast: isPanes || (_isNoticeLast ?? !hasExtras),
            onOffer: widget.onOffer,
          )
        : episodes == null
        ? null
        : KeyedSubtree(key: _episodesKey, child: episodes);
    final chips = seasons == null || hasSlot
        ? null
        : KeyedSubtree(
            key: _seasonsKey,
            child: seasons(isInColumn: shape == TitleShape.column),
          );

    final story = CustomScrollView(
      controller: scroll,
      slivers: [
        _PageHeader(
          page: page,
          name: name,
          nameKey: _nameKey,
          top: safe.top,
          sides: sides,
          isOnArt: isOnArt,
          ground: ground,
          groundFoot: groundFoot,
        ),
        SliverToBoxAdapter(
          key: const ValueKey<String>('title-hero'),
          child: TitleHero(
            target: page.target,
            name: name,
            nameKey: _nameKey,
            card: load.seed?.item,
            title: title,
            isLoading: isLoading,
            layout: layout,
            art: shape == TitleShape.column ? art : null,
            poster: poster,
            onPosterFailed: onPosterFailed,
            onPosterShown: onShown,
            onLogoShown: (logo) =>
                ref.read(page.launch.notifier).namesWith(logo),
            ground: ground,
            isOnArt: isOnArt,
            gutter: gutter,
            clearTop: clearTop,
            story: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isUndecided)
                  NfTintedGround(
                    // An upright phone's buttons stand under its picture, and in
                    // every other window on it.
                    isOn: sizes == TitleSizes.narrow,
                    child: Padding(
                      padding: gutter,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.first case final first?
                              when isFound || first.hasPlay || first.hasFind)
                            upToPoster(
                              TitleFindActions(
                                page: page,
                                sizes: sizes,
                                spare: buttonsSpare,
                                isSpareKept: isSpareKept,
                                first: first,
                                onPlay: widget.onPlay,
                                onFind: widget.onFind!,
                              ),
                            )
                          else ...[
                            upToPoster(
                              TitleActions(
                                page: page,
                                sizes: sizes,
                                spare: buttonsSpare,
                                isSpareKept: isSpareKept,
                                isComingSoon: item?.comingSoon ?? false,
                                note: note,
                                noteOffer: widget.noteOffer,
                                onOffer: widget.onOffer,
                                // Without its own add-on, and with nobody else, a
                                // Stremio title has none.
                                canPlay:
                                    widget.first == null &&
                                    (load is TitleLoaded || isLoading),
                                onPlay: widget.onPlay,
                              ),
                            ),
                            TitleDownloadLine(page: page, sizes: sizes),
                          ],
                          if (widget.saved case final saved?)
                            inWords(
                              Padding(
                                padding: EdgeInsets.only(top: spacing.s12),
                                child: TitleTextPlace(
                                  notice: saved,
                                  height: 0,
                                  onOffer: widget.onOffer,
                                  child: const SizedBox.shrink(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (!isTextUnder && aboutWidth == null && text != null)
                  onGround(inWords(text)),
              ],
            ),
          ),
        ),
        if (aboutWidth != null && text != null)
          SliverToBoxAdapter(
            key: const ValueKey<String>('title-about'),
            child: onGround(
              _beside(
                context,
                text,
                textEnd: gutter.start + aboutWidth,
                aside: title == null
                    ? null
                    : Padding(
                        padding: EdgeInsets.only(top: spacing.s24),
                        child: TitleAside(
                          page: page,
                          title: title,
                          end: free.end,
                        ),
                      ),
              ),
            ),
          ),
        if (widget.sources case final key? when widget.first?.hasFind ?? false)
          onGround(
            TitleSourcesSection(
              key: key,
              page: page,
              inset: sides,
              between: spacing.s24,
              onExtensions: () => widget.onOffer(TitleOffer.extensions),
              links: widget.links?.call(isBeside: layout.isBroad),
              isOverText: isTextUnder,
            ),
          ),
        if (isTextUnder && text != null)
          SliverToBoxAdapter(child: onGround(text)),
        if (isAiringUnder && !isUndecided && airing != null)
          SliverToBoxAdapter(child: onGround(airing)),
        if (!isPanes && !isUndecided) ...[
          if (chips != null)
            SliverPadding(
              padding: sides.add(
                EdgeInsets.only(top: spacing.s24, bottom: spacing.s12),
              ),
              sliver: SliverToBoxAdapter(child: onGround(chips)),
            )
          else if (list != null && !hasSlot)
            SliverToBoxAdapter(child: SizedBox(height: spacing.s24)),
          if (list != null)
            SliverPadding(padding: sides, sliver: onGround(list)),
        ],
        if (hasExtras)
          onGround(
            TitleExtrasView(
              page: page,
              title: title,
              sizes: TitleRowSizes.of(layout),
              inset: sides,
              isBroad: layout.isBroad,
              hasAside: aboutWidth != null,
            ),
          ),
        if (isPanes || !hasSlot || hasExtras)
          SliverToBoxAdapter(child: SizedBox(height: foot)),
      ],
    );

    return Material(
      color: tokens.colors.base,
      child: Stack(
        children: [
          if (picture != null || poster != null)
            Positioned.fill(
              key: const ValueKey<String>('title-ground'),
              child: NfTitleGround(
                color: ground,
                foot: groundFoot,
                scroll: scroll,
              ),
            ),
          if (shape != TitleShape.column && art != null)
            Positioned.fill(
              key: const ValueKey<String>('title-backdrop'),
              child: shape == TitleShape.wide
                  ? _pictureBeside(
                      context,
                      name,
                      art,
                      ground,
                      scroll,
                      clearTop: clearTop,
                      isPoster: isPoster,
                    )
                  : _pictureUnder(
                      context,
                      name,
                      art,
                      ground,
                      scroll,
                      clearTop: clearTop,
                    ),
            ),
          Positioned.fill(
            key: const ValueKey<String>('title-over'),
            child: FocusGroup(
              id: 'title-page',
              kind: FocusGroupKind.list,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: FocusGroup(
                      id: 'title-body',
                      kind: isPanes ? FocusGroupKind.band : FocusGroupKind.list,
                      order: 0,
                      child: Stack(
                        children: [
                          PositionedDirectional(
                            key: const ValueKey<String>(_storyGroup),
                            start: 0,
                            end: isPanes ? null : 0,
                            top: 0,
                            bottom: 0,
                            width: isPanes ? layout.storyWidth : null,
                            child: FocusGroup(
                              id: _storyGroup,
                              kind: FocusGroupKind.list,
                              entry: FocusEntry.remembered,
                              order: 0,
                              child: story,
                            ),
                          ),
                          if (isPanes)
                            PositionedDirectional(
                              key: const ValueKey<String>(_paneGroup),
                              start: layout.paneStart,
                              end: 0,
                              top: 0,
                              bottom: 0,
                              child: onGround(
                                _EpisodesPane(
                                  page: page,
                                  isPanel: sizes == TitleSizes.low,
                                  top: safe.top,
                                  end: free.end,
                                  seasons: chips,
                                  scroll: route,
                                  episodes: list,
                                  foot: hasSlot ? 0 : foot,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  ?widget.dock,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// How far down the page its picture goes: the big buttons stand on its foot, as
  /// on Home's, and what follows them has the page's own black.
  double _pictureFootOf(BuildContext context) {
    final spacing = context.nf.spacing;
    final buttons = buttonHeightOf(context, NfButtonSize.l);
    return _layout!.factsFoot + spacing.s24 + buttons + spacing.s24;
  }

  /// Whether the title's picture lies under Back, and not beside it: a poster beside
  /// the text doesn't, nor does a picture at the end of a window that is much wider.
  bool _isUnderBack(BuildContext context, {required bool isPoster}) {
    final layout = _layout!;
    return layout.shape != TitleShape.wide ||
        !(isPoster && layout.aboutWidth != null) &&
            MediaQuery.sizeOf(context).width - _widestPicture <=
                _barSideOf(context);
  }

  /// The title's picture on a wide page. It lies at the page's end where the window
  /// is wider than it. Where something stands beside the text, a poster stands as
  /// it is over that, beside the name, the facts and the buttons.
  Widget _pictureBeside(
    BuildContext context,
    String? name,
    Widget art,
    ValueListenable<Color> ground,
    ScrollController scroll, {
    required double clearTop,
    required bool isPoster,
  }) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final layout = _layout!;
    final free = _safeSides(context);
    final foot = _pictureFootOf(context);
    if (layout.aboutWidth case final aboutWidth? when isPoster) {
      final high = math.max(0.0, foot - spacing.s24 - clearTop);
      return NfTitleBackdrop.aside(
        art: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radii.card),
          child: art,
        ),
        size: Size(high * 2 / 3, high),
        scroll: scroll,
        start: free.start + 2 * spacing.gutter + aboutWidth,
        top: clearTop,
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final across = math.min(width, _widestPicture);
    final (:nameTop, :factsTop) = _wordsOf(context, name, clearTop);
    return NfTitleBackdrop.beside(
      art: art,
      size: Size(across, foot),
      scroll: scroll,
      ground: ground,
      start: width - across,
      nameTop: nameTop,
      factsTop: factsTop,
      wordsEnd: free.start + spacing.gutter + layout.wordsWidth,
      bar: MediaQuery.viewPaddingOf(context).top,
    );
  }

  /// Where the words on the picture begin: the name as if it had two lines, or
  /// what [name] has if that is more, but nowhere over [clearTop]; and the facts,
  /// which a name without room over them pushes down.
  ({double nameTop, double factsTop}) _wordsOf(
    BuildContext context,
    String? name,
    double clearTop,
  ) {
    final layout = _layout!;
    final factsTop = layout.factsFoot - NfFactsRow.lineHeightOf(context);
    final high = math.max(
      2 * TitleHero.nameLineOf(context, layout.sizes),
      name == null
          ? 0.0
          : TitleHero.nameHeightOf(context, name, layout, clearTop: clearTop),
    );
    return (
      nameTop: math.max(clearTop, factsTop - context.nf.spacing.s12 - high),
      factsTop: factsTop,
    );
  }

  /// The title's picture behind the story of a page in two panes.
  Widget _pictureUnder(
    BuildContext context,
    String? name,
    Widget art,
    ValueListenable<Color> ground,
    ScrollController scroll, {
    required double clearTop,
  }) {
    final (:nameTop, :factsTop) = _wordsOf(context, name, clearTop);
    return NfTitleBackdrop.under(
      art: art,
      size: Size(
        _layout!.storyWidth,
        math.min(MediaQuery.sizeOf(context).height, _pictureFootOf(context)),
      ),
      scroll: scroll,
      ground: ground,
      nameTop: nameTop,
      factsTop: factsTop,
      bar: MediaQuery.viewPaddingOf(context).top,
    );
  }
}

/// What the title is about, [text], with [aside] beside it: that begins where the
/// text's own part of the page ends, [textEnd] in, and has a gutter of its own.
Widget _beside(
  BuildContext context,
  Widget text, {
  required double textEnd,
  required Widget? aside,
}) {
  final width = textEnd + context.nf.spacing.gutter;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: textEnd,
        // Its end gutter, which holds nothing, is the aside's.
        child: OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          alignment: AlignmentDirectional.topStart,
          minWidth: width,
          maxWidth: width,
          child: text,
        ),
      ),
      Expanded(child: aside ?? const SizedBox.shrink()),
    ],
  );
}

/// How much larger than plain the person's text is.
double _textScaleOf(BuildContext context) {
  final size = context.nf.typography.body.fontSize!;
  return MediaQuery.textScalerOf(context).scale(size) / size;
}

/// What the window keeps free at its sides.
EdgeInsetsDirectional _safeSides(BuildContext context) {
  final EdgeInsets(:left, :right) = MediaQuery.viewPaddingOf(context);
  return Directionality.of(context) == TextDirection.ltr
      ? EdgeInsetsDirectional.only(start: left, end: right)
      : EdgeInsetsDirectional.only(start: right, end: left);
}

/// Where the device folds from top to bottom, in the middle half of the window,
/// or null.
({double start, double end})? _foldOf(BuildContext context) {
  final Size(:width, :height) = MediaQuery.sizeOf(context);
  for (final DisplayFeature(:bounds, :type) in MediaQuery.displayFeaturesOf(
    context,
  )) {
    if (type != DisplayFeatureType.fold && type != DisplayFeatureType.hinge) {
      continue;
    }
    final Rect(:left, :right, center: Offset(:dx)) = bounds;
    if (bounds.height < height || dx < width / 4 || dx > width * 3 / 4) {
      continue;
    }
    return Directionality.of(context) == TextDirection.ltr
        ? (start: left, end: right)
        : (start: width - right, end: width - left);
  }
  return null;
}

/// The title's episodes beside its story: the chips of its [seasons], which stay
/// at the top, over the scroll of the [episodes]. In a low window it is a panel,
/// else it stands on the page.
class _EpisodesPane extends ConsumerWidget {
  const _EpisodesPane({
    required this.page,
    required this.isPanel,
    required this.top,
    required this.end,
    required this.seasons,
    required this.scroll,
    required this.episodes,
    required this.foot,
  });

  final TitlePageKey page;
  final bool isPanel;

  /// What the window keeps free at its top and at its end.
  final double top, end;

  final Widget? seasons;
  final ScrollController scroll;

  /// A sliver, or null for none.
  final Widget? episodes;

  /// The room under the [episodes].
  final double foot;

  /// The stop of [episode] among those that [shelf] shows, or null.
  static String? _stopOf(TitleShelfState? shelf, Episode? episode) {
    if (shelf == null || episode == null) return null;
    final at = shelf.episodes.indexOf(episode);
    return at < 0 ? null : episodeStops(shelf.season, shelf.episodes)[at];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final engine = FocusEngine.of(context);
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    final seasons = this.seasons;
    final playing = ref.watch(
      page.plan.select((plan) => plan is PlayThis ? plan.episode : null),
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (seasons != null)
          Padding(
            padding: EdgeInsets.only(bottom: spacing.s8),
            child: seasons,
          ),
        Expanded(
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              ?episodes,
              SliverToBoxAdapter(child: SizedBox(height: foot)),
            ],
          ),
        ),
      ],
    );
    return FocusGroup(
      id: _paneGroup,
      kind: FocusGroupKind.list,
      entry: FocusEntry.remembered,
      entryStopId: _stopOf(ref.watch(page.shelf), playing),
      onEdge: (direction) =>
          direction ==
              (isLtr ? TraversalDirection.left : TraversalDirection.right) &&
          engine.requestEntry(_storyGroup),
      order: 1,
      child: isPanel
          ? Padding(
              padding: EdgeInsetsDirectional.only(
                top: top + _panelMargin,
                bottom: _panelMargin,
                end: end + spacing.gutter,
              ),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: tokens.colors.hairline,
                    width: tokens.sizes.hairline,
                  ),
                  borderRadius: BorderRadius.circular(tokens.radii.popover),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.radii.popover),
                  child: ColoredBox(
                    color: tokens.colors.base,
                    child: Padding(
                      padding: const EdgeInsets.only(top: _panelMargin),
                      child: list,
                    ),
                  ),
                ),
              ),
            )
          : Padding(
              padding: EdgeInsetsDirectional.only(
                // The seasons are on Back's line.
                top:
                    top +
                    tokens.sizes.barMiddle(
                      FormFactor.of(context).navChrome,
                      safe: MediaQuery.viewPaddingOf(context).top,
                    ) -
                    NfChip.heightOf(context) / 2,
                end: end,
              ),
              child: list,
            ),
    );
  }
}

/// How far down the window the page's header ends, on whose line every page of the
/// app has its Back.
double _headerFootOf(BuildContext context) {
  final safe = MediaQuery.viewPaddingOf(context).top;
  return safe +
      context.nf.sizes.barFoot(FormFactor.of(context).navChrome, safe: safe);
}

/// How far from the window's side a disc of the header stands, where the system
/// keeps [safe] of that side.
double _barSideOf(BuildContext context, {double safe = 0}) {
  final NfTokens(:sizes, :spacing) = context.nf;
  return sizes.barSide(
    FormFactor.of(context).navChrome,
    gutter: spacing.gutter,
    safe: safe,
  );
}

/// The page's header, over what scrolls under it: Back alone, on nothing, while
/// the title's name shows, then that name and Bookmark too, on the page's own colour
/// ([BarGround]). It takes no room, and the scroll view knows that it covers what is
/// there.
///
/// Back is one button before and after, and never moves. The header alone is
/// built again as the bar comes and goes, and nothing by a scroll in between.
class _PageHeader extends StatefulWidget {
  const _PageHeader({
    required this.page,
    required this.name,
    required this.nameKey,
    required this.top,
    required this.sides,
    required this.isOnArt,
    required this.ground,
    required this.groundFoot,
  });

  final TitlePageKey page;
  final String? name;

  /// The name on the title's picture.
  final GlobalKey nameKey;

  /// The status bar's room, and what a window that is cut keeps free at its
  /// sides.
  final double top;
  final EdgeInsetsDirectional sides;

  /// Whether Back stands on the title's picture until the bar comes. Then that is
  /// seen through it; on the page's own black it has its own ground, for a black one
  /// would be none.
  final bool isOnArt;

  /// The colour that the page has under its picture, whose foot is [groundFoot] down
  /// it. The bar has what of it lies there where the bar ends.
  final ValueListenable<Color> ground;
  final double groundFoot;

  @override
  State<_PageHeader> createState() => _PageHeaderState();
}

class _PageHeaderState extends State<_PageHeader> with ScrollPlace {
  /// What the absorber tells how much it took. Nothing here asks it: the art
  /// begins at the very top.
  final _taken = SliverOverlapAbsorberHandle();

  bool _isBar = false;

  /// The bar's colour. It changes as the page scrolls out of its own, and is black
  /// from where that is.
  late final _barGround = ValueNotifier<Color>(widget.ground.value);
  double _scrolled = 0;

  @override
  void initState() {
    super.initState();
    widget.ground.addListener(_colorBar);
  }

  @override
  void didUpdateWidget(_PageHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.ground, oldWidget.ground)) return;
    oldWidget.ground.removeListener(_colorBar);
    widget.ground.addListener(_colorBar);
  }

  @override
  void dispose() {
    widget.ground.removeListener(_colorBar);
    _barGround.dispose();
    _taken.dispose();
    super.dispose();
  }

  void _colorBar() => _barGround.value = NfTitleGround.colorAt(
    _headerFootOf(context) + _scrolled - widget.groundFoot,
    color: widget.ground.value,
    base: context.nf.colors.base,
    height: MediaQuery.sizeOf(context).height,
  );

  /// The bar is there from where the name's foot has gone under the header's.
  @override
  void readPlace(ScrollPosition position) {
    _scrolled = position.pixels;
    _colorBar();
    final gone = scrollOffsetOf(
      widget.nameKey.currentContext?.findRenderObject(),
      (size) => size.height,
    );
    if (gone == null) return;
    final isBar = position.pixels >= gone;
    if (isBar == _isBar) return;
    // Bookmark goes with the bar, and a focus on it to the page's own.
    if (!isBar &&
        focusShowsIn<_PageHeaderState>(this) &&
        stopIdOf(FocusManager.instance.primaryFocus) == _barBookmarkStop) {
      FocusEngine.of(context).focusStop(widget.page.routeKey, bookmarkStop);
    }
    setState(() => _isBar = isBar);
  }

  @override
  Widget build(BuildContext context) {
    final chrome = FormFactor.of(context).navChrome;
    final name = switch (widget.name) {
      final name? when _isBar => inOwnDirection(context, name),
      _ => null,
    };
    void goBack() => unawaited(Navigator.of(context).maybePop());
    final backLabel = MaterialLocalizations.of(context).backButtonTooltip;
    final bookmark = _isBar
        ? TitleHeaderBookmark(
            key: const ValueKey<String>(_barBookmarkStop),
            page: widget.page,
            stopId: _barBookmarkStop,
          )
        : null;
    return SliverOverlapAbsorber(
      handle: _taken,
      sliver: SliverPersistentHeader(
        pinned: true,
        delegate: _HeaderDelegate(
          _headerFootOf(context),
          // Without a painter a tap beside Back is the page's.
          CustomPaint(
            painter: _isBar ? BarGround.of(context, color: _barGround) : null,
            child: Padding(
              padding: EdgeInsets.only(
                top:
                    widget.top +
                    context.nf.sizes.barTop(
                      chrome,
                      safe: MediaQuery.viewPaddingOf(context).top,
                    ),
              ),
              child: FocusGroup(
                id: 'title-header',
                kind: FocusGroupKind.row,
                leavesAtEnd: true,
                order: -5,
                child: NfArtGround(
                  color: widget.isOnArt && !_isBar ? NfOverArt.control : null,
                  // The name grows no further than on its picture, and Back stays
                  // on its line.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: TitleHero.nameScaleMost,
                    child: chrome == NavChrome.bottomPill
                        ? Padding(
                            padding: widget.sides,
                            child: NfPageHeader(
                              title: name,
                              // The name on the picture is the page's heading.
                              titleIsHeading: false,
                              onBack: goBack,
                              backLabel: backLabel,
                              backStopId: _backStop,
                              end: [
                                if (bookmark != null)
                                  NfPageHeaderPart.iconButton(bookmark),
                              ],
                            ),
                          )
                        : _WideHeader(
                            name: name,
                            onBack: goBack,
                            backLabel: backLabel,
                            bookmark: bookmark,
                            sides: widget.sides,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the page's header holds in a window without the bottom pill: Back as far
/// from the side as from the top, its [name] beside it, where the opening page and
/// the player have theirs, and [bookmark] at the end of the page's own room, as
/// what stands there on every page.
class _WideHeader extends StatelessWidget {
  const _WideHeader({
    required this.name,
    required this.onBack,
    required this.backLabel,
    required this.bookmark,
    required this.sides,
  });

  /// The title's, once it has gone from the picture.
  final String? name;
  final VoidCallback onBack;
  final String backLabel;
  final Widget? bookmark;

  /// What a window that is cut keeps free at its sides.
  final EdgeInsetsDirectional sides;

  @override
  Widget build(BuildContext context) {
    final NfTokens(:colors, :sizes, :spacing, :typography) = context.nf;
    final style = typography.titleL.copyWith(color: colors.text1);
    // A disc lies in the middle of its touch target.
    final room = (sizes.touchTarget - sizes.buttonM) / 2;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: _barSideOf(context, safe: sides.start) - room,
        end: sides.end + spacing.gutter - room,
      ),
      child: Row(
        children: [
          NfIconButton(
            icon: NfIcons.back,
            tooltip: backLabel,
            onPressed: onBack,
            style: NfIconButtonStyle.floating,
            size: NfButtonSize.m,
            stopId: _backStop,
          ),
          SizedBox(width: spacing.s16 - room),
          Expanded(
            child: switch (name) {
              null => const SizedBox.shrink(),
              final name => Semantics(
                key: const ValueKey<String>('title-bar-name'),
                container: true,
                child: NfFitLine.label(
                  context,
                  style,
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ),
            },
          ),
          SizedBox(width: spacing.s16 - room),
          ?bookmark,
        ],
      ),
    );
  }
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  const _HeaderDelegate(this.height, this.child);

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox(height: height, child: child);

  @override
  bool shouldRebuild(_HeaderDelegate old) =>
      height != old.height || child != old.child;
}

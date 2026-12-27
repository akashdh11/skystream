import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        InitialFocus,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfFactsRow,
        NfIcons,
        NfLettersFeet,
        NfMotion,
        NfOverArt,
        NfSkeleton,
        NfTags,
        NfTintedGround,
        NfTitleBackdrop,
        NfTitleGround,
        NfToast,
        NfToastKind,
        NfToasts,
        RevealPolicy,
        afterFrameFocus,
        tvPx;
import 'package:sky_core/sky_core.dart' show StremioTitle;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/site_checks_box.dart'
    show siteChecksLineOf;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/application/title_first.dart'
    show TitleFirst;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart'
    show PlayNothing;
import 'package:skystream/features/title/domain/title_texts.dart';
import 'package:skystream/features/title/presentation/download_control.dart';
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_actions.dart';
import 'package:skystream/features/title/presentation/title_airing.dart';
import 'package:skystream/features/title/presentation/title_art.dart';
import 'package:skystream/features/title/presentation/title_extras_view.dart';
import 'package:skystream/features/title/presentation/title_facts.dart';
import 'package:skystream/features/title/presentation/title_hero.dart';
import 'package:skystream/features/title/presentation/title_last_buttons.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart';
import 'package:skystream/features/title/presentation/title_menu.dart';
import 'package:skystream/features/title/presentation/title_progress.dart';
import 'package:skystream/features/title/presentation/title_section.dart'
    show TitleRowSizes;
import 'package:skystream/features/title/presentation/title_direct_links.dart';
import 'package:skystream/features/title/presentation/title_find_actions.dart';
import 'package:skystream/features/title/presentation/title_sources_section.dart';
import 'package:skystream/features/title/presentation/title_states.dart';
import 'package:skystream/features/title/presentation/title_text_panel.dart';
import 'package:skystream/features/title/presentation/title_tint.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the button that opens all of the text.
const String titleReadMoreStop = 'title-read-more';

/// The stop of the button that takes the title out of the history.
const String titleForgetStop = 'title-forget';

/// The stop of the button that leaves a page with nothing else to press.
const String titleLeaveStop = 'title-leave';

// The board's places, of a window of 960 by 540 (`TV-details`).
final double _nameTop = tvPx(48);
final double _nameFoot = tvPx(232);
final double _actionsTop = tvPx(506);
final double _gap = tvPx(22);
final double _smallGap = tvPx(12);
final double _wordsWidth = tvPx(1056);
final double _textWidth = tvPx(1000);
final double _artWidth = tvPx(1536);
final double _lineGap = tvPx(20);
final double _wordsFoot = tvPx(48);
final double _mostPoster = tvPx(672);

/// Where a band under the first screen has its top as the focus enters it.
final double _keyline = tvPx(96);

/// Where the parts of a TV's first screen stand. All of it is known before any of
/// the title is, so that Play has its place in the first frame and keeps it.
@immutable
class _Places {
  const _Places({
    required this.nameHeight,
    required this.nameLines,
    required this.room,
    required this.button,
  });

  /// The places in [context]'s window at its text size. In a window with too
  /// little room for them the text gives lines away, down to one, and then the
  /// name its second, so that Play is in sight.
  factory _Places.of(BuildContext context) {
    final tokens = context.nf;
    final type = tokens.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final nameLine = TitleHero.nameLineOf(context, TitleSizes.tv);
    final line = scaledLineHeight(scaler, type.body);
    final more = moreHeightOf(context);
    final button = math.max(
      tokens.sizes.buttonL,
      scaledLineHeight(scaler, type.buttonL),
    );
    final window = MediaQuery.sizeOf(context).height;
    double nameOf(int lines) =>
        math.max(_nameFoot - _nameTop, lines * nameLine);
    double roomOf(int lines) => math.max(
      _actionsTop - _nameFoot - _gap,
      NfFactsRow.lineHeightOf(context) +
          _gap +
          lines * line +
          _smallGap +
          more +
          _smallGap,
    );
    for (final (name, text) in const [(2, 3), (2, 2), (2, 1)]) {
      final foot = _nameTop + nameOf(name) + _gap + roomOf(text) + button;
      if (foot <= window - _nameTop) {
        return _Places(
          nameHeight: nameOf(name),
          nameLines: name,
          room: roomOf(text),
          button: button,
        );
      }
    }
    return _Places(
      nameHeight: nameLine,
      nameLines: 1,
      room: roomOf(1),
      button: button,
    );
  }

  /// How high the line of Read more and the tags is: as the higher of the two,
  /// which with large text is the tags.
  static double moreHeightOf(BuildContext context) => [
    context.nf.sizes.buttonS,
    scaledLineHeight(
      MediaQuery.textScalerOf(context),
      context.nf.typography.buttonS,
    ),
    NfTags.heightOf(context),
  ].reduce(math.max);

  /// The name's room, which it stands at the foot of, and how many lines it has.
  final double nameHeight;
  final int nameLines;

  /// The room of the facts, the text and the line under it.
  final double room;

  /// How high the buttons are.
  final double button;

  /// How far down the page the facts begin.
  double get factsTop => _nameTop + nameHeight + _gap;

  /// How far down the page what follows the first screen's words begins at the
  /// least, with nothing under the buttons.
  double get foot => factsTop + room + button + _lineGap + 1 + _wordsFoot;

  /// How high a poster is that stands beside the first screen's words, from
  /// where they begin to where they end: what follows has no ground of its own.
  double get posterHeight =>
      math.min(_mostPoster, foot - _wordsFoot - _nameTop);
  double get posterWidth => posterHeight * 2 / 3;
}

/// The title page on a TV (plan 4B, Task 4B-8; board `TV-details`).
///
/// ## The first screen
///
/// At the start: the title's name or logo, its facts, three lines of what it is
/// about with Read more and its tags, and what can be done. Each has its room
/// from the first frame, whatever comes into it, so the button under the thumb
/// never moves. Under the buttons, in one frame with the plan: how far the person
/// is, and when the next episode airs; that stands under the sources of a title
/// that has them, so as not to push them down. The picture stands at the top end corner,
/// or the poster there when the title has no picture. Everything scrolls away
/// together, and [seasons] and [episodes] follow.
///
/// ## Without a title
///
/// [notice] says why where the text would be, and what can be done stands where
/// Play would (4B-R11). A page with nothing to press offers to leave it: without
/// a stop a TV's page would look frozen.
///
/// ## Focus and keys
///
/// The first stop is the first button. Up from the buttons goes to Read more,
/// when the text is cut, and Down on to the seasons and the episodes; into the
/// buttons it is always the first of them. A TMDB or an AniList title has its
/// sources between them ([TitleSourcesSection]), and Up from those comes back to
/// the button that Down was pressed on. When its details don't come, its first
/// button stays, and Retry stands under the sentence. OK on Read more opens the whole
/// text ([openTitleText]). Under the episodes come the cast, when it is longer than the
/// page, the trailers and what is like the title, each a band; what is no stop is
/// scrolled past, or scrolled to by one more Down when it is the last. The page
/// moves the focus by itself when what has it goes,
/// and to a site check's Verify while nobody has walked off yet.
///
/// A TV has no Back button here (TVN-20): the remote has one.
class TitlePageTv extends ConsumerStatefulWidget {
  const TitlePageTv({
    super.key,
    required this.page,
    required this.load,
    required this.known,
    required this.note,
    this.noteOffer,
    this.saved,
    required this.notice,
    required this.onPlay,
    required this.onOffer,
    required this.seasons,
    required this.episodes,
    this.sources,
    this.first,
    this.links,
    this.onFind,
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

  final VoidCallback onPlay;
  final ValueChanged<TitleOffer> onOffer;

  /// The chips of the title's seasons, as wide as the page, or null for none.
  final Widget? seasons;

  /// The title's episodes, a sliver, or null when it lists none.
  final Widget? episodes;

  /// Names the section of the title's sources, or null for a title without one.
  final GlobalKey<TitleSourcesSectionState>? sources;

  /// Which main buttons such a title or one of Stremio's has, or null until that
  /// is known: no button stands there until then, and nothing under them
  /// (`titleFirst`).
  final TitleFirst? first;

  /// What stands for its direct links, beside its sources.
  final TitleDirectLinks? links;

  /// Find sources was pressed.
  final VoidCallback? onFind;

  @override
  ConsumerState<TitlePageTv> createState() => _TitlePageTvState();
}

class _TitlePageTvState extends ConsumerState<TitlePageTv> {
  final _scroll = ScrollController();

  /// Whether the person has gone anywhere with the arrows yet.
  bool _hasWalked = false;

  /// What has the focus while the page is read under it, and where the page stood
  /// before each step that left it out of sight.
  FocusNode? _readUnder;
  final _steps = <double>[];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    _hasWalked =
        _hasWalked ||
        event is KeyDownEvent &&
            const [
              LogicalKeyboardKey.arrowUp,
              LogicalKeyboardKey.arrowDown,
              LogicalKeyboardKey.arrowLeft,
              LogicalKeyboardKey.arrowRight,
            ].contains(event.logicalKey);
    return event is! KeyUpEvent &&
            event.logicalKey == LogicalKeyboardKey.arrowUp &&
            _stepBack()
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Goes back up by a step that left the focus out of sight, before the focus
  /// moves on from there.
  bool _stepBack() {
    if (_readUnder != FocusManager.instance.primaryFocus) _steps.clear();
    return _steps.isNotEmpty && _scrollTo(_steps.removeLast());
  }

  /// An arrow found nothing to go to: Down then shows what is left under the
  /// focus, a cast that is no stop or the title's details, a step a press until
  /// the page ends; and Up the page from its top again.
  bool _scrollOn(TraversalDirection direction) {
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null || !_scroll.hasClients) return false;
    final position = _scroll.position;
    if (direction == TraversalDirection.up) {
      return _scrollTo(position.minScrollExtent);
    }
    if (direction != TraversalDirection.down) return false;
    if (_readUnder != focused) _steps.clear();
    _readUnder = focused;
    final from = position.pixels;
    final goal = math.min(
      position.maxScrollExtent,
      from + position.viewportDimension * .6,
    );
    if (!_scrollTo(goal)) return false;
    if (focused.rect.top < goal - from) _steps.add(from);
    return true;
  }

  bool _scrollTo(double goal) {
    final position = _scroll.position;
    if (goal == position.pixels) return false;
    if (NfMotion.reduced(context)) {
      position.jumpTo(goal);
    } else {
      final motion = context.nf.motion;
      unawaited(
        position.animateTo(
          goal,
          duration: motion.standard,
          curve: motion.standardCurve,
        ),
      );
    }
    return true;
  }

  /// A site wants a person, or no longer does. While its page is opening, and is
  /// open, it still does.
  ///
  /// A Stremio title may play without its details, or offer another way to them:
  /// what has the focus there keeps it.
  void _onChecks(bool? wanted, bool wants) {
    if (_hasWalked || wanted == null || wanted == wants) return;
    if (wants && widget.page.target is StremioTitle) return;
    final engine = FocusEngine.of(context);
    final route = ModalRoute.of(context);
    afterFrameFocus(() {
      // What is open over the page, a site's own check above all, keeps the focus.
      if (!mounted || !engine.isShown(route)) return;
      final has = stopIdOf(FocusManager.instance.primaryFocus);
      // The focus on a Verify that has gone is on what is left of its box.
      if (wants || has == null || isTitleChecksStop(has)) {
        engine.focusStop(
          widget.page.routeKey,
          wants ? titleChecksVerifyStop : titlePlayStop,
        );
      }
    }, requestFrame: true);
  }

  @override
  Widget build(BuildContext context) {
    final TitlePageTv(:page, :load, :notice) = widget;
    ref.listen(
      page.checks.select(
        (it) => it.rows.any(
          (row) => row.wantsPerson || row.state == HostCheckState.opening,
        ),
      ),
      _onChecks,
    );
    final places = _Places.of(context);
    final title = widget.known;
    final isLoading = load is! TitleLoaded && notice == null;
    final item = title?.item;
    final card = load.seed?.item;
    return FirstPicture(
      [
        ...titleBackdropsOf(card, item),
        if (!(isLoading && item == null)) ...titlePostersOf(card, item),
      ],
      isLoading: isLoading,
      builder: (picture, onFailed) =>
          _buildOver(places, picture, onFailed, isLoading: isLoading),
    );
  }

  /// The page over the title's [picture], or null for none. That has failed once
  /// [onFailed] is told.
  Widget _buildOver(
    _Places places,
    TitlePicture? picture,
    VoidCallback onFailed, {
    required bool isLoading,
  }) {
    final TitlePageTv(:page, :notice, :seasons, :episodes) = widget;
    final tokens = context.nf;
    final gutter = tokens.spacing.gutter;
    final title = widget.known;
    return Material(
      color: tokens.colors.base,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: FocusGroup(
          // A list hands a press at its ends to the group around it, and that
          // asks what else there is to do.
          id: 'title-screen',
          kind: FocusGroupKind.panel,
          onEdge: _scrollOn,
          child: FocusGroup(
            id: 'title-page',
            kind: FocusGroupKind.list,
            reveal: RevealPolicy.browseKeyline(_keyline),
            child: Stack(
              children: [
                Positioned.fill(
                  child: _TvArt(
                    picture,
                    page: page,
                    places: places,
                    scroll: _scroll,
                    onFailed: onFailed,
                  ),
                ),
                CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverToBoxAdapter(
                      child: FocusGroup(
                        id: 'title-top',
                        kind: FocusGroupKind.list,
                        // Up from the page comes to the buttons, on their first, and
                        // never past them to Read more: the two bands are equally
                        // wide, so the lower one is the nearer.
                        entry: FocusEntry.nearest,
                        bandReveal: const RevealPolicy.pageStart(),
                        order: -2,
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: gutter,
                            top: _nameTop,
                            end: gutter,
                            bottom: _wordsFoot,
                          ),
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: _words(
                              places,
                              isLoading: isLoading,
                              hasPoster: picture?.kind == ArtworkKind.poster,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.sources case final key?
                        when widget.first?.hasFind ?? false) ...[
                      NfTintedGround(
                        child: TitleSourcesSection(
                          key: key,
                          page: page,
                          inset: EdgeInsetsDirectional.zero,
                          // The first screen has its own room at its foot.
                          between: 0,
                          onExtensions: () =>
                              widget.onOffer(TitleOffer.extensions),
                          links: widget.links,
                        ),
                      ),
                      if (title != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: gutter),
                            child: TitleAiring(
                              sent: title.item.nextAiring,
                              sizes: TitleSizes.tv,
                              gap: tokens.spacing.s24,
                            ),
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: SizedBox(height: tokens.spacing.s24),
                      ),
                    ],
                    if (_hasNoticeBelow)
                      SliverPadding(
                        padding: EdgeInsets.only(bottom: tokens.spacing.s12),
                        sliver: SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: gutter),
                            child: Text(
                              notice!.text,
                              key: const ValueKey<String>('title-no-sources'),
                              style: tokens.typography.body.copyWith(
                                color: tokens.colors.text2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (notice == null && !isLoading) ...[
                      if (seasons != null)
                        SliverPadding(
                          padding: EdgeInsets.only(bottom: tokens.spacing.s12),
                          sliver: SliverToBoxAdapter(
                            child: NfTintedGround(child: seasons),
                          ),
                        ),
                      if (episodes != null) NfTintedGround(child: episodes),
                    ],
                    if (title != null)
                      NfTintedGround(
                        child: TitleExtrasView(
                          page: page,
                          title: title,
                          sizes: TitleRowSizes.tv,
                          inset: EdgeInsetsDirectional.zero,
                          isBroad: true,
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(height: tokens.spacing.s24),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Whether what the page says of a loaded title stands under its sources, in
  /// the place of the episodes that it is about. Over them it would push them
  /// down as it comes.
  bool get _hasNoticeBelow =>
      widget.notice != null &&
      widget.load is TitleLoaded &&
      widget.sources != null &&
      (widget.first?.hasFind ?? false);

  Widget _words(
    _Places places, {
    required bool isLoading,
    required bool hasPoster,
  }) {
    final TitlePageTv(:page, :load, :note, :notice) = widget;
    final title = widget.known;
    final item = title?.item;
    final name = load.name ?? item?.title;
    final card = load.seed?.item;
    final isFound = widget.sources != null;
    final hasNoticeBelow = _hasNoticeBelow;
    // What stands up to a poster at the end.
    final besidePoster = EdgeInsetsDirectional.only(
      end: hasPoster ? places.posterWidth + _gap : 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _wordsWidth,
          height: places.nameHeight,
          child: TitleName(
            name: name,
            isLoading: isLoading,
            sizes: TitleSizes.tv,
            lines: places.nameLines,
            logoWidth: tvPx(640),
            logos: titlePicturesOf(
              ArtworkKind.logo,
              card?.logoUrl,
              item?.logoUrl,
              card: card,
              item: item,
            ),
            onLogoShown: (logo) =>
                ref.read(widget.page.launch.notifier).namesWith(logo),
          ),
        ),
        SizedBox(height: _gap),
        Padding(
          padding: besidePoster,
          child: FocusGroup(
            id: 'title-about',
            kind: FocusGroupKind.row,
            order: -3,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: _wordsWidth,
                height: places.room,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TitleFacts(
                      target: page.target,
                      card: card,
                      title: title,
                      isLoading: isLoading,
                      hasCount: true,
                    ),
                    SizedBox(height: _gap),
                    Expanded(
                      child: notice != null && load is! TitleLoaded
                          ? _Sentence(
                              notice.text,
                              // Its first button isn't Retry, but Find sources.
                              offers: widget.first?.hasFind ?? false
                                  ? notice.offers
                                  : const [],
                              onOffer: widget.onOffer,
                            )
                          : item == null
                          ? const NfTintedGround(child: _TextSkeleton())
                          : _TvText(
                              name: name,
                              text: synopsisOf(item.description),
                              tags: tagsOf(item.tags),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.first != null ||
            !isFound && page.target is! StremioTitle) ...[
          // In one line, past the text, so that Down comes from each of them to what
          // stands under it.
          Padding(
            padding: besidePoster,
            child: _TvActions(
              page: page,
              load: load,
              note: note,
              noteOffer: widget.noteOffer ?? widget.saved?.offers.firstOrNull,
              notice: notice,
              first: widget.first,
              onPlay: widget.onPlay,
              onFind: widget.onFind,
              onOffer: widget.onOffer,
            ),
          ),
          SizedBox(
            width: _wordsWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isFound && (widget.first?.hasFind ?? false))
                  Padding(
                    padding: EdgeInsets.only(top: _lineGap),
                    child: TitleAddonsLine(page: page),
                  ),
                if (hasNoticeBelow)
                  SizedBox(height: _lineGap + 1)
                else
                  _Under(
                    page: page,
                    load: load,
                    note: note,
                    notice: notice,
                    saved: widget.saved,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The title's [picture], behind the page at its top end corner; or its poster
/// there as it is, once it is known that no picture comes.
class _TvArt extends StatelessWidget {
  const _TvArt(
    this.picture, {
    required this.page,
    required this.places,
    required this.scroll,
    required this.onFailed,
  });

  /// Null for none.
  final TitlePicture? picture;
  final TitlePageKey page;
  final _Places places;
  final ScrollController scroll;
  final VoidCallback onFailed;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final gutter = context.nf.spacing.gutter;
    final start = math.max(0, width - _artWidth).toDouble();
    return TitleTint(
      picture: picture,
      builder: (ground, onShown) {
        final picture = this.picture;
        if (picture == null) return const SizedBox.shrink();
        final art = TitleArt(
          picture,
          key: const ValueKey<String>('title-art'),
          page: page,
          onFailed: onFailed,
          onShown: onShown,
        );
        final isPoster = picture.kind == ArtworkKind.poster;
        return Stack(
          fit: StackFit.expand,
          children: [
            NfTitleGround(
              color: ground,
              foot: isPoster ? _nameTop + places.posterHeight : places.foot,
              scroll: scroll,
            ),
            if (isPoster)
              NfTitleBackdrop.aside(
                art: ClipRRect(
                  borderRadius: BorderRadius.circular(context.nf.radii.card),
                  child: art,
                ),
                size: Size(places.posterWidth, places.posterHeight),
                scroll: scroll,
                start: width - gutter - places.posterWidth,
                top: _nameTop,
              )
            else
              NfTitleBackdrop.beside(
                art: art,
                size: Size(width - start, (width - start) * 9 / 16),
                scroll: scroll,
                ground: ground,
                start: start,
                nameTop: _nameTop,
                factsTop: places.factsTop,
                wordsEnd: gutter + _wordsWidth,
                // What follows has no ground of its own: names under episodes.
                foot: places.foot,
              ),
          ],
        );
      },
    );
  }
}

/// Why there is no title, in the place of its text, and right under it what it
/// [offers], clear of the page's buttons below. A screen reader hears it as it
/// comes.
class _Sentence extends StatelessWidget {
  const _Sentence(this.text, {required this.offers, required this.onOffer});

  final String text;
  final List<TitleOffer> offers;
  final ValueChanged<TitleOffer> onOffer;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final style = tokens.typography.titleM.copyWith(color: tokens.colors.text1);
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    final sentence = Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: _smallGap),
        child: LayoutBuilder(
          builder: (context, room) => Align(
            alignment: AlignmentDirectional.topStart,
            heightFactor: offers.isEmpty ? null : 1,
            child: NfLettersFeet(
              child: Text(
                text,
                key: const ValueKey<String>('title-notice'),
                maxLines: math.max(1, room.maxHeight ~/ line),
                overflow: TextOverflow.ellipsis,
                style: style,
                strutStyle: lineStrut(style),
              ),
            ),
          ),
        ),
      ),
    );
    if (offers.isEmpty) return sentence;
    final buttons = _Places.moreHeightOf(context);
    return LayoutBuilder(
      builder: (context, room) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: sentence),
          SizedBox(
            height: buttons,
            child: TitleOffers(offers: offers, onOffer: onOffer),
          ),
          // Two filled buttons that touch look like one. With very large text
          // the sentence's one line comes first.
          SizedBox(
            height: (room.maxHeight - line - _smallGap - buttons).clamp(
              0,
              _gap,
            ),
          ),
        ],
      ),
    );
  }
}

/// Still grey lines in the text's place.
class _TextSkeleton extends StatelessWidget {
  const _TextSkeleton();

  @override
  Widget build(BuildContext context) => ClipRect(
    child: OverflowBox(
      alignment: AlignmentDirectional.topStart,
      maxHeight: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: context.nf.spacing.s8,
        children: [
          for (final part in const [1.0, 1.0, .6])
            NfSkeleton.text(width: _textWidth * part),
        ],
      ),
    ),
  );
}

/// What the title is about, as many lines of it as the room holds; under it Read
/// more, when that cuts it, and as many of its tags as fit beside that whole.
class _TvText extends StatefulWidget {
  const _TvText({required this.name, required this.text, required this.tags});

  final String? name;
  final String? text;
  final List<String> tags;

  @override
  State<_TvText> createState() => _TvTextState();
}

class _TvTextState extends State<_TvText> {
  final _textKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final style = tokens.typography.body.copyWith(color: NfOverArt.quiet);
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    final more = _Places.moreHeightOf(context);
    final text = widget.text;
    final tags = widget.tags;
    return LayoutBuilder(
      builder: (context, room) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _textWidth,
            child: Text(
              text == null
                  ? l10n.noDescription
                  : linesInOwnDirection(context, startOfSynopsis(text)),
              key: _textKey,
              maxLines: math.max(
                1,
                ((room.maxHeight - _smallGap - more) / line).floor(),
              ),
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          SizedBox(height: _smallGap),
          // Laid out after the text, in the same layout.
          LayoutBuilder(
            builder: (context, _) {
              final drawn = _textKey.currentContext?.findRenderObject();
              final isCut =
                  text != null &&
                  (startOfSynopsis(text).length < text.length ||
                      drawn is RenderParagraph && drawn.didExceedMaxLines);
              return SizedBox(
                height: more,
                child: Row(
                  spacing: _smallGap,
                  children: [
                    if (isCut)
                      NfButton(
                        label: l10n.showMore,
                        size: NfButtonSize.s,
                        stopId: titleReadMoreStop,
                        order: -3,
                        onPressed: () => unawaited(
                          openTitleText(
                            context,
                            name: widget.name,
                            text: text,
                            tags: tags,
                          ),
                        ),
                      ),
                    if (tags.isNotEmpty)
                      Expanded(
                        // Those that don't fit on the line wrap out of sight.
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: AlignmentDirectional.topStart,
                            maxHeight: double.infinity,
                            child: Padding(
                              // Level with Read more, where that is higher.
                              padding: EdgeInsetsDirectional.only(
                                top: (more - NfTags.heightOf(context)) / 2,
                              ),
                              child: NfTags(tags),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// What can be done, in one row that is entered on its first: Play, or what the
/// page's state offers; Bookmark; and, for a title in the history, out of it.
class _TvActions extends ConsumerStatefulWidget {
  const _TvActions({
    required this.page,
    required this.load,
    required this.note,
    required this.noteOffer,
    required this.notice,
    required this.first,
    required this.onPlay,
    required this.onFind,
    required this.onOffer,
  });

  final TitlePageKey page;
  final TitleViewState load;
  final String? note;
  final TitleOffer? noteOffer;
  final TitleNotice? notice;

  /// Which main buttons a title has that no provider gave.
  final TitleFirst? first;
  final VoidCallback onPlay;
  final VoidCallback? onFind;
  final ValueChanged<TitleOffer> onOffer;

  @override
  ConsumerState<_TvActions> createState() => _TvActionsState();
}

class _TvActionsState extends ConsumerState<_TvActions> {
  final LastButtons _last = LastButtons();

  /// Takes the title out of the history, by the address its row there has.
  Future<void> _forget(String address) async {
    final page = widget.page;
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final name = inOwnDirection(context, widget.load.name ?? '');
    // Its button goes with the row. The focus goes first, to one that stays.
    ref.read(titleSecondPressProvider(page)).begin();
    final engine = FocusEngine.of(context);
    for (final stop in [bookmarkStop, titlePlayStop, titleFindStreamsStop]) {
      if (engine.focusStop(page.routeKey, stop)) break;
    }
    try {
      await ref.read(historyStoreProvider).remove(address);
    } on Object {
      toasts.show(NfToast(l10n.titleForgetFailed, kind: NfToastKind.error));
      return;
    }
    toasts.show(
      NfToast(l10n.removedFromHistory(name), kind: NfToastKind.success),
    );
  }

  /// Where Play stands in a line of [room]: how far the person is in it takes no
  /// button out of the line that stands there without that. Those that come with the
  /// title have their room from the start: Remove from History is there for whoever is
  /// in the middle of something.
  static TitlePlayPlace _placeOf(
    BuildContext context,
    bool keepsRoom,
    double room, {
    required bool hasFind,
    required bool hasDownload,
  }) {
    final gap = _smallGap * 2;
    var left = room;
    if (keepsRoom) {
      final least =
          titlePlayWidthOf(context) +
          gap +
          titleBookmarkWidthOf(context) +
          gap +
          titleMenuWidthOf(context);
      for (final width in [
        if (hasFind) TitleFindButton.widthOf(context, searches: false),
        if (hasDownload) titleDownloadWidthOf(context),
        NfButton.widthOf(
          context,
          AppLocalizations.of(context)!.removeFromHistory,
          size: NfButtonSize.l,
          icon: true,
        ),
        titleTrailerWidthOf(context),
      ]) {
        if (left - gap - width < least) break;
        left -= gap + width;
      }
    }
    return TitlePlayPlace.onTv(
      context,
      keepsRoom: keepsRoom,
      room: left,
      gap: gap,
    );
  }

  /// The buttons of [offers], in this order [from] a number on. The way to an
  /// add-on gets the focus from a Retry that goes as it is pressed: [second].
  Iterable<Widget> _offers(
    List<TitleOffer> offers,
    AppLocalizations l10n, {
    required SecondPress second,
    required int from,
  }) => [
    for (final (index, offer) in offers.indexed)
      NfButton(
        key: ValueKey<String>(offer.stop),
        label: offer.labelOf(l10n),
        size: NfButtonSize.l,
        onPressed: offer == TitleOffer.addons
            ? second.guard(() => widget.onOffer(offer))
            : () => widget.onOffer(offer),
        stopId: offer.stop,
        order: from + index,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final _TvActions(:page, :load, :note, :notice, :onPlay) = widget;
    final titleFirst = widget.first;
    final hasFind = titleFirst?.hasFind ?? false;
    final second = ref.watch(titleSecondPressProvider(page));
    // The box of the site checks stands under the buttons, with a Verify for each
    // site.
    final hasBox = ref.watch(
      page.checks.select((it) => hasChecksBox(load, notice, it.rows)),
    );
    final offers = [
      // It stood there first, with the focus.
      ?widget.noteOffer,
      // Those of a title whose details didn't come stand under the sentence that
      // says so, while there is something else to do here.
      if (!hasFind || load is TitleLoaded)
        for (final offer in notice?.offers ?? const <TitleOffer>[])
          if (!hasBox || offer != TitleOffer.verify) offer,
    ];
    final isComing =
        load is TitleLoaded && load.title.item.comingSoon && note != null;
    final hasPlay = titleFirst != null
        ? titleFirst.hasPlay
        : notice == null &&
              !isComing &&
              ref.watch(page.plan.select((plan) => plan is! PlayNothing));
    final canPlay = hasPlay && (titleFirst?.canPlay ?? true);
    final hasMark = ref.watch(page.bookmark.select((mark) => mark != null));
    var seen = ref.watch(page.watch.select((it) => it?.last?.titleUrl));
    if (titleFirst != null) {
      // Its row is known from the start, and nothing after this button moves as
      // the title lands.
      final row = ref.watch(page.begun.select((begun) => begun?.row));
      final isKnown = ref.watch(page.watch.select((it) => it != null));
      if (!isKnown) seen = row;
    }
    final keepsRoom = hasPlay && playKeepsRoom(ref, page);
    final first = canPlay
        ? titlePlayStop
        : hasFind
        ? titleFindStreamsStop
        : offers.isNotEmpty
        ? offers.first.stop
        : hasMark
        ? bookmarkStop
        : titleLeaveStop;
    return FocusGroup(
      id: 'title-actions',
      // They go on in a second line where a language needs the room.
      kind: FocusGroupKind.grid,
      // With neither Play nor Find sources left, what it remembers may be the
      // button that the focus only passed as Play went: a removal, not Retry.
      entry: titleFirst == null || !hasPlay && !hasFind
          ? FocusEntry.first
          : FocusEntry.remembered,
      order: -2,
      child: InitialFocus(
        stopId: first,
        // As wide as the text's band over it, whatever stands in it ('title-top').
        child: SizedBox(
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, room) => Wrap(
              spacing: _smallGap * 2,
              runSpacing: _smallGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasPlay)
                  TitlePlayButton(
                    page: page,
                    sizes: TitleSizes.tv,
                    place: _placeOf(
                      context,
                      keepsRoom,
                      room.maxWidth,
                      hasFind: hasFind,
                      hasDownload: titleFirst == null,
                    ),
                    onPressed: canPlay ? second.guard(onPlay) : null,
                  ),
                if (hasFind)
                  TitleFindButton(
                    page: page,
                    isFirst: !hasPlay,
                    sizes: TitleSizes.tv,
                    onPressed: second.guard(() {
                      widget.onFind!();
                      // The focus is on a card now, which a second press would open.
                      second.begin();
                    }),
                  ),
                if (isComing)
                  SizedBox(
                    width: tvPx(600),
                    child: const TitleComingSoon(sizes: TitleSizes.tv),
                  ),
                if (!hasFind)
                  ..._offers(
                    offers,
                    l10n,
                    second: second,
                    from: -offers.length,
                  ),
                if (first == titleLeaveStop)
                  NfButton(
                    label: l10n.goBack,
                    size: NfButtonSize.l,
                    onPressed: () =>
                        unawaited(Navigator.of(context).maybePop()),
                    stopId: titleLeaveStop,
                    order: 0,
                  ),
                // Its room is kept while Bookmark can still come: once the title has
                // failed it can't, and the room would be a gap in the row.
                if (titleFirst != null && (hasMark || load is! TitleFailed))
                  TitleBookmarkPlace(
                    page: page,
                    button: TitleBookmarkButton(
                      page: page,
                      hasWord: true,
                      after: second,
                    ),
                  )
                else if (hasMark)
                  TitleBookmarkButton(page: page, hasWord: true, after: second),
                if (hasMark) TitleMenuButton(page: page),
                if (titleFirst == null)
                  ?downloadButtonOf(ref, page, sizes: TitleSizes.tv),
                if (seen case final seen?)
                  NfButton(
                    label: l10n.removeFromHistory,
                    icon: NfIcons.trash,
                    style: NfButtonStyle.tonal,
                    size: NfButtonSize.l,
                    onPressed: second.guard(() => unawaited(_forget(seen))),
                    stopId: titleForgetStop,
                    order: 4,
                  ),
                if (titleFirst != null)
                  ..._last.of(ref, page, sizes: TitleSizes.tv),
                // After what stood there before the title came without an episode.
                if (hasFind) ..._offers(offers, l10n, second: second, from: 8),
                if (titleFirst == null &&
                    (hasPlay || isComing) &&
                    titleTrailerFits(
                      context,
                      room.maxWidth,
                      gap: _smallGap * 2,
                      first: isComing ? tvPx(600) : null,
                      hasForget: seen != null,
                    ))
                  TitleTrailerButton(page: page),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What stands under the buttons: of a title without a section of sources, when its
/// next episode airs; why nothing of it plays, or only what
/// is saved of it; while it loads, why it takes longer; and the site checks that the
/// load has met.
class _Under extends ConsumerWidget {
  const _Under({
    required this.page,
    required this.load,
    required this.note,
    required this.notice,
    required this.saved,
  });

  final TitlePageKey page;
  final TitleViewState load;
  final String? note;
  final TitleNotice? notice;
  final TitleNotice? saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = context.nf.typography.body.copyWith(color: NfOverArt.quiet);
    final load = this.load, notice = this.notice, note = this.note;
    final (:rows, :isOpen) = ref.watch(page.checks);
    if (load is TitleFailed && load.isOffline) {
      // Watched, and never built again for it: only what a widget watches rests
      // while the page is covered.
      ref.watch(page.waitsForNetwork.select((_) => null));
    }
    if (load is! TitleLoaded) {
      final hasBox = hasChecksBox(load, notice, rows);
      return Padding(
        padding: EdgeInsets.only(top: _lineGap),
        // One node, which a screen reader hears change ([TitleSlot]).
        child: Semantics(
          container: true,
          liveRegion: true,
          label: hasBox
              ? siteChecksLineOf(AppLocalizations.of(context)!, rows)
              : null,
          child: ConstrainedBox(
            // A node without room is left out of the tree.
            constraints: const BoxConstraints(
              minHeight: 1,
              minWidth: double.infinity,
            ),
            child: hasBox
                ? TitleChecksBox(page: page, rows: rows, isOpen: isOpen)
                : notice == null
                ? TitleSlowLine(isWaiting: load is TitleWaiting)
                : null,
          ),
        ),
      );
    }
    final says = notice?.text ?? (load.title.item.comingSoon ? null : note);
    if (saved case final saved?) {
      return Padding(
        padding: EdgeInsets.only(top: _lineGap),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            saved.text,
            key: const ValueKey<String>('title-notice'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      );
    }
    return ConstrainedBox(
      // As high as while the title loaded, so what is under it stays.
      constraints: BoxConstraints(minHeight: _lineGap + 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (says != null)
            Padding(
              padding: EdgeInsets.only(top: _lineGap),
              child: Text(
                says,
                key: const ValueKey<String>('title-no-sources'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            )
          else if (!TitleSourcesSection.isOn(page.target))
            TitleAiring(
              sent: load.title.item.nextAiring,
              sizes: TitleSizes.tv,
              gap: tvPx(32),
            ),
        ],
      ),
    );
  }
}

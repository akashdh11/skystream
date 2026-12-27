import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        InputModality,
        NfButton,
        NfButtonSize,
        NfCellRow,
        NfContext,
        NfFitLine,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfLettersFeet,
        NfLive,
        NfRingPlacement,
        NfSkeleton,
        NfSourceCard,
        RevealPolicy,
        ScrollReveal,
        afterFrameFocus,
        reduceMotionOf,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show AniListTitle, ExtensionSystem, TitleTarget, TmdbTitle;
import 'package:skystream/common/browse/poster_card_menu.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/common/widgets/text_size.dart';
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show WifiSignInBuilder, kSignInStop;
import 'package:skystream/features/title/application/sources_view.dart'
    show notHandledText;
import 'package:skystream/features/title/application/title_finders.dart'
    show DirectLinksCard, DirectLinksMissing, LinkFinders;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_sources.dart';
import 'package:skystream/features/title/presentation/held_extent_sliver.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_direct_links.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The group of the cards, a row.
const String _rowGroup = 'title-source';

/// The stop that asks those again that didn't answer.
const String titleSourcesRetryStop = 'title-sources-retry';

/// The stop that opens the sign-in that the Wi-Fi wants.
const String titleSourcesSignInStop = '$titleSourcesRetryStop$kSignInStop';

/// The stop that leads to the extensions.
const String titleSourcesExtensionsStop = 'title-sources-extensions';

/// The first of the grey places, where the first card will stand.
const String titleSourcesWaitStop = 'title-sources-wait';

/// The group of the box with the site checks.
const String titleSourcesChecksGroup = 'title-sources-checks';

/// The stop of the [index]th card, [card].
String titleSourceStop(SourceCard card, int index) =>
    'title-source.${card.providerId}.$index';

/// As many providers as a person may have, for the room of what counts them.
const int _many = 88;

/// Where the section's top stands as [TitleSourcesSectionState.focusSources]
/// brings it into view.
final double _keyline = tvPx(96);

/// The [SecondPress] of [page] on a TV, else null: a finger presses what it sees.
SecondPress? _secondPressOf(
  BuildContext context,
  WidgetRef ref,
  TitlePageKey page,
) => context.nf.device == DeviceClass.tv
    ? ref.read(titleSecondPressProvider(page))
    : null;

/// Which of the person's providers have the page's title: "Available Sources"
/// under the buttons of a TMDB or an AniList title (plan 4D, 4D-R6 and R7; Task
/// 4D-4). A sliver, with [between] over it.
///
/// ## What it shows
///
/// A header with how many have it, of how many asked. Under it the slot, which
/// is as high in every state ([SourcesSlot]): grey places while nobody has
/// answered, then a card for each find, in the order they come; or why there is
/// none, in words with the one button that helps. Under that the site checks the
/// search has met, so that one that comes or goes moves no card.
///
/// Where nobody is on who could have a card, but add-ons are who have links, the
/// slot isn't there, and those [links] stand in its place (`onlyDirectLinks`). When
/// the title doesn't come that they are found by, the section has nothing to say
/// and goes, until it is asked for again.
///
/// Each part hears only what it shows, so a count that changes builds no card,
/// and a find builds its own.
///
/// ## Focus
///
/// Down from the page's buttons comes to the card that was focused last, else to
/// the first, else to its grey place, or to the button there is. Up goes to Retry
/// where some didn't answer, and to the page's buttons; Down to the checks. When
/// what has the focus goes, it goes to what stands there instead, and never out
/// of the section.
class TitleSourcesSection extends ConsumerStatefulWidget {
  const TitleSourcesSection({
    super.key,
    required this.page,
    required this.inset,
    required this.between,
    required this.onExtensions,
    this.links,
    this.isOverText = false,
  });

  /// Whether the page of [target] has the section.
  static bool isOn(TitleTarget target) =>
      target is TmdbTitle || target is AniListTitle;

  final TitlePageKey page;

  /// What the window keeps free at its sides, before the page's gutter.
  final EdgeInsetsDirectional inset;

  /// The room over the section.
  final double between;

  /// Leads to the settings of the extensions.
  final VoidCallback onExtensions;

  /// What stands for the title's direct links: beside the cards and as high as
  /// they are, or under them. Null for a page that never has any.
  final TitleDirectLinks? links;

  /// Whether it stands over the title's own text, as in one column.
  final bool isOverText;

  @override
  ConsumerState<TitleSourcesSection> createState() =>
      TitleSourcesSectionState();
}

/// The section's state, whose [focusSources] and [playTop] the page's main button
/// calls.
class TitleSourcesSectionState extends ConsumerState<TitleSourcesSection> {
  final _boxKey = GlobalKey();

  /// Whether a provider's page is opening: one a press.
  bool _isOpening = false;

  ({SourcesSlot slot, bool hasRetry, bool hasSlot})? _shown;

  /// What a screen reader was told last of who has the title.
  String? _told;

  /// Whether the card for direct links stood there last.
  bool _hadCard = false;

  /// How the parts share the width, and what that was measured for: a dozen
  /// texts are laid out for it, which a weak TV can't spare in the frame the
  /// first card comes in.
  _Measures? _measures;
  Object? _measuredFor;

  /// How high the direct links are under the cards, and for what: what they may
  /// say is laid out for it.
  double? _underHeight;
  Object? _underFor;

  double _underHeightOf(BuildContext context, double width) {
    final now = (
      width,
      context.nf,
      MediaQuery.textScalerOf(context),
      MediaQuery.boldTextOf(context),
      Localizations.localeOf(context),
    );
    if (_underHeight case final kept? when _underFor == now) return kept;
    _underFor = now;
    return _underHeight = TitleDirectLinks.heightOf(
      context,
      width,
      isBeside: false,
    );
  }

  _Measures _measuresOf(
    BuildContext context,
    double width, {
    required bool hasBeside,
  }) {
    final now = (
      width,
      hasBeside,
      context.nf,
      MediaQuery.textScalerOf(context),
      MediaQuery.boldTextOf(context),
      Localizations.localeOf(context),
    );
    if (_measures case final kept? when _measuredFor == now) return kept;
    _measuredFor = now;
    return _measures = _Measures.of(context, width, hasBeside: hasBeside);
  }

  TitleSources get _search => ref.read(widget.page.sources.notifier);

  /// Brings the section to the top of the page. On a TV, or when a key was used
  /// last, the focus goes to its first card, else to the first check that wants
  /// a person, else to what stands in the slot.
  void focusSources() {
    final box = _boxKey.currentContext;
    if (box == null) return;
    ScrollReveal.reveal(
      box,
      RevealPolicy.browseKeyline(
        context.nf.device == DeviceClass.tv ? _keyline : context.nf.spacing.s16,
      ),
      animate: !reduceMotionOf(context),
    );
    if (InputModality.televisionOf(context) ||
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      _focusFirst([
        ..._firstCard,
        if (ref.read(widget.page.sources).checks.any((row) => row.wantsPerson))
          '$titleSourcesChecksGroup.verify',
        titleSourcesWaitStop,
        titleSourcesSignInStop,
        titleSourcesRetryStop,
        titleDirectLinksStop,
        titleSourcesExtensionsStop,
      ]);
    }
  }

  List<String> get _firstCard => switch (ref.read(widget.page.sources).cards) {
    [final first, ...] => [titleSourceStop(first, 0)],
    _ => const [],
  };

  static const _inSlot = [
    titleSourcesWaitStop,
    titleSourcesSignInStop,
    titleSourcesRetryStop,
    titleSourcesExtensionsStop,
    titleDirectLinksStop,
  ];

  bool _focusFirst(Iterable<String> stops) {
    final engine = FocusEngine.of(context);
    return stops.any((stop) => engine.focusStop(widget.page.routeKey, stop));
  }

  /// Tells a screen reader how many have the title: once the first does, and once
  /// all have answered. The page's button changes with it, and says nothing by
  /// itself. Each provider in between would talk over what is being read.
  void _tell(TitleSourcesState? was, TitleSourcesState now) {
    if (was == null || now.slot != SourcesSlot.cards) return;
    final isFirst = was.slot != SourcesSlot.cards;
    if (!isFirst && !(was.isSearching && !now.isSearching)) return;
    final l10n = AppLocalizations.of(context)!;
    final words =
        '${l10n.availableSources}, '
        '${l10n.titleSourcesHaving(now.having, now.asked)}';
    if (words == _told) return;
    // More may have it before a reader gets to this.
    NfLive.say(context, _told = words, holds: () => mounted && _told == words);
  }

  /// A stop with the focus is about to go: the focus goes to what stands in the
  /// slot now. The cards take it on the one that had it last.
  void _keepFocus() {
    if (!focusShowsIn<TitleSourcesSectionState>(this)) return;
    final had = stopIdOf(FocusManager.instance.primaryFocus);
    if (had == null) return;
    afterFrameFocus(() {
      if (!mounted || stopIdOf(FocusManager.instance.primaryFocus) == had) {
        return;
      }
      if (had == titleDirectLinksStop) {
        // It goes as the title loads again with the key it asked for, and a
        // second OK on that form's Save isn't one on what is here now.
        _secondPressOf(context, ref, widget.page)?.begin();
      }
      final hasCards = _firstCard.isNotEmpty;
      if (hasCards &&
          had != titleSourcesWaitStop &&
          FocusEngine.of(context).requestEntry(_rowGroup)) {
        return;
      }
      if (!_focusFirst([..._firstCard, ..._inSlot])) {
        // Nothing in the slot can be pressed, as at a safe start.
        FocusEngine.of(context).requestEntry('title-actions');
      }
    }, requestFrame: true);
  }

  /// Whether a press is the second of two that were meant as one, on a TV: the
  /// first brought the focus here, from Find sources or from a button that has
  /// gone ([SecondPress]).
  bool get _isSecondPress =>
      _secondPressOf(context, ref, widget.page)?.isResting ?? false;

  /// Opens the page of the provider that has the film, to play it as it opens.
  /// False where none has it.
  bool playTop() {
    final top = ref.read(widget.page.sources).top;
    if (top != null) _open(top, autoPlay: true);
    return top != null;
  }

  /// Opens the page of [card]'s provider over this one, to play as it opens with
  /// [autoPlay]. What waits to play here goes: it would come up over that page.
  void _open(SourceCard card, {bool autoPlay = false}) {
    if (_isOpening || _isSecondPress) return;
    _isOpening = true;
    unawaited(
      WidgetsBinding.instance.endOfFrame.then((_) => _isOpening = false),
    );
    final seed = _search.seedOf(card);
    ref.read(widget.page.press.notifier).drop();
    ref.read(titleSeedsProvider).put(seed);
    unawaited(
      ref
          .read(appNavigatorProvider)
          .openTitle(seed.item.target, autoPlay: autoPlay),
    );
  }

  @override
  Widget build(BuildContext context) {
    final TitleSourcesSection(:page, :inset, :links) = widget;
    final hasOthers = !ref.watch(page.onlyDirectLinks);
    ref.listen(page.sources, _tell);
    final shown = ref.watch(
      page.sources.select(
        (state) => (
          slot: state.slot,
          hasRetry: state.unanswered > 0 && state.canRetry,
          hasSlot: hasOthers || state.slot == SourcesSlot.cards,
        ),
      ),
    );
    if (_shown != null && _shown != shown) _keepFocus();
    _shown = shown;
    final (:hasLinks, :hasCard) = links == null
        ? (hasLinks: false, hasCard: false)
        : ref.watch(
            page.directLinks.select(
              (it) => (
                hasLinks: it != null,
                // One that can have the focus.
                hasCard:
                    it is DirectLinksCard ||
                    it is DirectLinksMissing && it.asksForKey,
              ),
            ),
          );
    if (_hadCard && !hasCard) _keepFocus();
    _hadCard = hasCard;
    final beside = hasLinks && links!.isBeside ? links : null;
    final under = hasLinks && !links!.isBeside ? links : null;
    if (!shown.hasSlot && !hasLinks) {
      // Nobody else is on, and the title hasn't come that links are found by.
      return const SliverToBoxAdapter();
    }
    final spacing = context.nf.spacing;
    final gutter = inset.add(
      EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
    ) as EdgeInsetsDirectional;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: widget.between)),
        FocusGroup(
          id: 'title-sources',
          kind: FocusGroupKind.list,
          // Down from the buttons comes to the cards, and Up from the episodes
          // to the checks.
          entry: FocusEntry.nearest,
          // On the side of the title's own text where the eye finds it, before
          // its seasons.
          order: widget.isOverText ? -3 : -1,
          child: HeldExtentSliver(
            // The page of a TV stands still under the focus.
            holdsFocus: context.nf.device == DeviceClass.tv,
            child: LayoutBuilder(
              key: _boxKey,
              builder: (context, room) {
                final width = room.maxWidth - gutter.horizontal;
                final measures = _measuresOf(
                  context,
                  width,
                  hasBeside: beside != null,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: gutter,
                      child: _Header(
                        page: page,
                        measures: measures,
                        onRetry: _retry,
                      ),
                    ),
                    SizedBox(height: measures.underHeader),
                    if (shown.hasSlot || beside != null)
                      FocusGroup(
                        key: const ValueKey<String>('title-sources-band'),
                        id: 'title-sources-slot',
                        kind: FocusGroupKind.band,
                        order: 1,
                        child: SizedBox(
                          key: const ValueKey<String>('title-sources-slot'),
                          height: measures.slot,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (shown.hasSlot)
                                Expanded(
                                  child: switch (shown.slot) {
                                    SourcesSlot.cards ||
                                    SourcesSlot.asking => _cards(
                                      measures,
                                      hasBeside: beside != null,
                                    ),
                                    _ => Padding(
                                      padding: beside == null
                                          ? gutter
                                          : EdgeInsetsDirectional.only(
                                              start: gutter.start,
                                            ),
                                      child: _Words(
                                        page: page,
                                        width: measures.slotWidth,
                                        onRetry: _retry,
                                        onSignedIn: () =>
                                            _search.retry(everyone: true),
                                        onExtensions: _goToExtensions,
                                      ),
                                    ),
                                  },
                                ),
                              if (beside != null)
                                Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    start: shown.hasSlot
                                        ? spacing.s16
                                        : gutter.start,
                                    end: gutter.end,
                                  ),
                                  child: SizedBox(
                                    width: TitleDirectLinks.widthBeside(
                                      context,
                                    ),
                                    child: beside,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (under != null)
                      FocusGroup(
                        key: const ValueKey<String>('title-direct-band'),
                        id: 'title-direct',
                        kind: FocusGroupKind.band,
                        order: 2,
                        child: Padding(
                          padding: gutter.add(
                            EdgeInsets.only(
                              top: shown.hasSlot ? spacing.s16 : 0,
                            ),
                          ),
                          child: SizedBox(
                            height: _underHeightOf(context, width),
                            child: under,
                          ),
                        ),
                      ),
                    _Checks(
                      page: page,
                      padding: gutter,
                      width: width,
                      onStopsGone: _keepFocus,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// The cards, and whatever stands beside them starts where they end.
  Widget _cards(_Measures measures, {required bool hasBeside}) {
    final row = RouteNote(
      // For the menu, which asks which route the card is on.
      onRoute: (_, _) {},
      child: _SourcesRow(
        page: widget.page,
        inset: widget.inset,
        width: measures.slotWidth,
        onOpen: _open,
        leavesAtEnd: hasBeside,
      ),
    );
    return FocusGroup(
      id: 'title-sources-cards',
      kind: FocusGroupKind.band,
      order: 0,
      leavesAtEnd: hasBeside,
      child: hasBeside
          ? ClipRect(clipper: _EndClip(Directionality.of(context)), child: row)
          : row,
    );
  }

  void _retry() {
    if (_isSecondPress) return;
    // It goes, and the focus with it to a card, which a second press would open.
    _secondPressOf(context, ref, widget.page)?.begin();
    _search.retry();
  }

  void _goToExtensions() {
    if (!_isSecondPress) widget.onExtensions();
  }
}

/// Cuts what scrolls out at the end of a row, and nothing of a card's ring over
/// and under it.
class _EndClip extends CustomClipper<Rect> {
  const _EndClip(this.direction);

  final TextDirection direction;

  static const double _reach = 48;

  @override
  Rect getClip(Size size) => switch (direction) {
    TextDirection.ltr => Rect.fromLTRB(
      -size.width,
      -_reach,
      size.width,
      size.height + _reach,
    ),
    TextDirection.rtl => Rect.fromLTRB(
      0,
      -_reach,
      2 * size.width,
      size.height + _reach,
    ),
  };

  @override
  bool shouldReclip(_EndClip oldClipper) => oldClipper.direction != direction;
}

/// How the parts of the section share its width at the person's text size. None
/// of it depends on what the search has found, so nothing moves as it finds.
@immutable
class _Measures {
  const _Measures._({
    required this.width,
    required this.slotWidth,
    required this.headerLines,
    required this.heading,
    required this.status,
    required this.underHeader,
    required this.slot,
  });

  factory _Measures.of(
    BuildContext context,
    double width, {
    required bool hasBeside,
  }) {
    final tokens = context.nf;
    final l10n = AppLocalizations.of(context)!;
    final scaler = MediaQuery.textScalerOf(context);
    final spacing = tokens.spacing;
    final note = noteStyleOf(context);
    final retry = NfButton.widthOf(context, l10n.retry, size: NfButtonSize.s);
    final count = textSizeOf(
      context,
      l10n.titleSourcesHaving(_many, _many),
      note,
    );
    final words = l10n.titleSourcesUnanswered(_many);
    final heading = textSizeOf(
      context,
      l10n.availableSources,
      tokens.typography.titleM,
    ).width;
    final failed = textSizeOf(context, words, note).width + spacing.s8 + retry;
    final button = buttonHeightOf(context);
    final line = scaledLineHeight(scaler, tokens.typography.titleM);
    final noteLine = scaledLineHeight(scaler, note);
    final isOneLine =
        glyphOf(context) +
            spacing.s8 +
            heading +
            spacing.s16 +
            failed +
            spacing.s16 +
            count.width <=
        width;
    // Beside the count the words may take a second line.
    final left = width - count.width - spacing.s16 - spacing.s8 - retry;
    final isTwoLines =
        !isOneLine && left > 0 && textLinesOf(context, words, note, left) <= 2;
    final status = math.max(button, (isOneLine ? 1 : 2) * noteLine);
    final room = _Said.roomOf(context);
    final beside = TitleDirectLinks.widthBeside(context);
    final slotWidth = hasBeside ? width - beside - spacing.s16 : width;
    final slot = [
      NfSourceCard.heightOf(context),
      for (final said in _Said.all(l10n))
        room.vertical + said.heightOf(context, slotWidth - room.horizontal),
      if (hasBeside) TitleDirectLinks.heightOf(context, beside, isBeside: true),
    ].reduce(math.max);
    return _Measures._(
      width: width,
      slotWidth: slotWidth,
      headerLines: isOneLine
          ? 1
          : isTwoLines
          ? 2
          : 3,
      heading: isOneLine ? math.max(line, status) : line,
      status: status,
      // A line that keeps the room of a button has room under its words.
      underHeader: isOneLine ? spacing.headerToCards : spacing.s4,
      slot: slot,
    );
  }

  /// What the section has between the page's gutters.
  final double width;

  /// What the slot has of that, before what stands beside it.
  final double slotWidth;

  /// How many lines the header has: all of it in one; the count and those that
  /// didn't answer under the heading; or those on a line of their own.
  final int headerLines;

  /// How high the header's first line is, and that with Retry.
  final double heading, status;

  final double underHeader;

  /// How high the slot is, in every state.
  final double slot;

  static double glyphOf(BuildContext context) =>
      context.nf.device == DeviceClass.tv ? tvPx(36) : 20;

  static TextStyle noteStyleOf(BuildContext context) =>
      context.nf.typography.caption.copyWith(color: context.nf.colors.text2);

  @override
  bool operator ==(Object other) =>
      other is _Measures &&
      other.width == width &&
      other.slotWidth == slotWidth &&
      other.headerLines == headerLines &&
      other.heading == heading &&
      other.status == status &&
      other.underHeader == underHeader &&
      other.slot == slot;

  @override
  int get hashCode => Object.hash(
    width,
    slotWidth,
    headerLines,
    heading,
    status,
    underHeader,
    slot,
  );
}

/// The puzzle piece and "Available Sources", a heading; how many have the title;
/// and beside cards how many didn't answer, with Retry. Each has its place from
/// the start.
class _Header extends ConsumerWidget {
  const _Header({
    required this.page,
    required this.measures,
    required this.onRetry,
  });

  final TitlePageKey page;
  final _Measures measures;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(
      page.sources.select(
        (state) => (
          hasCards: state.slot == SourcesSlot.cards,
          having: state.having,
          asked: state.asked,
          unanswered: state.unanswered,
          canRetry: state.canRetry,
        ),
      ),
    );
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context)!;
    final note = _Measures.noteStyleOf(context);
    final isOneLine = measures.headerLines == 1;
    final heading = Row(
      children: [
        Icon(
          NfIcons.puzzle,
          size: _Measures.glyphOf(context),
          color: tokens.colors.text2,
        ),
        SizedBox(width: spacing.s8),
        Expanded(
          child: Semantics(
            container: true,
            header: true,
            headingLevel: 2,
            sortKey: const OrdinalSortKey(0),
            // In large text it is drawn smaller before it is cut.
            child: NfFitLine.label(
              context,
              tokens.typography.titleM,
              Text(
                l10n.availableSources,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.titleM.copyWith(
                  color: tokens.colors.text1,
                ),
                strutStyle: lineStrut(tokens.typography.titleM),
              ),
            ),
          ),
        ),
      ],
    );
    // Heard right after the heading, wherever it stands.
    final count = shown.hasCards
        ? Semantics(
            container: true,
            sortKey: const OrdinalSortKey(1),
            child: Text(
              l10n.titleSourcesHaving(shown.having, shown.asked),
              maxLines: 1,
              style: note,
              strutStyle: lineStrut(note),
            ),
          )
        : null;
    final failed = shown.hasCards && shown.unanswered > 0
        ? Semantics(
            container: true,
            explicitChildNodes: true,
            sortKey: const OrdinalSortKey(2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: NfLettersFeet(
                    child: Text(
                      l10n.titleSourcesUnanswered(shown.unanswered),
                      maxLines: isOneLine ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: note,
                      strutStyle: lineStrut(note),
                    ),
                  ),
                ),
                if (shown.canRetry) ...[
                  SizedBox(width: spacing.s8),
                  NfButton(
                    label: l10n.retry,
                    size: NfButtonSize.s,
                    onPressed: onRetry,
                    stopId: titleSourcesRetryStop,
                    order: 0,
                  ),
                ],
              ],
            ),
          )
        : null;
    final header = switch (measures.headerLines) {
      1 => SizedBox(
        height: measures.heading,
        child: Row(
          children: [
            Expanded(child: heading),
            if (failed != null) ...[SizedBox(width: spacing.s16), failed],
            if (count != null) ...[SizedBox(width: spacing.s16), count],
          ],
        ),
      ),
      2 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: measures.heading, child: heading),
          SizedBox(
            height: measures.status,
            child: Row(
              children: [
                ?count,
                if (failed != null) ...[
                  SizedBox(width: spacing.s16),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: failed,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: measures.heading, child: heading),
          SizedBox(
            height: scaledLineHeight(MediaQuery.textScalerOf(context), note),
            child: count,
          ),
          SizedBox(
            height: measures.status,
            child: failed == null
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: failed,
                  ),
          ),
        ],
      ),
    };
    return Semantics(container: true, explicitChildNodes: true, child: header);
  }
}

/// The cards, or while there is none the grey places they will come to.
class _SourcesRow extends ConsumerStatefulWidget {
  const _SourcesRow({
    required this.page,
    required this.inset,
    required this.width,
    required this.onOpen,
    required this.leavesAtEnd,
  });

  final TitlePageKey page;
  final EdgeInsetsDirectional inset;

  /// Whether the end arrow goes on to what stands beside the row.
  final bool leavesAtEnd;

  /// What the row has between the page's gutters.
  final double width;

  final ValueChanged<SourceCard> onOpen;

  @override
  ConsumerState<_SourcesRow> createState() => _SourcesRowState();
}

class _SourcesRowState extends ConsumerState<_SourcesRow> {
  List<SourceCard> _cards = const [];

  /// From which card on they are new, in the frame they come in. One that is
  /// built later, as the row scrolls to it, has been there.
  int? _newFrom;

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(widget.page.sources.select((state) => state.cards));
    if (cards.length > _cards.length) {
      _newFrom = _cards.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _newFrom = null);
    }
    _cards = cards;
    final l10n = AppLocalizations.of(context)!;
    final width = NfSourceCard.widthOf(context);
    final height = NfSourceCard.heightOf(context);
    final gap = context.nf.device == DeviceClass.tv ? tvPx(18) : 12.0;
    final isWaiting = cards.isEmpty;
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: NfCellRow(
        id: _rowGroup,
        itemCount: isWaiting
            ? math.max(3, (widget.width + gap) ~/ (width + gap))
            : cards.length,
        cellWidth: width,
        height: height,
        gap: gap,
        inset: widget.inset,
        leavesAtEnd: widget.leavesAtEnd,
        // A card stays what it is and where it is, so a new one leaves the
        // others as they were built.
        generation: (isWaiting: isWaiting, language: l10n.localeName),
        itemBuilder: (context, i) =>
            isWaiting ? _WaitingCard(isStop: i == 0) : _cardAt(i, l10n),
      ),
    );
  }

  /// Every poster's menu. It asks this context which route the card is on.
  void _showMenu(SourceCard card, Offset? at) => unawaited(
    showPosterCardMenu(
      context,
      ref,
      ref.read(widget.page.sources.notifier).seedOf(card).item,
      at,
      onViewDetails: () => widget.onOpen(card),
    ),
  );

  Widget _cardAt(int i, AppLocalizations l10n) {
    final card = _cards[i];
    final item = card.hit;
    return _Appears(
      isNew: _newFrom != null && i >= _newFrom!,
      child: Builder(
        builder: (context) => NfSourceCard(
          title: inOwnDirection(context, item.title),
          source: inOwnDirection(context, card.providerName),
          semanticLabel: '${item.title}, ${card.providerName}',
          posterUrl: item.posterUrl,
          posterHeaders: item.posterHeaders,
          onTap: () => widget.onOpen(card),
          onOptions: (at) => _showMenu(card, at),
          moreLabel: l10n.moreOptions,
          stopId: titleSourceStop(card, i),
          order: i,
        ),
      ),
    );
  }
}

/// A grey place as large as a card, still. The first [isStop], which keeps the
/// focus for the card that comes there.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.isStop});

  final bool isStop;

  @override
  Widget build(BuildContext context) {
    final radius = context.nf.radii.group;
    final place = NfSkeleton.box(
      width: NfSourceCard.widthOf(context),
      height: NfSourceCard.heightOf(context),
      radius: radius,
    );
    if (!isStop) return place;
    return NfInteractive(
      kind: NfInteractionKind.artwork,
      stopId: titleSourcesWaitStop,
      order: 0,
      semanticLabel: AppLocalizations.of(context)!.titleSourcesSearching,
      builder: (_, state) => NfFocusRing(
        visible: state.artworkRing,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        placement: NfRingPlacement.artwork,
        child: place,
      ),
    );
  }
}

/// [child], which fades in at its place when it [isNew], and is simply there
/// with Reduce Motion.
class _Appears extends StatefulWidget {
  const _Appears({required this.isNew, required this.child});

  final bool isNew;
  final Widget child;

  @override
  State<_Appears> createState() => _AppearsState();
}

class _AppearsState extends State<_Appears>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shows = AnimationController(
    vsync: this,
    duration: context.nf.motion.imageFade,
    value: widget.isNew && !reduceMotionOf(context) ? 0 : 1,
  );
  bool _hasBegun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasBegun) return;
    _hasBegun = true;
    if (_shows.value < 1) unawaited(_shows.forward());
  }

  @override
  void dispose() {
    _shows.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _shows, child: widget.child);
}

/// Why there is no source to pick in the section, in its own words, or null while
/// there are some, or may still be.
String? noSourcesText(
  TitleSourcesState state,
  LinkFinders finders,
  AppLocalizations l10n, {
  required bool wantsSignIn,
}) => switch (state.slot) {
  SourcesSlot.asking || SourcesSlot.cards => null,
  _ when wantsSignIn && _hasNobody(state) => l10n.wifiSignInTitle,
  _ => _Said.of(state, finders, l10n).title,
};

/// Whether nobody who was asked for the title has it. Those who say so may only
/// have been answered by the page of a Wi-Fi's sign-in.
bool _hasNobody(TitleSourcesState state) => switch (state.slot) {
  SourcesSlot.offline => true,
  SourcesSlot.none => state.asked > 0,
  _ => false,
};

/// Why nobody can be asked for the title. Where something is installed, on or
/// switched off, or that isn't known, nobody is told that nothing is: a plugin can
/// be there that only opens the links of others.
String _nobodyOnText(LinkFinders finders, AppLocalizations l10n) {
  final LinkFinders(:addonsOn, :scrapersOn, :providersOn) = finders;
  final others = [
    if (addonsOn == FindersOn.links) ExtensionSystem.stremio,
    if (scrapersOn == FindersOn.links) ExtensionSystem.nuvio,
  ];
  if (others.isNotEmpty) return notHandledText(l10n, others);
  if (finders.isStarting) return l10n.noResultsFound;
  if (finders.areOff) return l10n.providersAllOff;
  final hasOthers = addonsOn != FindersOn.none || scrapersOn != FindersOn.none;
  return switch (providersOn) {
    FindersOn.links || FindersOn.off => l10n.noResultsFound,
    FindersOn.lists || FindersOn.none when hasOthers => l10n.sourcesEmptyNoneOn,
    // One with live channels is on, and has no such title.
    FindersOn.lists => l10n.noResultsFound,
    FindersOn.none => l10n.homeFirstRunTitle,
  };
}

/// What the slot says without a card: a sentence, what adds to it, and what
/// helps.
@immutable
class _Said {
  const _Said(this.title, {this.lines = const [], this.button});

  /// While the Wi-Fi wants a sign-in.
  _Said.signIn(AppLocalizations l10n)
    : this(l10n.wifiSignInTitle, button: l10n.wifiSignInOpen);

  factory _Said.of(
    TitleSourcesState state,
    LinkFinders finders,
    AppLocalizations l10n,
  ) {
    final TitleSourcesState(:slot, :asked, :unanswered, :canRetry) = state;
    final failed = l10n.titleSourcesUnanswered(unanswered);
    return switch (slot) {
      SourcesSlot.offline => _Said(
        l10n.noInternetConnection,
        button: canRetry ? l10n.retry : null,
      ),
      SourcesSlot.unread => _Said(
        l10n.catalogErrorUnexpected,
        button: l10n.retry,
      ),
      SourcesSlot.nobodyOn => _Said(
        _nobodyOnText(finders, l10n),
        lines: [if (finders.areOff) l10n.providersAllOffBody],
        button: l10n.goToExtensions,
      ),
      SourcesSlot.safeStart => _Said(l10n.extensionsOffThisLaunch),
      // Where nobody answered, nobody said that they have none.
      _ when unanswered > 0 && unanswered == asked => _Said(
        failed,
        button: canRetry ? l10n.retry : l10n.goToExtensions,
      ),
      _ => _Said(
        l10n.noResultsFound,
        lines: [l10n.titleSourcesSearched(asked), if (unanswered > 0) failed],
        button: unanswered > 0 && canRetry ? l10n.retry : l10n.goToExtensions,
      ),
    };
  }

  /// All it can say, for the room of the longest.
  static List<_Said> all(AppLocalizations l10n) => [
    _Said.signIn(l10n),
    _Said.of(
      const TitleSourcesState(
        slot: SourcesSlot.none,
        asked: _many,
        unanswered: _many - 1,
        canRetry: true,
      ),
      const LinkFinders(),
      l10n,
    ),
    for (final slot in [
      SourcesSlot.none,
      SourcesSlot.unread,
      SourcesSlot.safeStart,
    ])
      _Said.of(
        TitleSourcesState(slot: slot, asked: _many),
        const LinkFinders(),
        l10n,
      ),
    for (final finders in const [
      LinkFinders(),
      LinkFinders(addonsOn: FindersOn.lists),
      LinkFinders(providersOn: FindersOn.off),
      LinkFinders(addonsOn: FindersOn.links),
      LinkFinders(scrapersOn: FindersOn.links),
      LinkFinders(addonsOn: FindersOn.links, scrapersOn: FindersOn.links),
    ])
      _Said.of(
        const TitleSourcesState(slot: SourcesSlot.nobodyOn),
        finders,
        l10n,
      ),
    _Said.of(
      const TitleSourcesState(slot: SourcesSlot.offline, canRetry: true),
      const LinkFinders(),
      l10n,
    ),
  ];

  final String title;
  final List<String> lines;
  final String? button;

  static TextStyle titleStyleOf(BuildContext context) =>
      context.nf.typography.label.copyWith(color: context.nf.colors.text1);

  /// What lies between the slot's edge and the words, the hairline included.
  static EdgeInsets roomOf(BuildContext context) {
    final tokens = context.nf;
    return EdgeInsets.symmetric(
          horizontal: tokens.spacing.s16,
          vertical: tokens.spacing.s12,
        ) +
        EdgeInsets.all(tokens.sizes.hairline);
  }

  /// Whether the button stands beside the words, where they keep half of
  /// [width].
  bool isBeside(BuildContext context, double width) {
    final button = this.button;
    return button == null ||
        NfButton.widthOf(context, button, size: NfButtonSize.s) +
                context.nf.spacing.s16 <=
            width / 2;
  }

  /// How high it is, [width] wide.
  double heightOf(BuildContext context, double width) {
    final spacing = context.nf.spacing;
    final button = this.button;
    final beside = isBeside(context, width);
    final room = beside && button != null
        ? width -
              spacing.s16 -
              NfButton.widthOf(context, button, size: NfButtonSize.s)
        : width;
    final words =
        textSizeOf(context, title, titleStyleOf(context), room).height +
        [
          for (final line in lines)
            spacing.s4 +
                textSizeOf(
                  context,
                  line,
                  _Measures.noteStyleOf(context),
                  room,
                ).height,
        ].fold(0.0, (sum, line) => sum + line);
    if (button == null) return words.ceilToDouble();
    final height = buttonHeightOf(context);
    return (beside ? math.max(words, height) : words + spacing.s8 + height)
        .ceilToDouble();
  }
}

/// Why there is no card, in the slot.
class _Words extends ConsumerWidget {
  const _Words({
    required this.page,
    required this.width,
    required this.onRetry,
    required this.onSignedIn,
    required this.onExtensions,
  });

  final TitlePageKey page;

  /// How wide it is, its edge included.
  final double width;
  final VoidCallback onRetry;

  /// Asks again once the person has signed in to the Wi-Fi.
  final VoidCallback onSignedIn;
  final VoidCallback onExtensions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => WifiSignInBuilder(
    hasFailed: ref.watch(page.sources.select(_hasNobody)),
    onSignedIn: onSignedIn,
    builder: (context, open) => _words(context, ref, open),
  );

  /// The words, or, with [onSignIn], that the Wi-Fi wants a sign-in.
  Widget _words(BuildContext context, WidgetRef ref, VoidCallback? onSignIn) {
    final state = ref.watch(page.sources);
    final finders = ref.watch(page.finders);
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.nf.spacing;
    final said = onSignIn == null
        ? _Said.of(state, finders, l10n)
        : _Said.signIn(l10n);
    final label = said.button;
    final (stop, onPressed) = onSignIn != null
        ? (titleSourcesSignInStop, onSignIn)
        : label == l10n.retry
        ? (titleSourcesRetryStop, onRetry)
        : (titleSourcesExtensionsStop, onExtensions);
    final button = label == null
        ? null
        : NfButton(
            // A press that began on another button is none on this one.
            key: ValueKey<String>(stop),
            label: label,
            size: NfButtonSize.s,
            onPressed: onPressed,
            stopId: stop,
            order: 0,
          );
    // One node, which a screen reader hears as it comes.
    final words = Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(said.title, style: _Said.titleStyleOf(context)),
          for (final line in said.lines) ...[
            SizedBox(height: spacing.s4),
            Text(line, style: _Measures.noteStyleOf(context)),
          ],
        ],
      ),
    );
    final tokens = context.nf;
    return Container(
      alignment: AlignmentDirectional.centerStart,
      padding: _Said.roomOf(context),
      // Over the box, so its line takes no room of its own.
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: tokens.colors.hairline,
          width: tokens.sizes.hairline,
        ),
        borderRadius: BorderRadius.circular(tokens.radii.group),
      ),
      child: said.isBeside(context, width - _Said.roomOf(context).horizontal)
          ? Row(
              children: [
                Expanded(child: words),
                if (button != null) ...[SizedBox(width: spacing.s16), button],
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                words,
                SizedBox(height: spacing.s8),
                ?button,
              ],
            ),
    );
  }
}

/// What the box of the site checks shows: a value, so the box is built again
/// only when that changes.
@immutable
class _ShownChecks {
  _ShownChecks(TitleSourcesState state)
    : rows = state.checks,
      isOpen = state.isChecksOpen,
      names = state.isChecksOpen ? state.checkNames : const {};

  final List<SearchCheck> rows;
  final bool isOpen;
  final Map<String, String> names;

  @override
  bool operator ==(Object other) =>
      other is _ShownChecks &&
      other.isOpen == isOpen &&
      listEquals(other.rows, rows) &&
      mapEquals(other.names, names);

  @override
  int get hashCode => Object.hash(isOpen, Object.hashAll(rows), names.length);
}

/// The site checks the search has met, under the slot, while there are any. It
/// comes and goes in one step, which what is under it follows; at once with
/// Reduce Motion, and on a TV while the focus is under it, which stays where it
/// is ([HeldExtentSliver]).
class _Checks extends ConsumerStatefulWidget {
  const _Checks({
    required this.page,
    required this.padding,
    required this.width,
    required this.onStopsGone,
  });

  final TitlePageKey page;
  final EdgeInsetsDirectional padding;

  /// How wide the box is, inside the [padding].
  final double width;

  /// The box goes with the focus on it.
  final VoidCallback onStopsGone;

  @override
  ConsumerState<_Checks> createState() => _ChecksState();
}

class _ChecksState extends ConsumerState<_Checks>
    with SingleTickerProviderStateMixin {
  late final AnimationController _height = AnimationController(
    vsync: this,
    duration: context.nf.motion.pageFade,
  )..addStatusListener(_onStatus);

  /// What the box shows, also while it goes.
  _ShownChecks? _last;

  bool? _stands;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || _stands != false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _stands == false) setState(() => _last = null);
    });
  }

  @override
  void dispose() {
    _height.dispose();
    super.dispose();
  }

  void _follow({required bool stands}) {
    final before = _stands;
    if (before == stands) return;
    _stands = stands;
    if (before == true &&
        (stopIdOf(FocusManager.instance.primaryFocus)
                ?.startsWith('$titleSourcesChecksGroup.') ??
            false)) {
      widget.onStopsGone();
    }
    if (before == null ||
        reduceMotionOf(context) ||
        context.nf.device == DeviceClass.tv &&
            HeldExtentSliver.isFocusUnder(context)) {
      _height.value = stands ? 1 : 0;
      if (!stands) _last = null;
    } else {
      unawaited(stands ? _height.forward() : _height.reverse());
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = ref.watch(widget.page.sources.select(_ShownChecks.new));
    final stands = shown.rows.isNotEmpty;
    if (stands) _last = shown;
    _follow(stands: stands);
    final last = _last;
    if (last == null) return const SizedBox.shrink();
    TitleSources search() => ref.read(widget.page.sources.notifier);
    final second = _secondPressOf(context, ref, widget.page);
    void verify(VoidCallback check) {
      if (!(second?.isResting ?? false)) check();
    }

    return FocusGroup(
      id: 'title-sources-under',
      kind: FocusGroupKind.list,
      entry: FocusEntry.first,
      order: 3,
      child: SizeTransition(
        sizeFactor: _height,
        alignment: AlignmentDirectional.topStart,
        child: ExcludeFocus(
          excluding: !stands,
          child: Padding(
            padding: widget.padding.add(
              EdgeInsets.only(top: context.nf.spacing.s16),
            ),
            child: SiteChecksBox(
              groupId: titleSourcesChecksGroup,
              rows: last.rows,
              open: last.isOpen,
              names: last.names,
              width: widget.width,
              onOpen: (isOpen) => search().openChecks(isOpen),
              onVerify: (host) =>
                  verify(() => unawaited(search().verify(host))),
              onVerifyAll: () => verify(
                () => search().verifyAll(
                  stands: () => siteChecksStillShow(context),
                ),
              ),
              onUnsilence: (host) {
                // Its button goes, and the focus to Verify.
                second?.begin();
                search().unsilence(host);
              },
            ),
          ),
        ),
      ),
    );
  }
}

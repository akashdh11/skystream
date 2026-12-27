/// What stands still over the sources panel's list (plan 4A, §3): its header
/// and its strip.
library;

import 'dart:math' as math;

import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfFitLine,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfOwnWay,
        NfProgressBar,
        tvPx;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/downloads/download_look.dart';
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadState;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProgress, DebridProvider, DebridStep;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart' show textLinesOf;
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;
import 'package:skystream/features/title/application/sources_debrid.dart';
import 'package:skystream/features/title/application/sources_view_controller.dart';
import 'package:skystream/features/title/application/title_seasons.dart'
    show seasonNumberOf;
import 'package:skystream/features/title/presentation/sources_by_hand.dart'
    show nameOfAim;
import 'package:skystream/features/title/presentation/sources_search.dart'
    show sourcesSearchStop;
import 'package:skystream/features/title/presentation/title_panel.dart'
    show TitlePanelPlace;
import 'package:skystream/features/title/presentation/title_words.dart'
    show episodeNumberOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the button that opens the search by hand.
const String sourcesByHandStop = 'sources-by-hand';

/// The panel's name, whose links it lists, and its buttons.
///
/// The name is the route's, to a screen reader. On a low window, a phone on its
/// side, the strip's button stands before the header's own ([first]), which
/// leaves the list the room.
class SourcesPanelHeader extends ConsumerWidget {
  const SourcesPanelHeader({
    super.key,
    required this.request,
    required this.surface,
    this.download,
    this.firstOf,
    required this.side,
    this.first,
    required this.onSearch,
    required this.onSearchByHand,
    required this.onRefresh,
    required this.onClose,
  });

  final SourcesRequest request;
  final TitlePanelPlace surface;

  /// The download of what the links are for, which the line under the name begins
  /// with while there is one: "Downloaded · S1 E4 · The Lighthouse".
  final ProviderListenable<DownloadState?>? download;

  /// Of how many it is the first that are saved at once, which the line then
  /// begins with: "First of 12 · S1 E4 · The Lighthouse". Null for one alone.
  final int? firstOf;

  /// The room at each side.
  final double side;

  /// The strip's button ([SourcesStripButton]), if the strip has none.
  final Widget? first;

  /// Opens the search, or puts it away.
  final VoidCallback onSearch;

  /// Asks which title Nuvio's scrapers are to be asked for.
  final VoidCallback onSearchByHand;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  /// How small the name gets beside the buttons, as a share of its usual size.
  static const double _leastName = .8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (name, canSearch, isSearching, canSearchByHand, aim) = ref.watch(
      sourcesViewControllerProvider(request).select(
        (view) => (
          view.title,
          view.canSearch,
          view.isSearching,
          view.canSearchByHand,
          view.aim,
        ),
      ),
    );
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final type = tokens.typography;
    final tv = surface == TitlePanelPlace.tv;
    final nameStyle = (tv ? type.titleL : type.titleM).copyWith(
      color: tokens.colors.text1,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final letters = nameStyle.fontSize!;
    final way = NfOwnWay.ofName(context, name);
    final title = Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      namesRoute: true,
      // On one line at every size of text. Beside the buttons it is set smaller
      // before it is cut.
      child: NfFitLine(
        least: _leastName * math.min(1, letters / scaler.scale(letters)),
        child: Text(
          name,
          textDirection: way.textDirection,
          textAlign: way.textAlign,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: nameStyle,
        ),
      ),
    );
    final saved = switch (download) {
      null => null,
      final download => ref.watch(
        download.select(
          (state) => state == null ? null : DownloadShown.of(state),
        ),
      ),
    };
    final subtitle = Text(
      [
        ?saved?.nameOn(l10n),
        if (firstOf case final count?) l10n.titleDownloadFirstOf(count),
        inOwnDirection(context, aim == null ? _whose(l10n) : _aimed(l10n, aim)),
      ].join(' · '),
      // Beside the buttons of a side sheet one line of large text holds two words.
      maxLines: surface == TitlePanelPlace.side && type.isLarge(scaler) ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: type.label.copyWith(
        color: tokens.colors.text2,
        fontWeight: FontWeight.w400,
      ),
    );

    final (style, size) = switch (surface) {
      TitlePanelPlace.sheet => (NfIconButtonStyle.tonal, NfButtonSize.s),
      TitlePanelPlace.side => (NfIconButtonStyle.ghost, NfButtonSize.m),
      TitlePanelPlace.tv => (NfIconButtonStyle.tonal, NfButtonSize.m),
    };
    final sizes = tokens.sizes;
    final disc = size == NfButtonSize.s ? sizes.buttonS : sizes.buttonM;
    // Each has a key: the search comes before one that may have the focus.
    final buttons = [
      if (canSearch)
        NfIconButton(
          key: const ValueKey(sourcesSearchStop),
          icon: isSearching ? NfIcons.searchOff : NfIcons.search,
          tooltip: isSearching
              ? l10n.addonSourcesCloseSearchTooltip
              : l10n.addonSourcesSearchTooltip,
          onPressed: onSearch,
          style: style,
          size: size,
          stopId: sourcesSearchStop,
          order: 0,
        )
      else
        // Its room, so that the name keeps its lines as the first link comes.
        SizedBox(width: tv ? disc : sizes.touchTarget),
      if (canSearchByHand)
        NfIconButton(
          key: const ValueKey(sourcesByHandStop),
          icon: NfIcons.searchByHand,
          tooltip: l10n.sourcesByHand,
          onPressed: onSearchByHand,
          style: style,
          size: size,
          stopId: sourcesByHandStop,
          order: 1,
        ),
      NfIconButton(
        key: const ValueKey('sources-refresh'),
        icon: NfIcons.refresh,
        tooltip: l10n.sourcesRefresh,
        onPressed: onRefresh,
        style: style,
        size: size,
        stopId: 'sources-refresh',
        order: 2,
      ),
      // A TV's remote has Back.
      if (!tv)
        NfIconButton(
          key: const ValueKey('sources-close'),
          icon: NfIcons.close,
          tooltip: l10n.close,
          onPressed: onClose,
          style: style,
          size: size,
          stopId: 'sources-close',
          order: 3,
        ),
    ];

    // Off a TV a button's box is larger than its disc, for a finger. The disc
    // keeps to the side, and to the middle of the name's line.
    final box = tv ? disc : sizes.touchTarget;
    final drop = surface == TitlePanelPlace.side
        ? (box - scaledLineHeight(scaler, nameStyle)).clamp(0.0, box) / 2
        : 0.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: side,
        end: tv ? side : side - (sizes.touchTarget - disc) / 2,
        bottom: tv ? tokens.spacing.s12 : 4,
      ),
      child: Row(
        crossAxisAlignment: surface == TitlePanelPlace.sheet
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: drop),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, subtitle],
              ),
            ),
          ),
          SizedBox(width: tokens.spacing.s12),
          FocusGroup(
            id: 'sources-header',
            kind: FocusGroupKind.row,
            // By number, as the strip's: either may come after the list.
            order: 0,
            // With no button in the strip nothing stands under these but the
            // list.
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              includeSemantics: false,
              onKeyEvent: first == null ? null : _downToList,
              child: SizedBox(
                height: box,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: tv ? tokens.spacing.tvControlGap : 0,
                  children: [?first, ...buttons],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The title the scrapers are asked for by hand, and which episode of it.
  String _aimed(AppLocalizations l10n, NuvioAim aim) {
    final searching = l10n.sourcesSearchingFor(nameOfAim(l10n, aim));
    final episode = request.episode;
    if (episode == null || episode.episode <= 0) return searching;
    final number = episodeNumberOf(
      episode,
      l10n,
      seasonNumberOf(request.title, episode),
    );
    return '$searching · $number';
  }

  /// The film's title, or the episode's number and name.
  String _whose(AppLocalizations l10n) {
    final Episode? episode = request.episode;
    final title = request.title.item.title;
    if (episode == null) return title;
    final name = episode.name.trim();
    // A part or a copy without a number is called by its name alone.
    if (episode.episode <= 0) return name.isEmpty ? title : name;
    final number = episodeNumberOf(
      episode,
      l10n,
      seasonNumberOf(request.title, episode),
    );
    return name.isEmpty ? number : '$number · $name';
  }
}

/// The stop of the button that ends debrid's ask.
const String sourcesCancelStop = 'sources-cancel';

/// How far the search is or what came of it, with a bar under it while it
/// runs, and the button that opens Details ([button]).
///
/// While a picked torrent is on its way through debrid, all three are that's:
/// its step, how much is fetched, and Cancel. The strip stays as
/// high as it was, and the search goes on behind it.
///
/// A screen reader hears the end of the search, and each of debrid's steps, but
/// neither the ticks of the counter nor those of a percentage. The bar's room
/// stays when it goes, so nothing under it moves.
class SourcesStrip extends StatelessWidget {
  const SourcesStrip({
    super.key,
    required this.request,
    required this.surface,
    required this.isLow,
    required this.side,
    required this.button,
  });

  final SourcesRequest request;
  final TitlePanelPlace surface;

  /// Whether the window is so low that the list needs the room.
  final bool isLow;

  /// The room at each side.
  final double side;

  /// [SourcesStripButton], or null where it stands in the header.
  final Widget? button;

  /// How far the text of a button without a fill stands in from its edge.
  static const double _textButtonInset = 12;

  @override
  Widget build(BuildContext context) {
    final tv = surface == TitlePanelPlace.tv;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: side,
            end: tv || button == null ? side : side - _textButtonInset,
          ),
          child: LayoutBuilder(
            builder: (context, room) => Row(
              children: [
                Expanded(
                  child: _Said(
                    request,
                    mostLines: isLow ? 2 : 4,
                    besideCancel:
                        room.maxWidth -
                        (button == null
                            ? 0
                            : context.nf.spacing.s12 +
                                  SourcesStripButton.cancelWidthOf(
                                    context,
                                    surface,
                                  )),
                  ),
                ),
                if (button case final button?) ...[
                  SizedBox(width: context.nf.spacing.s12),
                  FocusGroup(
                    id: 'sources-strip',
                    kind: FocusGroupKind.row,
                    order: 1,
                    child: button,
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          // A TV's button has a fill, which the bar must not touch, and without a
          // button the line is only as high as its text.
          padding: EdgeInsets.fromLTRB(
            side,
            tv
                ? tvPx(8)
                : button == null
                ? context.nf.spacing.s4
                : 0,
            side,
            0,
          ),
          child: SizedBox(height: tv ? tvPx(6) : 4, child: _Bar(request)),
        ),
      ],
    );
  }
}

/// The strip's button: it opens Details, or puts them away ([isDetailsOpen]).
/// While debrid works on a picked torrent it is Cancel ([onCancel]).
class SourcesStripButton extends ConsumerWidget {
  const SourcesStripButton({
    super.key,
    required this.request,
    required this.surface,
    required this.isDetailsOpen,
    required this.onDetails,
    required this.onCancel,
  });

  final SourcesRequest request;
  final TitlePanelPlace surface;
  final ValueNotifier<bool> isDetailsOpen;
  final VoidCallback onDetails;
  final VoidCallback onCancel;

  /// Before the header's own buttons, where it stands among them.
  static const int _order = -1;

  static NfButtonStyle _styleOn(TitlePanelPlace surface) =>
      surface == TitlePanelPlace.tv ? NfButtonStyle.tonal : NfButtonStyle.text;

  /// How wide it is as Cancel.
  static double cancelWidthOf(BuildContext context, TitlePanelPlace surface) =>
      NfButton.widthOf(
        context,
        AppLocalizations.of(context)!.cancel,
        style: _styleOn(surface),
        size: NfButtonSize.s,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tv = surface == TitlePanelPlace.tv;
    final style = _styleOn(surface);
    final isAsking = ref.watch(
      sourcesDebridProvider(request).select((wait) => wait != null),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _downToList,
      child: isAsking
          ? NfButton(
              label: l10n.cancel,
              onPressed: onCancel,
              style: style,
              size: NfButtonSize.s,
              stopId: sourcesCancelStop,
              order: _order,
            )
          : ValueListenableBuilder(
              valueListenable: isDetailsOpen,
              builder: (context, isOpen, _) => NfButton(
                label: isOpen ? l10n.sourcesDetailsHide : l10n.sourcesDetails,
                onPressed: onDetails,
                style: style,
                size: NfButtonSize.s,
                icon: !tv
                    ? null
                    : isOpen
                    ? NfIcons.chevronUp
                    : NfIcons.chevronDown,
                stopId: 'sources-details',
                order: _order,
              ),
            ),
    );
  }
}

/// Down goes to the topmost line of what is over the links, and not to the
/// one the list remembers.
KeyEventResult _downToList(FocusNode node, KeyEvent event) {
  final from = FocusManager.instance.primaryFocus;
  final context = node.context;
  if (event is KeyUpEvent ||
      event.logicalKey != LogicalKeyboardKey.arrowDown ||
      from == null ||
      context == null) {
    return KeyEventResult.ignored;
  }
  final went = FocusEngine.of(context).requestEntryNear(
    'sources.leading',
    from: from,
    direction: TraversalDirection.down,
  );
  return went ? KeyEventResult.handled : KeyEventResult.ignored;
}

/// The counter, then the result; in its place debrid's step, while there is one.
///
/// The counter keeps its room meanwhile, and that is from the start as many lines as
/// the longest step takes. So none is cut, and none moves the list. In large text, what
/// would be higher than [mostLines] is written smaller ([_SaidState._fitted]).
///
/// To a screen reader all of them are the words of one place, which is there from
/// the start: Android says the words that a place gets, and not a place that
/// comes with its words.
class _Said extends ConsumerStatefulWidget {
  const _Said(
    this.request, {
    required this.mostLines,
    required this.besideCancel,
  });

  final SourcesRequest request;
  final int mostLines;

  /// How wide a step may be: Cancel stands beside it.
  final double besideCancel;

  @override
  ConsumerState<_Said> createState() => _SaidState();
}

class _SaidState extends ConsumerState<_Said> {
  /// How many lines the longest step takes, or null while that has to be measured.
  int? _lines;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lines = null;
  }

  @override
  void didUpdateWidget(_Said old) {
    super.didUpdateWidget(old);
    if (old.besideCancel != widget.besideCancel ||
        old.mostLines != widget.mostLines) {
      _lines = null;
    }
  }

  int _linesOf(AppLocalizations l10n, TextStyle style) {
    final isLarge = context.nf.typography.isLarge(
      MediaQuery.textScalerOf(context),
    );
    return [
      for (final progress in <DebridProgress?>[
        null,
        for (final step in DebridStep.values)
          for (final percent
              in step == DebridStep.fetching ? [null, 100] : [null])
            // The longest of their names.
            (step: step, service: DebridProvider.realDebrid, percent: percent),
      ])
        textLinesOf(
          context,
          debridStepOf(l10n, progress),
          style,
          math.max(0, widget.besideCancel),
        ),
    ].reduce(math.max).clamp(isLarge ? 2 : 1, widget.mostLines);
  }

  /// [text], no higher than [lines] of the person's text size. One that is longer is
  /// written as much smaller as it has to be, and never smaller than without that size.
  Widget _fitted(String text, {required int lines, required TextStyle style}) {
    final whole = MediaQuery.textScalerOf(context);
    final height = lines * scaledLineHeight(whole, style);
    int mostIn(TextScaler scaler) =>
        (height / scaledLineHeight(scaler, style) + .01).floor();
    final plain = style.fontSize!;
    final growth = whole.scale(plain) / plain;
    var scaler = whole;
    for (
      var share = .95;
      growth * share >= 1 &&
          textLinesOf(
                context,
                text,
                style,
                math.max(0, widget.besideCancel),
                scaler: scaler,
              ) >
              mostIn(scaler);
      share -= .05
    ) {
      scaler = TextScaler.linear(growth * share);
    }
    return Text(
      text,
      textScaler: scaler,
      maxLines: mostIn(scaler),
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final (text, isGathering) = ref.watch(
      sourcesViewControllerProvider(request)
          .select((view) => (view.status.text, view.status.isGathering)),
    );
    final wait = ref.watch(sourcesDebridProvider(request));
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final style = tokens.typography.label.copyWith(color: tokens.colors.text2);
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    final lines = _lines ??= _linesOf(l10n, style);
    final said = text == null ? '' : inOwnDirection(context, text);
    return Semantics(
      container: true,
      liveRegion: wait != null || !isGathering && text != null,
      label: wait == null
          ? said
          : debridStepOf(l10n, wait.progress, says: false),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: lines * line),
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Visibility.maintain(
                visible: wait == null,
                child: _fitted(said, lines: math.max(2, lines), style: style),
              ),
              if (wait != null)
                _fitted(
                  debridStepOf(l10n, wait.progress),
                  lines: lines,
                  style: style,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What debrid does for a torrent at [progress], null for its start. The share
/// it has fetched is left out unless [says], for a screen reader, which hears a
/// step once.
String debridStepOf(
  AppLocalizations l10n,
  DebridProgress? progress, {
  bool says = true,
}) {
  if (progress == null) return l10n.checkingDebrid;
  final (:step, :service, :percent) = progress;
  return switch (step) {
    DebridStep.sending => l10n.sourcesDebridSending(service.label),
    DebridStep.reading => l10n.sourcesDebridReading,
    DebridStep.fetching when percent != null && says =>
      l10n.sourcesDebridFetching(service.label, percent),
    DebridStep.fetching => l10n.sourcesDebridPreparing(service.label),
    DebridStep.unlocking => l10n.sourcesDebridUnlocking,
  };
}

/// How much of the search is over, while it runs, or how much debrid has
/// fetched. The line over it says it to a screen reader.
class _Bar extends ConsumerWidget {
  const _Bar(this.request);

  final SourcesRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (share, isGathering) = ref.watch(
      sourcesViewControllerProvider(request)
          .select((view) => (view.status.share, view.status.isGathering)),
    );
    final wait = ref.watch(sourcesDebridProvider(request));
    if (wait != null) {
      final percent = wait.progress?.percent;
      return NfProgressBar(value: percent == null ? null : percent / 100);
    }
    return isGathering ? NfProgressBar(value: share) : const SizedBox.shrink();
  }
}

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        InitialFocus,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIcons,
        tvPx;
import 'package:sky_core/sky_core.dart' show StremioTitle;
import 'package:skystream/common/widgets/text_size.dart' show buttonHeightOf;
import 'package:skystream/features/title/application/title_first.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_sources.dart'
    show SourcesSlot, TitleSourcesState;
import 'package:skystream/features/title/presentation/download_control.dart'
    show TitleDownloadLine;
import 'package:skystream/features/title/presentation/on_art.dart'
    show quietUnderButtons;
import 'package:skystream/features/title/presentation/title_actions.dart';
import 'package:skystream/features/title/presentation/title_last_buttons.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleSizes;
import 'package:skystream/features/title/presentation/title_menu.dart';
import 'package:skystream/features/title/presentation/title_progress.dart'
    show playKeepsRoom, usualProgressOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of Find sources, and of Search add-ons in its place.
const String titleFindStreamsStop = 'title-find-streams';

/// What can be done with a title that no provider gave, under its facts (plan 4D,
/// 4D-R5; Tasks 4D-5 and 4D-7): "Find sources", which goes to its Available
/// Sources, and is Play once one of them is the film itself; or "Search add-ons",
/// for a Stremio title and for one that only add-ons can have
/// (`titleSearchesAddons`); Play before it, for a title the person had begun, or
/// whose own add-on has its links; Bookmark; and its trailer.
///
/// [first] says which of the first two stand there. It is known before any button
/// is drawn, so none comes in front of another. What comes later has its room from
/// the start: Bookmark, and Trailer, the last of them but for a Download that is
/// known only after it.
///
/// On a phone the first one fills the line beside Bookmark's disc, and with Play
/// there Find sources lies under both, and Download under that. Where large text
/// leaves no room for the disc, each has a line of its own. A phone has no Trailer:
/// the row of trailers is on its page. Under the last button stands who the search
/// asks ([TitleAddonsLine]).
///
/// When Play goes, the button after it comes into its place, and Bookmark, and all
/// that is under the buttons, stays where it is.
class TitleFindActions extends ConsumerStatefulWidget {
  const TitleFindActions({
    super.key,
    required this.page,
    required this.sizes,
    required this.first,
    required this.onPlay,
    required this.onFind,
    this.spare = 0,
    this.isSpareKept = true,
  });

  final TitlePageKey page;
  final TitleSizes sizes;
  final TitleFirst first;
  final VoidCallback onPlay;
  final VoidCallback onFind;

  /// How much of the room at the end only a line of all the buttons may take, and
  /// whether it stays so ([TitleButtonsLine]).
  final double spare;
  final bool isSpareKept;

  @override
  ConsumerState<TitleFindActions> createState() => _TitleFindActionsState();
}

class _TitleFindActionsState extends ConsumerState<TitleFindActions> {
  final LastButtons _last = LastButtons();

  /// Whether Play stands on this page, or stood there: a phone's line is laid out
  /// for it, also once it has gone.
  bool _hadPlay = false;

  @override
  Widget build(BuildContext context) {
    final TitleFindActions(
      :page,
      :sizes,
      :first,
      :onPlay,
      :onFind,
      :spare,
      :isSpareKept,
    ) = widget;
    final spacing = context.nf.spacing;
    final (:hasPlay, :canPlay, :hasFind) = first;
    _hadPlay |= hasPlay;
    // [place] is where Play stands in a wide page's line, or stood.
    Widget? playOf([TitlePlayPlace? place]) => hasPlay
        ? TitlePlayButton(
            page: page,
            sizes: sizes,
            place: place,
            onPressed: canPlay ? onPlay : null,
          )
        : null;
    Widget? findOf([TitlePlayPlace? place]) => hasFind
        ? TitleFindButton(
            page: page,
            isFirst: !hasPlay,
            sizes: sizes,
            playWidth: place?.width,
            onPressed: onFind,
          )
        : null;
    final asked = hasFind && page.target is StremioTitle
        ? TitleAddonsLine(page: page)
        : null;
    Widget group(FocusGroupKind kind, Widget buttons, {int order = -4}) =>
        FocusGroup(
          id: order == -4 ? 'title-actions' : 'title-actions-first',
          kind: kind,
          // On into the episodes beside the story.
          leavesAtEnd: true,
          order: order,
          child: buttons,
        );
    Widget entered(Widget buttons) => hasPlay || hasFind
        ? InitialFocus(
            stopId: hasPlay && canPlay ? titlePlayStop : titleFindStreamsStop,
            child: buttons,
          )
        : buttons;
    if (sizes.isWide) {
      final findWidth = TitleFindButton.widthOf(
        context,
        searches: ref.watch(page.searchesAddons),
      );
      // As wide too once Play has gone.
      final isPlaced = hasPlay || ref.watch(_playIsGone(page));
      final keepsRoom = isPlaced && playKeepsRoom(ref, page);
      final hasDownload = ref.watch(page.ownSave.select((it) => it != null));
      final buttons = group(
        FocusGroupKind.row,
        LayoutBuilder(
          builder: (context, room) {
            final line = TitleButtonsLine.of(
              context,
              room: room.maxWidth,
              spare: spare,
              isSpareKept: isSpareKept,
              first: isPlaced ? titlePlayWidthOf(context) : findWidth,
              whole: keepsRoom
                  ? titlePlayWidthOf(
                      context,
                      progress: usualProgressOf(context),
                    )
                  : null,
              find: isPlaced && hasFind ? findWidth : null,
              hasDownload: hasDownload,
              // TMDB has some for nearly all of its own.
              hasTrailers: page.target is! StremioTitle,
            );
            return Padding(
              padding: EdgeInsetsDirectional.only(end: line.isOne ? 0 : spare),
              child: Wrap(
                spacing: spacing.s12,
                runSpacing: spacing.s12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ?playOf(line.play),
                  ?findOf(line.play),
                  if (line.hasWords)
                    TitleBookmarkPlace(page: page)
                  else
                    TitleBookmarkButton(page: page, hasWord: false),
                  TitleMenuButton(page: page),
                  ..._last.of(
                    ref,
                    page,
                    sizes: sizes,
                    hasRoom: line.hasTrailer,
                    hasWords: line.hasWords,
                  ),
                ],
              ),
            );
          },
        ),
      );
      return entered(
        asked == null
            ? buttons
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing.s8,
                children: [
                  buttons,
                  Padding(
                    padding: EdgeInsetsDirectional.only(end: spare),
                    child: asked,
                  ),
                ],
              ),
      );
    }
    final play = playOf(), find = findOf();
    final main = play ?? find;
    if (main == null) {
      final hasMark = ref.watch(page.bookmark.select((mark) => mark != null));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasMark)
            group(
              FocusGroupKind.row,
              Wrap(
                spacing: spacing.s8,
                runSpacing: spacing.s8,
                children: [
                  TitleBookmarkButton(page: page, hasWord: true),
                  TitleMenuButton(page: page),
                ],
              ),
            ),
          TitleDownloadLine(page: page, sizes: sizes),
        ],
      );
    }
    final under = play == null ? null : find;
    final width = _hadPlay
        ? titlePlayWidthOf(context)
        : TitleFindButton.widthOf(
            context,
            searches: ref.watch(page.searchesAddons),
            hasIcon: false,
          );
    final besideDisc =
        width +
        spacing.s8 +
        context.nf.sizes.touchTarget +
        spacing.s8 +
        titleMenuWidthOf(context);
    final buttons = LayoutBuilder(
      builder: (context, room) {
        if (besideDisc > room.maxWidth) {
          return group(
            FocusGroupKind.list,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing.s8,
              children: [
                main,
                ?under,
                TitleBookmarkLine(
                  page: page,
                  mark: TitleBookmarkPlace(page: page),
                ),
              ],
            ),
          );
        }
        final line = Row(
          children: [
            Expanded(child: main),
            SizedBox(width: spacing.s8),
            TitleBookmarkButton(page: page, hasWord: false),
            SizedBox(width: spacing.s8),
            TitleMenuButton(page: page),
          ],
        );
        if (under == null) return group(FocusGroupKind.row, line);
        return group(
          FocusGroupKind.list,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing.s8,
            children: [group(FocusGroupKind.row, line, order: 0), under],
          ),
        );
      },
    );
    // As high as the button that has come up from there. Download stays where it is,
    // and the line about the add-ons comes up under the last button.
    final left = asked != null && ref.watch(_playIsGone(page))
        ? SizedBox(height: spacing.s8 + buttonHeightOf(context, NfButtonSize.l))
        : null;
    final hasDownload = ref.watch(page.ownSave.select((it) => it != null));
    return entered(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          buttons,
          if (hasDownload) ?left,
          TitleDownloadLine(page: page, sizes: sizes),
          if (asked != null)
            Padding(
              padding: EdgeInsets.only(top: spacing.s8),
              child: asked,
            ),
          if (!hasDownload) ?left,
        ],
      ),
    );
  }
}

/// Whether a Stremio title's Play stood on its page, and went while it was looked
/// at.
ProviderListenable<bool> _playIsGone(TitlePageKey page) =>
    page.own.select((own) => own.isGone);

/// "Find sources", or "Search add-ons", which says for which episode: white where
/// it [isFirst].
///
/// Where it [isFirst], "Find sources" says how far that is: "Play" once a
/// provider surely has the film ([TitleSourcesState.top]), "Searching…" until
/// then, and "Choose a source" once all have answered and only a person can tell.
///
/// Where the title's Play has gone it is as wide as both were, unless the page is
/// a phone's, where it fills the line.
class TitleFindButton extends ConsumerWidget {
  const TitleFindButton({
    super.key,
    required this.page,
    required this.isFirst,
    required this.sizes,
    this.playWidth,
    required this.onPressed,
  });

  final TitlePageKey page;
  final bool isFirst;
  final TitleSizes sizes;

  /// How wide the title's Play was, which has gone, or null for what it is without
  /// anything to go on with.
  final double? playWidth;
  final VoidCallback onPressed;

  /// How wide it is with the longest of its usual labels: those for the add-ons'
  /// links where it [searches] for them. On a phone it can stand without its icon.
  static double widthOf(
    BuildContext context, {
    required bool searches,
    bool hasIcon = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return [
          if (searches) ...[
            l10n.stremioSearchAddons,
            l10n.stremioSearchAddonsForEpisode(10, 10),
            l10n.nuvioSearchForStreams,
            l10n.titleOpening,
          ] else
            for (final step in _FindStep.values) step.labelOf(l10n),
        ]
        .map((label) => _widthOf(context, label, hasIcon: hasIcon))
        .reduce(math.max);
  }

  static double _widthOf(
    BuildContext context,
    String label, {
    bool hasIcon = true,
  }) => NfButton.widthOf(
    context,
    label,
    style: NfButtonStyle.filled,
    size: NfButtonSize.l,
    icon: hasIcon,
  );

  /// What a phone's line of [width] has room for: [label], without the icon where
  /// that needs its room, or else the shortest name of the same.
  static ({String label, bool hasIcon}) _faceFor(
    BuildContext context,
    String label,
    AppLocalizations l10n,
    double width,
  ) {
    for (final words in [label, l10n.titleFindStreams]) {
      for (final hasIcon in [true, false]) {
        if (_widthOf(context, words, hasIcon: hasIcon) <= width) {
          return (label: words, hasIcon: hasIcon);
        }
      }
    }
    return (label: l10n.titleFindStreams, hasIcon: false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final searches = ref.watch(page.searchesAddons);
    final step = searches || !isFirst
        ? _FindStep.find
        : ref.watch(page.sources.select(_FindStep.of));
    final label = searches ? _searchLabel(ref, l10n) : step.labelOf(l10n);
    Widget buttonOf(({String label, bool hasIcon}) face) => NfButton(
      label: face.label,
      icon: !face.hasIcon
          ? null
          : step == _FindStep.play
          ? NfIcons.play
          : NfIcons.search,
      // Every button of a TV rests the same: the kit draws the focus.
      style: isFirst && sizes != TitleSizes.tv
          ? NfButtonStyle.filled
          : NfButtonStyle.tonal,
      size: NfButtonSize.l,
      onPressed: onPressed,
      stopId: titleFindStreamsStop,
      order: 1,
    );
    if (!sizes.isWide) {
      return LayoutBuilder(
        builder: (context, room) =>
            buttonOf(_faceFor(context, label, l10n, room.maxWidth)),
      );
    }
    final button = buttonOf((label: label, hasIcon: true));
    if (!searches && !isFirst) return button;
    // What it says comes later, and changes with the season.
    var width = widthOf(context, searches: searches);
    if (isFirst && ref.watch(_playIsGone(page))) {
      width +=
          (playWidth ?? titlePlayWidthOf(context)) +
          (sizes == TitleSizes.tv ? tvPx(24) : context.nf.spacing.s12);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: width),
      child: button,
    );
  }

  String _searchLabel(WidgetRef ref, AppLocalizations l10n) {
    // Play says so itself, where it stands.
    if (isFirst && ref.watch(page.opensPlay)) return l10n.titleOpening;
    return switch (ref.watch(page.addonSearch)) {
      (episode: final episode?, season: final season?)
          when episode.hasNumber && season > 0 =>
        l10n.stremioSearchAddonsForEpisode(season, episode.episode),
      _ when ref.watch(page.finders.select((it) => it.scrapers > 0)) =>
        l10n.nuvioSearchForStreams,
      _ => l10n.stremioSearchAddons,
    };
  }
}

/// How far the search for a title's sources is, as its button says it.
enum _FindStep {
  /// Some provider may still have it.
  search,

  /// A provider surely has the film.
  play,

  /// All have answered, with titles that a person has to choose from.
  choose,

  /// None has it, or nobody could be asked.
  find;

  static _FindStep of(TitleSourcesState sources) => switch (sources) {
    TitleSourcesState(top: _?) => play,
    TitleSourcesState(isSearching: true) => search,
    TitleSourcesState(slot: SourcesSlot.cards) => choose,
    _ => find,
  };

  String labelOf(AppLocalizations l10n) => switch (this) {
    search => l10n.searchOneSearching,
    play => l10n.play,
    choose => l10n.playerStartupHeld,
    find => l10n.titleFindStreams,
  };
}

/// Under a Stremio title's buttons: who "Search add-ons" asks.
class TitleAddonsLine extends ConsumerWidget {
  const TitleAddonsLine({super.key, required this.page});

  final TitlePageKey page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final (:addons, :scrapers) = ref.watch(
      page.finders.select((it) => (addons: it.addons, scrapers: it.scrapers)),
    );
    return Text(
      [
        if (addons > 0) l10n.stremioAddonCount(addons),
        if (scrapers > 0)
          l10n.nuvioScraperCount(scrapers)
        else
          l10n.titleStreamsFromAddons,
      ].join(' · '),
      key: const ValueKey<String>('title-asked-addons'),
      style: context.nf.typography.caption.copyWith(
        color: quietUnderButtons(context),
      ),
    );
  }
}

/// Bookmark with its word, in room for either of its words from the start: what
/// stands after it, or under it, stays where it is as it comes, and as it is
/// pressed.
class TitleBookmarkPlace extends StatelessWidget {
  const TitleBookmarkPlace({super.key, required this.page, this.button});

  final TitlePageKey page;

  /// The button, when it isn't the plain one.
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: titleBookmarkWidthOf(context),
        minHeight: context.nf.sizes.buttonL,
      ),
      child: button ?? TitleBookmarkButton(page: page, hasWord: true),
    );
  }
}

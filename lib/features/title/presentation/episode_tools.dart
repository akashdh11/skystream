import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfMenuAction,
        NfPickerOption,
        NfPickerPill,
        NfTab,
        NfTabs,
        NfTabsStyle,
        NfWholeWords,
        showNfMenu,
        showNfPicker;
import 'package:sky_core/sky_core.dart' show DubStatus;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionFailureText;
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The group of the Sub and Dub segments: their stops are `title-kind.subbed`
/// and `title-kind.dubbed`.
const String titleKindTabs = 'title-kind';

/// The stop id of the pill that picks which twenty episodes show.
const String titleRangeStop = 'title-range';

/// The stop id of the button that turns the order.
const String titleOrderStop = 'title-order';

/// The stop id of the button that takes the last marks back.
const String titleUndoStop = 'title-undo';

/// The stop of the button that begins to select episodes, and ends it.
const String titleSelectStop = 'title-select';

/// The head of a season's episodes: "Episodes" and how many it has, and the tools
/// that say which of them show (plan 4C, Tasks 4C-3 and 4C-5).
///
/// - **Sub and Dub,** only where the season has both ([onKind]);
/// - **the range,** "21–40", only where it has more than twenty: a press opens
///   the list of all of them, at the open one ([onRange]);
/// - **the order,** the arrow that says which way they run: a press turns it
///   ([onTurn]). It isn't there for a season of one episode.
///
/// While the last marks set by hand can be taken back ([undo]; plan 4E, 4E-R2a),
/// a button for it stands beside "Episodes" in the count's place, so that nothing
/// moves as it comes and goes.
///
/// The order stands at the end of the heading's line. The others stand before
/// it where they have room beside the heading, and else on a line of their own
/// under it.
///
/// At the end is the button that begins to select episodes, or on a title with filler
/// episodes the menu with that and "Skip filler episodes" (batch 2, part D).
///
/// While the season is on its way ([isLoading]) its count is missing, not 0.
///
/// ## Focus and a screen reader
///
/// The tools are the row `title-tools`, on a TV entered on the first of them. Each
/// has its place there by number, since they come and go one at a time:
/// on Undo while it is there, one press over the episodes. The heading is of
/// level 2 and says the range too, "Episodes 21 to 40, 45 Episodes"; it is said
/// again when another season, range or kind has come.
class EpisodeTools extends StatefulWidget {
  const EpisodeTools({
    super.key,
    required this.shelf,
    required this.onRange,
    required this.onKind,
    required this.onTurn,
    required this.second,
    this.isLoading = false,
    this.failure,
    this.undo,
    this.onUndo,
    this.isSelecting = false,
    this.onSelect,
    this.skipsFillers,
    this.onSkipFillers,
    this.gutter,
    this.guardsTouch = false,
  });

  /// What the page shows of the season.
  final EpisodeShelf shelf;

  final bool isLoading;

  /// Why the season's episodes failed to load, or null: a screen reader hears it
  /// with the heading.
  final FailureReason? failure;

  /// Opens the range of an index.
  final ValueChanged<int> onRange;

  /// Shows the season's Sub or its Dub.
  final ValueChanged<DubStatus> onKind;

  final VoidCallback onTurn;

  /// What [onUndo] takes back, "Undo: 24 episodes marked as watched", or null
  /// while there is nothing.
  final String? undo;
  final VoidCallback? onUndo;

  /// Whether episodes are being selected, and what begins that and ends it, or
  /// null for no such button.
  final bool isSelecting;
  final VoidCallback? onSelect;

  /// Whether the next episode passes filler and recaps, and what keeps that; null for
  /// a title that is known to have none. With it the button that begins to select is a
  /// menu of the two, in the same place.
  final bool? skipsFillers;
  final ValueChanged<bool>? onSkipFillers;

  /// The page's.
  final SecondPress second;

  /// Whether a second press does nothing off a TV either: in a surface that a
  /// press has just opened, under the finger.
  final bool guardsTouch;

  /// What the line keeps clear at its ends, or null for the page's gutter.
  final double? gutter;

  @override
  State<EpisodeTools> createState() => _EpisodeToolsState();
}

class _EpisodeToolsState extends State<EpisodeTools> {
  final _pill = GlobalKey();
  final _more = GlobalKey();

  /// Whether the heading says something else than it did as the page opened.
  bool _hasChanged = false;

  @override
  void didUpdateWidget(EpisodeTools old) {
    super.didUpdateWidget(old);
    final was = old.shelf, now = widget.shelf;
    _hasChanged |=
        old.isLoading != widget.isLoading ||
        old.failure != widget.failure ||
        was.count != now.count ||
        was.open != now.open ||
        was.kind != now.kind;
  }

  Future<void> _pickRange() async {
    final l10n = AppLocalizations.of(context)!;
    final EpisodeShelf(:ranges, :open) = widget.shelf;
    final picked = await showNfPicker(
      context,
      title: l10n.episodes,
      options: [
        for (final range in ranges) NfPickerOption(rangeTextOf(range, l10n)),
      ],
      current: open,
      anchor: _boxOf(_pill),
    );
    if (picked != null && mounted) widget.onRange(picked);
  }

  /// Where the control of [key] is, for what opens under it.
  static Rect? _boxOf(GlobalKey key) =>
      switch (key.currentContext?.findRenderObject()) {
        final RenderBox box => box.localToGlobal(Offset.zero) & box.size,
        _ => null,
      };

  /// The menu of a title that has filler episodes: to select some, and the switch.
  Future<void> _openMore() async {
    final l10n = AppLocalizations.of(context)!;
    final act = await showNfMenu<VoidCallback>(
      context,
      title: l10n.episodes,
      anchor: _boxOf(_more),
      actions: [
        NfMenuAction(
          label: l10n.titleSelectEpisodes,
          icon: NfIcons.select,
          enabled: !widget.isLoading,
          value: () => widget.onSelect?.call(),
        ),
        NfMenuAction.toggle(
          label: l10n.titleSkipFiller,
          caption: l10n.titleSkipFillerLine,
          icon: NfIcons.skipNext,
          value: () {},
          isOn: widget.skipsFillers ?? false,
          onToggled: (skips) => widget.onSkipFillers?.call(skips),
        ),
      ],
    );
    if (mounted) act?.call();
  }

  void _undo() {
    widget.second.begin();
    widget.onUndo?.call();
  }

  /// [press], but on a TV not for the second OK of someone who pressed Undo, or
  /// a season's Retry.
  VoidCallback _meant(VoidCallback press) =>
      widget.guardsTouch || context.nf.device == DeviceClass.tv
      ? widget.second.guard(press)
      : press;

  /// Why no episode is here, or null.
  String? _troubleOf(AppLocalizations l10n) {
    if (widget.isLoading) return null;
    if (widget.failure case final failure?) {
      return extensionFailureText(l10n, failure);
    }
    return widget.shelf.count == 0 ? l10n.noEpisodesFound : null;
  }

  @override
  Widget build(BuildContext context) {
    final EpisodeTools(:shelf, :isLoading, :onKind, :undo) = widget;
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final isTv = tokens.device == DeviceClass.tv;
    final apart = isTv ? spacing.s12 : spacing.s8;
    final gutter = widget.gutter ?? spacing.gutter;
    final range = shelf.hasRanges ? shelf.ranges[shelf.open] : null;
    final kind = shelf.kind;
    final tools = [
      if (kind != null)
        FocusGroup(
          id: 'title-kinds',
          kind: FocusGroupKind.row,
          order: 1,
          leavesAtEnd: true,
          child: NfTabs(
            id: titleKindTabs,
            style: NfTabsStyle.segmented,
            leavesAtEnd: true,
            tabs: [
              NfTab(id: DubStatus.subbed.name, label: l10n.sub),
              NfTab(id: DubStatus.dubbed.name, label: l10n.dub),
            ],
            selected: kind.name,
            onSelected: (id) =>
                _meant(() => onKind(DubStatus.values.byName(id)))(),
          ),
        ),
      if (range != null)
        NfPickerPill(
          key: _pill,
          label: rangeTextOf(range, l10n),
          semanticLabel: l10n.titleChangeRange(spokenRangeOf(range, l10n)),
          stopId: titleRangeStop,
          order: 2,
          onPressed: _meant(_pickRange),
        ),
    ];
    final hasCount = !isLoading && shelf.count > 0;
    // Beside the word a number says it. Heard alone it wouldn't, so there it
    // has the word again.
    final count = hasCount
        ? NumberFormat.decimalPattern(l10n.localeName).format(shelf.count)
        : null;
    Widget wordsOf(String? count) => ConstrainedBox(
      // As high as the button beside it, so that it stands on one line with
      // it, and nothing moves as the tools come.
      constraints: BoxConstraints(
        minHeight: math.max(tokens.sizes.touchTarget, tokens.sizes.buttonM),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: NfWholeWords(
          texts: [
            (l10n.episodes, tokens.typography.titleM),
            if (count != null) (count, tokens.typography.label),
          ],
          // Without the count it stays on one line, also in the little room that
          // Undo leaves it: the episodes under it don't move.
          lines: count == null ? 1 : null,
          builder: (scaler) => Text.rich(
            TextSpan(
              text: l10n.episodes,
              style: tokens.typography.titleM.copyWith(
                color: tokens.colors.text1,
              ),
              children: [
                if (count != null) ...[
                  const TextSpan(text: '  '),
                  TextSpan(
                    text: count,
                    style: tokens.typography.label.copyWith(
                      color: tokens.colors.text3,
                    ),
                  ),
                ],
              ],
            ),
            textScaler: scaler,
            maxLines: scaler != null && count == null ? 1 : null,
            overflow: scaler != null && count == null
                ? TextOverflow.ellipsis
                : null,
          ),
        ),
      ),
    );
    final heading = Semantics(
      container: true,
      header: true,
      headingLevel: 2,
      liveRegion: _hasChanged && !isLoading,
      label: [
        range == null ? l10n.episodes : spokenRangeOf(range, l10n),
        if (hasCount) l10n.episodeCountOnly(shelf.count),
        // How the load ended is said here, where the words change: a line that
        // comes with its words is passed over by Android.
        ?_troubleOf(l10n),
      ].join(', '),
      child: ExcludeSemantics(child: wordsOf(undo == null ? count : null)),
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: gutter,
        // The button's disc ends at the gutter, and its target reaches past it.
        end:
            gutter -
            math.max(0, tokens.sizes.touchTarget - tokens.sizes.buttonM) / 2,
      ),
      child: FocusGroup(
        id: 'title-tools',
        kind: FocusGroupKind.row,
        order: 1,
        entry: isTv ? FocusEntry.first : FocusEntry.remembered,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                spacing: spacing.s12,
                children: [
                  Stack(
                    children: [
                      // Undo takes the count's place, and leaves it its room:
                      // with a large text the count may have a line of its own,
                      // and the episodes under it stay where they are. No tap
                      // and no screen reader comes to it.
                      if (undo != null)
                        Visibility(
                          visible: false,
                          maintainState: true,
                          maintainAnimation: true,
                          maintainSize: true,
                          child: wordsOf(count),
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(child: heading),
                          if (undo != null) ...[
                            SizedBox(width: spacing.s4),
                            NfIconButton(
                              icon: NfIcons.undo,
                              tooltip: undo,
                              style: NfIconButtonStyle.tonal,
                              stopId: titleUndoStop,
                              order: 0,
                              onPressed: _undo,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  if (tools.isNotEmpty)
                    Wrap(
                      spacing: apart,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: tools,
                    ),
                ],
              ),
            ),
            if (isLoading || shelf.count > 1) ...[
              SizedBox(width: apart),
              NfIconButton(
                icon: shelf.ascending
                    ? NfIcons.sortAscending
                    : NfIcons.sortDescending,
                tooltip: shelf.ascending
                    ? l10n.titleSortAscending
                    : l10n.titleSortDescending,
                style: NfIconButtonStyle.tonal,
                stopId: titleOrderStop,
                order: 3,
                onPressed: _meant(widget.onTurn),
              ),
            ],
            if (widget.onSelect case final onSelect?
                when isLoading || shelf.count > 0) ...[
              // As far apart as the discs are drawn, whose targets touch.
              SizedBox(width: isTv ? apart : 0),
              if (widget.skipsFillers != null && !widget.isSelecting)
                NfIconButton(
                  key: _more,
                  icon: NfIcons.filter,
                  tooltip: l10n.moreOptions,
                  // The title's own button has that name too.
                  name: '${l10n.moreOptions}\n${l10n.episodes}',
                  style: NfIconButtonStyle.tonal,
                  stopId: titleSelectStop,
                  order: 4,
                  onPressed: _meant(_openMore),
                )
              else
                NfIconButton(
                  icon: NfIcons.select,
                  selectedIcon: NfIcons.select,
                  selected: widget.isSelecting,
                  tooltip: widget.isSelecting
                      ? l10n.titleStopSelecting
                      : l10n.titleSelectEpisodes,
                  style: NfIconButtonStyle.tonal,
                  stopId: titleSelectStop,
                  order: 4,
                  onPressed: isLoading && !widget.isSelecting
                      ? null
                      : _meant(onSelect),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

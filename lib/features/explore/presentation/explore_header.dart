/// Explore's header (plan 3S, decisions 10 to 13): the source, Search and Filters, or
/// Manage add-ons in its place, over the hero's top.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfContext,
        NfFieldButton,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfPagePill,
        NfPickerPill,
        NfPickerTitle,
        NfPillAction,
        NfPillPicker,
        RevealPolicy,
        tvPx;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/page_pill.dart';
import 'package:skystream/common/navigation/pill_line_end.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_filters.dart'
    show showExploreFilters;
import 'package:skystream/features/explore/presentation/explore_header_layout.dart';
import 'package:skystream/features/explore/presentation/explore_source_picker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The header's focus group, `explore-header`.
const String exploreHeaderGroup = 'explore-header';

/// The stops of the source, of Search and of Manage add-ons.
const String exploreSourceStop = 'explore-source';
const String exploreSearchStop = 'explore-search';
const String exploreAddonsStop = 'explore-addons';

/// What the header shows of the view: the source, how many filters are set,
/// whether TMDB needs a key, which leaves the source alone, and whether there is
/// Search.
typedef _Header = ({ExploreMode mode, int count, bool needsKey, bool searches});

/// The header's parts of [view], which it watches alone (`select`): a record of
/// values, so a row or a hero that lands builds no header (Ruling 3F-78).
_Header _headerOf(ExploreViewState view) => (
  mode: view.mode,
  count: view.filters.count,
  needsKey: view.body is ExploreNeedsKey,
  searches: view.searches,
);

/// Explore's header on an upright phone and on a TV: the top of the page,
/// [ExploreHeaderLayout.extent] high, with its controls where [ExploreHeaderLayout]
/// puts them for the window. In every window with the shell's pill at its top the same
/// controls stand in a pill of the page's own ([ExplorePillBand]).
///
/// - **The source** (`explore-source`), what Explore shows: "Movies & Shows",
///   "Anime" or "Stremio add-ons", with its glyph and a chevron. On an upright
///   phone it is the page's title, under a small "EXPLORE" (`NfPickerTitle`); on a
///   TV a pill. Its press opens [showExploreSourcePicker]. A screen reader hears
///   "Explore source: Movies & Shows".
/// - **Search** (`explore-search`): a disc on an upright phone, on a TV a button
///   shaped like a search field. Its press is the controller's `openSearch`. In
///   Stremio mode it goes while no add-on could take part in a search (plan 3S,
///   decision 24).
/// - **Filters** (`explore-filters`): a disc where Search is one, on a TV a button,
///   both with the count of the genre, the year and the rating that are set, heard as
///   "Filters, 2 active" (SRCH-20). Its press opens the filters overlay
///   ([showExploreFilters]; Ruling 3F-61). An add-on's catalogs take no filter: in
///   Stremio mode **Manage add-ons** (`explore-addons`) has its place, which opens the
///   add-ons' settings.
///
/// While TMDB needs a key there is the source alone: nothing could be searched
/// or filtered.
///
/// ## Focus
///
/// The band `explore-header`, on every device, from start to end as the controls
/// lie: on an upright phone the source, Filters and Search; on a TV the source, Search
/// and Filters; and in the page's own pill Search, Filters and the source. Manage
/// add-ons is where Filters would be. It is entered on Search, as from the hero
/// (decision 13), or on the source where there is no Search. While focus is in it, a
/// TV's page stays at its start.
class ExploreHeader extends ConsumerWidget {
  /// Explore's header, of the view Explore's controller shows.
  const ExploreHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(exploreControllerProvider.select(_headerOf));
    final layout = ExploreHeaderLayout.of(context);
    return FocusGroup(
      id: exploreHeaderGroup,
      kind: FocusGroupKind.band,
      entry: FocusEntry.first,
      entryStopId: header.searches ? exploreSearchStop : exploreSourceStop,
      bandReveal: const RevealPolicy.pageStart(),
      staysOver: layout.stays,
      child: SizedBox(
        height: layout.extent,
        child: layout.form == ExploreHeaderForm.title
            ? _titleOf(context, ref, header, layout)
            : _lineOf(context, ref, header, layout),
      ),
    );
  }

  /// An upright phone's row: the source as the title, then Filters and Search.
  Widget _titleOf(
    BuildContext context,
    WidgetRef ref,
    _Header header,
    ExploreHeaderLayout layout,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final source = exploreSourceOf(header.mode, l10n);
    return Padding(
      padding: exploreTitleSidesOf(context).copyWith(
        top: layout.top,
        // What is left of a sum of fractions may be a hair under 0.
        bottom: math.max(0, layout.extent - layout.top - layout.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Builder(
                builder: (context) => NfPickerTitle(
                  eyebrow: layout.hasEyebrow ? l10n.explore : null,
                  title: source.label,
                  icon: source.icon,
                  semanticLabel: l10n.exploreSourceNamed(source.label),
                  stopId: exploreSourceStop,
                  order: 0,
                  lines: layout.titleLines,
                  onPressed: () =>
                      unawaited(showExploreSourcePicker(context, ref)),
                ),
              ),
            ),
          ),
          if (_hasAside(header))
            _aside(context, ref, header, order: 1, isDisc: true),
          if (header.searches) _searchDisc(context, ref, order: 2),
        ],
      ),
    );
  }

  /// A TV's: the source's pill, Search and Filters.
  Widget _lineOf(
    BuildContext context,
    WidgetRef ref,
    _Header header,
    ExploreHeaderLayout layout,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final source = exploreSourceOf(header.mode, l10n);
    return CustomMultiChildLayout(
      delegate: _LineLayout(
        direction: Directionality.of(context),
        sides: exploreSidesOf(context),
        gap: tokens.spacing.tvControlGap,
        top: layout.top,
        line: layout.line,
      ),
      children: [
        LayoutId(
          id: _Part.source,
          child: Builder(
            builder: (context) => NfPickerPill(
              label: source.label,
              icon: source.icon,
              semanticLabel: l10n.exploreSourceNamed(source.label),
              stopId: exploreSourceStop,
              order: 0,
              onPressed: () => unawaited(showExploreSourcePicker(context, ref)),
            ),
          ),
        ),
        if (header.searches)
          LayoutId(
            id: _Part.search,
            child: NfFieldButton(
              hint: l10n.search,
              height: tokens.sizes.buttonM,
              stopId: exploreSearchStop,
              order: 1,
              onPressed: () => _openSearch(ref),
            ),
          ),
        if (_hasAside(header))
          LayoutId(
            id: _Part.filters,
            child: _aside(context, ref, header, order: 2, isDisc: false),
          ),
      ],
    );
  }

  /// Filters, or Manage add-ons in its place, at [order] in the header: a disc, or
  /// a button with its label.
  Widget _aside(
    BuildContext context,
    WidgetRef ref,
    _Header header, {
    required int order,
    required bool isDisc,
  }) {
    final aside = _asideOf(header, AppLocalizations.of(context)!);
    void open() => _openAside(context, ref, header);
    return isDisc
        ? NfIconButton(
            icon: aside.icon,
            tooltip: aside.label,
            style: NfIconButtonStyle.floating,
            count: aside.count,
            name: aside.name,
            stopId: aside.stopId,
            order: order,
            onPressed: open,
          )
        : NfButton(
            label: aside.label,
            icon: aside.icon,
            count: aside.count,
            semanticLabel: aside.name,
            stopId: aside.stopId,
            order: order,
            onPressed: open,
          );
  }

  /// Search as a disc, at [order] in the header.
  Widget _searchDisc(
    BuildContext context,
    WidgetRef ref, {
    required int order,
  }) => NfIconButton(
    icon: NfIcons.search,
    tooltip: AppLocalizations.of(context)!.search,
    style: NfIconButtonStyle.floating,
    stopId: exploreSearchStop,
    order: order,
    onPressed: () => _openSearch(ref),
  );
}

void _openSearch(WidgetRef ref) =>
    ref.read(exploreControllerProvider.notifier).openSearch();

/// Opens Filters, or the add-ons' settings from Manage add-ons in its place.
void _openAside(BuildContext context, WidgetRef ref, _Header header) =>
    header.mode == ExploreMode.stremio
    ? ref.read(exploreControllerProvider.notifier).openAddons()
    : unawaited(showExploreFilters(context, ref));

/// Whether there is Filters, or Manage add-ons in its place.
bool _hasAside(_Header header) =>
    header.mode == ExploreMode.stremio || !header.needsKey;

/// Filters, or Manage add-ons in its place: its sign, what it says, how many filters are
/// set or null for none, what a screen reader hears with a count, and its stop.
({IconData icon, String label, int? count, String? name, String stopId})
_asideOf(_Header header, AppLocalizations l10n) {
  final addons = header.mode == ExploreMode.stremio;
  final count = header.count == 0 ? null : header.count;
  return (
    icon: addons ? NfIcons.settings : NfIcons.filter,
    label: addons ? l10n.gridManageAddons : l10n.exploreFilters,
    count: count,
    name: count == null ? null : l10n.exploreFiltersActive(count),
    stopId: addons ? exploreAddonsStop : exploreFiltersStop,
  );
}

/// The page's own pill, in a window with the shell's at its top: Search, Filters and
/// the source in it, at [place] beside the shell's ([PagePillBand]). It stays there as
/// the page scrolls under it, and it takes no room.
class ExplorePillBand extends ConsumerWidget {
  /// The band of the pill at [place].
  const ExplorePillBand({super.key, required this.place});

  /// Where the pill stands ([ExploreHeaderLayout.place]).
  final PillLineEnd place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(exploreControllerProvider.select(_headerOf));
    final l10n = AppLocalizations.of(context)!;
    final source = exploreSourceOf(header.mode, l10n);
    final aside = _hasAside(header) ? _asideOf(header, l10n) : null;
    return PagePillBand(
      group: exploreHeaderGroup,
      entryStopId: header.searches ? exploreSearchStop : exploreSourceStop,
      place: place,
      pill: NfPagePill(
        style: place.style,
        most: place.most,
        actions: [
          if (header.searches)
            NfPillAction(
              icon: NfIcons.search,
              label: l10n.search,
              stopId: exploreSearchStop,
              onPressed: () => _openSearch(ref),
            ),
          if (aside != null)
            NfPillAction(
              icon: aside.icon,
              label: aside.label,
              count: aside.count,
              semanticLabel: aside.name,
              stopId: aside.stopId,
              onPressed: () => _openAside(context, ref, header),
            ),
        ],
        picker: NfPillPicker(
          label: source.label,
          icon: source.icon,
          leads: true,
          semanticLabel: l10n.exploreSourceNamed(source.label),
          stopId: exploreSourceStop,
          onPressed: (context) =>
              unawaited(showExploreSourcePicker(context, ref)),
        ),
      ),
    );
  }
}

/// How narrow and how wide a TV's Search may be.
final double _searchLeast = tvPx(400);
final double _searchMost = tvPx(750);

/// What lies on a TV's line: Manage add-ons is laid out as Filters is.
enum _Part { source, search, filters }

/// Lays out a TV's line, from the start of the reading direction:
/// - **Filters** first, whole, at the line's end, at most half of it;
/// - **the source** at the start, as wide as it is, but for the least that Search
///   needs;
/// - **Search** after it, in what is left, up to its most.
///
/// Each stands in the middle of the line.
class _LineLayout extends MultiChildLayoutDelegate {
  _LineLayout({
    required this.direction,
    required this.sides,
    required this.gap,
    required this.top,
    required this.line,
  });

  final TextDirection direction;

  /// How far in from each side of the window the line starts and ends.
  final EdgeInsetsDirectional sides;

  /// The room between two of its controls.
  final double gap;

  /// Where the line starts down the header, and how high it is.
  final double top;
  final double line;

  @override
  void performLayout(Size size) {
    void put(_Part part, Size box, double start) => positionChild(
      part,
      Offset(
        direction == TextDirection.ltr ? start : size.width - start - box.width,
        top + (line - box.height) / 2,
      ),
    );
    BoxConstraints upTo(double width) =>
        BoxConstraints.loose(Size(math.max(0, width), line));

    var start = sides.start;
    var end = size.width - sides.end;
    if (hasChild(_Part.filters)) {
      final box = layoutChild(_Part.filters, upTo((end - start - gap) / 2));
      put(_Part.filters, box, end - box.width);
      end -= box.width + gap;
    }
    final searches = hasChild(_Part.search);
    final source = layoutChild(
      _Part.source,
      upTo(end - start - (searches ? gap + _searchLeast : 0)),
    );
    put(_Part.source, source, start);
    if (!searches) return;
    start += source.width + gap;
    final width = math.max(0.0, math.min(_searchMost, end - start));
    final box = layoutChild(
      _Part.search,
      BoxConstraints(minWidth: width, maxWidth: width, maxHeight: line),
    );
    put(_Part.search, box, start);
  }

  @override
  bool shouldRelayout(_LineLayout oldDelegate) =>
      direction != oldDelegate.direction ||
      sides != oldDelegate.sides ||
      gap != oldDelegate.gap ||
      top != oldDelegate.top ||
      line != oldDelegate.line;
}

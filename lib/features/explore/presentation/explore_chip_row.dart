/// Explore's chip row (plan 3F, Rulings 3F-10 and 3F-15): what is in force
/// over the page, on one line that scrolls sideways when it is wider.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfButtonSize,
        NfContext,
        NfInputChip,
        RevealPolicy;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/widgets/addon_icon.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show ExploreHeaderForm, exploreFiltersStop, exploreSidesOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The chip row's focus group, `explore-chips` (Rulings 3F-15 and 3F-19).
const String exploreChipsGroup = 'explore-chips';

/// The stop of Clear, after every chip's in the row.
const ({String id, int order}) _clearStop = (
  id: '$exploreChipsGroup.clear',
  order: 4,
);

/// What the chip row shows of the view (Ruling 3F-78): its chips, and how many
/// filters are set, which Clear shows for. Equal item by item, as the view's
/// are made afresh each time a view is, so a view equal in them builds no row.
@immutable
final class _Shown {
  const _Shown(this.chips, {required this.filters});

  /// The view's chips, in the row's order.
  final List<ExploreChip> chips;

  /// How many filters the shown mode has set.
  final int filters;

  @override
  bool operator ==(Object other) =>
      other is _Shown &&
      other.filters == filters &&
      listEquals(other.chips, chips);

  @override
  int get hashCode => Object.hash(filters, Object.hashAll(chips));
}

/// The chip row's parts of [view], which it watches alone (`select`).
_Shown _shownOf(ExploreViewState view) =>
    _Shown(view.chips, filters: view.filters.count);

/// Explore's chip row (Rulings 3F-10 and 3F-15; plan 3S, decisions 10 to 12):
/// shown only while the view Explore's controller shows has a chip, as high as
/// its line, which scrolls sideways when it is wider than its room. Without a
/// chip it is nothing.
///
/// It lies on a line of its own under the header, which runs from one side of the page
/// to the other and goes with it. Whether the page has it is the header's form
/// (`ExploreHeaderLayout.showsChips`): a wide window has it only while a filter is set,
/// and a TV not at all, where Filters does what a chip does.
///
/// In order:
/// - the genre, the year, the rating and the Language chips, each an
///   `NfInputChip` with its ×, one stop heard as "<label>, Remove filter":
///   `explore-chips.genre`, `.year`, `.rating` and `.language`. A press is the
///   controller's `removeChip`: a filter leaves the shown mode's, and the
///   language goes back to en-US. The Language chip names the language in
///   English, never translated;
/// - the Title Lang chip, in Anime mode always: text, with no × and no stop
///   (SRCH-18);
/// - over Stremio's rows, what they come from, "Cinemeta · 4 catalogs" behind
///   the add-on's icon, or "3 add-ons · 22 catalogs" (plan 3S, decision 24):
///   text too;
/// - Clear, `explore-chips.clear`, while a filter is set: the controller's
///   `clearFilters`, which leaves both languages. It is a tonal button, since
///   it lies over the hero's art, as the chips do, which have a fill too.
///
/// The words are the app's (Ruling 3F-20): the view's chips hold none.
///
/// It watches its own parts of the view (`select`): its chips and whether a
/// filter is set, compared item by item, so a row's or the hero's landing
/// builds no chip row (Ruling 3F-78).
///
/// ## Focus
///
/// The row is the focus group [exploreChipsGroup] (Ruling 3F-19), entered on its first
/// chip with a ×; while focus is in it, the page stays at its start.
///
/// A chip's × moves focus to the next chip with a ×, else the one before, else
/// Filters; Clear, which takes every filter's chip, to the Language chip it
/// leaves, else Filters. On a wide window the row goes with the last filter, and
/// the Language chip in it, so focus goes to Filters. That happens only while
/// focus shows and is on what was pressed: a tap, which hides focus, moves
/// nothing. Filters is always there to take it: the view holds no chip where
/// Filters is hidden, while TMDB mode needs a key (Ruling 3F-64).
class ExploreChipRow extends ConsumerWidget {
  /// Explore's chip row, of the view Explore's controller shows.
  const ExploreChipRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(exploreControllerProvider.select(_shownOf));
    final chips = shown.chips;
    if (chips.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    // Whether the row stays without a filter, for the Language chip.
    final stays = ExploreHeaderForm.of(context) != ExploreHeaderForm.wide;
    // The stops of the chips with a ×, in the row's order.
    final stops = [
      for (final chip in chips)
        if (_stopOf(chip) case final stop?) stop.id,
    ];
    // Each is keyed by its kind, so it keeps its own element, and the focus
    // its node holds, as the chips before it come and go.
    final children = <Widget>[
      for (final chip in chips)
        if (_stopOf(chip) case final stop?)
          NfInputChip(
            key: ValueKey<String>(stop.id),
            label: _labelOf(context, chip, l10n),
            removeLabel: l10n.exploreRemoveFilter,
            stopId: stop.id,
            order: stop.order,
            onRemove: () {
              final isLast = shown.filters == 1 && chip is! ExploreLanguageChip;
              _passFocus(
                context,
                from: stop.id,
                to: stays || !isLast
                    ? _nextOf(stops, stop.id)
                    : exploreFiltersStop,
              );
              ref.read(exploreControllerProvider.notifier).removeChip(chip);
            },
          )
        else
          NfInputChip(
            key: const ValueKey<String>('text'),
            label: _labelOf(context, chip, l10n),
            icon: switch (chip) {
              ExploreAddonsChip(name: _?, :final icon) => AddonIcon(icon),
              _ => null,
            },
          ),
      if (shown.filters > 0)
        NfButton(
          key: ValueKey<String>(_clearStop.id),
          label: l10n.exploreClear,
          size: NfButtonSize.s,
          stopId: _clearStop.id,
          order: _clearStop.order,
          onPressed: () {
            _passFocus(
              context,
              from: _clearStop.id,
              to: (stays ? _keptBy(chips) : null) ?? exploreFiltersStop,
            );
            ref.read(exploreControllerProvider.notifier).clearFilters();
          },
        ),
    ];
    return FocusGroup(
      id: exploreChipsGroup,
      kind: FocusGroupKind.chips,
      entry: FocusEntry.first,
      bandReveal: const RevealPolicy.pageStart(),
      child: SingleChildScrollView(
        // Its own place in the page's storage, so the tab return keeps it.
        key: const PageStorageKey<String>(exploreChipsGroup),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: exploreSidesOf(context),
        child: Row(spacing: context.nf.spacing.s8, children: children),
      ),
    );
  }
}

/// The stop of [chip], and its place among the row's stops, fixed by its
/// kind so that a chip that comes back takes its place again:
/// `explore-chips.genre`, `.year`, `.rating` and `.language`. None for the
/// two that are text (Ruling 3F-10).
({String id, int order})? _stopOf(ExploreChip chip) => switch (chip) {
  ExploreGenreChip() => (id: '$exploreChipsGroup.genre', order: 0),
  ExploreYearChip() => (id: '$exploreChipsGroup.year', order: 1),
  ExploreRatingChip() => (id: '$exploreChipsGroup.rating', order: 2),
  ExploreLanguageChip() => (id: '$exploreChipsGroup.language', order: 3),
  ExploreTitleLanguageChip() || ExploreAddonsChip() => null,
};

/// What [chip] says, in the app's words (Ruling 3F-20): a genre's name, a
/// year, "7+ stars", "Language: French", by the language's English name,
/// "Title Lang: Romaji" and "Cinemeta · 4 catalogs". Each part in the direction
/// it is read in itself: an add-on's name is its author's, and a count stands in
/// English where the page's language has none.
String _labelOf(
  BuildContext context,
  ExploreChip chip,
  AppLocalizations l10n,
) => [
  for (final part in switch (chip) {
    ExploreGenreChip(:final genre) => [genre.name],
    ExploreYearChip(:final year) => ['$year'],
    ExploreRatingChip(:final rating) => [l10n.exploreRatingAtLeast(rating)],
    ExploreLanguageChip(:final language) => [
      l10n.exploreLanguageChip(language.name),
    ],
    ExploreTitleLanguageChip(:final language) => [
      l10n.exploreTitleLanguageChip(switch (language) {
        AniListTitleLanguage.english => l10n.english,
        AniListTitleLanguage.romaji => l10n.exploreTitleRomaji,
        AniListTitleLanguage.native => l10n.exploreTitleNative,
      }),
    ],
    ExploreAddonsChip(:final addons, :final catalogs, :final name) => [
      name ?? l10n.exploreAddonCount(addons),
      l10n.exploreCatalogCount(catalogs),
    ],
  })
    inOwnDirection(context, part),
].join(' · ');

/// Where focus goes from the chip [stop], one of [stops], as its × removes
/// it (Ruling 3F-15): the next chip with a ×, else the one before, else
/// Filters. Clear is no chip.
String _nextOf(List<String> stops, String stop) {
  final at = stops.indexOf(stop);
  if (at + 1 < stops.length) return stops[at + 1];
  if (at > 0) return stops[at - 1];
  return exploreFiltersStop;
}

/// The stop of the chip with a × that Clear leaves among [chips], the
/// Language chip's, or none: Clear takes the filters' chips alone.
String? _keptBy(List<ExploreChip> chips) {
  for (final chip in chips) {
    if (chip is ExploreLanguageChip) return _stopOf(chip)?.id;
  }
  return null;
}

/// Moves focus from [from], the stop whose press takes it from the row, to
/// [to], while focus shows and is on [from]: a tap, which hides focus, moves
/// nothing. [to] is always there: a chip of the row, or Filters, which shows
/// wherever a chip does (Ruling 3F-64).
void _passFocus(
  BuildContext context, {
  required String from,
  required String to,
}) {
  final manager = FocusManager.instance;
  if (manager.highlightMode != FocusHighlightMode.traditional ||
      stopIdOf(manager.primaryFocus) != from) {
    return;
  }
  FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), to);
}

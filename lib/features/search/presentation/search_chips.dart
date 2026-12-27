/// Search's status chips (plan 3G, Rulings 3G-15 and 3G-62; SRCH-07 to
/// SRCH-10; plan 3I, decision 9): one a section in scope, in source order, on a
/// band that scrolls sideways above the sections.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfStatusChip,
        NfStatusChipKind;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/widgets/focus_follow.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionFirstStop;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The band's focus group, `search-chips`, a row: its stops are the chips
/// that can be pressed ([searchChipStop]), on a TV those that offer Retry
/// alone. A TV's order enters it from the results (plan 3G, Task 3G-15b;
/// Ruling 3G-68(4)).
const String searchChipsGroup = 'search-chips';

/// The stop of the chip of the section keyed [sectionId], while it can be
/// pressed: `search-chips.<id>`.
String searchChipStop(String sectionId) => '$searchChipsGroup.$sectionId';

/// The section whose chip's stop is [stopId], or null for any other stop.
///
/// It is cut at the band's own prefix, never at the id's last dot: a
/// provider's id holds dots at run time (`skystream:com.r`), so the shell's
/// cut of a stop id at its last dot would name a group that is none (Ruling
/// 3G-35).
String? searchChipSectionOf(String? stopId) {
  const prefix = '$searchChipsGroup.';
  if (stopId == null || !stopId.startsWith(prefix)) return null;
  return stopId.substring(prefix.length);
}

/// Whether [section]'s chip offers Retry, and so is a stop on a TV too: failed,
/// or cut short, with or without hits, unless its provider is [away] (Ruling
/// 3G-62), when running it again would ask nothing, or it is [atCheck], waiting
/// on its site's check, whose own row has what helps (plan 3I, decision 9).
bool searchChipRetries(
  SearchSection section, {
  required bool away,
  required bool atCheck,
}) =>
    !away &&
    !atCheck &&
    (section.status == SearchSectionStatus.failed ||
        section.status == SearchSectionStatus.cutShort);

/// The chips band (Ruling 3G-15): one `NfStatusChip` a section in scope, in
/// source order, on one line that scrolls sideways, [extentOf] high whatever
/// its chips say.
///
/// ## A chip
///
/// Its label is the provider's name; its value and colour say where the
/// section stands, and a screen reader hears it through its own label:
/// - searching: pending, "…", "Nimbus, searching";
/// - with results: answered, the count, "Nimbus, 8 results";
/// - none: empty, "· none", "Nimbus, nothing found";
/// - failed, or cut short with no hits: failed, "failed · Retry", "Nimbus,
///   couldn't search. Retry";
/// - cut short with hits: failed, "N · Retry", "Nimbus, N results so far.
///   Retry";
/// - failed or cut short with no hits whose provider is away (Ruling 3G-62):
///   failed, "failed", "Nimbus, couldn't search", with no Retry;
/// - cut short with hits whose provider is away: answered, its count, as
///   with results: its hits stand, and nothing more will come;
/// - with no titles, while its site is being checked or needs the person
///   (`SearchViewState.atCheck`; plan 3I, decision 9), however it ended:
///   pending, "site check", "Nimbus, waiting for a site check", with no
///   action of its own: Verify is the check section's, below.
///
/// A chip with a Retry runs its section again ([onRetry]). Off a TV an answered
/// chip goes to its section ([onGo]; plan 3I, decision 9); on a TV, where each
/// would be one more press on the way to the results, it is text. Both are
/// stops, `search-chips.<section id>` ([searchChipStop]); the kit makes every
/// other chip text. Each chip watches its own section, so an answer builds its
/// chip again and no other.
///
/// ## Focus
///
/// The band is the focus group `search-chips`, a row. A chip that held focus
/// as its stop went, as its Retry ran it again, tells [onStopGone], so the
/// list can move focus where Ruling 3G-63 puts it once the kit's recovery has
/// acted. A TV keeps its chips `NfSpacing.tvControlGap` apart, so a focused
/// chip's growth never touches the next (IX-13).
class SearchChipsBand extends StatelessWidget {
  const SearchChipsBand({
    super.key,
    required this.ids,
    required this.start,
    required this.onRetry,
    required this.onGo,
    required this.onStopGone,
  });

  /// The ids of the sections in scope, in source order: a chip each.
  final List<String> ids;

  /// Where the first chip starts at rest, from the band's start.
  final double start;

  /// Runs the section keyed by its id again: a chip's Retry.
  final void Function(String sectionId) onRetry;

  /// Goes to the section keyed by its id, whose answered chip was pressed;
  /// `focused` while the chip has focus. Null leaves those chips text, as on a
  /// TV.
  final void Function(String sectionId, {required bool focused})? onGo;

  /// Told the id of a section whose chip held focus as the chip's stop went.
  final void Function(String sectionId) onStopGone;

  /// How high the band is on the page of [context]: a chip's box, the kit's
  /// pill in the 48 dp tap target that a phone and a tablet give every chip,
  /// with the focus ring's room round the pill, at the page's text scale.
  /// It is fixed by the page, never by what the chips say (rule 5).
  static double extentOf(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // The kit's pill: the board's chip height, or its label's line where
    // large text needs more (`NfStatusChip`).
    final pill = math.max(
      sizes.chip,
      scaledLineHeight(
        MediaQuery.textScalerOf(context),
        tokens.typography.label,
      ),
    );
    final targeted =
        tokens.device == DeviceClass.phone ||
        tokens.device == DeviceClass.tablet;
    final box = targeted ? math.max(sizes.touchTarget, pill) : pill;
    final ringRoom = sizes.ringGap + sizes.ringWidth;
    return math.max(box, pill + 2 * ringRoom);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final gap = tokens.device == DeviceClass.tv
        ? spacing.tvControlGap
        : spacing.s8;
    return FocusGroup(
      id: searchChipsGroup,
      kind: FocusGroupKind.row,
      child: SizedBox(
        height: extentOf(context),
        child: SingleChildScrollView(
          // Its own place in the list's storage while the query lasts.
          key: const PageStorageKey<String>(searchChipsGroup),
          scrollDirection: Axis.horizontal,
          // A focused chip grows on a TV, and has its ring off one.
          clipBehavior: Clip.none,
          padding: EdgeInsetsDirectional.only(
            start: start,
            end: spacing.gutter,
          ),
          child: Row(
            children: [
              for (final (index, id) in ids.indexed) ...[
                if (index > 0) SizedBox(width: gap),
                _Chip(
                  key: ValueKey<String>(id),
                  id: id,
                  order: index,
                  onRetry: onRetry,
                  onGo: onGo,
                  onStopGone: onStopGone,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One section's chip: it watches its own section by its id (`select`),
/// whether its provider is away, and whether it waits on its site's check.
class _Chip extends ConsumerStatefulWidget {
  const _Chip({
    super.key,
    required this.id,
    required this.order,
    required this.onRetry,
    required this.onGo,
    required this.onStopGone,
  });

  final String id;

  /// Its place among the band's stops: its section's in source order.
  final int order;

  final void Function(String sectionId) onRetry;
  final void Function(String sectionId, {required bool focused})? onGo;
  final void Function(String sectionId) onStopGone;

  @override
  ConsumerState<_Chip> createState() => _ChipState();
}

class _ChipState extends ConsumerState<_Chip> {
  /// Whether the chip was a stop as last built.
  bool _wasStop = false;

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final (:section, :away, :atCheck) = ref.watch(
      searchScreenControllerProvider.select(
        (state) => (
          section: state.sectionOf(id),
          away: state.away.contains(id),
          atCheck: state.atCheck.contains(id),
        ),
      ),
    );
    if (section == null) {
      _wasStop = false;
      return const SizedBox.shrink();
    }
    final retries = searchChipRetries(section, away: away, atCheck: atCheck);
    final goes =
        !retries &&
        widget.onGo != null &&
        searchSectionFirstStop(section) != null;
    final stop = retries || goes;
    // The stop that holds focus goes as the chip is built again.
    if (_wasStop && !stop && _holdsFocus) widget.onStopGone(id);
    _wasStop = stop;
    return _chipOf(
      AppLocalizations.of(context)!,
      section,
      retries: retries,
      goes: goes,
      atCheck: atCheck,
    );
  }

  /// Whether the chip's stop has focus.
  bool get _holdsFocus =>
      stopIdOf(FocusManager.instance.primaryFocus) == searchChipStop(widget.id);

  /// [section]'s chip, with a Retry when it [retries], a way to its section
  /// when it [goes] there, and its site's check in place of how it ended while
  /// it is [atCheck].
  NfStatusChip _chipOf(
    AppLocalizations l10n,
    SearchSection section, {
    required bool retries,
    required bool goes,
    required bool atCheck,
  }) {
    final name = section.provider.name;
    final count = section.hits.length;
    NfStatusChip text(NfStatusChipKind kind, String value, String heard) =>
        NfStatusChip(
          label: name,
          kind: kind,
          value: value,
          semanticLabel: heard,
        );
    // With its hits: what a press leads to, where one leads there.
    NfStatusChip answered() => NfStatusChip(
      label: name,
      kind: NfStatusChipKind.answered,
      value: '$count',
      onPressed: goes
          ? () => widget.onGo!(widget.id, focused: _holdsFocus)
          : null,
      stopId: searchChipStop(widget.id),
      order: widget.order,
      semanticLabel: l10n.searchChipLabelResults(name, count),
    );
    NfStatusChip retry(String value, String heard) => NfStatusChip(
      label: name,
      kind: NfStatusChipKind.failed,
      value: value,
      onPressed: () => widget.onRetry(widget.id),
      stopId: searchChipStop(widget.id),
      order: widget.order,
      semanticLabel: heard,
    );
    if (atCheck) {
      return text(
        NfStatusChipKind.pending,
        l10n.searchChipSiteCheck,
        l10n.searchChipLabelSiteCheck(name),
      );
    }
    return switch (section.status) {
      SearchSectionStatus.searching => text(
        NfStatusChipKind.pending,
        l10n.searchChipPending,
        l10n.searchChipLabelSearching(name),
      ),
      SearchSectionStatus.results => answered(),
      SearchSectionStatus.none => text(
        NfStatusChipKind.empty,
        l10n.searchChipNone,
        l10n.searchChipLabelNone(name),
      ),
      SearchSectionStatus.cutShort when count > 0 && retries => retry(
        l10n.searchChipCutShortRetry(count),
        l10n.searchChipLabelCutShortRetry(name, count),
      ),
      // Its provider away: its hits stand, and nothing more will come
      // (Ruling 3G-62).
      SearchSectionStatus.cutShort when count > 0 => answered(),
      // Failed, or cut short with no hits, which reads as failed.
      SearchSectionStatus.failed ||
      SearchSectionStatus.cutShort when retries => retry(
        l10n.searchChipFailedRetry,
        l10n.searchChipLabelFailedRetry(name),
      ),
      SearchSectionStatus.failed || SearchSectionStatus.cutShort => text(
        NfStatusChipKind.failed,
        l10n.searchChipFailed,
        l10n.searchChipLabelFailed(name),
      ),
    };
  }
}

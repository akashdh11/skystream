/// The chips by kind of Home's provider picker (plan 3I, decision 15).
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfChip, RevealPolicy, ScrollReveal;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/home/home_providers.dart' show HomeProvider;
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The kinds there can be a chip for, in the chips' order. A provider of
/// another kind stands under All.
const List<ProviderKind> _kinds = [
  ProviderKind.movies,
  ProviderKind.series,
  ProviderKind.anime,
  ProviderKind.live,
];

/// The kinds [providers] can be narrowed to, in the chips' order: those one of
/// them has, whether it is ready or not. None while fewer than two have one,
/// where a chip would change nothing.
List<ProviderKind> kindsToPickFrom(Iterable<HomeProvider> providers) {
  final had = {for (final provider in providers) ...provider.kinds};
  final kinds = [
    for (final kind in _kinds)
      if (had.contains(kind)) kind,
  ];
  return kinds.length < 2 ? const [] : kinds;
}

/// The picker's chips: All, then one for each of [kinds], of which [chosen]'s
/// is selected, All's when it is null.
///
/// One row that scrolls sideways ([SourceFilterStrip]). The chosen chip is in
/// view as the row is first drawn, and as another is chosen without a press.
/// The stops are `home-picker-kinds.all` and `home-picker-kinds.<kind>`; focus
/// that comes from outside, by an arrow or by Tab, lands on the chosen chip,
/// whichever was focused last.
class ProviderKindChips extends StatefulWidget {
  const ProviderKindChips({
    super.key,
    required this.kinds,
    required this.chosen,
    required this.onChosen,
    this.filled = false,
    this.order,
  });

  final List<ProviderKind> kinds;

  final ProviderKind? chosen;

  /// Told the kind of the chip that was pressed, null for All, the chosen
  /// one's too.
  final ValueChanged<ProviderKind?> onChosen;

  /// Whether the chips lie on grey and have no outline ([NfChip.filled]).
  final bool filled;

  /// The row's place among the groups round it.
  final int? order;

  @override
  State<ProviderKindChips> createState() => _ProviderKindChipsState();
}

class _ProviderKindChipsState extends State<ProviderKindChips> {
  /// The strip's id: its group's, and the prefix of its stops.
  static const _id = 'home-picker-kinds';

  /// All's name among the chips. A kind's chip has the kind's.
  static const _all = 'all';

  static String _nameOf(ProviderKind? kind) => kind?.name ?? _all;

  /// Whether a press chooses another chip: one a person presses is in view.
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _showLater();
  }

  // A remembered kind's chip can come in later than the row, past its end.
  @override
  void didUpdateWidget(ProviderKindChips oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chosen == oldWidget.chosen) return;
    if (!_pressed) _showLater();
    _pressed = false;
  }

  void _showLater() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _showChosen();
  });

  /// Scrolls the row to its chosen chip where that is out of view. The strip
  /// keeps its scroll to itself, so the chip is looked for below it.
  void _showChosen() {
    void look(Element element) {
      if (element.widget case NfChip(selected: true)) {
        ScrollReveal.reveal(
          element,
          const RevealPolicy.centreIfClipped(),
          animate: false,
        );
      } else {
        element.visitChildElements(look);
      }
    }

    context.visitChildElements(look);
  }

  String _labelOf(ProviderKind? kind, AppLocalizations l10n) => switch (kind) {
    ProviderKind.movies => l10n.movies,
    ProviderKind.series => l10n.series,
    ProviderKind.anime => l10n.anime,
    ProviderKind.live => l10n.liveStreams,
    ProviderKind.other || null => l10n.all,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final chosen = widget.chosen;
    final kinds = [null, ...widget.kinds];
    return FocusGroup(
      id: 'home-picker-kind',
      kind: FocusGroupKind.tabs,
      selectedStopId: '$_id.${_nameOf(chosen)}',
      order: widget.order,
      child: SourceFilterStrip(
        id: _id,
        filled: widget.filled,
        filters: [
          for (final kind in kinds)
            SourceFilter(
              name: _nameOf(kind),
              label: _labelOf(kind, l10n),
              selected: kind == chosen,
            ),
        ],
        onToggle: (filter) {
          final kind = kinds.firstWhere((kind) => _nameOf(kind) == filter.name);
          _pressed = kind != chosen;
          widget.onChosen(kind);
        },
      ),
    );
  }
}

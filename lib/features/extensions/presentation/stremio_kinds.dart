import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/hub_filters.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The chips that narrow Stremio's Discover to one kind of titles, over a long
/// list alone ([stremioKindsOf]): everything, then the kinds its add-ons name.
class StremioKinds extends ConsumerWidget {
  const StremioKinds({super.key, required this.id, required this.order});

  /// Their group, which their stops are named by, and its place in the page's.
  final String id;
  final int order;

  static const String _all = 'all', _kind = 'kind-';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = stremioPageControllerProvider;
    final (:kinds, :chosen) = ref.watch(
      page.select((page) => (kinds: page.rows.kinds, chosen: page.rows.kind)),
    );
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, HubSystem.stremio);
    return HubFilterLine(
      id: '$id.line',
      order: order,
      child: SourceFilterStrip(
        id: id,
        filters: [
          SourceFilter(name: _all, label: l10n.all, selected: chosen == null),
          for (final type in kinds)
            if ((stremioKindOf(type), texts.kind(type)) case (
              final kind?,
              final name?,
            ))
              SourceFilter(
                name: '$_kind$kind',
                label: name,
                selected: kind == chosen,
              ),
        ],
        onToggle: (chip) => ref
            .read(page.notifier)
            .narrow(
              chip.name == _all || chip.selected
                  ? null
                  : chip.name.substring(_kind.length),
            ),
      ),
    );
  }
}

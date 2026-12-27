import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show Material, MaterialLocalizations;
import 'package:nightfall/nightfall.dart' show NfContext, NfPageHeader;
import 'package:sky_core/sky_core.dart' show DeviceFacts, GridTarget;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_source.dart' show AddonGridSource;
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/widgets/addon_icon.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The ids of the page's groups and stops, its Back's apart ([_backStop]).
const GridPageIds _ids = GridPageIds(
  cards: 'grid',
  filters: 'grid-filters',
  retry: 'grid-retry',
  verify: 'grid-verify',
  moreRetry: 'grid-more-retry',
  moreVerify: 'grid-more-verify',
  addons: 'grid-addons',
);

/// The stop of the header's Back, off a TV.
const String _backStop = 'grid-back';

bool _tvLowOf(DeviceFacts facts) => facts.isTvLow;

/// The page every View all, catalog and search's section pushes (plan 3B,
/// Rulings 3B-11 to 3B-14): [target]'s whole list, in the one grid that shows
/// such a list ([GridPageBody]), under the page's header.
///
/// It lies under its own base colour, as a pushed page fades in over its tab
/// and that tab must not show through, and keeps clear of the system's bars at
/// the top and at both sides by the view's padding.
///
/// **The header** (`NfPageHeader`) scrolls with the grid: the source's title,
/// else the target's name, else View All, with the source's subtitle under
/// it, the add-on of a catalog say, whose icon goes before its name
/// ([AddonGridSource]; the two are beside the title where there is room). Off
/// a TV it has a Back, named by Material's back tooltip, the stop `grid-back`,
/// which pops the page, and stands where every page has it
/// (`NfPageHeader.isBar`); a TV has none, as the remote has Back, so its header
/// has no stop. The title is also the page's name, which a
/// screen reader says as the page opens.
class GridPage extends ConsumerWidget {
  const GridPage({super.key, required this.target});

  /// The list the page shows.
  final GridTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(gridSourceProvider(target));
    final tokens = context.nf;
    // The view's padding, not the media's (1E Ruling 31).
    final safe = MediaQuery.viewPaddingOf(context);
    final title =
        source.title ?? target.name ?? AppLocalizations.of(context)!.viewAll;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Material(
        color: tokens.colors.base,
        child: Padding(
          padding: EdgeInsets.fromLTRB(safe.left, safe.top, safe.right, 0),
          child: GridPageBody(
            target: target,
            ids: _ids,
            // A weak TV builds nothing past the view, as on every page of rows.
            scrollCacheExtent: ref.watch(deviceFactsProvider.select(_tvLowOf))
                ? const ScrollCacheExtent.pixels(0)
                : null,
            header: SliverToBoxAdapter(
              child: NfPageHeader(
                isBar: true,
                title: title,
                // Who has large text reads more of it than a word.
                titleLines:
                    tokens.typography.isLarge(MediaQuery.textScalerOf(context))
                    ? 3
                    : 1,
                subtitle: source.subtitle,
                subtitleIcon: switch (source) {
                  AddonGridSource(:final addonIcon) => AddonIcon(addonIcon),
                  _ => null,
                },
                onBack: () => unawaited(Navigator.of(context).maybePop()),
                backLabel: MaterialLocalizations.of(context).backButtonTooltip,
                backStopId: _backStop,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

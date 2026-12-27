import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/hub_state.dart';
import 'package:skystream/features/extensions/domain/hub_filter.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The chips that narrow the extensions of a repository's page, or of all that is
/// installed: everything, what is installed, the kinds of titles, and the
/// languages behind one chip. One of the first three is on at a time, and a
/// language beside it.
///
/// It stands over a long list alone, and a kind or a language has a chip only
/// where the extensions name some (`HubFacets`).
class HubFilters extends ConsumerWidget {
  const HubFilters({
    super.key,
    required this.hub,
    required this.pageIn,
    required this.group,
    required this.order,
    this.isCarded = false,
  });

  final HubSystem hub;
  final HubRepositoryPage Function(HubState state) pageIn;

  /// The page's group, which the chips' stops are named by.
  final String group;

  /// The place of the chips in it.
  final int order;

  /// Whether they stand in a card ([HubFilterLine.isCarded]).
  final bool isCarded;

  /// The chips' own group in the page's [group].
  static String idIn(String group) => '$group.filters';

  /// How far what stands over the rows of a card lies inside them: as far as
  /// their tiles do.
  static const double cardInset = 10;

  static const String _all = 'all', _there = 'there', _language = 'language';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:filter, :facets, :listed, :there, :isInstalled) = ref.watch(
      hubControllerProvider(hub).select((state) {
        final page = pageIn(state);
        return (
          filter: page.filter,
          facets: page.facets,
          listed: page.listed,
          there: page.there,
          isInstalled: page.token == HubRepositoryPage.installed,
        );
      }),
    );
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, hub);
    final nameOf = ref.watch(subtitleLanguageNameProvider);
    final kinds = {
      for (final type in facets.kinds) hubKindOf(type)!: texts.kind(type)!,
    };
    // What is chosen has its chip whatever else there is by now.
    if (filter.kind case final kind?) {
      kinds[kind] ??= texts.kind(kind) ?? kind;
    }
    final languages = {...facets.languages, ?filter.language};
    // Read now: the page may be built anew under an open menu.
    final narrow = ref.read(hubControllerProvider(hub).notifier).filterPage;
    final id = idIn(group);
    final strip = Builder(
      builder: (context) => SourceFilterStrip(
        id: id,
        filters: [
          SourceFilter(
            name: _all,
            label: texts.filter(l10n.all, listed),
            selected: filter.isNone,
          ),
          if (!isInstalled && (there > 0 || filter.isThere))
            SourceFilter(
              name: _there,
              label: texts.filterThere(there),
              selected: filter.isThere,
            ),
          for (final MapEntry(key: kind, value: name) in kinds.entries)
            SourceFilter(
              name: 'kind-$kind',
              label: name,
              selected: filter.kind == kind,
            ),
          if (languages.isNotEmpty)
            SourceFilter(
              name: _language,
              label: switch (filter.language) {
                final code? => l10n.exploreLanguageChip(
                  texts.language(code, nameOf),
                ),
                null => l10n.extDetailLanguages,
              },
              selected: filter.language != null,
            ),
        ],
        onToggle: (chip) {
          final language = filter.language;
          switch (chip.name) {
            case _all:
              narrow(HubFilter.none);
            case _there:
              narrow(HubFilter(isThere: !chip.selected, language: language));
            case _language:
              unawaited(
                _chooseLanguage(context, l10n, {
                  for (final code in languages)
                    code: texts.language(code, nameOf),
                }, chosen: language).then((choice) {
                  if (choice != null) {
                    narrow(filter.withLanguage(choice.isEmpty ? null : choice));
                  }
                }),
              );
            case final kind:
              narrow(
                HubFilter(
                  kind: chip.selected ? null : kind.substring('kind-'.length),
                  language: language,
                ),
              );
          }
        },
      ),
    );
    return HubFilterLine(
      id: '$id.line',
      order: order,
      isCarded: isCarded,
      child: strip,
    );
  }

  /// Asks for one of [languages], their names by their codes; an empty code for
  /// any, and null for none asked.
  static Future<String?> _chooseLanguage(
    BuildContext context,
    AppLocalizations l10n,
    Map<String, String> languages, {
    required String? chosen,
  }) {
    final byName = languages.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    return showNfMenu<String>(
      context,
      title: l10n.extDetailLanguages,
      anchor: _placeOf(context, _language),
      actions: [
        NfMenuAction(label: l10n.all, value: '', current: chosen == null),
        for (final MapEntry(key: code, value: name) in byName)
          NfMenuAction(
            label: inOwnDirection(context, name),
            value: code,
            current: code == chosen,
          ),
      ],
    );
  }

  /// Where the chip [name] under [context] is on the screen: the menu opens
  /// under it, and not under the whole row.
  static Rect? _placeOf(BuildContext context, String name) {
    Rect? place;
    void look(Element element) {
      if (place != null) return;
      if (element.widget is NfChip && element.widget.key == ValueKey(name)) {
        if (element.renderObject case final RenderBox box when box.hasSize) {
          place = box.localToGlobal(Offset.zero) & box.size;
        }
        return;
      }
      element.visitChildElements(look);
    }

    context.visitChildElements(look);
    return place;
  }
}

/// The line of a page that a strip of chips, [child], stands in: a group [id] of
/// the page's own, at the place [order].
class HubFilterLine extends StatelessWidget {
  const HubFilterLine({
    super.key,
    required this.id,
    required this.order,
    this.isCarded = false,
    required this.child,
  });

  final String id;
  final int order;

  /// Whether it stands in a card: as far in as its rows' tiles, and over a line,
  /// under which the rows go on.
  final bool isCarded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    const inset = HubFilters.cardInset;
    // A chip paints past the strip as it scrolls out: up to the page's gutter, or
    // the card's edge.
    final clipped = ClipRect(
      clipper: _Gutters(isCarded ? inset : tokens.spacing.gutter),
      child: child,
    );
    if (tokens.device == DeviceClass.tv && !isCarded) {
      return HubTvLine(id: id, order: order, child: clipped);
    }
    final band = FocusGroup(
      id: id,
      kind: FocusGroupKind.band,
      order: order,
      child: clipped,
    );
    if (!isCarded) return band;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: tokens.colors.hairline,
            width: tokens.sizes.hairline,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(inset, 0, inset, 12),
        child: band,
      ),
    );
  }
}

/// Cuts what is past the gutters beside a box, and leaves room over it and under
/// it for a chip that has the focus.
class _Gutters extends CustomClipper<Rect> {
  const _Gutters(this.gutter);

  static const double _over = 12;

  final double gutter;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-gutter, -_over, size.width + gutter, size.height + _over);

  @override
  bool shouldReclip(_Gutters oldClipper) => oldClipper.gutter != gutter;
}

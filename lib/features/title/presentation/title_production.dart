import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        DeviceClass,
        NfArtwork,
        NfCellRow,
        NfContext,
        NfOwnWay,
        NfTintedGround,
        tvPx;
import 'package:skystream/common/extensions/title_facts.dart' show CompanyFacts;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Who produced a title: a row of [companies], each a tile with its logo, or with
/// its name where it has none (plan 4D, Task 4D-6; research `4d-boards.md` §4).
///
/// Every tile is as wide as the others, whatever comes into it, so nothing moves
/// as the logos come. It is no stop: on a TV, whose keys go past it, there are only
/// as many as the page is wide. A screen reader hears the names.
class TitleProduction extends StatelessWidget {
  const TitleProduction({
    super.key,
    required this.companies,
    required this.sizes,
    required this.inset,
  });

  /// At least one ([shownOf]).
  final List<CompanyFacts> companies;
  final TitleRowSizes sizes;

  /// What the window keeps free at its sides ([TitleSection.inset]).
  final EdgeInsetsDirectional inset;

  static const int _most = 10;

  /// Those of [sent] that are shown: ten at most, each name once.
  static List<CompanyFacts> shownOf(List<CompanyFacts> sent) {
    final names = <String>{};
    return List.unmodifiable(
      sent
          .where((it) => it.name.trim().isNotEmpty && names.add(it.name.trim()))
          .take(_most),
    );
  }

  /// How high the section is.
  static double heightOf(BuildContext context) =>
      TitleSection.heightOf(context, _tileOf(context).height);

  /// A tile, with room for two lines of a name at the person's text size.
  static Size _tileOf(BuildContext context) {
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      tokens.typography.caption,
    );
    final plain = tokens.typography.caption;
    // Wider with larger words, up to a half.
    final larger = (line / (plain.fontSize! * plain.height!)).clamp(1.0, 1.5);
    return Size(
      (isTv ? tvPx(208) : 120) * larger,
      math.max(isTv ? tvPx(72) : 48, 2 * line + 2 * tokens.spacing.s4),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tile = _tileOf(context);
    final gap = tokens.spacing.s12;
    final room =
        MediaQuery.sizeOf(context).width -
        inset.horizontal -
        2 * tokens.spacing.gutter;
    final count = sizes == TitleRowSizes.tv
        ? math.min(
            companies.length,
            math.max(1, (room + gap) ~/ (tile.width + gap)),
          )
        : companies.length;
    return TitleSection(
      heading: AppLocalizations.of(context)!.titleProduction,
      inset: inset,
      row: NfCellRow(
        id: 'title-production',
        itemCount: count,
        cellWidth: tile.width,
        height: tile.height,
        gap: gap,
        inset: inset,
        generation: companies,
        itemBuilder: (_, i) => _Company(companies[i], tile: tile),
      ),
    );
  }
}

/// A company's tile. TMDB's logos are drawn for a light page, many of them black,
/// so one lies on a light tile, as it did in v2; until it is there, and where
/// there is none or it doesn't come, the tile is dark, with the name on it.
class _Company extends StatefulWidget {
  const _Company(this.company, {required this.tile});

  final CompanyFacts company;
  final Size tile;

  @override
  State<_Company> createState() => _CompanyState();
}

class _CompanyState extends State<_Company> {
  bool _hasLogo = false;
  bool _failed = false;

  @override
  void didUpdateWidget(_Company old) {
    super.didUpdateWidget(old);
    if (old.company.logoUrl == widget.company.logoUrl) return;
    _hasLogo = false;
    _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    final _Company(:company, :tile) = widget;
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final logo = _failed ? null : company.logoUrl;
    final shown = inOwnDirection(context, company.name.trim());
    final isTv = tokens.device == DeviceClass.tv;
    return Semantics(
      container: true,
      label: company.name.trim(),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hasLogo
              ? colors.text1
              : NfTintedGround.fillIn(context, colors.surface1),
          borderRadius: BorderRadius.circular(tokens.radii.card),
          border: Border.all(color: colors.hairline),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing.s12),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!_hasLogo)
                Text(
                  shown,
                  textDirection: NfOwnWay.of(context, shown).textDirection,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.caption.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.text1,
                  ),
                ),
              if (logo != null)
                NfArtwork(
                  url: logo,
                  kind: ArtworkKind.logo,
                  width: tile.width - 2 * spacing.s12,
                  height: isTv ? tvPx(40) : 24,
                  fit: BoxFit.contain,
                  marksFailure: false,
                  onPicture: (there) => setState(() => _hasLogo = there),
                  onFailed: () => setState(() => _failed = true),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

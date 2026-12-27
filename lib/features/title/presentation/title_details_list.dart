import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfSectionHeader, NfTintedGround;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/features/title/presentation/title_detail_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What else is known of a title: its one line in quotes, and [details] (plan 4D,
/// Task 4D-6; C12). At the foot of the page, or beside its text (`TitleAside`).
///
/// With [isGrid], on a window of 1200 or more and on a TV, they stand beside each
/// other in one panel, else under each other, the label at the start and the value
/// at the end. A value that doesn't fit beside its label goes under it.
///
/// It is text and no stop, and as high as its text. A screen reader hears a label
/// and its value as one.
class TitleDetailsList extends StatelessWidget {
  const TitleDetailsList({
    super.key,
    required this.heading,
    required this.tagline,
    required this.details,
    required this.isGrid,
    required this.inset,
  });

  final String heading;

  /// Without quotes, or null for none.
  final String? tagline;

  final List<TitleDetail> details;
  final bool isGrid;

  /// What the window keeps free at its sides, before the page's gutter.
  final EdgeInsetsDirectional inset;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final type = tokens.typography;
    final tagline = this.tagline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: inset,
          child: NfSectionHeader(title: heading),
        ),
        SizedBox(height: spacing.headerToCards),
        Padding(
          padding: inset.add(
            EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (tagline != null)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: details.isEmpty ? 0 : spacing.s12,
                  ),
                  child: Text(
                    linesInOwnDirection(
                      context,
                      AppLocalizations.of(context)!.titleTagline(tagline),
                    ),
                    style: type.body.copyWith(
                      color: tokens.colors.text1,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              if (details.isNotEmpty) isGrid ? _Grid(details) : _Rows(details),
            ],
          ),
        ),
      ],
    );
  }
}

/// The details beside each other: six in one line, or more in two, and in a wide
/// window all of them in one.
class _Grid extends StatelessWidget {
  const _Grid(this.details);

  final List<TitleDetail> details;

  static const int _inOneLine = 6;

  /// How wide a column is at the least, in its text's sizes: an amount of nine
  /// figures and "Post Production" stand on one line. And from how wide on, in dp
  /// at the plain text size, more than six go in one line.
  static const double _least = 10.5;
  static const double _roomy = 200;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final type = tokens.typography;
    final label = type.label.copyWith(color: colors.text2);
    final value = type.body.copyWith(
      color: colors.text1,
      fontWeight: FontWeight.w600,
    );
    final size = type.body.fontSize!;
    final scaled = MediaQuery.textScalerOf(context).scale(size);
    final least = _least * scaled;
    return LayoutBuilder(
      builder: (context, room) {
        var columns = details.length;
        // Halved until each has its room, so the lines are as even as can be.
        while (columns > 1 &&
            columns * (columns > _inOneLine ? _roomy * scaled / size : least) >
                room.maxWidth) {
          columns = (columns + 1) ~/ 2;
        }
        Widget cell(int at, {required bool isFirst}) => Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : BorderDirectional(
                      start: BorderSide(color: colors.hairline),
                    ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.s16,
                vertical: spacing.s12,
              ),
              child: at >= details.length
                  ? null
                  : MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: spacing.s4,
                        children: [
                          Text(details[at].label, style: label),
                          Text(
                            inOwnDirection(context, details[at].value),
                            style: value,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            color: NfTintedGround.fillIn(context, colors.surface1),
            borderRadius: BorderRadius.circular(tokens.radii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var from = 0; from < details.length; from += columns)
                // The lines between them are as high as the highest. There are ten
                // short texts at the most.
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var at = from; at < from + columns; at++)
                        cell(at, isFirst: at == from),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The details under each other.
class _Rows extends StatelessWidget {
  const _Rows(this.details);

  final List<TitleDetail> details;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final body = tokens.typography.body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final TitleDetail(:label, :value) in details)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.hairline)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: spacing.s12),
              child: MergeSemantics(
                // Two that don't fit on one line stand under each other, both at
                // the start.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: spacing.s16,
                  runSpacing: spacing.s4,
                  children: [
                    Text(label, style: body.copyWith(color: colors.text2)),
                    Text(
                      inOwnDirection(context, value),
                      style: body.copyWith(
                        color: colors.text1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

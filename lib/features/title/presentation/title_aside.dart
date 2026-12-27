import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ConsumerState, ConsumerStatefulWidget;
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/common/extensions/title_kind.dart' show titleKindOf;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/presentation/title_cast.dart';
import 'package:skystream/features/title/presentation/title_detail_words.dart'
    show detailsHeadingOf;
import 'package:skystream/features/title/presentation/title_details_list.dart';
import 'package:skystream/features/title/presentation/title_parts.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What stands beside a title's text in a wide window ([AsidePart]): who is in
/// it, or what else is known of it. It begins a gutter in from its start edge and
/// goes on to the page's end, and it is empty for a title that has neither.
///
/// Nothing in it is a stop, so the keys go as they do without it.
class TitleAside extends ConsumerStatefulWidget {
  const TitleAside({
    super.key,
    required this.page,
    required this.title,
    required this.end,
  });

  final TitlePageKey page;
  final LoadedTitle title;

  /// What the window keeps free at its end, after the page's gutter.
  final double end;

  static const TitleRowSizes _sizes = TitleRowSizes.wide;

  /// How high it is while nobody knows what stands in it: as high as a cast, with
  /// a line for each one's part and with [hasVoices] one for who speaks them.
  /// Details are as high at the most, but with a tagline over them or with a
  /// long list of countries.
  static double placeOf(BuildContext context, {required bool hasVoices}) =>
      TitleCast.placeOf(context, _sizes, hasVoices: hasVoices);

  @override
  ConsumerState<TitleAside> createState() => _TitleAsideState();
}

class _TitleAsideState extends ConsumerState<TitleAside>
    with TitlePartsReader<TitleAside> {
  @override
  Widget build(BuildContext context) {
    final TitleAside(:page, :title, :end) = widget;
    final tokens = context.nf;
    final parts = partsOf(context, title, page);
    final inset = EdgeInsetsDirectional.only(end: end);
    return switch (parts.aside) {
      null || AsidePart.due => const SizedBox.shrink(),
      AsidePart.cast => TitleCast(
        people: parts.people,
        sizes: TitleAside._sizes,
        inset: inset,
      ),
      AsidePart.details => TitleDetailsList(
        heading: detailsHeadingOf(
          titleKindOf(title),
          AppLocalizations.of(context)!,
        ),
        tagline: parts.tagline,
        details: parts.details,
        isGrid: true,
        inset: inset,
      ),
      // It has no heading, and stands on the text's first line.
      AsidePart.names => Padding(
        padding: EdgeInsets.only(
          top:
              scaledLineHeight(
                MediaQuery.textScalerOf(context),
                tokens.typography.titleM,
              ) +
              tokens.spacing.s8,
        ),
        child: TitleCastLine(people: parts.people, inset: inset),
      ),
    };
  }
}

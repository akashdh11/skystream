import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfBadge,
        NfBadgeTone,
        NfContext,
        NfInteractionKind,
        NfInteractive,
        NfMenuRow,
        NfOwnWay;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How wide and how high a suggestion's poster is.
const Size _poster = Size(40, 60);

/// A title that Explore's search suggests while a person types (plan 3S,
/// decision 27; board `Explore-search-phone`): its poster, its name on one
/// line, and under it "Movie" or "Series" and the year, what its source said of
/// them.
///
/// One button, heard as those words once. On a TV focus fills it white, with
/// black on it, as the recent searches' rows above it are filled.
class ExploreSuggestionRow extends StatelessWidget {
  const ExploreSuggestionRow({
    super.key,
    required this.item,
    required this.onTap,
    required this.stopId,
  });

  /// The title.
  final BrowseItem item;

  final VoidCallback onTap;

  /// The row's stop.
  final String stopId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final type = _typeOf(item.type, l10n);
    final year = item.years ?? item.year?.toString();
    final corner = BorderRadius.circular(tokens.radii.badge);
    final way = NfOwnWay.ofName(context, item.title);
    return NfInteractive(
      kind: NfInteractionKind.row,
      onTap: onTap,
      stopId: stopId,
      semanticLabel: [item.title, ?type, ?year].join(', '),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radii.card),
      ),
      builder: (context, state) {
        final white = state.tvFocus;
        final ink = white ? state.tvContent(tokens.colors) : null;
        return ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: white ? state.tvFill(tokens.colors) : null,
              borderRadius: BorderRadius.circular(tokens.radii.card),
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: NfMenuRow.insetOf(context),
                vertical: _gapAbove,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: corner,
                    child: NfArtwork(
                      url: item.posterUrl ?? item.backdropUrl,
                      kind: ArtworkKind.poster,
                      headers: item.artHeaders,
                      width: _poster.width,
                      height: _poster.height,
                    ),
                  ),
                  SizedBox(width: spacing.s12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          textDirection: way.textDirection,
                          textAlign: way.textAlign,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.label.copyWith(
                            color: ink ?? tokens.colors.text1,
                          ),
                        ),
                        if (type != null || year != null) ...[
                          SizedBox(height: spacing.s4),
                          // The two wrap at large text, and are never cut.
                          Wrap(
                            spacing: spacing.s8,
                            runSpacing: spacing.s4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (type != null)
                                NfBadge(
                                  label: type,
                                  tone: NfBadgeTone.outlined,
                                  onWhite: white,
                                ),
                              if (year != null)
                                Text(
                                  year,
                                  style: tokens.typography.caption.copyWith(
                                    color: white
                                        ? tokens.colors.onWhite2
                                        : tokens.colors.text2,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The room over and under the poster: the row is 72 high at the normal text
/// size, as the board has it.
const double _gapAbove = 6;

/// "Movie" for a film, "Series" for anything else in episodes, an anime too,
/// and none for a kind the source didn't say.
String? _typeOf(MultimediaContentType? type, AppLocalizations l10n) =>
    switch (type) {
      MultimediaContentType.movie => l10n.movie,
      MultimediaContentType.series ||
      MultimediaContentType.anime => l10n.series,
      MultimediaContentType.livestream ||
      MultimediaContentType.other ||
      null => null,
    };

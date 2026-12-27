import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtGround,
        NfArtInkBorder,
        NfArtwork,
        NfCardBadge,
        NfCellRow,
        NfContext,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfLettersFeet,
        NfOverArt,
        NfOwnWay,
        NfRingPlacement;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/domain/title_extras.dart';
import 'package:skystream/features/title/presentation/first_picture.dart';
import 'package:skystream/features/title/presentation/title_section.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const String _group = 'title-trailers';

/// Opens the trailer at [address] outside the app. One that is no web address does
/// nothing.
Future<void> openTrailer(BuildContext context, String address) async {
  if (webAddressOf(address) case final page?) {
    await openLink(context, page, hasOwnApp: youTubeIdOf(address) != null);
  }
}

/// The title's trailers: a row of pictures that each open one outside the app
/// (plan 4C, Task 4C-4).
///
/// A trailer has its own still, else the title's [backdrop], else plain ground
/// under its disc. Its name stands under it; one without a name has a badge on
/// its picture instead. The stops are `title-trailers.<index>`.
class TitleTrailerRow extends StatelessWidget {
  const TitleTrailerRow({
    super.key,
    required this.trailers,
    required this.backdrop,
    required this.sizes,
    required this.inset,
    required this.onOpen,
  });

  /// At least one.
  final List<ShownTrailer> trailers;

  /// The title's own wide picture, or null.
  final TitlePicture? backdrop;
  final TitleRowSizes sizes;

  /// What the window keeps free at its sides ([TitleSection.inset]).
  final EdgeInsetsDirectional inset;

  /// A trailer was pressed.
  final ValueChanged<ShownTrailer> onOpen;

  /// How high the section is.
  static double heightOf(
    BuildContext context,
    List<ShownTrailer> trailers,
    TitleRowSizes sizes,
  ) => TitleSection.heightOf(
    context,
    _pictureOf(sizes).height + _nameRoomOf(context, trailers),
  );

  /// 16:9, in whole dp.
  static Size _pictureOf(TitleRowSizes sizes) =>
      Size(sizes.trailer, (sizes.trailer * 9 / 16).roundToDouble());

  /// The gap under the pictures and a line for the names, or 0 when no trailer
  /// has one.
  static double _nameRoomOf(
    BuildContext context,
    List<ShownTrailer> trailers,
  ) => trailers.every((trailer) => trailer.name == null)
      ? 0
      : context.nf.sizes.captionGap + _lineOf(context);

  static double _lineOf(BuildContext context) => scaledLineHeight(
    MediaQuery.textScalerOf(context),
    context.nf.typography.label,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final picture = _pictureOf(sizes);
    return TitleSection(
      heading: l10n.titleTrailers,
      inset: inset,
      row: NfCellRow(
        id: _group,
        itemCount: trailers.length,
        cellWidth: picture.width,
        height: picture.height + _nameRoomOf(context, trailers),
        gap: sizes.gap,
        arrowsOn: picture.height,
        inset: inset,
        itemBuilder: (context, i) {
          final trailer = trailers[i];
          return NfInteractive(
            kind: NfInteractionKind.artwork,
            stopId: '$_group.$i',
            order: i,
            onTap: () => onOpen(trailer),
            semanticLabel:
                trailer.name ??
                (trailers.length == 1
                    ? l10n.titleTrailer
                    : l10n.titleTrailerNumber(i + 1)),
            inkShape: NfArtInkBorder(
              artHeight: picture.height,
              artWidth: picture.width,
              radius: context.nf.radii.card,
            ),
            builder: (context, state) => ExcludeSemantics(
              child: _face(context, state, trailer, picture),
            ),
          );
        },
      ),
    );
  }

  Widget _face(
    BuildContext context,
    NfInteractionState state,
    ShownTrailer trailer,
    Size size,
  ) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final corners = BorderRadius.all(Radius.circular(tokens.radii.card));
    final name = trailer.name;
    final shown = inOwnDirection(context, name ?? '');
    final way = NfOwnWay.of(context, shown);
    final inset = tokens.sizes.cardBarInset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfFocusRing(
          visible: state.artworkRing,
          shape: RoundedRectangleBorder(borderRadius: corners),
          placement: NfRingPlacement.artwork,
          child: ClipRRect(
            borderRadius: corners,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: FirstPicture(
                      [
                        if (trailer.still case final still?)
                          (url: still, kind: ArtworkKind.still, headers: null),
                        ?backdrop,
                      ],
                      builder: (picture, onFailed) => picture == null
                          ? ColoredBox(color: colors.surface3)
                          : NfArtwork(
                              url: picture.url,
                              kind: picture.kind,
                              width: size.width,
                              height: size.height,
                              headers: picture.headers,
                              marksFailure: false,
                              onFailed: onFailed,
                            ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.base.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: sizes.disc,
                      child: Icon(
                        NfIcons.play,
                        size: sizes.disc * .6,
                        color: colors.text1,
                      ),
                    ),
                  ),
                  if (name == null)
                    PositionedDirectional(
                      top: inset,
                      start: inset,
                      // Small letters, and nothing dark under them but this.
                      child: NfArtGround(
                        color: NfOverArt.ground,
                        child: NfCardBadge(
                          label: AppLocalizations.of(context)!.titleTrailer,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (name != null)
          Padding(
            padding: EdgeInsetsDirectional.only(top: tokens.sizes.captionGap),
            child: SizedBox(
              height: _lineOf(context),
              child: NfLettersFeet(
                child: Text(
                  shown,
                  textDirection: way.textDirection,
                  textAlign: way.textAlign,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.label.copyWith(color: colors.text1),
                  strutStyle: lineStrut(tokens.typography.label),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfHero,
        NfPosterCard,
        NfPullFill,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSkeleton;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/features/profiles/profiles.dart'
    show showsProfilePicture;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The key of the skeleton as a screen reader hears it, loading.
const ValueKey<String> _loadingKey = ValueKey<String>('home.skeleton');

/// The key of the hero's box.
const ValueKey<String> _heroKey = ValueKey<String>('home.skeleton.hero');

/// How many rail rows Home's skeleton has (R3-70): three, which reach past
/// the page's end on every form factor.
const int kHomeSkeletonRows = 3;

// Home's skeleton (plan 3E, Ruling 3E-14; R3-70): static `NfSkeleton` boxes
// shaped like the page, which show until Home knows what it holds, in the
// places of what comes after them. From the top: the hero's box
// ([HomeSkeletonHero]), in the hero's sliver, then [kHomeSkeletonRows] rail
// rows ([HomeSkeletonRow]), each the slot of a provider rail in the rails'
// own list, at the rails' extents (Ruling 3E-9), so each rail that lands is
// its row's reveal, and takes its extent exactly (rule 5). Once Home shows,
// the synced row's reserved slot holds a row of its own, at that row's
// extent (plan 3H, Ruling 3H-11). Nothing in it moves or pulses, and it shows
// no spinner (spec §6): a page of it draws one frame and then asks for none.
// The list builds a row as it comes near the view, as it builds a rail.

/// The hero's box of Home's skeleton (Ruling 3E-14; R3-70): as high as the hero
/// that takes its place, in the hero's frame (edge to edge, and on a TV a
/// card), static, with no spinner.
///
/// A screen reader hears the skeleton by it as loading, in a live region
/// (Ruling 3E-13); its shapes are for the eye alone.
class HomeSkeletonHero extends StatelessWidget {
  /// The skeleton's hero box, heard as loading.
  const HomeSkeletonHero({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    key: _loadingKey,
    container: true,
    liveRegion: true,
    label: AppLocalizations.of(context)!.loading,
    child: const _HeroBox(),
  );
}

/// A rail row of Home's skeleton, the [index]th (Ruling 3E-14; R3-70):
/// [NfRail.heightOf] high for a poster rail of [captionLines] caption lines
/// with an end of [end]'s kind: a title bar at the gutter, then card-sized
/// boxes with a bar under each for each caption line, cut at the page's end.
///
/// Its defaults, one caption line and a heading that opens a page, are Home's
/// provider rails' (Ruling 3E-9): it holds a rail's slot while Home loads. The
/// synced row's reserved slot holds one of two caption lines with no end, as that
/// row is (plan 3H, Ruling 3H-11). The slot's gap, `NfSpacing.rowGap`, is its
/// own, above the title's bar, as it is a rail's (plan 3I, decision 17).
class HomeSkeletonRow extends StatelessWidget {
  /// The skeleton's [index]th rail row, for a rail of [captionLines] caption
  /// lines, one or two, and an end of [end]'s kind.
  const HomeSkeletonRow({
    super.key,
    required this.index,
    this.captionLines = 1,
    this.end = NfRailEndKind.page,
  }) : assert(
         captionLines == 1 || captionLines == 2,
         "a rail's cards draw one caption line or two",
       );

  /// The row's place among the skeleton's rows, 0 first.
  final int index;

  /// How many caption lines the rail's cards draw: one, a provider rail's
  /// title, or two, the synced row's title and caption.
  final int captionLines;

  /// The kind of the rail's end, which sets its header's height: the View
  /// all chip of a provider rail, or none, the synced row's.
  final NfRailEndKind end;

  @override
  Widget build(BuildContext context) => _RailRow(
    key: ValueKey<String>('home.skeleton.row.$index'),
    captionLines: captionLines,
    endKind: end,
  );
}

/// The hero's box: [NfHero.heightOf] high, over which the header lies as it does
/// over the hero ([HomeHeaderLayout.contentTopInset]), in the art's frame by the kit's own
/// rule, [NfHero.artFrameOf] (Ruling 3F-72), which on a TV is a card on the
/// gutters of a page that starts at the rail's edge (Ruling 3C-37).
class _HeroBox extends ConsumerWidget {
  const _HeroBox();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final height = NfHero.heightOf(
      context,
      contentTopInset: HomeHeaderLayout.of(
        context,
        hasPicture: showsProfilePicture(ref),
      ).contentTopInset,
    );
    final (:inset, :radius) = NfHero.artFrameOf(context);
    // The rail's edge is the app's to know, not the kit's.
    final rail = context.nf.device == DeviceClass.tv
        ? ShellInsets.of(context).start
        : 0.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: rail + inset, end: inset),
      child: NfPullFill(
        child: NfSkeleton.box(
          key: _heroKey,
          width: double.infinity,
          height: height,
          radius: radius,
        ),
      ),
    );
  }
}

/// One rail row, [NfRail.heightOf] high for a poster rail of [captionLines]
/// caption lines with an end of [endKind]'s kind, and the row gap above it: a
/// title bar at the gutter,
/// in the header's room, then the row of cards with the focus ring's room
/// above and below it, as the rail lays itself out.
class _RailRow extends StatelessWidget {
  const _RailRow({
    super.key,
    required this.captionLines,
    required this.endKind,
  });

  final int captionLines;

  final NfRailEndKind endKind;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, spacing = tokens.spacing;
    final scaler = MediaQuery.textScalerOf(context);
    final art = sizes.poster;
    // The title's line, and in a rail of two the caption's under it, each in
    // whole dp, as the rail lays its cards' lines out, over the room of a title's
    // second line.
    final caption = scaledLineHeight(scaler, tokens.typography.label);
    final more = (NfPosterCard.titleLinesOf(context) - 1) * caption;
    final subtitle = captionLines == 2
        ? scaledLineHeight(scaler, tokens.typography.caption)
        : null;
    final row =
        art.height + sizes.captionGap + caption + (subtitle ?? 0) + more;
    final ringRoom = sizes.ringGap + sizes.ringWidth;
    final gap = sizes.railGapPoster;
    // Enough cards to reach past the page's end, where they are cut.
    final cards = (MediaQuery.sizeOf(context).width / (art.width + gap)).ceil();
    return Padding(
      // Clear of the chrome and the bars at the sides, as a rail is with its
      // inset (Task 3F-13c).
      padding: ShellInsets.sidesOf(context).copyWith(top: spacing.rowGap),
      child: SizedBox(
        height: NfRail.heightOf(
          context,
          art: NfRailArt.poster,
          captionLines: captionLines,
          end: endKind,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: spacing.gutter,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: NfSkeleton.text(width: art.width * 1.25),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: ringRoom),
              child: SizedBox(
                height: row,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerStart,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: spacing.gutter,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var card = 0; card <= cards; card++)
                            Padding(
                              padding: EdgeInsetsDirectional.only(end: gap),
                              child: _Card(
                                art: art,
                                caption: caption,
                                subtitle: subtitle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card's place: a box of the poster's size, the caption gap, then a bar
/// in the middle of the caption's line, [caption] high, and with a
/// [subtitle] line, a shorter bar of the caption's type in the middle of
/// that line too.
class _Card extends StatelessWidget {
  const _Card({required this.art, required this.caption, this.subtitle});

  final Size art;

  final double caption;

  final double? subtitle;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfSkeleton.box(width: art.width, height: art.height),
        SizedBox(height: context.nf.sizes.captionGap),
        SizedBox(
          height: caption,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: NfSkeleton.text(width: art.width * 0.8),
          ),
        ),
        if (subtitle != null)
          SizedBox(
            height: subtitle,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: NfSkeleton.text(width: art.width * 0.5, caption: true),
            ),
          ),
      ],
    );
  }
}

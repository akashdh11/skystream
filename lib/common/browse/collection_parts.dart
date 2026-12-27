/// What a collection of a person's looks like wherever it is listed (batch 1, part
/// 12): its picture, and the row of a sheet or of the page that changes an order.
library;

import 'dart:math' as math;
import 'dart:ui' show CheckedState;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfCheck,
        NfCheckValue,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfOwnWay;
import 'package:sky_data/sky_data.dart' show CollectionPoster, TitleCollection;
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// A collection's picture: its [first] posters side by side, with a thin gap
/// between them, in the room it is given.
///
/// The place of a poster that there isn't is a plain ground, and a collection with
/// nothing in it has [icon] on one.
class CollectionArt extends StatelessWidget {
  const CollectionArt({
    super.key,
    required this.first,
    this.icon = NfIcons.library,
  });

  /// The picture of the place that makes a new one: a plus.
  const CollectionArt.add({super.key}) : first = const [], icon = NfIcons.add;

  final List<CollectionPoster> first;

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    if (first.isEmpty) {
      return ColoredBox(
        color: tokens.colors.surface4,
        child: Center(child: Icon(icon, size: 24, color: tokens.colors.text2)),
      );
    }
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          for (var place = 0; place < TitleCollection.mostFirst; place++)
            Expanded(
              child: switch (first.elementAtOrNull(place)?.posterUrl.trim()) {
                final url? when url.isNotEmpty => NfArtwork.expand(
                  url: url,
                  kind: ArtworkKind.poster,
                  marksFailure: false,
                ),
                _ => ColoredBox(color: tokens.colors.surface4),
              },
            ),
        ],
      ),
    );
  }
}

/// A row with a small [picture], a [name] and a [line] under it: a collection in the
/// sheet that sorts a title in, or a title on the page that changes an order.
///
/// It is as high as [heightOf] says, whatever its texts, each of which has one line.
class CollectionRow extends StatelessWidget {
  const CollectionRow({
    super.key,
    required this.picture,
    this.pictureSize = wide,
    required this.name,
    this.line,
    this.check,
    this.end,
    this.isRaised = false,
    required this.onTap,
    this.autofocus = false,
    required this.stopId,
    required this.order,
  });

  /// The size of a collection's picture in a row.
  static const Size wide = Size(84, 48);

  /// The size of a title's poster in a row.
  static const Size poster = Size(40, 60);

  final Widget picture;

  final Size pictureSize;

  final String name;

  final String? line;

  /// Whether it is ticked, or null for a row that can't be.
  final bool? check;

  /// What stands at its end instead of a tick, given the colour of the row's quiet
  /// text.
  final Widget Function(Color color)? end;

  /// Whether it is the one that is being moved.
  final bool isRaised;

  final VoidCallback onTap;

  final bool autofocus;

  final String stopId;

  final int order;

  static const double _gap = 8;

  /// How high a row is in [context] with a picture of [pictureSize].
  static double heightOf(BuildContext context, {Size pictureSize = wide}) {
    final type = context.nf.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final text =
        scaledLineHeight(scaler, type.body) +
        scaledLineHeight(scaler, type.caption);
    return (math.max(pictureSize.height, text) + 2 * _gap).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors, type = tokens.typography;
    final corners = BorderRadius.circular(tokens.radii.card);
    final check = this.check;
    final way = NfOwnWay.ofName(context, name);
    return NfInteractive(
      kind: NfInteractionKind.row,
      onTap: onTap,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      checked: switch (check) {
        null => CheckedState.none,
        true => CheckedState.isTrue,
        false => CheckedState.isFalse,
      },
      shape: RoundedRectangleBorder(borderRadius: corners),
      builder: (context, state) {
        final lit = state.tvFocus;
        final quiet = lit ? colors.onWhite2 : colors.text2;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            color: lit
                ? state.tvFill(colors)
                : isRaised
                ? colors.surface4
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(_gap),
            child: Row(
              children: [
                SizedBox.fromSize(
                  size: pictureSize,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_gap),
                    child: picture,
                  ),
                ),
                SizedBox(width: tokens.spacing.s12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        textDirection: way.textDirection,
                        textAlign: way.textAlign,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        strutStyle: lineStrut(type.body),
                        style: type.body.copyWith(
                          color: lit ? colors.onWhite1 : colors.text1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (line case final line?)
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          strutStyle: lineStrut(type.caption),
                          style: type.caption.copyWith(color: quiet),
                        ),
                    ],
                  ),
                ),
                if (check != null) ...[
                  SizedBox(width: tokens.spacing.s12),
                  NfCheck(
                    value: check ? NfCheckValue.on : NfCheckValue.off,
                    onWhite: lit,
                  ),
                ] else if (end case final end?) ...[
                  SizedBox(width: tokens.spacing.s12),
                  end(quiet),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

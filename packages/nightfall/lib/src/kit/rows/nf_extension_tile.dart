import 'dart:ui' show FontWeight, Radius;

import 'package:flutter/painting.dart'
    show BorderRadius, BoxDecoration, TextScaler;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        ClipRRect,
        DecoratedBox,
        ExcludeSemantics,
        IconTheme,
        IconThemeData,
        SizedBox,
        StatelessWidget,
        Text,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;

/// The square of an extension (EXT-BADGES, Tiles): its own logo, or its
/// [monogram] where it has none.
///
/// It is 44 dp across with corners of 12 on a phone and a tablet, 40 on a
/// desktop, and 33 with corners of 9 on a TV, at every text size. The caller
/// says which [picture] stands in it, normally the app's artwork, and takes it
/// back when it couldn't be loaded: the monogram then stands there. A symbol in
/// it needs no colour of its own: it gets the one that suits [onWhite].
///
/// It is for the eye alone: the name beside it says the same to a screen
/// reader.
class NfExtensionTile extends StatelessWidget {
  /// A tile with [picture], or with [monogram] where that is null.
  const NfExtensionTile({
    super.key,
    this.picture,
    this.monogram = '',
    this.onWhite = false,
    this.side,
  });

  /// The logo, which the tile gives its size and its corners. Null for none.
  final Widget? picture;

  /// The letter that stands for the extension without a picture.
  final String monogram;

  /// Whether the tile lies on the white fill of a focused TV row.
  final bool onWhite;

  /// Its side, where it stands beside a title and not in a row; null for
  /// [sideOf].
  final double? side;

  /// The side of a tile on [device].
  static double sideOf(DeviceClass device) => switch (device) {
    DeviceClass.phone || DeviceClass.tablet => 44,
    DeviceClass.desktop => 40,
    DeviceClass.tv => tvPx(66),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final corners = BorderRadius.all(Radius.circular(tokens.radii.card));
    final picture = this.picture;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side ?? sideOf(tokens.device),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: onWhite ? colors.tileOnWhite : colors.surface4,
            borderRadius: corners,
          ),
          child: picture != null
              ? ClipRRect(
                  borderRadius: corners,
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: onWhite ? colors.onWhite1 : colors.text1,
                    ),
                    child: picture,
                  ),
                )
              : Center(
                  child: Text(
                    monogram,
                    // The tile keeps its size, and so does its letter.
                    textScaler: TextScaler.noScaling,
                    maxLines: 1,
                    softWrap: false,
                    style: tokens.typography.titleM.copyWith(
                      fontWeight: FontWeight.w600,
                      color: onWhite ? colors.onWhite2 : colors.text2,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

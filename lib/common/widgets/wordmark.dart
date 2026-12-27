import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The app's wordmark: the cloud of its icon, alone, and its name beside it,
/// "SkyStream" (the owner, 26 and 27 December 2026). It stands at the start of
/// Home's header on an upright phone (plan 3S, decision 9), with nothing behind it or
/// round it: over a picture the hero's shade lies under it, down to the name's foot
/// (`NfHero.wordsAboveFoot`).
///
/// It is a logo, so it keeps its size at every text scale, and the provider's
/// name beside it has the room. A screen reader hears the app's name, as the
/// page's heading, with [markOnly] too.
class Wordmark extends StatelessWidget {
  /// The app's wordmark, [height] high.
  const Wordmark({super.key, this.markOnly = false});

  /// Whether the mark stands alone, where a window has no room for the name.
  final bool markOnly;

  /// How high it is. The cloud is a little lower, and stands in its middle.
  static const double height = 28;

  /// How wide the mark is: how wide it is with [markOnly].
  static const double markWidth = 36;

  /// The cloud: the art of the Android icon's foreground without the shadow under it,
  /// cut to its own edges, so that it starts where the line does. It has enough pixels
  /// for a screen of five to a dp.
  static const ImageProvider mark = ExactAssetImage(
    'assets/images/wordmark.png',
  );

  /// The room from the mark to the name.
  static const double _gap = 8;

  /// How high its name's line is, in the middle of [height].
  static const double nameHeight = 24;

  /// The name's size and tracking.
  static const double _size = 19;
  static const double _tracking = -.01 * _size;

  /// How wide it is with its name, whatever [markOnly] says.
  static double widthOf(BuildContext context) {
    final name = TextPainter(
      text: TextSpan(
        text: AppLocalizations.of(context)!.appTitle,
        style: _styleOf(context),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = markWidth + _gap + name.width;
    name.dispose();
    return width;
  }

  static TextStyle _styleOf(BuildContext context) =>
      context.nf.typography.titleM.copyWith(
        color: context.nf.colors.text1,
        fontSize: _size,
        fontWeight: FontWeight.w600,
        letterSpacing: _tracking,
        height: nameHeight / _size,
        decoration: TextDecoration.none,
      );

  @override
  Widget build(BuildContext context) {
    final name = AppLocalizations.of(context)!.appTitle;
    return Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      label: name,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Image(
              image: mark,
              width: markWidth,
              height: height,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
            ),
            if (!markOnly) ...[
              const SizedBox(width: _gap),
              Text(
                name,
                maxLines: 1,
                softWrap: false,
                textScaler: TextScaler.noScaling,
                style: _styleOf(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The size of the window as Flutter sees it, which a tester reads to check that
/// a TV's density is normalised. It stands over the developer options.
///
/// It is a measurement, so it reads left to right in every language, and sits at
/// the start of the line: in a right-to-left page its "×" would otherwise land
/// at the wrong end.
class DevDisplayReadout extends StatelessWidget {
  /// The size of the window that this is in.
  const DevDisplayReadout({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final size = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          AppLocalizations.of(context)!.devDisplayReadout(
            size.width.round(),
            size.height.round(),
            ratio.toStringAsFixed(1),
          ),
          style: tokens.typography.caption.copyWith(color: tokens.colors.text3),
        ),
      ),
    );
  }
}

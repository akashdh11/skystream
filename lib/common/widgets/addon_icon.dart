import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfIcons;
import 'package:skystream/common/widgets/logo_picture.dart';

/// An add-on's icon, as it stands beside the add-on's name (SRCH-23; plan 3S):
/// the picture its manifest gives, the whole of it, or the puzzle piece the
/// app has for an add-on when there is none or it can't be shown.
///
/// It fills the square it is given, whose corners are the parent's to round
/// (`NfPageHeader.subtitleIcon`). A screen reader hears nothing of it, as the
/// name is beside it.
class AddonIcon extends StatefulWidget {
  const AddonIcon(this.url, {super.key});

  /// The picture's address, or null for none.
  final String? url;

  @override
  State<AddonIcon> createState() => _AddonIconState();
}

class _AddonIconState extends State<AddonIcon> {
  /// The address of the picture that couldn't be shown, or null.
  String? _failed;

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    if (url == null || url == _failed) {
      return FittedBox(
        child: Icon(NfIcons.puzzle, color: context.nf.colors.text3),
      );
    }
    return LogoPicture(url, onFailed: () => setState(() => _failed = url));
  }
}

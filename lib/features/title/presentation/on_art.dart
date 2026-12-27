import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfOverArt;

/// The ink of a quiet line under a title's buttons: on a TV the picture lies
/// behind that too, elsewhere it ends with the buttons.
Color quietUnderButtons(BuildContext context) =>
    context.nf.device == DeviceClass.tv
    ? NfOverArt.quiet
    : context.nf.colors.text2;

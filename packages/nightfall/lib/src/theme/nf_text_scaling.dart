import 'package:flutter/widgets.dart';

import '../adaptive/form_factor.dart' show FormFactor;

/// Applies the person's font size to [child] within Nightfall's limits
/// (System-Foundations, Units): a TV ignores it, and every other device follows
/// it from 50 % to 200 %, the scales the kit is laid out to fit without
/// overflow. A smaller scale is held at 50 % (3G-10a N1): below it a section
/// header's badge outgrows its title's line. A larger one is held at 200 %.
///
/// Whether the device is a TV comes from [FormFactor.of], so the app builds
/// this below its `FormFactorScope`.
class NfTextScaling extends StatelessWidget {
  const NfTextScaling({super.key, required this.child});

  /// The widget below, which reads the limited text scale.
  final Widget child;

  // The smallest text scale off TV: 50 %.
  static const double _minScale = 0.5;

  // The largest text scale off TV: 200 %.
  static const double _maxScale = 2.0;

  @override
  Widget build(BuildContext context) => FormFactor.of(context).isTv
      ? MediaQuery.withNoTextScaling(child: child)
      : MediaQuery.withClampedTextScaling(
          minScaleFactor: _minScale,
          maxScaleFactor: _maxScale,
          child: child,
        );
}

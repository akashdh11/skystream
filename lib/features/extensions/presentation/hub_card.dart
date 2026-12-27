import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart';

/// The card round one half of an extension page: the repositories, or what is
/// open beside them. What is in it scrolls under its edge.
class HubCard extends StatelessWidget {
  const HubCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final corners = BorderRadius.circular(tokens.radii.group);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(
          color: tokens.colors.hairline,
          width: tokens.sizes.hairline,
        ),
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: ColoredBox(color: tokens.colors.surface1, child: child),
      ),
    );
  }
}

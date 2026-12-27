import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

/// [child], whose animations rest while the app's window is hidden behind the
/// film's ([isAway], null where the film has no window). Flutter draws on there:
/// Windows doesn't tell it, and on Linux the app has to count as in front.
///
/// A screen reader hears nothing of it either: what goes on in the film's window
/// is said by that one's own `OsdSpeech`.
class RestingUnseen extends StatelessWidget {
  const RestingUnseen({super.key, required this.isAway, required this.child});

  final ValueListenable<bool>? isAway;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: isAway ?? const AlwaysStoppedAnimation(false),
    builder: (_, away, child) => ExcludeSemantics(
      excluding: away,
      child: TickerMode(enabled: !away, child: child!),
    ),
    child: child,
  );
}

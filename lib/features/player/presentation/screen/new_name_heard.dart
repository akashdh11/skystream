import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

/// Has TalkBack say the new name of the button [child] as soon as [when] is
/// true. It says none by itself, so a press on Pause would only end the film's
/// sound. Where the film goes on, that is heard, and no word lies over it.
///
/// On Android alone: the other systems' readers have ways of their own.
class NewNameHeard extends StatelessWidget {
  const NewNameHeard({super.key, required this.when, required this.child});

  final bool when;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      liveRegion: when && defaultTargetPlatform == TargetPlatform.android,
      child: child,
    ),
  );
}

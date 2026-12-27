import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, RevealPolicy, ScrollReveal;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, focusedContext;
import 'package:skystream/features/extensions/presentation/cloudstream_page_view.dart';

/// Keeps the control that has the focus in sight on a TV while [child], an
/// extension's window, gets longer or shorter around it.
///
/// An extension takes a part of its window away and puts it back whenever it
/// likes. When the page it shows goes with the remote in it, the focus moves on
/// to the next control, which stands at the top then. With the page back above
/// it that control is far below what shows, and the remote would be nowhere to
/// be seen until the next key.
///
/// Only on a TV: a pointer or a finger scrolls by itself, and a person who has
/// scrolled away from what they pressed last isn't fetched back. And not for a
/// page that has the focus, which takes its own room (see
/// [CloudStreamPageView]).
class FocusInSight extends StatefulWidget {
  const FocusInSight({super.key, required this.child});

  final Widget child;

  @override
  State<FocusInSight> createState() => _FocusInSightState();
}

class _FocusInSightState extends State<FocusInSight> {
  /// Whether the frame that is being laid out was heard of already.
  bool _isAsked = false;

  bool _resized(SizeChangedLayoutNotification _) {
    if (_isAsked) return true;
    _isAsked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isAsked = false;
      if (mounted) _show();
    });
    return true;
  }

  void _show() {
    if (context.nf.device != DeviceClass.tv || !focusShowsIn(this)) return;
    final focused = focusedContext;
    if (focused == null ||
        focused.findAncestorWidgetOfExactType<CloudStreamPageView>() != null) {
      return;
    }
    ScrollReveal.reveal(
      focused,
      const RevealPolicy.centreIfClipped(),
      animate: false,
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<SizeChangedLayoutNotification>(
        onNotification: _resized,
        child: SizeChangedLayoutNotifier(child: widget.child),
      );
}

import 'package:flutter/rendering.dart'
    show
        Offset,
        RenderAbstractViewport,
        RenderBox,
        RenderObject,
        RenderSliver,
        RenderViewportBase,
        Size;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';

/// Hears where a part of a page stands as the page scrolls ([readPlace]), for
/// what changes with that: the page's bar, and a countdown that rests while
/// nobody can see it.
///
/// A scroll is heard before its frame is built, so what depends on it is right
/// in that very frame. A layout that moves something without a scroll, as a
/// window that gets narrower, is heard at the end of its frame, by a widget
/// that was built in it.
mixin ScrollPlace<T extends StatefulWidget> on State<T> {
  ScrollPosition? _position;
  bool _isDue = false;

  /// The page has scrolled to [position], or was laid out again.
  void readPlace(ScrollPosition position);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_read);
      _position = position?..addListener(_read);
    }
    _readAfterFrame();
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _readAfterFrame();
  }

  @override
  void dispose() {
    _position?.removeListener(_read);
    super.dispose();
  }

  void _readAfterFrame() {
    if (_isDue) return;
    _isDue = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isDue = false;
      if (mounted) _read();
    });
  }

  void _read() {
    final position = _position;
    if (position == null ||
        !position.hasPixels ||
        !position.hasViewportDimension) {
      return;
    }
    // A layout may correct the position: nothing can be measured in it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      return _readAfterFrame();
    }
    readPlace(position);
  }
}

/// How far a page scrolls until a line of [object] lies at the top of what a
/// person sees of the page, right under its header: the top of [object], or the
/// line [at] says for its size. Null while it has no place on a page.
double? scrollOffsetOf(RenderObject? object, [double Function(Size size)? at]) {
  if (object is! RenderBox || !object.attached || !object.hasSize) return null;
  final viewport = RenderAbstractViewport.maybeOf(object);
  if (viewport == null) return null;
  final size = object.size;
  return viewport
      .getOffsetToReveal(
        object,
        0,
        rect: Offset(0, at?.call(size) ?? 0) & Size(size.width, 0),
      )
      .offset;
}

/// How much of a page's top is covered by what stays there over [sliver] as the
/// page scrolls, its header, as those before it were laid out last.
double coveredOver(RenderSliver sliver) {
  RenderSliver child = sliver;
  for (var parent = sliver.parent; parent != null; parent = parent.parent) {
    if (parent is RenderViewportBase) {
      var covered = 0.0;
      var isBefore = true;
      parent.visitChildren((at) {
        if (identical(at, child)) isBefore = false;
        if (isBefore && at is RenderSliver) {
          covered += at.geometry?.maxScrollObstructionExtent ?? 0;
        }
      });
      return covered;
    }
    if (parent is RenderSliver) child = parent;
  }
  return 0;
}

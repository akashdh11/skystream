import 'dart:async';

import 'package:meta/meta.dart';

/// A switch that stops a group of calls. A search makes one scope and each of
/// its calls makes a child, so cancelling the search stops them all.
final class CallScope {
  /// A new scope. When [parent] is given, cancelling the parent cancels this
  /// scope too, and a scope made from a cancelled parent is already cancelled.
  CallScope({CallScope? parent}) {
    if (parent != null) {
      if (parent._cancelled) {
        cancel();
      } else {
        parent._children.add(this);
        _parent = parent;
      }
    }
  }

  // An identity set: keeps insertion order, removes in O(1), and CallScope has
  // no ==. A queued update pass can put thousands of children on one scope.
  final Set<CallScope> _children = Set<CallScope>.identity();
  CallScope? _parent;
  final Completer<void> _done = Completer<void>();
  bool _cancelled = false;

  /// Whether this scope has been cancelled: by [cancel], or by the cancel of
  /// its parent while it was still attached. A detached scope no longer
  /// follows its parent.
  bool get isCancelled => _cancelled;

  /// Completes when the scope is cancelled. It never completes with an error.
  Future<void> get whenCancelled => _done.future;

  /// Cancels this scope and every child made from it. Cancelling again does
  /// nothing. The parent and the siblings are left alone.
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _done.complete();
    detach();
    // Each child takes itself out of this list as it is cancelled.
    for (final child in List.of(_children)) {
      child.cancel();
    }
    _children.clear();
  }

  /// Takes this scope out of its parent's children, for a scope whose work
  /// has ended. A later cancel of the parent no longer reaches it, and the
  /// parent keeps no finished child. The scope can still be cancelled
  /// directly. Detaching twice, or with no parent, does nothing.
  void detach() {
    _parent?._children.remove(this);
    _parent = null;
  }

  /// How many children the scope holds. For tests only.
  @visibleForTesting
  int get debugChildCount => _children.length;
}

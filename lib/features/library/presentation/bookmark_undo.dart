/// Ctrl+Z for a bookmark that was just removed (plan 5A, R18).
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:skystream/features/library/application/library_tab.dart'
    show libraryShownTabProvider;

// It lies in the Library that it is of (`LibraryScreen` says more).
// ignore: riverpod_lint/provider_dependencies
/// Brings the bookmark that was removed last back with Ctrl+Z, or with ⌘Z on
/// Apple's devices: no key reaches a message, so its Undo alone would be nothing
/// to somebody without a pointer.
///
/// It counts once, for the last one, and as long as Library stays open. On
/// another tab and under another page the key means nothing here, a page over the
/// whole app included, such as a title's or the Library over that.
class BookmarkUndo extends ConsumerStatefulWidget {
  /// The shortcut for the Library in [child].
  const BookmarkUndo({super.key, required this.child});

  final Widget child;

  /// The one around [context].
  static BookmarkUndoState of(BuildContext context) =>
      context.findAncestorStateOfType<BookmarkUndoState>()!;

  @override
  ConsumerState<BookmarkUndo> createState() => BookmarkUndoState();
}

class BookmarkUndoState extends ConsumerState<BookmarkUndo> {
  VoidCallback? _undo;
  ModalRoute<Object?>? _route;

  /// Takes [undo] for what the next Ctrl+Z does, in place of the one before.
  void offer(VoidCallback undo) => _undo = undo;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_keySeen);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keySeen);
    super.dispose();
  }

  bool _keySeen(KeyEvent event) {
    final undo = _undo;
    if (undo == null || !_keys.accepts(event, HardwareKeyboard.instance)) {
      return false;
    }
    if (!FocusEngine.of(context).isShown(_route) ||
        ref.read(libraryShownTabProvider) != LibraryTab.bookmarks) {
      return false;
    }
    _undo = null;
    undo();
    return true;
  }

  static SingleActivator get _keys => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.iOS => const SingleActivator(
      LogicalKeyboardKey.keyZ,
      meta: true,
      includeRepeats: false,
    ),
    _ => const SingleActivator(
      LogicalKeyboardKey.keyZ,
      control: true,
      includeRepeats: false,
    ),
  };

  @override
  Widget build(BuildContext context) => widget.child;
}

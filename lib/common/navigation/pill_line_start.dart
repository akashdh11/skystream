/// How a page tells the shell that something of its own stands at the start of
/// the line on which a top pill lies, where the shell has the app's wordmark.
library;

import 'package:flutter/widgets.dart';

/// The start of the line on which the shell's top pill lies: who has it.
///
/// The shell's wordmark stands there (`ShellWordmark`), over every tab. A page
/// can't reach the shell's chrome, nor the shell read a page, so a page whose
/// own part stands in the same place, or is a wordmark itself, puts a
/// [TakesPillLineStart] round that part, and the shell's gives way for as long.
///
/// The shell owns one for its life, and puts it round its tabs
/// ([PillLineStartScope]). Only the tab on show has its widgets in the tree
/// (`CurrentTabContainer`), so what another tab keeps takes nothing.
///
/// Its listeners hear of it when [taken] changes, mostly in a build: a listener
/// may paint again, and build nothing.
final class PillLineStart extends ChangeNotifier {
  final Set<Object> _takers = {};

  /// Whether a page's own part stands there.
  bool get taken => _takers.isNotEmpty;

  /// Takes the place for [taker].
  void take(Object taker) {
    if (_takers.add(taker) && _takers.length == 1) notifyListeners();
  }

  /// Gives back what [taker] took, if it did.
  void giveBack(Object taker) {
    if (_takers.remove(taker) && _takers.isEmpty) notifyListeners();
  }
}

/// Puts a [PillLineStart] in the tree, for the [TakesPillLineStart] below it.
class PillLineStartScope extends InheritedWidget {
  /// Puts [place] over [child].
  const PillLineStartScope({
    super.key,
    required this.place,
    required super.child,
  });

  /// The place that the pages below may take.
  final PillLineStart place;

  @override
  bool updateShouldNotify(PillLineStartScope oldWidget) =>
      !identical(place, oldWidget.place);
}

/// Has the start of the top pill's line for [child] while it is in the tree and
/// [takes]. Outside a shell it does nothing.
class TakesPillLineStart extends StatefulWidget {
  /// Takes the place for [child] while [takes].
  const TakesPillLineStart({
    super.key,
    required this.takes,
    required this.child,
  });

  /// Whether [child] shows and stands there.
  final bool takes;

  /// The page's part.
  final Widget child;

  @override
  State<TakesPillLineStart> createState() => _TakesPillLineStartState();
}

class _TakesPillLineStartState extends State<TakesPillLineStart> {
  PillLineStart? _place;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final place = context
        .dependOnInheritedWidgetOfExactType<PillLineStartScope>()
        ?.place;
    if (identical(place, _place)) return;
    _place?.giveBack(this);
    _place = place;
    _tell();
  }

  @override
  void didUpdateWidget(TakesPillLineStart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _tell();
  }

  void _tell() => widget.takes ? _place?.take(this) : _place?.giveBack(this);

  // Not in `dispose`: the shell may be gone by then, and the place with it.
  @override
  void deactivate() {
    _place?.giveBack(this);
    _place = null;
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

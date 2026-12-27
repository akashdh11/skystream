import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusEngineController, FocusMemory, afterFrameFocus;
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsPath, settingsPlaceIn;
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, focusedContext, stopIdOf;
import 'package:skystream/features/settings/settings.dart'
    show SettingsNote, settingsGroupOf, settingsListGroup;

/// Keeps a person at the keys where they are in Settings, as its layout changes
/// with the window: a page has its stops by the same names in both layouts, but
/// each is a route of its own, and Flutter takes no focus from one to another.
///
/// The shell notes the stop as the layout changes ([note]) and hands it over once
/// it has gone to the other spelling ([goOnIn]). Until the focus is there the stop
/// stays noted, so a window that changes again meanwhile loses nothing. Whoever
/// presses a key or goes on with a finger or a mouse has it their way, and so has
/// what else takes the focus or asks for it: the search is open over the shell as
/// the window changes, and what it finds may be on the same page.
class SettingsKeys {
  /// Those of a shell whose Settings has [_note], what is left there by who asks
  /// for a page or a row of it.
  SettingsKeys(this._note) {
    _note.addListener(_drop);
  }

  final SettingsNote _note;

  /// The stop that waits to have the focus again, or null for none.
  String? _stop;

  /// The place whose page was open then, or null for the list.
  SettingsPlace? _place;

  /// How many keys had been pressed as it was noted.
  int _keyDowns = 0;

  /// The latest hand-over: one that a later one has followed does nothing.
  int _latest = 0;

  /// How the names of all stops in Settings begin.
  static const String _own = 'settings-';

  bool _isOver(FocusEngineController engine) =>
      !focusShows || engine.keyDowns != _keyDowns;

  /// Notes where the keys are, before anything is built in the new layout. That is
  /// nowhere while the focus doesn't show, is on nothing of Settings, or is on
  /// what a wheel has scrolled away: a person looks at something else then.
  ///
  /// With [isCovered] a picker or another page lies over the shell and has the
  /// focus. Then it is where the page at [here], the location in force, had it
  /// last, which is where it would go back to.
  void note(
    BuildContext context, {
    required Uri here,
    required bool isCovered,
  }) {
    final engine = FocusEngine.of(context);
    if (_stop != null && (isCovered || !_isOver(engine))) return;
    final stop = isCovered
        ? FocusMemory.of(context).lastFocused(ValueKey<String>(here.path))
        : _shown;
    _stop = stop != null && stop.startsWith(_own) ? stop : null;
    _place = settingsPlaceIn(here);
    _keyDowns = engine.keyDowns;
  }

  /// What lay over the shell has gone. The keys that were pressed there moved
  /// nothing here.
  void comeBack(BuildContext context) =>
      _keyDowns = FocusEngine.of(context).keyDowns;

  /// Forgets what was noted, also if it is on its way.
  void _drop() {
    _stop = null;
    _latest++;
  }

  void dispose() => _note.removeListener(_drop);

  /// The stop that has the focus, while both show.
  static String? get _shown => focusShows && _isInSight
      ? stopIdOf(FocusManager.instance.primaryFocus)
      : null;

  static bool get _isInSight {
    final box = focusedContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox) return true;
    final view = viewport as RenderBox;
    final toView = box.getTransformTo(view);
    // A list may keep the row with the focus once it is out of its reach, and has
    // no place for it then.
    if (toView.isZero()) return false;
    final place = MatrixUtils.transformRect(toView, Offset.zero & box.size);
    return (Offset.zero & view.size).overlaps(place);
  }

  /// Puts the focus on the noted stop of the page at [to], which the next frame
  /// draws, or into its group when it has no such stop, as a page with a list
  /// beside it has no Back. A list that goes to its place once it is drawn has the
  /// stop a frame later, or takes the focus there itself.
  ///
  /// [from] is the same place in the spelling that it had. When it isn't the one
  /// that was noted, as after a link, nothing is moved.
  void goOnIn(BuildContext context, {required Uri from, required Uri to}) {
    final stop = _stop;
    if (stop == null) return;
    final place = settingsPlaceIn(to);
    final isSettings = place != null || to.path == kSettingsPath;
    if (!isSettings || settingsPlaceIn(from) != _place) return _drop();
    final group = place == null ? settingsListGroup : settingsGroupOf(place);
    final engine = FocusEngine.of(context);
    final page = ValueKey<String>(to.path);
    final mine = ++_latest;
    String? focused() => stopIdOf(FocusManager.instance.primaryFocus);
    afterFrameFocus(() {
      if (mine != _latest) return;
      final hasGone = _isOver(engine) || !(focused()?.startsWith(_own) ?? true);
      if (hasGone || engine.focusStop(page, stop)) return _drop();
      afterFrameFocus(() {
        if (mine != _latest) return;
        _drop();
        // The new page may have begun on its list meanwhile, as a page that a key
        // opened does.
        final now = focused();
        final isElsewhere =
            now != null && !now.startsWith('$settingsListGroup.');
        if (_isOver(engine) || isElsewhere) return;
        if (!engine.focusStop(page, stop)) engine.requestEntry(group);
      }, requestFrame: true);
    }, requestFrame: true);
  }
}

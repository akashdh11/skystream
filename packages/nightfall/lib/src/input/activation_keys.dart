import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show Intent, ShortcutActivator, SingleActivator, WidgetsApp;

/// Whether [key] activates what has focus: Select, the middle of a remote's
/// D-pad; Enter and the Enter of the numeric keypad; Space; and the A button
/// of a game controller.
///
/// One set for the whole app, so a remote, a keyboard and a controller activate
/// the same things. [OptionsKeyHandler] reads it to tell a press that activates
/// from one held for options.
bool isActivationKey(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.select ||
  LogicalKeyboardKey.enter ||
  LogicalKeyboardKey.numpadEnter ||
  LogicalKeyboardKey.space ||
  LogicalKeyboardKey.gameButtonA => true,
  _ => false,
};

/// The shortcuts of an app that fires an activation key once: the framework's
/// own for this platform, built when asked, but with each activation key going
/// down alone, never again on its repeats.
///
/// Pass it to the app, as `MaterialApp(shortcuts: nfAppShortcuts())`. Every
/// call builds a map of its own, so an app that rebuilds keeps the one it made.
///
/// The framework's shortcuts activate on a key going down and on every repeat
/// of it. OK held on a card opens its options on the first repeat, and the
/// repeats after that would activate whatever takes focus next: a menu item, a
/// dialog's button. With this, the first activation is the only one.
///
/// Each activator whose trigger is an activation key ([isActivationKey]) is
/// copied with its modifiers and without repeats. That is judged by the key,
/// not by the intent: on the web the framework sends Space to a prioritized
/// activate-or-scroll and Enter to a button activation, and both must go too.
/// Every other entry is the framework's own, so Tab and the arrows still
/// repeat.
///
/// Text fields are as they were. `DefaultTextEditingShortcuts` stops Space and
/// Enter before the app's shortcuts see them.
Map<ShortcutActivator, Intent> nfAppShortcuts() =>
    firingActivationKeysOnce(WidgetsApp.defaultShortcuts);

/// [shortcuts] with each [SingleActivator] whose trigger is an activation key
/// replaced by a copy that has the same modifiers and does not repeat. The
/// other entries are [shortcuts]' own. The intents are never touched.
///
/// [nfAppShortcuts] is this applied to the framework's defaults, which have no
/// modifiers on an activation key; the test of what is copied passes its own.
@visibleForTesting
Map<ShortcutActivator, Intent> firingActivationKeysOnce(
  Map<ShortcutActivator, Intent> shortcuts,
) => {
  for (final MapEntry(key: activator, value: intent) in shortcuts.entries)
    if (activator is SingleActivator && isActivationKey(activator.trigger))
      SingleActivator(
        activator.trigger,
        control: activator.control,
        shift: activator.shift,
        alt: activator.alt,
        meta: activator.meta,
        numLock: activator.numLock,
        includeRepeats: false,
      ): intent
    else
      activator: intent,
};

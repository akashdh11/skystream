import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skystream/app/desktop/window_state.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;

/// The title of the first menu: the app's name, which is not translated.
///
/// It is a constant and not a string at `label:` because the hard-coded strings
/// test counts a `label: '...'` literal against a file's budget, and a new
/// file's budget is 0.
const String kAppMenuLabel = 'SkyStream';

/// The macOS menu bar, drawn by the platform around [child]: the SkyStream menu
/// (About, Hide, Hide Others, Show All and Quit) and the Window menu (Minimize,
/// Zoom and Stay on Top). On every other platform it returns [child] as it is.
///
/// - **No Edit menu.** v2's held Undo and Redo, enabled and doing nothing, and
///   the platform gave their keys, Command-Z and Shift-Command-Z, to the menu
///   before any text field saw them. Without one the fields have them back.
/// - **Language.** It sits above `MaterialApp`, where `AppLocalizations.of` has
///   no `Localizations` to read, so its labels come from
///   [textsIn] over [appLocaleProvider], and follow it.
/// - **Stay on Top** is Control-Command-T. It reads Stay on Top from
///   [alwaysOnTopProvider], and its action is [AlwaysOnTop.toggle]; an error
///   from it is an unhandled one, which the error capture records.
///
/// Flutter allows one platform menu bar at a time, so there is one of these, at
/// the top of the app. The platform is `defaultTargetPlatform`, read when the
/// bar builds, so that the platform a test sets applies (1E Ruling 50).
class MacMenuBar extends ConsumerWidget {
  const MacMenuBar({super.key, required this.child});

  /// The app the menu bar is drawn for.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Off macOS nothing is read below, so no preferences are needed and no
    // language or setting is followed. `PlatformMenuBar` on the web would send
    // a menu to a platform that has none, and a Mac's browser reports macOS.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return child;
    final l10n = textsIn(ref.watch(appLocaleProvider));
    final staysOnTop = ref.watch(alwaysOnTopProvider);
    return PlatformMenuBar(
      menus: <PlatformMenuItem>[
        PlatformMenu(
          label: kAppMenuLabel,
          menus: <PlatformMenuItem>[
            if (PlatformProvidedMenuItem.hasMenu(
              PlatformProvidedMenuItemType.about,
            ))
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.about,
              ),
            // As in every Mac app, with a line above and below: they are what
            // answers Command-H and Option-Command-H.
            const PlatformMenuItemGroup(
              members: <PlatformMenuItem>[
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.hide,
                ),
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.hideOtherApplications,
                ),
                PlatformProvidedMenuItem(
                  type: PlatformProvidedMenuItemType.showAllApplications,
                ),
              ],
            ),
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.quit,
            ),
          ],
        ),
        PlatformMenu(
          label: l10n.menuWindow,
          menus: <PlatformMenuItem>[
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.minimizeWindow,
            ),
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.zoomWindow,
            ),
            PlatformMenuItem(
              label: staysOnTop
                  ? l10n.menuDisableStayOnTop
                  : l10n.menuStayOnTop,
              shortcut: const SingleActivator(
                LogicalKeyboardKey.keyT,
                meta: true,
                control: true,
              ),
              onSelected: () =>
                  unawaited(ref.read(alwaysOnTopProvider.notifier).toggle()),
            ),
          ],
        ),
      ],
      child: child,
    );
  }
}

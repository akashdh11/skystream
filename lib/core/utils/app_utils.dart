import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class AppUtils {
  // Registered by bootstrap() (lib/app/bootstrap/bootstrap.dart) before it
  // mounts the root it made, and again by each Retry that mounts another.
  static void Function([Future<void> Function()? between])? _restartImpl;

  static void setRestartFunction(
    void Function([Future<void> Function()? between]) fn,
  ) {
    _restartImpl = fn;
  }

  /// Two-phase restart:
  /// Phase 1 — replace the widget tree with [meanwhile], or an empty widget, so
  ///            Flutter
  ///            disposes the old ProviderScope, GoRouter GlobalKey, and all
  ///            stream subscriptions in the current frame.
  /// Phase 2 — once the frame that did so is complete, call the registered
  ///            rebuild function to mount a fresh tree.
  ///
  /// With [between], the fresh tree is mounted once that has ended. A reset
  /// clears the data there, when nothing of the app is running (plan 6F).
  static Future<void> restartApp(
    BuildContext? context, {
    Widget meanwhile = const SizedBox.shrink(),
    Future<void> Function()? between,
  }) async {
    final fn = _restartImpl;
    if (fn == null) {
      if (kDebugMode) {
        debugPrint("AppUtils.restartApp: no restart function registered");
      }
      return;
    }

    // Phase 1: clear the entire widget tree.
    await showInstead(meanwhile);

    // Phase 2: rebuild.
    fn(between);
  }

  /// Shows [page] in place of the whole app, scope and all, and ends once the
  /// app's tree is gone.
  static Future<void> showInstead(Widget page) async {
    final shown = GlobalKey();
    // Without a ProviderScope on purpose: bootstrap()'s root brings its own when
    // it is mounted again.
    // ignore: riverpod_lint/missing_provider_scope
    runApp(KeyedSubtree(key: shown, child: page));
    // A frame that was due already may come before runApp's: the old tree still
    // stands at its end.
    do {
      await WidgetsBinding.instance.endOfFrame;
    } while (shown.currentContext == null);
  }

  static bool isLocalFile(String path) {
    if (path.isEmpty) return false;
    // Android/Linux/macOS absolute
    if (path.startsWith('/')) return true;
    // Windows absolute (C:\ or D:/)
    if (RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(path)) return true;
    // File URL
    if (path.startsWith('file:')) return true;
    return false;
  }

  static String normalizeUrl(String url) {
    if (url.isEmpty) return url;
    if (Platform.isAndroid) return url;

    if (isLocalFile(url) && !url.startsWith('file:')) {
      if (url.startsWith('/')) {
        return 'file://$url';
      }
      // Windows absolute path like C:\
      // Standardize on forward slashes for valid file:/// URIs
      final standardizedPath = url.replaceAll('\\', '/');
      return 'file:///$standardizedPath';
    }
    return url;
  }
}

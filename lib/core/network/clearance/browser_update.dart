/// Updating the browser engine that sites' checks run in, on Android: Android
/// System WebView, or Chrome on Android 8 and 9 where that is the engine.
/// `BrowserUpdate.kt` answers, in the activity that shows the app.
library;

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('skystream/browser_update');

/// Whether Google's store has a page of the engine in use. False on Android 7,
/// for an engine that comes with the system, without the store, and where
/// nothing answers: an engine without the app's screen, or another system.
Future<bool> browserUpdateIsPossible() => _ask('isPossible');

/// Opens that page, and says whether it did.
Future<bool> openBrowserUpdate() => _ask('open');

Future<bool> _ask(String method) async {
  try {
    return await _channel.invokeMethod<bool>(method) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

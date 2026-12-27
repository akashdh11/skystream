import 'package:file_picker/file_picker.dart' show FilePicker;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Lets the system's file windows open on a Mac.
///
/// `file_picker` looks there for an entitlement in the app's signature, and opens
/// no window without it. Only an app in Apple's sandbox needs that one. None of
/// our builds is in it, and the released app is signed without any entitlement
/// (`release.yml`), so every window would be refused there: for a subtitle, the
/// downloads' folder and a backup alike. The package has this call for such an
/// app; on every other system it does nothing.
///
/// `AppStartup` calls it once, after the first frame. It never fails.
Future<void> allowFileWindows() async {
  try {
    await FilePicker.skipEntitlementsChecks();
  } on Object catch (error) {
    talker.warning(
      'Start-up: the file windows may not open (${error.runtimeType})',
    );
  }
}

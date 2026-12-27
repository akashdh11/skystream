import 'package:file_picker/file_picker.dart';

/// A subtitle file on this device, and what it is called.
typedef DeviceSubtitle = ({Uri uri, String name});

/// Lets a person choose a file of one of [kinds], which are the ends of names,
/// under [title] where the system's window shows one. Null when they chose none.
/// Fails where the device has nothing to choose with, as many a TV.
typedef PickDeviceSubtitle = Future<DeviceSubtitle?> Function(
  List<String> kinds, {
  required String title,
});

/// The system's own way to choose a file.
Future<DeviceSubtitle?> pickDeviceSubtitle(
  List<String> kinds, {
  required String title,
}) async {
  final picked = await FilePicker.pickFile(
    // Without one, Linux shows the package's own name.
    dialogTitle: title,
    type: FileType.custom,
    allowedExtensions: kinds,
  );
  return switch (picked) {
    PlatformFile(:final path?, :final name) => (
      uri: Uri.file(path),
      name: name,
    ),
    _ => null,
  };
}

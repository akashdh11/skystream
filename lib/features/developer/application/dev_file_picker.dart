import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dev_file_picker.g.dart';

/// A file the person chose on the developer page.
class PickedDevFile {
  const PickedDevFile({required this.name, required this.path});

  /// The file's name, with its extension. It titles the launch.
  final String name;

  /// Where the file is on the device: what the player is given as its video.
  final String path;
}

/// How the developer page asks the person for a file: the system's picker,
/// which a test replaces with an answer of its own.
abstract interface class DevFilePicker {
  /// Asks for one file: a video when [videoOnly], else any file (a torrent
  /// file has no type of its own). [title] names the system's window where it
  /// shows a name; without one, Linux would call it "flutter picker".
  ///
  /// Completes with null when the person leaves without choosing, and when the
  /// file they chose is not on the device's disk, so it has no path to play.
  Future<PickedDevFile?> pick({required bool videoOnly, required String title});
}

/// The picker the developer page uses: the system's, through `file_picker`.
/// A test overrides it with a [DevFilePicker] that answers for the person.
@Riverpod(keepAlive: true)
DevFilePicker devFilePicker(Ref ref) => const SystemDevFilePicker();

/// The system's picker, through `file_picker`.
///
/// The class is the production picker; only [pickFile] is for tests. It is the
/// one thing the picker asks of `file_picker`, narrowed to the two arguments the
/// page passes: a test gives its own and need not stand in for the whole
/// platform interface, with its dozen options, which a new version of the
/// plugin may add to. The analyzer reports a use of it outside a test.
class SystemDevFilePicker implements DevFilePicker {
  const SystemDevFilePicker({@visibleForTesting this.pickFile = _pickFile});

  /// Asks `file_picker` for one file of the kind [type] says, in a window
  /// called [title], and answers it, or null when the person leaves.
  final Future<PlatformFile?> Function({
    required FileType type,
    required String title,
  })
  pickFile;

  @override
  Future<PickedDevFile?> pick({
    required bool videoOnly,
    required String title,
  }) async {
    final picked = await pickFile(
      type: videoOnly ? FileType.video : FileType.any,
      title: title,
    );
    final path = picked?.path;
    if (picked == null || path == null) return null;
    return PickedDevFile(name: picked.name, path: path);
  }
}

Future<PlatformFile?> _pickFile({
  required FileType type,
  required String title,
}) => FilePicker.pickFile(type: type, dialogTitle: title);

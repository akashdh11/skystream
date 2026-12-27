import 'dart:io';

/// Replaces the contents of [file] with [contents], so that a reader, or a
/// process that dies half way, finds the old text or the new and never a mix.
///
/// The text goes to `<name>.tmp` beside the file, as UTF-8 and flushed to the
/// disk, and the temporary file is then renamed over [file]. On every platform
/// `dart:io` runs on, that rename replaces a file that is already there. [file]
/// is created when it does not exist, but its directory is not.
///
/// This throws when a step fails, and then [file] holds what it held before:
/// what a failure means is for the caller to decide. The temporary file is
/// deleted, if it can be.
///
/// The temporary name is fixed, so two writes to one file at the same moment
/// would share it. A file is written one write at a time.
Future<void> writeFileAtomically(File file, String contents) async {
  final temporary = File('${file.path}.tmp');
  try {
    await temporary.writeAsString(contents, flush: true);
    await temporary.rename(file.path);
  } on Object {
    try {
      await temporary.delete();
    } on Object {
      // The failure to report is the first one. A temporary file that stays is
      // written over by the next call.
    }
    rethrow;
  }
}

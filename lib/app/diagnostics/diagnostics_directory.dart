import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The folder the app keeps its diagnostics in: `<support>/diagnostics`, where
/// `<support>` is the app's support directory.
///
/// The log files (`app.log`, `app.1.log`), the crash store (`crashes.jsonl`),
/// the unclean-exit marker and the safe-start and exit-check files all live
/// there. The folder is created, parents included, when it is missing, and an
/// existing one is left as it is.
///
/// **The folder never stops a start.** Start-up asks for it before the app
/// runs, so a folder that cannot be made, on a full disk, under a parent that
/// cannot be written, or with a file in its way, does not throw: the path is
/// returned all the same. Every user of the folder copes with one that is not
/// there. The crash store and the log file sink create it when they first
/// write. The unclean-exit marker, safe start and the exit-reason reader lose
/// what they write, and none of them throws: the next launch finds no marker,
/// a count of 0 and no saved check. The marker and safe start log a warning
/// when a write fails.
///
/// Only a failure of [supportDirectory] itself is thrown, since without it
/// there is no path to give.
///
/// [supportDirectory] answers the support directory, which is
/// `getApplicationSupportDirectory` unless given. A test gives its own.
Future<Directory> diagnosticsDirectory({
  Future<Directory> Function()? supportDirectory,
}) async {
  final support = await (supportDirectory ?? getApplicationSupportDirectory)();
  final dir = Directory(p.join(support.path, 'diagnostics'));
  try {
    await dir.create(recursive: true);
  } on Object {
    // Every user of the folder copes with one that is not there (see above),
    // and a start that stopped here would show nothing at all.
  }
  return dir;
}

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'import_mark.g.dart';

/// The app's [ImportMark].
@Riverpod(keepAlive: true)
ImportMark importMark(Ref ref) =>
    ImportMark(ref.watch(appSupportDirectoryProvider));

/// An empty file in the app's support folder for as long as a run of the v2
/// import goes on (plan 7A, R4): made before it, and deleted once it has ended,
/// well or with an error that the person was told of. So a start that finds it
/// knows that the last run was cut off.
///
/// `PrefKeys.v2ImportInterruptedLaunches` counts those runs, but a setting can't
/// be put back on a device without room, which is where an import fails most.
/// Deleting a file needs none.
class ImportMark {
  ImportMark(Directory support) : _file = File(p.join(support.path, fileName));

  static const String fileName = 'v2_import_running';

  final File _file;

  /// The last piece of work, which the next one waits for: start-up waits for
  /// neither longer than a moment, and a slow [put] must not come after [take].
  Future<void> _last = Future.value();

  /// Whether the last run was cut off, or one is going. It asks the disk at once,
  /// so ask only when launches have been counted.
  bool get isThere => _file.existsSync();

  /// Makes it. It never fails: without it an import that is cut off again and
  /// again is only begun again each time.
  Future<void> put() => _quietly('made', _file.create);

  /// Deletes it. It never fails either: the count stands then.
  Future<void> take() => _quietly('deleted', () async {
    if (await _file.exists()) await _file.delete();
  });

  Future<void> _quietly(String done, Future<void> Function() work) =>
      _last = _last.then((_) async {
        try {
          await work();
        } on Object catch (error) {
          talker.warning(
            "Start-up: the import's mark was not $done (${error.runtimeType})",
          );
        }
      });
}

// Plan 6F, R11, and plan 5B, R23: what a person was downloading is gone after a
// Factory Reset, wherever its part lies, and what was finished is still there.
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart'
    show EngineFolder, RealDisk, partPath;
import 'package:skystream/app/storage/factory_reset.dart';
import 'package:skystream/app/storage/reset_note.dart' show ResetNoteFile;
import 'package:skystream/common/downloads/engine_home.dart'
    show appNameIn, engineFolderIn;

import '../../support/memory_secure_store.dart' show MemorySecureStore;
import '../support/test_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the part of an unfinished film goes with the reset, from the folder that '
    'the person chose; the finished one beside it stays',
    () async {
      final root = await Directory.systemTemp.createTemp('reset_downloads');
      addTearDown(() => root.delete(recursive: true));
      final support = await Directory(p.join(root.path, 'dev.example.app'))
          .create();
      final films = p.join(root.path, 'My films', 'Skystream');
      final engine = EngineFolder(const RealDisk(), engineFolderIn(support));
      await Directory(engine.path).create();
      final part = File(
        partPath((
          folder: films,
          installation: await engine.installation(appNameIn(support)),
          id: 'v3-1',
        )),
      );
      final finished = File(p.join(films, 'A film', 'A film.mp4'));
      for (final file in [part, finished]) {
        await file.create(recursive: true);
        await file.writeAsString('x');
      }
      final prefs = await testPreferences({
        'download_directory': p.join(root.path, 'My films'),
      });

      var partAtTheEnd = true;
      final reset = OwnReset(
        erase: () => const FactoryResetParts().eraseDownloads(
          support: support,
          prefs: prefs,
        ),
        store: MemorySecureStore(),
        note: ResetNoteFile(support),
        files: () async {},
        end: (_) async {
          partAtTheEnd = part.existsSync();
          throw const _Ended();
        },
      );
      expect(await reset.prepare({}), isNull);
      await expectLater(
        reset.finish(const Locale('en')),
        throwsA(isA<_Ended>()),
      );
      expect(partAtTheEnd, isFalse);
      expect(finished.existsSync(), isTrue);
      expect(Directory(engine.path).existsSync(), isFalse);
    },
  );
}

final class _Ended implements Exception {
  const _Ended();
}

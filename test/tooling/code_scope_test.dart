import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('scope');
    for (final f in [
      'lib/a.dart',
      'lib/b.dart',
      'lib/features/player/p.dart',
      'lib/x.g.dart',
      'lib/l10n/generated/app_localizations.dart',
      'packages/nightfall/lib/n.dart',
      'packages/device_levels/lib/v.dart',
      'test/t_test.dart',
      'build/ignored.dart',
    ]) {
      File('${root.path}/$f')
        ..createSync(recursive: true)
        ..writeAsStringSync('');
    }
    File('${root.path}/test/architecture/legacy_paths.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('# v2 files\n\nlib/a.dart\ntest/t_test.dart\n');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('new code is every Dart file not listed and not generated', () {
    expect(CodeScope(root).newCodeFiles().toSet(), {
      'lib/b.dart',
      'lib/features/player/p.dart',
      'packages/nightfall/lib/n.dart',
    });
  });
  test('app code is new code under lib and the runtime members', () {
    expect(CodeScope(root).newAppCodeFiles().toSet(), {
      'lib/b.dart',
      'lib/features/player/p.dart',
      'packages/nightfall/lib/n.dart',
    });
  });
  test('comment and blank lines are not paths', () {
    expect(CodeScope(root).legacyPaths, {'lib/a.dart', 'test/t_test.dart'});
  });
  // The tests above reach the scope through one fixture. These pin what that
  // fixture cannot show: every scanned root, tool output, the runtime members,
  // the torrents' package as a whole folder, and every generated suffix.
  test('the scan covers lib, test, integration_test, test_driver, tool and the members, in order', () {
    final scanned = [
      'integration_test/a_test.dart',
      'lib/a.dart',
      for (final p in kWorkspacePackages) 'packages/$p/lib/a.dart',
      'packages/sky_core/test/a_test.dart',
      'test/a_test.dart',
      'test_driver/a.dart',
      'tool/a.dart',
    ]..sort();
    final repo = _repo([
      ...scanned,
      // Outside the scope: the kept packages, the player's engines, other
      // folders, other files.
      for (final p in kKeptPackages) 'packages/$p/lib/a.dart',
      for (final p in kPlayerEnginePackages) 'packages/$p/lib/a.dart',
      'android/a.dart',
      'docs/a.dart',
      'lib/data.json',
      'packages/nightfall/pubspec.yaml',
    ]);
    expect(CodeScope(repo).dartFiles(), scanned);
  });
  test('the player engines have a list of their own, without what tools '
      'write', () {
    final sources = [
      for (final p in kPlayerEnginePackages) 'packages/$p/lib/a.dart',
      'packages/sky_player_android/example/lib/main.dart',
      'packages/sky_player_android/test/a_test.dart',
    ]..sort();
    final repo = _repo([
      ...sources,
      'packages/sky_core/lib/a.dart',
      'packages/sky_player_android/build/a.dart',
      'packages/sky_player_android/example/build/a.dart',
      'packages/sky_player_android/lib/src/messages.g.dart',
      'packages/sky_player_darwin/.dart_tool/a.dart',
    ]);
    expect(CodeScope(repo).engineFiles(), sources);
  });
  test('a package build folder and any .dart_tool are tool output', () {
    final repo = _repo([
      'packages/nightfall/build/native_assets/a.dart',
      'packages/nightfall/.dart_tool/a.dart',
      'tool/.dart_tool/a.dart',
      // A source folder that only has the name is still source.
      'lib/build/a.dart',
      'tool/build/a.dart',
    ]);
    expect(CodeScope(repo).dartFiles(), [
      'lib/build/a.dart',
      'tool/build/a.dart',
    ]);
  });
  test('app code leaves out sky_test and every test folder', () {
    final repo = _repo([
      'lib/a.dart',
      'packages/nightfall/lib/a.dart',
      'packages/sky_core/lib/a.dart',
      'packages/sky_net/lib/a.dart',
      'packages/sky_data/lib/a.dart',
      'packages/sky_extensions/lib/a.dart',
      'packages/sky_downloads/lib/a.dart',
      'packages/sky_test/lib/a.dart',
      'packages/nightfall/test/a_test.dart',
      'test/a_test.dart',
      'integration_test/a_test.dart',
      'tool/a.dart',
    ]);
    expect(CodeScope(repo).newAppCodeFiles().toSet(), {
      'lib/a.dart',
      'packages/nightfall/lib/a.dart',
      'packages/sky_core/lib/a.dart',
      'packages/sky_net/lib/a.dart',
      'packages/sky_data/lib/a.dart',
      'packages/sky_extensions/lib/a.dart',
      'packages/sky_downloads/lib/a.dart',
    });
  });
  test('what ships is lib and the lib folder of every package but sky_test, '
      'the listed files with it', () {
    final shipping = [
      'lib/a.dart',
      for (final p in [
        ...kWorkspacePackages,
        ...kPlayerEnginePackages,
        ...kKeptPackages,
      ])
        if (p != 'sky_test') 'packages/$p/lib/src/a.dart',
    ]..sort();
    final repo = _repo([
      ...shipping,
      'packages/sky_test/lib/a.dart',
      'packages/sky_core/test/a_test.dart',
      'packages/cs3_engine/example/lib/main.dart',
      'packages/sky_player_mpv/lib/src/messages.g.dart',
      'test/a_test.dart',
      'tool/a.dart',
    ]);
    File('${repo.path}/test/architecture/legacy_paths.txt')
        .writeAsStringSync('lib/a.dart\n');
    expect(CodeScope(repo).appCodeFiles(), shipping);
  });
  test("only the torrents' package is left out, as a whole folder and not as a "
      "name's beginning", () {
    for (final (path, isOut) in [
      ('packages/flutter_torrent_server/lib/x.dart', true),
      ('packages/flutter_torrent_server_x/lib/x.dart', false),
      ('lib/features/player/presentation/screen/player_screen.dart', false),
      ('test/features/player/player_session_test.dart', false),
      ('integration_test/player/qoe_test.dart', false),
    ]) {
      expect(CodeScope.isPlayerTerritory(path), isOut, reason: path);
    }
  });
  test(
    'generated files are four builder suffixes and the l10n output folder',
    () {
      for (final path in [
        'lib/a.g.dart',
        'lib/a.freezed.dart',
        'packages/sky_data/lib/a.drift.dart',
        'test/a.mocks.dart',
        'lib/l10n/generated/app_localizations_en.dart',
      ]) {
        expect(CodeScope.isGenerated(path), isTrue, reason: path);
      }
      for (final path in [
        'lib/a.dart',
        'lib/g.dart',
        'lib/l10n/l10n.dart',
        'lib/l10n_generated.dart',
      ]) {
        expect(CodeScope.isGenerated(path), isFalse, reason: path);
      }
    },
  );
}

/// A scratch repository holding [files], all empty, and an empty legacy list.
Directory _repo(List<String> files) {
  final dir = Directory.systemTemp.createTempSync('scope');
  addTearDown(() => dir.deleteSync(recursive: true));
  for (final f in [...files, 'test/architecture/legacy_paths.txt']) {
    File('${dir.path}/$f')
      ..createSync(recursive: true)
      ..writeAsStringSync('');
  }
  return dir;
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/v2_download_folders.dart';

// The channel that `path_provider` asks where no platform's own implementation
// is registered, as in a test.
const _channel = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Preferences prefs;
  late List<String> asked;

  /// Answers for the system's folders: by the method's name, and nothing for
  /// the others, as for a plugin that isn't there.
  void answer(Map<String, String?> folders) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          asked.add(call.method);
          return folders.containsKey(call.method)
              ? folders[call.method]
              : throw MissingPluginException();
        });
  }

  setUp(() async {
    asked = [];
    answer(const {});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  Future<V2DownloadFolders> foldersOn(String system, String support) =>
      v2DownloadFolders(
        support: Directory(support),
        prefs: prefs,
        operatingSystem: system,
      );

  test('Android: all of it follows from where the app is, and no plugin is '
      'asked', () async {
    final folders = await foldersOn(
      'android',
      '/data/user/10/com.example.app/files',
    );
    expect(folders.support, '/data/user/10/com.example.app/files');
    expect(
      folders.preferences,
      '/data/user/10/com.example.app/shared_prefs/'
      'com.example.app_preferences.xml',
    );
    expect(folders.parts, [
      '/data/user/10/com.example.app/cache',
      '/data/user/10/com.example.app/files',
    ]);
    expect(
      folders.moved,
      '/data/user/10/com.example.app/no_backup/v2_parts',
      reason: 'no backup and no "Clear cache" gets at it',
    );
    expect(folders.downloads, ['/storage/emulated/0/Download']);
    expect(folders.documents, isNull);
    expect(folders.operatingSystem, 'android');
    expect(asked, isEmpty);
  });

  test(
    'iOS: the Documents folder, and no parts, which the system keeps',
    () async {
      answer({'getApplicationDocumentsDirectory': '/app/Documents'});
      final folders = await foldersOn(
        'ios',
        '/app/Library/Application Support',
      );
      expect(folders.documents, '/app/Documents');
      expect(folders.downloads, ['/app/Documents']);
      expect(folders.parts, isEmpty);
      expect(folders.preferences, isNull);
    },
  );

  test('iOS: a folder of the app\'s own that v2 was set to has moved with the '
      'update, and any other is looked for where it was', () async {
    const today = '/var/mobile/Containers/Data/Application/B2/Documents';
    answer({'getApplicationDocumentsDirectory': today});
    for (final (chosen, downloads) in [
      (
        '/private/var/mobile/Containers/Data/Application/A1/Documents/Films',
        ['$today/Films', today],
      ),
      ('/private/var/mobile/Containers/Data/Application/A1/Documents', [today]),
      ('/storage/emulated/0/Films', ['/storage/emulated/0/Films', today]),
    ]) {
      await prefs.set(PrefKeys.downloadDirectory, chosen);
      final folders = await foldersOn(
        'ios',
        '/var/mobile/Containers/Data/Application/B2/Library/'
            'Application Support',
      );
      expect(folders.downloads, downloads, reason: chosen);
    }
  });

  test('a desktop: the Downloads folder, or the Documents folder where the '
      'system has none', () async {
    for (final system in ['macos', 'windows', 'linux']) {
      answer({
        'getTemporaryDirectory': '/tmp',
        'getDownloadsDirectory': '/home/me/Downloads',
        'getApplicationDocumentsDirectory': '/home/me/Documents',
      });
      final folders = await foldersOn(system, '/home/me/.app');
      expect(folders.downloads, ['/home/me/Downloads'], reason: system);
      expect(folders.parts, ['/tmp']);
      expect(folders.moved, isNull);
      expect((folders.documents, folders.preferences), (null, null));
      expect(folders.operatingSystem, system);

      answer({
        'getDownloadsDirectory': null,
        'getApplicationDocumentsDirectory': '/home/me/Documents',
      });
      expect((await foldersOn(system, '/home/me/.app')).downloads, [
        '/home/me/Documents',
      ]);
    }
  }, testOn: 'mac-os'); // the channel names Downloads there alone

  test('the folder a person chose comes first, without the spaces around '
      'it', () async {
    await prefs.set(PrefKeys.downloadDirectory, ' /storage/ABCD-1234/Films ');
    final folders = await foldersOn('android', '/data/user/0/a.b/files');
    expect(folders.downloads, [
      '/storage/ABCD-1234/Films',
      '/storage/emulated/0/Download',
    ]);
    await prefs.set(PrefKeys.downloadDirectory, '  ');
    expect((await foldersOn('android', '/data/user/0/a.b/files')).downloads, [
      '/storage/emulated/0/Download',
    ]);
  });

  test('without the settings the usual folder is left', () async {
    await prefs.set(PrefKeys.downloadDirectory, '/storage/ABCD-1234/Films');
    final folders = await v2DownloadFolders(
      support: Directory('/data/user/0/a.b/files'),
      prefs: null,
      operatingSystem: 'android',
    );
    expect(folders.downloads, ['/storage/emulated/0/Download']);
  });

  test('a folder that the system does not name costs no other', () async {
    answer({'getTemporaryDirectory': '/tmp'});
    await prefs.set(PrefKeys.downloadDirectory, '/films');
    final folders = await foldersOn('linux', '/home/me/.app');
    expect(folders.parts, ['/tmp']);
    expect(folders.downloads, ['/films']);
    final onIOS = await foldersOn('ios', '/app/Library');
    expect(onIOS.documents, isNull);
    expect(onIOS.downloads, ['/films']);
  });
}

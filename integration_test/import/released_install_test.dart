/// The takeover from version 2 on a running system (plan 7A; plan 7E, task
/// 7E-1): the real app started over the files a released version wrote with
/// its own code (`packages/sky_data/test/import/released/`, whose README says
/// how they came to be), in the folder and the preferences where that version
/// kept them.
///
/// `released_test.dart` beside those files reads every field of them, with
/// stand-ins for the preferences and the secure store. This suite asks what
/// that one can't: that the app finds them where version 2 kept them on this
/// system, that its screen of the import comes to an end by itself, that the
/// token goes into the system's own secure store, and that version 2's files
/// stay as they are to the byte while the whole app runs.
///
/// **Before anything** it fails at once, writing nothing, unless the build is a
/// test's or the preview (`expectTestApp`), and unless the app's data folder is
/// empty: it needs a fresh install.
///
/// It prints one line, pass or fail, with null for what it didn't reach:
///
/// ```
/// RELEASED-INSTALL {"release":…,"titles":…,"episodes":…,"bookmarks":…,"downloads":…,"extensions":…,"token":…,"missing":…,"files_same":…,"ms":…}
/// ```
///
/// **Running it,** each time on a fresh install:
/// - Windows and Ubuntu: the VM rounds' step `takeover`
///   (`tool/qoe/vm/vm_steps.py`).
/// - A Mac: under a bundle id of the test's own, with
///   `--dart-define=RELEASED_FILES=<this tree>/packages/sky_data/test/import/released`.
///
/// Android has a better one: released version 2.9.0 itself, installed and
/// updated (plan 7E, task 7E-1).
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show ErrorWidget;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys, kDatabaseFileName;
import 'package:skystream/app/bootstrap/bootstrap.dart' show bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        bookmarkStoreProvider,
        dataReadyProvider,
        downloadRecordStoreProvider,
        extensionDataStoreProvider,
        extensionPluginStoreProvider,
        historyStoreProvider,
        preferencesProvider,
        secureStoreProvider,
        v2ImporterProvider;

import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/plain_app.dart' show expectTestApp;

/// The folder with a folder for each release, on the device's own disk.
const _files = String.fromEnvironment('RELEASED_FILES');

/// The release whose files are used.
const _release = String.fromEnvironment(
  'RELEASED_FROM',
  defaultValue: 'v2.9.0',
);

const _site = 'https://sample.example.test';
const _token = 'trakt_access_token';

/// What every one of the releases wrote.
const _titles = ['anime', 'film', 'series'];
const _episodes = 3;
const _bookmarks = 5;
const _downloads = {'task-episode', 'task-film'};
const _extension = 'com.example.alpha';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'the app takes over what a released version 2 left on this system, and '
    'leaves its files as they are',
    (tester) async {
      final line = <String, Object?>{
        'release': _release,
        for (final name in [
          'titles',
          'episodes',
          'bookmarks',
          'downloads',
          'extensions',
          'token',
          'missing',
          'files_same',
          'ms',
        ])
          name: null,
      };
      // bootstrap() replaces both, and the binding checks them before any
      // tear-down.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      Future<void> Function()? forgetToken;
      keepAwake();
      try {
        await expectTestApp();
        final from = Directory(p.join(_files, _release));
        if (_files.isEmpty || !from.existsSync()) {
          fail('RELEASED_FILES names no folder with $_release in it');
        }
        final support = await getApplicationSupportDirectory();
        for (final name in [kDatabaseFileName, 'settings_box.hive']) {
          if (File(p.join(support.path, name)).existsSync()) {
            fail('the app has data already ($name): run it on a fresh install');
          }
        }

        await _putInPlace(from, support);
        final before = _bytes(support);
        expect(before.length, greaterThan(7), reason: 'the files are there');

        final watch = Stopwatch()..start();
        unawaited(bootstrap());
        await pumpUntil(
          tester,
          () => find.byType(AppShell).evaluate().isNotEmpty,
          reason: 'the shell',
          timeout: const Duration(seconds: 120),
        );
        line['ms'] = watch.elapsedMilliseconds;
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        await container
            .read(dataReadyProvider.future)
            .timeout(
              const Duration(seconds: 60),
              onTimeout: () => fail('the data layer was not ready in 60 s'),
            );

        // The token, first: it is taken out again whatever comes after. As the
        // app reads it: a Mac refuses its keychain to a build without a team's
        // signature, and the app has a plain copy then, as version 2 had.
        final secure = container.read(secureStoreProvider);
        forgetToken = () => secure.delete(_token);
        final token = await secure.read(_token);
        final box = latin1.decode(
          File(p.join(support.path, 'settings_box.hive')).readAsBytesSync(),
        );
        // By name alone: a failure here prints no value.
        final hasToken = box.contains(_token);
        line['token'] = hasToken
            ? token != null && token.isNotEmpty && box.contains(token)
            : token == null;
        expect(line['token'], isTrue, reason: 'the token in the secure store');

        final missing = await container.read(v2ImporterProvider).missing();
        line['missing'] = [for (final step in missing.steps) step.name];
        expect(missing.isEmpty, isTrue, reason: 'nothing is left behind');

        final history = container.read(historyStoreProvider);
        final titles = {for (final t in await history.recent()) t.titleUrl};
        final episodes = await history.episodesOf('$_site/series/1');
        line['titles'] = titles.length;
        line['episodes'] = episodes.length;
        expect(titles, hasLength(_titles.length + 1));
        expect(titles, containsAll([for (final t in _titles) '$_site/$t/1']));
        expect(episodes, hasLength(_episodes));

        final bookmarks = await container.read(bookmarkStoreProvider).all();
        line['bookmarks'] = bookmarks.length;
        expect(bookmarks, hasLength(_bookmarks));

        final downloads = {
          for (final d
              in await container.read(downloadRecordStoreProvider).all())
            d.taskId,
        };
        line['downloads'] = downloads.length;
        expect(downloads, _downloads);

        final extensions = {
          for (final e
              in await container
                  .read(extensionPluginStoreProvider)
                  .list(ExtensionSystem.skystream))
            e.id.id: (e.enabled, e.customBaseUrl),
        };
        line['extensions'] = extensions.length;
        expect(extensions, {_extension: (true, 'https://mirror.example.test')});
        expect(
          await container
              .read(extensionDataStoreProvider)
              .get('$_extension:region'),
          'north',
        );

        final prefs = container.read(preferencesProvider);
        expect(prefs.peek(PrefKeys.activeProviderId), contains(_extension));
        expect(prefs.peekRaw('language'), 'kn');

        // The app has been up for a while now, with its extensions read.
        await _wait(tester, const Duration(seconds: 10));
        final after = _bytes(support);
        final changed = [
          for (final MapEntry(:key, :value) in before.entries)
            if (after[key] != value) key,
        ];
        line['files_same'] = changed.isEmpty;
        expect(changed, isEmpty, reason: "version 2's files are untouched");
      } finally {
        print('RELEASED-INSTALL ${jsonEncode(line)}');
        // What it says of itself never hides why the test failed.
        await forgetToken?.call().catchError(
          (Object error) =>
              print('RELEASED-INSTALL token left: ${error.runtimeType}'),
        );
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// [from]'s files where version 2 kept them: its boxes and extensions in
/// [support], and its preferences where the system keeps those. Windows and
/// Linux have them in a file, which is written as version 2 wrote it, before
/// anything has read it.
Future<void> _putInPlace(Directory from, Directory support) async {
  final kept = Directory(p.join(from.path, 'support'));
  for (final file in kept.listSync(recursive: true).whereType<File>()) {
    final to = p.join(support.path, p.relative(file.path, from: kept.path));
    Directory(p.dirname(to)).createSync(recursive: true);
    file.copySync(to);
  }
  final values = (jsonDecode(
    File(p.join(from.path, 'prefs.json')).readAsStringSync(),
  ) as Map).cast<String, Object?>();
  if (Platform.isWindows || Platform.isLinux) {
    File(p.join(support.path, 'shared_preferences.json')).writeAsStringSync(
      jsonEncode({
        for (final MapEntry(:key, :value) in values.entries)
          'flutter.$key': value,
      }),
    );
    return;
  }
  final prefs = await SharedPreferences.getInstance();
  for (final MapEntry(:key, :value) in values.entries) {
    switch (value) {
      case final bool value:
        await prefs.setBool(key, value);
      case final String value:
        await prefs.setString(key, value);
      case final List<Object?> value:
        await prefs.setStringList(key, value.cast());
      default:
        fail('$key has a type that version 2 never wrote');
    }
  }
}

/// Each file below [dir] with its bytes.
Map<String, String> _bytes(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    p.relative(file.path, from: dir.path): base64.encode(
      file.readAsBytesSync(),
    ),
};

Future<void> _wait(WidgetTester tester, Duration time) async {
  final watch = Stopwatch()..start();
  while (watch.elapsed < time) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

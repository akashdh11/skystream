/// Factory Reset where the app deletes its own data (iPhone, iPad, macOS, Linux,
/// Windows), tried on an install of v2's and cut off at each of its steps: plan
/// 6F, §8, the condition of 6F-9. An app of its own, built with `--target` under
/// an id of its own, and started once for each step by `reset_trial.dart`:
///
/// - `TRIAL=plant`: writes v2's install with v2's own code (`writeV2Install`), a
///   file for everything the app stores beside it, and a stand-in under each name
///   of the secure store. Then the app starts and imports it;
/// - `TRIAL=reset`: starts, and resets as Settings does. With `CUT` the process is
///   killed at that step;
/// - `TRIAL=data`: starts, and does Reset Data as Settings does; the app that
///   starts afterwards says what isn't as `data_fates.dart` has it;
/// - `TRIAL=look`: starts as a person would, says what is there, and leaves a
///   search behind, which the next look must find.
///
/// It prints `TRIAL {…}`. Nothing in it is anybody's.
// The printed lines are what the script reads.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show Uint8List, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sky_data/sky_data.dart'
    show FlutterSecureStore, SecureKeys, SecureStore, V2BoxReader;
import 'package:sky_downloads/sky_downloads.dart'
    show EngineFolder, RealDisk, partPath;
import 'package:skystream/app/app.dart' show SkyStreamApp;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/storage/app_reset.dart' show appResetProvider;
import 'package:skystream/app/storage/data_fates.dart'
    show
        AppFolder,
        Fate,
        kResetNoteFile,
        secretFates,
        settingsAfterReset,
        storedFiles;
import 'package:skystream/app/storage/factory_reset.dart'
    show FactoryResetParts, factoryResetProvider;
import 'package:skystream/app/storage/own_files.dart' show OwnFiles;
import 'package:skystream/app/storage/reset_note.dart'
    show ResetNote, ResetNoteFile;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show skyImageCacheManagerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        dataReadyProvider,
        preferencesProvider,
        secretCopiesProvider;
import 'package:skystream/common/downloads/download_folder.dart'
    show filmFolders;
import 'package:skystream/common/downloads/engine_home.dart'
    show appNameIn, engineFolderIn;
import 'package:skystream/common/downloads/erase_unfinished.dart'
    show eraseUnfinishedDownloads;
import 'package:skystream/common/downloads/saved_files.dart'
    show downloadFoldersOn;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/app_temp_directory.dart'
    show appTempDirectory;

import '../support/v2_install.dart' show writeV2Install;

/// The app this may run as: never one that somebody uses.
const _id = 'dev.akash.skystream.resettrial';

const _defined = String.fromEnvironment('TRIAL');
final _trial = _told['TRIAL'] ?? _defined;
final _cut = _told['CUT'] ?? '';

/// Where a simulator's app says it: what it prints goes to the system's log.
final _said = _told['SAY'];

/// What `reset_trial.dart` tells the app. Dart's own `Platform.environment` is
/// empty on iPhone and iPad, so there the system is asked itself.
final Map<String, String> _told = Platform.isIOS
    ? _environment()
    : Platform.environment;

Map<String, String> _environment() {
  final all = ffi.DynamicLibrary.process()
      .lookupFunction<
        ffi.Pointer<ffi.Pointer<ffi.Pointer<ffi.Uint8>>> Function(),
        ffi.Pointer<ffi.Pointer<ffi.Pointer<ffi.Uint8>>> Function()
      >('_NSGetEnviron')()
      .value;
  final told = <String, String>{};
  for (var i = 0; all[i] != ffi.nullptr; i++) {
    final text = all[i];
    var length = 0;
    while (text[length] != 0) {
      length++;
    }
    final line = utf8.decode(text.asTypedList(length), allowMalformed: true);
    final at = line.indexOf('=');
    if (at > 0) told[line.substring(0, at)] = line.substring(at + 1);
  }
  return told;
}

void _say(String what, Object? value) {
  final line = 'TRIAL ${jsonEncode({'what': what, 'value': value})}';
  if (_said case final path?) {
    File(path).writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
  } else {
    print(line);
  }
}

/// The end that nobody announces. An app that is still there after it was not cut
/// off, and says so.
Never _die(String at) {
  _say('cut', at);
  _kill();
  sleep(const Duration(seconds: 5));
  _say('survived', at);
  exit(9);
}

/// Ends this process at once. On iOS `Process.killPid` does nothing.
void _kill() {
  if (Platform.isWindows) {
    Process.killPid(pid, ProcessSignal.sigkill);
    return;
  }
  ffi.DynamicLibrary.process().lookupFunction<
    ffi.Int32 Function(ffi.Int32, ffi.Int32),
    int Function(int, int)
  >('kill')(pid, ProcessSignal.sigkill.signalNumber);
}

/// Kills the app, from a thread of its own, once [folder] holds no more than
/// half of what is in it now. It is filled up first: an iPhone's few files are
/// gone before anybody has looked twice. Half of these come before ours by name
/// and half after, since Windows deletes them in that order: there the thread
/// waits for the last of the first half, as a look at the whole folder takes too
/// long on a loaded computer. Completes when the thread has looked once.
Future<void> _killAtHalf(String folder) async {
  for (var i = 0; i < 3000; i++) {
    File(p.join(folder, '${i.isEven ? '0-' : ''}trial-fill-$i')).createSync();
  }
  final looks = ReceivePort();
  await Isolate.spawn(_watch, (folder, looks.sendPort));
  await looks.first;
}

void _watch((String, SendPort) what) {
  final (folder, looks) = what;
  final most = Directory(folder).listSync().length ~/ 2;
  if (Platform.isWindows) {
    final last = File(p.join(folder, '0-trial-fill-998'));
    if (!last.existsSync()) throw StateError('nothing to wait for');
    looks.send(null);
    while (last.existsSync()) {}
    _kill();
    return;
  }
  looks.send(null);
  while (Directory(folder).listSync().length > most) {
    sleep(const Duration(microseconds: 200));
  }
  _kill();
}

/// The platform's store, which ends the app before the [at]th deletion, or as it
/// is asked whether it is open.
final class _CutStore implements SecureStore {
  _CutStore(this.at);

  final int? at;
  int _deleted = 0;
  final _store = FlutterSecureStore();

  @override
  Future<String?> read(String key) {
    if (_cut == 'store') _die('store');
    return _store.read(key);
  }

  @override
  Future<void> write(String key, String value) => _store.write(key, value);

  @override
  Future<void> delete(String key) {
    if (_deleted++ == at) _die('before deletion $at');
    return _store.delete(key);
  }
}

late Directory _support, _cache, _temp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _support = await getApplicationSupportDirectory();
  _cache = await getApplicationCacheDirectory();
  _temp = await getTemporaryDirectory();
  final isApple = Platform.isMacOS || Platform.isIOS;
  final id = isApple
      ? (await PackageInfo.fromPlatform()).packageName
      // Windows' folder is called after the product, inside the company's.
      : p.basename(Platform.isWindows ? _support.parent.path : _support.path);
  if (id != _id) {
    _say('refused', 'this is $id, and not the trial\'s app');
    exit(3);
  }
  _say('folders', [_support.path, _cache.path, _temp.path]);
  if (_trial == 'plant') await _plant();
  if (_trial == 'look') {
    _say('before', await _files());
    // Before this start can sweep up what it knows nothing of.
    _say('films', await _films());
    if (_cut == 'start-half') await _killAtHalf(_support.path);
  }

  final scope = Completer<ProviderContainer>();
  // Reset Data takes the app's root down and mounts another.
  late ProviderContainer now;
  var asked = 0;
  await bootstrap(
    BootstrapDeps(
      app: () => Builder(
        builder: (context) {
          now = ProviderScope.containerOf(context, listen: false);
          if (!scope.isCompleted) scope.complete(now);
          return const SkyStreamApp();
        },
      ),
      // The first call after the note has gone, with the sign-ins still owed.
      hasV2Data: (support) => _cut == 'start-owed'
          ? _die('the note is gone')
          : V2BoxReader(support).hasV2Data(),
      factoryReset: FactoryResetParts(
        eraseDownloads: ({required support, required prefs}) => _cut == 'asked'
            ? _die('asked')
            : eraseUnfinishedDownloads(support: support, prefs: prefs),
        store: () => _CutStore(switch (_cut) {
          'note' => 0,
          'sign-ins' => SecureKeys.all.length ~/ 2,
          _ => null,
        }),
        stopTorrents: () async {
          if (_cut == 'root-down') _die('root down');
        },
        files: (support, platform) async {
          final files = await OwnFiles.ofThisDevice(support, platform);
          // First only to find out whose they are.
          if (asked++ == 0) return files;
          if (_cut == 'settings') _die('before the settings');
          if (_cut == 'files-half') await _killAtHalf(files.support);
          return files;
        },
      ),
      exitProcess: (code) {
        if (_cut == 'end') _die('end');
        _say('exit', code);
        exit(code);
      },
    ),
  );
  final container = await scope.future.timeout(
    const Duration(seconds: 60),
    onTimeout: () {
      // The page that says why stands there instead.
      _say('did not start', true);
      exit(6);
    },
  );
  await container
      .read(dataReadyProvider.future)
      .timeout(const Duration(seconds: 90));
  // A picture as the app keeps one, with its record.
  final picture = _trial == 'plant'
      ? (await container
                .read(skyImageCacheManagerProvider)
                .putFile('https://pictures.example/trial', Uint8List(100)))
            .path
      : null;
  // The import, and what a start does behind the first frame.
  await Future<void>.delayed(const Duration(seconds: 6));

  switch (_trial) {
    case 'plant':
      _say('picture', p.basename(picture!));
      await _sayAll(container);
      exit(0);
    case 'data':
      final files = await _files();
      final names = [...container.read(preferencesProvider).names];
      await container.read(appResetProvider).clearData(const Locale('en'));
      while (identical(now, container)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await now
          .read(dataReadyProvider.future)
          .timeout(const Duration(seconds: 60));
      await Future<void>.delayed(const Duration(seconds: 6));
      _say('said', [
        for (final line in talker.history)
          if ('${line.message}'.startsWith('Reset')) line.message,
      ]);
      _say(
        'not as written',
        _against(files, await _files())..addAll(
          _settingsBack(names, now.read(preferencesProvider).names.toSet()),
        ),
      );
      _say(
        'sign-ins that go',
        secretFates.values.where((fate) => fate == Fate.cleared).length,
      );
      await _sayAll(now);
      exit(0);
    case 'reset':
      await _plantFilms();
      await _plantKeptCopy();
      final reset = container.read(factoryResetProvider);
      final obstacle = await reset.prepare(const {});
      _say('prepared', obstacle?.name);
      if (obstacle != null) exit(4);
      _say('in the way', (await reset.finish(const Locale('en'))).name);
      exit(5);
    case 'look':
      if (_cut == 'start-done') {
        // The moment before a start takes its note away is too short to be met
        // from outside, so the note is put back as it was then.
        // What was searched for before it must stay: it says that all is over.
        await _search(container);
        await ResetNoteFile(_support).write(const ResetNote.done());
        _die('the note says done');
      }
      await _untilNothingIsOwed(container);
      await _sayAll(container);
      await _search(container);
      exit(0);
    default:
      _say('refused', 'TRIAL is "$_trial"');
      exit(2);
  }
}

/// Waits for the sign-ins that a reset still owed: the first idle moment sees to
/// them, and a loaded computer comes to that late. A round after 30 s, as in
/// every other launch, would be too late here.
Future<void> _untilNothingIsOwed(ProviderContainer container) async {
  final copies = container.read(secretCopiesProvider);
  if (!copies.owesDeletion) return;
  final since = Stopwatch()..start();
  while (copies.owesDeletion && since.elapsed < const Duration(seconds: 20)) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  _say(
    copies.owesDeletion ? 'still owed after ms' : 'owed for ms',
    since.elapsedMilliseconds,
  );
}

/// Leaves a search behind.
Future<void> _search(ProviderContainer container) async {
  await container
      .read(appDatabaseProvider)
      .customStatement(
        "INSERT OR REPLACE INTO search_history (folded, query, used_at_ms) "
        "VALUES ('after the reset', 'after the reset', "
        '${DateTime.now().millisecondsSinceEpoch})',
      );
  await Future<void>.delayed(const Duration(seconds: 1));
}

/// v2's install, and something in every place the app keeps something in.
Future<void> _plant() async {
  final v2 = await writeV2Install();
  _say('v2', {'titles': v2.titles.length, 'bookmarks': v2.bookmarks.length});
  var planted = 0;
  Future<void> put(String path) async {
    final file = File(path);
    if (await file.exists()) return;
    await file.create(recursive: true);
    await file.writeAsString('planted');
    planted++;
  }

  // The app's own, and v2's, are there as they are, or come below.
  const real = [
    'skystream',
    'shared_preferences',
    '*.hive',
    '*.lock',
    'instance',
    'focus',
    kResetNoteFile,
    'temp',
    'libCachedImageData',
    // A real one comes with the films ([_plantFilms]): the reset reads it.
    'download_engine',
    // Android's player alone has it, and empties it itself.
    'sky_player_media',
  ];
  final ours = await appTempDirectory();
  for (final (:folder, :name, fate: _) in storedFiles) {
    if (real.any(name.startsWith)) continue;
    final root = switch (folder) {
      AppFolder.support => _support,
      AppFolder.cache => _cache,
      AppFolder.temp => ours,
      AppFolder.noBackup || AppFolder.databases => null,
    };
    if (root == null) continue;
    // On a computer TorrServer keeps none there.
    if (name == 'torrent_tmp' && root.path != _temp.path) continue;
    // As its owner calls it, who clears nothing that is called otherwise.
    final path = p.join(
      root.path,
      name.replaceAll('hive*', 'hivec').replaceAll('*', 'x'),
    );
    await put(switch (name) {
      'extensions/cache/js' => p.join(path, '${'0' * 64}.qbc'),
      'subtitles-*' => p.join(path, 'planted'),
      _ when p.extension(name).isNotEmpty || name.contains('*') => path,
      _ => p.join(path, 'folder', 'planted'),
    });
  }
  // Another app's picture, in the temporary folder that a computer's apps share.
  await put(p.join(_temp.path, 'libCachedImageData', 'trial-theirs.file'));
  _say('planted', planted);
  final store = FlutterSecureStore();
  var kept = 0;
  for (final name in SecureKeys.all) {
    try {
      await store.write(name, 'stand-in');
      kept++;
    } on Object catch (error) {
      _say('store', '${error.runtimeType}');
      break;
    }
  }
  _say('sign-ins', kept);
}

/// The folder that films go to on this device, outside the app's own. Null on a
/// Mac, where the system asks a person before an app may look into it, and in a
/// virtual machine whose Downloads folder is its host's: that is a person's own.
Future<String?> _filmFolder() async {
  if (Platform.isMacOS) return null;
  final folder = (await filmFolders(
    await downloadFoldersOn(Platform.operatingSystem),
    isAndroid: false,
  )).keys.first;
  // A share on Windows, Parallels' own mount on Linux.
  return folder.startsWith(r'\\') || folder.contains('/psf/') ? null : folder;
}

/// The part of an unfinished film, where the app's engine has them, and a
/// finished film beside it. The first has to go with a reset, and the second has
/// to stay.
Future<void> _plantFilms() async {
  final folder = await _filmFolder();
  if (folder == null) return _say('film folder', false);
  final engine = EngineFolder(const RealDisk(), engineFolderIn(_support));
  await Directory(engine.path).create(recursive: true);
  final part = partPath((
    folder: folder,
    installation: await engine.installation(appNameIn(_support)),
    id: 'trial-1',
  ));
  final film = p.join(folder, '$_id film', 'film.mp4');
  for (final path in [part, film]) {
    await File(path).create(recursive: true);
  }
  _say('film folder', p.dirname(film));
  _say('films planted', await _films());
}

/// On Windows, the copy of the secure store's file that lies beside it while a
/// change runs: a real one, as the app leaves it that is ended in one. It holds
/// every sign-in, so it has to go with a reset, and no start may put it back.
Future<void> _plantKeptCopy() async {
  if (!Platform.isWindows) return;
  final file = File(p.join(_support.path, 'flutter_secure_storage.dat'));
  if (!await file.exists()) return;
  await file.copy('${file.path}.kept');
  _say('kept copy', p.basename('${file.path}.kept'));
}

/// What there is of the trial's films.
Future<List<String>> _films() async {
  final folder = await _filmFolder();
  if (folder == null || !await Directory(folder).exists()) return const [];
  return [
    await for (final entry in Directory(folder).list(recursive: true))
      if (p.relative(entry.path, from: folder) case final path
          when entry is File && path.contains('trial'))
        path,
  ];
}

/// What the system and Flutter's engine keep in an iPhone's cache folder: the
/// shaders, and the names of functions that may run in the background.
final _notOurs = RegExp(
  r'^([^/]+/)?com\.apple\.metal(/|$)|^flutter_callback_cache\.json$',
);

/// Which of the files [before] Reset Data aren't [after] it as [storedFiles]
/// says. The log is written anew at once, and the record of how the last run
/// ended may come after it, so those may be there with nothing old in them. So
/// may the pictures' records: `reset_trial.dart` looks for the picture itself.
List<String> _against(List<String> before, List<String> after) {
  final folders = {
    'S': {AppFolder.support},
    // On a phone and on a Mac they are one.
    'C': {AppFolder.cache, if (_temp.path == _cache.path) AppFolder.temp},
  };
  final wrong = <String>[];
  for (final file in before) {
    final folder = folders[file[0]];
    if (folder == null) continue;
    final path = file.substring(2).replaceAll(r'\', '/');
    if (path.startsWith('libCachedImageData')) continue;
    if (file.startsWith('C') && _notOurs.hasMatch(path)) continue;
    final fate = storedFiles
        .where((stored) => folder.contains(stored.folder))
        .where(
          (stored) => RegExp(
            '^${stored.name.split('*').map(RegExp.escape).join('.*')}(/.*)?\$',
          ).hasMatch(path),
        )
        .firstOrNull
        ?.fate;
    final there = after.contains(file);
    switch (fate) {
      case null:
        wrong.add('no fate: $file');
      case Fate.kept || Fate.always when !there:
        wrong.add('gone: $file');
      case Fate.cleared || Fate.cache when there && !_isAnew(path):
        wrong.add('still there: $file');
      default:
    }
  }
  return wrong;
}

/// Whether the file at [path] in the support folder is one that is written anew
/// after Reset Data, with nothing in it of what was planted.
bool _isAnew(String path) =>
    const {'diagnostics/app.log', 'diagnostics/crashes.jsonl'}.contains(path) &&
    !File(p.join(_support.path, path)).readAsStringSync().contains('planted');

/// Which of the settings that go are there again.
List<String> _settingsBack(List<String> before, Set<String> after) => [
  for (final MapEntry(key: name, :value) in settingsAfterReset(
    before,
    platform: defaultTargetPlatform,
  ).entries)
    if (value == null && after.contains(name)) 'the setting $name is back',
];

/// Everything in the app's folders, by its path in them.
Future<List<String>> _files() async {
  final all = <String>[];
  for (final (name, root) in [
    ('S', _support),
    if (_cache.path != _support.path) ('C', _cache),
  ]) {
    if (!await root.exists()) continue;
    await for (final entry in root.list(recursive: true, followLinks: false)) {
      if (entry is Directory) continue;
      all.add('$name/${p.relative(entry.path, from: root.path)}');
    }
  }
  final shared = Directory(p.join(_temp.path, 'libCachedImageData'));
  if (await shared.exists()) {
    await for (final entry in shared.list()) {
      all.add('T/${p.basename(entry.path)}');
    }
  }
  return all..sort();
}

/// What the app has now: rows, settings, sign-ins, files.
Future<void> _sayAll(ProviderContainer container) async {
  final db = container.read(appDatabaseProvider);
  final rows = <String, int>{};
  for (final table in db.allTables) {
    final name = table.actualTableName;
    // Every start notes who shares v2's settings of Nuvio, a fresh one too.
    final but = name == db.extensionData.actualTableName
        ? " WHERE NOT (key = '/shared/' AND owner = '/shared/')"
        : '';
    final found = await db
        .customSelect('SELECT count(*) AS n FROM "$name"$but')
        .getSingle();
    if (found.read<int>('n') case final n when n > 0) rows[name] = n;
  }
  _say('rows', rows);
  _say('settings', [...container.read(preferencesProvider).names]..sort());
  final store = FlutterSecureStore();
  final held = <String>[];
  for (final name in SecureKeys.all) {
    try {
      if (await store.read(name) != null) held.add(name);
    } on Object catch (error) {
      _say('store', '${error.runtimeType}');
      break;
    }
  }
  _say('sign-ins there', held.length);
  _say('after', await _files());
}

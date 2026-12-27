// Plan 5C, R3: what the app leaves for an engine that runs without it, on the
// real disk. The engine itself is played as one that never comes, except where
// it is about the two of them.
import 'dart:async';
import 'dart:io';
import 'dart:isolate' show SendPort;
import 'dart:typed_data' show ByteData;
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/downloads/android_downloads.dart';
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/headless/android_door.dart'
    show HeadlessDoor;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show internetWitnesses;
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../app/support/test_preferences.dart';
import 'support/own_stage.dart';
import 'support/played_kotlin.dart';
import 'support/saved_device.dart';

/// Behind it nobody ever comes.
class _NoEngine implements HeadlessDoor {
  int asked = 0;

  @override
  bool get isThere => false;

  @override
  void Function() onPauseAll(Future<void> Function() pauseAll) => () {};

  @override
  Stream<SendPort?> get engines => const Stream.empty();

  @override
  Future<SendPort> open() {
    asked++;
    return Completer<SendPort>().future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late OwnStage stage;
  late _NoEngine door;
  setUp(() async {
    stage = await OwnStage.open();
    door = _NoEngine();
  });
  tearDown(() => stage.close());

  EngineFolder folder() =>
      EngineFolder(const RealDisk(), engineFolderIn(stage.support));

  /// The brief that lies there, or null.
  Future<AppBrief?> brief() async => switch (await folder().brief()) {
    FileFound(:final value) => value,
    _ => null,
  };

  Future<void> until(Future<bool> Function() isSo) async {
    final over = DateTime.now().add(const Duration(seconds: 20));
    while (!await isSo()) {
      if (DateTime.now().isAfter(over)) fail('It never came.');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// An executor that has been attached, as far as it can be.
  Future<DownloadExecutor> attached(AndroidDownloads downloads) async {
    await downloads.installation();
    final executor = downloads.make();
    addTearDown(executor.close);
    executor.attach().ignore();
    await until(() async => door.asked > 0);
    return executor;
  }

  test('it is there before an engine is asked for, with all that one has to '
      'know', () async {
    var language = const Locale('hi');
    final downloads = stage.android(door, language: () => language);
    await attached(downloads);
    final left = (await brief())!;
    expect(left.settings, caseSettings(filmsAtOnce: 3));
    expect([for (final it in left.witnesses) '$it'], internetWitnesses);
    expect(left.language, 'hi');
    expect(left.noMemory, startsWith('इस डिवाइस'));
    final words = lookupAppLocalizations(language);
    // The engine's own word for it: it takes this one's place a moment later.
    expect(
      (left.waiting, left.paused),
      (words.libraryWaits, words.statusPaused),
    );

    language = const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    stage.changes.add(null);
    await until(() async => (await brief())?.language == 'zh-Hant');
  });

  test('a changed setting is written down, the newest last', () async {
    await attached(stage.android(door));
    for (final (films, times) in [(1, 1), (5, 2), (2, 10)]) {
      stage.filmsAtOnce = 9;
      for (var i = 0; i < times; i++) {
        stage.changes.add(null);
        await pumpEventQueue(times: 2);
      }
      stage
        ..filmsAtOnce = films
        ..changes.add(null);
      await until(() async => (await brief())?.settings.filmsAtOnce == films);
    }
  });

  test('a setting that changed while no engine and no executor was there is '
      'written before the next film is handed over', () async {
    final downloads = stage.android(door);
    await downloads.installation();
    final executor = downloads.make();
    addTearDown(executor.close);
    stage.filmsAtOnce = 7;
    executor.add(CaseFilm(stage, 1).order).ignore();
    await until(() async => door.asked > 0);
    expect((await brief())!.settings.filmsAtOnce, 7);
  });

  test('a device that has never downloaded anything stays one: a setting '
      'leaves no folder', () async {
    final downloads = stage.android(door);
    downloads.make();
    stage.changes.add(null);
    await pumpEventQueue();
    downloads.dispose();
    // This ends when nothing is written any more.
    await stage.atWork.othersAreGone;
    expect(await brief(), isNull);
    expect(await stage.android(door).hasFolder(), isFalse);
  });

  test('when it can not be written, the film is not handed over, and says '
      'why', () async {
    final downloads = stage.android(door);
    final executor = await attached(downloads);
    final asked = door.asked;
    stage.filmsAtOnce = 8;
    // Something else has the place that it is written to first.
    Directory(p.join(folder().path, 'app.json.new', 'x'))
        .createSync(recursive: true);
    await expectLater(
      executor.add(CaseFilm(stage, 1).order),
      throwsA(isA<DiskException>()),
    );
    expect(door.asked, asked);
    // The one from before still counts.
    expect((await brief())!.settings.filmsAtOnce, 3);
    Directory(p.join(folder().path, 'app.json.new'))
        .deleteSync(recursive: true);
    executor.add(CaseFilm(stage, 1).order).ignore();
    await until(() async => (await brief())?.settings.filmsAtOnce == 8);
  });

  test('without anything left for an engine none is asked for, and it says '
      'why', () async {
    final downloads = stage.android(door);
    await downloads.installation();
    Directory(p.join(folder().path, 'app.json.new', 'x'))
        .createSync(recursive: true);
    final executor = downloads.make();
    addTearDown(executor.close);
    await expectLater(executor.attach(), throwsA(isA<DiskException>()));
    expect(door.asked, 0);
    Directory(p.join(folder().path, 'app.json.new'))
        .deleteSync(recursive: true);
    executor.attach().ignore();
    await until(() async => door.asked > 0);
  });

  test('how many films need a link is written when it is another, the first '
      'time in any case', () async {
    await attached(stage.android(door));
    final downloads = stage.android(door);
    await downloads.leaveCount(10);
    expect((await brief())!.withoutLink, 10);
    // The app has begun anew, and the count is from before.
    final next = stage.android(door);
    await next.leaveCount(0);
    expect((await brief())!.withoutLink, 0);
    await folder().disk.delete(p.join(folder().path, 'app.json'));
    await next.leaveCount(0);
    expect(await brief(), isNull);
    await next.leaveCount(1);
    expect((await brief())!.withoutLink, 1);
  });

  test('an order is left beside the recipe without an engine, and taken '
      'back', () async {
    final downloads = stage.android(door);
    final film = CaseFilm(stage, 1);
    // Nothing was handed over, so there is nothing to say.
    await downloads.leaveOrder(film.id, LeftOrder.cancelled);
    expect(await folder().leftOrder(film.id), isNull);
    Directory(p.join(folder().path, film.id)).createSync(recursive: true);
    await downloads.leaveOrder(film.id, LeftOrder.paused);
    expect(await folder().leftOrder(film.id), LeftOrder.paused);
    await downloads.leaveOrder(film.id, LeftOrder.cancelled);
    expect(await folder().leftOrder(film.id), LeftOrder.cancelled);
    await downloads.leaveOrder(film.id, null);
    expect(await folder().leftOrder(film.id), isNull);
    expect(door.asked, 0);
  });

  test('it tells when an engine is ready', () async {
    final kotlin = PlayedKotlin(folder().path);
    addTearDown(kotlin.end);
    await attached(stage.android(door));
    var ready = 0;
    final hears = stage.android(kotlin.door).ready.listen((_) => ready++);
    addTearDown(hears.cancel);
    await kotlin.start();
    await until(() async => ready == 1);
    await kotlin.end();
    await pumpEventQueue();
    expect(ready, 1);
  });

  test('nothing is written any more once all is to be erased', () async {
    await attached(stage.android(door));
    stage.filmsAtOnce = 8;
    stage.changes.add(null);
    await stage.atWork.stopAll();
    await folder().disk.delete(p.join(folder().path, 'app.json'));
    stage.changes.add(null);
    await pumpEventQueue();
    await stage.atWork.stopAll();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await brief(), isNull);
  });

  test('a setting reaches an engine that runs, and one that is started '
      'later', () async {
    final kotlin = PlayedKotlin(folder().path);
    addTearDown(kotlin.end);
    stage.filmsAtOnce = 1;
    final downloads = stage.android(kotlin.door);
    await downloads.installation();
    final executor = downloads.make();
    addTearDown(executor.close);
    final states = <String, ExecutorState>{};
    executor.events.listen((event) => states[event.id] = event.state);
    int running() => states.values.whereType<StateRunning>().length;
    await executor.attach();
    final films = [for (var i = 1; i <= 4; i++) CaseFilm(stage, i)];
    for (final film in films) {
      stage.hold(film);
      await executor.add(film.order);
    }
    await until(() async => running() == 1);
    stage
      ..filmsAtOnce = 2
      ..changes.add(null);
    await until(() async => running() == 2);

    // The app lets go, and the system starts another engine without it.
    await until(() async => (await brief())?.settings.filmsAtOnce == 2);
    await executor.close();
    await kotlin.end();
    stage.server.requests.clear();
    await kotlin.start();
    await until(() async => stage.server.requests.length == 2);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(stage.server.requests, hasLength(2));
  }, timeout: const Timeout(Duration(seconds: 90)));

  /// The app's own downloads over [prefs], which are asked to begin.
  Future<DohResolver> ownDownloads(Preferences prefs) async {
    final names = DohResolver();
    addTearDown(names.close);
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(stage.support),
        preferencesProvider.overrideWithValue(prefs),
        dohResolverProvider.overrideWithValue(names),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 8000,
          ),
        ),
        savedFilesProvider.overrideWithValue(SavedDevice().files),
      ],
    );
    addTearDown(container.dispose);
    final downloads = container.read(androidDownloadsProvider);
    await downloads.installation();
    downloads.make().attach().ignore();
    return names;
  }

  test("the app's own follows the settings, how names are looked up, and the "
      'language', () async {
    final prefs = await testPreferences({
      PrefKeys.downloadConcurrency.name: 1,
      PrefKeys.language.name: 'kn',
    });
    final names = await ownDownloads(prefs);
    await until(() async => (await brief())?.language == 'kn');
    expect((await brief())!.settings.filmsAtOnce, 1);

    await prefs.set(PrefKeys.downloadConcurrency, 4);
    await until(() async => (await brief())?.settings.filmsAtOnce == 4);
    names.apply(const DohSettings(enabled: true, provider: DohProvider.google));
    await until(
      () async =>
          (await brief())?.settings.names.provider == DohProvider.google,
    );
    await prefs.set(PrefKeys.language, 'hi');
    await until(() async => (await brief())?.language == 'hi');
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('a language whose texts are still being read is left for the engine as '
      'soon as they are there, and English until then', () async {
    final file = Completer<ByteData>();
    final fromDisk = debugReadTexts;
    addTearDown(() => debugReadTexts = fromDisk);
    debugReadTexts = (_) => file.future;
    keepTexts(const Locale('en'));
    await ownDownloads(await testPreferences({PrefKeys.language.name: 'kn'}));
    await until(() async => (await brief())?.language == 'en');
    file.complete(await fromDisk!('lib/l10n/generated/texts/kn.json'));
    await until(() async => (await brief())?.language == 'kn');
    expect(
      (await brief())!.waiting,
      lookupAppLocalizations(const Locale('kn')).libraryWaits,
    );
  }, timeout: const Timeout(Duration(seconds: 90)));
}

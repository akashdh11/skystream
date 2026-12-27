// Plan 5C, R1, R3 and R9: the engine without a screen as Kotlin runs it, with
// the real loader, disk and site, and with the app and Kotlin at its two sides.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/headless/engine_channel.dart';
import 'package:skystream/common/downloads/headless/engine_name.dart';
import 'package:skystream/common/downloads/headless/headless.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/download_bench.dart';
import '../support/own_stage.dart';
import '../support/played_kotlin.dart';

/// The device of a stage, with Android's end of the engine as its executor.
final class _Phone implements ExecutorStage {
  _Phone(this._stage, this._start);

  final OwnStage _stage;
  final Future<DownloadExecutor> Function() _start;

  @override
  FilmServer get server => _stage.server;
  @override
  String get films => _stage.films;
  @override
  Future<DownloadExecutor> start(ExecutorSettings settings) => _start();
  @override
  Future<void> kill() => _stage.kill();
  @override
  Future<Uint8List?> read(String path) => _stage.read(path);
  @override
  Future<List<String>> list() => _stage.list();
}

/// A disk that can't give what the app has left for the engine for a while.
final class _HeldDisk implements EngineDisk {
  final _disk = const RealDisk();
  Completer<void>? _hold;

  /// Whether somebody waits for it.
  bool isAsked = false;

  void hold() => _hold = Completer();

  void letGo() {
    _hold?.complete();
    _hold = null;
  }

  @override
  Future<Uint8List?> read(String path) async {
    if (_hold case final hold? when p.basename(path) == 'app.json') {
      isAsked = true;
      await hold.future;
    }
    return _disk.read(path);
  }

  @override
  Future<bool> hasFolder(String path) => _disk.hasFolder(path);

  @override
  Future<List<DiskEntry>> list(String folder) => _disk.list(folder);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('It is only read.');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late OwnStage stage;
  late PlayedKotlin kotlin;

  /// The language that the app leaves behind.
  late ui.Locale language;

  setUp(() async {
    stage = await OwnStage.open();
    language = const ui.Locale('en');
    kotlin = PlayedKotlin(engineFolderIn(stage.support));
  });
  tearDown(() async {
    await kotlin.end();
    await stage.close();
  });

  Future<void> aWhile([int milliseconds = 300]) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  /// The app's end, attached, and all it has heard.
  Future<PlayedExecutor> app() => PlayedExecutor.on(
    _Phone(stage, () async {
      final downloads = stage.android(kotlin.door, language: () => language);
      await downloads.installation();
      final executor = downloads.make();
      addTearDown(executor.close);
      return executor;
    }),
  );

  /// The app here has its texts in the engine's memory, and reads them from the
  /// disk. From now on neither is there.
  void forgetTheAppsTexts() {
    final fromDisk = debugReadTexts;
    addTearDown(() => debugReadTexts = fromDisk);
    debugReadTexts = null;
    keepTexts(const ui.Locale('en'));
  }

  /// A film that arrives as far as its valve lets it.
  Valve slowly(CaseFilm film) {
    final gate = Valve()..let(5);
    addTearDown(gate.open);
    stage.server.at(film.path, [
      SendFilm(film.film, stretch: 4000, valve: gate.next),
    ]);
    return gate;
  }

  group('without what the app leaves for it', () {
    test('it says so, and does nothing', () async {
      final file = File(p.join(kotlin.folder, 'app.json'));
      for (final text in [
        null,
        '{"version":1,"settin',
        '{"version":2}',
        '{"version":1,"settings":{"filmsAtOnce":1,"connections":1,'
            '"connectionsInAll":1,"names":{"enabled":true,'
            '"provider":"unheard","customUrl":""}},"witnesses":[],'
            '"language":"en","noMemory":"x","waiting":"x","paused":"x"}',
      ]) {
        if (text != null) {
          file
            ..createSync(recursive: true)
            ..writeAsStringSync(text);
        }
        kotlin.said.clear();
        await expectLater(
          kotlin.start(),
          throwsA(isA<PlatformException>()),
          reason: text,
        );
        expect(kotlin.said, [('noBrief', null)], reason: text);
        expect(kotlin.name.lookUp(), isNull);
        expect(
          File(p.join(kotlin.folder, 'engine.lock')).existsSync(),
          isFalse,
        );
      }
    });
  });

  test('the entry itself runs without any of Flutter\'s bindings, and leaves '
      'when Kotlin says so', () async {
    // As a run of the app has left it.
    final first = await app();
    await first.executor.close();
    await kotlin.end();
    const name = IsolateName();
    expect(name.lookUp(), isNull);
    await downloadsMain([kotlin.folder]);
    expect(name.lookUp(), isNotNull);

    final answer = Completer<ByteData?>();
    ui.channelBuffers.push(
      downloadsChannel,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('leave')),
      answer.complete,
    );
    const StandardMethodCodec().decodeEnvelope((await answer.future)!);
    expect(name.lookUp(), isNull);
  });

  test('Kotlin hears whether the files are closed', () async {
    for (final hasClosed in [true, false]) {
      final engine = PlayedMessenger((_) async => null);
      HeadlessChannel(messenger: engine).listen(
        leave: () async => hasClosed,
        network: ({required isThere}) {},
        pauseAll: () async {},
        answers: () async {},
        looks: (_) {},
      );
      final answer = engine.call('leave');
      await expectLater(
        answer,
        hasClosed ? completes : throwsA(isA<PlatformException>()),
      );
    }
  });

  test('a film loads on without the app, and Kotlin hears what there is to do '
      'and to show', () async {
    final film = CaseFilm(stage, 1);
    final gate = slowly(film);
    final played = await app();
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    expect(kotlin.asked, ['open']);
    await until(() => kotlin.notice('now') != null);
    final now = kotlin.notice('now')!;
    expect((now['kind'], now['title']), ('loading', film.title));
    expect(now['button'], 'Pause');
    // Not a word of work before the loader has any: Kotlin would make a host.
    expect(kotlin.said.first, ('ready', null));
    final needs = [
      for (final (what, form) in kotlin.said)
        if (what == 'need') form,
    ];
    expect(needs, [
      {'need': 'nothingLeft'},
      {'need': 'atWork'},
    ]);

    await played.executor.close();
    gate.open();
    await until(() => kotlin.notice('finished') != null);
    expect(kotlin.notice('finished')!['title'], film.title);
    expect(kotlin.notice('now'), isNull);
    expect(kotlin.said.lastWhere((it) => it.$1 == 'need').$2, {
      'need': 'nothingLeft',
    });
    // The names are in the notices alone, and no place or link is anywhere.
    for (final (what, form) in kotlin.said) {
      final text = '$form';
      expect(text, isNot(contains(stage.root.path)));
      expect(text, isNot(contains('http')));
      if (what != 'notice') expect(text, isNot(contains(film.title)));
    }

    // An engine that comes later tells of it still, until the app has been on
    // the screen. That it has taken the film is not enough.
    await kotlin.end();
    expect(kotlin.said.last, ('left', null));
    kotlin
      ..said.clear()
      ..notices.clear();
    await kotlin.start();
    await until(() => kotlin.notice('finished') != null);
    final next = await app();
    await film.requireWhole(next.found[film.id]! as StateDone);
    await next.executor.forget(film.id);
    await aWhile(1500);
    expect(kotlin.notice('finished')!['title'], film.title);
    // Then Kotlin has taken it away, and the engine doesn't bring it back.
    kotlin.said.clear();
    await kotlin.looks(ScreenLook.app);
    await aWhile(1500);
    expect(kotlin.said.where((it) => it.$1 == 'notice'), isEmpty);
    expect(kotlin.notices, isEmpty);
  });

  test('one that goes on and stops with the same words is told of once '
      'more', () async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [const SendStatus(404), const SendStatus(404)]);
    final played = await app();
    await played.executor.add(film.order);
    await until(() => kotlin.notice('stopped') != null);
    // As if the person had swiped it away.
    kotlin.notices.clear();
    await played.executor.add(film.order);
    await until(() => kotlin.notice('stopped') != null);
  });

  test('one that was done, and was cancelled while no engine ran, is not told '
      'of by the next one', () async {
    final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    final gates = [for (final film in films) slowly(film)];
    final downloads = stage.android(kotlin.door);
    await downloads.installation();
    final executor = downloads.make();
    await executor.attach();
    for (final film in films) {
      await executor.add(film.order);
    }
    await until(() => kotlin.notice('now') != null);
    await executor.close();
    for (final gate in gates) {
      gate.open();
    }
    await until(
      () => kotlin.notice('finished')?['title'] == '2 downloads finished',
    );
    await kotlin.end();
    kotlin.notices.clear();

    await downloads.leaveOrder(films.first.id, LeftOrder.cancelled);
    await kotlin.start();
    await until(() => kotlin.notice('finished') != null);
    expect(kotlin.notice('finished')!['title'], films.last.title);
  });

  test('one that is cancelled in the app leaves the notice', () async {
    final film = CaseFilm(stage, 1);
    slowly(film);
    final played = await app();
    await played.executor.add(film.order);
    await until(() => kotlin.notice('now') != null);
    await played.executor.remove(film.id);
    await until(() => kotlin.notices.isEmpty);
  });

  test('its button pauses all, and it says so, until the app goes '
      'on', () async {
    final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)]..forEach(slowly);
    final played = await app();
    for (final film in films) {
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
    }
    await kotlin.engine!.call('pauseAll');
    for (final film in films) {
      expect(
        (await played.until<StatePaused>(film.id)).by,
        PausedBy.notification,
      );
    }
    await until(() => kotlin.notice('now')?['kind'] == 'paused');
    expect(kotlin.notice('now'), {
      'kind': 'paused',
      'title': '2 downloads',
      'text': 'Paused',
    });
    await played.executor.add(films.first.order);
    await until(() => kotlin.notice('now')?['kind'] == 'loading');
    expect(kotlin.notice('now')!['title'], films.first.title);
  });

  test('while the screen is off there is no notice, but the last one comes '
      'before it leaves', () async {
    final [film, other] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    final gate = slowly(film);
    // It goes on. With nothing left the word would come at once.
    slowly(other);
    final played = await app();
    await played.executor.add(film.order);
    await played.executor.add(other.order);
    await until(() => kotlin.notice('now') != null);
    await kotlin.looks(ScreenLook.off);
    await aWhile();
    kotlin.said.clear();
    gate.open();
    await played.until<StateDone>(film.id);
    await aWhile(1500);
    expect(kotlin.said.where((it) => it.$1 == 'notice'), isEmpty);
    await kotlin.end();
    final [..., notice, left] = [
      for (final it in kotlin.said)
        if (it.$1 != 'need') it,
    ];
    expect(left, ('left', null));
    expect(notice.$1, 'notice');
    expect(kotlin.notice('finished')!['title'], film.title);
  });

  test('what stopped while the app was on the screen that has said, and its '
      'language is the one that the person chose there', () async {
    final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    for (final film in films) {
      stage.server.at(film.path, [const SendStatus(404)]);
    }
    final played = await app();
    await kotlin.looks(ScreenLook.app);
    await played.executor.add(films.first.order);
    await played.until<StateStopped>(films.first.id);
    language = const ui.Locale('hi');
    stage.changes.add(null);
    final folder = EngineFolder(const RealDisk(), kotlin.folder);
    await until(
      () async => switch (await folder.brief()) {
        FileFound(:final value) => value.language == 'hi',
        _ => false,
      },
    );
    await kotlin.looks(ScreenLook.elsewhere);
    await aWhile();
    expect(kotlin.notice('stopped'), isNull);

    await played.executor.add(films.last.order);
    await until(() => kotlin.notice('stopped') != null);
    expect(kotlin.notice('stopped'), {
      'kind': 'stopped',
      'title': films.last.title,
      'text': 'रुक गया। जारी रखने के लिए SkyStream खोलें।',
    });
  });

  test('it reads the words of its language by itself, as its memory is not the '
      "app's", () async {
    language = const ui.Locale('hi');
    final film = CaseFilm(stage, 1);
    final gate = slowly(film);
    final played = await app();
    await kotlin.looks(ScreenLook.elsewhere);
    await played.executor.add(film.order);
    forgetTheAppsTexts();
    expect(() => textsIn(language), throwsA(isA<AssertionError>()));

    gate.open();
    await until(() => kotlin.notice('finished') != null);
    expect(kotlin.notice('finished'), {
      'kind': 'finished',
      'title': film.title,
      'text': lookupAppLocalizations(language).statusFinished,
    });
  });

  test('a language whose texts cannot be read is tried once and not for each '
      'notice, and its words are English', () async {
    language = const ui.Locale('hi');
    final asked = <String>[];
    kotlin.texts = (key) {
      asked.add(key);
      throw const FormatException('broken');
    };
    final film = CaseFilm(stage, 1);
    final gate = slowly(film);
    final played = await app();
    await kotlin.looks(ScreenLook.elsewhere);
    await played.executor.add(film.order);
    await until(() => kotlin.notice('now') != null);
    forgetTheAppsTexts();

    await kotlin.engine!.call('network', {'isThere': true});
    gate.open();
    await until(() => kotlin.notice('finished') != null);
    expect(kotlin.notice('finished')!['text'], englishTexts.statusFinished);
    expect(asked, ['lib/l10n/generated/texts/hi.json']);
  });

  test('how far a film is stands in the figures 0 to 9 too in a language that '
      'has others', () async {
    language = const ui.Locale('bn');
    final film = CaseFilm(stage, 1);
    slowly(film);
    final played = await app();
    await kotlin.looks(ScreenLook.elsewhere);
    await played.executor.add(film.order);
    String text() => '${kotlin.notice('now')?['text']}';
    await until(() => text().contains(RegExp(r'\p{Nd}', unicode: true)));
    expect(text(), isNot(contains(RegExp(r'(?![0-9])\p{Nd}', unicode: true))));
  });

  test('Kotlin can ask whether the loader lives, and tell of the '
      'network', () async {
    final film = CaseFilm(stage, 1);
    stage.server.at(film.path, [const HangsUp()]);
    final played = await app();
    await kotlin.engine!.call('answers');
    await kotlin.engine!.call('network', {'isThere': false});
    await played.executor.add(film.order);
    final waiting = await played.until<StateWaiting>(film.id);
    expect(waiting.reason, WaitReason.noNetwork);
    await until(
      () => kotlin.said.any(
        (it) =>
            it.$1 == 'need' &&
            it.$2.toString() == '{need: allWait, forNetwork: true}',
      ),
    );
    stage.server.at(film.path, [SendFilm(film.film)]);
    await kotlin.engine!.call('network', {'isThere': true});
    await film.requireWhole(await played.until<StateDone>(film.id));
    await expectLater(
      kotlin.engine!.call('looks', {'at': 'nowhere'}),
      throwsA(isA<PlatformException>()),
    );
  });

  group('with the app\'s own rows', () {
    late DownloadBench bench;
    late OwnStage own;
    late PlayedKotlin kotlin;
    setUp(() async {
      bench = DownloadBench();
      own = await OwnStage.open(usual: bench.device.usual);
      kotlin = PlayedKotlin(engineFolderIn(own.support));
      final l10n = lookupAppLocalizations(const ui.Locale('en'));
      bench
        ..engine = ((_) =>
            own.android(kotlin.door, within: const Duration(milliseconds: 300)))
        ..wordsFor = ((record) =>
            orderWordsFor(l10n, record, isNameWhole: true))
        ..ownFolder = DownloadFolder(leave: const NoStorageLeave());
    });
    tearDown(() async {
      await kotlin.end();
      await own.close();
    });

    Future<DownloadPhase> phase() async => (await bench.rows()).single.phase!;

    /// A film that the person starts, and that arrives as far as the valve lets
    /// it.
    Future<(AppRun, CaseFilm, Valve)> loading() async {
      final film = CaseFilm(own, 1);
      final gate = Valve()..let(5);
      addTearDown(gate.open);
      own.server.at(film.path, [
        SendFilm(film.film, stretch: 4000, valve: gate.next),
      ]);
      final run = bench.open();
      final started = await run.manager.start(
        DownloadRequest(
          item: filmOf(1),
          link: StreamResult(
            url: '${own.server.address(film.path)}',
            source: '1080p',
          ),
          bytes: film.film.size,
        ),
      );
      expect(started, DownloadStart.started);
      await until(() async => await phase() == DownloadPhase.running);
      await until(() => kotlin.notice('now') != null);
      return (run, film, gate);
    }

    /// The app is opened anew while the system allows no engine, [act]s, and is
    /// closed again. Then the system starts an engine without it.
    Future<void> withoutEngine(
      AppRun run,
      Future<void> Function(AppRun run) act,
    ) async {
      await run.manager.close();
      await kotlin.end();
      kotlin.isRefusing = true;
      final next = bench.open();
      await act(next);
      await next.manager.close();
      own.server.requests.clear();
      kotlin.isRefusing = false;
      await kotlin.start();
      await aWhile(800);
      expect(own.server.requests, isEmpty, reason: 'It has loaded on.');
    }

    test(
      'a film that is cancelled while no engine comes is loaded by none, and '
      'the next look of the app ends it',
      () async {
        final (run, film, gate) = await loading();
        final id = (await bench.rows()).single.taskId;
        await withoutEngine(
          run,
          (run) => run.manager.cancel(DownloadId.of(filmOf(1))),
        );
        gate.open();
        expect(await own.list(), isEmpty, reason: 'Nor is its part there.');
        await bench.open().manager.attend();
        await until(() async => (await bench.rows()).isEmpty);
        expect(await bench.store.record(id), isNull);
        expect(own.server.requestsAt(film.path), isEmpty);
      },
    );

    test(
      'one that is paused then stands still too, and goes on when the person '
      'says so',
      () async {
        final (run, film, gate) = await loading();
        await withoutEngine(
          run,
          (run) => run.manager.pause(DownloadId.of(filmOf(1))),
        );
        gate.open();
        final back = bench.open();
        await back.manager.attend();
        await aWhile();
        expect(await phase(), DownloadPhase.paused);
        expect(own.server.requestsAt(film.path), isEmpty);
        await back.manager.resume(DownloadId.of(filmOf(1)));
        await until(() async => await phase() == DownloadPhase.done);
        final path = (await own.list()).single;
        expect(film.film.firstWrong(0, File(path).readAsBytesSync()), isNull);
      },
    );

    test(
      'from one end to the other: a film that a person starts is done while '
      'the app is closed, and its row says so when the app is back',
      () async {
        final (run, film, gate) = await loading();
        expect(kotlin.notice('now')!['title'], filmOf(1).title);

        await run.manager.close();
        gate.open();
        await until(() => kotlin.notice('finished') != null);
        expect(
          await phase(),
          DownloadPhase.running,
          reason: 'Nobody was there.',
        );
        final path = (await own.list()).single;
        expect(film.film.firstWrong(0, File(path).readAsBytesSync()), isNull);

        await bench.open().manager.attend();
        await until(() async => await phase() == DownloadPhase.done);
        expect((await bench.rows()).single.file!.path, path);
        // The row knows it, but the person hasn't seen that yet.
        await aWhile(1500);
        expect(kotlin.notice('finished')!['title'], filmOf(1).title);
        await kotlin.looks(ScreenLook.app);
        expect(kotlin.notices, isEmpty);
        await kotlin.looks(ScreenLook.elsewhere);
        await aWhile(1500);
        expect(kotlin.notices, isEmpty);
        expect(kotlin.asked, ['open']);
        expect(own.server.requestsAt(film.path), hasLength(1));
      },
    );

    test('a film that is done while the app lives in the background is told, '
        'and by its name', () async {
      final (_, _, gate) = await loading();
      await kotlin.looks(ScreenLook.elsewhere);
      gate.open();
      await until(() async => await phase() == DownloadPhase.done);
      await until(() => kotlin.notice('finished') != null);
      expect(kotlin.notice('finished'), {
        'kind': 'finished',
        'title': filmOf(1).title,
        'text': 'Finished',
      });
      // It goes when the app has written that the film is there.
      await until(() => kotlin.notice('now') == null);
    });

    test('while its row is still being written, what stood there stays, and '
        'nobody reads that a link is looked for', () async {
      final (run, _, gate) = await loading();
      run.store.slowly['say done'] = const Duration(seconds: 3);
      await kotlin.looks(ScreenLook.elsewhere);
      kotlin.said.clear();
      gate.open();
      await until(() => kotlin.notice('finished') != null);
      expect(await phase(), DownloadPhase.running, reason: 'Not yet written.');
      expect(kotlin.notice('now')!['title'], filmOf(1).title);
      await until(() => kotlin.notice('now') == null);
      expect(await phase(), DownloadPhase.done);
      expect(
        [
          for (final (what, form) in kotlin.said)
            if (what == 'notice') (form! as Map)['now'],
        ].nonNulls.map((it) => (it as Map)['kind']),
        everyElement('loading'),
      );
    });
  });

  test('what one engine has told stands while the next one runs, until the app '
      'is on the screen', () async {
    final [stops, goes] = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    stage.server.at(stops.path, [const SendStatus(404)]);
    slowly(goes);
    final played = await app();
    await played.executor.add(stops.order);
    await until(() => kotlin.notice('stopped') != null);
    await played.executor.add(goes.order);
    await until(() => kotlin.notice('now') != null);
    await played.executor.close();
    await kotlin.end();

    kotlin.said.clear();
    await kotlin.start();
    await until(() => kotlin.said.any((it) => it.$1 == 'notice'));
    expect(kotlin.notice('now')!['title'], goes.title);
    expect(kotlin.notice('stopped')!['title'], stops.title);

    await kotlin.end();
    await kotlin.looks(ScreenLook.app);
    expect(kotlin.notice('stopped'), isNull, reason: 'Without an engine too.');
  });

  /// Whether it says that nothing is left.
  bool isRest((String, Object?) it) =>
      it.$1 == 'need' && (it.$2! as Map)['need'] == 'nothingLeft';

  // From Android 14 on the process stands still once nothing keeps it, and it
  // ends at once when SkyStream was swiped away.
  test('what has ended is told before it says that nothing is left, also while '
      'the screen is off', () async {
    final films = [CaseFilm(stage, 1), CaseFilm(stage, 2)];
    final gate = slowly(films.first);
    stage.server.at(films.last.path, [const SendStatus(404)]);
    final downloads = stage.android(kotlin.door);
    await downloads.installation();
    final executor = downloads.make();
    await executor.attach();
    await executor.add(films.first.order);
    await until(() => kotlin.notice('now') != null);
    await executor.add(films.last.order);
    await downloads.leaveCount(10);
    await executor.close();
    await kotlin.looks(ScreenLook.off);
    await aWhile(1500);
    kotlin.said.clear();
    gate.open();
    await until(() => kotlin.said.any(isRest));
    final before = kotlin.said.sublist(0, kotlin.said.indexWhere(isRest));
    final told = before.lastWhere((it) => it.$1 == 'notice').$2! as Map;
    expect((told['finished'] as Map)['title'], films.first.title);
    expect(told['now'], isNull);
    expect(
      kotlin.notice('stopped')!['text'],
      'Stopped. Open SkyStream to go on.',
    );
  });

  group('while the disk holds up what it says last,', () {
    /// An engine whose only film is done. The word of that waits for [disk].
    Future<PlayedExecutor> held(_HeldDisk disk) async {
      final film = CaseFilm(stage, 1);
      final gate = slowly(film);
      kotlin.disk = disk;
      addTearDown(disk.letGo);
      final played = await app();
      await played.executor.add(film.order);
      await until(() => kotlin.notice('now') != null);
      disk.hold();
      kotlin.said.clear();
      gate.open();
      await until(() => disk.isAsked);
      return played;
    }

    test('a film comes: nobody hears that nothing is left', () async {
      final disk = _HeldDisk();
      final played = await held(disk);
      final next = CaseFilm(stage, 2);
      slowly(next);
      await played.executor.add(next.order);
      await until(() => kotlin.said.any((it) => it.$1 == 'need'));
      disk.letGo();
      await until(() => kotlin.notice('finished') != null);
      await aWhile(500);
      expect(kotlin.said.where(isRest), isEmpty);
      expect(kotlin.notice('now')!['title'], next.title);
    });

    test('it says after two seconds that nothing is left, and the last word '
        'comes when it can', () async {
      final disk = _HeldDisk();
      await held(disk);
      await until(() => kotlin.said.any(isRest));
      expect(kotlin.notice('finished'), isNull);
      disk.letGo();
      await until(() => kotlin.notice('finished') != null);
    });
  });

  test('films that still need a link are told of when nothing is left, and not '
      'before', () async {
    final film = CaseFilm(stage, 1);
    final gate = slowly(film);
    final downloads = stage.android(kotlin.door);
    await downloads.installation();
    final executor = downloads.make();
    await executor.attach();
    await executor.add(film.order);
    await until(() => kotlin.notice('now') != null);
    await downloads.leaveCount(10);
    await executor.close();
    await aWhile(1500);
    expect(kotlin.notice('stopped'), isNull, reason: 'The app may come.');
    gate.open();
    await until(() => kotlin.notice('stopped') != null);
    expect(kotlin.notice('stopped'), {
      'kind': 'stopped',
      'title': '10 downloads',
      'text': 'Open SkyStream to go on.',
    });
    expect(kotlin.notice('finished')!['title'], film.title);
  });
}

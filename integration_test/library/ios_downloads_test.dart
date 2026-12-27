/// iOS's own downloader behind our port (plan 5B, R21), on a simulator or a
/// phone: what each executor has to do (`executorCases`), and what the next
/// request asks for after each kind of end. The films come from a server in the
/// test itself, so nothing leaves the device.
///
/// What only the made-up system of
/// `test/common/downloads/package_executor_test.dart` shows: a swipe, and an
/// update that gives the app another folder.
///
/// It keeps to a folder of its own and removes it. The app itself isn't started.
///
/// ```sh
/// flutter test integration_test/library/ios_downloads_test.dart -d DEVICE
/// ```
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:background_downloader/background_downloader.dart'
    show DownloadTask, FileDownloader, Updates;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohResolver;
import 'package:skystream/common/downloads/ios_downloads.dart';
import 'package:skystream/common/downloads/package_downloader.dart';
import 'package:skystream/common/downloads/package_executor.dart';

const _limits = EngineLimits(
  compareBytes: 2000,
  cutPause: Duration(milliseconds: 100),
  busyWaits: [Duration(seconds: 1)],
  companyLingers: Duration(milliseconds: 500),
  noNetworkAgain: Duration(seconds: 1),
  noInternetWaits: [Duration(seconds: 1)],
);

/// The system never says that it has begun, keeps no part of a site that gives
/// no mark, and goes on after a kill with the request that it has, which the
/// server of the last case leaves without an end. The made-up system has tests
/// of its own for these, and the last one has one below.
const _otherwiseHere = {
  'one that is starting is paused, and goes on to its end',
  'one that is starting is removed, and nothing of it stays',
  'one that was refused goes on with another link',
  'a new start after a kill finds them all, and goes on',
};

const _patient = Timeout(Duration(minutes: 4));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late _Phone phone;
  setUp(() async => phone = await _Phone.open());
  tearDown(() => phone.close());

  const size = 8 * 1024 * 1024;

  /// The bytes from which each request for [film] was asked for.
  List<int?> asked(CaseFilm film) => [
    for (final request in phone.server.requestsAt(film.path)) request.from,
  ];

  SendFilm whole(CaseFilm film, {When? when}) =>
      SendFilm(film.film, mark: '"a"', when: when);

  /// Has a third of [film] arrive, and nothing more for now.
  Future<PlayedExecutor> running(CaseFilm film) async {
    final gate = Valve()..let(10);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
    ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    return played;
  }

  group('as every executor:', () {
    for (final each in executorCases) {
      if (each.isOfTheQueue || _otherwiseHere.contains(each.name)) continue;
      test(each.name, () => each.run(phone), timeout: _patient);
    }
  });

  test(
    'after a pause Dart asks from where it stood, and then the system does',
    () async {
      final film = CaseFilm(phone, 21, size: size);
      final played = await running(film);
      await played.executor.pause(film.id);
      final there = played.states[film.id]!.bytes!;
      expect(there, inInclusiveRange(1, size ~/ 2));
      phone.server.at(film.path, [whole(film)]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, there, there]);
    },
    timeout: _patient,
  );

  test('a site that is busy when it goes on takes nothing away', () async {
    final film = CaseFilm(phone, 22, size: size);
    final played = await running(film);
    await played.executor.pause(film.id);
    final there = played.states[film.id]!.bytes!;
    phone.server.at(film.path, [
      SendStatus(503, when: Asked.first(2)),
      whole(film),
    ]);
    await played.executor.add(film.order);
    expect((await played.until<StateWaiting>(film.id)).bytes, there);
    await film.requireWhole(await played.until<StateDone>(film.id));
    expect(asked(film).skip(1), everyElement(there));
  }, timeout: _patient);

  test('after a cut it goes on from where it was', () async {
    final film = CaseFilm(phone, 23, size: size);
    phone.server.at(film.path, [
      SendFilm(
        film.film,
        mark: '"a"',
        stretch: size ~/ 16,
        cutAfter: size ~/ 2,
        valve: () => Future.delayed(const Duration(milliseconds: 100)),
        when: Asked.first(),
      ),
      whole(film),
    ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await film.requireWhole(await played.until<StateDone>(film.id));
    // The system may ask once more by itself before it says so.
    expect(asked(film).first, isNull);
    expect(asked(film).last, greaterThan(0));
  }, timeout: _patient);

  // The system's part holds the first request and the one that a redirect made of
  // it. Which of them is sent again is nowhere written.
  test("a part goes on where today's link leads, when the address that it came "
      'from is over', () async {
    final film = CaseFilm(phone, 30, size: size);
    final gate = Valve()..let(10);
    final [old, now] = ['/old-30', '/now-30'];
    phone.server
      ..at(film.path, [SendElsewhere('${phone.server.address(old)}')])
      ..at(old, [
        SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
      ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    await played.executor.pause(film.id);
    final there = played.states[film.id]!.bytes!;
    expect(there, greaterThan(0));

    phone.server
      ..at(film.path, [SendElsewhere('${phone.server.address(now)}')])
      ..at(old, [const SendStatus(403)])
      ..at(now, [whole(film)]);
    await played.executor.add(film.order);
    await film.requireWhole(await played.until<StateDone>(film.id));
    List<int?> from(String path) => [
      for (final it in phone.server.requestsAt(path)) it.from,
    ];
    expect(from(old), [
      null,
    ], reason: 'the system asks the old address, and that uses up the part');
    expect(from(now), [there, there]);
  }, timeout: _patient);

  // What is put into the system's part must not cost its mark: with that it
  // finds out that this is another film, or no part of one.
  for (final (index, (what, mark, ranges)) in const [
    ('has another film', '"b"', true),
    ('gives no ranges', '"a"', false),
  ].indexed) {
    test('and begins anew where that $what', () async {
      final film = CaseFilm(phone, 31 + index, size: size);
      final gate = Valve()..let(10);
      final [old, now] = ['/old-${film.number}', '/now-${film.number}'];
      phone.server
        ..at(film.path, [SendElsewhere('${phone.server.address(old)}')])
        ..at(old, [
          SendFilm(
            film.film,
            mark: '"a"',
            stretch: size ~/ 30,
            valve: gate.next,
          ),
        ]);
      final played = await PlayedExecutor.on(phone);
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
      await played.executor.pause(film.id);
      phone.server
        ..at(film.path, [SendElsewhere('${phone.server.address(now)}')])
        ..at(old, [const SendStatus(403)])
        ..at(now, [SendFilm(film.film, mark: mark, ranges: ranges)]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(phone.server.requestsAt(old), hasLength(1));
      expect(phone.server.requestsAt(now).last.status, 200);
    }, timeout: _patient);
  }

  test('one that ends while nobody listens is found', () async {
    final film = CaseFilm(phone, 24, size: size);
    final gate = Valve()..let(10);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
    ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    await phone.kill();
    gate.open();
    final part = File(film.recipe.part);
    for (var i = 0; i < 600 && !part.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(part.existsSync(), isTrue, reason: 'the system puts it there');

    final again = await PlayedExecutor.on(phone);
    await film.requireWhole(await again.until<StateDone>(film.id));
    expect(film.asked, 1);
  }, timeout: _patient);

  test('one that runs on while the app starts anew is heard again', () async {
    final film = CaseFilm(phone, 25, size: size);
    final gate = Valve()..let(10);
    phone.server.at(film.path, [
      SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
    ]);
    final played = await PlayedExecutor.on(phone);
    await played.executor.add(film.order);
    await played.until<StateRunning>(film.id);
    await phone.kill();
    final again = await PlayedExecutor.on(phone);
    expect(again.found[film.id], isA<StateQueued>());
    gate.open();
    await film.requireWhole(await again.until<StateDone>(film.id));
    expect(film.asked, 1);
  }, timeout: _patient);

  test(
    "one of v2's is seen while it runs, and goes on where v2 paused it",
    () async {
      final film = CaseFilm(phone, 29, size: size);
      final gate = Valve()..let(10);
      phone.server.at(film.path, [
        SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
      ]);
      // First of all, so that the downloader has our storage.
      expect(await runningOfV2OnIos(), isEmpty);
      // As v2 has handed it over: in no group, to the film's own place.
      final task = DownloadTask(
        taskId: film.id,
        url: film.recipe.address,
        headers: film.recipe.headers,
        directory: p.join(_Phone._name, 'v2'),
        filename: 'v2.mp4',
        updates: Updates.statusAndProgress,
        allowPause: true,
      );
      final package = FileDownloader();
      expect(await package.enqueue(task), isTrue);
      final played = await PlayedExecutor.on(phone);
      await played.waitUntil(
        () =>
            film.asked == 1 &&
            phone.server.requestsAt(film.path).single.sent >= size ~/ 4,
        'a third of it',
      );
      expect(await runningOfV2OnIos(), {film.id});
      expect(played.found, isEmpty);
      expect(await package.pause(task), isTrue);
      int? there;
      for (var i = 0; i < 100 && there == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        there = await keptBytesOnIos(film.id);
      }
      expect(there, greaterThan(0));
      expect(await runningOfV2OnIos(), isEmpty);

      phone.server.at(film.path, [whole(film)]);
      await played.executor.add(film.order);
      await film.requireWhole(await played.until<StateDone>(film.id));
      expect(asked(film), [null, there, there]);
    },
    timeout: _patient,
  );

  test(
    'an answer that is no film leaves nothing, and says what it was',
    () async {
      final list = CaseFilm(phone, 26);
      final dead = CaseFilm(phone, 27);
      final forbidden = CaseFilm(phone, 28);
      phone.server
        ..at(list.path, [const SendText.playlist()])
        ..at(dead.path, [const SendStatus(404)])
        ..at(forbidden.path, [const SendText.page(status: 403)]);
      final played = await PlayedExecutor.on(phone);
      for (final (film, reason) in [
        (list, StopReason.playlist),
        (dead, StopReason.refused),
        (forbidden, StopReason.refused),
      ]) {
        await played.executor.add(film.order);
        final stopped = await played.until<StateStopped>(film.id);
        expect(stopped.reason, reason, reason: film.id);
      }
      expect(await phone.list(), isEmpty);
    },
    timeout: _patient,
  );

  test('all of them end at once, and nothing stays with the system', () async {
    final films = [
      for (var i = 31; i <= 33; i++) CaseFilm(phone, i, size: size),
    ];
    for (final film in films) {
      final gate = Valve()..let(10);
      phone.server.at(film.path, [
        SendFilm(film.film, mark: '"a"', stretch: size ~/ 30, valve: gate.next),
      ]);
    }
    final played = await PlayedExecutor.on(phone);
    for (final film in films) {
      await played.executor.add(film.order);
      await played.until<StateRunning>(film.id);
    }
    await played.executor.pause(films.first.id);
    await phone.kill();
    expect(await endAllOnIos(), isTrue);
    final again = await PlayedExecutor.on(phone);
    for (final film in films) {
      expect(again.found[film.id]?.bytes ?? 0, 0, reason: film.id);
    }
  }, timeout: _patient);
}

/// The device, with a folder for the films and one for the executor's notes.
final class _Phone implements ExecutorStage {
  _Phone._(this.server, this._documents, this._engine);

  static const _name = 'ios_downloads_test';

  static Future<_Phone> open() async {
    final support = await getApplicationSupportDirectory();
    final documents = documentsBeside(support);
    // What the executor's paths rest on.
    expect((await getApplicationDocumentsDirectory()).path, documents);
    final phone = _Phone._(
      await FilmServer.start(),
      documents,
      p.join(support.path, _name),
    );
    await phone._clear();
    await Directory(phone.films).create(recursive: true);
    return phone;
  }

  @override
  final FilmServer server;
  final String _documents;
  final String _engine;
  final List<String> _faults = [];
  final DohResolver _names = DohResolver();
  late final Asker _asker = Asker.through(_names, limits: _limits);
  PackageExecutor? _executor;

  @override
  String get films => p.join(_documents, _name);

  @override
  Future<PackageExecutor> start(ExecutorSettings settings) async =>
      _executor = PackageExecutor(
        system: PackageDownloader(documents: _documents),
        folder: _engine,
        documents: _documents,
        asker: _asker,
        isInternetThere: () async => true,
        limits: _limits,
        onFault: _faults.add,
      );

  /// The system goes on with what it has.
  @override
  Future<void> kill() async {
    await _executor?.close();
    _executor = null;
  }

  Future<void> close() async {
    await kill();
    await endAllOnIos();
    _asker.close();
    await server.close();
    await _clear();
    expect(_faults, isEmpty);
  }

  Future<void> _clear() async {
    for (final folder in [Directory(films), Directory(_engine)]) {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
  }

  @override
  Future<Uint8List?> read(String path) async {
    final file = File(path);
    return file.existsSync() ? file.readAsBytes() : null;
  }

  @override
  Future<List<String>> list() async => [
    for (final entry in Directory(films).listSync(recursive: true))
      if (entry is File) entry.path,
  ];
}

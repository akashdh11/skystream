import 'dart:io';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/src/engine/ahead_room.dart';
import 'package:sky_downloads/src/engine/stream_run.dart';
import 'package:sky_downloads/testing.dart';

import 'disk_contract.dart';
import 'examples.dart';

/// Small numbers: a film of 20 KB goes through all that one of 4 GB would.
const EngineLimits smallLimits = EngineLimits(
  syncBytes: 3000,
  stretchBytes: 1000,
  roomBytes: 1000,
  firstLookBytes: 64,
  pageLookBytes: 512,
  compareBytes: 500,
  compareFurther: [2000, 6000],
  renameWithin: Duration(milliseconds: 40),
);

/// The same, with several connections from 8 KB on, each a piece of 2 KB at a
/// time.
const EngineLimits severalLimits = EngineLimits(
  syncBytes: 3000,
  stretchBytes: 1000,
  roomBytes: 1000,
  firstLookBytes: 64,
  pageLookBytes: 512,
  compareBytes: 500,
  compareFurther: [2000, 6000],
  pieceBytes: 2000,
  severalFromBytes: 8000,
  cutPause: Duration(milliseconds: 30),
  renameWithin: Duration(milliseconds: 40),
);

/// A server, a disk that forgets and the engine's folder on it, to load one
/// film from the one into the other.
final class FilmBench {
  FilmBench._(this.server, this._client, {required this.limits});

  static Future<FilmBench> start({EngineLimits limits = smallLimits}) async =>
      FilmBench._(
        await FilmServer.start(),
        HttpClient()..autoUncompress = false,
        limits: limits,
      );

  static const String id = 'v3-a';
  static const String target = '$films/A title/A title';

  final FilmServer server;
  final HttpClient _client;
  EngineLimits limits;

  /// The disk of the next run. A new one is empty.
  LossyDisk? disk;

  late final Asker _asker = Asker(_client, limits: limits);

  LossyDisk get files => disk ??= LossyDisk(folders: ['/app', films]);

  Recipe recipe({
    String path = '/film',
    bool justChosen = false,
    int there = 0,
    int? size,
    String title = 'A title',
  }) => recipeOf(
    id,
    address: '${server.address(path)}',
    justChosen: justChosen,
    there: there,
    size: size,
    title: title,
  );

  String get part => recipe().part;

  /// Hands the film over, as the executor does it, without starting it.
  Future<FilmRun> prepare({
    Recipe? recipe,
    EngineDisk? on,
    bool Function()? isInCompany,
    int Function()? mayOpen,
    Closing closing = closeSimply,
  }) async {
    final order = recipe ?? this.recipe();
    final folder = EngineFolder(on ?? files, engine);
    await folder.take();
    await folder.writeRecipe(order);
    return FilmRun(
      folder,
      order,
      asker: _asker,
      limits: limits,
      isInCompany: isInCompany ?? () => false,
      mayOpen: mayOpen ?? () => 1,
      closing: closing,
    );
  }

  /// Hands a stream over, as the executor does it, without starting it.
  Future<StreamRun> prepareStream(
    Recipe order, {
    EngineDisk? on,
    AheadRoom? room,
    bool Function()? isInCompany,
    int connections = 1,
    void Function(FilmStep step)? onStep,
  }) async {
    final folder = EngineFolder(on ?? files, engine);
    await folder.take();
    await folder.writeRecipe(order);
    return StreamRun(
      folder,
      order,
      asker: _asker,
      room: room,
      limits: limits,
      isInCompany: isInCompany ?? () => false,
      mayOpen: () => connections,
      onStep: onStep,
    );
  }

  /// Hands the film over and runs it to its end.
  Future<FilmEnd> run({
    Recipe? recipe,
    EngineDisk? on,
    bool Function()? isInCompany,
    int connections = 1,
  }) async => (await prepare(
    recipe: recipe,
    on: on,
    isInCompany: isInCompany,
    mayOpen: () => connections,
  )).run();

  Journal get journal => (Journal.read(
    files.contentOf(journalPath(id)),
  ) as FileFound<Journal>).value;

  /// What was asked for at [path]: where each request began, null without a
  /// range.
  List<int?> asked([String path = '/film']) => [
    for (final request in server.requestsAt(path)) request.from,
  ];

  /// Puts [bytes] at [path], for good.
  Future<void> put(String path, List<int> bytes) async {
    final file = await files.open(path, create: true);
    await file.cutTo(0);
    await file.write(0, bytesOf(bytes));
    await file.sync();
    await file.close();
  }

  Future<void> close() async {
    _client.close(force: true);
    await server.close();
  }
}

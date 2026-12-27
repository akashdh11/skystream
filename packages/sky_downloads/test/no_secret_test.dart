// Links and headers stand in the engine's files, and titles in its paths. None
// of that may come into a log. So here each of them holds a word, and no text
// that the package makes, of a value or of an error, may show it.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:test/test.dart';

import 'support/examples.dart';

const _word = 'sesame';

Recipe _planted(String folder) => Recipe(
  id: 'v3-a',
  added: DateTime.utc(2026),
  address: 'https://$_word.example/$_word?token=$_word',
  site: '$_word.example',
  headers: const {'Cookie': _word, 'X-$_word': 'a'},
  homeCookies: const {_word},
  justChosen: true,
  target: p.join(folder, _word, _word),
  part: partPath((folder: folder, installation: installation, id: 'v3-a')),
);

void _isClean(Object? thing, String what) =>
    expect('$thing'.toLowerCase(), isNot(contains(_word)), reason: what);

/// The error of [attempt], or a failed test when there is none.
Future<Object> _errorOf(Future<Object?> Function() attempt) async {
  try {
    await attempt();
  } on Object catch (error) {
    return error;
  }
  fail('It should have failed.');
}

void main() {
  const folder = '/drive/$_word';
  final recipe = _planted(folder);
  final journal = const Journal()
      .sized(3)
      .having(ByteRanges.none.add(0, 3))
      .named('$folder/$_word.mkv')
      .done();

  test('no value shows one', () {
    const names = DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: 'https://$_word.example',
    );
    for (final value in <Object>[
      recipe,
      recipe.toBytes,
      DownloadOrder(
        recipe,
        list: _word,
        words: const OrderWords(
          name: _word,
          running: _word,
          finished: _word,
          stopped: _word,
        ),
      ),
      const OrderWords(
        name: _word,
        running: _word,
        finished: _word,
        stopped: _word,
      ),
      journal,
      const StateDone('/$_word.mkv', size: 3),
      const ExecutorEvent('v3-a', StateDone('/$_word.mkv', size: 3)),
      const ExecutorSettings(
        filmsAtOnce: 1,
        connections: 1,
        connectionsInAll: 1,
        names: names,
      ),
      Recipe.read(recipe.toBytes()),
      Journal.read(journal.toBytes()),
      KnownDownload(
        'v3-a',
        recipe: Recipe.read(recipe.toBytes()),
        journal: Journal.read(journal.toBytes()),
      ),
      PartRenamed(journal),
      EngineFolder(const RealDisk(), '/$_word'),
      const ExecutorInUse(),
      const ExecutorAway(),
      const EngineWaits(
        sites: {'$_word.example': SiteWait(lastAsked: _word)},
        tries: {_word: 3},
      ),
      const SiteWait(lastAsked: _word),
      AppBrief(
        settings: const ExecutorSettings(
          filmsAtOnce: 1,
          connections: 1,
          connectionsInAll: 1,
          names: names,
        ),
        witnesses: [Uri.parse('https://$_word.example/')],
        language: 'en',
        noMemory: _word,
        waiting: _word,
        paused: _word,
      ),
      const SiteRules(mirrors: ['$_word.example'], cookies: {_word}),
      const StreamWish(languages: [_word]),
      const StreamStand(
        list: _word,
        parts: 1,
        length: 1,
        joiner: {_word: _word},
        last: _word,
      ),
    ]) {
      _isClean(value, '${value.runtimeType}');
    }
  });

  test('no error in reading a file shows one', () {
    for (final bytes in [recipe.toBytes(), journal.toBytes()]) {
      for (var cut = 0; cut <= bytes.length; cut++) {
        final piece = Uint8List.sublistView(bytes, 0, cut);
        // Neither ever throws, so there is only the answer.
        _isClean(Recipe.read(piece), 'recipe, $cut');
        _isClean(Journal.read(piece), 'journal, $cut');
      }
    }
    for (final read in <Object Function(Object?)>[
      Recipe.fromPlain,
      Journal.fromPlain,
      DownloadOrder.fromPlain,
      ExecutorEvent.fromPlain,
      ExecutorState.fromPlain,
      ExecutorSettings.fromPlain,
      EngineLimits.fromPlain,
      EngineWaits.fromPlain,
      EngineNeed.fromPlain,
      ByteRanges.fromPlain,
    ]) {
      for (final plain in <Object?>[
        _word,
        {_word: _word},
        for (final field in [
          ...recipe.toPlain().keys,
          ...journal.toPlain().keys,
          'state',
          'recipe',
          'list',
          'stream',
          'wish',
          'rules',
          'names',
          'sites',
          'need',
          'syncBytes',
        ])
          {...recipe.toPlain(), ...journal.toPlain(), field: _word},
      ]) {
        try {
          read(plain);
        } on Object catch (error) {
          _isClean(error, '${read.runtimeType}');
          expect(error, isA<NotReadable>());
        }
      }
    }
  });

  test('no error for a value that can not be shows one', () async {
    for (final wrong in <Object? Function()>[
      () => recipeOf(_word.toUpperCase()),
      () => recipeOf('v3-a', folder: _word),
      () => recipeOf('v3-a', title: '../../$_word'),
      () => journal.sized(1),
      () => journal.named(null),
      () => ByteRanges.none.add(5, 1),
    ]) {
      _isClean(await _errorOf(() async => wrong()), 'a value');
    }
    final disk = LossyDisk(folders: ['/$_word']);
    final engine = EngineFolder(disk, '/$_word/engine');
    _isClean(await _errorOf(() => engine.writeRecipe(recipe)), 'not taken');
    await engine.take();
    for (final attempt in <Future<Object?> Function()>[
      () async => engine.forget('$_word/..'),
      () async => engine.installation('$_word/..'),
      () async => disk.makeFolder('/x', below: '/$_word'),
      // Its folder isn't there.
      () async => engine.openPart(recipe),
    ]) {
      _isClean(await _errorOf(attempt), 'the folder');
    }
  });

  test('no error of a real disk shows one', () async {
    final root = await Directory.systemTemp.createTemp('${_word}_');
    addTearDown(() async {
      await Process.run('chmod', ['-R', '700', root.path]);
      await root.delete(recursive: true);
    });
    const disk = RealDisk();
    final closed = p.join(root.path, 'closed');
    final file = p.join(root.path, 'file');
    final missing = p.join(root.path, 'missing', 'file');
    await Directory(closed).create();
    await disk.claim(file);
    final open = await disk.open(file, create: false);
    await open.close();
    await Process.run('chmod', ['000', closed]);
    final inClosed = p.join(closed, 'file');

    final attempts = <Future<Object?> Function()>[
      for (final path in [missing, inClosed]) ...[
        () => disk.open(path, create: true),
        () => disk.open(path, create: false),
        () => disk.claim(path),
        () => disk.lock(path),
        () => disk.list(p.dirname(path)),
        () async => disk.rename(path, file),
        () async => disk.rename(file, path),
        () async => disk.makeFolder(path, below: p.dirname(path)),
      ],
      () => disk.read(inClosed),
      () => disk.length(inClosed),
      () async => disk.delete(inClosed),
      () => disk.read(closed),
      () async => disk.deleteFolder(root.path),
      () async => disk.rename(file, closed),
      () => disk.list(file),
      () async => open.write(0, Uint8List(1)),
      () => open.read(0, 1),
      () => open.length(),
      () async => open.cutTo(0),
      () async => open.sync(),
      () => EngineFolder(disk, p.join(closed, 'engine')).take(),
      () => EngineFolder(disk, p.join(root.path, 'missing', 'engine')).take(),
    ];
    for (final (index, attempt) in attempts.indexed) {
      final error = await _errorOf(attempt);
      _isClean(error, 'attempt $index');
      expect(error, isA<DiskException>(), reason: 'attempt $index');
    }
  }, testOn: '!windows');

  test('the word was really there', () {
    // Else this whole file proves nothing.
    expect(utf8.decode(recipe.toBytes()), contains(_word));
    expect(utf8.decode(journal.toBytes()), contains(_word));
  });
}

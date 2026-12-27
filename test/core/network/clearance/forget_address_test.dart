// Plan 6G, task 6G-3b (R8): the address that is kept with a site's check goes
// with its Stremio add-on, and the check itself stays, since every add-on of the
// same domain shares it.
//
// An address can hold a person's key, and so do these, made up as they are: no
// matcher gets one, nor the file's text. Ask with a bool and name the place.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';

const _key = 'made-up-key';
const _addon = 'https://addon.one.test/$_key/manifest.json';
const _address = 'https://addon.one.test/$_key/catalog/movie/top.json';

/// A file whose first write waits for [go]; all the rest goes to the real one.
final class _HeldFile extends Fake implements File {
  _HeldFile(this._real, this.reached, this.go);

  final File _real;
  final Completer<void> reached;
  final Future<void> go;

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    if (!reached.isCompleted) {
      reached.complete();
      await go;
    }
    return _real.writeAsString(contents, flush: flush);
  }

  @override
  Future<File> rename(String newPath) => _real.rename(newPath);
}

/// A file on a disk that takes no more, and that can't be deleted either when it
/// [stays].
final class _FullFile extends Fake implements File {
  _FullFile(this._real, {this.stays = false});

  final File _real;
  final bool stays;

  @override
  String get path => _real.path;

  @override
  Directory get parent => _real.parent;

  @override
  Future<bool> exists() => _real.exists();

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async => throw const FileSystemException('full');

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async =>
      stays ? throw const FileSystemException('kept') : _real.delete();
}

void main() {
  late File file;
  late ClearanceStore store;
  late DateTime time;

  setUp(() {
    final dir = Directory.systemTemp.createTempSync('forget_address');
    addTearDown(() => dir.deleteSync(recursive: true));
    file = File('${dir.path}/clearances.json');
    time = DateTime(2026, 12, 1, 12);
    store = ClearanceStore(file: file, clock: () => time);
  });

  Future<bool> isInFile(String text) async {
    await store.flush();
    return file.readAsStringSync().contains(text);
  }

  void solve(String site, String url) => store.recordSolve(
    site,
    cookies: [
      StoredCookie(name: 'cf_clearance', value: 'v1', domain: '.$site'),
    ],
    agent: 'A',
    url: url,
  );

  test('the address goes, from the file too, and the clearance stays: nobody '
      'meets a new check', () async {
    solve('one.test', _address);
    time = time.add(const Duration(minutes: 3));
    store
      ..recordAccepted('one.test')
      ..markBrowserOnly('one.test')
      ..markNeedsPerson('one.test', _address);
    final before = store['one.test']!.toJson()..remove('checkUrl');
    expect(await isInFile(_key), isTrue, reason: 'the file before');

    await store.forgetAddress(_addon);
    expect(
      file.readAsStringSync().contains(_key),
      isFalse,
      reason: 'the file, without another save',
    );
    final now = store['one.test']!;
    expect(now.checkUrl == null, isTrue, reason: 'the entry');
    expect('${now.toJson()}' == '$before', isTrue, reason: 'all the rest');
    expect(now.needsPerson, isTrue);
    expect(store.isFresh('one.test'), isTrue);

    final again = ClearanceStore(file: file, clock: () => time);
    await again.load();
    expect(again.isFresh('one.test'), isTrue, reason: 'after a restart');
  });

  test('it is found by its own host, whichever site it is kept with, and other '
      'hosts keep theirs', () async {
    solve('one.test', 'https://www.one.test/a/page');
    solve('moved.test', _address);
    solve('two.test', 'https://addon.two.test/x');
    store
      ..setQuiet('one.test', true)
      ..recordMove('old.test', Uri.parse('https://new.test'));
    await store.forgetAddress('https://ADDON.One.test/manifest.json');
    expect(await isInFile(_key), isFalse);
    expect(store['moved.test']!.checkUrl == null, isTrue);
    expect(
      store['one.test']!.checkUrl == 'https://www.one.test/a/page',
      isTrue,
      reason: 'one.test',
    );
    expect(
      store['two.test']!.checkUrl == 'https://addon.two.test/x',
      isTrue,
      reason: 'two.test',
    );
    expect(store.isQuiet('one.test'), isTrue);
    expect(store.movedTo('old.test') == null, isFalse);
  });

  test(
    'who listens hears of it once, and of nothing when no address goes',
    () async {
      solve('one.test', _address);
      var changes = 0;
      final listener = store.changes.listen((_) => changes++);
      addTearDown(listener.cancel);
      for (final address in [
        _addon,
        _addon,
        'https://nobody.test/manifest.json',
        '',
      ]) {
        await store.forgetAddress(address);
      }
      await pumpEventQueue();
      expect(changes, 1);
    },
  );

  test('a save that began before ends before the one without the address '
      'begins', () async {
    final reached = Completer<void>();
    final go = Completer<void>();
    final temp = '${file.path}.tmp';
    await IOOverrides.runZoned(
      () async {
        solve('one.test', _address);
        final before = store.flush();
        await reached.future;
        final after = store.forgetAddress(_addon);
        // Every write that isn't held has the time to end.
        await Future.any([
          after,
          Future<void>.delayed(const Duration(milliseconds: 300)),
        ]);
        go.complete();
        await Future.wait([before, after]);
      },
      createFile: (path) {
        final real = Zone.root.run(() => File(path));
        return path == temp ? _HeldFile(real, reached, go.future) : real;
      },
    );
    expect(file.readAsStringSync().contains(_key), isFalse, reason: 'the file');
  });

  test('a request or a check that was under way brings no address back, only '
      'its host, which is enough to open the check', () async {
    store.recordCheck('one.test', _address);
    await store.forgetAddress(_addon);
    store.recordCheck('one.test', _address);
    expect(await isInFile(_key), isFalse, reason: 'a request');
    expect(
      store['one.test']!.checkUrl == 'https://addon.one.test/',
      isTrue,
      reason: 'one.test',
    );

    await store.forgetAddress(_addon);
    store.markNeedsPerson('one.test', _address);
    expect(await isInFile(_key), isFalse, reason: 'a check for a person');

    solve('one.test', _address);
    expect(await isInFile(_key), isFalse, reason: 'a check that was cleared');
    expect(store.isFresh('one.test'), isTrue);

    solve('port.test', 'http://addon.one.test:8080/$_key?q=$_key#$_key');
    expect(await isInFile(_key), isFalse, reason: 'on a port of its own');
    expect(
      store['port.test']!.checkUrl == 'http://addon.one.test:8080/',
      isTrue,
      reason: 'port.test',
    );

    solve('two.test', 'https://addon.two.test/x');
    expect(
      store['two.test']!.checkUrl == 'https://addon.two.test/x',
      isTrue,
      reason: 'two.test',
    );
  });

  group('a check that a redirect led to on another host', () {
    test('loses the address that came along, however it is written '
        'there', () async {
      const setup = '{"lang":"en","key":"$_key"}';
      final written = Uri.encodeComponent(setup);
      final addon = 'https://addon.one.test/$written/manifest.json?k=$_key-2';
      solve('path.test', 'https://path.test/v2/$written/stream/movie/tt1.json');
      solve('less.test', 'https://less.test/{"lang":"en","key":"$_key"}/x');
      solve('query.test', 'https://query.test/movie/tt1.json?k=$_key-2');
      solve(
        'inside.test',
        'https://inside.test/check?back=${Uri.encodeComponent(addon)}',
      );
      solve('other.test', 'https://other.test/%7Bmade%7D/%zz/x?k=2');
      await store.forgetAddress(addon);

      expect(file.readAsStringSync().contains(_key), isFalse);
      // What came along in a query was never filed.
      for (final (site, left) in [
        ('path', null),
        ('less', null),
        ('query', 'https://query.test/movie/tt1.json'),
        ('inside', 'https://inside.test/check'),
      ]) {
        expect(store['$site.test']!.checkUrl == left, isTrue, reason: site);
        expect(store.isFresh('$site.test'), isTrue, reason: site);
      }
      expect(store['other.test']!.checkUrl == null, isFalse, reason: 'other');

      store.recordCheck('late.test', 'https://late.test/$written/x.json');
      expect(
        store['late.test']!.checkUrl == 'https://late.test/',
        isTrue,
        reason: 'one that was under way',
      );
    });

    test('keeps its own when the add-on has neither a path nor a '
        'query', () async {
      solve('two.test', 'https://two.test/movie/x.json?k=1');
      solve('one.test', 'https://addon.one.test/movie/x.json');
      await store.forgetAddress('https://addon.one.test/manifest.json');
      expect(store['two.test']!.checkUrl == null, isFalse, reason: 'two.test');
      expect(store['one.test']!.checkUrl == null, isTrue, reason: 'one.test');
    });

    test('loses a short path whole, and keeps what only has a part of '
        'it', () async {
      solve('whole.test', 'https://whole.test/a1/b2/x.json');
      solve('part.test', 'https://part.test/a1/x.json');
      await store.forgetAddress('https://addon.one.test/a1/b2/manifest.json');
      expect(store['whole.test']!.checkUrl == null, isTrue, reason: 'whole');
      expect(store['part.test']!.checkUrl == null, isFalse, reason: 'part');
    });
  });

  test(
    'a page of another site keeps its address when it only has a word of the '
    "add-on's, and loses it with the key",
    () async {
      final kept = {
        'word.test': 'https://word.test/search',
        'inner.test': 'https://inner.test/films-search/quality-list',
        'more.test': 'https://more.test/quality/ab12cd34ef56/x',
      };
      const key = 'ab12cd34ef';
      final lost = {'segment.test': 'https://segment.test/x/$key/y'};
      for (final MapEntry(key: site, value: url) in {
        ...kept,
        ...lost,
      }.entries) {
        solve(site, url);
      }
      await store.forgetAddress(
        'https://addon.one.test/quality=movies%7Ckey=$key/manifest.json',
      );
      await store.forgetAddress('https://addon.two.test/search/manifest.json');
      for (final MapEntry(key: site, value: url) in kept.entries) {
        expect(store[site]!.checkUrl == url, isTrue, reason: site);
      }
      for (final site in lost.keys) {
        expect(store[site]!.checkUrl == null, isTrue, reason: site);
      }
      // The same for a check that is met later.
      store.recordCheck(
        'value.test',
        'https://value.test/x?token=$key&lang=en',
      );
      expect(
        store['value.test']!.checkUrl == 'https://value.test/',
        isTrue,
        reason: 'value.test',
      );
      for (final (site, met, filed) in const [
        (
          'late.test',
          'https://late.test/search/movies',
          'https://late.test/search/movies',
        ),
        // A word of the add-on's in the query tells nothing either.
        (
          'asked.test',
          'https://asked.test/search?q=movies',
          'https://asked.test/search',
        ),
      ]) {
        store.recordCheck(site, met);
        expect(store[site]!.checkUrl == filed, isTrue, reason: site);
      }
    },
  );

  group('a file that can not be written', () {
    late File temp;

    Future<void> forget({bool stays = false}) => IOOverrides.runZoned(
      () async {
        // The store asks for its files as it saves.
        final full = ClearanceStore(file: File(file.path), clock: () => time);
        await full.forgetAddress(_addon);
      },
      createFile: (path) =>
          _FullFile(Zone.root.run(() => File(path)), stays: stays),
    );

    setUp(() async {
      temp = File('${file.path}.tmp');
      solve('one.test', _address);
      await store.flush();
      // As a save leaves it that was cut off.
      file.copySync(temp.path);
    });

    test('is deleted, and what lies beside it', () async {
      await forget();
      expect(file.existsSync(), isFalse, reason: 'the file');
      expect(temp.existsSync(), isFalse, reason: 'the one beside it');
    });

    test('nor deleted is said, so that the add-on stays', () async {
      Object? error;
      try {
        await forget(stays: true);
      } on Object catch (e) {
        error = e;
      }
      expect(error is FileSystemException, isTrue);
      expect('$error'.contains(_key), isFalse, reason: 'its text');
    });
  });
}

/// The preview app with a remote control for its downloads (plan 5B, §8): the
/// device round starts, stops and checks real ones from outside, and can kill
/// the app in between, which no test inside of it could.
///
/// It is no test and has no expectations: `tool/library/downloads_round.py` has
/// them. The app itself is the one that people get. The control answers on the
/// loopback at port 18491 (or DOWNLOADS_REMOTE_PORT), in JSON, and says no link:
///
/// * `/state`: each download, as its row says, and how far it is now
/// * `/start?i=3&mb=40&site=10.0.2.2:18487`: starts the film number 3
/// * `/start?i=3&list=A/a.m3u8&site=…`: the same with a stream of that site
/// * `/order?i=3&do=pause`, `resume`, `retry`, `cancel` or `delete`
/// * `/check?i=3&mb=40`: whether the file of that film is right, to the byte
/// * `/sum?i=3`: the SHA-256 of the file, and what lies beside it
/// * `/open?tab=downloads`: shows Library
/// * `/set?folder=/Volumes/x&parallel=3&connections=8&sound=hi&language=kn`: as the
///   rows in Settings do; without a value a thing is as usual again
/// * `/who`: since when this one answers. A second screen of the app takes over
///   once the first one has ended
/// * `/library`: the bookmarks, the history and the downloads as Library lists
///   them, for the update from v2 (`.superpowers/sdd/5b/v2-update/`)
///
/// ```sh
/// flutter build apk --profile --flavor preview \
///     --target integration_test/library/downloads_remote.dart
/// ```
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha1, sha256;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:sky_core/sky_core.dart'
    show LibraryTab, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:sky_data/sky_data.dart' show DownloadFile, PrefKeys;
import 'package:sky_downloads/testing.dart' show SeedFilm;
import 'package:skystream/app/bootstrap/bootstrap.dart' show bootstrap;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, downloadRecordStoreProvider, preferencesProvider;
import 'package:skystream/common/downloads/download_folder.dart'
    show FolderAnswer, downloadFolderProvider;
import 'package:skystream/common/downloads/download_ticks.dart'
    show downloadTicksProvider;
import 'package:skystream/common/downloads/saved_files.dart'
    show savedFilesProvider;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/library/application/library_bookmarks.dart'
    show libraryBookmarksProvider;
import 'package:skystream/features/library/application/library_history.dart'
    show libraryHistoryProvider;

const int _port = int.fromEnvironment(
  'DOWNLOADS_REMOTE_PORT',
  defaultValue: 18491,
);

Future<void> main() async {
  await bootstrap();
  final server = await _bind();
  final since = DateTime.now().millisecondsSinceEpoch;
  await for (final request in server) {
    final asked = request.uri.queryParameters;
    Object? answer;
    try {
      answer = request.uri.path == '/who'
          ? {'since': since}
          : await _Remote(await _container()).answer(request.uri.path, asked);
    } on Object catch (error) {
      // Its text could hold an address.
      answer = {'error': '${error.runtimeType}'};
    }
    request.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer));
    await request.response.close();
  }
}

/// The first free place of a few. A screen that has ended in the same process can
/// hold its own for long: what a dead isolate had open closes with the next
/// collection. The tool asks all of them, and takes the newest.
Future<HttpServer> _bind() async {
  while (true) {
    for (var port = _port; port < _port + 8; port++) {
      try {
        return await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      } on SocketException {
        // Taken.
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

/// The app's own, once its data can be read.
Future<ProviderContainer> _container() async {
  while (true) {
    ProviderContainer? found;
    void look(Element element) {
      if (found != null) return;
      if (element.widget case UncontrolledProviderScope(:final container)) {
        found = container;
      }
      element.visitChildElements(look);
    }

    WidgetsBinding.instance.rootElement?.visitChildElements(look);
    if (found case final container?) {
      await container.read(dataReadyProvider.future);
      return container;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

final class _Remote {
  _Remote(this._app);

  final ProviderContainer _app;

  TitleDownloads get _downloads => _app.read(titleDownloadsProvider)!;

  static MultimediaItem _item(int number) => MultimediaItem(
    title: 'Round film $number',
    url: 'https://round.test/$number',
    posterUrl: '',
    provider: 'round',
    contentType: MultimediaContentType.movie,
  );

  Future<Object?> answer(String path, Map<String, String> asked) async {
    final number = int.tryParse(asked['i'] ?? '') ?? 0;
    final id = switch (asked['task']) {
      final task? => await _idOf(task),
      null => DownloadId.of(_item(number)),
    };
    switch (path) {
      case '/state':
        return _state();
      case '/start':
        final started = await _downloads.start(
          DownloadRequest(
            item: _item(number),
            link: StreamResult(
              url: switch (asked['list']) {
                final list? => 'http://${asked['site']}/files/$list',
                null =>
                  'http://${asked['site']}/film?i=$number&mb=${asked['mb']}',
              },
              source: 'round',
            ),
          ),
        );
        return {'started': started.name};
      case '/order':
        await switch (asked['do']) {
          'pause' => _downloads.pause(id),
          'resume' => _downloads.resume(id),
          'retry' => _downloads.retry(id),
          'cancel' => _downloads.cancel(id),
          'delete' => _downloads.delete(id),
          _ => throw ArgumentError('no such order'),
        };
        return {'done': asked['do']};
      case '/library':
        return _library();
      case '/check':
        return _check(number, int.parse(asked['mb']!) << 20);
      case '/sum':
        return _sum(number);
      case '/leave':
        return _leave(number);
      case '/left':
        final file = File(asked['path']!);
        return {'left': file.existsSync() && file.readAsStringSync() == _other};
      case '/set':
        return _set(asked);
      case '/open':
        _app
            .read(appNavigatorProvider)
            .openLibrary(LibraryTab.values.byName(asked['tab']!));
        return {'open': asked['tab']};
      default:
        return {'error': 'no such path'};
    }
  }

  Future<Map<String, Object?>> _set(Map<String, String> asked) async {
    final prefs = _app.read(preferencesProvider);
    if (asked['folder'] case final folder?) {
      final chosen = folder.isEmpty ? null : folder;
      if (chosen != null) {
        final answer = await _app.read(downloadFolderProvider).tryOut(chosen);
        if (answer != FolderAnswer.ready) return {'folder': answer.name};
      }
      await prefs.set(PrefKeys.downloadDirectory, chosen);
    }
    for (final (name, key) in const [
      ('parallel', PrefKeys.downloadConcurrency),
      ('connections', PrefKeys.downloadChunks),
    ]) {
      if (asked[name] case final number?) {
        await prefs.set(key, int.tryParse(number) ?? key.defaultValue);
      }
    }
    for (final (name, key) in const [
      ('sound', PrefKeys.playerAudioLanguage),
      ('language', PrefKeys.language),
    ]) {
      if (asked[name] case final language?) {
        await prefs.set(key, language.isEmpty ? null : language);
      }
    }
    return {'set': true};
  }

  Future<List<Map<String, Object?>>> _state() async {
    final rows = await _app.read(downloadRecordStoreProvider).watchList().first;
    final ticks = _app.read(downloadTicksProvider);
    return [
      for (final row in rows)
        {
          'i': int.tryParse(row.title.split(' ').last),
          'phase': row.phase?.name,
          'problem': row.problem?.name,
          'received': row.receivedBytes,
          'total': row.totalBytes,
          'guess': row.isSizeGuess,
          // The row hears of a new phase only, and this is what a screen shows.
          'now': ticks[row.taskId]?.bytes,
        },
    ];
  }

  /// The download with the row [task], as a title page names it.
  Future<DownloadId> _idOf(String task) async {
    final record = await _app.read(downloadRecordStoreProvider).record(task);
    return DownloadId.of(record!.title.toItem(), record.episode?.toEpisode());
  }

  /// Library's lists ask the store only while somebody looks.
  Future<Map<String, Object?>> _library() async {
    final looks = [
      _app.listen(libraryBookmarksProvider, (_, _) {}),
      _app.listen(libraryHistoryProvider, (_, _) {}),
    ];
    try {
      return await _lists();
    } finally {
      for (final look in looks) {
        look.close();
      }
    }
  }

  Future<Map<String, Object?>> _lists() async {
    final rows = await _app.read(downloadRecordStoreProvider).watchList().first;
    final waiting = {
      for (final row
          in await _app.read(downloadRecordStoreProvider).waitingForV2())
        row.taskId,
    };
    final bookmarks = await _app.read(libraryBookmarksProvider.future);
    final history = await _app.read(libraryHistoryProvider.future);
    return {
      'downloads': [
        for (final row in rows)
          {
            'task': row.taskId,
            'title': row.title,
            'phase': row.phase?.name,
            'problem': row.problem?.name,
            'received': row.receivedBytes,
            'total': row.totalBytes,
            'path': await _pathOf(row.file),
            'waitsForV2': waiting.contains(row.taskId),
          },
      ],
      'bookmarks': [
        for (final (:bookmark, progress: _) in bookmarks)
          {
            'title': bookmark.title,
            'at': _short(bookmark.url),
            'type': bookmark.contentType,
            'provider': bookmark.provider,
          },
      ],
      'history': [
        for (final (:entry, :isFinished) in history)
          {
            'title': entry.title,
            'at': _short(entry.titleUrl),
            'type': entry.contentType,
            'provider': entry.provider,
            'source': entry.source,
            'tmdbId': entry.tmdbId,
            'position': entry.positionMs,
            'duration': entry.durationMs,
            'season': entry.season,
            'episode': entry.episode,
            'timestamp': entry.updatedAtMs,
            'isFinished': isFinished,
          },
      ],
    };
  }

  static String _short(String address) => address.isEmpty
      ? ''
      : '${sha1.convert(utf8.encode(address))}'.substring(0, 12);

  /// Reads the whole file, a piece at a time.
  Future<Map<String, Object?>> _check(int number, int size) async {
    final rows = await _app.read(downloadRecordStoreProvider).watchList().first;
    final row = rows
        .where((row) => row.title == _item(number).title)
        .firstOrNull;
    final path = await _pathOf(row?.file);
    if (path == null) return {'file': 'none'};
    final file = File(path);
    if (!file.existsSync()) return {'file': 'missing'};
    final length = file.lengthSync();
    if (length != size) return {'file': 'length', 'length': length};
    final film = SeedFilm(number, size);
    final open = file.openSync();
    try {
      for (var at = 0; at < size;) {
        final bytes = await open.read(1 << 20);
        final wrong = film.firstWrong(at, bytes);
        if (wrong != null) return {'file': 'wrong', 'at': wrong};
        at += bytes.length;
      }
    } finally {
      open.closeSync();
    }
    return {'file': 'right'};
  }

  /// For a stream, whose file no rule gives.
  Future<Map<String, Object?>> _sum(int number) async {
    final rows = await _app.read(downloadRecordStoreProvider).watchList().first;
    final row = rows
        .where((row) => row.title == _item(number).title)
        .firstOrNull;
    final path = await _pathOf(row?.file);
    if (path == null || !File(path).existsSync()) return {'file': 'missing'};
    return {
      'sha256': '${await sha256.bind(File(path).openRead()).first}',
      'length': File(path).lengthSync(),
      'beside': [
        await for (final it in File(path).parent.list())
          if (it is File && it.path != path)
            (it.path.split('/').last, it.lengthSync()).toString(),
      ],
    };
  }

  /// Puts somebody else's film where the film [number] is going to be, with
  /// another ending, as another device at the same folder would.
  Future<Map<String, Object?>> _leave(int number) async {
    final rows = await _app.read(downloadRecordStoreProvider).watchList().first;
    final row = rows
        .where((row) => row.title == _item(number).title)
        .firstOrNull;
    final target = await _pathOf(row?.file);
    if (target == null) return {'path': null};
    final file = File('$target.mkv');
    await file.parent.create(recursive: true);
    await file.writeAsString(_other);
    return {'path': file.path};
  }

  static const _other = "somebody else's film";

  Future<String?> _pathOf(DownloadFile? file) async {
    if (file == null) return null;
    final folders = await _app.read(savedFilesProvider).folders();
    return file.fullPath(documents: folders.documents);
  }
}

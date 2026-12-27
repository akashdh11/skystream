/// The file of an online subtitle, fetched by the search's own code: what comes
/// of an answer, and that nothing of its address is ever printed.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/core/network/dio_client_provider.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/data/subtitle_providers.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/subtitle_source_fault.dart';
import 'package:skystream/features/settings/settings.dart'
    show PlayerSettings, playerSettingsProvider;

const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// A result as SubDL gives it: the key stands in its address.
const _file = OnlineSubtitle(
  id: '1',
  name: 'The.Film.1080p',
  language: 'en',
  source: 'SubDL',
  downloadUrl: 'https://dl.example.test/subtitle/1.zip?api_key=abcdefghij-key',
);

/// A source of no key at all, such as an add-on.
class _Keyless extends SubtitleProvider {
  @override
  String get name => 'Add-on';

  @override
  String get idPrefix => 'addon';

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) async => const [];

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('subtitle_download');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(_paths, (_) async => folder.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(_paths, null);
      folder.deleteSync(recursive: true);
    });
  });
  tearDown(() => SubtitleSearch.debugProviders = null);

  /// What the download comes to: the path, null, or the fault.
  Future<Object?> fetch(
    ScriptedAnswer answer, {
    OnlineSubtitle file = _file,
    int? episode,
    double? frameRate,
    List<String>? printed,
  }) async {
    final dio = Dio()..httpClientAdapter = (ScriptedAdapter()..enqueue(answer));
    SubtitleSearch.debugProviders = [
      SubDLProvider(dio, apiKey: 'abcdefghij-key'),
      OpenSubtitlesProvider(dio, apiKey: 'abcdefghij-key'),
      _Keyless(),
    ];
    final container = ProviderContainer(
      overrides: [
        dioClientProvider.overrideWithValue(dio),
        playerSettingsProvider.overrideWithBuild(
          (_, _) => const PlayerSettings(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(subtitleSearchProvider, (_, _) {});
    final search = container.read(subtitleSearchProvider.notifier);
    return runZoned(
      () async {
        try {
          return await search.downloadAndPrepare(
            file,
            season: episode == null ? null : 1,
            episode: episode,
            frameRate: frameRate,
          );
        } on SubtitleSourceFault catch (fault) {
          return fault;
        }
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => printed?.add(line),
      ),
    );
  }

  ScriptedAnswer json(int status) =>
      ScriptedAnswer.json({'error': 'abcdefghij-key'}, status: status);
  final page = ScriptedAnswer.bytes(
    utf8.encode('<html>abcdefghij-key</html>'),
    status: 403,
    headers: {
      'content-type': ['text/html'],
    },
  );

  test(
    'a no to the key and a pause are told, whatever else fails is not',
    () async {
      for (final (answer, why) in [
        (json(401), const ServiceRefused(ServiceRefusal.key)),
        (json(429), const ServiceNotChecked(ServiceSilence.tooOften)),
        (page, null),
        (json(500), null),
        (ScriptedAnswer.error(DioExceptionType.connectionError), null),
        (ScriptedAnswer.bytes(const []), null),
      ]) {
        final end = await fetch(answer);
        expect(
          end is SubtitleSourceFault ? '${end.source}: ${end.why}' : end,
          why == null ? isNull : 'SubDL: $why',
        );
      }
    },
  );

  // Its file has an address of its own, which it is asked for first.
  test('OpenSubtitles asked for the address', () async {
    const file = OnlineSubtitle(
      id: '1',
      name: 'x',
      language: 'en',
      source: 'OpenSubtitles',
      downloadUrl: '',
      metadata: {'file_id': 1},
    );
    final printed = <String>[];
    for (final (answer, why) in [
      (json(406), const ServiceNotChecked(ServiceSilence.tooOften)),
      // No file was fetched yet: a second try may well get it.
      (json(500), null),
      (page, null),
    ]) {
      final end = await fetch(answer, file: file, printed: printed);
      expect(
        end is SubtitleSourceFault ? '${end.source}: ${end.why}' : end,
        why == null ? isNull : 'OpenSubtitles: $why',
      );
    }
    expect(printed, isNotEmpty);
    expect(printed.where((line) => line.contains('abcdefghij')), isEmpty);
  });

  test('a source without a key never has its key refused', () async {
    const file = OnlineSubtitle(
      id: '1',
      name: 'x',
      language: 'en',
      source: 'Add-on',
      downloadUrl: 'https://addon.example.test/1.srt',
    );
    expect(await fetch(json(401), file: file), isNull);
  });

  test('the subtitle comes out of its archive', () async {
    const text = '1\n00:00:01,000 --> 00:00:02,000\nHello\n';
    final zip = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.string('read me.txt', 'x'))
        ..addFile(ArchiveFile.string('The.Film.1080p.srt', text)),
    );
    final path = await fetch(ScriptedAnswer.bytes(zip));
    expect(File(path! as String).readAsStringSync(), text);
  });

  test('a file timed in frames is written as SubRip, at the rate of the film, '
      'however it comes', () async {
    const text = '{25}{50}Hello|there\n';
    const subRip = '1\n00:00:01,000 --> 00:00:02,000\nHello\nthere\n\n';
    final zip = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.string('read me.txt', 'x' * 4000))
        ..addFile(ArchiveFile.string('Film.sub', text)),
    );
    for (final (how, bytes) in [
      ('in an archive', zip),
      ('packed', const GZipEncoder().encodeBytes(utf8.encode(text))),
      ('as it is', utf8.encode(text)),
    ]) {
      final path = await fetch(ScriptedAnswer.bytes(bytes), frameRate: 25);
      expect(path, endsWith('.srt'), reason: how);
      expect(File(path! as String).readAsStringSync(), subRip, reason: how);
    }
  });

  test('a file that no second try makes readable is told as one', () async {
    // A VobSub: pictures, and a list of their times.
    final films = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.bytes('Film.sub', [0, 0, 1, 0xBA, 0x44, 0, 4]))
        ..addFile(ArchiveFile.string('Film.idx', '# VobSub index file, v7')),
    );
    final zeros = Uint8List(21 * 1024 * 1024);
    final tooLarge = ZipEncoder().encode(
      Archive()..addFile(ArchiveFile.bytes('Film.srt', zeros)),
    );
    final link = ArchiveFile.bytes('link', zeros)..mode = 0xa1ff;
    final withLink = ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.string('Film.srt', '1\n'))
        ..addFile(link),
    );
    // Each has to be unpacked to look at it.
    final notes = Archive();
    for (var i = 0; i < 5; i++) {
      notes.addFile(ArchiveFile.bytes('$i.txt', Uint8List(4500 * 1024)));
    }
    final manyNotes = ZipEncoder().encode(
      notes..addFile(ArchiveFile.string('Film.sub', '{25}{50}Hello')),
    );
    for (final (what, bytes) in [
      ('an archive without a subtitle we read', films),
      ('one with more to look at than a season', manyNotes),
      ('a RAR', utf8.encode('Rar!....')),
      // More than any subtitle comes to, in a few kilobytes.
      ('an archive made to fill the memory', tooLarge),
      ('one with a link made to', withLink),
      ('a file made to', const GZipEncoder().encodeBytes(zeros)),
    ]) {
      final end = await fetch(ScriptedAnswer.bytes(bytes));
      expect(
        end is SubtitleSourceFault ? '${end.source}: ${end.why}' : end,
        'SubDL: ${const ServiceNotChecked(ServiceSilence.unreadable)}',
        reason: what,
      );
    }
  });

  test('an archive of other episodes is told as one', () async {
    const text = '1\n00:00:01,000 --> 00:00:02,000\nHello\n';
    final pack = ScriptedAnswer.bytes(
      ZipEncoder().encode(
        Archive()
          ..addFile(ArchiveFile.string('Show.S01E01.srt', text))
          ..addFile(ArchiveFile.string('Show.S01E02.srt', text)),
      ),
    );
    expect(
      await fetch(pack, episode: 9),
      isA<SubtitleSourceFault>()
          .having((fault) => fault.source, 'source', 'SubDL')
          .having((fault) => fault.lacksEpisode, 'lacksEpisode', isTrue),
    );
    final path = await fetch(pack, episode: 2);
    expect(path, endsWith('Show.S01E02.srt'));
  });

  test('nothing of the address, the key or the answer is printed', () async {
    final printed = <String>[];
    for (final answer in [
      json(401),
      json(500),
      page,
      ScriptedAnswer.error(DioExceptionType.connectionError),
      ScriptedAnswer.bytes(utf8.encode('plain')),
    ]) {
      await fetch(answer, printed: printed);
    }
    expect(printed, isNotEmpty);
    for (final part in ['abcdefghij', 'api_key', 'dl.example.test']) {
      expect(printed.where((line) => line.contains(part)), isEmpty);
    }
  });
}

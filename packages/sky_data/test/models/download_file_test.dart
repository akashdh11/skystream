// Where a download's file is, and what a link says of itself. Every name and
// address here is made up.
import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/app_database.dart'
    show DownloadRecordsCompanion;
import 'package:sky_data/src/stores/download_record_store.dart'
    show downloadRecordRow;

/// Something no JSON can hold, whose own text is [text].
class _Odd {
  const _Odd(this.text);

  final String text;

  @override
  String toString() => text;
}

void main() {
  group('a file', () {
    test('inside Documents is kept relative to it, any other one whole', () {
      const documents = '/var/mobile/Containers/Data/Application/A1/Documents';
      DownloadFile at(String path) =>
          DownloadFile.at(path, documents: documents, context: p.posix);
      expect(
        at('$documents/Skystream/a.mp4'),
        const DownloadFile('Skystream/a.mp4', root: DownloadRoot.documents),
      );
      for (final path in [
        '/var/mobile/Containers/Data/Application/A1/Documents2/a.mp4',
        '/var/mobile/Containers/Data/Application/B2/Documents/a.mp4',
        '/private/films/a.mp4',
      ]) {
        expect(at(path), DownloadFile(path), reason: path);
      }
      expect(
        DownloadFile.at('/home/sample/a.mp4', context: p.posix),
        const DownloadFile('/home/sample/a.mp4'),
        reason: 'without a Documents folder',
      );
    });

    test('inside Documents is the same one after an update of the app, which '
        'gives it another container', () {
      const today = '/var/mobile/Containers/Data/Application/B2/Documents';
      for (final (path, now) in [
        // As v2.9.0 has stored a folder of the app's own.
        (
          '/private/var/mobile/Containers/Data/Application/A1/Documents/Films',
          '$today/Films',
        ),
        (
          '/var/mobile/Containers/Data/Application/A1/Documents/A/B/a.mp4',
          '$today/A/B/a.mp4',
        ),
        // Today's, which iOS spells in two ways.
        ('/private$today/Films', '$today/Films'),
        ('$today/Films', '$today/Films'),
        ('$today/Films/', '$today/Films'),
        // The folder itself.
        (today, today),
        ('$today/', today),
        ('/private/var/mobile/Containers/Data/Application/A1/Documents', today),
        (
          '/private/var/mobile/Containers/Data/Application/A1/Documents/',
          today,
        ),
        // A simulator's.
        (
          '/Users/me/Library/Developer/CoreSimulator/Devices/D1/data/Containers/'
              'Data/Application/A1/Documents/Films',
          '$today/Films',
        ),
      ]) {
        expect(inDocumentsOfToday(path, documents: today), now, reason: path);
      }
    });

    test('elsewhere is in no Documents of ours', () {
      const today = '/var/mobile/Containers/Data/Application/B2/Documents';
      for (final path in [
        // As the test files of the released v2.9.0 hold it.
        '/storage/emulated/0/Films',
        '/private/var/mobile/Containers/Shared/AppGroup/C3/'
            'File Provider Storage/Films',
        '/private/var/mobile/Library/Mobile Documents/'
            'com~apple~CloudDocs/Films',
        '/var/mobile/Containers/Data/Application/A1/Documents2/Films',
        '/var/mobile/Containers/Data/Application/A1/Library/Films',
        '$today/../Library/Films',
        '',
      ]) {
        expect(
          inDocumentsOfToday(path, documents: today),
          isNull,
          reason: path,
        );
      }
    });

    test('has one path, however it was written', () {
      expect(
        DownloadFile.at('/d//Skystream/./x/../a.mp4', context: p.posix),
        const DownloadFile('/d/Skystream/a.mp4'),
      );
      expect(
        DownloadFile.at('C:/Films/Skystream/a.mp4', context: p.windows),
        const DownloadFile(r'C:\Films\Skystream\a.mp4'),
      );
      expect(
        DownloadFile.at('/d/a//b.mp4', documents: '/d', context: p.posix),
        const DownloadFile('a/b.mp4', root: DownloadRoot.documents),
      );
    });
  });

  group('a link', () {
    test('gives back what it was made of', () {
      const data = {
        'url': 'https://cdn.example/1.mp4',
        'headers': {'Referer': 'https://series.example/'},
        'parts': [1, 2.5, true, null],
      };
      expect(DownloadLink(data).data, data);
      expect(DownloadLink(data), DownloadLink(Map.of(data)));
      expect(DownloadLink(data), isNot(DownloadLink(const {'url': 'x'})));
      // What is done to one reading of it is not done to it.
      final link = DownloadLink(data);
      (link.data['headers']! as Map<String, Object?>).clear();
      expect(link.data, data);
    });

    // A link holds cookies and tokens. In place of one stands a word that must
    // turn up nowhere, and a failure names the text it was in, not the text.
    test('shows nothing of what it holds, in no text and no error', () async {
      const hidden = 'NOBODY-SEES-THIS';
      final link = DownloadLink(const {
        'url': 'https://$hidden.example/$hidden/1.mp4',
        'headers': {hidden: hidden},
      });
      final record = DownloadRecord.of(
        taskId: 't',
        item: MultimediaItem(title: 'Sample Film', url: 'f', posterUrl: ''),
        createdAtMs: 1,
        phase: DownloadPhase.paused,
        link: link,
      );
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final store = DownloadRecordStore(db);
      await store.save(record);
      expect((await store.record('t'))!.link, link);

      final texts = <String, String>{};
      Future<void> errorOf(
        String what,
        FutureOr<Object?> Function() make,
      ) async {
        try {
          await make();
        } on Object catch (error, stackTrace) {
          texts[what] = '$error $stackTrace';
          return;
        }
        fail('$what does not fail');
      }

      final row = await db.select(db.downloadRecords).getSingle();
      texts.addAll({
        'the link': '$link',
        'a list of links': '${[link]}',
        'the record': '$record',
        'the record read back': '${await store.record('t')}',
        'all records': '${await store.all()}',
        'the list': '${await store.watchList().first}',
        'the row': '$row',
        'the row as a map': '${row.toJson()}',
        "the row's companion": '${row.toCompanion(false)}',
        "the record's companion": '${downloadRecordRow(record, 'hash')}',
        'a companion': '${DownloadRecordsCompanion(linkJson: Value(link))}',
      });

      await errorOf('a link as JSON', () => jsonEncode(link));
      await errorOf('a row as JSON', () => jsonEncode(row.toJson()));
      await errorOf("a row's own JSON", row.toJsonString);
      await errorOf(
        'a link of what JSON cannot hold',
        () => DownloadLink(const {hidden: _Odd(hidden)}),
      );
      await errorOf(
        'a link that is no number',
        () => DownloadLink(const {hidden: double.nan}),
      );
      // The encoder's own error has what it encoded until then in a field.
      for (final odd in [const _Odd(hidden), double.nan]) {
        expect(
          () => DownloadLink({'a': hidden, 'b': odd}),
          throwsArgumentError,
        );
      }
      await errorOf(
        'a problem that cannot be',
        () => DownloadRecord.of(
          taskId: 't',
          item: MultimediaItem(title: 'Sample Film', url: 'f', posterUrl: ''),
          createdAtMs: 1,
          phase: DownloadPhase.paused,
          problem: DownloadProblem.noSpace,
          link: link,
        ),
      );

      // Writes the database refuses.
      for (final write in ['INSERT', 'UPDATE']) {
        await db.customStatement(
          'CREATE TRIGGER no_$write BEFORE $write ON download_records '
          "BEGIN SELECT RAISE(ABORT, 'refused'); END",
        );
      }
      await errorOf('a save that fails', () => store.save(record));
      await errorOf('a setLink that fails', () => store.setLink('t', link));

      // A row that was cut off in the middle of its link.
      await db.customStatement('DROP TRIGGER no_UPDATE');
      await db.customStatement(
        'UPDATE download_records '
        'SET link_json = substr(link_json, 1, length(link_json) - 4)',
      );
      final cut = await db
          .customSelect('SELECT link_json FROM download_records')
          .getSingle();
      expect(cut.read<String>('link_json').contains(hidden), isTrue);
      expect((await store.record('t'))!.link == null, isTrue);
      texts['a damaged record'] = '${await store.record('t')}';
      texts['a damaged row'] =
          '${await db.select(db.downloadRecords).getSingle()}';

      for (final MapEntry(key: what, value: text) in texts.entries) {
        expect(text.contains(hidden), isFalse, reason: what);
        expect(text, isNotEmpty, reason: what);
      }
    });
  });
}

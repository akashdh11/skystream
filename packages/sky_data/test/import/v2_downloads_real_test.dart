// An Android phone's folders, on the disk of whoever runs this.
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/import/v2_download_join.dart';

import '../support/v2_downloads.dart';

// The files that v2's download package really leaves, and what the import makes
// of them (5A-R5).
//
// They were pulled off an Android 16 emulator, from an app that makes v2.9.0's
// own calls to the package: with the app open, killed, swiped away, updated and
// started again. Each file of `fixtures/v2_downloads/` is one such moment: the
// package's files and Android's preferences byte for byte, and the lengths and
// times of the films and parts that lay on the disk, which the test makes anew.
// Links, names and headers are made up. What each moment was, and what stands
// where, is in `phase-5/research/5-v2-package-files.md` of the revamp's plans.
//
// The moments that begin with `v20-` were made in the same way with 9.5.4, the
// package of v2.0.0, and with the calls of that version, which had neither a
// queue nor parts.

/// By moment: each download that had its title, and how its row stands.
const Map<String, Map<String, String>> _expected = {
  '01-complete': {'425899353': 'done of 3145917'},
  '02-complete-4-parts': {'1976623447': 'done of 6291731'},
  '02a-running-4-parts': {'1976623447': 'queued'},
  '02b-4-parts-one-slot': {'1497780764': 'queued'},
  '03-running-killed': {'4111276749': 'queued'},
  '03b-running-killed-later': {'4111276749': 'done of 12583213'},
  '04-waiting-killed': {
    '1814792769': 'queued',
    '3891350057': 'queued',
    '2107014628': 'queued',
    '658965367': 'queued',
  },
  '04b-waiting-killed-later': {
    '1814792769': 'done of 12583213',
    '3891350057': 'queued',
    '2107014628': 'queued',
    '658965367': 'queued',
  },
  '05-paused': {'2768976116': 'paused from 4440064'},
  '06-paused-4-parts': {'1478234047': 'paused'},
  '07-failed-403': {'1858872025': 'failed linkExpired'},
  '07a-403-waiting': {'1858872025': 'queued'},
  '08-not-found-404': {'3715181972': 'failed linkExpired'},
  '09-server-gone': {'1154232475': 'failed siteBusy'},
  '09a-server-gone-waiting': {'1154232475': 'queued from 2703360'},
  '09b-flight-mode': {
    '3857470938': 'queued from 2654208',
    '339218266': 'queued',
  },
  '10-cut-failed': {'4207311485': 'failed siteBusy'},
  '10a-cut-waiting': {'4207311485': 'queued from 3670194'},
  '10b-cut-no-ranges': {
    '4207311485': 'failed siteBusy',
    '4157575564': 'failed siteBusy',
  },
  '12a-before-the-cancels': {
    '1193877634': 'queued',
    '386823782': 'queued',
    '994867675': 'paused from 2637824',
  },
  '13-finished-while-gone': {
    '2638430525': 'done of 12583213',
    '2848658236': 'done of 5243051',
  },
  '13b-v2-opened-again': {
    '3641110187': 'done of 12583213',
    '1078036896': 'done of 5243051',
  },
  '14-404-while-gone': {'3486313218': 'failed linkExpired'},
  '14b-500-while-gone': {'299341603': 'queued'},
  '14c-cut-while-gone': {'955065804': 'queued from 3670194 of 7340389'},
  '15-paused-from-notification': {'4236699775': 'paused from 2670592'},
  '15b-cancelled-from-notification': {'1608531301': 'paused'},
  '16-big-film-paused': {'3892475364': 'paused from 2685'},
  '16a-big-film-killed': {'3892475364': 'queued'},
  // Its film is there, but cut short, before and after v2 called it complete.
  '17-killed-in-the-last-step': {'2871716491': 'queued'},
  '17b-v2-opened-again': {'2871716491': 'queued'},
  '18-0-killed': {
    '4035025919': 'queued',
    '3533291385': 'queued',
    '3931574144': 'queued',
    '4003832045': 'paused from 4210688',
  },
  '18-1-v2-opened-again': {
    '4035025919': 'done of 12583213',
    '3533291385': 'done of 5243051',
    '3931574144': 'done of 5244097',
    '4003832045': 'paused from 4210688',
  },
  '19-0-4-parts-killed': {'3536371921': 'queued'},
  '19-1-v2-opened-again': {'3536371921': 'done of 16777547'},
  // From here on v3 lay over v2, and was opened but for a6 and a9.
  'a1-3-opened': {
    '3080328848': 'done of 12583213',
    '52177111': 'queued',
    '3073739532': 'queued',
    '1360201777': 'paused from 3964928',
  },
  'a2-3-opened': {
    '2075892606': 'done of 12583213',
    '3890746208': 'queued',
    '3888816303': 'queued',
    '3739680100': 'paused from 3981312',
  },
  'a3-3-opened': {'660700915': 'queued of 16777547'},
  'a4-3-opened': {
    '3785561425': 'done of 12583213',
    '2009532296': 'queued',
    '3102645936': 'queued',
    '774242464': 'paused from 3932160',
  },
  'a5-3-opened': {
    '3363077834': 'queued of 12583213',
    '1437386647': 'queued',
    '2571868044': 'queued',
    '2891633249': 'paused from 3985632',
  },
  'a6-2-network-back': {'2319259487': 'done of 6292039'},
  'a7-2-resumed': {
    '786020850': 'done of 12583213',
    '3472314163': 'done of 5243051',
    '3838649186': 'done of 5244097',
    '1611781279': 'done of 8388899',
  },
  'a9-1-later': {'3465326964': 'queued'},
  'c-without-access': {'3183110045': 'done of 3145917'},
  'v20-01-complete': {'3644478484': 'done of 3145917'},
  'v20-03-running-killed': {'424318440': 'queued'},
  'v20-03b-running-killed-later': {'424318440': 'done of 12583213'},
  'v20-04-four-killed': {
    '4259717269': 'queued',
    '2114750498': 'queued',
    '3832579111': 'queued',
    '1494269539': 'queued',
  },
  'v20-04b-four-v2-opened-again': {
    '4259717269': 'queued',
    '2114750498': 'queued',
    '3832579111': 'queued',
    '1494269539': 'queued',
  },
  'v20-05-paused': {'2758328238': 'paused from 4475712'},
  'v20-07-failed-403': {'1596194124': 'failed linkExpired'},
  'v20-07a-403-waiting': {'1596194124': 'queued'},
  'v20-09-server-gone': {'2636924495': 'failed siteBusy'},
  'v20-09a-server-gone-waiting': {'2636924495': 'queued from 2785280'},
  'v20-10-cut-failed': {'2745595027': 'failed siteBusy'},
  'v20-10a-cut-waiting': {'2745595027': 'queued from 3670194'},
  'v20-10b-cut-no-ranges': {
    '2745595027': 'failed siteBusy',
    '1034522353': 'failed siteBusy',
  },
  'v20-13b-again-0-swiped-away': {
    '507302990': 'queued of 12583213',
    '2146981065': 'done of 5243051',
  },
  'v20-13b-again': {
    '507302990': 'done of 12583213',
    '2146981065': 'done of 5243051',
  },
  'v20-13b-v2-opened-again': {
    '507302990': 'done of 12583213',
    '2146981065': 'done of 5243051',
  },
  // Paused before a byte of the second try had come.
  'v20-16-big-film-paused': {'2200827238': 'paused'},
  'v20-16a-big-film-killed': {'2200827238': 'queued'},
};

String _textOf(DownloadRecord row) => [
  row.phase?.name ?? 'no phase',
  ?row.problem?.name,
  // Of a finished one all of it has come.
  if (row.receivedBytes case final received
      when received !=
          (row.phase == DownloadPhase.done ? row.totalBytes : null))
    'from $received',
  if (row.totalBytes case final total?) 'of $total',
].join(' ');

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('v2_real_'));
  tearDown(() => root.deleteSync(recursive: true));

  String data() => p.join(root.path, 'dev.spike.dl');
  String download() => p.join(root.path, 'Download');
  V2DownloadFolders folders() =>
      androidFolders(data: data(), downloads: [download()]);

  /// Puts the moment [name] on the disk, below [root] in place of the phone's
  /// own folders, and returns what lies there of films and parts.
  Map<String, V2File> lay(String name) {
    final json = jsonDecode(
      File('test/fixtures/v2_downloads/$name.json').readAsStringSync(),
    ) as Map<String, Object?>;
    String here(String text) => text
        .replaceAll('/data/user/0/dev.spike.dl', data())
        .replaceAll('storage/emulated/0/Download', download().substring(1));
    for (final MapEntry(key: path, value: text)
        in (json['files']! as Map<String, Object?>).entries) {
      File(p.join(data(), path))
        ..createSync(recursive: true)
        ..writeAsStringSync(here(text! as String));
    }
    Directory(download()).createSync();
    Directory(p.join(data(), 'cache')).createSync();
    final disk = <String, V2File>{};
    for (final MapEntry(key: path, value: file)
        in (json['disk']! as Map<String, Object?>).entries) {
      final [length, modifiedMs] = (file! as List<Object?>).cast<int>();
      final place = p.join(data(), here(path));
      v2File(place, length: length, modifiedMs: modifiedMs);
      disk[place] = (length: length, modifiedMs: modifiedMs);
    }
    return disk;
  }

  /// What the import makes of the disk as it is, with the titles of [titled].
  ({V2Joined joined, int unreadable, Map<String, V2TaskRecord> records}) read(
    Iterable<String> titled,
  ) {
    final files = V2DownloadFiles(folders()).read();
    return (
      joined: joinV2Downloads(
        titles: [
          for (final id in titled)
            v2Film(
              id,
              film: p.basename(p.dirname(files.records[id]!.task.path)),
              added: files.records[id]!.task.startedAtMs + 5,
            ),
        ],
        records: files.records,
        look: files.look,
      ),
      unreadable: files.unreadable + files.look.unreadable,
      records: files.records,
    );
  }

  Map<String, String> textsOf(V2Joined joined) => {
    for (final row in joined.rows) row.taskId: _textOf(row),
  };

  for (final MapEntry(key: name, value: expected) in _expected.entries) {
    test(name, () {
      final disk = lay(name);
      final (:joined, :unreadable, :records) = read(expected.keys);
      expect(textsOf(joined), expected);
      expect(joined.leftOut, isEmpty);
      expect(unreadable, 0);
      for (final row in joined.rows) {
        final task = records[row.taskId]!.task;
        expect(row.file, DownloadFile(task.path));
        if (row.phase == DownloadPhase.done) {
          expect(row.finishedAtMs, disk[task.path]!.modifiedMs);
          expect(row.link, isNull);
        } else {
          // The task as the package wrote it, and nothing that isn't known.
          final link = row.link!.data['v2']! as Map<String, Object?>;
          expect(link['task'], task.json);
          expect(task.json.keys, containsAll(['url', 'headers', 'filename']));
          expect(link['start'], row.receivedBytes);
          expect(link['part'], anyOf(isNull, isIn(disk.keys)));
          // An empty part is no place to go on from. It is named all the same:
          // whoever takes the row over clears it away.
          final part = link['part'];
          expect(
            part == null || disk[part]!.length == 0,
            row.receivedBytes == null,
          );
        }
      }
    });
  }

  // The look that Library takes at those that weren't done (5A-R4).
  group('the later look', () {
    /// The rows that wait among [rows], as the store gives them.
    List<V2Waiting> waitingOf(List<DownloadRecord> rows) => [
      for (final row in rows)
        if (row.link case final link?)
          (
            taskId: row.taskId,
            link: link,
            hasFailed: row.phase == DownloadPhase.failed,
          ),
    ];

    Map<String, int> arrivals(List<DownloadRecord> rows) => {
      for (final arrival in v2ArrivalsAmong(
        waitingOf(rows),
        files: V2DownloadFiles(folders()),
        finished: [
          for (final row in rows)
            if (row.phase == DownloadPhase.done)
              (taskId: row.taskId, file: row.file!, atMs: row.finishedAtMs),
        ],
      ))
        arrival.taskId: arrival.bytes,
    };

    test('finds nothing that the import has not just found', () {
      for (final MapEntry(key: name, value: expected) in _expected.entries) {
        lay(name);
        final rows = read(expected.keys).joined.rows;
        expect(arrivals(rows), isEmpty, reason: name);
        for (final folder in root.listSync()) {
          folder.deleteSync(recursive: true);
        }
      }
    });

    for (final (before, after, arrived) in [
      (
        '03-running-killed',
        '03b-running-killed-later',
        {'4111276749': 12583213},
      ),
      (
        '04-waiting-killed',
        '04b-waiting-killed-later',
        {'1814792769': 12583213},
      ),
      (
        '18-0-killed',
        '18-1-v2-opened-again',
        {'4035025919': 12583213, '3533291385': 5243051, '3931574144': 5244097},
      ),
      (
        'v20-03-running-killed',
        'v20-03b-running-killed-later',
        {'424318440': 12583213},
      ),
      ('v20-13b-again-0-swiped-away', 'v20-13b-again', {'507302990': 12583213}),
      // In parts: only v2 could have joined them.
      ('02a-running-4-parts', '02a-running-4-parts', <String, int>{}),
      ('17-killed-in-the-last-step', '17b-v2-opened-again', <String, int>{}),
    ]) {
      test('finds what the system has fetched since: $before', () {
        lay(before);
        final rows = read(_expected[before]!.keys).joined.rows;
        lay(after);
        expect(arrivals(rows), arrived);
      });
    }
  });

  test('one film that failed and was started again is one row, before and '
      'after v2 called both complete', () {
    for (final name in [
      '11a-failed-then-complete',
      '11b-after-the-next-start',
    ]) {
      lay(name);
      final (:joined, :records, unreadable: _) = read([
        '868829558',
        '596943927',
      ]);
      expect(records['868829558']!.status.isFailure, name.startsWith('11a'));
      expect(textsOf(joined), {'596943927': 'done of 2097593'}, reason: name);
      expect(joined.leftOut, {'another row has the same download': 1});
    }
  });

  test('those that a person cancelled in v2 have no title any more, and no '
      'row', () {
    lay('12-cancelled');
    final joined = read([]).joined;
    expect(joined.rows, isEmpty);
    expect(joined.withoutTitle, 2);
    // With their titles it was the system that ended them.
    final kept = read(['386823782', '994867675']).joined;
    expect(textsOf(kept), {'386823782': 'paused', '994867675': 'paused'});
  });

  test('an empty file of the package, which its own cancel made, is counted '
      'and passed over', () {
    lay('d5-paused-parts-1-after');
    final (:joined, :unreadable, records: _) = read(['4058116476']);
    expect(textsOf(joined), {'4058116476': 'paused'});
    expect(unreadable, 1);
  });

  test('without their titles the finished ones still come over, by their '
      'names', () {
    lay('18-1-v2-opened-again');
    final joined = read(['4003832045']).joined;
    expect(textsOf(joined), _expected['18-1-v2-opened-again']);
    expect(
      {for (final row in joined.rows) row.title.title},
      {'Sample Paused', 'Sample Film', 'Sample Second', 'Sample Third'},
    );
  });

  test('the preferences count the same while Android keeps the old ones '
      'beside new ones it is writing', () {
    for (final name in ['13-finished-while-gone', '14c-cut-while-gone']) {
      lay(name);
      final file = File(folders().preferences!);
      file.renameSync('${file.path}.bak');
      file.writeAsStringSync('<?xml version');
      final expected = _expected[name]!;
      expect(textsOf(read(expected.keys).joined), expected, reason: name);
      Directory(data()).deleteSync(recursive: true);
      Directory(download()).deleteSync(recursive: true);
    }
  });
}

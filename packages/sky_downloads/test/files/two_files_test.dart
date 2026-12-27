// recipe.json and journal.json: what stands in them, and what happens when it
// isn't what should stand there.

import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

import '../support/examples.dart';

Uint8List _bytes(Object? json) => utf8.encode(jsonEncode(json));

Map<String, Object?> _plainOf(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;

final _journals = <Journal>[
  const Journal(),
  const Journal().sized(9).having(ByteRanges.none.add(0, 3).add(5, 9)),
  const Journal()
      .withRanges(true)
      .withTries(4)
      .startedOver()
      .waiting(WaitReason.busy, next: DateTime.utc(2026, 12, 22, 3)),
  const Journal().withRanges(false).waiting(WaitReason.noNetwork),
  const Journal().broughtBy('0123456789abcdef').withRestarts(2),
  const Journal().paused(),
  const Journal().paused(PausedBy.notification),
  const Journal().withBegun(2),
  for (final reason in StopReason.values) const Journal().stopped(reason),
  const Journal()
      .sized(5000000000)
      .having(ByteRanges.none.add(0, 5000000000))
      .named('$films/A title/A title.mkv')
      .done(),
];

void main() {
  group('recipe.json', () {
    test('is read as it was written', () {
      final recipe = recipeOf('v3-a', title: 'शोले 🎬', size: 5000000000);
      final read = Recipe.read(recipe.toBytes());
      expect((read as FileFound<Recipe>).value, recipe);
      expect(_plainOf(recipe.toBytes())['version'], 1);
    });

    test('says how much another downloader has left, when it has', () {
      final recipe = recipeOf('v3-a', there: 4096);
      final read = Recipe.read(recipe.toBytes());
      expect((read as FileFound<Recipe>).value.there, 4096);
      expect(recipeOf('v3-a').there, 0);
      expect(_plainOf(recipeOf('v3-a').toBytes()), isNot(contains('there')));
    });

    test('marks its link without showing it', () {
      final mark = recipeOf('v3-a').linkMark;
      expect(mark, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(recipeOf('v3-b', title: 'Another').linkMark, mark);
      expect(
        recipeOf('v3-a', address: 'https://films.example/a?token=2').linkMark,
        isNot(mark),
      );
      // The same on each start and in each isolate, so it can be written down.
      expect(
        recipeOf('v3-a', address: 'https://films.example/a').linkMark,
        'b6c9df171c5770d1',
      );
    });

    test('goes only where the engine may write', () {
      final right = recipeOf('v3-a').toPlain();
      for (final (field, wrong) in <(String, Object?)>[
        ('id', '../v3-a'),
        ('id', 'v3-A'),
        ('id', ''),
        ('id', 'v3-b'),
        ('target', '/drive/elsewhere/A title'),
        ('target', '$films/../elsewhere'),
        ('target', '$films/A title/../../elsewhere'),
        ('target', films),
        ('target', 'A title'),
        ('part', '$films/v3-a.part'),
        ('part', '$films/.parts/$installation/../../../v3-a.part'),
        ('part', '.parts/$installation/v3-a.part'),
        ('size', -1),
      ]) {
        final plain = {'version': 1, ...right, field: wrong};
        expect(
          Recipe.read(_bytes(plain)),
          isA<FileBroken<Recipe>>(),
          reason: '$field: $wrong',
        );
        expect(
          () => Recipe(
            id: plain['id']! as String,
            added: DateTime.utc(2026),
            address: 'https://films.example/a',
            site: 'films.example',
            target: plain['target']! as String,
            part: plain['part']! as String,
            size: plain['size'] as int?,
          ),
          throwsArgumentError,
          reason: '$field: $wrong',
        );
      }
    });

    test('says where its part lies, on Windows too', () {
      expect(recipeOf('v3-a').place, (
        folder: films,
        installation: installation,
        id: 'v3-a',
      ));
      const place = (folder: r'D:\Skystream', installation: 'app-1', id: 'v3');
      final path = partPath(place, context: p.windows);
      expect(path, r'D:\Skystream\.parts\app-1\v3.part');
      expect(partPlaceOf(path, context: p.windows), place);
    });
  });

  group('journal.json', () {
    test('is read as it was written', () {
      for (final journal in _journals) {
        final read = Journal.read(journal.toBytes());
        expect((read as FileFound<Journal>).value, journal);
        final back = read.value;
        expect(
          (back.size, back.have, back.ranges, back.phase, back.file),
          (
            journal.size,
            journal.have,
            journal.ranges,
            journal.phase,
            journal.file,
          ),
        );
        expect(
          (back.waitsFor, back.pausedBy, back.stoppedBy, back.next),
          (journal.waitsFor, journal.pausedBy, journal.stoppedBy, journal.next),
        );
        expect(back.begun, journal.begun);
        expect((back.tries, back.restarts), (journal.tries, journal.restarts));
      }
      expect(_journals.toSet(), hasLength(_journals.length));
    });

    test('an answer changes with its reason', () {
      final waiting = _journals[2];
      expect(waiting.waitsFor, WaitReason.busy);
      final going = waiting.going();
      expect((going.waitsFor, going.next, going.tries), (null, null, 4));
      expect(waiting.stopped(StopReason.busy).stoppedBy, StopReason.busy);
      final paused = waiting.paused(PausedBy.notification);
      expect(paused.pausedBy, PausedBy.notification);
      expect(paused.withTries(0).pausedBy, PausedBy.notification);
      expect(paused.going().pausedBy, isNull);
    });

    test('that says nothing of who paused it was paused by an order', () {
      final plain = {..._plainOf(const Journal().paused().toBytes())}
        ..remove('by');
      final read = Journal.read(_bytes(plain)) as FileFound<Journal>;
      expect(read.value, const Journal().paused());
      expect(read.value.pausedBy, PausedBy.order);
    });

    test('counts how often it was begun until the film is done', () {
      final begun = const Journal()
          .named('/f')
          .sized(9)
          .having(ByteRanges.none.add(0, 9))
          .withBegun(2);
      expect(begun.paused().begun, 2);
      expect(begun.done().begun, 0);
      expect(_plainOf(const Journal().toBytes()), isNot(contains('begun')));
    });

    test('is never done without its bytes and its file', () {
      const none = Journal();
      final all = ByteRanges.none.add(0, 9);
      expect(none.done, throwsStateError);
      expect(none.sized(9).having(all).done, throwsStateError);
      expect(none.named('/f').having(all).done, throwsStateError);
      expect(
        none.named('/f').sized(9).having(all.cutBackTo(8)).done,
        throwsStateError,
      );
      expect(none.named('/f').sized(0).done, throwsStateError);
      final done = none.named('/f').sized(9).having(all).done();
      expect(() => done.having(all.cutBackTo(8)), throwsStateError);
      // Nor does one say so that was written by somebody else.
      for (final (field, wrong) in <(String, Object?)>[
        ('have', <Object?>[]),
        (
          'have',
          [
            [0, 4],
            [5, 9],
          ],
        ),
        ('size', 10),
        ('size', null),
        ('file', null),
      ]) {
        expect(
          Journal.read(_bytes({..._plainOf(done.toBytes()), field: wrong})),
          isA<FileBroken<Journal>>(),
          reason: '$field: $wrong',
        );
      }
    });

    test('has no byte behind the end of its film', () {
      final journal = const Journal().having(ByteRanges.none.add(0, 9));
      expect(() => journal.sized(8), throwsStateError);
      expect(
        Journal.read(_bytes({..._plainOf(journal.toBytes()), 'size': 8})),
        isA<FileBroken<Journal>>(),
      );
    });
  });

  group('either file', () {
    final files = <(String, Uint8List, FileRead<Object> Function(Uint8List?))>[
      ('recipe', recipeOf('v3-a').toBytes(), Recipe.read),
      for (final journal in _journals)
        ('$journal', journal.toBytes(), Journal.read),
    ];

    test('is broken wherever it is cut off, and never something else', () {
      for (final (name, bytes, read) in files) {
        for (var length = 0; length < bytes.length; length++) {
          expect(
            read(Uint8List.sublistView(bytes, 0, length)),
            isA<FileBroken<Object>>(),
            reason: '$name after $length bytes',
          );
          // A drive that lost the end, and has zeros there.
          final zeros = Uint8List(bytes.length)..setRange(0, length, bytes);
          expect(read(zeros), isA<FileBroken<Object>>());
        }
        expect(read(bytes), isA<FileFound<Object>>());
      }
    });

    test('is missing, broken or newer, and each is something else', () {
      for (final (_, bytes, read) in files) {
        final plain = _plainOf(bytes);
        expect(read(null), isA<FileMissing<Object>>());
        expect(
          read(_bytes({...plain, 'version': 2})),
          isA<FileNewer<Object>>(),
        );
        // A newer one may say anything else.
        expect(read(_bytes({'version': 7})), isA<FileNewer<Object>>());
        for (final wrong in <Object?>[
          null,
          7,
          'text',
          <Object?>[],
          <String, Object?>{},
          {...plain}..remove('version'),
          {...plain, 'version': 0},
          {...plain, 'version': '1'},
          {'version': 1},
        ]) {
          expect(
            read(_bytes(wrong)),
            isA<FileBroken<Object>>(),
            reason: '$wrong',
          );
        }
        expect(
          read(Uint8List.fromList([0xff, 0xfe, 0x7b])),
          isA<FileBroken<Object>>(),
        );
      }
    });

    test('is broken when one of its fields is of another kind', () {
      for (final (name, bytes, read) in files) {
        final plain = _plainOf(bytes);
        for (final field in plain.keys) {
          expect(
            read(
              _bytes({
                ...plain,
                field: const <String, Object?>{'a': 1},
              }),
            ),
            isA<FileBroken<Object>>(),
            reason: '$name: $field',
          );
        }
      }
    });

    test('ignores a field that it does not know', () {
      for (final (_, bytes, read) in files) {
        final read1 = read(_bytes({..._plainOf(bytes), 'later': 1}));
        final read2 = read(bytes);
        expect(
          (read1 as FileFound<Object>).value,
          (read2 as FileFound<Object>).value,
        );
      }
    });
  });
}

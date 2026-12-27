// What a stream keeps on the disk beside its part (plan 5D, R8): `parts.json`,
// `places`, and its entry in the journal.
import 'dart:convert';
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/examples.dart';

StreamParts _parts({
  int count = 3,
  bool isMp4 = false,
  bool hasRanges = false,
  int? bandwidth = 5000,
  Duration time = const Duration(seconds: 6),
  Duration gap = Duration.zero,
  String link = 'a mark',
  List<StreamSound> sounds = const [],
}) {
  final start = Uint8List(16)..[15] = 9;
  final lock = HlsLock.key(Uri.parse('https://films.example/key?t=1'), start);
  final head = HlsHead(
    Uri.parse('https://films.example/head.mp4'),
    range: (from: 10, length: 700),
    lock: lock,
  );
  return StreamParts(
    link: link,
    picture: HlsMedia(
      parts: [
        for (var k = 0; k < count; k++)
          HlsPart(
            Uri.parse('https://films.example/a/part$k.ts?t=$k'),
            time: time,
            gap: k == 1 ? gap : Duration.zero,
            isAfterBreak: k == 1,
            head: isMp4 ? head : null,
            lock: k == 2 ? lock : null,
            range: k == 0 || hasRanges ? (from: 5, length: 100 + k) : null,
          ),
      ],
      isWhole: true,
    ),
    sounds: sounds,
    bandwidth: bandwidth,
  );
}

void main() {
  group('the parts', () {
    test('are the same after they were written and read', () {
      final parts = _parts(
        isMp4: true,
        gap: const Duration(seconds: 12),
        sounds: [
          (language: 'eng', list: _parts(count: 5).picture),
          (language: null, list: _parts(count: 1).picture),
        ],
      );
      final read =
          (StreamParts.read(parts.toBytes()) as FileFound<StreamParts>).value;
      expect(read.toBytes(), parts.toBytes());
      expect((read.id, read.link, read.bandwidth), (parts.id, 'a mark', 5000));
      expect(read.isMp4, isTrue);
      expect([for (final it in read.sounds) it.language], ['eng', null]);
      for (final (k, part) in read.picture.parts.indexed) {
        final other = parts.picture.parts[k];
        expect(part.address, other.address);
        expect((part.time, part.range), (other.time, other.range));
        expect(part.gap, other.gap);
        expect((part.lock, part.head), (other.lock, other.head));
        expect(part.isAfterBreak, other.isAfterBreak);
      }
    });

    test('of a long film take little room', () {
      final bytes = _parts(count: 5000, isMp4: true).toBytes();
      expect(bytes.length, lessThan(5000 * 60));
    });

    test('that are damaged are none, and nothing of them is shown', () {
      final text = utf8.decode(_parts().toBytes());
      for (final broken in [
        text.replaceFirst('"parts":[[', '"parts":[[7,'),
        text.replaceFirst('"keys":["', '"keys":["::'),
        text.replaceFirst('"keys":[', '"kees":['),
        text.replaceFirst('https://films.example/a/part', 'https://[films'),
        text.substring(0, 200),
      ]) {
        expect(
          StreamParts.read(utf8.encode(broken)),
          isA<FileBroken<StreamParts>>(),
          reason: broken.substring(0, 60),
        );
      }
      expect(
        StreamParts.read(
          utf8.encode(text.replaceFirst('"version":1', '"version":2')),
        ),
        isA<FileNewer<StreamParts>>(),
      );
    });

    test('say about how large the film is, when anything says it', () {
      // 5000 bits a second for 18 seconds.
      expect(_parts().sizeGuess, 11250);
      final sound = _parts(count: 2, hasRanges: true).picture;
      final ranges = _parts(
        bandwidth: null,
        hasRanges: true,
        sounds: [(language: 'eng', list: sound)],
      );
      expect(ranges.sizeGuess, 100 + 101 + 102 + 100 + 101);
      expect(_parts(bandwidth: null).sizeGuess, isNull);
      final half = _parts(
        bandwidth: null,
        hasRanges: true,
        sounds: [(language: 'eng', list: _parts().picture)],
      );
      expect(half.sizeGuess, isNull);
    });

    test('never say a size below zero, whatever their list claims', () {
      const days = Duration(days: 2);
      for (final bandwidth in [1 << 62, 1000000000, 0, -8]) {
        final size = _parts(
          bandwidth: bandwidth,
          count: 30000,
          time: days,
        ).sizeGuess;
        expect(size ?? 0, greaterThanOrEqualTo(0), reason: '$bandwidth');
      }
      // One that was kept before anybody looked at that.
      expect(_parts(bandwidth: 1 << 62).sizeGuess, isNull);
    });

    test('of two lists are cut alike when all of them play as long', () {
      const ms = Duration(milliseconds: 1);
      final parts = _parts();
      expect(parts.cutsLike(_parts(link: 'another')), isTrue);
      expect(
        parts.cutsLike(_parts(time: const Duration(seconds: 6) + ms * 50)),
        isTrue,
      );
      expect(
        parts.cutsLike(_parts(time: const Duration(seconds: 6) + ms * 51)),
        isFalse,
      );
      expect(parts.cutsLike(_parts(gap: ms * 50)), isTrue);
      expect(parts.cutsLike(_parts(gap: ms * 51)), isFalse);
      expect(parts.cutsLike(_parts(count: 4)), isFalse);
      expect(parts.cutsLike(_parts(isMp4: true)), isFalse);
      expect(
        parts.cutsLike(_parts(sounds: [(language: null, list: parts.picture)])),
        isFalse,
      );
      expect(parts.countedAs('b').id, 'b');
    });

    test('of another link know that they go on with its file', () {
      StreamParts kept(StreamParts parts) =>
          (StreamParts.read(parts.toBytes()) as FileFound<StreamParts>).value;
      final first = _parts();
      final again = kept(_parts().after(first));
      expect((again.id, again.isCarriedOn), (first.id, false));
      final other = kept(_parts(link: 'another').after(first));
      expect((other.id, other.isCarriedOn), (first.id, true));
      expect(kept(_parts(link: 'another').after(other)).isCarriedOn, isTrue);
      final anew = other.begunAnew();
      expect(anew.isCarriedOn, isFalse);
      expect(anew.id, isNot(first.id));
    });
  });

  group('the stand', () {
    const stand = StreamStand(
      list: 'a list',
      parts: 3,
      length: 1000,
      joiner: {'number': 3, 'stretch': 1 << 16},
      room: [(from: 10, to: 18), (from: 50, to: 200)],
      last: 'a mark',
      total: 5000,
    );

    test('is in the journal, and the journal of a film has none', () {
      final journal = const Journal()
          .having(ByteRanges.none.add(0, 10))
          .withStream(stand);
      final read =
          (Journal.read(journal.toBytes()) as FileFound<Journal>).value;
      expect(read, journal);
      expect(read.stream!.toPlain(), stand.toPlain());
      expect(utf8.decode(const Journal().toBytes()), isNot(contains('stream')));
      expect(read.withStream(null).stream, isNull);
    });

    test('knows what it goes back to', () {
      final before = stand.withBefore(null);
      final further = StreamStand(
        list: 'a list',
        parts: 4,
        length: 1200,
        joiner: const {'number': 4},
        before: before,
      );
      final read = StreamStand.fromPlain(further.toPlain());
      expect(read.toPlain(), further.toPlain());
      expect(read.before!.toPlain(), stand.toPlain());
      expect(read.withBefore(null).toPlain(), isNot(contains('before')));
    });

    test('counts only when all but its room is there', () {
      ByteRanges have(List<(int, int)> all) =>
          all.fold(ByteRanges.none, (sum, it) => sum.add(it.$1, it.$2));
      expect(stand.isIn(have([(0, 10), (18, 50), (200, 1000)])), isTrue);
      expect(stand.isIn(have([(0, 10), (18, 50), (200, 1500)])), isTrue);
      expect(stand.isIn(have([(0, 1000)])), isTrue);
      expect(stand.isIn(have([(0, 10), (18, 50), (200, 999)])), isFalse);
      expect(stand.isIn(have([(0, 10), (200, 1000)])), isFalse);
      expect(stand.isIn(ByteRanges.none), isFalse);
    });
  });

  group('the places', () {
    late LossyDisk disk;
    late EngineFolder folder;
    setUp(() async {
      disk = LossyDisk(folders: ['/app', films]);
      folder = EngineFolder(disk, engine);
      await folder.take();
      await folder.writeRecipe(recipeOf('v3-a'));
    });
    final all = [
      (length: 0xFFFFFFFF, time: 0, isKey: true),
      (length: 70, time: 1 << 40, isKey: false),
      (length: 80, time: 3, isKey: true),
    ];

    test('are there after a power cut once they are synced', () async {
      final places = (await folder.openPlaces('v3-a', count: 0))!;
      places
        ..add(all[0])
        ..add(all[1]);
      await places.sync();
      places.add(all[2]);
      disk.powerCut();
      await folder.letGo();
      folder = EngineFolder(disk, engine);
      await folder.take();
      expect(await folder.openPlaces('v3-a', count: 3), isNull);
      final again = (await folder.openPlaces('v3-a', count: 2))!;
      expect(await again.all(), all.take(2));
      again.add(all[2]);
      await again.sync();
      expect(await again.all(), all);
      await again.close();
    });

    test('that the journal does not count are cut off', () async {
      final places = (await folder.openPlaces('v3-a', count: 0))!;
      all.forEach(places.add);
      await places.sync();
      await places.close();
      final again = (await folder.openPlaces('v3-a', count: 1))!;
      expect(await again.all(), all.take(1));
      await again.close();
    });

    test('and all else go with the download', () async {
      await (await folder.openPlaces('v3-a', count: 0))!.close();
      await folder.writeStreamParts('v3-a', _parts());
      await folder.writeMadeUpList('v3-a', '#EXTM3U', link: 'a mark');
      await folder.forget('v3-a');
      expect(disk.paths.where((it) => it.contains('v3-a')), isEmpty);
    });
  });

  test('a list that was made up is known by its link alone', () async {
    final folder = EngineFolder(LossyDisk(folders: ['/app', films]), engine);
    await folder.take();
    expect(await folder.madeUpList('v3-a', link: 'a mark'), isNull);
    await folder.writeMadeUpList('v3-a', '#EXTM3U\nä', link: 'a mark');
    expect(await folder.madeUpList('v3-a', link: 'a mark'), '#EXTM3U\nä');
    expect(await folder.madeUpList('v3-a', link: 'another'), isNull);
  });
}

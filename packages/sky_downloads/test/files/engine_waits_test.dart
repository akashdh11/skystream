// waits.json: what an engine that leaves writes down for the next one (plan 5C,
// R4).
import 'dart:convert';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/examples.dart';

final _waits = EngineWaits(
  sites: {
    'busy.example': SiteWait(
      busyUntil: DateTime.utc(2026, 12, 23, 14, 30),
      lastAsked: 'v3-2',
    ),
    'one.example': SiteWait(oneByOneUntil: DateTime.utc(2026, 12, 24, 9)),
  },
  tries: const {'v3-1': 3},
  noInternetSince: DateTime.utc(2026, 12, 23, 9),
  noInternetLast: DateTime.utc(2026, 12, 23, 14),
);

void main() {
  test('is read as it was written', () {
    final back = EngineWaits.read(_waits.toBytes());
    expect(back, _waits);
    expect(back.sites['busy.example']!.lastAsked, 'v3-2');
    expect(
      back.sites['one.example']!.oneByOneUntil,
      DateTime.utc(2026, 12, 24, 9),
    );
    expect(back.noInternetSince, _waits.noInternetSince);
    expect(back.noInternetLast, _waits.noInternetLast);
    expect(back.isEmpty, isFalse);
  });

  test('that nobody can read says nothing, and is no error', () {
    final bytes = _waits.toBytes();
    for (var cut = 0; cut < bytes.length; cut++) {
      final read = EngineWaits.read(Uint8List.sublistView(bytes, 0, cut));
      expect(read.isEmpty, isTrue, reason: 'after $cut bytes');
    }
    final plain = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    for (final wrong in <Map<String, Object?>>[
      {'version': 2},
      {'sites': 7},
      {
        'sites': {'a': 7},
      },
      {
        'tries': {'a': -1},
      },
      {
        'tries': {'a': 'many'},
      },
      {'noInternetSince': 'long ago'},
    ]) {
      final read = EngineWaits.read(
        utf8.encode(jsonEncode({...plain, ...wrong})),
      );
      expect(read.isEmpty, isTrue, reason: '$wrong');
    }
    expect(EngineWaits.read(null).isEmpty, isTrue);
  });

  test(
    'lies beside the recipes, and goes when there is nothing to say',
    () async {
      final disk = LossyDisk(folders: ['/app', films]);
      final folder = EngineFolder(disk, engine);
      expect((await folder.waits()).isEmpty, isTrue);
      expect(() => folder.noteWaits(_waits), throwsStateError);
      await folder.take();
      await folder.noteWaits(_waits);
      disk.powerCut();
      expect(await folder.waits(), _waits);
      expect(disk.paths, contains(p.join(engine, 'waits.json')));
      // It is no download.
      expect(await folder.all(), isEmpty);
      expect(await folder.away(), isEmpty);
      await folder.noteWaits(const EngineWaits());
      expect(disk.paths, isNot(contains(p.join(engine, 'waits.json'))));
      expect((await folder.waits()).isEmpty, isTrue);
    },
  );
}

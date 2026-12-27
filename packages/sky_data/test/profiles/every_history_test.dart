import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../support/one_device.dart';

const _maya = '00000000000000000000000000000001';
const _ben = '00000000000000000000000000000002';
const _nobody = '00000000000000000000000000000003';

// Made up, as a person's key in an address: no matcher gets one.
const _old = 'https://one.test/made-up-key-one/manifest.json';
const _new = 'https://one.test/made-up-key-two/manifest.json';

void main() {
  late OneDevice device;
  setUp(() async => device = await OneDevice.open(clock: DateTime.now));

  Future<void> watched(String id) => device.files.on(
    id,
    (data) => data.history.saveProgress(
      HistoryEntry(
        titleUrl: 'of $id',
        title: 'Film',
        posterUrl: '',
        contentType: 'movie',
        source: 'stremio',
        addonUrl: _old,
        addonType: 'movie',
        positionMs: 1,
        durationMs: 100,
        updatedAtMs: 1,
      ),
    ),
  );

  /// Which of the two addresses the film of [id] has: 1, 2, or 0 for none.
  Future<int> addressOf(String id) async {
    final address = await device.files.on(
      id,
      (data) async => (await data.history.title('of $id'))?.addonUrl,
    );
    return address == _old
        ? 1
        : address == _new
        ? 2
        : 0;
  }

  EveryHistory all(List<String> ids) =>
      EveryHistory(device.files, ids: () async => ids);

  test('an add-on that moves or is removed does so in every profile, and comes '
      'back in every one', () async {
    for (final id in [Profile.firstId, _maya]) {
      await watched(id);
    }
    final histories = all([Profile.firstId, _maya, _nobody]);
    await histories.readdress(_old, _new);
    expect(await addressOf(Profile.firstId), 2);
    expect(await addressOf(_maya), 2);

    final gone = await histories.readdress(_new, null);
    expect(gone.count, 2);
    expect(await addressOf(Profile.firstId), 0);
    expect(await addressOf(_maya), 0);
    await histories.restore(gone, _old);
    expect(await addressOf(Profile.firstId), 1);
    expect(await addressOf(_maya), 1);
    // Whoever has watched nothing yet gets no file for it.
    expect(device.files.has(_nobody), isFalse);
  });

  test('a file that cannot be opened leaves the others as they were', () async {
    for (final id in [Profile.firstId, _maya]) {
      await watched(id);
    }
    File('${device.directory.path}/${ProfileNames.file(_ben)}')
        .writeAsStringSync('no database, but long enough to be read ' * 120);
    await expectLater(
      all([Profile.firstId, _maya, _ben]).readdress(_old, null),
      throwsA(anything),
    );
    expect(await addressOf(Profile.firstId), 1);
    expect(await addressOf(_maya), 1);
  });
}

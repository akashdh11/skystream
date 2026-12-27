import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/seal.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/sync/sync_bundle.dart';
import 'package:sky_data/sync.dart';

void main() {
  final key = SealKey.of(List.filled(32, 7));
  const head = SyncHead(
    device: SyncDevice(id: 'a', name: 'TV', kind: SyncDeviceKind.tv),
    others: [SyncDevice(id: 'b', name: 'Phone', kind: SyncDeviceKind.phone)],
  );
  PortableRecord film(int i) => PortableRecord(
    kind: PortableKind.title,
    key: 'film $i',
    profile: Profile.firstId,
    changedAtMs: i,
    body: {'place': i},
  );

  Future<String> bundleOf(List<List<PortableRecord>> pieces) async {
    final writer = SyncBundleWriter(key, head);
    for (final piece in pieces) {
      await writer.add(piece);
    }
    return writer.close();
  }

  test('comes out as it went in, piece by piece', () async {
    final bundle = await bundleOf([
      [film(1), film(2)],
      [film(3)],
    ]);
    final pieces = await openSyncBundle(key, bundle).toList();
    expect(pieces, hasLength(2));
    expect(pieces.first.head?.device, head.device);
    expect(pieces.first.head?.others, head.others);
    expect(pieces.last.head, isNull);
    expect(pieces.last.records.single.toJson(), film(3).toJson());
  });

  test('says who tells it, even with nothing to tell', () async {
    final pieces = await openSyncBundle(key, await bundleOf([])).toList();
    expect(pieces.single.head?.device.name, 'TV');
    expect(pieces.single.records, isEmpty);
  });

  test('can’t be cut short, turned round or put together anew', () async {
    final bundle = await bundleOf([
      [film(1)],
      [film(2)],
    ]);
    final [name, one, two] = bundle.split('.');
    final [otherName, other, _] = (await bundleOf([
      [film(3)],
      [film(4)],
    ])).split('.');
    expect(name, isNot(otherName));
    for (final wrong in [
      name,
      '$name.$one',
      '$name.$two.$one',
      '$name.$other.$two',
      '$otherName.$other.$two',
      '$otherName.$one.$two',
      '$name.$one.',
      '$one.$two',
      '',
    ]) {
      await expectLater(
        openSyncBundle(key, wrong).toList(),
        throwsA(isA<SealBroken>()),
      );
    }
    await expectLater(
      openSyncBundle(SealKey.random(), bundle).toList(),
      throwsA(isA<SealBroken>()),
    );
    // News isn't a copy of everything.
    await expectLater(
      openSyncBundle(key, bundle, isCopy: true).toList(),
      throwsA(isA<SealBroken>()),
    );
  });
}

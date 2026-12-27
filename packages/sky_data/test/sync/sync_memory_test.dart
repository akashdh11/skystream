import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sync.dart';

void main() {
  test('a memory comes back from its text as it was', () {
    final memory = SyncMemory(
      deviceId: 'a1',
      n: 12,
      cursor: 'since:4',
      isAlone: false,
      hasInvited: true,
      isWaiting: true,
      hasToldSelf: true,
      newerSince: '3.0.0',
      syncedAt: DateTime(2026, 12, 28, 12),
      others: [
        SyncDevice(
          id: 'b2',
          name: 'TV',
          kind: SyncDeviceKind.tv,
          seenAt: DateTime.utc(2026, 12, 28),
        ),
      ],
      addonsWithoutAddress: const {'An add-on'},
    );
    final back = SyncMemory.fromText(memory.toText())!;
    expect(back.toText(), memory.toText());
    expect(back.others, memory.others);
    expect(back.syncedAt, memory.syncedAt);
  });

  test('a text that is damaged is none', () {
    for (final text in ['', '{', '[]', '{"id":"a"}', '{"id":1,"n":2}']) {
      expect(SyncMemory.fromText(text), isNull);
    }
    expect(
      SyncMemory.fromText('{"id":"a","n":1,"others":[1,{"i":2}]}')!.others,
      isEmpty,
    );
  });

  test('a device is told by the last time it was seen', () {
    SyncDevice tv(int day, String name) => SyncDevice(
      id: 'tv',
      name: name,
      kind: SyncDeviceKind.tv,
      seenAt: DateTime.utc(2026, 12, day),
    );
    final memory = SyncMemory.fresh().withDevice(tv(3, 'new name'));
    expect(memory.withDevice(tv(2, 'old name')).others.single.name, 'new name');
    expect(memory.withDevice(tv(4, 'newest')).others.single.name, 'newest');
    expect(
      memory
          .withDevice(
            SyncDevice(
              id: memory.deviceId,
              name: 'itself',
              kind: SyncDeviceKind.tv,
            ),
          )
          .others,
      hasLength(1),
    );
    expect(memory.withoutDevice('tv').others, isEmpty);
  });

  test('a space comes back from its secret, and says none of it', () {
    final space = SyncSpace.fresh();
    final back = SyncSpace.fromSecret(space.toSecret())!;
    expect((back.id, back.token), (space.id, space.token));
    expect(space.id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(space.token, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    expect({space.id, space.token, space.toSecret()}, hasLength(3));
    expect('$space', 'SyncSpace');
    for (final wrong in ['', 'abc', 'ä', '${space.toSecret()}AAAA']) {
      expect(SyncSpace.fromSecret(wrong), isNull);
    }
  });
}

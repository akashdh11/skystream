import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

import '../support/one_device.dart' show runHere;

void main() {
  late AppDatabase db;
  late Preferences settings;
  late DriftProfileStore store;
  late List<String> erased;
  var now = DateTime.utc(2026, 12, 28);

  DriftProfileStore open() => DriftProfileStore(
    db,
    settings: settings,
    erase: (id) async => erased.add(id),
    clock: () => now,
    runInWorker: runHere,
  );

  setUp(() async {
    now = DateTime.utc(2026, 12, 28);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    settings = await Preferences.open();
    db = AppDatabase.memory();
    addTearDown(db.close);
    erased = [];
    store = open();
  });

  test(
    'there is always the first, without a row until something is said of it',
    () async {
      expect(await store.list(), [
        const Profile(id: Profile.firstId, position: 0),
      ]);
      expect(await db.select(db.profiles).get(), isEmpty);
      final maya = await store.make(name: '  Maya ', picture: 'owl');
      expect((maya.name, maya.picture, maya.position), ('Maya', 'owl', 1));
      expect(ProfileNames.isId(maya.id), isTrue);
      expect(maya.id, isNot(Profile.firstId));
      await store.rename(Profile.firstId, 'Me');
      expect(
        [for (final each in await store.list()) each.name],
        ['Me', 'Maya'],
      );
    },
  );

  test(
    'there are eight at most, and a name or a picture has to be one',
    () async {
      for (final name in [
        '',
        '  ',
        'x' * 31,
        '👨‍👩‍👧‍👦' * 31,
        'x${'\u0301' * 1000}',
      ]) {
        await expectLater(store.make(name: name), throwsArgumentError);
      }
      await expectLater(
        store.make(name: 'Maya', picture: '../../a'),
        throwsArgumentError,
      );
      // As a person counts: a family is one character, of seven signs.
      await store.make(name: '👨‍👩‍👧‍👦' * 30);
      for (var i = 2; i < Profile.most; i++) {
        await store.make(name: '$i');
      }
      await expectLater(
        store.make(name: 'One more'),
        throwsA(isA<ProfilesFull>()),
      );
      expect(await store.list(), hasLength(Profile.most));
    },
  );

  test(
    'the order stays as it was put, and one that is not named comes last',
    () async {
      final a = await store.make(name: 'A');
      final b = await store.make(name: 'B');
      await store.reorder([b.id, 'nobody', a.id]);
      expect(
        [for (final each in await store.list()) each.id],
        [b.id, a.id, Profile.firstId],
      );
      // A new one comes after all of them.
      final c = await store.make(name: 'C');
      expect((await store.list()).last.id, c.id);
    },
  );

  test('one that is removed is told to the others, one that is forgotten is '
      'not, and the first stays', () async {
    final log = ChangeLog.of(db);
    final a = await store.make(name: 'A');
    final b = await store.make(name: 'B');
    await store.remove(a.id);
    await store.forget(b.id);
    expect(erased, [a.id, b.id]);
    expect(await store.list(), hasLength(1));
    final marks = await log.all(PortableKind.profile);
    expect(marks.keys, [a.id]);
    expect(marks[a.id]!.isDeleted, isTrue);
    await expectLater(store.remove(Profile.firstId), throwsArgumentError);
    expect(erased, hasLength(2));
    await store.setPin(Profile.firstId, '1234');
    await store.forget(Profile.firstId);
    expect(erased.last, Profile.firstId);
    expect((await store.list()).single.hasPin, isFalse);
  });

  test('a row stays where nobody would know what is left of it', () async {
    final refusing = DriftProfileStore(
      db,
      settings: settings,
      erase: (_) async => throw StateError('no room for a note'),
      runInWorker: runHere,
    );
    final a = await store.make(name: 'A');
    await expectLater(refusing.remove(a.id), throwsStateError);
    await expectLater(refusing.forget(a.id), throwsStateError);
    expect(await store.list(), hasLength(2));
  });

  test('a PIN stands as a hash alone, and a wait outlives the app', () async {
    final a = await store.make(name: 'A');
    for (final pin in ['123', '12345', '12a4', '']) {
      await expectLater(store.setPin(a.id, pin), throwsArgumentError);
    }
    expect(await store.checkPin(a.id, '0000'), isA<PinRight>());
    await store.setPin(a.id, '1234');
    expect((await store.list()).last.hasPin, isTrue);
    final kept = (await db.select(db.profiles).get()).single.pin!;
    expect(kept, isNot(contains('1234')));

    for (var left = 4; left > 0; left--) {
      expect((await store.checkPin(a.id, '0000') as PinWrong).triesLeft, left);
    }
    expect(await store.checkPin(a.id, '0000'), isA<PinWait>());
    expect(await open().checkPin(a.id, '1234'), isA<PinWait>());
    now = now.add(const Duration(seconds: 31));
    expect(await open().checkPin(a.id, '1234'), isA<PinRight>());
    // Another PIN is asked for at once, by the store that knew the old one too.
    await store.setPin(a.id, '9999');
    expect(await store.checkPin(a.id, '1234'), isA<PinWrong>());
    expect(await store.checkPin(a.id, '9999'), isA<PinRight>());
    await store.setPin(a.id, null);
    expect(await store.checkPin(a.id, '1234'), isA<PinRight>());
  });

  test(
    'a text in the place of the PIN that is none of ours locks nobody out',
    () async {
      final a = await store.make(name: 'A');
      await db.customStatement("UPDATE profiles SET pin = 'broken'");
      expect((await store.list()).last.hasPin, isFalse);
      expect(await store.checkPin(a.id, '1234'), isA<PinRight>());
    },
  );

  test('nothing is done to one that is gone', () async {
    const gone = '000000000000000000000000000000ff';
    await store.rename(gone, 'X');
    await store.setPicture(gone, 'owl');
    await store.setPin(gone, '1234');
    expect(await store.list(), hasLength(1));
    expect(await ChangeLog.of(db).all(PortableKind.profile), isEmpty);
  });
}

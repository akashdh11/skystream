import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';

import '../support/one_device.dart';

const _maya = '00000000000000000000000000000001';

void main() {
  DateTime clock() => DateTime.utc(2026, 12, 28);
  late OneDevice device;
  setUp(() async => device = await OneDevice.open(clock: clock));

  test('a name says whose it is, and the first one\'s are as they were', () {
    expect(ProfileNames.file(Profile.firstId), 'skystream.db');
    expect(ProfileNames.file(_maya), 'skystream-$_maya.db');
    expect(ProfileNames.own(Profile.firstId, 'a.b'), 'a.b');
    final own = ProfileNames.own(_maya, 'a.b');
    expect(ProfileNames.read(own), (profile: _maya, name: 'a.b'));
    for (final name in ['a.b', 'profile.x.a', 'profile.', 'profile.$_maya']) {
      expect(ProfileNames.read(name), (profile: Profile.firstId, name: name));
    }
    for (final id in ['', '..', '../first', 'A' * 32, '${_maya}0', 'g' * 32]) {
      expect(ProfileNames.isId(id) && id != Profile.firstId, isFalse);
    }
  });

  test('a closed file is there from the first write, open only meanwhile, and '
      'goes with all its parts', () async {
    expect(device.files.has(_maya), isFalse);
    await device.files.on(_maya, (data) => device.bookmark('m', on: data));
    expect(device.files.has(_maya), isTrue);
    expect(await device.bookmarks(_maya), {'m'});
    expect(await device.bookmarks(), isEmpty);
    // Two at once wait for each other.
    await Future.wait([
      for (var i = 0; i < 4; i++)
        device.files.on(_maya, (data) => device.bookmark('$i', on: data)),
    ]);
    expect(await device.bookmarks(_maya), hasLength(5));
    await device.files.delete(_maya);
    expect([
      for (final file in device.directory.listSync())
        if (file.path.contains(_maya)) file.path,
    ], isEmpty);
    await expectLater(
      device.files.delete(Profile.firstId),
      throwsArgumentError,
    );
    device.files.close();
    await expectLater(device.bookmarks(_maya), throwsStateError);
  });

  test(
    'a file that cannot be opened is a failure of that call alone',
    () async {
      File('${device.directory.path}/${ProfileNames.file(_maya)}')
        ..createSync()
        ..writeAsStringSync(
          'no database at all, but long enough to be read ' * 90,
        );
      await expectLater(device.bookmarks(_maya), throwsA(anything));
      await device.bookmark('film');
      expect(await device.bookmarks(), {'film'});
      await device.erase(_maya);
      expect(await device.bookmarks(_maya), isEmpty);
    },
  );

  test("the first one's goes too, but not what belongs to everybody", () async {
    await device.bookmark('film');
    await device.settings.set(PrefKeys.playerAudioLanguage, 'hi');
    await device.settings.set(PrefKeys.themeMode, 'dark');
    await device.settings.of(_maya).set(PrefKeys.playerAudioLanguage, 'ja');
    device.secrets.values
      ..[SecureKeys.traktAccessToken] = 'made-up'
      ..[SecureKeys.debridApiKey] = 'made-up'
      ..[ProfileNames.own(_maya, SecureKeys.traktAccessToken)] = 'made-up';
    // It is never noted for later: whoever goes on with it writes new things.
    device.secrets.deletes = false;
    await expectLater(device.erase(Profile.firstId), throwsStateError);
    expect(device.settings.profilesToErase, isEmpty);
    device.secrets.deletes = true;
    await device.erase(Profile.firstId);
    expect(await device.bookmarks(), isEmpty);
    expect(device.settings.names, {
      PrefKeys.themeMode.name,
      ProfileNames.own(_maya, PrefKeys.playerAudioLanguage.name),
    });
    expect(device.secrets.values.keys, {
      SecureKeys.debridApiKey,
      ProfileNames.own(_maya, SecureKeys.traktAccessToken),
    });
  });

  test(
    'what the device keeps of watched titles goes with any of them',
    () async {
      await device.settings.set(PrefKeys.playerKnownChannels, '{"a.b":1}');
      await device.erase(_maya);
      expect(device.settings.peek(PrefKeys.playerKnownChannels), isNull);
    },
  );

  test("a sign-in that can't be deleted leaves the file, with nothing in it: "
      'whoever comes next finds by it what is still there', () async {
    await device.files.on(_maya, (data) => device.bookmark('m', on: data));
    final name = ProfileNames.own(_maya, SecureKeys.traktAccessToken);
    device.secrets
      ..values[name] = 'made-up'
      ..deletes = false;
    await expectLater(device.erase(_maya), throwsStateError);
    expect(device.files.has(_maya), isTrue);
    expect(await device.bookmarks(_maya), isEmpty);
    device.secrets.deletes = true;
    await device.erase(_maya);
    expect(device.secrets.values, isEmpty);
    expect(device.files.has(_maya), isFalse);
  });

  test('the settings of a profile are its own where they are a person\'s, and '
      'everybody\'s where not', () async {
    final all = device.settings;
    final hers = all.of(_maya);
    expect(all.of(Profile.firstId), same(all));
    expect(hers.device, same(all));
    expect(hers.of(Profile.firstId), same(all));
    final heard = <String>[];
    final listening = hers
        .watch(PrefKeys.playerAudioLanguage)
        .listen((value) => heard.add('$value'));
    addTearDown(listening.cancel);
    await all.set(PrefKeys.playerAudioLanguage, 'hi');
    await hers.set(PrefKeys.playerAudioLanguage, 'ja');
    await hers.set(PrefKeys.themeMode, 'dark');
    await pumpEventQueue();
    expect(heard.last, 'ja');
    expect(heard, isNot(contains('hi')));
    expect(all.get(PrefKeys.playerAudioLanguage), 'hi');
    expect(hers.get(PrefKeys.playerAudioLanguage), 'ja');
    expect(all.get(PrefKeys.themeMode), 'dark');
    expect(hers.peekRaw(PrefKeys.playerAudioLanguage.name), 'ja');
    await hers.setRaw(PrefKeys.playerAudioLanguage.name, null);
    expect(hers.containsRaw(PrefKeys.playerAudioLanguage.name), isFalse);
    expect(all.get(PrefKeys.playerAudioLanguage), 'hi');
  });
}

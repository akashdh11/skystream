/// Who is there (batch 1, part 0): when somebody is asked, what is kept for the
/// next start, and how another profile is opened. The databases behind it are
/// `test/common/data/open_profile_test.dart`'s, and the app's root is
/// `test/app/bootstrap/`'s.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart';

import '../../app/support/test_preferences.dart';

const _first = Profile(id: Profile.firstId, position: 0);
final _maya = Profile(id: '1' * 32, position: 1, name: 'Maya');
final _noah = Profile(id: '2' * 32, position: 2, name: 'Noah');

DeviceFacts _device({required bool isTv}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// One launch over [store]: its [settings] say who was there last.
final class _Launch {
  _Launch(
    this.store,
    this.settings, {
    bool isTv = false,
    ProfileChoice? choice,
    ProfileEraser? eraser,
  }) : choice = choice ?? ProfileChoice() {
    container = ProviderContainer(
      overrides: [
        profileStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(settings),
        deviceFactsProvider.overrideWithValue(_device(isTv: isTv)),
        profileChoiceProvider.overrideWithValue(this.choice),
        profileEraserProvider.overrideWithValue(
          eraser ?? (id) async => erased.add(id),
        ),
        profileSwitchProvider.overrideWith((ref) {
          return (id, {asks = false, work}) async {
            switches.add((id: id, asks: asks));
            await work?.call(ref.container);
          };
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(profilesProvider, (_, _) {}, fireImmediately: true);
  }

  final InMemoryProfileStore store;
  final Preferences settings;
  final ProfileChoice choice;
  late final ProviderContainer container;

  final List<({String id, bool asks})> switches = [];
  final List<String> erased = [];

  /// How often the data layer was told that somebody is asked.
  int asked = 0;

  /// Whether the data layer goes on to what is a person's.
  bool isChosen = false;

  Profiles get profiles => container.read(profilesProvider.notifier);
  ProfilesState get state => container.read(profilesProvider).requireValue;
  String? get kept => settings.peek(PrefKeys.openProfile);

  /// What the data layer does at the start.
  Future<void> start() async {
    unawaited(
      profiles.chosen(onAsked: () => asked++).then((_) => isChosen = true),
    );
    await pumpEventQueue();
  }
}

void main() {
  InMemoryProfileStore of(
    List<Profile> profiles, {
    Map<String, String> pins = const {},
  }) => InMemoryProfileStore(
    profiles: profiles,
    pins: pins,
    clock: () => DateTime.utc(2026, 12, 28),
  );

  Future<Preferences> settings([String? last]) =>
      testPreferences({PrefKeys.openProfile.name: ?last});

  for (final isTv in [false, true]) {
    test('one profile without a PIN on ${isTv ? 'a TV' : 'a phone'}: nobody is '
        'asked, and nothing is kept', () async {
      final launch = _Launch(of([_first]), await settings(), isTv: isTv);
      await launch.start();
      expect([launch.asked, launch.isChosen, launch.kept], [0, true, null]);
      expect(launch.state, isA<ProfileOpened>());
      expect(launch.choice.isMade(Profile.firstId), isTrue);
    });
  }

  test('several on a phone: whoever was there last is there again', () async {
    final launch = _Launch(
      of([_first, _maya, _noah]),
      await settings(_maya.id),
    );
    await launch.start();
    expect([launch.asked, launch.isChosen], [0, true]);
    expect((launch.state as ProfileOpened).profile, _maya);
    expect(launch.kept, _maya.id);
  });

  test('several on a TV: somebody says who they are, beginning on the last '
      'one, and nothing of a person is read before', () async {
    final launch = _Launch(
      of([_first, _maya]),
      await settings(_maya.id),
      isTv: true,
    );
    await launch.start();
    expect([launch.asked, launch.isChosen], [1, false]);
    final state = launch.state as ProfileAsked;
    expect(state.last, _maya);
    expect(state.profiles, hasLength(2));

    expect(await launch.profiles.open(_maya.id), isA<PinRight>());
    await pumpEventQueue();
    expect(launch.isChosen, isTrue);
    expect(launch.state, isA<ProfileOpened>());
    expect(launch.switches, isEmpty);
  });

  test('another one than the last: its own root comes, and this one goes on '
      'waiting', () async {
    final launch = _Launch(
      of([_first, _maya]),
      await settings(_maya.id),
      isTv: true,
    );
    await launch.start();
    expect(await launch.profiles.open(Profile.firstId), isA<PinRight>());
    await pumpEventQueue();
    expect(launch.switches, [(id: Profile.firstId, asks: false)]);
    expect(launch.isChosen, isFalse);
  });

  for (final isTv in [false, true]) {
    test('the last one has a PIN, on ${isTv ? 'a TV' : 'a phone'}: it is asked '
        'for, also where there is one profile', () async {
      final store = of([_first], pins: {Profile.firstId: '1234'});
      final launch = _Launch(
        store,
        await settings(Profile.firstId),
        isTv: isTv,
      );
      await launch.start();
      expect([launch.asked, launch.isChosen], [1, false]);
      expect(await launch.profiles.open(Profile.firstId), isA<PinNeeded>());
      expect(
        await launch.profiles.open(Profile.firstId, pin: '4321'),
        isA<PinWrong>(),
      );
      await pumpEventQueue();
      expect(launch.isChosen, isFalse);
      expect(
        await launch.profiles.open(Profile.firstId, pin: '1234'),
        isA<PinRight>(),
      );
      await pumpEventQueue();
      expect(launch.isChosen, isTrue);
    });
  }

  test("a PIN of another's than the last one asks nobody at a phone's start, "
      'but whoever opens it', () async {
    final launch = _Launch(
      of([_first, _maya], pins: {_maya.id: '1234'}),
      await settings(Profile.firstId),
    );
    await launch.start();
    expect([launch.asked, launch.isChosen], [0, true]);
    expect(await launch.profiles.open(_maya.id), isA<PinNeeded>());
    expect(launch.switches, isEmpty);
    await launch.profiles.open(_maya.id, pin: '1234');
    expect(launch.switches, [(id: _maya.id, asks: false)]);
  });

  test(
    'the one that is open is not opened again, and none that is gone',
    () async {
      final launch = _Launch(of([_first, _maya]), await settings());
      await launch.start();
      await launch.profiles.open(Profile.firstId);
      await launch.profiles.open(_noah.id);
      expect(launch.switches, isEmpty);
    },
  );

  test('the question stands though a sync takes its reason away', () async {
    final store = of([_first], pins: {Profile.firstId: '1234'});
    final launch = _Launch(store, await settings(Profile.firstId));
    await launch.start();
    await store.setPin(Profile.firstId, null);
    await pumpEventQueue();
    expect(launch.state, isA<ProfileAsked>());
    // Nobody has to type one that isn't there any more.
    expect(await launch.profiles.open(Profile.firstId), isA<PinRight>());
  });

  test('a PIN or a profile made while somebody is there asks them nothing, and '
      'the next start knows', () async {
    final store = of([_first]);
    final launch = _Launch(store, await settings(), isTv: true);
    await launch.start();
    await store.setPin(Profile.firstId, '1234');
    await pumpEventQueue();
    expect(launch.state, isA<ProfileOpened>());
    expect(launch.kept, Profile.firstId);
    await store.setPin(Profile.firstId, null);
    await pumpEventQueue();
    expect(launch.kept, isNull);
    await store.make(name: 'Maya');
    await pumpEventQueue();
    expect(launch.kept, Profile.firstId);
  });

  test(
    'a root that comes after another one asks nobody who has said it',
    () async {
      final launch = _Launch(
        of([_first, _maya]),
        await settings(Profile.firstId),
        isTv: true,
        choice: ProfileChoice()..make(_maya.id),
      );
      await launch.start();
      expect([launch.asked, launch.isChosen], [0, true]);
      expect((launch.state as ProfileOpened).profile, _maya);
      expect(launch.kept, _maya.id);
    },
  );

  test('a name in the settings that is no id is nobody', () async {
    for (final name in ['../../elsewhere', '', 'A' * 32]) {
      final launch = _Launch(of([_first]), await settings(name));
      expect(launch.container.read(openProfileIdProvider), Profile.firstId);
    }
  });

  group('one that is gone', () {
    test('by the last run, which was cut off: what it has left is deleted, and '
        'the first one comes, asked for as at a start', () async {
      final launch = _Launch(of([_first]), await settings(_maya.id));
      await launch.start();
      expect(launch.switches, [(id: Profile.firstId, asks: true)]);
      expect(launch.erased, [_maya.id]);
      expect([launch.asked, launch.isChosen], [0, false]);
      // Until that is done the next start has to find it.
      expect(launch.kept, _maya.id);
    });

    test('by a deletion here: the open one leaves before its file goes, and '
        'another one needs nobody to leave', () async {
      final store = of([_first, _maya, _noah]);
      final launch = _Launch(store, await settings(_maya.id));
      await launch.start();
      await launch.profiles.remove(_noah.id);
      expect(launch.switches, isEmpty);
      await launch.profiles.remove(_maya.id);
      expect(launch.switches, [(id: Profile.firstId, asks: true)]);
      expect(await store.list(), [_first]);
    });

    test('"Forgot PIN?" of the one that is asked for', () async {
      final store = of([_first, _maya], pins: {_maya.id: '1234'});
      final launch = _Launch(store, await settings(_maya.id));
      await launch.start();
      expect(launch.asked, 1);
      await launch.profiles.forget(_maya.id);
      expect(launch.switches, [(id: Profile.firstId, asks: true)]);
      expect(await store.list(), [_first]);
    });
  });

  test('a new name is there for whoever asks once, also when nobody has looked '
      'for a while', () async {
    final store = of([_maya]);
    final container = ProviderContainer(
      overrides: [
        profileStoreProvider.overrideWithValue(store),
        preferencesProvider.overrideWithValue(await settings(_maya.id)),
        deviceFactsProvider.overrideWithValue(_device(isTv: false)),
      ],
    );
    addTearDown(container.dispose);
    String? name() =>
        container.read(profilesProvider).value?.profiles.single.name;
    final page = container.listen(profilesProvider, (_, _) {});
    await container.read(profilesProvider.future);
    page.close();
    await pumpEventQueue();
    await store.rename(_maya.id, 'May');
    await pumpEventQueue();
    expect(name(), 'May');
    await store.rename(_maya.id, 'Mia');
    await pumpEventQueue();
    expect(name(), 'Mia');
  });

  test('without the launch the switch makes the providers anew where they are, '
      'as the test of a page needs it', () async {
    final container = ProviderContainer(
      overrides: [
        profileStoreProvider.overrideWithValue(of([_first, _maya])),
        preferencesProvider.overrideWithValue(await settings()),
        deviceFactsProvider.overrideWithValue(_device(isTv: false)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(profilesProvider, (_, _) {});
    await container.read(profilesProvider.future);
    await container
        .read(profilesProvider.notifier)
        .chosen(onAsked: () => fail('nobody is asked'));
    await container.read(profilesProvider.notifier).open(_maya.id);
    final state = await container.read(profilesProvider.future);
    expect((state as ProfileOpened).profile, _maya);
    expect(container.read(openProfileIdProvider), _maya.id);
  });
}

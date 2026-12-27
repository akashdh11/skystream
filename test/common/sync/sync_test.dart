import 'dart:async' show Completer;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, ObjectKey, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/sync.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/app_info/app_version.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/extensions/extension_updates.dart';
import 'package:skystream/common/extensions/extensions_after_merge.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/common/sync/this_device.dart';

import '../../support/memory_preferences.dart';
import '../../support/memory_secure_store.dart';

final _ours = ServerAddress.of('https://ours.example')!;
final _own = ServerAddress.of('https://own.example')!;

/// Settings whose storage refuses what [refuses] says. As with the app's own, the
/// value is in memory all the same, and only a new start reads what was [stored].
final class _Settings extends MemoryPreferences {
  _Settings(this.stored) : super({...stored});

  final Map<String, Object> stored;
  bool Function(String name, Object? value)? refuses;

  @override
  Future<void> setRaw(String name, Object? value) async {
    await super.setRaw(name, value);
    if (refuses?.call(name, value) ?? false) throw StateError('no room');
    value == null ? stored.remove(name) : stored[name] = value;
  }
}

/// A way to a server that notes whose secret it is shown.
final class _Way implements SyncClient {
  _Way(this._at, this._to, this._device);

  final ServerAddress _at;
  final SyncClient _to;
  final _Device _device;

  @override
  Future<SyncAnswer> ask(
    SyncSpace space, {
    required int after,
    bool make = false,
    String? add,
    ({int upto, String body})? copy,
  }) async {
    _device.shown.add((_at, space.id));
    await _device.holdsAsk?.future;
    return _to.ask(space, after: after, make: make, add: add, copy: copy);
  }

  @override
  Future<(String?, SyncAnswer?)> take(String id) async {
    await _device.holdsTake?.future;
    return _to.take(id);
  }

  @override
  Future<SyncAnswer?> leave(SyncSpace space, String id, String body) {
    _device.shown.add((_at, space.id));
    return _to.leave(space, id, body);
  }

  @override
  Future<SyncAnswer?> forget(SyncSpace space) {
    _device.shown.add((_at, space.id));
    return _to.forget(space);
  }

  @override
  void giveUp() => _to.giveUp();
}

/// Records that note what they are told of this device's sync.
final class _Records implements PortableRecords {
  _Records(this._records, this._told);

  final PortableRecords _records;
  final List<String> _told;

  @override
  Future<void> noteJoining() {
    _told.add('it joins');
    return _records.noteJoining();
  }

  @override
  Future<void> noteNotJoined() {
    _told.add('it has not joined');
    return _records.noteNotJoined();
  }

  @override
  Future<void> noteLeft() {
    _told.add('it is in none');
    return _records.noteLeft();
  }

  @override
  Future<void> noteWaiting({DateTime? now}) => _records.noteWaiting(now: now);

  @override
  Future<void> noteJoiningOther() => _records.noteJoiningOther();

  @override
  Future<void> noteTaken(String device, int n) => _records.noteTaken(device, n);

  @override
  Future<int> takenUpTo(String device) => _records.takenUpTo(device);

  @override
  Stream<Set<PortableKind>> get changes => _records.changes;

  @override
  Future<Set<String>> lockedByBackup() => _records.lockedByBackup();

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) => _records.read(
    scope: scope,
    now: now,
    after: after,
    most: most,
    unlocked: unlocked,
  );

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) => _records.mergeIn(records, now: now, setByOthers: setByOthers);

  @override
  Future<MergeOutcome> restore(
    Stream<List<PortableRecord>> records, {
    required Set<PortableKind> kinds,
    required bool replaces,
    required DateTime now,
    Set<String>? profiles,
    bool isUndo = false,
    Set<String> signedIn = const {},
  }) => throw UnsupportedError('no backup here');
}

/// The protected storage of [_device].
final class _Keychain implements SecureStore {
  _Keychain(this._device);

  final _Device _device;

  void _asked() {
    if (_device.refusal case final refusal?) throw refusal;
  }

  @override
  Future<String?> read(String key) async {
    _asked();
    return _device.secrets.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    _asked();
    await _device.secrets.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    _asked();
    await _device.secrets.delete(key);
  }
}

/// One of a person's devices, with what stays on it over a new start.
final class _Device {
  _Device(this.servers, this.name);

  /// What is at each address.
  final Map<ServerAddress, InMemorySyncServer> servers;
  final String name;
  final Map<String, Object> _stored = {};
  late _Settings settings = _Settings(_stored);
  final MemorySecureStore secrets = MemorySecureStore();

  /// What the keychain of this device answers, or null for one that works.
  Object? refusal;
  final InMemoryPortableRecords records = InMemoryPortableRecords();

  /// What [records] were told of the sync, in its order.
  final List<String> told = [];
  final InMemoryProfileStore profiles = InMemoryProfileStore();
  final ValueNotifier<bool> playerUp = ValueNotifier(false);

  /// Which sync was shown to which server.
  final List<(ServerAddress, String)> shown = [];

  /// Until when an answer takes: to a round, and to a code.
  Completer<void>? holdsAsk, holdsTake;
  late ProviderContainer app;
  final List<ProviderContainer> _started = [];

  /// Starts the app, as a new launch or after another profile was opened.
  void start({bool isOffered = true}) {
    if (_started.isNotEmpty) {
      app.dispose();
      settings = _Settings(_stored);
    }
    app = ProviderContainer(
      overrides: [
        skyStreamServerProvider.overrideWithValue(isOffered ? _ours : null),
        syncClientProvider.overrideWith(
          (_, at) => _Way(at, servers[at]!.device(), this),
        ),
        portableRecordsProvider.overrideWithValue(_Records(records, told)),
        profileStoreProvider.overrideWithValue(profiles),
        preferencesProvider.overrideWithValue(settings),
        secureStoreProvider.overrideWithValue(
          AppSecrets(
            store: _Keychain(this),
            copies: SecretCopies.among(settings),
          ),
        ),
        playerUpProvider.overrideWithValue(playerUp),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0'),
        thisDeviceProvider.overrideWith(
          (ref) async => (name: name, kind: SyncDeviceKind.phone),
        ),
        extensionsAfterMergeProvider.overrideWith((ref) {
          final after = ExtensionsAfterMerge(
            settings: settings,
            catalogs: () => const [],
            updates: () => ref.read(extensionUpdatesProvider),
            plugins: () => ref.read(extensionPluginStoreProvider),
            playerUp: playerUp,
            skipExtensions: false,
          );
          ref.onDispose(after.close);
          return after;
        }),
      ],
    );
    _started.add(app);
    app.listen(syncProvider, (_, _) {});
  }

  void stop() => app.dispose();

  Sync get sync => app.read(syncProvider.notifier);
  SyncState get state => app.read(syncProvider);

  /// Which sync it is in, by its key.
  String? get space => switch (secrets.entries[SecureKeys.syncSecret]) {
    final secret? => SyncSpace.fromSecret(secret)?.id,
    null => null,
  };

  void watch(String title) => records.change(
    PortableKind.title,
    title,
    const {'place': 1},
    at: DateTime.now(),
    profile: Profile.firstId,
  );

  Set<String> get titles => {
    for (final record in records.records)
      if (record.kind == PortableKind.title) record.key,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySyncServer server;

  /// The one that somebody runs themselves.
  late InMemorySyncServer own;
  late _Device phone;
  late _Device tv;

  setUp(() {
    server = InMemorySyncServer(clock: DateTime.now);
    own = InMemorySyncServer(clock: DateTime.now);
    final servers = {_ours: server, _own: own};
    phone = _Device(servers, 'Phone')..start();
    tv = _Device(servers, 'TV')..start();
    addTearDown(() {
      phone.stop();
      tv.stop();
    });
  });

  /// Waits until [isSo]: what runs meanwhile are microtasks and short timers.
  Future<void> until(bool Function() isSo) async {
    for (var i = 0; i < 400 && !isSo(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(isSo(), isTrue);
  }

  Future<void> join() async {
    final (:code, until: _, :trouble) = await phone.sync.invite(unlocked: {});
    expect(trouble, isNull);
    expect(await tv.sync.join(code!, unlocked: {}), isNull);
    await until(() => tv.state.others.isNotEmpty);
  }

  test('it is off at first, and then alone', () async {
    expect(phone.state.isOn, isFalse);
    phone.sync.start();
    await pumpEventQueue();
    expect(phone.secrets.reads, 0);
    await phone.sync.turnOn();
    expect(phone.state.isOn, isTrue);
    expect(phone.state.others, isEmpty);
    phone.sync.start();
    await pumpEventQueue();
    expect(server.asked, isEmpty);
  });

  group('a Mac, whose keychain shuts out an app without a paid signature,', () {
    Object? inFile() => tv.settings.peekRaw(SecureKeys.syncSecret);

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tv.refusal = PlatformException(
        code: 'Unexpected security result code',
        details: -34018,
      );
    });

    test('joins, goes on after a new start, and takes the key out of its '
        'file when it leaves', () async {
      phone.watch('a film');
      await join();
      await until(() => tv.titles.isNotEmpty);
      expect(inFile(), phone.secrets.entries[SecureKeys.syncSecret]);
      expect(tv.secrets.entries, isEmpty);

      tv.start();
      tv.sync.start();
      phone.watch('another');
      await until(() => tv.state.others.isNotEmpty);
      expect(tv.state.isOn, isTrue);

      await tv.sync.leave();
      expect(tv.state.isOn, isFalse);
      expect(inFile(), anyOf(isNull, isEmpty));
    });

    test('begins one itself, and has the key of another in its place once it '
        'joins that', () async {
      await tv.sync.turnOn();
      final first = inFile();
      expect(first, isA<String>());
      await join();
      expect(inFile(), isNot(first));
      expect(inFile(), phone.secrets.entries[SecureKeys.syncSecret]);
      expect(await tv.sync.endEverywhere(), isTrue);
      expect(inFile(), anyOf(isNull, isEmpty));
    });

    test(
      'has no key left once another device has ended the sync for all',
      () async {
        await join();
        expect(await phone.sync.endEverywhere(), isTrue);
        withClock(
          Clock(() => DateTime.now().add(const Duration(minutes: 2))),
          tv.sync.look,
        );
        await until(() => !tv.state.isOn);
        expect(inFile(), anyOf(isNull, isEmpty));
      },
    );

    test(
      'has none left either when the app is made anew while it leaves',
      () async {
        await join();
        final asked = tv.shown.length;
        tv.holdsAsk = Completer();
        final leaving = tv.sync.leave();
        await until(() => tv.shown.length > asked);
        tv.app.dispose();
        tv.holdsAsk!.complete();
        await leaving;
        expect(tv.settings.peekRaw(PrefKeys.syncState.name), isNull);
        expect(inFile(), anyOf(isNull, isEmpty));
      },
    );

    test(
      'takes out at its start what a cut-off left there, and leaves the key of '
      'a sync alone',
      () async {
        await join();
        final key = inFile();
        tv
          ..start()
          ..sync.start();
        await pumpEventQueue();
        expect(inFile(), key);

        // What says that there is one went first, or never came.
        await tv.settings.setRaw(PrefKeys.syncState.name, null);
        tv
          ..start()
          ..sync.start();
        await pumpEventQueue();
        expect(inFile(), anyOf(isNull, isEmpty));
        expect(tv.state.isOn, isFalse);
      },
    );

    test('keeps nothing where the keychain is only locked', () async {
      tv.refusal = PlatformException(
        code: 'Unexpected security result code',
        details: -25308,
      );
      await expectLater(tv.sync.turnOn(), throwsA(isA<PlatformException>()));
      expect(tv.state.isOn, isFalse);
      expect(inFile(), isNull);
    });
  });

  test('a second device takes in what the first has, and stands in its '
      'list', () async {
    phone.watch('a film');
    tv.watch('its own');
    await join();
    await until(() => tv.titles.length == 2);
    expect(tv.state.others.single.name, 'Phone');
    expect(tv.state.syncedAt, isNotNull);
    expect(tv.state.notice, isNull);
    phone.start();
    phone.sync.start();
    await until(() => phone.state.others.isNotEmpty);
    expect(phone.state.others.single.name, 'TV');
    expect(phone.titles, tv.titles);
  });

  test('whoever opens its page has what the others have told since', () async {
    await join();
    phone
      ..watch('a new film')
      ..start()
      ..sync.start();
    await until(() => phone.state.others.isNotEmpty);
    tv.sync.look();
    await pumpEventQueue();
    expect(tv.titles, isEmpty, reason: 'it was up to date just now');
    withClock(
      Clock(() => DateTime.now().add(const Duration(minutes: 2))),
      tv.sync.look,
    );
    await until(() => tv.titles.isNotEmpty);
  });

  test('whoever opens Library has what the others have told since', () async {
    tv.sync.opened();
    expect(tv.shown, isEmpty, reason: 'it is in no sync');
    await join();
    phone
      ..watch('a new film')
      ..start()
      ..sync.start();
    await until(() => phone.state.others.isNotEmpty);
    final asked = tv.shown.length;
    tv.sync.opened();
    await pumpEventQueue();
    expect(tv.shown, hasLength(asked), reason: 'it was up to date just now');
  });

  test(
    'a window that is taken up again asks, and no phone under a message',
    () async {
      var now = DateTime.now();
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await withClock(Clock(() => now), () async {
        await join();
        for (final platform in TargetPlatform.values) {
          debugDefaultTargetPlatformOverride = platform;
          tv.start();
          final isComputer = const {
            TargetPlatform.windows,
            TargetPlatform.linux,
            TargetPlatform.macOS,
          }.contains(platform);

          /// How often it asks as it is used again, [after] the last time.
          Future<int> takenUp(Duration after, {bool isHidden = false}) async {
            now = now.add(after);
            final before = tv.shown.length;
            for (final state in [
              AppLifecycleState.inactive,
              if (isHidden) ...[
                AppLifecycleState.hidden,
                AppLifecycleState.inactive,
              ],
              AppLifecycleState.resumed,
            ]) {
              TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
                state,
              );
            }
            await pumpEventQueue();
            return tv.shown.length - before;
          }

          expect(await takenUp(Duration.zero), 0, reason: 'no start yet');
          await tv.sync.askNow();
          tv.sync.start();
          await tv.sync.askNow();
          expect(await takenUp(const Duration(seconds: 50)), 0);
          expect(
            await takenUp(const Duration(seconds: 20)),
            isComputer ? 1 : 0,
            reason: platform.name,
          );
          expect(
            await takenUp(const Duration(seconds: 10), isHidden: true),
            isComputer ? 0 : 1,
            reason: '${platform.name}, out of sight',
          );
          expect(await takenUp(const Duration(minutes: 1), isHidden: true), 1);
        }
      });
    },
  );

  testWidgets('who presses Refresh has it once that is done', (tester) async {
    /// Home in the app of [container].
    Future<WidgetRef> home(ProviderContainer container) async {
      late WidgetRef home;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          key: ObjectKey(container),
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              home = ref;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return home;
    }

    final fresh = ProviderContainer();
    addTearDown(fresh.dispose);
    await syncNow(await home(fresh));
    expect(fresh.read(syncProvider.exists), isFalse, reason: 'none is begun');

    final ref = await home(tv.app);
    await syncNow(ref);
    expect(tv.shown, isEmpty, reason: 'it is in no sync');

    await tester.runAsync(() async {
      await join();
      phone
        ..start()
        ..sync.start();
      await until(() => phone.state.others.isNotEmpty);
      phone.watch('a new film');
      await phone.sync.askNow();
      expect(tv.titles, isEmpty);
      await syncNow(ref);
      expect(tv.titles, {'a new film'});

      // It was ended on the other, and this one can't keep that it was.
      await phone.sync.endEverywhere();
      tv.settings.refuses = (_, value) => value == 'gone';
      await syncNow(ref);
      expect(tv.state.isOn, isFalse);
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('the secret stands in the secure store alone', () async {
    await join();
    final secret = tv.secrets.entries[SecureKeys.syncSecret]!;
    expect(phone.secrets.entries[SecureKeys.syncSecret], secret);
    for (final device in [phone, tv]) {
      final kept = device.settings.peek(PrefKeys.syncState);
      expect(kept, isNot(contains(secret)));
      expect(SyncMemory.fromText(kept!), isNotNull);
    }
  });

  test('a wrong code changes nothing', () async {
    expect(
      await tv.sync.join('K7QM 4TXA K7QM', unlocked: {}),
      SyncTrouble.wrongCode,
    );
    expect(tv.state.isOn, isFalse);
    expect(tv.secrets.entries, isEmpty);
  });

  test('nobody comes in, or goes to others, past a PIN that is set '
      'here', () async {
    final maya = await tv.profiles.make(name: 'Maya');
    await tv.profiles.setPin(maya.id, '4711');
    final (:code, until: _, trouble: _) = await phone.sync.invite(unlocked: {});
    server.asked.clear();
    await expectLater(tv.sync.join(code!, unlocked: {}), throwsStateError);
    await expectLater(tv.sync.invite(unlocked: {}), throwsStateError);
    expect(server.asked, isEmpty);
    expect(tv.state.isOn, isFalse);
    expect(await tv.sync.join(code, unlocked: {maya.id}), isNull);
    await until(() => tv.state.others.isNotEmpty);
  });

  test('a server that is away is said, and nothing breaks', () async {
    await join();
    server.isAway = true;
    tv.start();
    tv.sync.start();
    await until(() => tv.state.notice == SyncNotice.later);
    expect(tv.state.isOn, isTrue);
    server.isAway = false;
    tv.start();
    expect(tv.state.notice, isNull);
  });

  test('a store that can’t be read stops it, and loses nothing', () async {
    await join();
    tv.secrets.failReads = true;
    tv.start();
    tv.sync.start();
    await until(() => tv.state.notice == SyncNotice.stuck);
    expect(tv.secrets.entries, contains(SecureKeys.syncSecret));
    expect(tv.state.others, hasLength(1));
  });

  test('ended everywhere, the others say so until they begin anew', () async {
    phone.watch('a film');
    await join();
    await until(() => tv.titles.length == 1);
    expect(await phone.sync.endEverywhere(), isTrue);
    expect(phone.state.isOn, isFalse);
    expect(phone.state.notice, isNull);
    tv.start();
    tv.sync.start();
    await until(() => !tv.state.isOn);
    expect(tv.state.notice, SyncNotice.gone);
    expect(tv.secrets.entries, isEmpty);
    expect(tv.titles, hasLength(1));
    tv.start();
    expect(tv.state.notice, SyncNotice.gone);
    await tv.sync.turnOn();
    expect(tv.state.notice, isNull);
    expect(tv.state.isOn, isTrue);
  });

  test('ended here, it asks nobody, and the others go on', () async {
    await join();
    server.asked.clear();
    await tv.sync.endHere();
    expect(server.asked, isEmpty);
    expect(tv.state.isOn, isFalse);
    expect(tv.secrets.entries, isEmpty);
    expect(tv.settings.peek(PrefKeys.syncState), isNull);
    expect(server.spaces, 1);
    expect(phone.state.isOn, isTrue);
  });

  test('it has ended too where the key can’t be deleted', () async {
    await join();
    tv.secrets.failDeletes = true;
    await tv.sync.endHere();
    expect(tv.state.isOn, isFalse);
    expect(tv.settings.peek(PrefKeys.syncState), isNull);
    expect(tv.secrets.entries, contains(SecureKeys.syncSecret));
    // The same where another device has ended it.
    tv.secrets.failDeletes = false;
    await tv.sync.turnOn();
    final (:code, until: _, trouble: _) = await phone.sync.invite(unlocked: {});
    expect(await tv.sync.join(code!, unlocked: {}), isNull);
    await until(() => tv.state.others.isNotEmpty);
    await phone.sync.endEverywhere();
    tv.secrets.failDeletes = true;
    tv.start();
    tv.sync.start();
    await until(() => !tv.state.isOn);
    expect(tv.state.notice, SyncNotice.gone);
    await tv.sync.turnOn();
    expect(tv.state.isOn, isTrue);
  });

  test('one that leaves goes off the others’ list', () async {
    await join();
    phone.start();
    phone.sync.start();
    await until(() => phone.state.others.isNotEmpty);
    await tv.sync.leave();
    expect(tv.state.isOn, isFalse);
    phone.start();
    phone.sync.start();
    await until(() => phone.state.others.isEmpty);
    expect(phone.state.isOn, isTrue);
  });

  test('what another device has installed is wanted here', () async {
    const id = ExtensionId(ExtensionSystem.skystream, 'made.up');
    await join();
    final from = removedKeyOf('https://one.example/repo.json');
    phone.records.change(PortableKind.extension, id.key, {
      'installed': true,
      'from': from,
    }, at: DateTime.now());
    phone.start();
    phone.sync.start();
    await until(() => phone.state.others.isNotEmpty);
    tv.start();
    tv.sync.start();
    List<String> wanted() => tv.settings.peek(PrefKeys.extensionsWanted);
    await until(() => wanted().isNotEmpty);
    expect(wanted(), ['sync $from ${id.key}']);
    // Not for longer than the sync lasts.
    await tv.sync.leave();
    await until(() => wanted().isEmpty);
  });

  test('a build without a server offers and asks nothing', () async {
    await join();
    tv.start(isOffered: false);
    expect(tv.state.isOn, isFalse);
    server.asked.clear();
    tv.sync.start();
    await pumpEventQueue();
    expect(server.asked, isEmpty);
  });

  group('Another server:', () {
    ServerAddress? used(_Device device) => device.app.read(serverInUseProvider);
    String? kept(_Device device) => device.settings.peek(PrefKeys.syncServer);

    test('entered on a device that syncs with nobody, both go over it from '
        'then on, and after a new start', () async {
      await moveSync(phone.app.read, _own);
      expect((used(phone), kept(phone)), (_own, _own.text));
      expect(phone.state.isOn, isFalse);
      await moveSync(tv.app.read, _own);
      await join();
      expect(server.asked, isEmpty);
      expect(own.spaces, 1);
      phone.start();
      expect(used(phone), _own);
      phone.sync.start();
      await until(() => phone.state.others.isNotEmpty);
      expect(server.asked, isEmpty);
    });

    test('a device in a sync leaves it, and begins one of its own over the '
        'new one', () async {
      phone.watch('a film');
      await join();
      await until(() => tv.titles.isNotEmpty);
      final secret = tv.secrets.entries[SecureKeys.syncSecret];
      await moveSync(tv.app.read, _own);
      expect(tv.state.isOn, isTrue);
      expect(tv.state.others, isEmpty);
      expect(tv.secrets.entries[SecureKeys.syncSecret], isNot(secret));
      expect(tv.titles, hasLength(1), reason: 'what is on it stays');
      // The others hear of it, and go on.
      phone.start();
      phone.sync.start();
      await until(() => phone.state.others.isEmpty);
      expect(phone.state.isOn, isTrue);
      expect(own.asked, isEmpty, reason: 'it hears of it with the first code');
      final (:code, until: _, :trouble) = await tv.sync.invite(unlocked: {});
      expect((code != null, trouble), (true, null));
      expect(own.spaces, 1);
    });

    test('a device that can’t leave its sync stays, over the server that it '
        'has', () async {
      await join();
      tv.settings.refuses = (name, _) => name == PrefKeys.syncState.name;
      await expectLater(moveSync(tv.app.read, _own), throwsStateError);
      expect((used(tv), kept(tv)), (_ours, null));
      // What is stored says that it is in the old one, and names no other server.
      tv
        ..start()
        ..sync.start();
      await pumpEventQueue();
      expect((used(tv), kept(tv)), (_ours, null));
      expect(own.asked, isEmpty);
    });

    test('an app that has none any more doesn’t show the old sync to the one '
        'that is entered', () async {
      await join();
      tv.start(isOffered: false);
      expect(tv.state.isOn, isFalse);
      tv.told.clear();
      await moveSync(tv.app.read, _own);
      expect(tv.told, contains('it is in none'));
      tv.sync.start();
      await pumpEventQueue();
      expect(own.asked, isEmpty);
      expect((tv.state.isOn, tv.state.notice), (false, null));
      expect(tv.secrets.entries, isEmpty);
    });

    test('nor after a link whose code nobody knows', () async {
      await join();
      tv.start(isOffered: false);
      expect(
        await joinOver(tv.app.read, _own, 'K7QM 4TXA K7QM', unlocked: {}),
        SyncTrouble.wrongCode,
      );
      expect(tv.state.isOn, isFalse, reason: 'its server isn’t there');
      server.asked.clear();
      await moveSync(tv.app.read, _own);
      expect(used(tv), _own);
      await pumpEventQueue();
      expect((tv.state.isOn, tv.space), (false, null));
      expect([...server.asked, ...own.asked], ['take']);
    });

    test('one that can’t be kept is not in use, and the sync can be turned on '
        'over the old one', () async {
      phone.settings.refuses = (name, value) =>
          name == PrefKeys.syncServer.name && value != null;
      await expectLater(moveSync(phone.app.read, _own), throwsStateError);
      expect((used(phone), kept(phone)), (_ours, null));
      await phone.sync.turnOn();
      expect(phone.state.isOn, isTrue);
    });

    test('back to SkyStream’s is kept as nothing', () async {
      await moveSync(phone.app.read, _own);
      await moveSync(phone.app.read, null);
      expect((used(phone), kept(phone)), (_ours, null));
      await moveSync(phone.app.read, _ours);
      expect(kept(phone), isNull);
    });

    test('an app without SkyStream’s offers both once there is one, and '
        'neither without', () async {
      phone.start(isOffered: false);
      expect(phone.app.read(syncOfferedProvider), isFalse);
      await moveSync(phone.app.read, _own);
      expect(phone.app.read(syncOfferedProvider), isTrue);
      await phone.sync.turnOn();
      expect(phone.state.isOn, isTrue);
      await moveSync(phone.app.read, null);
      expect(phone.app.read(syncOfferedProvider), isFalse);
      expect(phone.state.isOn, isFalse);
    });

    test('an entry that can’t be read isn’t SkyStream’s', () async {
      await phone.settings.set(PrefKeys.syncServer, 'http://own.example');
      phone.start();
      expect(used(phone), isNull);
      expect(phone.app.read(syncOfferedProvider), isFalse);
    });

    test('that the last sync has ended was said of the old one', () async {
      await join();
      await phone.sync.endEverywhere();
      tv.start();
      tv.sync.start();
      await until(() => tv.state.notice == SyncNotice.gone);
      await moveSync(tv.app.read, _own);
      expect(tv.state.notice, isNull);
      expect(tv.state.isOn, isFalse);
    });

    group('joined over it,', () {
      late String code;
      setUp(() async {
        await moveSync(phone.app.read, _own);
        phone.watch('a film');
        code = (await phone.sync.invite(unlocked: {})).code!;
        server.asked.clear();
        own.asked.clear();
      });

      Future<SyncTrouble?> come(String code) =>
          joinOver(tv.app.read, _own, code, unlocked: {});

      test('a device uses the same one from then on', () async {
        expect(await come(code), isNull);
        expect((used(tv), kept(tv)), (_own, _own.text));
        await until(() => tv.state.others.isNotEmpty);
        expect(tv.titles, isNotEmpty);
        expect(tv.state.others.single.name, 'Phone');
        expect(server.asked, isEmpty);
        tv.start();
        tv.sync.start();
        await pumpEventQueue();
        expect(tv.state.isOn, isTrue);
        expect(server.asked, isEmpty);
      });

      test('a device that had a sync by itself, and a code out, tells the new '
          'one nothing of that, and stays there when it doesn’t come '
          'in', () async {
        await tv.sync.turnOn();
        final (code: first, until: _, trouble: _) = await tv.sync.invite(
          unlocked: {},
        );
        final secret = tv.secrets.entries[SecureKeys.syncSecret];
        final state = tv.settings.peek(PrefKeys.syncState);
        own.asked.clear();
        expect(await come('K7QM 4TXA K7QM'), SyncTrouble.wrongCode);
        expect(own.asked, ['take'], reason: 'the code, and nothing else');
        expect((used(tv), kept(tv)), (_ours, null));
        expect(tv.secrets.entries[SecureKeys.syncSecret], secret);
        expect(tv.settings.peek(PrefKeys.syncState), state);
        // It goes on over the old one: its own code still lets somebody in.
        final laptop = _Device({_ours: server}, 'Laptop')..start();
        addTearDown(laptop.stop);
        expect(await laptop.sync.join(first!, unlocked: {}), isNull);
        // It has told of itself by then. The TV asks at once, and then not so soon.
        await until(() => laptop.state.others.isNotEmpty);
        tv.start();
        tv.sync.start();
        await until(() => tv.state.others.isNotEmpty);
        expect(own.asked, ['take']);
      });

      test('a server that isn’t there changes nothing', () async {
        own.isAway = true;
        expect(await come(code), SyncTrouble.unreachable);
        expect((used(tv), kept(tv)), (_ours, null));
        expect(tv.state.isOn, isFalse);
      });

      for (final name in [PrefKeys.syncState.name, PrefKeys.syncServer.name]) {
        test('storage that fails on the way leaves the old one, which never '
            'hears of the new sync: $name', () async {
          await tv.sync.turnOn();
          tv.settings.refuses = (refused, value) =>
              refused == name && value != null;
          tv.told.clear();
          await expectLater(come(code), throwsStateError);
          // Else all that is done here later counted as done while it joins.
          expect(
            tv.told,
            containsAllInOrder([
              'it joins',
              'it has not joined',
              'it is in none',
            ]),
          );
          tv.settings.refuses = null;
          void expectOld() {
            expect((used(tv), kept(tv)), (_ours, null));
            expect((tv.state.isOn, tv.space), (false, null));
          }

          expectOld();
          // Whoever presses the button again: the code is used up.
          expect(await come(code), SyncTrouble.wrongCode);
          expectOld();
          tv
            ..start()
            ..sync.start();
          await pumpEventQueue();
          expectOld();
          expect(tv.shown, isEmpty);
          expect(server.asked, isEmpty);
          // It can begin anew there.
          await tv.sync.turnOn();
          final (code: another, until: _, trouble: _) = await tv.sync.invite(
            unlocked: {},
          );
          expect(another, isNotNull);
          expect(tv.shown.toSet(), {(_ours, tv.space!)});
        });
      }

      test('the start’s own round waits while the code is tried', () async {
        await tv.sync.turnOn();
        await tv.sync.invite(unlocked: {});
        final old = tv.space!;
        tv
          ..start()
          ..shown.clear()
          ..holdsTake = Completer();
        final coming = come(code);
        await pumpEventQueue();
        tv.sync
          ..start()
          ..look();
        await expectLater(tv.sync.invite(unlocked: {}), throwsStateError);
        await expectLater(
          joinOver(tv.app.read, _own, code, unlocked: {}),
          throwsStateError,
          reason: 'one at a time',
        );
        expect(tv.shown, isEmpty);
        tv.holdsTake!.complete();
        expect(await coming, isNull);
        await until(() => tv.titles.isNotEmpty);
        expect(tv.space, phone.space);
        expect(tv.shown, isNot(contains((_ours, old))));
        expect(tv.shown.toSet(), {(_own, phone.space!)});
      });

      test('an old round that is answered late changes nothing of the new '
          'sync', () async {
        await tv.sync.turnOn();
        await tv.sync.invite(unlocked: {});
        tv
          ..start()
          ..shown.clear()
          ..holdsAsk = Completer();
        tv.sync.start();
        await until(() => tv.shown.isNotEmpty);
        final late = tv.holdsAsk!;
        tv.holdsAsk = null;
        expect(await come(code), isNull);
        late.complete();
        // The titles come first, and who is there is shown at the round's end.
        await until(() => tv.state.others.isNotEmpty);
        expect(tv.titles, isNotEmpty);
        expect(tv.space, phone.space);
        expect(tv.state.others.single.name, 'Phone');
        expect(used(tv), _own);
      });

      test('ended meanwhile, it comes into nothing', () async {
        await tv.sync.turnOn();
        tv.holdsTake = Completer();
        final coming = come(code);
        await pumpEventQueue();
        await tv.sync.endHere();
        tv.holdsTake!.complete();
        expect(await coming, SyncTrouble.unreachable);
        expect((used(tv), kept(tv)), (_ours, null));
        expect((tv.state.isOn, tv.space), (false, null));
        await tv.sync.turnOn();
        expect(tv.state.isOn, isTrue);
      });

      test('nobody comes in past a PIN that is set here', () async {
        final maya = await tv.profiles.make(name: 'Maya');
        await tv.profiles.setPin(maya.id, '4711');
        await expectLater(come(code), throwsStateError);
        expect(own.asked, isEmpty);
      });

      test('SkyStream’s is one like the others', () async {
        await moveSync(tv.app.read, _own);
        final laptop = _Device({_ours: server}, 'Laptop')..start();
        addTearDown(laptop.stop);
        final (:code, until: _, trouble: _) = await laptop.sync.invite(
          unlocked: {},
        );
        expect(await joinOver(tv.app.read, _ours, code!, unlocked: {}), isNull);
        expect((used(tv), kept(tv)), (_ours, null));
      });
    });
  });
}

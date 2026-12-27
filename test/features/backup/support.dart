import 'dart:async' show Completer;
import 'dart:typed_data' show Uint8List;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/in_memory.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/files/user_files.dart';
import 'package:skystream/common/profiles/last_restore.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/features/backup/application/backup_contents.dart';
import 'package:skystream/features/backup/application/backups.dart';

import '../../support/memory_secure_store.dart';
import '../profiles/support.dart' show deviceOverrides, mayaId, raviId;
import '../sync/support/stand_in_sync.dart';

export '../profiles/support.dart'
    show mayaId, raviId, typePin, useDeviceSettings;

/// Made up for these tests.
const backupPassword = 'zwei Löffel Honig';

/// The files of a device, as a test wants them.
final class FakeUserFiles implements UserFiles {
  /// What was saved or kept, by its name.
  final Map<String, Uint8List> written = {};

  /// What [save] and [keep] do instead, when they are to fail.
  Object? failure;

  /// Whether the person leaves the window where they save.
  bool leaves = false;

  /// What the person picks, or null when they leave the window.
  Uint8List? picked;

  /// What [pick] fails with.
  Object? pickFailure;

  /// What lies in a TV's folder, and what is there once every file may be seen.
  Map<String, Uint8List> folder = {};
  Map<String, Uint8List>? all;

  int asked = 0;

  Future<String?> _write(String name, Uint8List bytes) async {
    if (failure case final failure?) throw failure;
    if (leaves) return null;
    written[name] = bytes;
    return name;
  }

  @override
  Future<String?> save(
    String name,
    Uint8List bytes, {
    required String title,
    required String mimeType,
  }) => _write(name, bytes);

  @override
  Future<String> keep(
    String name,
    Uint8List bytes, {
    required String mimeType,
  }) async => 'Download/Skystream/${await _write(name, bytes)}';

  @override
  Future<Uint8List?> pick({required String title, required int most}) async {
    if (pickFailure case final failure?) throw failure;
    return picked;
  }

  @override
  Future<List<KeptFile>> kept(String ending) async => [
    for (final name in folder.keys)
      if (name.endsWith(ending))
        (name: name, path: '/$name', changedAt: DateTime(2026, 12, 27, 21, 24)),
  ];

  @override
  Future<bool> askToSeeAll() async {
    asked++;
    final all = this.all;
    if (all == null) return false;
    folder = all;
    return true;
  }

  @override
  Future<Uint8List> read(KeptFile file, {required int most}) async =>
      folder[file.name]!;
}

/// Two devices' worth of things: [Household.full] has three people with
/// something of everything, the second behind the PIN 4711.
final class Household {
  Household({
    List<Profile> profiles = const [],
    this.isSyncOffered = false,
    SyncState sync = const SyncState(),
  }) : sync = StandInSync(sync) {
    store = InMemoryProfileStore(
      profiles: profiles.isEmpty
          ? const [Profile(id: Profile.firstId, position: 0)]
          : profiles,
      pins: {
        for (final profile in profiles)
          if (profile.hasPin) profile.id: '4711',
      },
      clock: () => now,
    );
    addTearDown(LastRestore.forget);
  }

  factory Household.full() {
    final home = Household(
      profiles: const [
        Profile(id: Profile.firstId, position: 0, name: 'Akira'),
        Profile(id: mayaId, position: 1, name: 'Maya', hasPin: true),
        Profile(id: raviId, position: 2, name: 'Ravi'),
      ],
    );
    final add = home.add;
    add(PortableKind.profile, Profile.firstId, {
      PortableFields.name: 'Akira',
      PortableFields.position: 0,
    });
    add(PortableKind.profile, mayaId, {
      PortableFields.name: 'Maya',
      PortableFields.position: 1,
      PortableFields.lock: {'salt': 'aa', 'hash': 'bb', 'passes': 1},
    });
    add(PortableKind.profile, raviId, {
      PortableFields.name: 'Ravi',
      PortableFields.position: 2,
    });
    for (final id in [Profile.firstId, mayaId, raviId]) {
      add(PortableKind.title, 'film-a', {'at': 1}, profile: id);
      add(PortableKind.episode, 'show-1', {'at': 2}, profile: id);
      add(PortableKind.bookmark, 'film-a', {'name': 'A'}, profile: id);
    }
    add(PortableKind.title, 'film-b', {'at': 3}, profile: raviId);
    // The same episode with a place and a mark is one episode.
    add(PortableKind.watched, 'show-1', {'on': true}, profile: raviId);
    add(PortableKind.watched, 'show-2', {'on': true}, profile: raviId);
    add(PortableKind.search, 'comet', {'at': 4}, profile: raviId);
    add(PortableKind.collection, 'c1', {'name': 'Sunday'}, profile: raviId);
    add(PortableKind.collectionTitle, 'c1:film-a', {
      PortableFields.position: 0,
    }, profile: raviId);
    add(PortableKind.repository, 'cloudstream:r1', {
      PortableFields.system: ExtensionSystem.cloudstream.name,
      PortableFields.name: 'One',
    });
    // One that was removed is known by a hash, and has no name.
    add(PortableKind.repository, 'cloudstream:r2', {
      PortableFields.system: ExtensionSystem.cloudstream.name,
      'removed': 'hash',
    });
    add(PortableKind.repository, 'stremio:a1', {
      PortableFields.system: ExtensionSystem.stremio.name,
      PortableFields.name: 'An add-on',
      PortableFields.addonAddress: 'https://addon.example/x/manifest.json',
    });
    add(PortableKind.extension, 'cloudstream:p1', {
      PortableFields.system: ExtensionSystem.cloudstream.name,
      PortableFields.name: 'P1',
      PortableFields.isInstalled: true,
    });
    add(PortableKind.extension, 'cloudstream:p2', {
      PortableFields.system: ExtensionSystem.cloudstream.name,
      PortableFields.name: 'P2',
      PortableFields.isInstalled: false,
    });
    add(PortableKind.extensionData, 'cloudstream:p1:x', {'value': 'y'});
    add(PortableKind.setting, PrefKeys.playerSeekDuration.name, {'value': 15});
    add(PortableKind.secret, 'made-up', {'value': 'made-up-value'});
    return home;
  }

  final InMemoryPortableRecords records = InMemoryPortableRecords();
  final MemorySecureStore secrets = MemorySecureStore();
  late final InMemoryProfileStore store;
  final FakeUserFiles files = FakeUserFiles();

  /// Whether the build has a server, and how it syncs over that.
  final bool isSyncOffered;
  final StandInSync sync;

  /// Holds up what would run in an isolate until it completes.
  Completer<void>? gate;

  /// The time on it. What [add] adds is older.
  DateTime now = DateTime(2026, 12, 28, 9, 5);

  late final ProviderContainer container = _container();

  ProviderContainer _container() {
    final container = ProviderContainer(
      overrides: [
        ...deviceOverrides,
        profileStoreProvider.overrideWithValue(store),
        portableRecordsProvider.overrideWithValue(records),
        userFilesProvider.overrideWithValue(files),
        backupsProvider.overrideWith((ref) => backups()),
        syncOfferedProvider.overrideWithValue(isSyncOffered),
        syncProvider.overrideWith(() => sync),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Without isolates where [isInline], as a widget's test needs it.
  Backups backups({
    bool isInline = true,
    int mostRecords = kBackupMostRecords,
  }) => isInline
      ? Backups(
          records: records,
          profiles: store,
          secrets: secrets,
          system: BackupSystem.macos,
          version: () async => '3.0.0 +1',
          now: () => now,
          mostRecords: mostRecords,
          run: <R>(work) async {
            await gate?.future;
            return work();
          },
        )
      : Backups(
          records: records,
          profiles: store,
          secrets: secrets,
          system: BackupSystem.macos,
          version: () async => '3.0.0 +1',
          now: () => now,
        );

  void add(
    PortableKind kind,
    String key,
    Map<String, Object?>? body, {
    String? profile,
    DateTime? at,
  }) => records.change(
    kind,
    key,
    body,
    at: at ?? now.subtract(const Duration(days: 1)),
    profile: profile,
  );

  /// Everything that is here, as text that can be compared.
  Set<String> get all => {
    for (final record in records.records)
      '${record.id} ${PortableRecord.textOf(record.body!)}',
  };

  /// The keys of [kind], of [profile] or of nobody.
  Set<String> keysOf(PortableKind kind, {String? profile}) => {
    for (final record in records.records)
      if (record.kind == kind && record.profile == profile) record.key,
  };
}

/// Everybody of [Household.full].
const everybody = {Profile.firstId, mayaId, raviId};

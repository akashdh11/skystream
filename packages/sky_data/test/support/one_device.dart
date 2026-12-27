import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';

/// A secure store in memory, which can be told not to answer.
final class KeptSecrets implements SecureStore {
  final Map<String, String> values = {};
  bool answers = true;

  /// Whether it deletes, or fails as when no plain copy can be made either.
  bool deletes = true;

  /// The names it doesn't write under.
  final Set<String> closed = {};

  @override
  Future<String?> read(String key) async =>
      answers ? values[key] : throw StateError('locked');

  @override
  Future<void> write(String key, String value) async =>
      closed.contains(key) ? throw StateError('locked') : values[key] = value;

  @override
  Future<void> delete(String key) async =>
      deletes ? values.remove(key) : throw StateError('locked');
}

/// Everything of a person's and of the profiles' on one device, over databases
/// and settings of its own, as the app puts it together.
final class OneDevice {
  OneDevice._({
    required this.directory,
    required this.shared,
    required this.settings,
    required this.openId,
    required this.clock,
    required this.secrets,
  });

  /// Opens the device whose files lie in [directory], a new one without it, with
  /// the profile [openId]. It is closed when the test ends.
  static Future<OneDevice> open({
    required DateTime Function() clock,
    String openId = Profile.firstId,
    OneDevice? again,
  }) async {
    final Directory directory;
    final Preferences settings;
    if (again == null) {
      directory = Directory.systemTemp.createTempSync('one_device_');
      addTearDown(() => directory.deleteSync(recursive: true));
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      settings = await Preferences.open();
    } else {
      (directory, settings) = (again.directory, again.settings);
      await again.close();
    }
    final shared = _database(
      File('${directory.path}/${ProfileNames.file(Profile.firstId)}'),
    );
    ChangeLog.of(shared, clock: ChangeClock(clock: clock));
    final device = OneDevice._(
      directory: directory,
      shared: shared,
      settings: settings,
      openId: openId,
      clock: clock,
      secrets: again?.secrets ?? KeptSecrets(),
    );
    addTearDown(device.close);
    return device;
  }

  static AppDatabase _database(File file) => AppDatabase(NativeDatabase(file));

  final Directory directory;
  final AppDatabase shared;

  /// The device's settings, by the names they are stored under.
  final Preferences settings;
  final String openId;
  final DateTime Function() clock;
  final KeptSecrets secrets;

  /// What the open profile's pages have.
  late final ProfileData data = () {
    if (openId == Profile.firstId) return _over(shared);
    final db = _database(
      File('${directory.path}/${ProfileNames.file(openId)}'),
    );
    ChangeLog.of(db, clock: ChangeLog.of(shared).clock);
    return _over(db);
  }();

  /// The stores that say themselves when something was, by the test's clock: the
  /// device's own is ahead of it or behind, whenever the test runs.
  ProfileData _over(AppDatabase db) => ProfileData(
    db: db,
    history: HistoryStore(db),
    episodeWatch: EpisodeWatchStore(db, clock: clock),
    bookmarks: BookmarkStore(db),
    searches: SearchHistoryStore(db, clock: clock),
  );

  late final ProfileFiles files = ProfileFiles(
    directory: directory,
    shared: shared,
    openId: openId,
    open: data,
    opens: _database,
  );

  Future<void> erase(String id) =>
      eraseProfile(id, files: files, settings: settings, secrets: secrets);

  late final DriftProfileStore profiles = DriftProfileStore(
    shared,
    settings: settings,
    erase: erase,
    clock: clock,
    runInWorker: runHere,
  );

  late final ExtensionRepositoryStore repositories = ExtensionRepositoryStore(
    shared,
    runInWorker: runHere,
  );
  late final ExtensionPluginStore plugins = ExtensionPluginStore(
    shared,
    runInWorker: runHere,
  );
  late final ExtensionDataStore extensionData = ExtensionDataStore(shared);

  late final DriftPortableRecords records = DriftPortableRecords(
    shared: shared,
    files: files,
    profiles: profiles,
    settings: settings,
    secrets: secrets,
    repositories: repositories,
    plugins: plugins,
    extensionData: extensionData,
  );

  bool _isClosed = false;

  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    files.close();
    if (openId != Profile.firstId) await data.db.close();
    await shared.close();
  }

  // --- What a person does ---

  Future<void> bookmark(String url, {String? title, ProfileData? on}) =>
      (on ?? data).bookmarks.add(
        Bookmark(
          url: url,
          title: title ?? 'Title $url',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: clock().millisecondsSinceEpoch,
        ),
      );

  Future<void> watch(String url, int minutes) => data.history.saveProgress(
    HistoryEntry(
      titleUrl: url,
      title: 'Title $url',
      posterUrl: '',
      contentType: 'movie',
      positionMs: minutes * 60000,
      durationMs: 6000000,
      lastStreamUrl: 'https://this.device/$url',
      updatedAtMs: clock().millisecondsSinceEpoch,
    ),
  );

  Future<void> addon(String address, {String name = 'Add-on'}) =>
      repositories.upsert(
        ExtensionRepository(
          system: ExtensionSystem.stremio,
          url: address,
          kind: ExtensionRepository.addonKind,
          state: ExtensionRepository.activeState,
          name: name,
          addedAt: clock(),
        ),
      );

  // --- What stands here ---

  Future<Set<String>> bookmarks([String id = Profile.firstId]) => files.on(
    id,
    (data) async => {for (final each in await data.bookmarks.all()) each.url},
  );

  Future<int?> minutesOf(String url) async =>
      switch (await data.history.title(url)) {
        final entry? => entry.positionMs ~/ 60000,
        null => null,
      };

  /// Every record from [after] on, [most] at a time, with where the next ones
  /// begin.
  Future<({List<PortableRecord> records, String next})> read({
    String? after,
    PortableScope scope = PortableScope.sync,
    Set<String> unlocked = const {},
    int most = 2,
  }) async {
    final all = <PortableRecord>[];
    var next = after;
    while (true) {
      final page = await records.read(
        scope: scope,
        now: clock(),
        after: next,
        most: most,
        unlocked: unlocked,
      );
      expect(page.records.length, lessThanOrEqualTo(most));
      // As text and back, as every record travels.
      all.addAll([
        for (final record in page.records)
          PortableRecord.fromJson(jsonDecode(jsonEncode(record.toJson())))!,
      ]);
      next = page.next;
      if (page.isLast) return (records: all, next: next);
    }
  }

  Future<MergeOutcome> take(List<PortableRecord> records) =>
      this.records.mergeIn(records, now: clock());

  /// Gives everything that is here to [other].
  Future<MergeOutcome> tell(OneDevice other) async =>
      other.take((await read()).records);

  /// All that a sync would send, but for the times: the same on two devices that
  /// have told each other everything.
  Future<Map<String, String>> state() async => {
    for (final record in (await read(most: 100)).records)
      if (!record.isDeleted)
        '${record.id}': PortableRecord.textOf(
          {...record.body!}
            ..removeWhere((key, _) => PortableFields.own.contains(key)),
        ),
  };
}

/// Runs [work] where it is called, in place of a worker.
Future<R> runHere<R>(FutureOr<R> Function() work) async => work();

/// The SkyStream plugin [name].
ExtensionId plugin(String name) => ExtensionId(ExtensionSystem.skystream, name);

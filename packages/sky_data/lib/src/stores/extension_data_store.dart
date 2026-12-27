import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, addressKeyOf;

import '../db/app_database.dart';
import 'extension_settings_home.dart';
import 'extension_statements.dart' show readPlugin, writePlugin;
import 'nuvio_shares.dart' show isNuvioOldKey;
import 'store_support.dart';

/// A SkyStream plugin that has other settings since a swap that never ended is
/// settled ([ExtensionDataStore.settled]), and whether its website address is
/// another one too, so that its row has changed.
typedef SettledSettings = ({ExtensionId id, bool hasMovedAddress});

/// What extensions keep for themselves: one row per key in `ExtensionData`, as
/// v2 kept it in `extension_data_box`, under the key as it was
/// (`storage_service.dart:329-339`).
///
/// **Keys.** A key is kept as it is. v2 formed it as `<storageNamespace>::<key>`
/// for a plugin's own storage and as `<packageName>:<key>` for its preferences
/// (`js_engine.dart:407-488`); a flat key, with no `:` in it, is from before
/// keys were attributed, and v2 never reads one back.
///
/// **A Nuvio scraper's settings** are in the same table, and `NuvioSettingsStore`
/// is the way to them: it alone knows whose they are. Those that the v2 import
/// writes are under `nuvio/<scraperId>`, and one of its repository's own has a
/// key that is the app's own (below). A `/` is in no package name
/// (`^[A-Za-z0-9][A-Za-z0-9._-]*$`) and in no storage namespace of v2's, so no
/// key a SkyStream plugin forms is one or starts like one: no plugin reaches
/// those settings, which can hold a credential.
///
/// **Whose they are** (plan 6C, 6C-13). A SkyStream plugin's settings belong to
/// the address its code came from, which a row of the app's own says; what
/// another address's code left is set aside in rows of the app's own. Neither
/// is a setting: no read here gives one, and no write makes one. See
/// [replacing].
///
/// **Owners.** Each row records an owner, so that [removeOwner] can remove
/// all of an owner's keys at once: for [set], the owner of its key, [ownerOf];
/// for [setOwned], the owner it is given, whatever the key holds (the settings
/// v2 left of a Nuvio scraper are owned by their whole key, `nuvio/<scraperId>`,
/// in which [ownerOf] finds none). One SkyStream plugin has two owners: v2 wrote
/// its package name in one shape (`com.foo.bar`) and its storage namespace in
/// the other (`com_foo_bar`), and a name can be spelled so itself:
/// [removeSettingsOf] removes everything one kept in one transaction.
///
/// **Values.** A value is any text, and the empty string is a value. [set]
/// with null deletes the key, as v2's `setExtensionData(key, null)` did.
///
/// **Times.** Each [set], [setOwned] or [change] to a value reads the clock
/// once, when it runs, and stamps the row with that time, `updatedAtMs`.
///
/// **No bound.** v2 never pruned this box, and neither does the store.
///
/// **Switches.** The switch v2 gave each provider inside a SkyStream plugin is
/// one of the plugin's preferences, `<packageName>:_provider_enabled_<id>`:
/// [providersOff] tells which are off.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every value in memory, but for a Nuvio scraper's settings, and answers
/// [peek] at once; before that it throws a [StateError]. The view changes only
/// after a write has committed, and is built from the rows the database
/// returned. A write's future completes only after the view has changed, so a
/// caller that awaits a write reads it back. The writes and the warm-up run one
/// at a time, so a write issued while [warm] pages lands after the view is
/// built, and is in it. A write that fails changes neither the table nor the
/// view. The view sees only writes made through this store: the v2 importer
/// writes the table directly, so the app warms the view after the import. Call
/// the writes outside any transaction of your own, which could still roll back
/// after the view has changed.
class ExtensionDataStore {
  /// A store over [db]'s extension data. Each [set] of a value stamps it with
  /// [clock], the device's clock when none is given.
  ExtensionDataStore(AppDatabase db, {DateTime Function()? clock})
    : _db = db,
      _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Every write, the warm-up, [valuesOf] and [keysUnder] run through this
  /// queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final WarmUp _warmUp = WarmUp('ExtensionDataStore');
  Map<String, String> _values = {};

  /// The owner of [key]: the text before its first `:`, or null when there is
  /// none or it is empty.
  ///
  /// That is the namespace of `<ns>::<k>` and the package name of `<pkg>:<k>`,
  /// whatever `<k>` holds, `::` included: v2's namespaces and package names
  /// hold no `:` (`js_engine.dart:940-943`), so the first one ends the owner.
  /// A key with no owner is a flat one.
  static String? ownerOf(String key) {
    final colon = key.indexOf(':');
    return colon > 0 ? key.substring(0, colon) : null;
  }

  /// The two owners one SkyStream plugin's data sits under: its [packageName]
  /// (its preferences, `<packageName>:<key>`) and its own storage's
  /// (`<owner>::<key>`), which no other plugin has.
  ///
  /// The storage's was a namespace that two names could share in v2
  /// ([v2StorageNamespace]): `com.foo.bar` and `com.foo-bar` both had
  /// `com_foo_bar`. It belongs to the one name that is spelled with a dot
  /// wherever it has a `_`; each other name's storage is its own, under
  /// `<packageName>/` (plan 6C, 6C-13). The import moves what v2 kept for one
  /// along.
  static List<String> skyStreamOwners(String packageName) {
    final namespace = v2StorageNamespace(packageName);
    return [
      packageName,
      namespace.replaceAll('_', '.') == packageName
          ? namespace
          : '$packageName/',
    ];
  }

  /// Whether `<packageName>::<key>` is in another plugin's storage: the name is
  /// spelled as a namespace, `com_foo_bar`, which belongs to the one with the
  /// dots. For every other name it is something of its own.
  static bool isAnothersStorage(String packageName) =>
      v2StorageNamespace(packageName) == packageName &&
      packageName.contains('_');

  /// What v2 kept the storage of [packageName] under: the package name with
  /// every character outside `[a-zA-Z0-9]` turned into `_`, cut at its first
  /// `__` (`extension_manager.dart:105-108`, `js_engine.dart:938-943`).
  static String v2StorageNamespace(String packageName) {
    final namespace = packageName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final cut = namespace.indexOf('__');
    return cut < 0 ? namespace : namespace.substring(0, cut);
  }

  // --- Writes ---

  /// Sets the value of [key], replacing the whole row, or deletes the key when
  /// [value] is null. Deleting a key that is not there is no error.
  ///
  /// [onlyIf] is asked when the write's turn has come: a no drops it ([handsOf]).
  Future<void> set(String key, String? value, {bool Function()? onlyIf}) {
    _ensureSetting(key);
    return _queue.run(() async {
      if (onlyIf != null && !onlyIf()) return;
      if (value == null) {
        final removed = await (_db.delete(
          _db.extensionData,
        )..where((t) => t.key.equals(key))).goAndReturn();
        _updateView(removed: [for (final row in removed) row.key]);
        return;
      }
      final saved = await _db
          .into(_db.extensionData)
          .insertReturning(
            extensionDataRow(
              key,
              value,
              updatedAtMs: _clock().millisecondsSinceEpoch,
            ),
            mode: InsertMode.insertOrReplace,
          );
      _updateView(written: [saved]);
    });
  }

  /// Like [set], but the row's owner is [owner] rather than the one [ownerOf]
  /// finds in [key]: a Nuvio scraper's settings are owned by their whole key,
  /// `nuvio/<scraperId>`, in which [ownerOf] finds none (or, with a `:` in the
  /// scraper id, another). An empty [owner] is no owner. A null [value]
  /// deletes the key, whoever owned it. The synchronous view follows exactly
  /// as [set]'s does.
  Future<void> setOwned(String key, String? value, {required String owner}) {
    if (value == null) return set(key, null);
    _ensureSetting(key);
    return _queue.run(() async {
      final saved = await _db
          .into(_db.extensionData)
          .insertReturning(
            ExtensionDataCompanion(
              key: Value(key),
              owner: Value(owner.isEmpty ? null : owner),
              value: Value(value),
              updatedAtMs: Value(_clock().millisecondsSinceEpoch),
            ),
            mode: InsertMode.insertOrReplace,
          );
      _updateView(written: [saved]);
    });
  }

  /// Makes the value of [key] what [next] makes of the one that stands, null
  /// for none, in one step of the queue: no other write of this store's comes
  /// between the reading and the writing, so none is undone. Null from [next]
  /// deletes the key, and the value it was given leaves the row as it is, its
  /// time too: nothing is written then, and nobody hears of anything.
  ///
  /// The row's owner is [owner], as in [setOwned], or the one [ownerOf] finds
  /// without one. The synchronous view follows as [set]'s does.
  ///
  /// With [wipes] the old value is overwritten in the database's file, however
  /// long it is, for one that held a password; the log beside the file holds it
  /// until [dropReplaced].
  ///
  /// The queue waits for [next], which must not wait for this store. When it
  /// throws, nothing is written, and the error is this call's.
  Future<void> change(
    String key,
    FutureOr<String?> Function(String? old) next, {
    String? owner,
    bool wipes = false,
  }) {
    _ensureSetting(key);
    return _queue.run(() async {
      final data = _db.extensionData;
      final row = await (_db.select(
        data,
      )..where((t) => t.key.equals(key))).getSingleOrNull();
      final old = row?.value;
      final value = await next(old);
      if (value == old) return;
      Future<void> write() => _change(key, value, owner);
      await (wipes ? wiping(_db, write) : write());
    });
  }

  Future<void> _change(String key, String? value, String? owner) async {
    final data = _db.extensionData;
    if (value == null) {
      await (_db.delete(data)..where((t) => t.key.equals(key))).go();
      _updateView(removed: [key]);
      return;
    }
    final saved = await _db
        .into(data)
        .insertReturning(
          extensionDataRow(
            key,
            value,
            updatedAtMs: _clock().millisecondsSinceEpoch,
            owner: owner,
          ),
          mode: InsertMode.insertOrReplace,
        );
    _updateView(written: [saved]);
  }

  /// Takes what a [change] that wipes has replaced off the disk ([emptyLog]).
  Future<void> dropReplaced() => _queue.run(() => emptyLog(_db));

  /// Saves what a person changed in the form of the SkyStream plugin [id], all
  /// of it or nothing: its [values], by the plugin's own keys, as its
  /// preferences (`<packageName>:<key>`), each null deleting its key, and with
  /// [address] its website address, which is a column of the plugin's row (null
  /// for the plugin's own). Both tables are written in one transaction, so a
  /// failure, a full disk say, leaves both as they were.
  ///
  /// It gives whether the stored address is another one now: an [address] that
  /// is stored already writes no row, and whoever follows the rows hears
  /// nothing. The synchronous view follows as [set]'s does. A plugin with no
  /// row gets one with its address, as `ExtensionPluginStore.setCustomBaseUrl`
  /// makes one.
  ///
  /// A key that is empty, or starts with `:`, is refused with an
  /// [ArgumentError]: with the colon before it, it would be a key of a
  /// plugin's own storage.
  ///
  /// [hands] is what [handsOf] said as the form read the values. When they have
  /// changed hands since, nothing is written, and it fails with a [StateError]:
  /// what the person typed was meant for another source.
  Future<bool> saveForm(
    ExtensionId id,
    Map<String, String?> values, {
    ({String? url})? address,
    int? hands,
  }) {
    if (id.system != ExtensionSystem.skystream) {
      throw ArgumentError('${id.system.name} keeps no settings here');
    }
    if (values.keys.any((key) => key.isEmpty || key.startsWith(':'))) {
      // Which one is not said: a key is the plugin's own text.
      throw ArgumentError('a setting has a key that is no preference');
    }
    return _queue.run(() async {
      if (hands != null && hands != handsOf(id.id)) {
        throw StateError("the settings are another source's now");
      }
      final written = <ExtensionDataRow>[];
      final removed = <String>[];
      final moved = await _db.transaction(() async {
        final data = _db.extensionData;
        final now = _clock().millisecondsSinceEpoch;
        for (final MapEntry(:key, :value) in values.entries) {
          final stored = '${id.id}:$key';
          if (value == null) {
            await (_db.delete(data)..where((t) => t.key.equals(stored))).go();
            removed.add(stored);
          } else {
            written.add(
              await _db
                  .into(data)
                  .insertReturning(
                    extensionDataRow(stored, value, updatedAtMs: now),
                    mode: InsertMode.insertOrReplace,
                  ),
            );
          }
        }
        if (address == null) return false;
        final plugins = _db.extensionPlugins;
        final row =
            await (_db.selectOnly(plugins)
                  ..addColumns([plugins.customBaseUrl])
                  ..where(
                    plugins.system.equals(id.system.name) &
                        plugins.packageName.equals(id.id),
                  ))
                .getSingleOrNull();
        if (row?.read(plugins.customBaseUrl) == address.url) return false;
        await writePlugin(
          _db,
          id,
          ExtensionPluginsCompanion(customBaseUrl: Value(address.url)),
        );
        return true;
      });
      _updateView(written: written, removed: removed);
      return moved;
    });
  }

  /// Removes every key whose owner is any of [owners], in one statement, with
  /// [removeOwner]'s matching. No owners removes nothing.
  Future<void> removeOwners(Iterable<String> owners) {
    final list = owners.toSet().toList();
    if (list.isEmpty) return Future.value();
    return _queue.run(() async {
      final removed = await (_db.delete(
        _db.extensionData,
      )..where((t) => t.owner.isIn(list))).goAndReturn();
      _updateView(removed: [for (final row in removed) row.key]);
    });
  }

  /// Removes every key whose owner is [owner], in one statement: all of them go
  /// or none. The owner is matched whole and exactly, so `a` does not match
  /// `ab` or `A`. Keys with no owner never match, and neither does an empty
  /// [owner]. An owner with no keys is no error.
  Future<void> removeOwner(String owner) {
    return _queue.run(() async {
      final removed = await (_db.delete(
        _db.extensionData,
      )..where((t) => t.owner.equals(owner))).goAndReturn();
      _updateView(removed: [for (final row in removed) row.key]);
    });
  }

  // --- Reads ---

  /// The value of [key], or null when there is none.
  Future<String?> get(String key) async {
    if (isKeptKey(key)) return null;
    final row = await (_db.select(
      _db.extensionData,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  /// Every key whose owner is [owner], with its value, in key order. The keys
  /// come whole, and in both of v2's shapes when the owner has both
  /// (`<owner>::<k>` and `<owner>:<k>`). The owner is matched as [removeOwner]
  /// matches it, so an empty [owner] gives nothing.
  ///
  /// It is one statement, on the owner index, and it runs through the queue
  /// the writes run through, unlike [get]: so it holds every write issued
  /// before it. A JS runtime keeps this as its package's preference snapshot
  /// for as long as it lives (plan 2D, Ruling 2D-12), and a write still in the
  /// queue would otherwise be missing from it all that time.
  Future<Map<String, String>> valuesOf(String owner) {
    if (owner.startsWith('/')) return Future.value(const {});
    return _queue.run(() async {
      final rows =
          await (_db.select(_db.extensionData)
                ..where((t) => t.owner.equals(owner))
                ..orderBy([(t) => OrderingTerm.asc(t.key)]))
              .get();
      return {for (final row in rows) row.key: row.value};
    });
  }

  /// The keys that start with [prefix], in key order, or those of them whose
  /// value starts with [value]. [prefix] ends in an ASCII character.
  ///
  /// It walks the primary key's index, and reads no value but to compare its
  /// start. It runs through the queue the writes run through, as [valuesOf]
  /// does, so it knows of every write issued before it.
  Future<List<String>> keysUnder(String prefix, {String? value}) {
    // The app's own rows are no settings, here as in [valuesOf].
    if (prefix.startsWith('/')) return Future.value(const []);
    final last = prefix.length - 1;
    // The first text after all that start with [prefix].
    final end =
        prefix.substring(0, last) +
        String.fromCharCode(prefix.codeUnitAt(last) + 1);
    return _queue.run(() {
      final data = _db.extensionData;
      final keys = _db.selectOnly(data)
        ..addColumns([data.key])
        ..where(
          data.key.isBiggerOrEqualValue(prefix) &
              data.key.isSmallerThanValue(end),
        )
        ..orderBy([OrderingTerm.asc(data.key)]);
      if (value != null) {
        keys.where(data.value.substr(1, value.length).equals(value));
      }
      return keys.map((row) => row.read(data.key)!).get();
    });
  }

  /// What stands between a package name and a provider's id in the key of the
  /// provider's switch: the preference `_provider_enabled_<id>` of the package
  /// (v2's `extension_manager.dart:351-357`).
  static const _switchMark = ':_provider_enabled_';

  /// The providers inside SkyStream plugins that the person switched off: their
  /// ids by package name, for the packages that have any. Each listener is told
  /// what stands at once, then whenever that has changed, and nothing for any
  /// other write.
  ///
  /// - **Off** is any value but `true`, as v2 read it (`_isSubProviderEnabled`
  ///   and the form's `_load`): its form wrote `true` and `false` alone, but a
  ///   plugin can write the key as a preference of its own. With no key, a
  ///   provider is on.
  /// - **A switch** is a key in v2's exact shape, with one colon. With two,
  ///   `<namespace>::_provider_enabled_<id>`, it is something in the plugin's
  ///   own storage, also where the namespace and the package name are one
  ///   word. So it is the key that is read, and not its row's owner.
  /// - **Whether** the package is installed, or has such a provider, is not
  ///   asked: v2 kept a switch whose provider had gone.
  ///
  /// It follows the table, so it also tells what was written past this store,
  /// as the v2 import writes. Each read runs through the queue the writes run
  /// through, as [valuesOf] does, and there is one at a time: so writes issued
  /// together are told once, after the last of them. A read finds the switches
  /// in the primary key's index and looks at the values of those alone, which
  /// stay in the database. One that fails is given as the stream's error, and
  /// the next write reads again.
  Stream<Map<String, Set<String>>> get providersOff =>
      _follow(_readProvidersOff, _sameProviders);

  /// What [read] makes of the table, told at once and whenever it is another by
  /// [equality], as [providersOff] says.
  Stream<T> _follow<T extends Object>(
    Future<T> Function() read,
    Equality<T> equality,
  ) => Stream.multi((out) {
    T? told;
    var due = false;
    Future<void> tell() async {
      due = false;
      if (!out.hasListener) return;
      try {
        final now = await read();
        final last = told;
        if (out.isClosed || (last != null && equality.equals(now, last))) {
          return;
        }
        out.add(told = now);
      } on Object catch (error, stack) {
        if (!out.isClosed) out.addError(error, stack);
      }
    }

    void changed() {
      if (due) return;
      due = true;
      unawaited(_queue.run(tell));
    }

    final writes = _db
        .tableUpdates(TableUpdateQuery.onTable(_db.extensionData))
        .listen((_) => changed(), onDone: out.close);
    out.onCancel = writes.cancel;
    changed();
  });

  /// The SkyStream plugins whose source a pass changed by itself, or found, and
  /// whose person hasn't seen it said yet ([sawSources]): the token of the new
  /// one, as `ExtensionPluginInstall.tellAs` and `ExtensionSourceMove.tellAs` gave
  /// it, by package name (plan 6C, 6C-13c). It outlives the app's end. A listener
  /// is told as [providersOff]'s is. That the plugin is installed, and still from
  /// there, is not asked.
  Stream<Map<String, String>> get newSources =>
      _follow(() => readSourceNotes(_db), const MapEquality());

  /// The person has seen it said that the sources of these plugins are other
  /// ones, each by the token that [newSources] gave: it isn't said again. One that
  /// has changed once more since stays.
  Future<void> sawSources(Map<String, String> tokens) => _queue.run(
    () => _db.transaction(() async {
      for (final MapEntry(key: package, value: token) in tokens.entries) {
        await dropSourceNote(_db, package, tellAs: token);
      }
    }),
  );

  /// Each SkyStream plugin whose swap that never ended is settled ([settle]), as
  /// it is, by whichever store over this database: it has other settings since,
  /// so what it gave with those before is old. With `hasMovedAddress`, the
  /// person's website address is another one too, and whoever follows the rows
  /// hears of it there.
  ///
  /// Nobody is told of one that [replacing] settles as it installs: its new row
  /// says so. Nor of [useKept], which is its caller's to tell.
  Stream<SettledSettings> get settled => settledIn(_db).stream;

  // --- Whose settings they are ---

  /// The keys, after `<packageName>:`, that the app itself writes beside a
  /// plugin's preferences: the list of providers it gave ([providersKey]), and
  /// the mark of a save ([savedKey]). They are no settings: a change of hands
  /// drops them, and nobody is asked about them.
  static const List<String> appsOwnKeys = [providersKey, savedKey];
  static const String providersKey = '_skystream_providers_v1';
  static const String savedKey = '_skystream_saved_v1';

  /// Whether [address], one that settings are kept for ([keptOf]), says that
  /// nobody knows it. There can be more than one such.
  static bool isUnknownAddress(String address) => isNobodysAddress(address);

  /// Whether anything of the person's is stored of the SkyStream plugin
  /// [packageName], in use or set aside for whatever address, its website address
  /// too: more than the app wrote there itself. It reads no value, and runs
  /// through the queue as [valuesOf] does.
  Future<bool> keepsSettingsOf(String packageName) =>
      _queue.run(() => hasSettings(_db, packageName));

  /// Those of the SkyStream plugins [packageNames] of which [keepsSettingsOf]
  /// says so: one reading for all of them, and no value in it. What belongs to one
  /// of the repositories [butFor], by their addresses, doesn't count: what is set
  /// aside for its copy, and what is in use of a copy from there.
  Future<Set<String>> keepingSettings(
    Iterable<String> packageNames, {
    Iterable<String> butFor = const [],
  }) => _queue.run(
    () => namesWithSettings(
      _db,
      packageNames,
      butFor: {for (final url in butFor) addressKeyOf(url)},
    ),
  );

  /// The SkyStream plugins of which something belongs to the repository at [url]:
  /// what is set aside for its copy, or what is in use of a copy from there. An
  /// installed one can be among them, and one of which only the app wrote
  /// something: ask [keepingSettings].
  Future<Set<String>> ofRepository(String url) =>
      _queue.run(() => namesOfAddress(_db, addressKeyOf(url)));

  /// Removes all that is stored of the SkyStream plugin [packageName], in one
  /// transaction: its preferences, its storage, the website address the person
  /// gave it, and what is set aside of them for whatever address. What
  /// [keepingSettings] doesn't count [butFor] those repositories stays.
  Future<void> removeSettingsOf(
    String packageName, {
    Iterable<String> butFor = const [],
  }) => _queue.run(() async {
    final but = {for (final url in butFor) addressKeyOf(url)};
    await _db.transaction(() => deleteSettings(_db, packageName, butFor: but));
    await _viewAgain(packageName);
  });

  /// From which address the code of the SkyStream plugin [id] is, the one its
  /// settings would be kept for if another took its place, and the addresses that
  /// settings of it are kept for: null, and one of [isUnknownAddress], where
  /// nobody knows it. An address can hold a key: it is neither shown whole nor
  /// logged.
  ///
  /// The first two differ for a copy v2 left without an address: nobody can say
  /// whose code it is, but where its row names a repository of the import, going
  /// back there brings its settings back.
  Future<({String? code, String? home, List<String> of})> keptOf(
    ExtensionId id,
  ) => _queue.run(
    () async => (
      code: await codeAddressOf(_db, id),
      home: await homeAddressOf(_db, id),
      of: await keptAddresses(_db, id.id),
    ),
  );

  /// Gives the code of the SkyStream plugin [id], which is from [code], what is
  /// kept for [address], both as [keptOf] gave them, in one transaction; what it
  /// had goes. It can read them then, so only a person may ask for it, who was
  /// told from where it is. It answers false, and changes nothing, where nobody
  /// knows from where the code is, where it is from elsewhere by now, or nothing
  /// is kept for [address].
  Future<bool> useKept(
    ExtensionId id,
    String address, {
    required String? code,
  }) => _queue.run(() async {
    if (code == null) return false;
    if (await codeAddressOf(_db, id) != addressKeyOf(code)) return false;
    if (!(await keptAddresses(_db, id.id)).contains(address)) return false;
    countHands(_db, id.id);
    var isDone = false;
    try {
      await _db.transaction(() => takeKept(_db, id, address));
      return isDone = true;
    } finally {
      await _viewAgain(id.id);
      // What is done was counted before anybody could see it.
      if (!isDone) countHands(_db, id.id);
    }
  });

  /// The SkyStream plugins of which nobody has said yet whose their code is,
  /// for an install of another address's never ended ([settle]).
  Future<Set<String>> unsettled() => _queue.run(() => unsettledPlugins(_db));

  /// Says whose the settings of the SkyStream plugin [id] are, where the app
  /// ended in the middle of [replacing], or couldn't undo it. Its files know:
  /// [files] reads whether they are those its row is of, and the address the app
  /// wrote into them, null in it for none; and null where they can't be read, or
  /// there are none. The code from before gets its settings back, and the new one
  /// what is kept for its address. Files that are of neither change nothing.
  ///
  /// It answers whether it changed anything, and then [settled] tells of it: for
  /// one that is settled, which is every one but those, it reads one row and
  /// doesn't ask. [files] runs in the queue's turn, as the files of an install are
  /// replaced in one.
  Future<bool> settle(
    ExtensionId id, {
    required Future<({bool isOfRow, String? address})?> Function() files,
  }) async {
    final settled = await _settle(id, files);
    if (settled == null) return false;
    settledIn(_db).add(settled);
    return true;
  }

  /// [settle], which tells nobody.
  Future<SettledSettings?> _settle(
    ExtensionId id,
    Future<({bool isOfRow, String? address})?> Function() files,
  ) => _queue.run(() async {
    final stamp = await readStamp(_db, id.id);
    if (stamp == null || !isUnsettled(stamp)) return null;
    final said = await files();
    if (said == null) return null;
    final before = isFromBefore(stamp, said);
    if (before == null) return null;
    countHands(_db, id.id);
    final SettledSettings settled;
    var isDone = false;
    try {
      settled = await _db.transaction(() async {
        final had = await addressOf(id);
        await settleSettings(
          _db,
          id,
          stamp,
          isFromBefore: before,
          atMs: _clock().millisecondsSinceEpoch,
        );
        return (id: id, hasMovedAddress: await addressOf(id) != had);
      });
      isDone = true;
    } finally {
      await _viewAgain(id.id);
      if (!isDone) countHands(_db, id.id);
    }
    return settled;
  });

  /// Runs [install], which replaces the code of the SkyStream plugin [id], its
  /// files and then its row, by the one from the repository at [repositoryUrl],
  /// and sees that no code gets another address's settings (plan 6C, 6C-13).
  ///
  /// The settings, the storage and the person's website address belong to the
  /// address the code came from. An install from the same one leaves them, and
  /// this only runs it. One from another:
  /// 1. **sets them aside**, in a transaction of its own, before a file is
  ///    replaced. Files are in no transaction, so one that ends in between, with
  ///    the app say, leaves a plugin without its settings, and never another's
  ///    code with them;
  /// 2. **runs [install]**, whose own transaction (`ExtensionCatalogStore.
  ///    apply`) brings back what was set aside for its address before, and says
  ///    whose they are now;
  /// 3. **undoes 1** when [install] fails before its row is written, or
  ///    [isWritten] says that its answer wrote nothing. A disk that is still
  ///    full keeps them set aside, as the app's end does: [settle] says by the
  ///    [files] whose turn it is. It is asked here too, first of all, so that no
  ///    install begins where the last one left that open.
  ///
  /// All of it is one turn of the queue, so what the old code wrote before goes
  /// with the old settings; what it writes, or reads, from then on is refused by
  /// [handsOf]. [install] must not wait for a write or a snapshot of this
  /// store's.
  Future<T> replacing<T>(
    ExtensionId id, {
    required String repositoryUrl,
    required Future<T> Function() install,
    required bool Function(T answer) isWritten,
    Future<({bool isOfRow, String? address})?> Function()? files,
  }) async {
    final settled = files == null ? null : await _settle(id, files);
    var isNew = false;
    try {
      final answer = await _replace(id, repositoryUrl, install, isWritten);
      isNew = isWritten(answer);
      return answer;
    } finally {
      if (settled != null && !isNew) settledIn(_db).add(settled);
    }
  }

  Future<T> _replace<T>(
    ExtensionId id,
    String repositoryUrl,
    Future<T> Function() install,
    bool Function(T answer) isWritten,
  ) async {
    if (!await settingsChangeHands(_db, id, repositoryUrl)) return install();
    return _queue.run(() async {
      countHands(_db, id.id);
      final stamp = await readStamp(_db, id.id);
      String? shelf;
      var written = false;
      try {
        final now = _clock().millisecondsSinceEpoch;
        shelf = await _db.transaction(
          () => takeSettings(_db, id, stamp, to: repositoryUrl, atMs: now),
        );
        final answer = await install();
        written = isWritten(answer);
        return answer;
      } on Object {
        // It may fail once its row is written, and then they are the new code's.
        written = shelf != null && await _isHome(id.id, repositoryUrl);
        rethrow;
      } finally {
        if (shelf != null && !written) await _giveBack(id, stamp, shelf);
        await _viewAgain(id.id);
        // One that is written was counted with its row.
        if (!written) countHands(_db, id.id);
      }
    });
  }

  /// How often the settings of [packageName] have changed hands since the app
  /// started. It is counted as a change begins, and again before anybody can see
  /// what came of it: with the new row, or once all is undone. Whoever holds
  /// some of them, a slot its snapshot or a form its values, keeps the number it
  /// read them at: with another number, it neither reads nor writes any more.
  /// The stores over one database count together.
  int handsOf(String packageName) => handsIn(_db, packageName);

  /// The website address the person gave the SkyStream plugin [id]; null for
  /// none. It goes along with the settings ([replacing]).
  Future<String?> addressOf(ExtensionId id) async =>
      (await readPlugin(_db, id))?.customBaseUrl;

  /// Whether the settings of [packageName] are those of [repositoryUrl]'s code
  /// by now. Where that can't be read they are left as they are, set aside or
  /// not: they go back to no code by a guess.
  Future<bool> _isHome(String packageName, String repositoryUrl) async {
    try {
      final stamp = await readStamp(_db, packageName);
      return stamp?.address == addressKeyOf(repositoryUrl);
    } on Object {
      return true;
    }
  }

  Future<void> _giveBack(
    ExtensionId id,
    SettingsStamp? stamp,
    String shelf,
  ) async {
    try {
      await _db.transaction(() => returnSettings(_db, id, stamp, shelf: shelf));
    } on Object {
      // The install's own failure is the one to tell. They stay set aside.
    }
  }

  /// Makes the synchronous view hold what [packageName] has now, whose rows were
  /// changed past it: read in pages, and put in at once.
  Future<void> _viewAgain(String packageName) async {
    if (!_warmUp.isWarm) return;
    final owners = skyStreamOwners(packageName);
    final now = <String, String>{};
    try {
      String? after;
      for (;;) {
        final query = _db.select(_db.extensionData)
          ..where((t) => t.owner.isIn(owners))
          ..orderBy([(t) => OrderingTerm.asc(t.key)])
          ..limit(kStorePageSize);
        if (after case final after?) {
          query.where((t) => t.key.isBiggerThanValue(after));
        }
        final rows = await query.get();
        for (final row in rows) {
          now[row.key] = row.value;
        }
        if (rows.length < kStorePageSize) break;
        after = rows.last.key;
        await Future<void>.delayed(Duration.zero);
      }
    } on Object {
      // Without them it holds none, and never another address's.
      now.clear();
    }
    _values
      ..removeWhere((key, _) => owners.contains(ownerOf(key)))
      ..addAll(now);
  }

  /// Refuses [key] where it is the app's own ([replacing]), or that of a Nuvio
  /// scraper's own settings.
  static void _ensureSetting(String key) {
    // Which one is not said: a key is the plugin's own text.
    if (isKeptKey(key)) throw ArgumentError('the key is no setting');
  }

  // --- The synchronous view ---

  /// Reads the table into the view, in primary-key order, 500 rows a query,
  /// yielding to the event loop between queries. Later calls share the first
  /// one's future; after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so [peek] answers.
  bool get isWarm => _warmUp.isWarm;

  /// The value of [key], as [get] would give it, at once, but for a Nuvio
  /// scraper's settings, which it never has: they are written past this store,
  /// and nobody needs a password at once. Throws a [StateError] before [warm]
  /// has completed.
  ///
  /// SQLite keeps text as UTF-8, so a key or value holding a lone surrogate
  /// reads back from the database with U+FFFD in its place, and [peek] of the
  /// original key misses it; a plugin has no reason to use such a key.
  String? peek(String key) {
    _warmUp.check();
    return _values[key];
  }

  // --- A backup, which writes the table itself ---

  /// As `HistoryStore.exclusively`.
  @internal
  Future<T> exclusively<T>(Future<T> Function() work) => _queue.run(work);

  /// Reads the rows of [keys] into the view again, one that is gone too, after
  /// the work of [exclusively] was stored, and before that ends.
  @internal
  Future<void> refresh(Set<String> keys) async {
    if (!_warmUp.isWarm) return;
    for (final some in keys.slices(kStorePageSize)) {
      final there = await (_db.select(
        _db.extensionData,
      )..where((t) => t.key.isIn(some))).get();
      final found = {for (final row in there) row.key};
      _updateView(
        written: there,
        removed: [
          for (final key in some)
            if (!found.contains(key)) key,
        ],
      );
    }
  }

  // --- Internals ---

  static const _sameProviders = MapEquality<String, Set<String>>(
    values: SetEquality<String>(),
  );

  /// The switches that are off, for [providersOff].
  Future<Map<String, Set<String>>> _readProvidersOff() async {
    final data = _db.extensionData;
    // On its own, so that SQLite walks the index of the keys: asked in one
    // with the value, it would walk the table, every plugin's values in it.
    final switches = _db.selectOnly(data)
      ..addColumns([data.key])
      ..where(
        FunctionCallExpression<int>('instr', [
          data.key,
          const Constant(_switchMark),
        ]).isBiggerThan(const Constant(0)),
      );
    final rows =
        await (_db.selectOnly(data)
              ..addColumns([data.key])
              ..where(
                data.key.isInQuery(switches) &
                    data.value.equalsExp(const Constant('true')).not(),
              ))
            .get();
    final off = <String, Set<String>>{};
    for (final row in rows) {
      if (_switchOf(row.read(data.key)!) case (final package, final id)) {
        (off[package] ??= {}).add(id);
      }
    }
    return Map.unmodifiable({
      for (final MapEntry(key: package, value: ids) in off.entries)
        package: Set<String>.unmodifiable(ids),
    });
  }

  /// The package name and the provider's id in [key], when it is a switch: the
  /// mark at its first colon, with something on either side. A key with a `/`
  /// before it is a Nuvio scraper's settings, whose id can hold anything.
  static (String package, String id)? _switchOf(String key) {
    final package = ownerOf(key);
    if (package == null || package.contains('/')) return null;
    if (!key.startsWith(_switchMark, package.length)) return null;
    final id = key.substring(package.length + _switchMark.length);
    return id.isEmpty ? null : (package, id);
  }

  Future<void> _load() async {
    final values = <String, String>{};
    await readPages(_db, _db.extensionData, (t) => t.key, (row) => row.key, (
      row,
    ) {
      if (_isInView(row.key)) values[row.key] = row.value;
    });
    _values = values;
  }

  /// Applies a committed write to the view: the rows the database returned,
  /// then the keys it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<ExtensionDataRow> written = const [],
    List<String> removed = const [],
  }) {
    if (!_warmUp.isWarm) return;
    for (final row in written) {
      if (_isInView(row.key)) _values[row.key] = row.value;
    }
    removed.forEach(_values.remove);
  }

  static bool _isInView(String key) => !isKeptKey(key) && !isNuvioOldKey(key);
}

/// The [value] of [key], stamped [updatedAtMs], as a row with every column set
/// and its owner ([ExtensionDataStore.ownerOf]), so that it is written whole.
/// The one place a value's columns are mapped: the store and the v2 importer
/// write through it. [owner], when given, is used in place of
/// `ownerOf(key)` (an empty one is no owner, as in `setOwned`).
@internal
ExtensionDataCompanion extensionDataRow(
  String key,
  String value, {
  required int updatedAtMs,
  String? owner,
}) => ExtensionDataCompanion(
  key: Value(key),
  owner: Value(
    owner == null
        ? ExtensionDataStore.ownerOf(key)
        : (owner.isEmpty ? null : owner),
  ),
  value: Value(value),
  updatedAtMs: Value(updatedAtMs),
);

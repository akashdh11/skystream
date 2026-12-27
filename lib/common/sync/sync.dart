import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect, WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        MergeOutcome,
        PrefKeys,
        Preferences,
        SecureKeys,
        SecureStore,
        SecureStorePress;
import 'package:sky_data/sync.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/extensions_after_merge.dart'
    show ExtensionsAfterMerge, extensionsAfterMergeProvider;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/profiles/profiles.dart'
    show portableRecordsProvider, profileStoreProvider, profilesProvider;
import 'package:skystream/common/settings/setting_value.dart'
    show SettingsReader;
import 'package:skystream/common/sync/after_quiet.dart' show AfterQuiet;
import 'package:skystream/common/sync/server_in_use.dart';
import 'package:skystream/common/sync/sync_pace.dart';
import 'package:skystream/common/sync/this_device.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'sync.g.dart';

/// Whether there is a server to sync over. Without one the app shows nothing of
/// the sync but the way to enter one.
@Riverpod(keepAlive: true)
bool syncOffered(Ref ref) =>
    ref.watch(serverInUseProvider.select((server) => server != null));

/// The way to [server]. Each sync has its own, and never one of another server:
/// what a device shows a server to be let in is for that one alone.
@Riverpod(keepAlive: true)
SyncClient syncClient(Ref ref, ServerAddress server) =>
    HttpSyncClient(ref.watch(skyDioProvider), server.at);

/// What a person has to know of how the sync goes.
enum SyncNotice {
  /// The server can't be reached. It is tried again by itself.
  later,

  /// It has joined, and the other device has to be opened once more.
  waiting,

  /// It ended without this device's doing: ended on another one, not used for
  /// long, or this device lost its key.
  gone,

  /// Another device has a newer app, and this one can't tell it anything.
  tooOld,

  /// This device itself can't go on: its secure store is locked, or its storage
  /// failed. It is tried again by itself.
  stuck,
}

/// How this device stands with a person's others.
@immutable
final class SyncState {
  const SyncState({
    this.isOn = false,
    this.others = const [],
    this.hasInvited = false,
    this.syncedAt,
    this.addonsWithoutAddress = const {},
    this.notice,
  });

  final bool isOn;

  /// The other devices, by when they were last seen, the latest first.
  final List<SyncDevice> others;

  /// Whether a code was given.
  final bool hasInvited;

  /// When all was told and taken in last, by this device's clock.
  final DateTime? syncedAt;

  /// The add-ons that another device has with an address that may hold a key:
  /// they have to be added here by hand.
  final Set<String> addonsWithoutAddress;

  final SyncNotice? notice;
}

/// The sync with a person's other devices.
///
/// It is off until somebody turns it on. While it is off, or this device is the
/// only one, it asks the server nothing and opens nothing. Nothing in the app
/// waits for it, and what goes wrong stands on its page alone.
///
/// Opening another profile makes the app's providers anew, this one too, and so
/// does another server: what runs stops at its next step, and the next one goes on
/// from what was kept.
@Riverpod(keepAlive: true)
class Sync extends _$Sync {
  late _AppSyncShelf _shelf;
  SyncEngine? _engine;
  SyncPace? _pace;
  SyncNotice? _notice;

  /// What joins over another server just now. Both would keep what they know in the
  /// same place, so for as long nothing else of the sync runs.
  SyncEngine? _there;

  /// What the merges since the last [_afterMerge] ask for.
  bool _hasWanted = false;
  bool _isOpenProfileGone = false;

  @override
  SyncState build() {
    _shelf = _AppSyncShelf(
      ref.watch(preferencesProvider),
      ref.watch(secureStoreProvider),
    );
    _engine = _there = null;
    _pace = null;
    _notice = null;
    _hasWanted = _isOpenProfileGone = false;
    ref.onDispose(() {
      _pace?.dispose();
      _engine?.stop().ignore();
      _there?.stop().ignore();
    });
    if (_hasWindows) {
      final window = AppLifecycleListener(onResume: () => _pace?.clicked());
      ref.onDispose(window.dispose);
    }
    ref
      ..watch(serverInUseProvider)
      ..watch(syncOfferedProvider);
    return _now;
  }

  SyncState get _now {
    // What there is of a sync is of a server that the app doesn't have any more.
    if (!ref.read(syncOfferedProvider)) return const SyncState();
    final memory = _shelf.memory();
    if (memory == null) {
      return SyncState(notice: _shelf.isGone ? SyncNotice.gone : null);
    }
    final others = [...memory.others]
      ..sort((a, b) => (b.seenAt ?? _never).compareTo(a.seenAt ?? _never));
    return SyncState(
      isOn: true,
      others: List.unmodifiable(others),
      hasInvited: memory.hasInvited,
      syncedAt: memory.syncedAt,
      addonsWithoutAddress: memory.addonsWithoutAddress,
      notice: memory.isWaiting ? SyncNotice.waiting : _notice,
    );
  }

  static final DateTime _never = DateTime.utc(1970);

  /// Whether the app can stand in sight while another one is used. On a phone the
  /// same comes from every message that lies over it for a moment.
  static bool get _hasWindows => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
  };

  /// Begins, once the app's data is ready and nobody needs the device: start-up
  /// calls it. Without company it reads one setting, and without a sync it looks
  /// for a key that one has left behind.
  void start() {
    ref.read(extensionsAfterMergeProvider).start();
    if (_there != null) return;
    if (_shelf.memory() == null) {
      // Not while one begins: its key is there before what says that there is one.
      if (_engine == null) _shelf.dropOpenKey().ignore();
      return;
    }
    if (!ref.read(syncOfferedProvider)) return;
    _paced.start();
  }

  /// Somebody opened the page that says how it stands: it has what the others have
  /// told since, unless it was up to date within the last minute.
  void look() {
    final at = state.syncedAt;
    if (at != null && clock.now().difference(at).abs() < _fresh) return;
    _pace?.start();
  }

  static const Duration _fresh = Duration(minutes: 1);

  /// Somebody opened a place that shows what is synced: Library, or Home. It has
  /// what the others have told since, unless that was asked for lately.
  void opened() => _pace?.opened();

  /// Somebody touched this device for the first time in a while.
  void touched() => _pace?.touched();

  /// Somebody presses for it, for [syncNow]. A key ring that is locked isn't asked
  /// to open for it: the press was for more than this.
  Future<void> askNow() async {
    try {
      await _pace?.askNow();
    } on Object catch (error) {
      // As in [_round]: the round was over, and what it asked for has failed.
      talker.warning('A sync broke off (${error.runtimeType})');
    }
  }

  /// Turns it on here, for a first device. The server hears of it with the first
  /// code.
  Future<void> turnOn() async {
    _pressed();
    await _run.beginHere();
    _show();
  }

  /// A code that another device takes to come in. None is made any more once
  /// [left] is done: nobody looks for it then.
  ///
  /// The [unlocked] are the profiles whose PIN was given: it fails while another
  /// one has a PIN here, and [join] does. Whoever comes in takes all of them
  /// along, and can take a lock away.
  Future<SyncInvitation> invite({
    required Set<String> unlocked,
    Future<void>? left,
  }) async {
    await _checkPins(unlocked);
    _pressed();
    await _known();
    final invitation = await _run.invite(left: left);
    if (!ref.mounted) return invitation;
    if (invitation.trouble == SyncTrouble.gone) await _lose();
    if (invitation.code != null) _paced.expectCompany();
    _show();
    await _afterMerge();
    return invitation;
  }

  /// Comes to the devices of whoever shows [code]. Null when that is done: what
  /// they have comes by itself then. Once [left] is done it comes to nobody:
  /// whoever typed the code has gone. The [unlocked] are as for [invite].
  Future<SyncTrouble?> join(
    String code, {
    required Set<String> unlocked,
    Future<void>? left,
  }) async {
    await _checkPins(unlocked);
    _pressed();
    await _known();
    final trouble = await _run.join(code, left: left);
    if (!ref.mounted || trouble != null) return trouble;
    hasJoined();
    return null;
  }

  /// As [join], over another [server] than the one in use, for `joinOver`.
  ///
  /// The code is taken with a way to that server alone. The space that this device
  /// may be in by itself, and what lets it in there, stay with the old one: not
  /// one word of them goes to the new, whatever comes of it. Once this is done with
  /// null, the new space and its server are kept, and this sync rests until it is
  /// made anew.
  Future<SyncTrouble?> joinElsewhere(
    ServerAddress server,
    String code, {
    required Set<String> unlocked,
    Future<void>? left,
  }) async {
    await _checkPins(unlocked);
    _pressed();
    await _known();
    if (_there != null) throw StateError('It joins already');
    final settings = ref.read(preferencesProvider);
    final secrets = ref.read(secureStoreProvider);
    final before = ref.read(serverInUseProvider);
    final ours = ref.read(skyStreamServerProvider);
    final shelf = _AppSyncShelf(
      settings,
      secrets,
      movesTo: (server: server, ours: ours),
    );
    final there = _there = _made(ref.read(syncClientProvider(server)), shelf);
    _pace?.dispose();
    _pace = null;
    final here = _engine;
    _engine = null;
    var isIn = false;
    try {
      await here?.stop();
      final trouble = await there.join(code, left: left);
      isIn = trouble == null;
      return trouble;
    } finally {
      // The storage failed on the way. What there is of the new sync goes before
      // the old server stands there again: that one never hears of it.
      if (!isIn && shelf.hasBegun) {
        await there.endHere().catchError((_) {});
        await keepServer(settings, before, ours: ours).catchError((_) {});
      }
      if (!isIn && ref.mounted && identical(_there, there)) {
        // It stays where it was, and goes on there.
        _there = null;
        _show();
        if (state.isOn) _paced.start();
      }
    }
  }

  /// This device has come to others: it asks for what they have.
  void hasJoined() {
    _notice = null;
    _paced
      ..start()
      ..expectCompany();
    _show();
  }

  Future<void> _checkPins(Set<String> unlocked) async {
    for (final profile in await ref.read(profileStoreProvider).list()) {
      if (profile.hasPin && !unlocked.contains(profile.id)) {
        throw StateError('A profile is locked');
      }
    }
  }

  /// Names the add-ons [names] no more: the person has added them, or doesn't
  /// want them here.
  Future<void> addonsAreAdded(Set<String> names) async {
    await _run.forgetAddons(names);
    _show();
  }

  /// Ends it on this device, at once, and asks nobody: nothing comes in once this
  /// is done. What was synced stays. It fails only when it couldn't end. For a
  /// reset, before a profile is forgotten, and before another server is used.
  Future<void> endHere() => _end(() async {
    final there = _there;
    _there = null;
    await there?.stop();
    // No server hears of it, so none is needed.
    await (_engine?.endHere() ??
        forgetSpace(_shelf, ref.read(portableRecordsProvider)));
  });

  /// Ends it on this device, and tells the others if that is quickly done.
  Future<void> leave() async {
    _pressed();
    await _known();
    await _end(_run.leave);
  }

  /// Ends it on every device, and deletes what the server has. False when the
  /// server can't be reached: then nothing has changed.
  Future<bool> endEverywhere() async {
    _pressed();
    await _end(_run.endEverywhere);
    return _shelf.memory() == null;
  }

  /// Fails only when it hasn't ended. A device whose store is locked can't delete
  /// the key: nothing uses it here any more, and the next one takes its place. One
  /// that lies in the app's own settings goes, now or with the next [start].
  Future<void> _end(Future<void> Function() end) async {
    try {
      await end();
    } on Object {
      if (_shelf.memory() != null) rethrow;
    }
    if (ref.mounted && _shelf.memory() == null) _ended();
  }

  void _ended() {
    _pace?.dispose();
    _pace = null;
    _notice = null;
    ref.read(extensionsAfterMergeProvider).forgetSynced().ignore();
    _show();
  }

  /// Keeps what a merge asks for, before the round goes on.
  Future<void> _took(ExtensionsAfterMerge after, MergeOutcome outcome) async {
    _isOpenProfileGone |= outcome.isOpenProfileGone;
    if (outcome.wantedExtensions.isEmpty && !outcome.haveRepositoriesChanged) {
      return;
    }
    _hasWanted = true;
    await after.want(outcome, isSynced: true);
  }

  /// Does what the merges have asked for, once all of them are over.
  Future<void> _afterMerge() async {
    if (!ref.mounted) return;
    if (_hasWanted) ref.read(extensionsAfterMergeProvider).start();
    _hasWanted = false;
    if (!_isOpenProfileGone) return;
    _isOpenProfileGone = false;
    // The last thing: every page and provider goes with it.
    await ref.read(profilesProvider.notifier).leaveDeleted();
  }

  /// The space is gone for this device. It says so until somebody turns the sync
  /// on again.
  Future<void> _lose() async {
    // What joins another one now takes its place, or it hears it once more.
    if (_there != null) return;
    await endHere();
    await _shelf.sayGone();
    _show();
  }

  void _pressed() => ref.read(secureStoreProvider).askAgain();

  void _show() {
    if (ref.mounted) state = _now;
  }

  ThisDevice _me = (name: '', kind: SyncDeviceKind.computer);
  String? _version;

  /// Has what a round tells of this device and this app.
  Future<void> _known() async {
    if (_version != null) return;
    final (me, version) = await (
      ref.read(thisDeviceProvider.future),
      ref.read(keptAppVersionProvider.future),
    ).wait;
    _me = me;
    _version = version;
  }

  /// What lets this device into its sync is for one server alone: the one that is
  /// kept with it. So it fails where another is in use, or none, or while a sync over
  /// another is being joined.
  SyncEngine get _run {
    final server = ref.read(serverInUseProvider);
    final kept = keptServer(
      ref.read(preferencesProvider),
      ours: ref.read(skyStreamServerProvider),
    );
    if (_there != null || server == null || server != kept) {
      throw StateError('No server for this sync');
    }
    return _engine ??= _made(ref.read(syncClientProvider(server)), _shelf);
  }

  SyncEngine _made(SyncClient client, SyncShelf shelf) {
    final after = ref.read(extensionsAfterMergeProvider);
    return SyncEngine(
      client: client,
      onMerged: (outcome) => _took(after, outcome),
      records: ref.read(portableRecordsProvider),
      shelf: shelf,
      device: () => _me,
      appVersion: () => _version ?? '',
      clock: clock.now,
      newStopwatch: clock.stopwatch,
    );
  }

  SyncPace get _paced => _pace ??= SyncPace(
    round: _round,
    company: () => switch (_shelf.memory()) {
      SyncMemory(isAlone: false) => SyncCompany.others,
      SyncMemory(hasInvited: true) => SyncCompany.invited,
      _ => SyncCompany.none,
    },
    others: () => {...?_shelf.memory()?.others.map((device) => device.id)},
    foreground: ref.read(appLifecycleControllerProvider).foreground,
    playerUp: ref.read(playerUpProvider),
    hasWindows: _hasWindows,
    changes: ref.read(portableRecordsProvider).changes,
  );

  Future<SyncRound> _round({required bool mayPack}) async {
    SyncRound round;
    try {
      await _known();
      round = await _run.round(mayPack: mayPack);
    } on Object catch (error) {
      // Its text could hold what somebody watches.
      talker.warning('A sync broke off (${error.runtimeType})');
      round = const SyncRound(SyncResult.stuck);
    }
    if (!ref.mounted) return round;
    _notice = switch (round.result) {
      SyncResult.later => SyncNotice.later,
      SyncResult.tooOld => SyncNotice.tooOld,
      SyncResult.stuck => SyncNotice.stuck,
      _ => null,
    };
    if (round.result == SyncResult.gone) await _lose();
    if (!ref.mounted) return round;
    _show();
    await _afterMerge();
    return round;
  }
}

/// Has the sync and the watch parties go over [server] from now on, or over
/// SkyStream's for null.
///
/// A device in a sync leaves that one first, and begins one of its own over the
/// new server. It fails when the old one couldn't be left, and then the server is
/// the old one still; or when the new one couldn't begin: it is off then.
Future<void> moveSync(SettingsReader read, ServerAddress? server) async {
  final isOn = read(syncProvider).isOn;
  final settings = read(preferencesProvider);
  if (isOn) {
    await read(syncProvider.notifier).leave();
  } else if (settings.peek(PrefKeys.syncState) != null) {
    // Of the old server, too: that it has ended there, or a sync from a time when
    // the app had a server and now has none.
    await read(syncProvider.notifier).endHere();
  }
  // Not only in memory, or the next start would show the old sync to the new
  // server.
  await settings.set(PrefKeys.syncState, null);
  await read(serverInUseProvider.notifier).use(server);
  if (isOn && read(serverInUseProvider) != null) {
    await read(syncProvider.notifier).turnOn();
  }
}

/// Joins as [Sync.join] does, over [server]: the one that a link names. From then on
/// this device uses that one. When it doesn't come in, nothing has changed.
Future<SyncTrouble?> joinOver(
  SettingsReader read,
  ServerAddress server,
  String code, {
  required Set<String> unlocked,
  Future<void>? left,
}) async {
  final sync = read(syncProvider.notifier);
  if (server == read(serverInUseProvider)) {
    return sync.join(code, unlocked: unlocked, left: left);
  }
  final trouble = await sync.joinElsewhere(
    server,
    code,
    unlocked: unlocked,
    left: left,
  );
  if (trouble != null) return trouble;
  read(serverInUseProvider.notifier).useKept();
  // Made anew by now, over the new server.
  read(syncProvider.notifier).hasJoined();
  return null;
}

/// A page that shows what is synced has been opened ([Sync.opened]). It makes no
/// sync where none has begun: Home is there before one does.
void openedWhatIsSynced(WidgetRef ref) {
  if (ref.read(syncProvider.exists)) ref.read(syncProvider.notifier).opened();
}

/// What sees every press ([AfterQuiet]) has seen the first one in a while
/// ([Sync.touched]).
void touchedAfterQuiet(Ref ref) {
  if (ref.read(syncProvider.exists)) ref.read(syncProvider.notifier).touched();
}

/// Somebody presses for what the other devices have: Home's Refresh, and a pull. It
/// asks them and tells them at once, whatever puts a sync off otherwise, but for a
/// server that has said when to come back.
///
/// It is done when that is through, and after five seconds at the latest: the sync
/// goes on by itself then. It never fails, and does nothing where no sync has begun.
Future<void> syncNow(WidgetRef ref) async {
  if (ref.read(syncProvider.exists)) {
    await ref.read(syncProvider.notifier).askNow();
  }
}

/// The secret in the secure store, and the rest among the device's own settings.
final class _AppSyncShelf implements SyncShelf {
  _AppSyncShelf(this._settings, this._secrets, {this.movesTo});

  /// What stands in the setting once the space is gone.
  static const String _gone = 'gone';

  final Preferences _settings;

  /// The store itself: what ends a sync goes on when the app's providers have gone.
  final SecureStore _secrets;

  /// The server that the next space is on, when it is another than before, and
  /// SkyStream's.
  final ({ServerAddress server, ServerAddress? ours})? movesTo;

  /// The setting's text, and what it says.
  (String, SyncMemory?)? _read;

  /// Whether what was kept before has made way for another space.
  bool hasBegun = false;

  bool get isGone => _settings.peek(PrefKeys.syncState) == _gone;

  Future<void> sayGone() => _settings.set(PrefKeys.syncState, _gone);

  @override
  Future<SyncSpace?> space() async =>
      switch (await _secrets.read(SecureKeys.syncSecret)) {
        final secret? => SyncSpace.fromSecret(secret),
        null => null,
      };

  @override
  SyncMemory? memory() {
    final text = _settings.peek(PrefKeys.syncState);
    if (text == null) return null;
    if (_read case (final read, final memory) when read == text) return memory;
    final memory = SyncMemory.fromText(text);
    _read = (text, memory);
    return memory;
  }

  @override
  Future<void> begin(SyncSpace space, SyncMemory memory) async {
    // Nothing says that there is one before its secret is kept.
    await _settings.set(PrefKeys.syncState, null);
    hasBegun = true;
    await _secrets.write(SecureKeys.syncSecret, space.toSecret());
    // Before what says that there is a space: cut off in between, the sync is off,
    // and nothing of the new space is ever told to the old server.
    if (movesTo case (:final server, :final ours)) {
      await keepServer(_settings, server, ours: ours);
    }
    await keep(memory);
  }

  @override
  Future<void> keep(SyncMemory memory) =>
      _settings.set(PrefKeys.syncState, memory.toText());

  @override
  Future<void> clear() async {
    try {
      await _settings.set(PrefKeys.syncState, null);
    } finally {
      await _secrets.delete(SecureKeys.syncSecret);
    }
  }

  /// Takes the key out of the app's own settings, where it lies on a Mac
  /// ([SecureKeys.copiedOnlyShutOut]): for one that no sync goes with, after the app
  /// was ended between the two.
  Future<void> dropOpenKey() async {
    if (_secrets case final AppSecrets secrets
        when secrets.isInTheOpen(SecureKeys.syncSecret)) {
      await secrets.delete(SecureKeys.syncSecret);
    }
  }
}

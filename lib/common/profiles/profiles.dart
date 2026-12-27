import 'dart:async';

import 'package:flutter/widgets.dart' show SizedBox, Widget, immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'profiles.g.dart';

/// The profiles of this device.
@Riverpod(keepAlive: true)
ProfileStore profileStore(Ref ref) => ref.watch(driftProfileStoreProvider);

/// Everything that a backup and a sync carry.
@Riverpod(keepAlive: true)
PortableRecords portableRecords(Ref ref) => DriftPortableRecords(
  shared: ref.watch(appDatabaseProvider),
  files: ref.watch(profileFilesProvider),
  profiles: ref.watch(driftProfileStoreProvider),
  settings: ref.watch(devicePreferencesProvider),
  secrets: ref.watch(secureStoreProvider),
  repositories: ref.watch(extensionRepositoryStoreProvider),
  plugins: ref.watch(extensionPluginStoreProvider),
  extensionData: ref.watch(extensionDataStoreProvider),
);

/// [profileStoreProvider]'s store by its own class, for [portableRecordsProvider],
/// which writes the profiles that a backup brings through it.
@Riverpod(keepAlive: true)
DriftProfileStore driftProfileStore(Ref ref) => DriftProfileStore(
  ref.watch(appDatabaseProvider),
  settings: ref.watch(devicePreferencesProvider),
  erase: ref.watch(profileEraserProvider),
);

/// Takes away what a profile has beside its row ([eraseProfile]).
typedef ProfileEraser = Future<void> Function(String id);

@Riverpod(keepAlive: true)
ProfileEraser profileEraser(Ref ref) {
  final files = ref.watch(profileFilesProvider);
  final settings = ref.watch(devicePreferencesProvider);
  final secrets = ref.watch(secureStoreProvider);
  return (id) =>
      eraseProfile(id, files: files, settings: settings, secrets: secrets);
}

/// What stands in the app's place while somebody has to say who they are: a page
/// over the [profiles] that begins on the [last]. It opens one through
/// [Profiles.open]. Start-up overrides it.
typedef WhoIsWatchingPage = Widget Function(
  List<Profile> profiles,
  Profile last,
);

@Riverpod(keepAlive: true)
WhoIsWatchingPage whoIsWatchingPage(Ref ref) =>
    (_, _) => const SizedBox.shrink();

/// Takes the app's root down and brings it back over the profile [id].
///
/// With [asks] it isn't said yet that they are there, as when the one that was
/// open is deleted. [work] runs in between, when nothing of the app does, with
/// providers of its own that are over [id] already.
typedef ProfileSwitch = Future<void> Function(
  String id, {
  bool asks,
  Future<void> Function(ProviderContainer providers)? work,
});

/// Start-up overrides it. Without that, as in a test of a page, the providers are
/// made anew where they are.
@Riverpod(keepAlive: true)
ProfileSwitch profileSwitch(Ref ref) => (id, {asks = false, work}) async {
  final container = ref.container;
  final choice = container.read(profileChoiceProvider);
  if (asks) {
    choice.ask(id);
  } else {
    choice.make(id);
  }
  container.invalidate(openProfileIdProvider);
  await work?.call(container);
  await container.read(profilesProvider.future);
};

/// Who uses the app now.
@immutable
sealed class ProfilesState {
  const ProfilesState(this.profiles);

  /// All of them, by their places, never empty. With one, the app shows nothing
  /// of profiles.
  final List<Profile> profiles;
}

/// One of them is open: the app's pages are its.
final class ProfileOpened extends ProfilesState {
  const ProfileOpened(super.profiles, this.profile);

  final Profile profile;
}

/// Somebody has to say who they are: at the start on a TV with several, and
/// anywhere when the last one has a PIN. Nothing of a person's is read until then,
/// and none of the app's pages is there.
final class ProfileAsked extends ProfilesState {
  const ProfileAsked(super.profiles, this.last);

  /// The one that was open last, to begin on.
  final Profile last;
}

/// Which profile is open, and how another one is opened.
///
/// To make, name, lock and order them, ask [profileStoreProvider]. What takes
/// the file of one away goes through here: [remove] and [forget].
///
/// **Opening another starts the app's pages anew,** as Reset Data does: every
/// page and provider goes, so nothing may be done after it, and nothing of one
/// person's stays in memory for the next. Downloads go on meanwhile.
@Riverpod(keepAlive: true, retry: neverRetry)
class Profiles extends _$Profiles {
  late String _openId;

  /// Whether the question was asked: it stands until somebody has chosen, also
  /// when a sync takes the reason for it away meanwhile.
  bool _isAsked = false;

  /// The list is listened to here, and its states are set as they come: Riverpod
  /// would pause a stream while nobody looks at this provider. Then who asks once
  /// would get a name from before, a profile or a PIN that the sync brings would
  /// not be kept for the next start ([_keep]), and the database, which waits for
  /// each listener as it closes, would wait for good.
  @override
  Stream<ProfilesState> build() {
    _openId = ref.watch(openProfileIdProvider);
    _isAsked = false;
    final list = ref.watch(profileStoreProvider).watch().listen(
      (profiles) {
        _keep(profiles);
        state = AsyncData(_stateOf(profiles));
      },
      onError: (Object error, StackTrace trace) =>
          state = AsyncError(error, trace),
    );
    ref.onDispose(() => list.cancel().ignore());
    return const Stream.empty();
  }

  ProfileChoice get _choice => ref.read(profileChoiceProvider);

  ProfilesState _stateOf(List<Profile> profiles) {
    final open = profiles.firstWhere(
      (profile) => profile.id == _openId,
      orElse: () => profiles.first,
    );
    if (_choice.isMade(_openId)) return ProfileOpened(profiles, open);
    _isAsked |=
        _choice.isWanted ||
        open.hasPin ||
        profiles.length > 1 && ref.read(deviceFactsProvider).isTv;
    return _isAsked
        ? ProfileAsked(profiles, open)
        : ProfileOpened(profiles, open);
  }

  /// Keeps for the next start who is there, as long as it has something to do
  /// about profiles ([PrefKeys.openProfile]). One that is gone is left there: that
  /// start deletes what it has left ([chosen]).
  void _keep(List<Profile> profiles) {
    if (!profiles.any((profile) => profile.id == _openId)) return;
    final id = profiles.length > 1 || profiles.first.hasPin ? _openId : null;
    final settings = ref.read(devicePreferencesProvider);
    if (settings.peek(PrefKeys.openProfile) == id) return;
    settings
        .set(PrefKeys.openProfile, id)
        .catchError(
          (Object error) => talker.warning(
            'Profiles: who is here could not be kept (${error.runtimeType})',
          ),
        )
        .ignore();
  }

  /// Completes once it is known who is there: at once where nobody has to be
  /// asked. It calls [onAsked] when somebody has to be. The data layer waits for
  /// it (`dataReadyProvider`).
  Future<void> chosen({required void Function() onAsked}) async {
    final profiles = await ref.read(profileStoreProvider).list();
    if (!ref.mounted) return;
    if (!profiles.any((profile) => profile.id == _openId)) {
      // The last run was cut off after the profile had gone, or another device
      // deleted it: nobody is there any more, and the root goes.
      await leaveDeleted();
      return Completer<void>().future;
    }
    _keep(profiles);
    // What the last run couldn't delete. Nobody waits for it.
    ref.read(profileStoreProvider).eraseLeft().ignore();
    final now = _stateOf(profiles);
    state = AsyncData(now);
    switch (now) {
      case ProfileOpened():
        _choice.make(_openId);
      case ProfileAsked():
        onAsked();
        await _choice.made(_openId);
    }
  }

  /// Opens [id], with its [pin] where it has one: the answer says whether that
  /// was right, or that there has to be one ([PinNeeded]).
  ///
  /// The one that is open already isn't opened again.
  Future<PinAnswer> open(String id, {String? pin}) async {
    final store = ref.read(profileStoreProvider);
    final profiles = await store.list();
    final profile = profiles.where((profile) => profile.id == id).firstOrNull;
    // One that is gone by now isn't on the page either.
    if (profile == null || !ref.mounted) return const PinRight();
    if (_choice.isMade(id)) return const PinRight();
    if (profile.hasPin) {
      if (pin == null) return const PinNeeded();
      final answer = await store.checkPin(id, pin);
      if (answer is! PinRight || !ref.mounted) return answer;
    }
    if (id == _openId) {
      _choice.make(id);
      state = AsyncData(_stateOf(profiles));
    } else {
      await ref.read(profileSwitchProvider)(id);
    }
    return const PinRight();
  }

  /// [ProfileStore.remove], also for the one that is open: the first one is
  /// opened then, or asked for where it has a PIN.
  Future<void> remove(String id) => _without(id, (store) => store.remove(id));

  /// [ProfileStore.forget], also for the one that is open or asked for. End the
  /// sync before it.
  Future<void> forget(String id) => _without(id, (store) => store.forget(id));

  Future<void> _without(
    String id,
    Future<void> Function(ProfileStore store) work,
  ) => id == _openId
      ? _leave((providers) => work(providers.read(profileStoreProvider)))
      : work(ref.read(profileStoreProvider));

  /// Leaves the profile that is open once it was deleted on another device
  /// ([MergeOutcome.isOpenProfileGone]), and deletes what it has left here.
  Future<void> leaveDeleted() {
    final id = _openId;
    return _leave((providers) => providers.read(profileEraserProvider)(id));
  }

  /// Opens the first profile in place of this one, whose file is let go, and has
  /// [work] done in between.
  Future<void> _leave(Future<void> Function(ProviderContainer) work) =>
      ref.read(profileSwitchProvider)(Profile.firstId, asks: true, work: work);
}

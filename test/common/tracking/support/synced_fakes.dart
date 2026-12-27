// What the synced feed's tests share (plan 3H, Task 3H-3a): the app's own
// feed, Trakt client and TMDB client in a container over the stand-ins, with
// the token in a store in memory and an idle scheduler the test runs by
// hand. Tasks 3H-3b and 3H-4 build on it.
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_data/sky_data.dart' show SecureKeys, TraktEndpoints;
import 'package:sky_test/sky_test.dart' show TmdbStandIn, TraktStandIn;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, secureStoreProvider, trackerSyncStoreProvider;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktEndpointsProvider;

import '../../../support/first_profile.dart';
import '../../../support/memory_secure_store.dart';
import '../../../support/memory_tracker_sync_store.dart';
import '../../../support/metadata_container.dart';
import '../../../support/recording_clearance_hook.dart';
import '../../../support/recording_idle_scheduler.dart';

/// A container for the synced feed over [trakt], and [tmdb] when given, as
/// the app builds its providers, disposed when the test ends.
///
/// It is [metadataContainer]'s (TMDB's endpoints [tmdb]'s, a cache in
/// memory, a [RecordingClearanceHook] of its own as the clearance, which
/// `clearanceHookProvider` gives back, and DoH off), with:
/// - **Trakt's endpoints** [trakt]'s, and the client id [clientId], or the
///   stand-in's when none is given: an empty one is a build with no client id;
/// - **the secure store** [store], or one holding the stand-in's token under
///   `SecureKeys.traktAccessToken` when none is given: so a test that counts
///   the store's calls, or plants another token, gives its own;
/// - **Trakt's sign-in** (plan 6E, Ruling 6E-R2): the mark of one, in a
///   [MemoryTrackerSyncStore], when [store] holds a token as the data layer
///   gets ready, or when [signedIn] says so whatever [store] holds;
/// - **the idle scheduler** [scheduler], or a [RecordingIdleScheduler] of its
///   own when none is given: nothing runs a sync until the test does;
/// - **`dataReadyProvider`** [dataReady], or completed, once the marks can be
///   read;
/// - **the app's version**, which the end of a sign-in is noted with;
/// - then [overrides], each winning over the defaults above: an override of
///   one of those eight providers replaces it, since a second override of one
///   provider is refused in a debug build. metadataContainer's own four are
///   not to be overridden here.
///
/// It overrides no `preferencesProvider`, which the feed never reads, and has the
/// first profile open: a test that plants a preference gives one through
/// [overrides]. A [tmdb] left out
/// leaves TMDB's endpoints as the app has them.
///
/// The caller holds the test's sockets to the loopback
/// (`holdSocketsToLoopback`) and sets the person's TMDB key, the stand-in's
/// made-up one, as `TmdbConfig` holds it: neither is done here. Its tests
/// run under `test()`, after `TestWidgetsFlutterBinding.ensureInitialized()`,
/// since reading a client provider reads the memory-pressure bus.
ProviderContainer syncedContainer({
  required TraktStandIn trakt,
  TmdbStandIn? tmdb,
  MemorySecureStore? store,
  RecordingIdleScheduler? scheduler,
  Future<void>? dataReady,
  String? clientId,
  bool? signedIn,
  List<Override> overrides = const [],
}) {
  final taken = {for (final override in overrides) override.origin};
  final held =
      store ?? MemorySecureStore({SecureKeys.traktAccessToken: trakt.token});
  final marks = MemoryTrackerSyncStore();
  final defaults = [
    traktEndpointsProvider.overrideWithValue(
      TraktEndpoints(api: '${trakt.api}', auth: '${trakt.api}'),
    ),
    traktClientIdProvider.overrideWithValue(clientId ?? trakt.clientId),
    secureStoreProvider.overrideWithValue(held),
    trackerSyncStoreProvider.overrideWithValue(marks),
    firstProfileOpen,
    keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
    idleSchedulerProvider.overrideWithValue(
      scheduler ?? RecordingIdleScheduler(),
    ),
    dataReadyProvider.overrideWith((ref) async {
      await dataReady;
      if (signedIn ?? held.entries.containsKey(SecureKeys.traktAccessToken)) {
        marks.values[(Tracker.trakt.storedName, 'account')] = 'connected';
      }
      await marks.warm();
    }),
  ];
  return metadataContainer(
    tmdb: tmdb,
    hook: RecordingClearanceHook(),
    overrides: [
      for (final override in defaults)
        if (!taken.contains(override.origin)) override,
      ...overrides,
    ],
  );
}

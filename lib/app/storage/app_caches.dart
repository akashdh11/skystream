import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show DriftHttpCacheStore;
import 'package:sky_player_android/sky_player_android.dart'
    show SkyPlayerAndroid;
import 'package:sky_player_darwin/sky_player_darwin.dart' show SkyPlayerDarwin;
import 'package:skystream/app/storage/old_player_leftover.dart'
    show OldPlayerLeftover;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show skyImageCacheManagerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show homeSnapshotStoreProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsBytecodeCacheProvider;
import 'package:skystream/common/for_you/for_you.dart'
    show ownForYouStoreProvider;
import 'package:skystream/common/net/net_providers.dart'
    show httpCacheStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart' show neverRetry;
import 'package:skystream/common/storage/app_cache.dart'
    show AppCache, AppCaches, OwnedCache;
import 'package:skystream/common/storage/earlier_loader_files.dart'
    show EarlierLoaderFiles;
import 'package:skystream/common/storage/earlier_temp_files.dart'
    show EarlierTempFiles;
import 'package:skystream/common/updates/update_download.dart'
    show updateFolderProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/app_temp_directory.dart'
    show appTempDirectory;

part 'app_caches.g.dart';

/// What earlier runs left in the temporary folder. Start-up reads it before
/// anything is downloaded, since it takes the time of its making for the
/// start of this run.
@Riverpod(keepAlive: true)
AppCache earlierTempFiles(Ref ref) =>
    EarlierTempFiles(folder: appTempDirectory);

/// What v2's player left in the app's data, or null where it left nothing.
/// Start-up deletes it once a launch, at rest.
@Riverpod(keepAlive: true, retry: neverRetry)
Future<OldPlayerLeftover?> oldPlayerLeftover(Ref ref) =>
    OldPlayerLeftover.ofThisDevice(defaultTargetPlatform);

/// The pieces of films that v2.9.1 left behind.
@Riverpod(keepAlive: true)
AppCache earlierLoaderFiles(Ref ref) => const EarlierLoaderFiles();

/// The one list of what "Clear cache" empties, and what its size counts
/// (plan 6F, R7). A new cache on disk is added here.
///
/// The owners are taken when this is read, so it works on without the
/// container. The two in the database come last, the smaller one first: the
/// web answers' clear gives the file's free room back, the snapshots' too.
@Riverpod(keepAlive: true)
AppCaches appCaches(Ref ref) {
  final pictures = ref.watch(skyImageCacheManagerProvider);
  final scripts = ref.watch(jsBytecodeCacheProvider);
  final snapshots = ref.watch(homeSnapshotStoreProvider);
  final answers = ref.watch(httpCacheStoreProvider);
  final update = ref.watch(updateFolderProvider);
  final forYou = ref.watch(ownForYouStoreProvider);
  return AppCaches([
    OwnedCache(
      'pictures',
      bytes: pictures.totalBytes,
      clear: pictures.emptyCache,
    ),
    OwnedCache(
      'compiled-scripts',
      bytes: scripts.totalBytes,
      clear: scripts.clear,
    ),
    ref.watch(earlierTempFilesProvider),
    ref.watch(earlierLoaderFilesProvider),
    OwnedCache('update', bytes: update.totalBytes, clear: update.clear),
    ?_films,
    OwnedCache(
      'home-snapshots',
      bytes: snapshots.totalBytes,
      clear: snapshots.clear,
    ),
    if (forYou != null)
      OwnedCache('for-you', bytes: forYou.totalBytes, clear: forYou.clear),
    if (answers is DriftHttpCacheStore)
      OwnedCache(
        'web-answers',
        bytes: answers.totalBytes,
        clear: answers.clear,
      ),
  ]);
}

/// What the player's engine keeps of films on the disk. mpv, on Windows and
/// Linux, keeps none.
AppCache? get _films => switch (defaultTargetPlatform) {
  TargetPlatform.android => const OwnedCache(
    'films',
    bytes: SkyPlayerAndroid.diskCacheBytes,
    clear: SkyPlayerAndroid.clearDiskCache,
  ),
  TargetPlatform.iOS || TargetPlatform.macOS => const OwnedCache(
    'films',
    bytes: SkyPlayerDarwin.diskCacheBytes,
    clear: SkyPlayerDarwin.clearDiskCache,
  ),
  _ => null,
};

/// Empties the films alone, for a Factory Reset: on Apple's systems they lie
/// outside the app's own folders, which are all that it deletes otherwise.
Future<void> clearFilmCache() async => _films?.clear();

/// Has the engine of the system the app runs on let go of what it keeps of the
/// film that was closed last (`forgetLastFilmProvider`). mpv keeps nothing. It
/// never throws: that film goes by itself some minutes later.
Future<void> forgetLastFilm() async {
  try {
    await switch (defaultTargetPlatform) {
      TargetPlatform.android => SkyPlayerAndroid.forgetLastFilm(),
      TargetPlatform.iOS ||
      TargetPlatform.macOS => SkyPlayerDarwin.forgetLastFilm(),
      _ => null,
    };
  } on Object catch (error) {
    talker.warning('The last film was not forgotten (${error.runtimeType})');
  }
}

/// How many bytes [appCaches] hold together, for "Clear cache". It is counted
/// off this isolate, while somebody looks at the row and not before.
///
/// A count that has begun is finished, so a page that is left and opened again
/// meanwhile waits for the same one. The next opening after that counts anew.
@Riverpod(retry: neverRetry)
Future<int> appCacheBytes(Ref ref) async {
  final link = ref.keepAlive();
  try {
    return await ref.watch(appCachesProvider).bytes();
  } finally {
    link.close();
  }
}

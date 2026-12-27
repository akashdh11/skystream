/// The films that v2 had begun, for the [DownloadManager] (plan 5B, R19).
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        downloadRecordStoreProvider,
        preferencesProvider,
        v2ImporterProvider;
import 'package:skystream/common/data/v2_download_folders.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_manager.dart'
    show DownloadManager;
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/film_head.dart';
import 'package:skystream/common/downloads/free_space.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/site_check.dart';
import 'package:skystream/common/downloads/take_over.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// How it ended that a part was brought: how many [bytes] of the film lie where
/// the engine wants it, or the [error] that came instead. Neither when nobody
/// wanted it any more on the way.
typedef Brought = ({int? bytes, Object? error});

/// The two things that are to be done with what v2 had begun: it becomes ours
/// ([V2TakeOver]), and then each part goes to where the engine wants it
/// ([bring]), before the engine hears of the download.
///
/// To bring one can take minutes, on another drive or when its site has to say
/// how the film begins. So it runs beside the download's turn, as a bot check
/// does, and no pause waits for it.
class LeftFilms {
  LeftFilms({
    required this.takeOver,
    required this._parts,
    required this._heads,
    required this._space,
    required this._isOnline,
    this.isAtOnce = false,
    this.limit = const Duration(seconds: 130),
  });

  final V2TakeOver takeOver;
  final V2Parts _parts;
  final FilmHeads _heads;
  final FreeSpace _space;

  /// Whether the internet is there ([isInternetThere]).
  final Future<bool> Function() _isOnline;

  /// Whether each part is brought as soon as its download is ours, also of one
  /// that is paused: on a computer it lies in the system's temporary folder,
  /// which is emptied with a restart.
  final bool isAtOnce;

  /// How long an order waits for v2's to be ours.
  final Duration limit;

  /// How often a site is asked that can't be reached though the internet is
  /// there, and one that says it is busy. After that the engine asks, and says
  /// what is the matter.
  static const int silentTries = 4;
  static const int busyTries = 40;

  final Map<String, _Order> _orders = {};

  /// Ends when v2's are ours, or after [limit].
  Future<void> taken() {
    takeOver.look();
    return takeOver.over.timeout(limit, onTimeout: () {});
  }

  /// Whether something may have been left of the download [id].
  Future<bool> has(String id) => _parts.has(id);

  /// Whether the part of [id] is on its way.
  bool isBringing(String id) => _orders[id]?.isWanted ?? false;

  /// Has the part of [id] brought to the place [to], below the folder [below],
  /// and answers at once. One that is on its way already goes on.
  ///
  /// [onLater] is told each time that the site gives no answer now, with whether
  /// it is busy, and [onOver] once, at the end. Until that calls [end], the part
  /// counts as being on its way. [makeWay] has the engine give up what it has
  /// begun of its own ([V2Parts.bring]).
  void bring(
    String id, {
    required SavedLink link,
    required String to,
    required String below,
    required Future<void> Function({required bool isBusy}) onLater,
    required Future<bool> Function() makeWay,
    required Future<void> Function(Brought brought) onOver,
  }) {
    if (_orders[id] case final order?) {
      order.isWanted = true;
      return;
    }
    final order = _orders[id] = _Order();
    unawaited(
      _bring(
        id,
        order,
        link: link,
        to: to,
        below: below,
        onLater: onLater,
        makeWay: makeWay,
      ).then(onOver).catchError((Object error) {
        talker.warning(
          "Downloads: one of v2's does not go on (${error.runtimeType})",
        );
      }),
    );
  }

  Future<Brought> _bring(
    String id,
    _Order order, {
    required SavedLink link,
    required String to,
    required String below,
    required Future<void> Function({required bool isBusy}) onLater,
    required Future<bool> Function() makeWay,
  }) async {
    var silent = 0;
    var busy = 0;
    var isBusy = false;
    try {
      final bytes = await _parts.bring(
        id,
        to: to,
        below: below,
        free: () async => (await _space.at(below)).free,
        head: () async {
          final head = await _heads.of(link, count: V2Parts.headBytes);
          if (head is! HeadLater) return head;
          isBusy = head.isBusy;
          final isEnough = isBusy
              ? ++busy >= busyTries
              : await _isOnline() && ++silent >= silentTries;
          return isEnough ? const HeadRefused() : head;
        },
        isWanted: () => order.isWanted,
        onLater: () => onLater(isBusy: isBusy),
        makeWay: makeWay,
      );
      return (bytes: bytes, error: null);
    } on Object catch (error) {
      return (bytes: null, error: error);
    } finally {
      order.over.complete();
    }
  }

  /// The end of [id]'s is taken in. The next [bring] begins anew.
  void end(String id) => _orders.remove(id);

  /// Nobody wants [id] to go on now. What is on its way stops soon, but where
  /// all are brought at once it goes on.
  void pause(String id) {
    if (!isAtOnce) _orders[id]?.isWanted = false;
  }

  /// Deletes what was left of the download [id], which is finished or removed.
  /// It never throws: what stays is found by the next start's look.
  Future<void> drop(String id) async {
    try {
      if (_orders[id] case final order?) {
        order.isWanted = false;
        await order.over.future;
      }
      if (await has(id)) await _parts.drop(id);
    } on Object catch (error) {
      talker.warning(
        "Downloads: one of v2's was not deleted (${error.runtimeType})",
      );
    }
  }

  /// Stops all that is on its way. It goes on at the next start of the app.
  void close() {
    for (final order in _orders.values) {
      order.isWanted = false;
    }
    _parts.close();
  }
}

/// One part on its way.
final class _Order {
  bool isWanted = true;
  final over = Completer<void>();
}

/// The app's [LeftFilms], or null on iOS, where the package that began v2's
/// downloads goes on with them. A new download and one of v2's must not get one
/// name, so they share the [places].
LeftFilms? leftFilmsOf(Ref ref, DownloadPlaces places) {
  if (Platform.isIOS) return null;
  final support = ref.watch(appSupportDirectoryProvider);
  final prefs = ref.watch(preferencesProvider);
  final importer = ref.watch(v2ImporterProvider);
  const sites = DownloadSites();
  final parts = V2Parts(folder: v2PartsFolder(support));
  return LeftFilms(
    takeOver: V2TakeOver(
      store: ref.watch(downloadRecordStoreProvider),
      tasks: ref.watch(v2TasksProvider),
      parts: parts,
      places: places,
      sites: sites,
      importIsDone: importer.peekDone,
      isAllRead: importer.hasReadDownloads,
      folders: () => v2DownloadFolders(support: support, prefs: prefs),
      saved: ref.watch(savedFilesProvider).folders,
      installedAt: () async => (await PackageInfo.fromPlatform()).installTime,
    ),
    parts: parts,
    heads: FilmHeads(asker: ref.watch(siteAskerProvider), sites: sites),
    space: ref.watch(freeSpaceProvider),
    isOnline: () => isInternetThere(ref.read(skyDioProvider)),
    isAtOnce: !Platform.isAndroid,
  );
}

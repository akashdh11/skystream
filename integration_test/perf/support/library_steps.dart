/// Library's steps for its perf suites (plan 5A, task 5A-11): somebody's
/// library in the app's own stores ([LibrarySeed]), with pictures from the
/// suite's own server, then the tabs opened and left as a person does, and all
/// of it taken off the app again.
///
/// It waits in real time and never pumps (`perf_report.dart`).
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show LibraryTab;
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        bookmarkStoreProvider,
        downloadRecordStoreProvider,
        historyStoreProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/library/application/downloads_list.dart'
    show ShowEntry;
import 'package:skystream/features/library/application/library_downloads.dart'
    show downloadLooksProvider, downloadsListProvider, openShowsProvider;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;

import '../../support/library_seed.dart';
import 'perf_report.dart';
import 'poster_server.dart';

/// Somebody's library on the app, for one suite.
final class LibrarySteps {
  LibrarySteps._(this._pictures);

  /// How many pictures the server draws: more than the usual library has shows
  /// and films, so that none of them shares one.
  static const int pictures = 105;

  /// Serves the pictures.
  static Future<LibrarySteps> serve() async =>
      LibrarySteps._(await PosterServer.start(count: pictures));

  final PosterServer _pictures;
  Directory? _folder;

  /// Writes a library of [size] into the app's stores.
  ///
  /// It fails and writes nothing when the app has a library already: an earlier
  /// suite's that ended half-way, or somebody's own.
  Future<LibrarySeed> plant(
    ProviderContainer container,
    LibrarySize size,
  ) async {
    final downloads = container.read(downloadRecordStoreProvider);
    final bookmarks = container.read(bookmarkStoreProvider);
    final history = container.read(historyStoreProvider);
    expect(
      [
        await downloads.isEmpty(),
        (await bookmarks.all()).isEmpty,
        (await history.watchAll(limit: 1).first).isEmpty,
      ],
      [true, true, true],
      reason:
          'the app has no downloads, no bookmarks and no history before the '
          'suite writes its own: take the preview app off the device first',
    );
    final folder = _folder = Directory(
      p.join(container.read(appSupportDirectoryProvider).path, 'library_seed'),
    );
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    return LibrarySeed.plant(
      downloads: downloads,
      bookmarks: bookmarks,
      history: history,
      folder: folder,
      nowMs: DateTime.now().millisecondsSinceEpoch,
      size: size,
      pictures: _pictures.baseUrl,
      pictureCount: pictures,
    );
  }

  /// Opens Library on [tab], and waits until its first row or card is there.
  static Future<void> open(ProviderContainer container, LibraryTab tab) async {
    container.read(appNavigatorProvider).openLibrary(tab);
    if (tab == LibraryTab.downloads) {
      await pollUntil(
        () => container.read(downloadsListProvider).value?.first != null,
        within: const Duration(seconds: 30),
        what: 'the list of the downloads',
      );
    }
    await untilThere(firstStopOf(container, tab));
  }

  /// Waits until the stop [stopId] is on the screen.
  static Future<void> untilThere(String stopId) => pollUntil(
    () => findStop(stopId).evaluate().isNotEmpty,
    within: const Duration(seconds: 30),
    what: '$stopId on Library',
  );

  /// Opens the card of every show, once the disk has said what is there.
  static Future<int> openShows(ProviderContainer container) async {
    await pollUntil(
      () => container.read(downloadLooksProvider).isNotEmpty,
      within: const Duration(seconds: 30),
      what: 'the look at the files',
    );
    final list = container.read(downloadsListProvider).requireValue;
    final shows = list.entries.whereType<ShowEntry>().toList();
    final open = container.read(openShowsProvider.notifier);
    for (final show in shows) {
      if (!show.isOpen) open.toggle(show.show);
    }
    return shows.length;
  }

  /// Puts focus on Library's stop [stopId] as code outside the focus engine asks
  /// it to, once it is there.
  static Future<void> focusOn(String stopId) => pollUntil(
    () {
      final screens = find.byType(LibraryScreen).evaluate();
      if (screens.isEmpty) return false;
      final screen = screens.first;
      return FocusEngine.of(screen)
          .focusStop(FocusMemory.routeKeyOf(screen), stopId);
    },
    within: const Duration(seconds: 5),
    what: '$stopId to take focus',
  );

  /// The stop of the first row of Downloads, and of the first card of the other
  /// two tabs.
  static String firstStopOf(ProviderContainer container, LibraryTab tab) =>
      switch (tab) {
        LibraryTab.downloads => downloadStopOf(
          container.read(downloadsListProvider).requireValue.first!,
        ),
        LibraryTab.bookmarks => 'library-bookmarks.0',
        LibraryTab.history => 'library-history.0',
      };

  /// Takes the library off the app, whatever the suite found, and stops the
  /// server.
  Future<void> remove(ProviderContainer container) async {
    try {
      final folder = _folder;
      if (folder == null) return;
      await container.read(downloadRecordStoreProvider).clear();
      await container.read(bookmarkStoreProvider).clear();
      await container.read(historyStoreProvider).clear();
      if (folder.existsSync()) await folder.delete(recursive: true);
    } finally {
      await _pictures.close();
    }
  }
}

/// Library on a device, with no network (plan 5A, task 5A-11): what somebody
/// does who is on a train with a library of their own.
///
/// The real app starts through `bootstrap()`, and somebody's library is written
/// through its own stores, with real files ([LibrarySeed]). Then, by the keys
/// of a remote on a TV and by touch elsewhere:
///
/// 1. Library opens on Downloads. The card of the first show opens, and its
///    first episode plays from the disk. The player's own Next plays the second,
///    which stays for twelve seconds: a picture of the screen then has the line
///    of the subtitle that lies beside it.
///    Back returns to Library, to the row it was left at.
/// 2. Another show is deleted, from its own button on a TV and from its menu
///    elsewhere: its card, its rows in the store and its files are gone, no file
///    of another show is, and on a TV focus has a row.
///    Then two films of different titles that lie at one path, as v2 left those
///    whose names had no letter it kept: the first is removed, and the file stays
///    for the second, in the phone's shared storage on Android.
/// 3. A bookmark is removed, and Undo in the toast brings it back, on phones and
///    desktops alone: a TV's toast has no action (`showNfToast`), so there it
///    stays removed.
/// 4. Clear all empties History, and says so on the page.
///
/// **No network at all:** every connection that would leave the device is
/// refused and noted, from the app's first moment on ([LoopbackOnly]). From
/// Library's opening to the end none may have been tried: a saved film and a
/// library are on the device, and nothing of them may wait for a site.
///
/// The app's data is the preview app's, and has to be without downloads,
/// bookmarks and history: the test writes its own, and takes them off again
/// whatever happened.
///
/// It prints one line, `LIBRARY-CORE {…}`: the target, how long the first
/// picture took from the press on, and the hosts that were refused before
/// Library opened, which are the app's start and no fault of Library's.
///
/// **Running it:** on a fresh install of the preview app, by the lane's rules
/// for devices:
///
/// ```sh
/// flutter test integration_test/library/library_core_test.dart \
///     -d DEVICE --flavor preview
/// ```
///
/// On Windows and Linux, where the film has a window of its own
/// (`film_binding.dart`), with `flutter drive`, and the channel in the flavor's
/// place:
///
/// ```sh
/// flutter drive -d windows --dart-define=SKYSTREAM_CHANNEL=preview \
///     --driver test_driver/integration_test.dart \
///     --target integration_test/library/library_core_test.dart
/// ```
// The suite's line is its result.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusStop, FormFactor;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getExternalStorageDirectory;
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        DownloadPhase,
        LibraryTab,
        MultimediaContentType,
        MultimediaItem;
import 'package:sky_data/sky_data.dart' show DownloadFile, DownloadRecord;
import 'package:sky_test/sky_test.dart'
    show LoopbackDirect, LoopbackOnly, findStop, focusedStopId, press;
import 'package:skystream/app/bootstrap/bootstrap.dart'
    show BootstrapDeps, bootstrap;
import 'package:skystream/app/router/player_route_host.dart'
    show PlayerRouteHost;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        bookmarkStoreProvider,
        dataReadyProvider,
        downloadRecordStoreProvider,
        historyStoreProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, startupTimelineProvider;
import 'package:skystream/common/downloads/delete_question.dart'
    show deleteQuestionSettles;
import 'package:skystream/common/downloads/removal.dart'
    show savedRemovalProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/library/application/downloads_list.dart'
    show DownloadsEntry, DownloadsList, ShowEntry;
import 'package:skystream/features/library/application/library_downloads.dart'
    show downloadLooksProvider, downloadsListProvider;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/device_steps.dart';
import '../support/film_binding.dart' show bindForFilms, filmHasItsWindow;
import '../support/library_seed.dart';
import '../support/plain_app.dart' show expectPreviewApp;
import '../support/player_controls.dart'
    show playerButton, playerControls, playerHas, playerHasBegun;

/// How long one step may take on a slow device.
const Duration _patience = Duration(seconds: 30);

/// The first film of a run waits for the engine to be set up.
const Duration _firstFilm = Duration(minutes: 2);

/// How long the second episode plays, for whoever takes a picture of its
/// subtitle every few seconds: `The harbor is quiet tonight.`
const Duration _subtitleStands = Duration(seconds: 12);

void main() {
  bindForFilms();

  testWidgets(
    'Library with no network: a saved episode plays and the next one after it, '
    'a show is deleted, a bookmark comes back, and History is emptied',
    (tester) async {
      final line = <String, Object?>{'target': null};
      // bootstrap()'s error capture replaces both, and the binding checks them
      // as the test body ends.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      final httpBefore = HttpOverrides.current;
      final ioBefore = IOOverrides.current;
      final guard = LoopbackOnly();
      _Run? run;
      keepAwake();
      try {
        await _expectPreviewApp();
        HttpOverrides.global = LoopbackDirect();
        IOOverrides.global = guard;
        final container = await _startApp(tester);
        run = _Run(tester, container, guard, line);
        await run.all();
      } finally {
        print('LIBRARY-CORE ${jsonEncode(line)}');
        await run?.takeOff();
        HttpOverrides.global = httpBefore;
        IOOverrides.global = ioBefore;
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// Writes nothing unless this is the preview app. A Windows or Linux build says
/// that by its channel alone: its package has one name for both.
Future<void> _expectPreviewApp() async {
  if (!Platform.isWindows && !Platform.isLinux) return expectPreviewApp();
  expect(
    AppChannel.current,
    AppChannel.preview,
    reason: 'run it with --dart-define=SKYSTREAM_CHANNEL=preview',
  );
}

/// Starts the real app, and gives its container once it is idle.
Future<ProviderContainer> _startApp(WidgetTester tester) async {
  unawaited(
    bootstrap(
      const BootstrapDeps(
        // The root is bootstrap()'s own ProviderScope.
        // ignore: riverpod_lint/missing_provider_scope
        run: runApp,
      ),
    ),
  );
  await pumpUntil(
    tester,
    () => find.byType(AppShell).evaluate().isNotEmpty,
    reason: 'the shell',
    timeout: const Duration(minutes: 1),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AppShell)),
  );
  final timeline = container.read(startupTimelineProvider);
  await pumpUntil(
    tester,
    () => timeline[StartupMarks.firstIdle] != null,
    reason: 'first idle',
  );
  return container;
}

class _Run {
  _Run(this.tester, this.container, this.guard, this.line);

  final WidgetTester tester;
  final ProviderContainer container;
  final LoopbackOnly guard;
  final Map<String, Object?> line;

  Directory? _folder;
  Directory? _shared;
  late final LibrarySeed _seed;

  late final bool _isTv = FormFactor.of(tester.element(find.byType(AppShell)))
      .isTv;

  // Under the player the shell is there, but off the stage.
  AppLocalizations get _l10n => AppLocalizations.of(
    tester.element(find.byType(AppShell, skipOffstage: false)),
  )!;

  Future<void> all() async {
    line['target'] = _isTv ? 'tv' : Platform.operatingSystem;
    await _plant();
    line['refused_before'] = [...guard.refused];
    final before = guard.refused.length;

    await _plays();
    await _deletes();
    await _sparesTheOther();
    await _undoes();
    await _clears();

    expect(
      guard.refused.skip(before),
      isEmpty,
      reason: 'neither Library nor a saved film asks the network for anything',
    );
  }

  // -- The library -----------------------------------------------------------

  Future<void> _plant() async {
    await container.read(dataReadyProvider.future);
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
      reason: 'the preview app has a library of its own: take it off first',
    );
    final folder = _folder = Directory(
      p.join(container.read(appSupportDirectoryProvider).path, 'library_core'),
    );
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    // Without pictures: one would be asked for over the network.
    _seed = await LibrarySeed.plant(
      downloads: downloads,
      bookmarks: bookmarks,
      history: history,
      folder: folder,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Takes the library off the app again.
  Future<void> takeOff() async {
    final folder = _folder;
    if (folder == null) return;
    await container.read(downloadRecordStoreProvider).clear();
    await container.read(bookmarkStoreProvider).clear();
    await container.read(historyStoreProvider).clear();
    for (final it in [folder, ?_shared]) {
      if (it.existsSync()) it.deleteSync(recursive: true);
    }
  }

  // -- 1. Playing ------------------------------------------------------------

  Future<void> _plays() async {
    container.read(appNavigatorProvider).openLibrary(LibraryTab.downloads);
    await _until(
      () => find.byType(LibraryScreen).evaluate().isNotEmpty,
      'Library',
    );
    await _until(
      () => container.read(downloadLooksProvider).isNotEmpty,
      'the look at the files',
    );
    final show = _show(LibrarySeed.playableShow);
    await _activate(downloadStopOf(show.key), 'the card of the first show');
    await _until(
      () => _show(LibrarySeed.playableShow).isOpen,
      'its card to open',
    );

    final first = downloadStopOf(
      DownloadsEntry.keyOfTask(_seed.playable.first),
    );
    final watch = Stopwatch()..start();
    await _activate(first, 'its first episode');
    await _until(
      () => playerHasBegun(tester) && playerHas(tester, PlayerStop.next),
      'the first episode to play, with a next one',
      within: _firstFilm,
    );
    line['first_picture_ms'] = watch.elapsedMilliseconds;
    expect(
      playerHas(tester, PlayerStop.previous),
      isFalse,
      reason: 'nothing comes before the first episode',
    );

    await _pressInPlayer(PlayerStop.next);
    await _until(
      () => playerHasBegun(tester) && playerHas(tester, PlayerStop.previous),
      'the second episode to play, from the disk as well',
      within: const Duration(minutes: 1),
    );
    // Its subtitle stands from its first second on. The player draws it itself,
    // so only a picture of the screen shows it.
    await _wait(_subtitleStands, () => !_isPlayerUp);
    expect(_isPlayerUp, isTrue, reason: 'the second episode plays on');

    for (var i = 0; i < 4 && _isPlayerUp; i++) {
      await press(tester, 'B');
      await _wait(const Duration(seconds: 2), () => !_isPlayerUp);
    }
    await _until(() => !_isPlayerUp, 'the player to close on Back');
    await _until(
      () => findStop(first).evaluate().isNotEmpty,
      "Library as it was left, with the show's card open",
    );
    if (_isTv) {
      await _until(
        () => focusedStopId() == first,
        'focus to be back on the episode that was opened',
      );
    }
  }

  bool get _isPlayerUp => find.byType(PlayerRouteHost).evaluate().isNotEmpty;

  /// Presses the player's button. By touch its bars are shown first: they leave
  /// by themselves, and a tap on the picture brings them back. On a TV the way
  /// there by the arrows is for the player's own tests, and where the film has a
  /// window of its own its bars are no widgets.
  Future<void> _pressInPlayer(PlayerStop stop) async {
    if (_isTv || filmHasItsWindow) return playerControls(tester)!.press(stop);
    final button = playerButton(stop);
    if (button.hitTestable().evaluate().isEmpty) {
      await tester.tapAt(tester.getCenter(find.byType(PlayerRouteHost)));
      await _until(
        () => button.hitTestable().evaluate().isNotEmpty,
        "the player's bars to show ${stop.name}",
      );
    }
    await tester.tap(button);
    await tester.pump();
  }

  // -- 2. Deleting -----------------------------------------------------------

  Future<void> _deletes() async {
    final store = container.read(downloadRecordStoreProvider);
    // The first show after it that is finished as a whole. None of its files is
    // another download's: those two are the first show's.
    final show = _list.entries
        .whereType<ShowEntry>()
        .where((show) => show.title != LibrarySeed.playableShow)
        .firstWhere((show) => show.done == show.episodes);
    final ids = {..._list.episodesOf(show.show)};
    final before = {
      for (final record in await store.all()) record.taskId: record,
    };
    final files = [for (final id in ids) File(before[id]!.file!.path)];
    expect(files.map((file) => file.existsSync()), everyElement(isTrue));
    final others = _files().difference({for (final file in files) file.path});

    final stop = downloadStopOf(show.key);
    if (_isTv) {
      await _activate('$stop.delete', "the show's Delete");
    } else {
      await _activate('$stop.more', "the show's menu");
      await _tapText(_l10n.deleteAll);
    }
    await _until(
      () => findStop('confirm.ok').evaluate().isNotEmpty,
      'the question',
    );
    if (_isTv) {
      await _until(
        () => focusedStopId() == 'confirm.cancel',
        'focus on the button that deletes nothing',
      );
    }
    // It takes no answer that comes too soon to be meant for it.
    await _wait(deleteQuestionSettles * 1.5, () => false);
    await _activate('confirm.ok', "the question's Delete");
    await _until(
      () => findStop(stop).evaluate().isEmpty,
      'the card of the show to go',
    );
    await _until(
      () => files.every((file) => !file.existsSync()),
      'its files to go',
    );
    expect(
      {for (final record in await store.all()) record.taskId},
      before.keys.toSet().difference(ids),
      reason: 'its rows are gone, and nobody else\'s',
    );
    expect(await store.removing(), isEmpty, reason: 'nothing is left half-way');
    expect(_files(), others, reason: 'no file of another title has gone');
    if (_isTv) {
      await _until(
        () => focusedStopId()?.startsWith('library-downloads.') ?? false,
        'focus on a row',
      );
    }
  }

  /// Removes one of two films of different titles that are at one path, and then
  /// the other. A third film of the same folder stays.
  Future<void> _sparesTheOther() async {
    final store = container.read(downloadRecordStoreProvider);
    // Android's shared storage, where v2 put its films, ignores case and has
    // rules of its own. This folder of it needs no permission.
    final shared = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : null;
    final folder = _shared = Directory(
      p.join((shared ?? _folder!).path, 'library_core_shared'),
    );
    final both = File(p.join(folder.path, '.mkv'));
    final third = File(p.join(folder.path, 'Lantern.mkv'));
    for (final file in [both, third]) {
      file
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(1000, 7));
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final (i, (title, file)) in [
      ('काँच का घर', both),
      ('東京の夜', both),
      ('Lantern', third),
    ].indexed) {
      await store.save(
        DownloadRecord.of(
          taskId: 'shared-$i',
          item: MultimediaItem(
            title: title,
            url: 'https://films.invalid/shared/$i',
            posterUrl: '',
            contentType: MultimediaContentType.movie,
          ),
          createdAtMs: now,
          phase: DownloadPhase.done,
          file: DownloadFile(file.path),
          totalBytes: 1000,
          finishedAtMs: now,
        ),
      );
    }
    final removal = container.read(savedRemovalProvider);
    expect((await removal.remove(['shared-0'])).gone, {'shared-0'});
    expect(await store.record('shared-0'), isNull);
    expect(both.existsSync(), isTrue, reason: "the other title's film stays");
    expect(await store.record('shared-1'), isNotNull);

    expect((await removal.remove(['shared-1'])).gone, {'shared-1'});
    expect(both.existsSync(), isFalse, reason: 'nobody has it any more');
    expect(third.existsSync(), isTrue, reason: 'the film beside it stays');
    line['shared_folder'] = shared == null ? 'own' : 'external';
  }

  /// The files in the library's folder.
  Set<String> _files() => {
    for (final file in _folder!.listSync(recursive: true))
      if (file is File) file.path,
  };

  // -- 3. Undo ---------------------------------------------------------------

  Future<void> _undoes() async {
    final store = container.read(bookmarkStoreProvider);
    final before = [for (final mark in await store.all()) mark.url];
    container.read(appNavigatorProvider).openLibrary(LibraryTab.bookmarks);
    const card = 'library-bookmarks.0';
    await _until(
      () => findStop(card).evaluate().isNotEmpty,
      'the first bookmark',
    );
    if (_isTv) {
      await _focus(card);
      await press(tester, 'M');
    } else {
      await holdTouch(tester, findStop(card));
    }
    await _tapText(_l10n.removeFromBookmarks);
    var now = before;
    Future<void> look() async =>
        now = [for (final mark in await store.all()) mark.url];
    await _until(
      () => now.length == before.length - 1,
      'the bookmark to go',
      between: look,
    );
    if (_isTv) return;
    // A toast's button is no stop: only a finger or a pointer finds it.
    final undo = find.text(_l10n.libraryUndo);
    await _until(() => undo.evaluate().isNotEmpty, 'the toast with its Undo');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(undo, warnIfMissed: false);
    await _until(
      () => now.length == before.length,
      'Undo to bring it back',
      between: look,
    );
    expect(now, before, reason: 'in its old place');
  }

  // -- 4. Clear all ----------------------------------------------------------

  Future<void> _clears() async {
    container.read(appNavigatorProvider).openLibrary(LibraryTab.history);
    await _until(
      () => findStop('library-history.0').evaluate().isNotEmpty,
      'the first title of History',
    );
    await _tapText(_l10n.clearAll);
    await _until(
      () => findStop('confirm.ok').evaluate().isNotEmpty,
      'the question',
    );
    await _activate('confirm.ok', "the question's Clear");
    await _until(
      () => find.text(_l10n.libraryNoHistory).evaluate().isNotEmpty,
      'the page to say that nothing is there',
    );
    final history = container.read(historyStoreProvider);
    expect(await history.watchAll(limit: 1).first, isEmpty);
  }

  // -- Steps -----------------------------------------------------------------

  DownloadsList get _list => container.read(downloadsListProvider).requireValue;

  ShowEntry _show(String title) => _list.entries
      .whereType<ShowEntry>()
      .firstWhere((show) => show.title == title);

  Future<void> _until(
    bool Function() done,
    String what, {
    Duration within = _patience,
    Future<void> Function()? between,
  }) =>
      pumpUntil(tester, done, reason: what, timeout: within, between: between);

  /// Waits for [done], but no longer than [most], and doesn't mind.
  Future<void> _wait(Duration most, bool Function() done) async {
    final watch = Stopwatch()..start();
    while (!done() && watch.elapsed < most) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Presses the stop [stopId], as OK does on a TV and a finger elsewhere.
  Future<void> _activate(String stopId, String what) async {
    await _bringIntoView(stopId, what);
    if (_isTv) {
      await _focus(stopId);
      await press(tester, 'O');
    } else {
      await tester.tap(findStop(stopId));
      await tester.pump();
    }
  }

  /// Taps what says [text], or on a TV gives it focus and presses OK.
  Future<void> _tapText(String text) async {
    String? stop;
    await _until(() => (stop = _stopThatSays(text)) != null, '"$text"');
    if (_isTv) {
      await _focus(stop!);
      await press(tester, 'O');
    } else {
      await tester.tap(findStop(stop!));
      await tester.pump();
    }
  }

  /// The stop that says [text] and can be pressed. The text itself can't: the
  /// kit's buttons and menu rows lie over theirs.
  String? _stopThatSays(String text) {
    final texts = find.text(text);
    for (var i = 0; i < texts.evaluate().length; i++) {
      final stops = find.ancestor(
        of: texts.at(i),
        matching: find.byType(FocusStop),
      );
      if (stops.evaluate().isEmpty) continue;
      if (stops.first.hitTestable().evaluate().isNotEmpty) {
        return tester.widget<FocusStop>(stops.first).id;
      }
    }
    return null;
  }

  /// Walks with the arrow keys until the stop [stopId] has focus.
  Future<void> _focus(String stopId) async {
    for (var i = 0; i < 40 && focusedStopId() != stopId; i++) {
      final at = tester.getCenter(findStop(focusedStopId()!));
      final to = tester.getCenter(findStop(stopId));
      final way = to - at;
      final across = way.dx.abs() > way.dy.abs();
      await press(
        tester,
        across ? (way.dx > 0 ? 'R' : 'L') : (way.dy > 0 ? 'D' : 'U'),
      );
      await _wait(
        const Duration(milliseconds: 400),
        () => focusedStopId() == stopId,
      );
    }
    expect(focusedStopId(), stopId, reason: 'the arrow keys lead there');
  }

  /// Scrolls until the stop [stopId] can be pressed.
  Future<void> _bringIntoView(String stopId, String what) async {
    final stop = findStop(stopId);
    if (stop.hitTestable().evaluate().isNotEmpty) return;
    await _until(
      () => stop.hitTestable().evaluate().isNotEmpty,
      what,
      between: () async {
        if (_isTv) {
          await press(tester, 'D');
        } else {
          await tester.drag(find.byType(LibraryScreen), const Offset(0, -200));
        }
      },
    );
  }
}

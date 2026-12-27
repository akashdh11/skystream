/// What Library's Downloads do beyond showing their rows (plan 5A, 5A-R10 to
/// 5A-R13; plan 5B, 5B-R17 and 5B-R18): what a row's button does, its menu, its
/// progress, picking, and the questions before anything is removed, with where
/// focus goes after each.
library;

import 'dart:async' show Completer, Timer, unawaited;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, NfLive, NfToast, NfToastKind, NfToasts, afterFrameFocus;
import 'package:sky_core/sky_core.dart'
    show LibraryTab, SettingsPage, TitleTarget;
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/card_actions.dart' show showCardActions;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/downloads/delete_question.dart';
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/download_progress_dialog.dart';
import 'package:skystream/common/downloads/left_overs.dart'
    show removalsLeftOverProvider;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadPhase, DownloadProblem, DownloadState;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/playback/other_player.dart'
    show OtherPlayerNote;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, stopBelow, stopIdOf;
import 'package:skystream/common/widgets/route_note.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/downloads_live.dart';
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/application/saved_play.dart';
import 'package:skystream/features/library/presentation/download_menu.dart';
import 'package:skystream/features/library/presentation/download_words.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart';
import 'package:skystream/features/library/presentation/library_frame.dart'
    show libraryTabStop;
import 'package:skystream/features/library/presentation/title_lookup.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The focus group round the rows.
const String downloadsGroup = 'library-downloads';

/// The focus stop of the row or the card [key] (`DownloadsEntry.key`). Its
/// actions are `<stop>.<action>`.
String downloadStopOf(String key) => '$downloadsGroup.$key';

/// Which rows are on the screen, as the list knows them.
abstract interface class DownloadsInView {
  /// The keys of the lines that are in view, from the top.
  List<String> get inView;
}

// It lies in the Library that it is of (`LibraryScreen` says more), and the rule
// would have everybody who asks it for something name what it reads.
// ignore: riverpod_lint/provider_dependencies
/// Lies round Library's page, and does for the rows and the bar of Downloads
/// ([of]) what outlasts them: a row can go while its menu is open, and its files
/// are deleted when it has gone.
///
/// Back and Esc end the picking before they do anything else, and Ctrl or ⌘ + A
/// ticks all while it lasts.
class DownloadsHost extends ConsumerStatefulWidget {
  const DownloadsHost({super.key, required this.child});

  /// The name of a row's first button, whatever it does now: its stop is the
  /// row's, a point and this.
  static const String goAction = 'go';

  /// The page.
  final Widget child;

  /// The host round [context].
  static DownloadsHostState of(BuildContext context) =>
      context.findAncestorStateOfType<DownloadsHostState>()!;

  @override
  ConsumerState<DownloadsHost> createState() => DownloadsHostState();
}

/// Does what [DownloadsHost] says.
class DownloadsHostState extends ConsumerState<DownloadsHost> {
  Object? _routeKey;
  ModalRoute<Object?>? _route;

  /// The list, while it is on the page.
  DownloadsInView? rows;

  /// Has focus for a frame at most, until the row it goes to is in its place. No
  /// key and no reader finds it.
  final FocusNode _between = FocusNode(
    debugLabel: 'library.downloads.between',
    skipTraversal: true,
  );

  static final Set<LogicalKeyboardKey> _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  /// The press that asked for a menu or a page last.
  Object? _press;

  /// The buttons that have just turned round, by a press or by themselves, as a
  /// Pause does when the film is there, each with what runs for that moment. A
  /// quick press was not meant for what the button says now.
  final Map<String, Timer> _settling = {};

  void _settle(String button) {
    _settling.remove(button)?.cancel();
    _settling[button] = Timer(
      deleteQuestionSettles,
      () => _settling.remove(button),
    );
  }

  bool _isSettling(String button) => _settling.containsKey(button);

  /// The rows say something else now.
  void _rowsChanged(
    Map<String, DownloadRow>? before,
    Map<String, DownloadRow> now,
  ) {
    if (before == null) return;
    for (final MapEntry(key: id, value: row) in now.entries) {
      final old = before[id];
      if (old == null || identical(old, row)) continue;
      if (_buttonOf(old) != _buttonOf(row)) _settle(id);
    }
  }

  static RowAction _buttonOf(DownloadRow row) => switch (row.phase) {
    DownloadPhase.done => RowAction.play,
    DownloadPhase.paused => RowAction.resume,
    DownloadPhase.failed => RowAction.retry,
    _ => RowAction.pause,
  };

  /// The press that asked last for something to be deleted.
  Object? _deletePress;

  ProviderSubscription<AsyncValue<int>>? _leftOvers;

  DownloadsList? get _list => ref.read(downloadsListProvider).value;

  /// Whether the person sees Downloads, with nothing over them.
  bool get _isShown =>
      mounted &&
      ref.read(libraryShownTabProvider) == LibraryTab.downloads &&
      FocusEngine.of(context).isShown(_route);

  /// [_isShown], once the next frame is drawn: until then the menu or the
  /// question that has just closed still counts as lying over the page, and what
  /// comes next would be left out, unsaid.
  Future<bool> _isShownNow() async {
    await WidgetsBinding.instance.endOfFrame;
    return _isShown;
  }

  /// [_isShownNow], once whatever lies over the page has closed, as a menu.
  /// False as soon as the person has left Downloads.
  Future<bool> _isShownAgain() async {
    if (await _isShownNow()) return true;
    final answer = Completer<bool>();
    // It asks for no frame: what closes or comes draws one.
    void look(Duration _) {
      if (_isShown) {
        answer.complete(true);
      } else if (!_isBelow) {
        answer.complete(false);
      } else {
        WidgetsBinding.instance.addPostFrameCallback(look);
      }
    }

    look(Duration.zero);
    return answer.future;
  }

  /// Whether the person is on Downloads, if maybe below a menu or a question: a
  /// page that covers them, or the player, stops what moves on them.
  bool get _isBelow =>
      mounted &&
      ref.read(libraryShownTabProvider) == LibraryTab.downloads &&
      TickerMode.getValuesNotifier(context).value.enabled;

  static String? get _focusedStop =>
      stopIdOf(FocusManager.instance.primaryFocus);

  /// The key of the row that has focus where a person sees it.
  String? get _focusedRow => focusShows ? _rowWithFocus : null;

  /// The key of the row that has focus, itself or one of its actions, also while
  /// focus is hidden: after a finger or a mouse.
  String? get _rowWithFocus {
    final stop = _focusedStop;
    final list = _list;
    if (stop == null || list == null) return null;
    for (final entry in list.entries) {
      final own = downloadStopOf(entry.key);
      if (stop == own || stop.startsWith('$own.')) return entry.key;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    ref.listenManual(downloadRowsByIdProvider, _rowsChanged);
    ref.listenManual(libraryDownloadsProvider.select((rows) => rows.hasValue), (
      _,
      isThere,
    ) {
      if (isThere) _finishLeftOvers();
    }, fireImmediately: true);
  }

  /// Finishes what a kill has cut off, behind the list, however long that takes
  /// on a drive that hangs, and tells of those that had to stay: their rows are
  /// back.
  ///
  /// Start-up may have done it already, before anybody looked: then this tells of
  /// it now, and once.
  void _finishLeftOvers() =>
      _leftOvers ??= ref.listenManual(removalsLeftOverProvider, (_, stayed) {
        if ((stayed.value ?? 0) == 0) return;
        // The page may be building right now, and the answer is changed below.
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => _tellOfLeftOvers())
          ..ensureVisualUpdate();
      }, fireImmediately: true);

  void _tellOfLeftOvers() {
    if (!mounted) return;
    final count = ref.read(removalsLeftOverProvider).value ?? 0;
    if (count == 0) return;
    ref.read(removalsLeftOverProvider.notifier).told();
    NfToasts.of(context).show(
      NfToast(
        AppLocalizations.of(context)!.libraryStayRefused(count),
        kind: NfToastKind.error,
      ),
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    for (final timer in _settling.values) {
      timer.cancel();
    }
    _between.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyA) {
      return false;
    }
    final keys = HardwareKeyboard.instance;
    final isApple = switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => true,
      _ => false,
    };
    if (!(isApple ? keys.isMetaPressed : keys.isControlPressed) ||
        ref.read(downloadsSelectionProvider) == null ||
        !_isShown) {
      return false;
    }
    ref.read(downloadsSelectionProvider.notifier).tickAll();
    return true;
  }

  // Picking.

  /// Begins the picking from the toolbar, with nothing ticked.
  void select() => ref.read(downloadsSelectionProvider.notifier).begin();

  /// The picking has begun or ended, whoever did it, and the bar is about to
  /// change its buttons: focus in the bar goes to the one that stands for it.
  void _pickingChanged({required bool isPicking}) {
    final stop = _focusedStop;
    if (stop == null || !focusShows) return;
    if (!stop.startsWith('${DownloadsBar.id}.')) return;
    _focusAfterFrame(
      isPicking ? DownloadsBar.allStop : DownloadsBar.selectStop,
    );
  }

  /// Puts focus on [stop] once the next frame is drawn and the kit's recovery
  /// has had its turn, unless a page has come over this one. Where focus is
  /// hidden, the next key goes on from [stop], and the list stays where it is.
  void _focusAfterFrame(String stop) => afterFrameFocus(() {
    if (!_isShown) return;
    if (focusShows) {
      FocusEngine.of(context).focusStop(_routeKey!, stop);
    } else {
      stopBelow(FocusManager.instance.rootScope, stop)?.requestFocus();
    }
  }, requestFrame: true);

  // What goes on, and what doesn't.

  /// Does what the first button of the download [taskId] says, [action]. The row
  /// changes at once, and whoever downloads follows.
  void go(String taskId, RowAction action) {
    if (_isSettling(taskId)) return;
    switch (action) {
      case RowAction.play:
        unawaited(play(taskId));
        return;
      case RowAction.again:
        unawaited(downloadAgain(taskId));
        return;
      case RowAction.pause || RowAction.resume || RowAction.retry:
    }
    _settle(taskId);
    if (action == RowAction.pause) {
      unawaited(ref.read(downloadManagerProvider).pauseTask(taskId));
    } else {
      unawaited(_goOn(taskId, isRetry: action == RowAction.retry));
    }
  }

  /// Has the download [taskId] go on, and says so when nothing comes of it.
  Future<void> _goOn(String taskId, {required bool isRetry}) async {
    final downloads = ref.read(downloadManagerProvider);
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isDone = isRetry
        ? await downloads.retryTask(taskId)
        : await downloads.resumeTask(taskId);
    if (!isDone) _sayNotStarted(toasts, l10n, 1);
  }

  static void _sayNotStarted(
    NfToasts toasts,
    AppLocalizations l10n,
    int count,
  ) => toasts.show(
    NfToast(l10n.libraryStartFailed(count), kind: NfToastKind.error),
  );

  /// Pauses all, or goes on with all, as the bar's button says.
  void goAll() {
    if (_isSettling(DownloadsBar.queueStop)) return;
    final downloads = ref.read(downloadManagerProvider);
    switch (_list?.queueAction) {
      case QueueAction.pause:
        unawaited(downloads.pauseAll());
      case QueueAction.resume:
        unawaited(_goOnWithAll());
      case null:
    }
  }

  Future<void> _goOnWithAll() async {
    final toasts = NfToasts.of(context);
    final l10n = AppLocalizations.of(context)!;
    final failed = await ref.read(downloadManagerProvider).resumeAll();
    if (failed > 0) _sayNotStarted(toasts, l10n, failed);
  }

  /// The bar's button means something else now, or has gone with the last one
  /// that wasn't finished. Then focus goes to its neighbour.
  void _queueChanged(QueueAction? now) {
    _settle(DownloadsBar.queueStop);
    if (now == null && focusShows && _focusedStop == DownloadsBar.queueStop) {
      _focusAfterFrame(DownloadsBar.selectStop);
    }
  }

  /// Shows how the download [taskId] is doing, which isn't finished, and does
  /// what the person wants of it.
  Future<void> showProgress(String taskId) async {
    final row = ref.read(downloadRowsByIdProvider)[taskId];
    if (row == null) return;
    final l10n = AppLocalizations.of(context)!;
    final downloads = ref.read(downloadManagerProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final needsSignIn = row.problem == DownloadProblem.debridSignIn;
    var isDropped = false;
    final isOther = await showDownloadProgress(
      context,
      orders: (
        pause: () => unawaited(downloads.pauseTask(taskId)),
        resume: () => unawaited(_goOn(taskId, isRetry: false)),
        retry: () => unawaited(_goOn(taskId, isRetry: true)),
        // Once the dialog has closed, so that focus goes from the row.
        drop: () => isDropped = true,
      ),
      name: inOwnDirection(context, l10n.downloadFullName(row)),
      state: downloadStandingProvider(taskId),
      // Any other finds its next link itself, by Retry.
      otherWay: needsSignIn
          ? l10n.titleDownloadOpenSettings
          : row.problem == DownloadProblem.unsupported &&
                ref.read(downloadOpensProvider(taskId))
          ? l10n.libraryDownloadAgain
          : null,
    );
    if (!mounted) return;
    if (isDropped) {
      // It may have come to its end in that very moment: then it stays.
      if (_isUnfinished(container, taskId)) {
        await _remove(
          RemovalQuestion.stop(taskId),
          button: DownloadsEntry.keyOfTask(taskId),
        );
      }
    } else if (isOther && needsSignIn) {
      // It goes on by itself as soon as the person is signed in there.
      ref.read(appNavigatorProvider).openSettings(SettingsPage.accountsDebrid);
    } else if (isOther) {
      await downloadAgain(taskId);
    }
  }

  /// Whether the download [taskId] is still listed and not finished.
  static bool _isUnfinished(ProviderContainer container, String taskId) =>
      switch (container.read(downloadStandingProvider(taskId))) {
        null || DownloadState(phase: DownloadPhase.done) => false,
        _ => true,
      };

  /// Opens the title of the download [taskId] at it, where its page offers
  /// another link. The new film takes this row.
  Future<void> downloadAgain(String taskId) async {
    final press = _press = Object();
    final row = ref.read(downloadRowsByIdProvider)[taskId];
    if (row == null) return;
    final saved = SavedTitle.ofDownload(row);
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final (:target, :view) = await lookUpTitle(ref, saved);
    // A menu or the progress may have closed just now.
    if (!await _isShownNow() || !identical(press, _press)) return;
    if (target == null) {
      toasts.show(
        NfToast(
          waitsForProviders(saved, view)
              ? l10n.libraryStillLoading
              : l10n.libraryCantOpen,
          kind: NfToastKind.error,
        ),
      );
      return;
    }
    _openTitle(row, target, atEpisode: true);
  }

  // Play.

  /// Plays the download [taskId], or says why there is nothing to play.
  Future<void> play(String taskId) async {
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final row = downloadStopOf(DownloadsEntry.keyOfTask(taskId));
    final FileLook? look;
    try {
      look = await ref
          .read(savedPlayProvider.notifier)
          .play(
            taskId,
            sourceName: l10n.downloaded,
            told: (note, player) {
              final words = switch (note) {
                OtherPlayerNote.notInstalled => l10n.titlePlayerNotInstalled(
                  player.name,
                ),
                OtherPlayerNote.failed => l10n.titlePlayerFailed(player.name),
                // A file has no headers, and is no torrent.
                OtherPlayerNote.mayNotPlay ||
                OtherPlayerNote.torrentStays ||
                OtherPlayerNote.torrentRefused ||
                OtherPlayerNote.torrentUnclear => null,
              };
              if (words == null || !mounted) return;
              toasts.show(NfToast(words, duration: const Duration(seconds: 5)));
            },
          );
    } on Object catch (error, stackTrace) {
      talker.handle(error, stackTrace, 'Downloads: Play');
      toasts.show(
        NfToast(l10n.libraryDownloadsFailed, kind: NfToastKind.error),
      );
      return;
    }
    final sentence = switch (look) {
      FileGone() => l10n.libraryFileGone,
      FileOutOfReach() => l10n.libraryFileOutOfReach,
      FileThere() || null => null,
    };
    if (sentence == null) return;
    toasts.show(NfToast(sentence, kind: NfToastKind.error));
    // Its Play may go now, and what stands beside it is Delete.
    if (focusShows &&
        _focusedStop == '$row.${DownloadsHost.goAction}' &&
        look is FileOutOfReach) {
      _focusAfterFrame(row);
    }
  }

  // The menu.

  /// Opens the menu of the row [key], at [at] when a pointer asked for it, else
  /// under the row.
  Future<void> openMenu(String key, {Offset? at}) async {
    final press = _press = Object();
    if (_entryOf(key) == null) return;
    final isPicking = ref.read(downloadsSelectionProvider) != null;
    final row = isPicking ? null : _newestOf(key);
    final target = row == null
        ? null
        : (await lookUpTitle(ref, SavedTitle.ofDownload(row))).target;
    if (!mounted || !identical(press, _press) || !_isShown) return;
    final entry = _entryOf(key);
    if (entry == null) return;
    // A menu that is told no place opens under what has focus. That is the ⋯
    // after a press of it, by a finger or a mouse too, which hide the focus.
    if (at == null && _rowWithFocus != key) {
      FocusEngine.of(context).focusStop(_routeKey!, downloadStopOf(key));
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    final l10n = AppLocalizations.of(context)!;
    final ticked = ref.read(downloadsSelectionProvider)?.ids;
    final downloads = _tasksOf(entry);
    final go = switch (entry) {
      DownloadEntry() => entry.action(opens: target != null),
      _ => null,
    };
    final picked = await showCardActions<DownloadAction>(
      context,
      actions: downloadActionsOf(
        l10n,
        isOpen: entry is ShowEntry ? entry.isOpen : null,
        go: go,
        canOpen: target != null,
        isOnItsWay: entry is DownloadEntry && entry.stand.isOnItsWay,
        ticked: ticked?.length,
        areAll: ticked != null && ticked.length == _list?.tasks.length,
      ),
      title: switch (entry) {
        ShowEntry(:final title) || DownloadEntry(:final title) => title,
        DownloadsHead() => '',
      },
      subtitle: switch (entry) {
        DownloadEntry(:final episode?) => l10n.downloadEpisode((
          season: episode.season,
          number: episode.number,
          name: switch (episode.name) {
            final name? => inOwnDirection(context, name),
            null => null,
          },
          voice: episode.voice,
        )),
        _ => null,
      },
      at: at,
    );
    if (picked == null || !mounted) return;
    final selection = ref.read(downloadsSelectionProvider.notifier);
    // The row may have changed or gone while its menu was open.
    List<String> now() => switch (_entryOf(key)) {
      final entry? => _tasksOf(entry),
      null => downloads,
    };
    switch (picked) {
      case DownloadAction.go:
        // What it said is what is done, also when the download has gone on
        // meanwhile: an order that comes too late does nothing.
        if (go != null) this.go(downloads.single, go);
      case DownloadAction.episodes:
        if (entry is ShowEntry) toggleShow(entry.show);
      case DownloadAction.details:
        if (row != null && target != null) _openTitle(row, target);
      case DownloadAction.select:
        selection.begin(now());
        // Its ⋯ goes, which has focus after a press, by a mouse too.
        _focusAfterFrame(downloadStopOf(key));
      case DownloadAction.delete:
        await delete(now(), button: key);
      case DownloadAction.all:
        selection.toggleAll();
      case DownloadAction.deleteTicked:
        deleteTicked();
      case DownloadAction.done:
        selection.end();
    }
  }

  /// Opens the card of [show], or closes it.
  void toggleShow(String show) =>
      ref.read(openShowsProvider.notifier).toggle(show);

  DownloadsEntry? _entryOf(String key) => switch (_list?[key]) {
    null || DownloadsHead() => null,
    final entry => entry,
  };

  /// The downloads that the row [entry] is about: of a show, all of them.
  List<String> _tasksOf(DownloadsEntry entry) => switch (entry) {
    DownloadEntry(:final taskId) => [taskId],
    ShowEntry(:final show) => _list?.episodesOf(show) ?? const [],
    DownloadsHead() => const [],
  };

  /// The download of the row [key] that says what opens its title: of a show,
  /// the one added last, as its card is called by.
  DownloadRow? _newestOf(String key) {
    final entry = _entryOf(key);
    if (entry == null) return null;
    final byId = ref.read(downloadRowsByIdProvider);
    DownloadRow? newest;
    for (final task in _tasksOf(entry)) {
      final row = byId[task];
      if (row == null) continue;
      if (newest == null || row.createdAtMs >= newest.createdAtMs) newest = row;
    }
    return newest;
  }

  void _openTitle(
    DownloadRow row,
    TitleTarget target, {
    bool atEpisode = false,
  }) {
    final poster = row.posterUrl.trim();
    ref
        .read(titleSeedsProvider)
        .put(
          TitleSeed(
            BrowseItem(
              title: row.title,
              target: target,
              posterUrl: poster.isEmpty ? null : poster,
              type: row.contentType,
            ),
            episode: switch (row.episode) {
              final entry?
                  when atEpisode && entry.episode > 0 && !entry.numberIsPlace =>
                (season: entry.season, episode: entry.episode),
              _ => null,
            },
          ),
        );
    unawaited(ref.read(appNavigatorProvider).openTitle(target));
  }

  // Removing.

  /// Asks to delete what is ticked. The rows, × and Back work on while the files
  /// are looked at: what is ticked afterwards counts, and once the picking has
  /// ended nothing is asked.
  void deleteTicked() {
    if (_ticked == null) return;
    var isOver = false;
    final picking = ref.listenManual(
      downloadsSelectionProvider,
      (_, now) => isOver = isOver || now == null,
    );
    unawaited(
      _delete(
        () => isOver ? const {} : _ticked ?? const {},
        button: RemovalLook.bar,
      ).whenComplete(picking.close),
    );
  }

  Set<String>? get _ticked => ref.read(downloadsSelectionProvider)?.ids;

  /// Looks at the files of [taskIds], asks, and removes what the question was
  /// about once the person has said yes. Meanwhile [button] is busy: the key of
  /// the row it is on, or [RemovalLook.bar]. The last press counts: another one
  /// that still waits for its files gives up.
  Future<void> delete(Iterable<String> taskIds, {required String button}) {
    final ids = taskIds.toSet();
    return _delete(() => ids, button: button);
  }

  /// [delete] for the downloads that [wanted] names. It is asked again after each
  /// look at the files, which can take seconds, until the look was at just those.
  Future<void> _delete(
    Set<String> Function() wanted, {
    required String button,
  }) async {
    final looking = ref.read(removalLookProvider.notifier);
    if (ref.read(removalLookProvider) == button) return;
    var ids = wanted();
    if (ids.isEmpty) return;
    final press = _deletePress = Object();
    bool counts() => mounted && identical(press, _deletePress);
    final remover = ref.read(downloadsRemoverProvider);
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    RemovalQuestion? question;
    looking.begin(button);
    try {
      for (var looked = const <String>{}; !setEquals(looked, ids);) {
        looked = ids;
        question = await remover.look(looked);
        if (!await _isShownNow()) {
          // Nobody is asked anything on another page. A menu that was opened
          // meanwhile comes first, and the files are looked at again after it.
          if (!await _isShownAgain()) return;
          looked = const {};
        }
        if (!counts()) return;
        ids = wanted();
        if (ids.isEmpty) return;
      }
    } on Object catch (error, stackTrace) {
      if (!counts()) return;
      talker.handle(error, stackTrace, 'Downloads: the look before a question');
      toasts.show(NfToast(l10n.libraryRemoveFailed, kind: NfToastKind.error));
      return;
    } finally {
      if (identical(press, _deletePress)) looking.end();
    }
    if (question == null || !mounted) return;
    final going = question.taskIds;
    // The bar's button says Delete, whatever is ticked.
    if (going.length == 1 && button != RemovalLook.bar) {
      final state = ref.read(downloadStandingProvider(going.single));
      if (state != null && _isOnItsWay(state.phase)) {
        final stop = RemovalQuestion.stop(going.single);
        final container = ProviderScope.containerOf(context, listen: false);
        await (hasSomethingArrived(state)
            ? _ask(
                stop,
                cancelWordsOf(l10n, bytes: state.receivedBytes),
                button: button,
                // It may be finished by the time of the answer. Then it stays:
                // nobody said yes to losing all of it.
                isStill: () => _isUnfinished(container, going.single),
              )
            : _remove(stop, button: button));
        return;
      }
    }
    final words = l10n.removalWords(
      question,
      name: going.length == 1 ? _namesOf(going, l10n)[going.single] ?? '' : '',
      areEpisodes: _areEpisodes(going),
    );
    await _ask(question, words, button: button);
  }

  static bool _isOnItsWay(DownloadPhase phase) => switch (phase) {
    DownloadPhase.failed || DownloadPhase.done => false,
    _ => true,
  };

  /// Asks [question] and does what it says. The words are taken before: what is
  /// asked is what is done, unless [isStill] says that it is no longer so.
  Future<void> _ask(
    RemovalQuestion question,
    RemovalWords words, {
    String? button,
    bool Function()? isStill,
  }) => _remove(
    question,
    button: button,
    isMeant: () async =>
        await askBeforeRemoval(context, words) && (isStill?.call() ?? true),
  );

  /// Removes what [question] is about, once [isMeant] has said that the person
  /// wants it.
  Future<void> _remove(
    RemovalQuestion question, {
    String? button,
    Future<bool> Function()? isMeant,
  }) async {
    final remover = ref.read(downloadsRemoverProvider);
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final names = _namesOf(question.taskIds, l10n);
    final before = _list ?? DownloadsList.empty;
    final from = _rowToGoBy(question.taskIds, before, button);
    if (isMeant != null && !await isMeant()) return;
    // From here on nothing waits for the page: the person may leave it.
    final listed = mounted ? _list ?? before : before;
    final removal = remover.remove(question);
    if (mounted) {
      // In the moment of the answer, before focus can go back to a row that is
      // leaving.
      if (button == RemovalLook.bar) {
        ref.read(downloadsSelectionProvider.notifier).end();
      }
      _moveOn(from, listed);
    }
    if (question.staying > 0) {
      toasts.show(NfToast(l10n.libraryStayOutOfReach(question.staying)));
    }
    final result = await removal;
    if (result == null) {
      toasts.show(NfToast(l10n.libraryRemoveFailed, kind: NfToastKind.error));
      return;
    }
    final refused = result.refused;
    if (question.form != RemovalForm.delete) {
      if (refused.isNotEmpty) toasts.show(NfToast(l10n.libraryRemoveLater));
      return;
    }
    if (result.gone.isNotEmpty && mounted) {
      NfLive.say(context, l10n.libraryDeleted);
    }
    if (refused.isEmpty) return;
    if (!await _isShownNow() || !mounted) {
      toasts.show(
        NfToast(
          l10n.libraryStayRefused(refused.length),
          kind: NfToastKind.error,
        ),
      );
      return;
    }
    // The rows were gone until now, so the store's list may not have them yet.
    final name = refused.length == 1 ? names[refused.single] ?? '' : '';
    await _ask(
      RemovalQuestion.removeOnly(refused),
      refusedWordsOf(l10n, count: refused.length, name: name),
    );
  }

  /// What each of [taskIds] is called, by task id.
  Map<String, String> _namesOf(Set<String> taskIds, AppLocalizations l10n) => {
    for (final row
        in ref.read(libraryDownloadsProvider).value ?? const <DownloadRow>[])
      if (taskIds.contains(row.taskId)) row.taskId: l10n.downloadName(row),
  };

  /// Whether [taskIds] are all of one show.
  bool _areEpisodes(Set<String> taskIds) {
    final list = _list;
    if (list == null) return false;
    return list.entries.whereType<ShowEntry>().any(
      (show) => list.episodesOf(show.show).toSet().containsAll(taskIds),
    );
  }

  // Focus after a removal.

  /// The row that says where focus goes once [going] have left the list
  /// [before]: the one with focus, or that [button] is on; else, as after
  /// Delete in the bar, the first of them that is in view, or else the first
  /// row in view.
  String? _rowToGoBy(Set<String> going, DownloadsList before, String? button) {
    if (_focusedRow case final row?) return row;
    if (button != null && before[button] != null) return button;
    final seen = [
      for (final key in rows?.inView ?? const <String>[])
        if (before[key] case final entry? when entry is! DownloadsHead) entry,
    ];
    final leaving = seen.where((entry) => _tasksOf(entry).any(going.contains));
    return (leaving.firstOrNull ?? seen.firstOrNull)?.key ?? before.first;
  }

  /// Puts focus on the row that stands for [from] of the list [before], now that
  /// the person's rows have left it, or on the tab when none is left.
  ///
  /// The row gets it after the frame that puts it in its new place: before that,
  /// focus would scroll to where the row was while the others were still there.
  /// Until then it rests [_between] the two. Without that, Flutter would give it
  /// back to the row it was on, which is leaving.
  void _moveOn(String? from, DownloadsList before) {
    if (from == null || !focusShows) return;
    final heir = _list?.heirOf(from, before: before);
    final engine = FocusEngine.of(context);
    final tab = libraryTabStop(LibraryTab.downloads);
    if (heir != null || !engine.focusStop(_routeKey!, tab)) {
      _between.requestFocus();
    }
    final keys = engine.keyDowns;
    afterFrameFocus(() {
      if (_isShown) _land(heir, keys);
    }, requestFrame: true);
  }

  /// Focus has to be somewhere by now: on the row [heir], or on what stands for
  /// it when the list has changed again. A key that went down since, [keys] ago,
  /// has moved it already.
  void _land(String? heir, int keys) {
    final engine = FocusEngine.of(context);
    final isLost = _focusedStop == null;
    if (!isLost && engine.keyDowns != keys) return;
    final stop = heir != null && _list?[heir] != null
        ? downloadStopOf(heir)
        : null;
    if (stop != null &&
        (_focusedStop == stop || engine.focusStop(_routeKey!, stop))) {
      return;
    }
    if (!isLost) return;
    if ((_list?.isEmpty ?? true) || !engine.requestEntry(downloadsGroup)) {
      engine.focusStop(_routeKey!, libraryTabStop(LibraryTab.downloads));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(downloadsSelectionProvider.select((ticked) => ticked != null), (
        _,
        isPicking,
      ) {
        _pickingChanged(isPicking: isPicking);
      })
      ..listen(
        downloadsListProvider.select((list) => list.value?.queueAction),
        (_, now) => _queueChanged(now),
      )
      ..listen(libraryShownTabProvider, (_, tab) {
        if (tab != LibraryTab.downloads) {
          ref.read(downloadsSelectionProvider.notifier).end();
        }
      });
    final isPicking = ref.watch(
      downloadsSelectionProvider.select((ticked) => ticked != null),
    );
    return RouteNote(
      onRoute: (route, routeKey) {
        _route = route;
        _routeKey = routeKey;
      },
      child: PopScope(
        canPop: !isPicking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) ref.read(downloadsSelectionProvider.notifier).end();
        },
        child: Focus(
          focusNode: _between,
          includeSemantics: false,
          // An arrow would start from the middle of the page, and end on any
          // row. The next frame has a row for it to start from.
          onKeyEvent: (node, event) =>
              node.hasPrimaryFocus && _arrows.contains(event.logicalKey)
              ? KeyEventResult.handled
              : KeyEventResult.ignored,
          child: widget.child,
        ),
      ),
    );
  }
}

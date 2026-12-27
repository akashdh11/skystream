/// The downloads: what the title pages, the player and Library ask for them, and
/// the only one that writes the row of one that isn't finished (plan 5B, R1).
library;

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show ValueNotifier, mapEquals;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult, SubtitleFile, TitleTarget;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadKey,
        DownloadLink,
        DownloadRecord,
        DownloadRecordStore,
        DownloadRemoval,
        DownloadRow,
        DownloadSideFile,
        DownloadTitle,
        PrefKeys,
        downloadRowFor;
import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/background/background_updates_provider.dart';
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/downloads/download_check.dart';
import 'package:skystream/common/downloads/download_ending.dart';
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_matching.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/download_reasons.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/free_space.dart';
import 'package:skystream/common/downloads/left_films.dart';
import 'package:skystream/common/downloads/link_finder.dart';
import 'package:skystream/common/downloads/link_searches.dart';
import 'package:skystream/common/downloads/link_problem.dart'
    show isMadeWhenAsked, isMagnet, isTorrentLink, webAddressOf;
import 'package:skystream/common/downloads/made_up_list.dart';
import 'package:skystream/common/downloads/notice_permission.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/side_files.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show linkCheckProvider, siteAskerProvider;
import 'package:skystream/common/downloads/stream_choice.dart';
import 'package:skystream/common/downloads/stream_subtitles.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/downloads/title_watch.dart';
import 'package:skystream/common/downloads/way_for_film.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridWhy, debridSettingsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/playback/player_line.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/startup/background_updates.dart'
    show kNoBackgroundUpdates;

part 'download_manager.g.dart';

/// Runs the downloads.
///
/// **The row says what the person wants, the executor what is going on.** The
/// two are matched when the executor is attached and after each of its events
/// ([stepFor]). So the app can be killed between any two steps: a start and a
/// going on write the row first and tell the executor then, an ending is told by
/// the executor first and written then, and what is half done is found by the
/// next match.
///
/// **One download's steps run one after another** ([_Turns]), the person's
/// orders and the matches alike, each on the row as it is by then. Two downloads
/// never wait for each other. The one thing that takes long, a site's bot check,
/// runs outside of it, so that a pause doesn't wait for it.
///
/// **A download without a link that works** gets one from the [LinkFinder] (plan
/// 5D, R13 and R15), one search at a time and beside its turn, so that a pause
/// doesn't wait for it. The executor hears nothing of it until then.
///
/// **Nothing runs without a reason** ([attend], [watchTitle], [start]): whoever
/// has nothing to go on with never makes the executor.
class DownloadManager implements TitleDownloads {
  DownloadManager({
    required this._store,
    required this._maker,
    required this._files,
    required this._copies,
    required this._removal,
    required this._places,
    required this._folder,
    required this._newFolder,
    this._dropChosen,
    required this._space,
    required this._sites,
    required this._check,
    required this._choice,
    required LinkFinder finder,
    required this._sideFiles,
    required this._streamSubtitles,
    required this._subtitlesOf,
    required this.ticks,
    this._left,
    this._wordsFor,
    this._onStarted,
    PlayerLine? line,
    ValueNotifier<bool>? isAtWork,
    ValueNotifier<bool>? isRunning,
    this.goesOnByItself = true,
    this._now = DateTime.now,
    this.limit = const Duration(seconds: 70),
    this.solveLimit = const Duration(minutes: 2),
    this.matchesAgain = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ],
    this.engineAgain = const Duration(minutes: 1),
    List<Duration> searchPauses = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ],
  }) : _way = line == null ? null : WayForFilm(line),
       isAtWork = isAtWork ?? ValueNotifier(false),
       isRunning = isRunning ?? ValueNotifier(false) {
    ticks.onWanted = _sayWanted;
    searches = LinkSearches(
      finder: finder,
      isNear: _isPlaceNear,
      isInCompany: _isInCompany,
      onLook: _onLook,
      onAnswer: _onLink,
      onLater: _onNoAnswer,
      pauses: searchPauses,
      roomFor: _roomForLink,
      onChange: _sayAtWork,
      onLooking: _onLooking,
    );
    if (_left case final left?) {
      left.takeOver
        ..beforeTaken = _beforeTaken
        ..isAskedFor = _askedFor.contains
        ..onTaken = _onTaken;
      onAttach.add(() async => left.takeOver.look());
    }
    // From the notification, while no engine is there. Then nothing else says it
    // to the rows, and they would wait on.
    _endPauses = _alone?.onPauseAll(() async {
      if (_isClosed) throw StateError('This manager has ended.');
      if (!await _pauseAll(isHeard: true)) {
        throw StateError('Not all is paused.');
      }
    });
  }

  final DownloadRecordStore _store;

  /// Null where nothing is played.
  final WayForFilm? _way;

  /// Null while this system has nothing to download with.
  final ExecutorMaker? _maker;
  final SavedFiles _files;
  final SavedCopies _copies;
  final SavedRemoval _removal;
  final DownloadPlaces _places;
  final DownloadFolder _folder;

  /// Where a new download goes, or null when the system has no folder for it.
  final Future<NewFolder?> Function() _newFolder;

  /// Forgets the folder that the person chose, where the app can't reach it.
  final Future<void> Function()? _dropChosen;
  final FreeSpace _space;
  final DownloadSites _sites;
  final LinkCheck _check;
  final StreamChoice _choice;

  final Future<SideFiles> Function() _sideFiles;
  final StreamSubtitles _streamSubtitles;

  /// Those of a link's subtitles that are saved ([subtitlesToSave]).
  final List<WantedSubtitle> Function(List<SubtitleFile>? offered) _subtitlesOf;

  /// How far those that run have come.
  final DownloadTicks ticks;

  /// What v2 had begun, or null where its own downloader goes on with it.
  final LeftFilms? _left;

  /// What the executor is to call a download that it shows without the app. Null
  /// where it shows none, or asks for the words itself.
  final OrderWords Function(DownloadRecord record)? _wordsFor;

  /// Hears of each download that a person has started and that has begun.
  /// Nothing waits for it.
  final void Function()? _onStarted;

  /// Whether downloads go on when a page shows them. A performance run starts
  /// none: there only what the person asks for does.
  final bool goesOnByItself;

  final DateTime Function() _now;

  /// How long the executor may take for one order. It gives up a write that
  /// hangs after a minute, so this is never what ends one.
  final Duration limit;

  /// How long a site's bot check may take.
  final Duration solveLimit;

  /// How long after a row couldn't be read or written that is tried again: the
  /// first time, the second, and so on, and then always the last one.
  final List<Duration> matchesAgain;

  /// How long after no engine has come that is tried again.
  final Duration engineAgain;

  /// Steps that run before the rows and the executor are matched, each time
  /// Library or a title with a download shows. One that fails keeps nobody else
  /// back.
  final List<Future<void> Function()> onAttach = [];

  /// One download's steps, by task id.
  late final _Turns<String> _turns = _Turns(onIdle: _sayAtWork);

  /// Starts of one id wait for each other: two at once are one download.
  final _Turns<DownloadId> _starts = _Turns();

  /// Removals under way, by the id of what they remove.
  final Map<DownloadId, Future<void>> _leaving = {};

  /// What changes a row's link: a subtitle that has come, and the end.
  final _Turns<String> _links = _Turns();

  /// The task id behind an id, as the last page was told it: a list changes, and
  /// then the row of an entry has another one than the entry
  /// ([downloadRowFor]).
  final Map<DownloadId, String> _found = {};

  /// How the executor has each download, by its last word that isn't a tick.
  final Map<String, _Seen> _seen = {};

  /// Those whose row couldn't be read or written the last time: how often in a
  /// row, and when that is tried again.
  final Map<String, ({int times, Timer again})> _unmatched = {};

  /// Those the executor is being told to stop.
  final Set<String> _stopping = {};

  /// Those the executor has removed. What it still says of them is an echo.
  final Set<String> _removed = {};

  /// Those that a person asked to go on in this run.
  final Set<String> _askedFor = {};

  /// The cookies of the bot check that each was handed over with, in memory
  /// alone.
  final Map<String, Map<String, String>> _cookies = {};

  /// The addresses of links that a check has found to be streams. Whoever starts
  /// one of them hands on its size, which is only a guess.
  final Set<String> _streams = {};

  /// Playlists that an extension has written itself, by the download that is to
  /// have them ([_keepList]). Nobody can ask for one a second time.
  final Map<String, String> _lists = {};

  /// The same texts for their subtitles, until these were looked for.
  final Map<String, String> _listsOfTracks = {};

  /// Those handed over once more after a bot check. The next refusal counts.
  final Set<String> _checked = {};

  /// Those whose site's bot check is being solved.
  final Set<String> _solving = {};

  /// The site of each that was handed over.
  final Map<String, String> _siteOf = {};

  /// Which title each of [_seen] is of, as soon as its row was read.
  final Map<String, String> _titleOf = {};

  /// The subtitles that are being fetched, by task id.
  final Map<String, ({CancelToken cancel, Future<void> over})> _fetching = {};

  /// Those that a person has removed in this run. Whoever asked for that is told
  /// what became of it.
  final Set<String> _askedToGo = {};

  /// Those whose removal a kill had cut off, and which had to stay after all:
  /// nobody has been told yet.
  final Set<String> _stayed = {};

  /// Whether one has gone since it was last looked at whether that was the last.
  bool _hasRemoved = false;

  /// Counts the orders for all, so that the last one wins.
  int _allOrders = 0;

  /// Those whose missing subtitles were tried again because a page shows them.
  final Set<String> _triedAgain = {};

  /// Those whose subtitles were asked for once more while they were fetched: the
  /// row can have others by then.
  final Set<String> _fetchAgain = {};

  /// Those whose link is looked for, or is to be: nothing else is done for them
  /// until that is over.
  late final LinkSearches searches;

  /// Those whose dead link was looked for since a person last wanted them to go
  /// on. Another one is looked for by itself only when the one before was worth
  /// it, or was left before it could be ([_Mended]).
  final Map<String, _Mended> _lookedFor = {};

  /// Whether one of them runs, or waits for its turn, a link or the network
  /// ([downloadsGoOnProvider]).
  final ValueNotifier<bool> isAtWork;

  /// Whether one of them runs, or tries a busy site again
  /// ([downloadsRunProvider]).
  final ValueNotifier<bool> isRunning;

  DownloadExecutor? _executor;
  Future<DownloadExecutor?>? _attaching;
  StreamSubscription<ExecutorEvent>? _events;
  Future<void>? _lookingAfter;
  Future<void>? _keptStill;
  bool _isPrepared = false;
  bool _isClosed = false;

  /// Whether the last try to get the executor has found no engine.
  bool _isEngineAway = false;

  /// While somebody waits for an engine: tells of each that is there to be had.
  StreamSubscription<void>? _ready;

  /// Ends that it hears of a pause that no engine hears.
  void Function()? _endPauses;
  Timer? _engineAgain;
  bool _isTryingAgain = false;

  /// Whether a link is being looked for.
  bool _isLooking = false;

  /// How many have ended of which it isn't known yet what comes of them.
  int _ending = 0;

  /// What the executor was told last ([DownloadExecutor.expects]).
  bool _isMoreComing = false, _isSearching = false;

  /// How many need a link, as it was left for the engine last.
  int? _leftCount;
  Future<void>? _counting;
  bool _isCountOld = false;

  /// The [_maker] where its engine goes on without the app.
  RunsAlone? get _alone => switch (_maker) {
    final RunsAlone alone => alone,
    _ => null,
  };

  // --- What goes on by itself ---

  /// Library shows: what is to go on goes on, what is being removed goes, and
  /// subtitles that are missing are asked for once more. Without any of it
  /// nothing is started. It never throws.
  Future<void> attend() async {
    if (_isClosed || !goesOnByItself) return;
    await _lookAfter();
    try {
      for (final id in await _store.finishedWithLink()) {
        await _tryAgain(id);
      }
    } on Object catch (error) {
      _note('missing subtitles were not looked for', error);
    }
  }

  /// Writes down how far each has come that runs. The app calls it when it goes
  /// to the background, where it can be killed without a word.
  Future<void> saveBytes() async {
    for (final MapEntry(key: id, value: seen) in _seen.entries.toList()) {
      if (seen.state is! StateRunning) continue;
      final tick = ticks[id];
      if (tick?.bytes == null) continue;
      try {
        await _setSize(
          id,
          total: tick!.total,
          bytes: tick.bytes,
          isGuess: tick.isTotalGuess,
        );
      } on Object catch (error) {
        _note('how far one is was not kept', error);
      }
    }
  }

  /// Ends it. What runs goes on at the next start of the app.
  Future<void> close() async {
    _isClosed = true;
    _way?.close();
    for (final (times: _, :again) in _unmatched.values) {
      again.cancel();
    }
    _unmatched.clear();
    ticks.onWanted = null;
    _left?.close();
    searches.close();
    for (final fetch in [..._fetching.values]) {
      fetch.cancel.cancel();
    }
    isRunning.value = isAtWork.value = false;
    _engineAgain?.cancel();
    unawaited(_ready?.cancel());
    _endPauses?.call();
    await _events?.cancel();
    await _executor?.close();
  }

  /// Between two steps of one download, as from a link that has died to the
  /// search for another, nothing may rest for a moment. So only once no turn is
  /// left it says that nothing is at work.
  void _sayAtWork() {
    if (_isClosed) return;
    final isNow =
        searches.isNotEmpty || _seen.values.any((seen) => seen.isAtWork);
    if (isNow || _turns.isIdle) isAtWork.value = isNow;
    isRunning.value = _seen.values.any(
      (seen) => switch (seen.state) {
        StateRunning() || StateWaiting(reason: WaitReason.busy) => true,
        _ => false,
      },
    );
    if (_turns.isIdle) _leaveCount();
  }

  /// Leaves for the engine how many downloads need the app before it can go on
  /// with them. They aren't its own, so it would say that all is done.
  void _leaveCount() {
    final alone = _alone;
    if (alone == null) return;
    _isCountOld = true;
    _counting ??= _countAll(alone).whenComplete(() => _counting = null);
  }

  Future<void> _countAll(RunsAlone alone) async {
    while (_isCountOld && !_isClosed) {
      _isCountOld = false;
      try {
        final count = (await _withoutLink()).length;
        if (count == _leftCount || _isClosed) continue;
        await alone.leaveCount(count);
        _leftCount = count;
      } on Object catch (error) {
        _note('what needs a link was not counted', error);
      }
    }
  }

  /// Those that are to go on and need the app first: they have no link yet, or
  /// debrid still fetches the file in the place of a dead one.
  Future<List<String>> _withoutLink() async => [
    for (final MapEntry(key: id, value: link)
        in (await _store.linksToGoOn()).entries)
      if (_needsFirst(link) || DebridFetch.read(link) != null) id,
  ];

  void _onLooking({required bool isLooking}) {
    _isLooking = isLooking;
    _sayWhatComes(isNew: isLooking);
  }

  /// Whether the app is about to hand something over: it looks for a link, earns
  /// a site's cookies, or sees what becomes of one that has just ended.
  /// Meanwhile the engine doesn't leave when it has nothing left itself.
  ///
  /// [isNew]: something is coming that wasn't before. It has its own time then,
  /// though something else is coming already.
  void _sayWhatComes({bool isNew = false}) {
    final executor = _executor;
    final isSearching = _isLooking || _solving.isNotEmpty;
    final more = isSearching || _ending > 0;
    final isSame = more == _isMoreComing && isSearching == _isSearching;
    if (executor == null || isSame && !isNew) return;
    _isMoreComing = more;
    _isSearching = isSearching;
    // For one that has ended nothing is looked for, and no notice says so.
    executor.expects(more: more, isSearching: isSearching);
  }

  /// There was no engine for an order. What waits for one goes to the next that
  /// gets ready, whoever has started it, and after a while it is asked for once
  /// more. After that it is the person's turn, or the next look's.
  void _onAway() {
    _isEngineAway = true;
    if (_isClosed || !goesOnByItself) return;
    _ready ??= _alone?.ready.listen((_) => unawaited(_lookAgain()));
    _lookOnceMore();
  }

  /// Looks after a while, unless this is that look already.
  void _lookOnceMore() {
    if (_isClosed || !goesOnByItself || _isTryingAgain) return;
    _engineAgain ??= Timer(engineAgain, () async {
      _isTryingAgain = true;
      await _lookAgain();
      _isTryingAgain = false;
      _engineAgain = null;
    });
  }

  Future<void> _lookAfter() => _lookingAfter ??= _lookAfterAll().whenComplete(
    () => _lookingAfter = null,
  );

  /// The same once more after the one that is under way, which can have passed by
  /// what is new.
  Future<void> _lookAgain() async {
    await _lookingAfter;
    await _lookAfter();
  }

  Future<void> _lookAfterAll() async {
    await _prepare();
    try {
      if (_executor == null && await _hasWork()) await _attached();
      if (_executor != null) await _matchAll();
      await _finishTheRest();
    } on Object catch (error) {
      _note('the downloads were not matched', error);
    }
  }

  /// Finishes the removals that a kill has cut off, and nothing else. Answers
  /// which had to stay and are listed again, each once.
  Future<Set<String>> finishLeftOvers() async {
    await Future.wait([
      for (final row in await _store.removing())
        if (_isAtExecutor(row) || _isCutOff(row))
          _turn(row.taskId, 'removed', () => _finishCutOff(row.taskId)),
    ]);
    await _finishTheRest();
    final stayed = {..._stayed};
    _stayed.clear();
    return stayed;
  }

  /// Finishes the removals of what has nothing at the executor. When there is no
  /// engine, the others wait for one: else it would load what nobody wants any
  /// more, and nobody would know of the film.
  Future<void> _finishTheRest() async {
    final removing = await _store.removing();
    if (removing.isNotEmpty) _hasRemoved = true;
    final waiting = {
      if (_isEngineAway)
        for (final row in removing)
          if (_isAtExecutor(row)) row.taskId,
    };
    _stayed.addAll(await _removal.finishLeftOvers(except: waiting));
    await _tidy();
  }

  /// The hidden folder of the parts goes with the last download.
  Future<void> _tidy() async {
    final maker = _maker;
    if (!_hasRemoved || maker == null || _isClosed) return;
    _hasRemoved = false;
    try {
      if ((await _store.watchList().first).isNotEmpty) return;
      if ((await _store.removing()).isNotEmpty) return;
      if (await maker.hasFolder()) await maker.tidy();
    } on Object catch (error) {
      _note('an empty folder was not deleted', error);
    }
  }

  Future<void> _finishCutOff(String id) async {
    final isGone = await _finishRemoval(id);
    if (!isGone && !_askedToGo.contains(id)) _stayed.add(id);
  }

  Future<void> _prepare() async {
    for (final step in [...onAttach]) {
      try {
        await step();
      } on Object catch (error) {
        _note('a step before the match failed', error);
      }
    }
    _isPrepared = true;
  }

  /// Whether anything needs the executor: a download of ours that is to go on,
  /// one that is being removed and isn't finished, or one whose removal a kill
  /// has cut off: it can still be there although its row says "done".
  Future<bool> _hasWork() async {
    final maker = _maker;
    if (maker == null) return false;
    // It loads something. The rows may say that all is paused: the app ended
    // between the two.
    if (_alone?.isThere ?? false) return true;
    final removing = await _store.removing();
    if (removing.any((row) => _isAtExecutor(row) || _isCutOff(row))) {
      return true;
    }
    // Where v2's downloader goes on (iOS), only the executor can make ours of
    // what it has left.
    if (maker.isForPaused && (await _store.waitingForV2()).isNotEmpty) {
      return true;
    }
    final rows = await _ourRows();
    return rows.any(
      (row) => switch (DownloadWish.of(row.phase)) {
        DownloadWish.goesOn => true,
        DownloadWish.paused => maker.isForPaused,
        _ => false,
      },
    );
  }

  /// Whether [row] was to be removed in an earlier run of the app.
  bool _isCutOff(DownloadRemoval row) =>
      !row.holdsV2Task && !_askedToGo.contains(row.taskId);

  /// Whether the executor can have the download of [row], which is being
  /// removed.
  static bool _isAtExecutor(DownloadRemoval row) =>
      !row.holdsV2Task &&
      switch (DownloadWish.of(row.phase)) {
        DownloadWish.goesOn ||
        DownloadWish.paused ||
        DownloadWish.failed => true,
        _ => false,
      };

  /// The rows, without those that v2's downloader still has.
  Future<List<DownloadRow>> _ourRows() async {
    final rows = await _store.watchList().first;
    final ofV2 = {for (final row in await _store.waitingForV2()) row.taskId};
    return [
      for (final row in rows)
        if (!ofV2.contains(row.taskId)) row,
    ];
  }

  // --- The executor ---

  /// The executor, listened to, or null when there is none to be had: this
  /// system has none, or another copy of the app downloads. The next need tries
  /// again then.
  Future<DownloadExecutor?> _attached() =>
      _attaching ??= _attach().then((executor) {
        if (executor == null) _attaching = null;
        return executor;
      });

  Future<DownloadExecutor?> _attach() async {
    final maker = _maker;
    if (maker == null || _isClosed) return null;
    DownloadExecutor? executor;
    _isEngineAway = false;
    try {
      await _keepBackupStill(maker);
      // That can take seconds, and the next root may have an engine by now.
      if (_isClosed) return null;
      executor = maker.make();
      _events = executor.events.listen(_onEvent);
      // Before it says anything: a film can have run low already, and the engine
      // of another start of the app can have made way for it.
      _way?.serve(executor);
      final states = await executor.attach();
      if (_isClosed) {
        await executor.close();
        return null;
      }
      for (final MapEntry(key: id, value: state) in states.entries) {
        // An event that has come meanwhile is newer.
        _seen.putIfAbsent(id, () {
          ticks.put(id, _tickOf(id, state));
          return _Seen(
            state,
            isFromBefore: true,
            // Nobody was there to hear it.
            isOutdated: !state.isAtWork && _askedFor.contains(id),
          );
        });
      }
      await _sweep(maker, {...states.keys});
      _executor = executor;
      _sayWhatComes();
      if (ticks.isWanted) executor.ticks(wanted: true);
      // Not waited for: whoever needs the executor may stand in a turn that a
      // match waits for.
      if (goesOnByItself) unawaited(Future(_lookAfter));
      return executor;
    } on Object catch (error) {
      _note('nothing to download with', error);
      if (error is ExecutorAway) _onAway();
      _way?.serve(null);
      await _events?.cancel();
      _events = null;
      _seen.clear();
      unawaited(executor?.close().catchError((_) {}));
      return null;
    }
  }

  /// Pauses what is to go on when the executor has never run here: the rows came
  /// with a backup from another phone, and nobody wants thirty films to start on
  /// this one's mobile data. What the person has just asked for isn't.
  ///
  /// It is done once, and leaves the folder behind: what v2 had begun becomes
  /// ours only after it, and is no backup.
  Future<void> _keepBackupStill(ExecutorMaker maker) =>
      _keptStill ??= _keepStill(maker).onError((error, stack) {
        _keptStill = null;
        Error.throwWithStackTrace(error!, stack);
      });

  Future<void> _keepStill(ExecutorMaker maker) async {
    if (await maker.hasFolder()) return;
    for (final row in await _ourRows()) {
      if (DownloadWish.of(row.phase) == DownloadWish.goesOn &&
          !_askedFor.contains(row.taskId)) {
        await _store.setState(row.taskId, DownloadPhase.paused);
      }
    }
    await maker.installation();
  }

  /// Deletes the parts that no row has, and none of the downloads [there] at the
  /// executor. Nothing can begin before the executor is ours to use, so none of
  /// a new download is among them.
  Future<void> _sweep(ExecutorMaker maker, Set<String> there) async {
    try {
      await maker.sweep({
        ...there,
        for (final row in await _store.watchList().first) row.taskId,
        for (final row in await _store.removing()) row.taskId,
      });
    } on Object catch (error) {
      _note('what is left over was not deleted', error);
    }
  }

  void _sayWanted({required bool wanted}) => _executor?.ticks(wanted: wanted);

  void _onEvent(ExecutorEvent event) {
    final ExecutorEvent(:id, :state, :isTick) = event;
    if (_isClosed || _removed.contains(id)) return;
    if (state.bytes case final bytes?) _lookedFor[id]?.saw(bytes);
    if (isTick) {
      // One that comes late isn't how fast it is now: it doesn't run any more.
      if (_seen[id]?.state is StateRunning) {
        ticks.put(id, DownloadTick.of(state));
      }
      return;
    }
    final before = _seen[id];
    if (_hasLeft(before?.state, state)) _lookedFor[id]?.rested();
    final isByNotice =
        state is StatePaused && state.by == PausedBy.notification;
    // The next engine tells of the same pause once more when it knows other
    // numbers. Only one that was at work was stopped by the button now. One that
    // was ordered to go on says that it is queued before it can be paused anew.
    if (isByNotice &&
        (before == null || before.isAtWork && !before.isOutdated)) {
      // Before its place is free, for which the next link would be looked for.
      final searched = searches.ids..forEach(searches.drop);
      unawaited(_pauseTheRest(searched, but: id));
    }
    _seen[id] = _Seen(
      state,
      wasAsked:
          _stopping.contains(id) ||
          state is StatePaused && state.by == PausedBy.order,
      // An engine that tells how things stand says only what is new to the app.
      // So the very same pause once more is a press, and other numbers aren't.
      isOutdated:
          isByNotice &&
          before != null &&
          before.isOutdated &&
          before.state != state,
    );
    ticks.put(id, _tickOf(id, state));
    if (state is StateStopped || state is StateDone) {
      _ending++;
      // At once, before anything is read: it may have been the last one there. And
      // anew: a search that has gone on for long has used up its own time.
      _sayWhatComes(isNew: true);
      unawaited(
        _match(id).whenComplete(() {
          _ending--;
          _sayWhatComes();
        }),
      );
    } else {
      _matchSoon(id);
    }
    _sayAtWork();
    searches.look();
  }

  /// Whether one that stood [before] has left its line for no fault of its site's:
  /// a film that is being watched needs it, or there is no network. It asks for its
  /// link once more when it goes on.
  static bool _hasLeft(ExecutorState? before, ExecutorState now) =>
      before is StateRunning || before is StateStarting
      ? now is StateQueued ||
            now is StateWaiting && now.reason == WaitReason.noNetwork
      : false;

  /// "Pause all" in the notification reaches only what the engine has: [but] is
  /// one of these. The person meant the rest of a season too, and all else that
  /// the app is still at work for: [searched] are those that needed a link.
  ///
  /// [isFromBefore]: it was pressed before this start of the app. What the
  /// person has asked for since is newer.
  Future<void> _pauseTheRest(
    List<String> searched, {
    required String but,
    bool isFromBefore = false,
  }) async {
    try {
      final ids = {...searched, ..._solving, ...await _withoutLink()};
      await Future.wait([
        for (final id in ids..remove(but))
          if (!isFromBefore || !_askedFor.contains(id)) pauseTask(id),
      ]);
    } on Object catch (error) {
      _note('not all were paused', error);
    }
  }

  /// The numbers that [state] gives, or the last ones where it says none.
  DownloadTick? _tickOf(String id, ExecutorState state) => switch (state) {
    StateDone() || StateCancelled() => null,
    _ when state.bytes == null && state.total == null => switch (ticks[id]) {
      final last? => last.atRest,
      null => null,
    },
    _ => DownloadTick.of(state),
  };

  // --- The match ---

  Future<void> _matchAll() async {
    if (!_isPrepared) await _prepare();
    final ids = {
      for (final row in await _store.removing()) row.taskId,
      for (final row in await _ourRows())
        if (DownloadWish.of(row.phase) == DownloadWish.goesOn) row.taskId,
      ..._seen.keys,
    };
    await searches.adding(() async {
      final matches = <Future<void>>[];
      for (final (n, id) in ids.indexed) {
        // Each begins with a question to the database. A season of them at once
        // would hold up a frame.
        if (n > 0 && n % _matchedAtOnce == 0) await Future<void>(() {});
        matches.add(_match(id));
      }
      await Future.wait(matches);
    });
  }

  static const int _matchedAtOnce = 5;

  void _matchSoon(String id) => unawaited(_match(id));

  /// Compares the row of [id] with what the executor says, and does what is to
  /// be done.
  Future<void> _match(String id) => _turns.run(id, () async {
    if (_executor == null || _isClosed) return;
    try {
      await _matchNow(id);
      _unmatched.remove(id)?.again.cancel();
    } on ExecutorAway catch (error) {
      // The row was read, and what it wants waits for an engine. Each try would
      // ask for one for a while.
      _note('one was not matched', error);
      _unmatched.remove(id)?.again.cancel();
      _onAway();
    } on Object catch (error) {
      _matchLater(id, error);
    }
  });

  /// The row of [id] wasn't read or written. Nothing is stopped or deleted for
  /// that: it is tried again until it is done.
  ///
  /// Nobody else would do it. A film that has stopped on a full drive says so
  /// once, and the app's database mostly lies on the same drive: the row would
  /// say "downloading" for good.
  void _matchLater(String id, Object error) {
    if (_isClosed) return;
    final before = _unmatched[id];
    before?.again.cancel();
    final times = before?.times ?? 0;
    if (times == 0) _note('one was not matched', error);
    _unmatched[id] = (
      times: times + 1,
      again: Timer(
        matchesAgain[times.clamp(0, matchesAgain.length - 1)],
        () => _matchSoon(id),
      ),
    );
  }

  Future<void> _matchNow(String id) async {
    final record = await _store.record(id);
    if (record != null) _titleOf[id] = record.key.title;
    final wish = record != null
        ? _wishOf(record)
        : (await _store.removing()).any((row) => row.taskId == id)
        ? DownloadWish.removed
        : DownloadWish.none;
    // Its part is on its way, or its link, and only then the executor hears of
    // it.
    if (wish == DownloadWish.goesOn &&
        ((_left?.isBringing(id) ?? false) || searches.contains(id))) {
      return;
    }
    final seen = _seen[id];
    final state = seen?.state;
    final step = stepFor(
      wish,
      state,
      wasAsked: seen?.wasAsked ?? false,
      // One that has begun since says more than that. While its part of v2's is
      // on its way, the executor hasn't heard of the order, whatever the row
      // says.
      isFromBefore:
          (seen?.isFromBefore ?? false) &&
          (record?.phase == DownloadPhase.queued ||
              // It got nothing since, for there is no link to give it.
              _needsFirst(record?.link) ||
              await _isLeft(id)),
      isOutdated: seen?.isOutdated ?? false,
      // Our own engine only has what this app has given it, whoever gave the id.
      isOurs: _left != null || id.startsWith(ownDownloadIds),
    );
    switch (step) {
      case DownloadStep.nothing:
        if (record != null && wish != DownloadWish.notOurs) {
          await _keepBytes(record);
        }
      case DownloadStep.follow:
        await _follow(record!, state!);
      case DownloadStep.pause:
        await _keepBytes(record!);
        await _store.setState(id, DownloadPhase.paused);
        if (state case StatePaused(by: PausedBy.notification)
            when seen!.isFromBefore) {
          await _pauseTheRest(searches.ids, but: id, isFromBefore: true);
        }
      case DownloadStep.goOn:
        await _goOn(record!);
      case DownloadStep.lookAtFile:
        await _lookAtFile(record!, state! as StateDone);
      case DownloadStep.fail:
        await _fail(record!, state! as StateStopped);
      case DownloadStep.stopThere:
        await _stopThere(id);
      case DownloadStep.finishRemoval:
        await _finishCutOff(id);
      case DownloadStep.removeThere:
        await _removeThere(id);
      case DownloadStep.forgetThere:
        await _forgetThere(id);
    }
  }

  static DownloadWish _wishOf(DownloadRecord record) =>
      (record.link?.holdsV2Task ?? false) && record.phase != DownloadPhase.done
      ? DownloadWish.notOurs
      : DownloadWish.of(record.phase);

  Future<void> _follow(DownloadRecord record, ExecutorState state) async {
    final id = record.taskId;
    final (phase, problem) = switch (state) {
      StateStarting() => (DownloadPhase.starting, null),
      StateRunning() => (DownloadPhase.running, null),
      StateWaiting(:final reason) => (
        DownloadPhase.waiting,
        problemOfWait(reason),
      ),
      _ => (DownloadPhase.queued, null),
    };
    if (state is StateRunning) {
      // The site serves it: the next bot check is a new one, and the engine has
      // compared the film.
      _checked.remove(id);
      await _links.run(id, () async {
        final link = SavedLink.read((await _store.record(id))?.link);
        if (link == null || !link.isJustChosen) return;
        await _store.setLink(id, link.copyWith(isJustChosen: false).toLink());
      });
    }
    if (record.phase == phase && record.problem == problem) return;
    await _keepBytes(record);
    await _store.setState(id, phase, problem: problem);
  }

  /// Keeps in the row how far the download is by the executor's last word, when
  /// that is known and new.
  Future<void> _keepBytes(DownloadRecord record) async {
    final tick = ticks[record.taskId];
    final bytes = tick?.bytes ?? record.receivedBytes;
    final total = tick?.total ?? record.totalBytes;
    if (bytes == record.receivedBytes && total == record.totalBytes) return;
    await _setSize(
      record.taskId,
      total: total,
      bytes: bytes,
      isGuess: tick?.isTotalGuess ?? false,
    );
  }

  /// Writes how large [id] is and how much of it is there. A total that is only
  /// a guess is told from a fact by the link, which leads to a stream, so that
  /// is written first.
  Future<void> _setSize(
    String id, {
    required int? total,
    required int? bytes,
    required bool isGuess,
  }) async {
    if (isGuess) {
      await _links.run(id, () async {
        final link = SavedLink.read((await _store.record(id))?.link);
        if (link == null || link.isStream) return;
        await _store.setLink(id, link.copyWith(isStream: true).toLink());
        unawaited(_fetchSubtitles(id));
      });
    }
    await _store.setSize(id, totalBytes: total, receivedBytes: bytes);
  }

  /// Hands [record] over again, or says that it has failed. One that never had a
  /// link waits for its own.
  Future<void> _goOn(DownloadRecord record, {int? there}) async {
    if (_isWithoutLink(record)) return _queueForLink(record);
    final answer = await _handOver(record, there: there);
    if (answer != _HandOver.done) await _notTaken(record.taskId, answer);
  }

  /// The executor hasn't taken [id], as [answer] says. When there was only no
  /// engine, nothing has failed: the row says "Queued", and the app hands it over
  /// when it looks next.
  Future<void> _notTaken(
    String id,
    _HandOver answer, {
    DownloadProblem? otherwise,
  }) async {
    if (answer != _HandOver.away) {
      return _setFailed(id, answer.problem ?? otherwise);
    }
    _checked.remove(id);
    await _say(id, DownloadPhase.queued);
  }

  Future<void> _setFailed(String id, DownloadProblem? problem) async {
    _checked.remove(id);
    await _store.setState(id, DownloadPhase.failed, problem: problem);
    // Its place is free.
    searches.look();
  }

  /// Gives the download of [record] to the executor, with today's cookies.
  ///
  /// When v2 has left a part of it, that is brought to its place before, beside
  /// this turn: so many bytes are [there] then.
  Future<_HandOver> _handOver(DownloadRecord record, {int? there}) async {
    final DownloadRecord(taskId: id, :file) = record;
    final link = SavedLink.read(record.link);
    if (link == null || file == null) return _HandOver.noLink;
    final folder = await _folderOf(file);
    if (folder == null) {
      // As one of v2's on iOS that was to go where no app gets in. Also one that
      // goes on by itself finds its place.
      final (:placed, :problem) = await _saveAtNewPlace(record);
      if (placed != null) return _handOver(placed, there: there);
      final answer = _HandOver.without(problem);
      if (answer == _HandOver.away) _lookOnceMore();
      return answer;
    }
    if ((await _files.folders()).documents != null) {
      // Nobody has pressed for one that goes on by itself, and else only a press
      // makes its folder. This one is the app's own, so nobody is asked.
      await _folder.prepare(folder.path, isUsual: true);
    }
    final before = _seen[id];
    _Seen? ordered;
    try {
      await _sites.ready();
      final way = await _wayOf(id, file);
      if (way == null) return _HandOver.refused;
      if (there == null && await _isLeft(id)) {
        await _bring(record, link, way);
        return _HandOver.done;
      }
      final cookies = _sites.cookiesFor(link.address);
      final recipe = Recipe(
        id: id,
        added: DateTime.fromMillisecondsSinceEpoch(record.createdAtMs),
        address: '${link.address}',
        site: link.site,
        headers: _sites.headersFor(link),
        homeCookies: {...cookies.keys},
        justChosen: link.isJustChosen,
        size: link.isStream ? null : record.totalBytes,
        target: way.target,
        part: way.part,
        there: there ?? 0,
        isStream: link.isStream,
        wish: link.wish,
        rules: link.rules,
      );
      _removed.remove(id);
      _cookies[id] = cookies;
      _siteOf[id] = link.site;
      _titleOf[id] = record.key.title;
      // How it stood before this order says nothing any more, also when the next
      // engine still tells of it. One that was at work can only be paused anew.
      _seen[id] = ordered = _Seen(
        StateQueued(
          bytes: record.receivedBytes,
          total: record.totalBytes,
          isSizeGuess: link.isStream,
        ),
        isOutdated: !(before?.isAtWork ?? false),
      );
      await _executor!
          .add(
            DownloadOrder(
              recipe,
              words: _wordsFor?.call(record),
              list: _lists[id],
            ),
          )
          .timeout(limit);
      _lists.remove(id);
      // It has heard the order by now, and had nothing new to say.
      if (identical(_seen[id], ordered)) _seen[id] = _Seen(ordered.state);
      return _HandOver.done;
    } on Object catch (error) {
      _note('one was not handed over', error);
      final answer = _HandOver.after(error);
      if (answer == _HandOver.away) _onAway();
      if (answer != _HandOver.away) {
        before == null ? _seen.remove(id) : _seen[id] = before;
      } else if (identical(_seen[id], ordered)) {
        // What it has said meanwhile is newer than the order, and stays.
        before == null
            ? _seen.remove(id)
            : _seen[id] = _Seen(before.state, isOutdated: !before.isAtWork);
      }
      return answer;
    }
  }

  /// Where the film of [id] goes to that is to be [file], and where it grows
  /// until then. Null when this device doesn't have the folder.
  Future<_Way?> _wayOf(String id, DownloadFile file) async {
    final target = (await _files.folders()).pathOf(file);
    if (target == null) return null;
    final part = partPath((
      folder: p.join(folderAboveSkystream(target), _skystreamIn(target)),
      installation: await _maker!.installation(),
      id: id,
    ));
    return (target: target, part: part);
  }

  /// The folder of all downloads that [target] is below, as it is spelled there.
  static String _skystreamIn(String target) {
    final above = folderAboveSkystream(target);
    return p.split(p.relative(target, from: above)).first;
  }

  /// The executor says that the film of [record] is there.
  Future<void> _lookAtFile(DownloadRecord record, StateDone state) async {
    final id = record.taskId;
    final documents = (await _files.folders()).documents;
    final file = DownloadFile.at(state.path, documents: documents);
    final look = (await _files.look([file]))[file];
    switch (filmLookOf(look, size: state.bytes)) {
      case FilmLook.right:
        await _writeDone(id, file, state.bytes!);
        await _forgetThere(id);
      case FilmLook.wrong:
        await _setFailed(id, null);
        // Nothing is left to go on with, and it mustn't say again that it is
        // done.
        await _removeThere(id);
      case FilmLook.outOfReach:
        // It keeps its word there: when the card is back, the film is found.
        if (record.phase != DownloadPhase.failed) {
          await _setFailed(id, DownloadProblem.noPermission);
        }
    }
  }

  /// Writes that the download [id] is done, as [file]. Its link goes, but for
  /// what missing subtitles need, and these are asked for once more.
  Future<void> _writeDone(String id, DownloadFile file, int bytes) async {
    await _links.run(id, () async {
      final link = SavedLink.read((await _store.record(id))?.link);
      await _store.finish(
        id,
        file: file,
        atMs: _now().millisecondsSinceEpoch,
        bytes: bytes,
        left: link?.left?.toLink(),
      );
    });
    ticks.put(id, null);
    _checked.remove(id);
    _dropLeft(id);
    unawaited(_fetchSubtitles(id));
  }

  /// Whether another link of [record] is looked for although nobody asks. From
  /// then on the next one counts.
  bool _mayLookFor(DownloadRecord record, StateStopped state) {
    final id = record.taskId;
    final bytes = state.bytes ?? ticks[id]?.bytes ?? record.receivedBytes ?? 0;
    final last = _lookedFor[id]?..saw(bytes);
    final total = state.total ?? record.totalBytes;
    if (last != null && !last.wasWorthIt(bytes, total: total)) return false;
    _lookedFor[id] = _Mended(
      bytes,
      times: (last?._times ?? 0) + 1,
      timesAnew: last?._timesAnew ?? 0,
    );
    return true;
  }

  Future<void> _fail(DownloadRecord record, StateStopped state) async {
    final id = record.taskId;
    if (state.reason == StopReason.botCheck && await _tryCheck(record)) return;
    if (state.reason == StopReason.refused &&
        goesOnByItself &&
        _mayLookFor(record, state)) {
      await _keepBytes(record);
      return _beginSearch(record);
    }
    int? free;
    var isInReach = true;
    if (state.reason == StopReason.other && record.file != null) {
      final file = record.file!;
      isInReach = (await _files.look([file]))[file] is! FileOutOfReach;
      if (isInReach) {
        final path = (await _files.folders()).pathOf(file);
        if (path != null) {
          free = (await _space.at(folderAboveSkystream(path))).free;
        }
      }
    }
    final total = state.total ?? record.totalBytes;
    final bytes = state.bytes ?? record.receivedBytes;
    await _keepBytes(record);
    await _setFailed(
      id,
      problemOfStop(
        state.reason,
        isInReach: isInReach,
        free: free,
        missing: total == null ? null : total - (bytes ?? 0),
      ),
    );
  }

  // --- Bot checks ---

  /// The site of [record] wants to see a browser first. Its cookies can be hours
  /// old when a download's turn comes, so it is handed over once more: with newer
  /// ones that the app has got meanwhile, else with those that the solver earns
  /// behind the scenes, while the row says "starting". Answers whether that is
  /// under way: not when it has been tried.
  Future<bool> _tryCheck(DownloadRecord record) async {
    final id = record.taskId;
    final link = SavedLink.read(record.link);
    if (link == null || _checked.contains(id)) return false;
    final cookies = _sites.cookiesFor(link.address);
    final used = _cookies[id];
    if (used != null && cookies.isNotEmpty && !mapEquals(cookies, used)) {
      _checked.add(id);
      final answer = await _handOver(record);
      if (answer == _HandOver.away) await _notTaken(id, answer);
      return answer.isUnderWay;
    }
    if (record.phase != DownloadPhase.starting) {
      await _store.setState(id, DownloadPhase.starting);
    }
    if (_solving.add(id)) {
      _sayWhatComes(isNew: true);
      unawaited(_solve(id, link.address).whenComplete(_sayWhatComes));
    }
    return true;
  }

  Future<void> _solve(String id, Uri address) async {
    var isSolved = false;
    try {
      isSolved = await _sites.solve(address).timeout(solveLimit);
    } on Object catch (error) {
      _note('a bot check was not solved', error);
    }
    await _turns.run(id, () async {
      _solving.remove(id);
      if (_isClosed) return;
      try {
        final record = await _store.record(id);
        // The person has paused or cancelled it, or it was handed over anew.
        if (record == null ||
            _wishOf(record) != DownloadWish.goesOn ||
            !_waitsForCheck(id)) {
          return;
        }
        _checked.add(id);
        final answer = isSolved ? await _handOver(record) : _HandOver.noLink;
        if (answer == _HandOver.done) return;
        await _notTaken(id, answer, otherwise: DownloadProblem.linkExpired);
      } on Object catch (error) {
        _note('one was not handed over again', error);
      }
    });
  }

  bool _waitsForCheck(String id) => switch (_seen[id]?.state) {
    StateStopped(reason: StopReason.botCheck) => true,
    _ => false,
  };

  // --- New links ---

  /// Whether [record] is to find its first link itself.
  static bool _isWithoutLink(DownloadRecord record) => _needsFirst(record.link);

  static bool _needsFirst(DownloadLink? link) =>
      SavedLink.read(link) == null && LinkPattern.read(link) != null;

  /// Has a link looked for in the place of the one of [record], which is dead.
  /// [isAsked]: a person has pressed Retry.
  Future<void> _beginSearch(
    DownloadRecord record, {
    bool isAsked = false,
  }) async {
    final id = record.taskId;
    final need = _needOf(record, isAsked: isAsked);
    if (_stopOf(need) case final problem?) return _setFailed(id, problem);
    searches.add(id, need);
    await _sayLooking(id, need);
    searches.look();
  }

  static LinkNeed _needOf(DownloadRecord record, {bool isAsked = false}) =>
      LinkNeed(
        title: record.key.title,
        since: record.createdAtMs,
        isFirst: _isWithoutLink(record),
        isAsked: isAsked,
        isDebrid: _isOfDebrid(record.link),
        wait: DebridFetch.read(record.link),
      );

  static bool _isOfDebrid(DownloadLink? link) =>
      SavedLink.read(link)?.madeFrom != null ||
      (LinkPattern.read(link)?.isDebrid ?? false);

  // --- Debrid's account ---

  /// Why the person's debrid service gives no link to anybody now, once it has
  /// said so. In this run it isn't asked again for each episode: that is the
  /// person's turn.
  DownloadProblem? _debridStop;

  /// Whether a person has pressed Retry or Resume on one of debrid's since the
  /// others were set free. When that one gets its link, they go on too.
  bool _isDebridPressed = false;

  DownloadProblem? _stopOf(LinkNeed need) =>
      need.isDebrid && !need.isAsked ? _debridStop : null;

  static DownloadProblem _problemOfDebrid(DebridWhy why) => switch (why) {
    DebridWhy.off || DebridWhy.signIn => DownloadProblem.debridSignIn,
    DebridWhy.account => DownloadProblem.debridAccount,
    DebridWhy.fetching || DebridWhy.busy => DownloadProblem.debridFetches,
  };

  /// Stops all that wait for a link of debrid's: [problem] is the account's own.
  void _stopDebrid(DownloadProblem problem) {
    _debridStop = problem;
    for (final id in searches.idsOfDebrid) {
      final need = searches[id];
      if (need == null || need.isAsked) continue;
      unawaited(
        _turn(id, 'stopped with the others of debrid', () async {
          if (_isClosed || searches[id] != need) return;
          searches.drop(id);
          final record = await _store.record(id);
          if (record == null || _wishOf(record) != DownloadWish.goesOn) return;
          await _setFailed(id, problem);
        }),
      );
    }
  }

  /// The person's debrid service gives links again, or somebody has signed in
  /// there: those that stopped for want of it go on.
  Future<void> debridIsBack() async {
    if (_isClosed) return;
    _debridStop = null;
    _isDebridPressed = false;
    final press = _Press(isForAll: true);
    await searches.adding(
      () => _forAll(
        'started again',
        (row) =>
            row.phase == DownloadPhase.failed &&
            (row.problem == DownloadProblem.debridSignIn ||
                row.problem == DownloadProblem.debridAccount),
        (row) => _goOnFrom(row.taskId, DownloadWish.failed, press: press),
      ),
    );
  }

  /// [record] with a new day for debrid: a person wants it to go on.
  Future<DownloadRecord> _withNewDay(DownloadRecord record) async {
    final link = record.link;
    final wait = DebridFetch.read(link);
    if (link == null || wait == null) return record;
    final next = wait.begunAnew(sinceMs: _now().millisecondsSinceEpoch);
    await _store.setLink(record.taskId, DebridFetch.on(link, next));
    return await _store.record(record.taskId) ?? record;
  }

  /// Whether the next one of [title] that comes to the executor would soon have
  /// its turn. So no link gets old in a queue.
  ///
  /// One that waits for its site gives its place to another. But a season has
  /// one site, and that one is not asked for every episode while it is busy.
  /// Another title's is.
  bool _isPlaceNear(String title) {
    var busy = 0;
    for (final MapEntry(key: id, value: _Seen(:state)) in _seen.entries) {
      switch (state) {
        case StateQueued() || StateWaiting(reason: WaitReason.noNetwork):
          return false;
        case StateWaiting():
          if ((_titleOf[id] ?? title) == title) busy++;
        default:
          break;
      }
    }
    return busy < _busyMost;
  }

  static const int _busyMost = 2;

  /// Has the first link of [record] looked for when its turn is near.
  Future<void> _queueForLink(DownloadRecord record) async {
    final id = record.taskId;
    final need = _needOf(record);
    if (_stopOf(need) case final problem?) return _setFailed(id, problem);
    searches.add(id, need);
    if (need.wait != null) {
      await _sayLooking(id, need);
    } else if (record.phase != DownloadPhase.queued) {
      await _store.setState(id, DownloadPhase.queued);
    }
    searches.look();
  }

  Future<void> _sayLooking(String id, LinkNeed need) => need.wait != null
      ? _say(id, DownloadPhase.waiting, DownloadProblem.debridFetches)
      : need.isFirst
      ? _say(id, DownloadPhase.starting)
      : _say(id, DownloadPhase.waiting, DownloadProblem.linkExpired);

  /// A link is looked for from now on ([LinkSearches]).
  Future<DownloadRecord?> _onLook(String id, LinkNeed need) async {
    DownloadRecord? wanting;
    await _turn(id, 'said to look for a link', () async {
      final record = await _store.record(id);
      if (record == null ||
          _wishOf(record) != DownloadWish.goesOn ||
          searches[id] != need) {
        return;
      }
      await _sayLooking(id, need);
      wanting = record;
    });
    return wanting;
  }

  /// Nobody could say anything: it is looked for once more later.
  Future<void> _onNoAnswer(String id, LinkNeed need, NotNowReason why) =>
      _turn(id, 'said to look for its link later', () async {
        if (searches[id] != need) return;
        if (why == NotNowReason.debridFetches) {
          final record = await _store.record(id);
          if (record == null || _wishOf(record) != DownloadWish.goesOn) return;
          if (record.link case final link?) {
            final waiting = DebridFetch.on(link, need.wait);
            if (waiting != link) await _store.setLink(id, waiting);
          }
          await _sayLooking(id, need);
          // Its place is free.
          searches.look();
        } else if (why == NotNowReason.noInternet) {
          await _say(id, DownloadPhase.waiting, DownloadProblem.noNetwork);
        } else if (need.isFirst && need.wait == null) {
          await _say(id, DownloadPhase.queued);
        }
      });

  /// The search is over.
  Future<void> _onLink(String id, LinkNeed need, LinkSearch answer) =>
      _turn(id, 'given its link', () async {
        // Paused or cancelled meanwhile, or begun anew after that.
        if (_isClosed || searches[id] != need) return;
        searches.drop(id);
        final record = await _store.record(id);
        if (record == null || _wishOf(record) != DownloadWish.goesOn) return;
        if (answer is LinkFound) {
          // Also after a new start of the app, which knows of no stop. One that
          // was found by itself has nobody go on who stopped days ago: a new
          // refusal would stop this one's season as well.
          if (answer.link.madeFrom != null &&
              (need.isAsked || _isDebridPressed || _debridStop != null)) {
            unawaited(debridIsBack());
          }
          return _takeLink(record, answer, need);
        }
        if (answer case DebridCant(:final why)) {
          final problem = _problemOfDebrid(why);
          if (why != DebridWhy.fetching) _stopDebrid(problem);
          return _setFailed(id, problem);
        }
        // Its site may only have been down.
        if (need.isAsked && SavedLink.read(record.link) != null) {
          final problem = await _roomProblemFor(record);
          return problem == null ? _goOn(record) : _setFailed(id, problem);
        }
        await _setFailed(id, need.problem);
      });

  /// Goes on with [record] and the link that was [found] for it. Its part stays:
  /// the executor compares, and gives it up only for a film that is another.
  Future<void> _takeLink(
    DownloadRecord record,
    LinkFound found,
    LinkNeed need,
  ) async {
    final id = record.taskId;
    await _sites.ready();
    final rested = await _atRest(record);
    // What another link had brought: a film isn't about as large as the stream
    // before it.
    ticks.put(id, null);
    final old = SavedLink.read(rested.link);
    final there = rested.receivedBytes ?? 0;
    final folder = (await _folderOf(rested.file) ?? await _newFolder())?.path;
    final taken = await _linkOf(
      found.link,
      bytes: found.bytes,
      sideFilesOf: rested,
      folder: folder,
      // By itself no film is given up for one that is so much smaller. But the
      // person has picked this torrent, also when a part of another is there.
      isJustChosen:
          need.isAsked && old != null || (need.wait?.isChosen ?? false),
      isStream: found.isStream,
      choice: old?.wishFor(
        hasPart: there > 0,
        room: await _roomIn(folder, there: there, except: id),
        size: rested.totalBytes,
      ),
      there: there,
      except: id,
    );
    if (taken == null) return _setFailed(id, need.problem);
    final (:link, :list) = taken;
    // One that can't fit isn't begun: it would fill the drive, and then fail. The
    // row keeps its old link, and Retry goes by how large this one is.
    if (folder != null) {
      if (found.bytes case final bytes?) {
        final problem = await _roomProblemOf(
          folder,
          _leastOf(bytes, isGuess: link.isStream),
          there: there,
          except: id,
        );
        if (problem != null) {
          if (there == 0 && old?.isStream == link.isStream) {
            await _setSize(
              id,
              total: bytes,
              bytes: rested.receivedBytes,
              isGuess: link.isStream,
            );
          }
          return _setFailed(id, problem);
        }
      }
    }
    // How large a stream was about says nothing of a film.
    final isOldSize =
        !need.isAsked && (link.isStream || !(old?.isStream ?? false));
    var next = _withLink(
      rested,
      link.subtitles.isEmpty && old != null
          ? link.copyWith(
              // The new one's list names its own.
              subtitles: [
                for (final it in old.subtitles)
                  if (!it.isList) it,
              ],
            )
          : link,
      bytes: found.bytes ?? (isOldSize ? rested.totalBytes : null),
      title: rested.title.withStreamAddon(found.streamAddonUrl),
    );
    if (await _folderOf(next.file) != null) {
      await _store.save(next);
    } else {
      final (:placed, :problem) = await _saveAtNewPlace(next);
      if (placed == null) return _setFailed(id, problem);
      next = placed;
    }
    _keepList(id, list);
    _checked.remove(id);
    final answer = await _handOver(next);
    if (answer != _HandOver.done) await _notTaken(id, answer);
    if (answer.isUnderWay) unawaited(_fetchSubtitles(id));
  }

  /// Saves [record] with a place for its film, for one whose own nobody knows: v2
  /// had lost it, or this device doesn't have that folder. Without a place it
  /// says why. Nobody is asked for leave: that was done when the person pressed
  /// Retry.
  Future<({DownloadRecord? placed, DownloadProblem? problem})> _saveAtNewPlace(
    DownloadRecord record,
  ) async {
    final id = record.taskId;
    final folder = await _newFolder();
    if (folder == null) return (placed: null, problem: null);
    var link = SavedLink.read(record.link)!;
    // Nothing of it is there, so it may have another size.
    link = link.copyWith(
      wish: link.wishFor(
        hasPart: false,
        room: await _roomIn(folder.path, except: id),
      ),
    );
    final problem = await _roomProblemWith(
      link,
      folder.path,
      size: record.totalBytes,
      except: id,
    );
    if (problem != null) return (placed: null, problem: problem);
    final documents = (await _files.folders()).documents;
    final placed = await _places.choose(
      item: record.title.toItem(),
      episode: record.key.episode == null ? null : record.episode?.toEpisode(),
      key: record.key,
      folder: folder.path,
      rows: () async => [
        for (final row in await _store.watchList().first)
          if (row.taskId != id) row,
      ],
      pathOf: (file) => file.fullPath(documents: documents),
      use: (place) async {
        if (place == null) return null;
        final placed = _withLink(
          record,
          link,
          bytes: record.totalBytes,
          place: DownloadFile.at(place, documents: documents),
        );
        await _store.save(placed);
        return placed;
      },
    );
    return (
      placed: placed,
      problem: placed != null
          ? null
          // The app gets into its own files on iOS at any time.
          : documents == null
          ? DownloadProblem.noPermission
          : DownloadProblem.other,
    );
  }

  // --- What v2 had begun ---

  Future<bool> _isLeft(String id) async => await _left?.has(id) ?? false;

  /// The rows of v2's become ours in a moment.
  Future<void> _beforeTaken() async => _keepBackupStill(_maker!);

  void _onTaken(Set<String> ids) {
    if (_isClosed) return;
    unawaited(_lookAgain());
    if (!(_left?.isAtOnce ?? false)) return;
    for (final id in ids) {
      unawaited(_turn(id, 'brought', () => _bringNow(id)));
    }
  }

  /// Has the part of [id] brought although the download need not go on.
  Future<void> _bringNow(String id) async {
    final record = await _store.record(id);
    final link = SavedLink.read(record?.link);
    if (record?.file case final file? when link != null && await _isLeft(id)) {
      final way = await _wayOf(id, file);
      if (way != null) await _bring(record!, link, way);
    }
  }

  /// Has the part of [record] brought to where the executor wants it. The
  /// download goes on after that, if it still is to.
  Future<void> _bring(DownloadRecord record, SavedLink link, _Way way) async {
    final id = record.taskId;
    _left!.bring(
      id,
      link: link,
      to: way.part,
      below: folderAboveSkystream(way.target),
      onLater: ({required isBusy}) => _turn(
        id,
        'said to wait',
        () => _say(
          id,
          DownloadPhase.waiting,
          isBusy ? DownloadProblem.siteBusy : DownloadProblem.noNetwork,
        ),
      ),
      makeWay: () => _makeWay(id),
      onOver: (brought) =>
          _turn(id, 'handed over', () => _goOnWith(id, brought)),
    );
    await _say(id, DownloadPhase.starting);
  }

  /// Has the executor give up what it has begun of [id], if that still is to go
  /// on, and answers whether it did. It got the film while nobody could say yet
  /// which part of v2's is its own, and what is there of that is more.
  Future<bool> _makeWay(String id) async {
    var isFree = false;
    await _turn(id, 'given up for its part', () async {
      final record = await _store.record(id);
      if (_executor == null ||
          record == null ||
          _wishOf(record) != DownloadWish.goesOn ||
          _seen[id]?.state is StateDone) {
        return;
      }
      await _removeThere(id);
      isFree = true;
    });
    return isFree;
  }

  /// Writes how the download [id] goes on, if it still is to.
  Future<void> _say(
    String id,
    DownloadPhase phase, [
    DownloadProblem? problem,
  ]) async {
    final record = await _store.record(id);
    if (record == null || _wishOf(record) != DownloadWish.goesOn) return;
    if (record.phase == phase && record.problem == problem) return;
    await _store.setState(id, phase, problem: problem);
  }

  Future<void> _goOnWith(String id, Brought brought) async {
    _left!.end(id);
    // Without an executor the next match goes on: the part is there by then.
    if (_isClosed || _executor == null) return;
    final record = await _store.record(id);
    if (record == null || _wishOf(record) != DownloadWish.goesOn) return;
    switch (brought.error) {
      case null:
        await _goOn(record, there: brought.bytes);
      case DiskException(:final trouble):
        await _setFailed(id, problemOfDisk(trouble));
      case final error:
        _note('a part was not brought', error);
        await _setFailed(id, null);
    }
  }

  /// Waits until the download [id] is ours, if v2's downloader still has it and
  /// it doesn't go on by itself after that.
  Future<void> _untilOurs(String id) async {
    final left = _left;
    if (left == null) return;
    final record = await _store.record(id);
    if (record == null ||
        !(record.link?.holdsV2Task ?? false) ||
        DownloadWish.of(record.phase) == DownloadWish.goesOn) {
      return;
    }
    await left.taken();
  }

  // --- Orders to the executor ---

  /// Has the executor stop one. What it says because of that was asked for.
  Future<void> _stop(String id, Future<void> Function() order) async {
    _stopping.add(id);
    try {
      await order().timeout(limit);
    } finally {
      _stopping.remove(id);
    }
  }

  /// Has [id] stand still at the executor.
  ///
  /// With [isHeard] whoever starts an engine knows of the pause and starts none
  /// because of it, so the order that is left is enough while there is none. One
  /// that came only to hear it would say that nothing is left to do, in the place
  /// of "Paused".
  Future<void> _stopThere(String id, {bool isHeard = false}) async {
    // What stands still there needs no word.
    if (_seen[id]?.isAtWork ?? true) {
      await _alone?.leaveOrder(id, LeftOrder.paused);
    }
    final executor = _executor;
    if (executor == null) return;
    if (isHeard && !(_alone?.isThere ?? true)) {
      if (_seen[id] case _Seen(isAtWork: true, :final state)) {
        _onEvent(
          ExecutorEvent(
            id,
            StatePaused(
              PausedBy.order,
              bytes: state.bytes,
              total: state.total,
              isSizeGuess: state.isSizeGuess,
            ),
          ),
        );
      }
    } else {
      await _stop(id, () => executor.pause(id));
    }
    if (await _store.record(id) case final record?) await _keepBytes(record);
  }

  Future<void> _removeThere(String id) async {
    if (_executor == null) return;
    await _removeAt(id);
    await _forgetThere(id);
    _removed.add(id);
  }

  /// Has the executor remove [id], and answers what it says of its film if that
  /// has its name already. That one the executor knows until it is told to
  /// forget it: whoever asks sees to its film first.
  ///
  /// Only what it says now counts. A film that was done before can be gone by
  /// now, and what lies at its place another one's.
  Future<StateDone?> _removeAt(String id) async {
    final before = _seen.remove(id);
    _removed.remove(id);
    try {
      await _stop(id, () => _executor!.remove(id));
    } on Object {
      if (before != null) _seen.putIfAbsent(id, () => before);
      rethrow;
    }
    final state = _seen[id]?.state;
    return state is StateDone ? state : null;
  }

  Future<void> _forgetThere(String id) async {
    final executor = _executor;
    if (executor == null) return;
    await executor.forget(id).timeout(limit);
    _forget(id);
  }

  void _forget(String id) {
    _seen.remove(id);
    _keepList(id, null);
    _cookies.remove(id);
    _siteOf.remove(id);
    _titleOf.remove(id);
    _checked.remove(id);
    ticks.put(id, null);
    // The next one may be near now.
    searches.look();
  }

  // --- What a person asks for, by task id ---

  /// Pauses the download [taskId]. What has arrived is kept.
  Future<void> pauseTask(String taskId) => _pause(taskId);

  /// Answers whether that went well. [isHeard] is [_stopThere]'s.
  Future<bool> _pause(
    String taskId, {
    bool isHeard = false,
  }) => _turn(taskId, 'paused', () async {
    final record = await _store.record(taskId);
    if (record == null) return;
    if (_wishOf(record) != DownloadWish.goesOn) {
      // One that v2's downloader still has is ended there when it becomes ours,
      // and waits then.
      if (DownloadWish.of(record.phase) != DownloadWish.goesOn) return;
      if (_left != null) {
        await _store.setState(taskId, DownloadPhase.paused);
      } else if (_maker case final RunsV2 maker) {
        // There it runs on, so it is stopped now. The row says so first (R17).
        await _store.setState(taskId, DownloadPhase.paused);
        await maker.pauseV2(taskId);
      }
      return;
    }
    _left?.pause(taskId);
    searches
      ..drop(taskId)
      // Debrid has a place free for the next one.
      ..look();
    await _store.setState(taskId, DownloadPhase.paused);
    if (ticks[taskId] case final tick?) {
      ticks.put(taskId, tick.atRest);
    }
    await _stopThere(taskId, isHeard: isHeard);
  });

  /// Goes on with the paused download [taskId]. Answers false when nothing came
  /// of it and the row says no reason, so that the person has to be told.
  Future<bool> resumeTask(String taskId) =>
      _goOnFrom(taskId, DownloadWish.paused);

  /// Starts the failed download [taskId] again, with its own link and its part.
  /// Answers as [resumeTask] does.
  Future<bool> retryTask(String taskId) =>
      _goOnFrom(taskId, DownloadWish.failed);

  /// Has [id] go on if it stands as [from] says, and [isStill] wanted. It is a
  /// part of [press].
  Future<bool> _goOnFrom(
    String id,
    DownloadWish from, {
    bool Function()? isStill,
    _Press? press,
  }) async {
    final own = press ?? _Press();
    bool isWanted() => isStill?.call() ?? true;
    if (await _goOnOnceOurs(id, from, own, isWanted) case final isDone?) {
      return isDone;
    }
    var isDone = false;
    await _turn(id, 'started again', () async {
      final record = await _store.record(id);
      // v2's downloader has it all the same.
      final isOurs = record == null || _wishOf(record) != DownloadWish.notOurs;
      if (record == null || _wishOf(record) != from || !isWanted()) {
        isDone = isOurs;
        return;
      }
      isDone = await _resume(record, own) || await _isNews(record);
    });
    return isDone;
  }

  /// Whether the row of [before] says something else by now.
  Future<bool> _isNews(DownloadRecord before) async {
    final now = await _store.record(before.taskId);
    return now?.phase != before.phase || now?.problem != before.problem;
  }

  /// The same for one that v2's downloader still has: it goes on as soon as it
  /// is ours. That takes ten seconds and more, so its row says at once that it
  /// starts, and what stands in the way of it. Null when it isn't one of these.
  Future<bool?> _goOnOnceOurs(
    String id,
    DownloadWish from,
    _Press press,
    bool Function() isWanted,
  ) async {
    final left = _left;
    if (left == null) return null;
    DownloadRecord? before;
    var isStarting = false;
    await _turn(id, 'started again', () async {
      final record = await _store.record(id);
      if (record == null ||
          _wishOf(record) != DownloadWish.notOurs ||
          DownloadWish.of(record.phase) != from ||
          !isWanted()) {
        return;
      }
      before = record;
      _askedFor.add(id);
      if (from == DownloadWish.failed) {
        await _store.setLink(id, _withFailedTry(record.link!));
      }
      await _store.setState(id, DownloadPhase.starting);
      final problem = await _folderProblemOf(record, press);
      if (problem != null) return _setFailed(id, problem);
      isStarting = true;
    });
    final was = before;
    if (was == null) return null;
    if (!isStarting) return _isNews(was);
    await left.taken();
    var isDone = false;
    await _turn(id, 'started again', () async {
      final record = await _store.record(id);
      if (record == null ||
          DownloadWish.of(record.phase) != DownloadWish.goesOn) {
        // It has come meanwhile, or the person wants something else.
        isDone = true;
        return;
      }
      if (_wishOf(record) != DownloadWish.notOurs &&
          await _attached() != null) {
        if (await _withPlace(record, press) != null) await _matchNow(id);
        isDone = await _isNews(was);
        return;
      }
      await _store.setState(id, was.phase!, problem: was.problem);
    });
    return isDone;
  }

  /// The [link] of one that v2's downloader still has, with the note that a try
  /// has failed. Until now the row's phase has said that, and it matters: the
  /// file that such a one has left at its place isn't its whole film.
  static DownloadLink _withFailedTry(DownloadLink link) => DownloadLink({
    ...link.data,
    if (link.data['v2'] case final Map<String, Object?> v2)
      'v2': {...v2, 'failed': true},
  });

  /// Has [record] go on, and answers whether it does. When something stands in
  /// the way its row says that, and else is as it was.
  Future<bool> _resume(DownloadRecord paused, _Press press) async {
    var record = await _withNewDay(paused);
    final id = record.taskId;
    _askedFor.add(id);
    _checked.remove(id);
    _lookedFor.remove(id);
    // For the one that the person has pressed debrid is asked once more.
    if (!press.isForAll && _isOfDebrid(record.link)) {
      _debridStop = null;
      _isDebridPressed = true;
    }
    // Another try with a link that is dead, or missing, leads nowhere.
    var needsLink = switch (record) {
      _ when SavedLink.read(record.link) == null => true,
      DownloadRecord(phase: DownloadPhase.failed, :final problem) =>
        problem == DownloadProblem.linkExpired ||
            problem == DownloadProblem.debridSignIn ||
            problem == DownloadProblem.debridFetches ||
            problem == DownloadProblem.debridAccount,
      _ => false,
    };
    await _store.setState(id, DownloadPhase.queued);
    await _alone?.leaveOrder(id, null);
    if (await _attached() != null) {
      switch (await _endedThere(id)) {
        case _Ended.saved:
          return true;
        case _Ended.outOfReach:
          return false;
        case _Ended.no:
          break;
        case _Ended.lost:
          await _store.setState(id, DownloadPhase.queued);
      }
      var problem = await _folderProblemOf(record, press);
      if (problem == null) {
        final placed = await _withPlace(record, press, needsLink: needsLink);
        if (placed == null) return false;
        record = placed;
      }
      if (problem == null && !needsLink) {
        // It would fill the drive: a lower one is looked for.
        needsLink = await _roomProblemFor(record) != null;
        if (!needsLink) record = await _withRoomOfToday(record);
      }
      if (problem == null && needsLink) {
        if (_isWithoutLink(record) &&
            (record.phase == DownloadPhase.paused || press.isForAll)) {
          // It goes back to its place in the queue.
          await _goOn(record);
        } else {
          _lookedFor[id] = _Mended(record.receivedBytes ?? 0);
          // With all others nobody has said that this one may get poorer.
          final isOneOfAll = press.isForAll && _isOfDebrid(record.link);
          await _beginSearch(record, isAsked: !isOneOfAll);
        }
        return true;
      }
      if (problem == null) {
        final answer = await _handOver(record);
        // The row says "Queued" already, and the app hands it over when it looks
        // next.
        if (answer.isUnderWay) return true;
        problem = answer.problem;
      }
      if (problem != null) {
        await _setFailed(id, problem);
        return false;
      }
    } else if (_isEngineAway) {
      return true;
    }
    await _store.setState(id, paused.phase!, problem: paused.problem);
    return false;
  }

  /// Why there is no room by now for [record], if nothing of it is there yet and
  /// it has a link and a folder.
  Future<DownloadProblem?> _roomProblemFor(DownloadRecord record) async {
    final link = SavedLink.read(record.link);
    final folder = (await _folderOf(record.file))?.path;
    if (link == null || folder == null || (record.receivedBytes ?? 0) > 0) {
      return null;
    }
    return _roomProblemWith(
      link,
      folder,
      size: record.totalBytes,
      except: record.taskId,
    );
  }

  /// Why [folder] has no room for the film of [link], which had about the [size]
  /// so far. A stream that names no height mostly has smaller ones too, and the
  /// executor chooses by the room: that one only needs some.
  Future<DownloadProblem?> _roomProblemWith(
    SavedLink link,
    String folder, {
    required int? size,
    required String except,
  }) async => size == null
      ? null
      : _roomProblemOf(
          folder,
          link.isStream && link.wish.named == null
              ? 1
              : _leastOf(size, isGuess: link.isStream),
          except: except,
        );

  /// [record] with the room that there is by now, if it is a stream of which
  /// nothing is there yet: its size is chosen by that.
  Future<DownloadRecord> _withRoomOfToday(DownloadRecord record) async {
    final link = SavedLink.read(record.link);
    final folder = (await _folderOf(record.file))?.path;
    if (link == null ||
        !link.isStream ||
        folder == null ||
        (record.receivedBytes ?? 0) > 0) {
      return record;
    }
    final room = await _roomIn(folder, except: record.taskId);
    if (room == link.wish.room) return record;
    final next = link.copyWith(wish: link.wish.within(room));
    await _store.setLink(record.taskId, next.toLink());
    return _withLink(record, next, bytes: record.totalBytes);
  }

  /// Has the folder that [record] goes to made ready, and answers what is in the
  /// way: after a backup it isn't there yet, and the system may want to be asked
  /// for its leave. The executor makes no folder and asks nobody.
  ///
  /// When its own can't be used, as with its card out, the one that new downloads
  /// go to may do: the person can have chosen another since. The same goes for
  /// one whose folder nobody knows. [_withPlace] takes it there.
  ///
  /// What has arrived is lost with that, and the card may only be slow. So one
  /// with something there says first that it can't get at its folder, and goes to
  /// the other one when the person starts it once more.
  Future<DownloadProblem?> _folderProblemOf(
    DownloadRecord record,
    _Press press,
  ) async {
    final own = await _folderOf(record.file);
    final answer = own == null ? null : await _prepared(own, press);
    if (answer != null && !_isOutOfUse(answer)) return _problemOf(answer);
    final other = await _newFolder();
    final isToBeSaid =
        own != null &&
        (record.receivedBytes ?? 0) > 0 &&
        record.problem != DownloadProblem.noPermission;
    if (other == null ||
        isToBeSaid ||
        own != null && p.equals(own.path, other.path)) {
      return answer == null ? null : _problemOf(answer);
    }
    return _problemOf(await _prepared(other, press));
  }

  Future<FolderAnswer> _prepared(NewFolder folder, _Press press) =>
      press.folders[folder.path] ??= _folder.prepare(
        folder.path,
        isUsual: folder.isUsual,
        question: press.question,
      );

  /// Whether nothing can be saved in a folder, however much is deleted there.
  static bool _isOutOfUse(FolderAnswer answer) => switch (answer) {
    FolderAnswer.ready || FolderAnswer.full => false,
    FolderAnswer.notAllowed ||
    FolderAnswer.unwritable ||
    FolderAnswer.gone => true,
  };

  /// [record], once [_folderProblemOf] has nothing against it: at its own place,
  /// or at a new one when its own can't be used. What had arrived at the old one
  /// is fetched again. Null when there is no place for it: its row says why.
  ///
  /// One that [needsLink] gets its new place with that ([_takeLink]), which says
  /// how large the film is.
  Future<DownloadRecord?> _withPlace(
    DownloadRecord record,
    _Press press, {
    bool needsLink = false,
  }) async {
    final own = await _folderOf(record.file);
    if (own != null && !_isOutOfUse(await _prepared(own, press))) return record;
    if (needsLink || SavedLink.read(record.link) == null) {
      if (record.file == null) return record;
      DownloadRecord bare(DownloadPhase? phase) => DownloadRecord(
        taskId: record.taskId,
        title: record.title,
        episode: record.episode,
        createdAtMs: record.createdAtMs,
        key: record.key,
        phase: phase,
        totalBytes: record.totalBytes,
        sideFiles: record.sideFiles,
        link: record.link,
      );
      await _store.save(bare(DownloadPhase.queued));
      // How it stood says whether it waits for its turn.
      return bare(record.phase);
    }
    final (:placed, :problem) = await _saveAtNewPlace(record);
    if (placed == null) await _setFailed(record.taskId, problem);
    return placed;
  }

  /// The folder above `Skystream` that a download to [file] goes into, or null
  /// when this device doesn't have it, or the app can't reach it.
  Future<NewFolder?> _folderOf(DownloadFile? file) async {
    if (file == null) return null;
    final folders = await _files.folders();
    final target = folders.pathOf(file);
    if (target == null) return null;
    final folder = folderAboveSkystream(target);
    if (!folders.canReach(folder)) return null;
    final usual = await _newFolder();
    return (
      path: folder,
      isUsual:
          folders.documents != null ||
          (usual?.isUsual ?? false) && usual?.path == folder,
    );
  }

  static DownloadProblem? _problemOf(FolderAnswer answer) => switch (answer) {
    FolderAnswer.ready => null,
    FolderAnswer.full => DownloadProblem.noSpace,
    FolderAnswer.notAllowed ||
    FolderAnswer.unwritable ||
    FolderAnswer.gone => DownloadProblem.noPermission,
  };

  /// How a start is answered that [problem] stood in the way of.
  static DownloadStart _refusalFor(DownloadProblem? problem) =>
      switch (problem) {
        DownloadProblem.noSpace => DownloadStart.noSpace,
        DownloadProblem.noPermission => DownloadStart.noPermission,
        _ => DownloadStart.failed,
      };

  /// Whether the executor has come to the end of [id] while its row says
  /// something else: a kill came in between, or its card was out. An order now
  /// would fetch the whole film again, so the row is matched first.
  Future<_Ended> _endedThere(String id) async {
    if (_seen[id]?.state is! StateDone) return _Ended.no;
    await _matchNow(id);
    if (_seen[id]?.state is StateDone) return _Ended.outOfReach;
    return (await _store.record(id))?.phase == DownloadPhase.done
        ? _Ended.saved
        : _Ended.lost;
  }

  /// Pauses everything that is to go on. The newest go first: else each one that
  /// stops would let the next one start.
  ///
  /// Every one that isn't finished is asked, also one that is paused as far as
  /// its row says: a [resumeAll] may be about to start it.
  Future<void> pauseAll() => _pauseAll();

  /// Answers whether every one was paused. [isHeard] is [_stopThere]'s.
  Future<bool> _pauseAll({bool isHeard = false}) async {
    _allOrders++;
    var isWhole = true;
    final areRead = await _forAll(
      'paused',
      (row) => switch (DownloadWish.of(row.phase)) {
        DownloadWish.goesOn ||
        DownloadWish.paused ||
        DownloadWish.failed => true,
        _ => false,
      },
      newestFirst: true,
      withV2s: _maker is RunsV2,
      (row) async {
        if (!await _pause(row.taskId, isHeard: isHeard)) isWhole = false;
      },
    );
    return areRead && isWhole;
  }

  /// Goes on with everything that [isForResumeAll]. Answers how many came to
  /// nothing, as [resumeTask] says it.
  Future<int> resumeAll() async {
    final order = ++_allOrders;
    bool isStill() => _allOrders == order;
    _debridStop = null;
    final press = _Press(isForAll: true);
    var failed = 0;
    // The oldest comes first, also of those that need a link.
    await searches.adding(
      () => _forAll(
        'started again',
        (row) => isForResumeAll(row.phase, row.problem),
        (row) async {
          final from = DownloadWish.of(row.phase);
          final isDone = await _goOnFrom(
            row.taskId,
            from,
            isStill: isStill,
            press: press,
          );
          if (!isDone) failed++;
        },
      ),
    );
    return failed;
  }

  /// Gives [order] for each row that [isMeant], and answers whether it could read
  /// them.
  Future<bool> _forAll(
    String what,
    bool Function(DownloadRow row) isMeant,
    Future<void> Function(DownloadRow row) order, {
    bool newestFirst = false,
    bool withV2s = false,
  }) async {
    try {
      // Those that v2's downloader still has can be told too, where they become
      // ours.
      final all = _left == null && !withV2s
          ? await _ourRows()
          : await _store.watchList().first;
      final rows = all.where(isMeant).toList()
        ..sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
      await Future.wait([
        for (final row in newestFirst ? rows.reversed : rows) order(row),
      ]);
      return true;
    } on Object catch (error) {
      _note('not all were $what', error);
      return false;
    }
  }

  /// Removes the downloads of [taskIds] with their files, whatever they are
  /// doing. Whoever calls it has asked the person.
  ///
  /// With [entryOnly] the files stay where they are ([SavedRemoval.removeRowsOnly]):
  /// for those that this was refused before, and those whose file is gone or out
  /// of reach.
  Future<Removal> remove(
    Iterable<String> taskIds, {
    bool entryOnly = false,
  }) async {
    final ids = taskIds.toSet();
    _askedToGo.addAll(ids);
    ids.forEach(searches.drop);
    searches.look();
    // At once, whatever is being done with them: no list shows them from now on.
    if (!entryOnly) await _store.markRemoving(ids);
    final gone = <String>{};
    await Future.wait([
      for (final id in ids)
        _turn(id, 'removed', () async {
          final isGone = entryOnly
              ? await _removeEntry(id)
              : await _removeWhole(id);
          if (isGone) gone.add(id);
        }),
    ]);
    await _tidy();
    return (gone: gone, refused: ids.difference(gone));
  }

  Future<bool> _removeWhole(String id) async {
    // A step before this one may have saved the row anew, without the mark.
    await _store.markRemoving([id]);
    return _finishRemoval(id);
  }

  /// Takes the row of [id], which is marked, to its end, and answers whether it
  /// is gone. A kill anywhere in it leaves the mark, and the next match does it
  /// again.
  ///
  /// So does an engine that can't be had: for the person it is gone then too, and
  /// the next look finishes it. Until then a word is left for the engine.
  Future<bool> _finishRemoval(String id) async {
    final row = (await _store.removing())
        .where((row) => row.taskId == id)
        .firstOrNull;
    if (row == null) return true;
    await _endSubtitles(id);
    final isCutOff = _isCutOff(row), hasPart = _isAtExecutor(row);
    // If it has to stay, nobody wants it to go on.
    if (hasPart && DownloadWish.of(row.phase) == DownloadWish.goesOn) {
      await _store.setState(id, DownloadPhase.paused);
    }
    // One that never had a link was never there, and waits for no engine.
    final wasNeverThere = !_seen.containsKey(id) && _needsFirst(row.link);
    // The row of one that a kill has kept from being forgotten there says "done".
    if (!wasNeverThere && (hasPart || isCutOff || _seen.containsKey(id))) {
      if (hasPart) await _alone?.leaveOrder(id, LeftOrder.cancelled);
      if (await _attached() != null) {
        try {
          // It can have come to its end in that very moment, or before a kill.
          if (await _removeAt(id) case final film?) {
            await _keepFilm(id, film);
            await _forgetThere(id);
          }
          _removed.add(id);
        } on ExecutorAway {
          _onAway();
          // A film that is done is the app's to delete.
          if (hasPart) return true;
        } on Object catch (error) {
          _note('one was not removed', error);
          await _store.unmark([id]);
          // The Cancel goes first, or it would win. And the film only stands
          // still there: for the next engine it would go on.
          await _alone?.leaveOrder(id, null);
          if (hasPart) await _alone?.leaveOrder(id, LeftOrder.paused);
          return false;
        }
      } else if (hasPart && _isEngineAway) {
        return true;
      }
    }
    final removal = await _removal.remove([id], isLate: isCutOff);
    final isGone = removal.gone.contains(id);
    _forget(id);
    if (isGone) {
      _hasRemoved = true;
      _dropLeft(id);
    }
    return isGone;
  }

  /// Writes into the row of [id], which is being removed, where its [film] is, as
  /// the executor says. The row only knew where it goes to, without the ending.
  ///
  /// Only the executor can know that. What else lies at that place is somebody
  /// else's, however new it is: another copy of the app and another computer use
  /// the same folder and give the same names. If in doubt a film is left behind.
  Future<void> _keepFilm(String id, StateDone film) async {
    final documents = (await _files.folders()).documents;
    await _store.finish(
      id,
      file: DownloadFile.at(film.path, documents: documents),
      atMs: _now().millisecondsSinceEpoch,
      bytes: film.bytes!,
    );
  }

  Future<bool> _removeEntry(String id) async {
    await _endSubtitles(id);
    final record = await _store.record(id);
    if (record != null &&
        _wishOf(record) != DownloadWish.done &&
        _wishOf(record) != DownloadWish.notOurs &&
        await _leftAndAttached(id)) {
      try {
        await _removeAt(id);
        await _forgetThere(id);
        _removed.add(id);
      } on Object catch (error) {
        // This is the way out where nothing else works, so the row goes all the
        // same. The next match finds one without a row, and removes it.
        _note('one was not removed at the executor', error);
      }
    }
    final isGone = (await _removal.removeRowsOnly([id])).gone.contains(id);
    if (isGone) {
      _hasRemoved = true;
      _forget(id);
      _dropLeft(id);
    }
    return isGone;
  }

  Future<bool> _leftAndAttached(String id) async {
    await _alone?.leaveOrder(id, LeftOrder.cancelled);
    return await _attached() != null;
  }

  /// Nobody needs any more what v2 had left of [id]. Not waited for: it can be
  /// on its way just now.
  void _dropLeft(String id) {
    if (_left case final left?) unawaited(left.drop(id));
  }

  /// Does [action] when the turn of [id] comes, and answers whether that went
  /// well. It never throws.
  Future<bool> _turn(String id, String what, Future<void> Function() action) =>
      _turns.run(id, () async {
        try {
          await action();
          return true;
        } on Object catch (error) {
          _note('one was not $what', error);
          return false;
        }
      });

  // --- Contract 2 ---

  @override
  Stream<Map<DownloadId, DownloadState>> watchTitle(MultimediaItem item) =>
      Stream.multi(
        (out) => unawaited(
          TitleWatch(
            item: item,
            out: out,
            store: _store,
            files: _files,
            ticks: ticks,
            onFound: (found) {
              for (final MapEntry(key: id, value: row) in found.entries) {
                _found[id] = row.taskId;
              }
            },
            onShown: (rows) => unawaited(_onTitleShown(rows)),
          ).start(),
        ),
      );

  /// The page of the title with [rows] shows.
  Future<void> _onTitleShown(List<DownloadRow> rows) async {
    if (_isClosed || !goesOnByItself || rows.isEmpty) return;
    final wishes = {for (final row in rows) DownloadWish.of(row.phase)};
    if (wishes.contains(DownloadWish.goesOn)) {
      await _lookAfter();
    } else if (wishes.contains(DownloadWish.paused) ||
        wishes.contains(DownloadWish.failed)) {
      // They can be v2's, which has to be taken over before one goes on.
      await _prepare();
      if (_maker?.isForPaused ?? false) await _lookAfter();
    }
    try {
      final own = {for (final row in rows) row.taskId};
      for (final id in await _store.finishedWithLink()) {
        if (own.contains(id)) await _tryAgain(id);
      }
    } on Object catch (error) {
      _note('missing subtitles were not looked for', error);
    }
  }

  @override
  Future<DownloadCheck> check(StreamResult link, {required CallScope scope}) {
    const cancelled = DownloadCheck(problem: DownloadProblem.other);
    if (scope.isCancelled) return Future.value(cancelled);
    return Future.any([
      _checkNow(link, scope),
      scope.whenCancelled.then((_) => cancelled),
    ]);
  }

  @override
  Future<DownloadCheck?> look(
    StreamResult link, {
    required CallScope scope,
  }) async {
    final address = webAddressOf(link);
    if (scope.isCancelled ||
        address == null ||
        isMadeWhenAsked(link) ||
        _isInCompany(link)) {
      return null;
    }
    // Begun before the site is marked: its own line is no company for it.
    final asking = _checkNow(link, scope, quietly: true);
    final site = _sites.siteOf(address);
    _lookedAt[site] = _now();
    try {
      return await Future.any([asking, scope.whenCancelled.then((_) => null)]);
    } finally {
      _lookedAt[site] = _now();
    }
  }

  /// When each site was last asked by a [look].
  final Map<String, DateTime> _lookedAt = {};

  /// Whether the site of [link] may still count the line of a [look] at another one:
  /// what it refuses then is no verdict.
  bool _hasJustLooked(StreamResult link) {
    final address = webAddressOf(link);
    if (address == null) return false;
    final now = _now();
    _lookedAt.removeWhere(
      (_, at) =>
          now.difference(at).abs() >= const EngineLimits().companyLingers,
    );
    return _lookedAt.containsKey(_sites.siteOf(address));
  }

  Future<DownloadCheck> _checkNow(
    StreamResult link,
    CallScope scope, {
    bool quietly = false,
  }) async {
    final inCompany = _isInCompany(link) || _hasJustLooked(link);
    try {
      final folder = await _newFolder();
      final LinkAnswer(:problem, :bytes, :isStream, :wantsCheck) = await _check
          .ask(
            link,
            inCompany: inCompany,
            room: await _roomIn(folder?.path),
            quietly: quietly,
            scope: scope,
          );
      isStream ? _streams.add(link.url) : _streams.remove(link.url);
      final hasLostFolder = (await _files.folders()).hasLostChosen;
      return DownloadCheck(
        // Nothing is written for a check, and the person isn't asked for the
        // system's leave: whether the folder can be used is for the start.
        problem:
            problem ??
            (folder == null || bytes == null
                ? null
                : await _roomProblemOf(
                    folder.path,
                    _leastOf(bytes, isGuess: isStream),
                  )),
        bytes: bytes,
        isSizeGuess: isStream && bytes != null,
        folder: folder == null || folder.isUsual ? null : folder.path,
        hasLostFolder: hasLostFolder,
        wantsCheck: wantsCheck,
      );
    } on Object catch (error) {
      _note('a link was not checked', error);
      return const DownloadCheck(problem: DownloadProblem.other);
    }
  }

  /// Whether a film from the site of [link] is starting or running.
  bool _isInCompany(StreamResult link) {
    final address = webAddressOf(link);
    if (address == null) return false;
    final site = _sites.siteOf(address);
    return _seen.entries.any(
      (entry) =>
          _siteOf[entry.key] == site &&
          (entry.value.state is StateStarting ||
              entry.value.state is StateRunning),
    );
  }

  @override
  Future<DownloadStart> start(DownloadRequest request) {
    final id = DownloadId.of(request.item, request.episode);
    return _starts.run(id, () async {
      try {
        while (_leaving[id] != null) {
          await _leaving[id];
        }
        final answer = await _start(id, request);
        if (answer == DownloadStart.started) {
          _onStarted?.call();
          await _forgetLostFolder();
        }
        return answer;
      } on Object catch (error) {
        _note('one was not started', error);
        return DownloadStart.failed;
      }
    });
  }

  /// The person was told where films go now ([DownloadCheck.hasLostFolder]), and
  /// once is enough: from now on the usual folder is simply the one.
  Future<void> _forgetLostFolder() async {
    try {
      if ((await _files.folders()).hasLostChosen) await _dropChosen?.call();
    } on Object catch (error) {
      _note('an old folder was not forgotten', error);
    }
  }

  Future<DownloadStart> _start(DownloadId id, DownloadRequest request) async {
    final DownloadRequest(:item, :episode, :link) = request;
    // Debrid takes magnets alone. The address of a torrent's file would be saved
    // as if it were the film, and can hold a person's key.
    if (link != null && isTorrentLink(link) && !isMagnet(link)) {
      return DownloadStart.failed;
    }
    final rows = [
      for (final row in await _store.rowsOf(id.title))
        if (row.phase != null) row,
    ];
    final listed = item.episodes ?? const <Episode>[];
    final entry = id.episode == null ? null : episode ?? listed.singleOrNull;
    final key = (title: id.title, episode: id.episode);
    DownloadRow? gone;
    for (
      var row = downloadRowFor(rows, key, entry);
      row != null;
      row = downloadRowFor(rows, key, entry)
    ) {
      if (row.phase != DownloadPhase.done) {
        final taskId = row.taskId;
        await _untilOurs(taskId);
        return _turns.run(taskId, () => _startAgain(taskId, request));
      }
      final file = row.file;
      final look = file == null ? null : (await _files.look([file]))[file];
      if (file != null && look is! FileGone) return DownloadStart.alreadyThere;
      gone ??= row;
      rows.remove(row);
    }
    if (gone == null) return _startNew(request);
    final taskId = gone.taskId;
    return _turns.run(taskId, () => _startAgain(taskId, request));
  }

  /// Starts the download that has the row [taskId] already.
  Future<DownloadStart> _startAgain(
    String taskId,
    DownloadRequest request,
  ) async {
    final record = await _store.record(taskId);
    if (record == null) return _startNew(request);
    switch (_wishOf(record)) {
      case DownloadWish.goesOn:
        return DownloadStart.alreadyThere;
      case DownloadWish.notOurs:
        // v2's downloader has it still, and nothing is fetched beside it.
        return DownloadWish.of(record.phase) == DownloadWish.goesOn
            ? DownloadStart.alreadyThere
            : DownloadStart.failed;
      case DownloadWish.paused when SavedLink.read(record.link) != null:
        return _goOnAsStarted(record);
      case DownloadWish.paused || DownloadWish.failed:
        final link = request.link;
        // One that has lost its own link takes this one.
        if (link != null) {
          final rested = await _atRest(record);
          return isTorrentLink(link)
              ? _startNew(request, instead: rested)
              : _startWithNewLink(rested, link, request);
        }
        if (SavedLink.read(record.link) != null) return _goOnAsStarted(record);
        final pattern = LinkPattern.of(request.like!).toLink();
        await _store.setLink(taskId, pattern);
        return _goOnAsStarted((await _store.record(taskId))!);
      case DownloadWish.done:
        // The same row, from the start. Only an id that can name no part makes a
        // new one.
        return _startNew(request, instead: await _atRest(record));
      case DownloadWish.removed || DownloadWish.none:
        return DownloadStart.failed;
    }
  }

  /// Has [record] go on that somebody has started once more, with what it has.
  Future<DownloadStart> _goOnAsStarted(DownloadRecord record) async {
    if (await _resume(record, _Press())) return DownloadStart.started;
    return _refusalFor((await _store.record(record.taskId))?.problem);
  }

  /// The row of [record] once nothing brings subtitles of its link any more:
  /// else these would be written over the list of the next one.
  Future<DownloadRecord> _atRest(DownloadRecord record) async {
    await _endSubtitles(record.taskId);
    return await _store.record(record.taskId) ?? record;
  }

  /// A failed one with the link [chosen] of [request], which the person has just
  /// picked. Its part stays: the executor compares.
  Future<DownloadStart> _startWithNewLink(
    DownloadRecord record,
    StreamResult chosen,
    DownloadRequest request,
  ) async {
    await _sites.ready();
    final folder = await _folderOf(record.file);
    final there = record.receivedBytes ?? 0;
    final taken = await _linkOf(
      chosen,
      bytes: request.bytes,
      sideFilesOf: record,
      folder: folder?.path,
      isJustChosen: true,
      isStream: _streams.contains(chosen.url),
      // Only a stream's part ties it to what was chosen before.
      choice: switch (SavedLink.read(record.link)) {
        final old? when old.isStream && there > 0 => old.wishFor(
          hasPart: true,
          room: await _roomIn(
            folder?.path,
            there: there,
            except: record.taskId,
          ),
          size: record.totalBytes,
        ),
        _ => null,
      },
      there: there,
      except: record.taskId,
    );
    if (taken == null) return DownloadStart.failed;
    if (folder == null) return _startNew(request, instead: record);
    final (:link, :list) = taken;
    final refusal = await _refusalOf(
      folder,
      size: switch (request.bytes) {
        final bytes? => _leastOf(bytes, isGuess: link.isStream),
        null => null,
      },
      there: there,
      except: record.taskId,
    );
    if (refusal == DownloadStart.noPermission) {
      // The person can have chosen another folder since.
      final other = await _newFolder();
      if (other != null && !p.equals(other.path, folder.path)) {
        return _startNew(request, instead: record);
      }
    }
    if (refusal != null) return refusal;
    if (await _attached() == null) return DownloadStart.failed;
    switch (await _endedThere(record.taskId)) {
      case _Ended.saved:
        return DownloadStart.alreadyThere;
      case _Ended.outOfReach:
        return DownloadStart.noPermission;
      case _Ended.no || _Ended.lost:
        break;
    }
    final next = _withLink(
      record,
      link,
      bytes: request.bytes,
      // Next asks the add-on that this link is from, not the one before.
      title: record.title.withStreamAddon(request.item.streamAddonUrl),
    );
    _keepList(record.taskId, list);
    return _saveAndHandOver(next, before: record);
  }

  /// A new download, or one with nothing left but the row [instead], which it
  /// takes the place of.
  Future<DownloadStart> _startNew(
    DownloadRequest request, {
    DownloadRecord? instead,
  }) async {
    if (_maker == null) return DownloadStart.failed;
    final DownloadRequest(:item, :episode) = request;
    final torrent = switch (request.link) {
      final link? when isTorrentLink(link) => link,
      _ => null,
    };
    final chosen = torrent == null ? request.link : null;
    // What is known of the pattern's size says nothing of this one's.
    final bytes = chosen == null ? null : request.bytes;
    await _sites.ready();
    final folder = await _newFolder();
    final taken = chosen == null
        ? null
        : await _linkOf(
            chosen,
            bytes: bytes,
            sideFilesOf: instead,
            folder: folder?.path,
            isStream: _streams.contains(chosen.url),
          );
    final link = torrent != null
        ? _linkOnceFetched(torrent)
        : chosen == null
        ? LinkPattern.of(request.like!).toLink()
        : taken?.link.toLink();
    if (link == null || folder == null) return DownloadStart.failed;
    final refusal = await _refusalOf(
      folder,
      size: bytes == null
          ? null
          : _leastOf(bytes, isGuess: taken?.link.isStream ?? false),
    );
    if (refusal != null) return refusal;
    // Before the row: a kill in between then finds an executor that has run
    // here, and the row goes on ([_keepBackupStill]).
    if (await _attached() == null) return DownloadStart.failed;

    final isSameRow = instead != null && isDownloadId(instead.taskId);
    final id = isSameRow ? instead.taskId : _newId();
    final documents = (await _files.folders()).documents;
    final listed = item.episodes ?? const <Episode>[];
    final downloadId = DownloadId.of(item, episode);
    final key = (title: downloadId.title, episode: downloadId.episode);
    Future<DownloadStart> go() async {
      final record = await _places.choose(
        item: item,
        episode: episode,
        key: key,
        folder: folder.path,
        rows: () async => [
          for (final row in await _store.watchList().first)
            if (row.taskId != id) row,
        ],
        pathOf: (file) => file.fullPath(documents: documents),
        use: (place) async {
          if (place == null) return null;
          final record = DownloadRecord.of(
            taskId: id,
            item: item,
            episode: key.episode == null
                ? null
                : episode ?? listed.singleOrNull,
            createdAtMs: _madeAt(),
            key: key,
            phase: DownloadPhase.queued,
            file: DownloadFile.at(place, documents: documents),
            totalBytes: bytes,
            sideFiles: instead?.sideFiles ?? const [],
            link: link,
          );
          await _store.save(record);
          return record;
        },
      );
      if (record == null) {
        return documents == null
            ? DownloadStart.noPermission
            : DownloadStart.failed;
      }
      _keepList(id, taken?.list);
      final answer = await _tell(record, before: isSameRow ? instead : null);
      if (answer == DownloadStart.started && instead != null && !isSameRow) {
        await _store.remove(instead.taskId);
      }
      return answer;
    }

    // The row's own turn: a match that finds it before the executor has it would
    // hand it over as well.
    return isSameRow ? go() : _turns.run(id, go);
  }

  /// What stands in the row while debrid fetches the [torrent] that the person
  /// has picked.
  DownloadLink _linkOnceFetched(StreamResult torrent) => DebridFetch.on(
    LinkPattern.of(torrent).toLink(),
    DebridFetch(
      sinceMs: _now().millisecondsSinceEpoch,
      torrent: torrent,
      isChosen: true,
    ),
  );

  Future<DownloadStart> _saveAndHandOver(
    DownloadRecord record, {
    required DownloadRecord before,
  }) async {
    await _store.save(record);
    return _tell(record, before: before);
  }

  /// Tells the executor of [record], whose row was just written. When it doesn't
  /// take it, the row is as it was [before], and gone if it is new.
  Future<DownloadStart> _tell(
    DownloadRecord record, {
    required DownloadRecord? before,
  }) async {
    final id = record.taskId;
    _askedFor.add(id);
    _checked.remove(id);
    _lookedFor.remove(id);
    // What another link had brought.
    ticks.put(id, null);
    // Debrid has just made it, or says that it fetches it: so it gives links.
    if (SavedLink.read(record.link)?.madeFrom != null ||
        (DebridFetch.read(record.link)?.isChosen ?? false)) {
      unawaited(debridIsBack());
    }
    if (_isWithoutLink(record)) {
      await _queueForLink(record);
      return DownloadStart.started;
    }
    final answer = await _handOver(record);
    if (answer.isUnderWay) {
      unawaited(_fetchSubtitles(id));
      return DownloadStart.started;
    }
    // It belongs to the link that goes with this.
    _keepList(id, null);
    before == null ? await _store.remove(id) : await _store.save(before);
    return _refusalFor(answer.problem);
  }

  /// What stands in the way of a film of [size] bytes in [folder], of which
  /// [there] are there, or null when nothing does. It asks the person for the
  /// system's leave when that is missing.
  Future<DownloadStart?> _refusalOf(
    NewFolder folder, {
    required int? size,
    int there = 0,
    String? except,
  }) async {
    final trouble = _problemOf(
      await _folder.prepare(folder.path, isUsual: folder.isUsual),
    );
    if (trouble != null) return _refusalFor(trouble);
    if (size == null) return null;
    final problem = await _roomProblemOf(
      folder.path,
      size,
      there: there,
      except: except,
    );
    return switch (problem) {
      null => null,
      DownloadProblem.noSpace => DownloadStart.noSpace,
      _ => DownloadStart.failed,
    };
  }

  /// Why the drive of [folder] can't take a film of [size] bytes, of which
  /// [there] are there: it can't hold a file of that size, or has no room beside
  /// what the others that go on by themselves still need. Null when it can, and
  /// when the drive doesn't say.
  Future<DownloadProblem?> _roomProblemOf(
    String folder,
    int size, {
    int there = 0,
    String? except,
  }) async {
    final room = await _space.at(folder);
    if (!canHold(size, room: room)) return DownloadProblem.tooLarge;
    final hasRoom = hasRoomFor(
      math.max(0, size - there),
      room: room,
      promised: await _promisedIn(folder, except: except),
    );
    return hasRoom ? null : DownloadProblem.noSpace;
  }

  /// How many bytes a film may have in [folder], of which [there] are there, or
  /// null when nobody knows. What others still need counts in full here: a film
  /// that is chosen too small is a smaller harm than one that finds no room after
  /// hours.
  Future<int?> _roomIn(String? folder, {int there = 0, String? except}) async {
    if (folder == null) return null;
    final (:free, :largestFile) = await _space.at(folder);
    if (free == null) return largestFile;
    final promised = await _promisedIn(folder, except: except, isWhole: true);
    final room = math.max(0, there + free - kRoomToSpare - promised);
    return largestFile == null ? room : math.min(room, largestFile);
  }

  /// The same for the film of [record], whose link is looked for.
  Future<int?> _roomForLink(DownloadRecord record) async => _roomIn(
    (await _folderOf(record.file) ?? await _newFolder())?.path,
    there: record.receivedBytes ?? 0,
    except: record.taskId,
  );

  /// What the downloads that go on by themselves still need in [folder]: at
  /// least, or with [isWhole] as much as they have said.
  Future<int> _promisedIn(
    String folder, {
    String? except,
    bool isWhole = false,
  }) async {
    final folders = await _files.folders();
    var bytes = 0;
    for (final row in await _ourRows()) {
      if (row.taskId == except ||
          DownloadWish.of(row.phase) != DownloadWish.goesOn) {
        continue;
      }
      final path = row.file == null ? null : folders.pathOf(row.file!);
      if (path == null || !p.equals(folderAboveSkystream(path), folder)) {
        continue;
      }
      final tick = ticks[row.taskId];
      final total = _leastOf(
        tick?.total ?? row.totalBytes ?? 0,
        isGuess: !isWhole && isSizeGuessOf(row, tick),
      );
      bytes += math.max(0, total - (tick?.bytes ?? row.receivedBytes ?? 0));
    }
    return bytes;
  }

  /// How much room a film of [bytes] takes at least. Nobody is turned away for a
  /// guess that can be twice as much as it is.
  static int _leastOf(int bytes, {required bool isGuess}) =>
      isGuess ? bytes ~/ 2 : bytes;

  /// What the row keeps of [link], a film of so many [bytes], with the subtitles
  /// that aren't among those of [sideFilesOf] already, in the [folder] that the
  /// film goes to. The text beside it is that of a list that stands nowhere, and
  /// goes along with the order. With [except] the film is that row's, of which
  /// [there] bytes are there.
  ///
  /// [isStream] is what a check has found. When none has, the executor finds it
  /// out, and the row hears of it with the first number ([_setSize]). [choice]
  /// is that of the link before, when there was one.
  Future<({SavedLink link, String? list})?> _linkOf(
    StreamResult link, {
    required int? bytes,
    DownloadRecord? sideFilesOf,
    String? folder,
    bool isJustChosen = false,
    bool isStream = false,
    StreamWish? choice,
    int there = 0,
    String? except,
  }) async {
    final madeUp = isMadeUp(link) ? await readMadeUp(link) : null;
    final address = madeUp?.first ?? webAddressOf(link);
    if (address == null) return null;
    final folders = await _files.folders();
    final beside = {
      for (final DownloadSideFile(:file, :label, :lang)
          in sideFilesOf?.sideFiles ?? const <DownloadSideFile>[])
        if (folders.pathOf(file) case final path?
            when folder != null && p.isWithin(folder, path))
          (label, lang),
    };
    final saved = SavedLink.of(
      link,
      siteOf: _sites.siteOf,
      checkCookies: {..._sites.cookiesFor(address).keys},
      bytes: bytes,
      subtitles: [
        for (final subtitle in _subtitlesOf(link.subtitles))
          if (!beside.contains((subtitle.label, subtitle.lang))) subtitle,
      ],
      isJustChosen: isJustChosen,
      isStream: isStream,
      madeUp: madeUp,
      choice:
          choice ??
          (await _choice()).within(
            await _roomIn(folder, there: there, except: except),
          ),
    );
    return saved == null ? null : (link: saved, list: madeUp?.text);
  }

  /// Keeps the text of the list behind [id]'s link until the executor has it, and
  /// its subtitles were looked for.
  void _keepList(String id, String? list) {
    for (final lists in [_lists, _listsOfTracks]) {
      list == null ? lists.remove(id) : lists[id] = list;
    }
  }

  /// [record] with another [link], and at another [place] when one is given:
  /// nothing of its film is there then.
  static DownloadRecord _withLink(
    DownloadRecord record,
    SavedLink link, {
    required int? bytes,
    DownloadTitle? title,
    DownloadFile? place,
  }) => DownloadRecord(
    taskId: record.taskId,
    title: title ?? record.title,
    episode: record.episode,
    createdAtMs: record.createdAtMs,
    key: record.key,
    phase: DownloadPhase.queued,
    file: place ?? record.file,
    totalBytes: bytes,
    receivedBytes: place == null ? record.receivedBytes : null,
    sideFiles: record.sideFiles,
    link: link.toLink(),
  );

  @override
  Future<void> pause(DownloadId id) => _withTask(id, pauseTask);

  @override
  Future<void> resume(DownloadId id) => _withTask(id, resumeTask);

  @override
  Future<void> retry(DownloadId id) => _withTask(id, retryTask);

  @override
  Future<void> cancel(DownloadId id) => _leave(id, isDone: false);

  @override
  Future<bool> delete(DownloadId id, {bool entryOnly = false}) =>
      _leave(id, isDone: true, entryOnly: entryOnly);

  /// Removes the download of [id], if it is finished as [isDone] says. A start
  /// of the same id waits until that is over.
  Future<bool> _leave(
    DownloadId id, {
    required bool isDone,
    bool entryOnly = false,
  }) async {
    final over = Completer<void>();
    final before = _leaving[id];
    _leaving[id] = over.future;
    try {
      await before;
      final row = await _rowOf(id);
      if (row == null || (row.phase == DownloadPhase.done) != isDone) {
        return false;
      }
      final removal = await remove([row.taskId], entryOnly: entryOnly);
      return removal.gone.isNotEmpty;
    } on Object catch (error) {
      _note('one was not removed', error);
      return false;
    } finally {
      if (identical(_leaving[id], over.future)) unawaited(_leaving.remove(id));
      over.complete();
    }
  }

  Future<void> _withTask(
    DownloadId id,
    Future<void> Function(String taskId) order,
  ) async {
    try {
      if (await _rowOf(id) case final row?) await order(row.taskId);
    } on Object catch (error) {
      _note('an order came to nothing', error);
    }
  }

  /// The row that [id] means: the one the page was told of, else the one that
  /// has this very id.
  Future<DownloadRow?> _rowOf(DownloadId id) async {
    final rows = [
      for (final row in await _store.rowsOf(id.title))
        if (row.phase != null) row,
    ];
    final told = _found[id];
    final DownloadKey key = (title: id.title, episode: id.episode);
    return rows.where((row) => row.taskId == told).firstOrNull ??
        downloadRowFor(rows, key);
  }

  @override
  Future<DownloadedCopy?> copyOf(MultimediaItem item, [Episode? episode]) =>
      _copies.copyOf(item, episode);

  @override
  Future<SavedTitle?> savedTitle(TitleTarget target) => _copies.titleOf(target);

  // --- Subtitles ---

  /// Asks once more in this run for the subtitles that [id] still misses.
  Future<void> _tryAgain(String id) async {
    if (_triedAgain.add(id)) await _fetchSubtitles(id);
  }

  /// Fetches the subtitles that [id] still misses. It holds nothing up, and
  /// fails nothing.
  Future<void> _fetchSubtitles(String id) async {
    if (_isClosed) return;
    if (_fetching.containsKey(id)) {
      _fetchAgain.add(id);
      return;
    }
    final cancel = CancelToken();
    final over = Completer<void>();
    _fetching[id] = (cancel: cancel, over: over.future);
    StreamTracks? tracks;
    try {
      final record = await _store.record(id);
      var link = SavedLink.read(record?.link);
      if (record == null || link == null) return;
      final isDone = record.phase == DownloadPhase.done;
      if (link.needsLists) {
        tracks = await _streamSubtitles.open(
          link,
          text: _listsOfTracks.remove(id),
          cancel: cancel,
        );
        if (tracks != null && !link.knowsTracks) {
          link = await _noteTracks(record, link, tracks);
          if (link == null) return;
        }
      }
      if (link.subtitles.isEmpty && !isDone) return;
      final path = switch (record.file) {
        final file? => (await _files.folders()).pathOf(file),
        null => null,
      };
      if (path == null) return;
      final home = link.address;
      final missing = await (await _sideFiles()).fetch(
        link.subtitles,
        beside: isDone ? p.withoutExtension(path) : path,
        headers: link.headers,
        isHome: (address) => _sites.isHome(home, address),
        others: record.sideFiles,
        readTrack: tracks?.read,
        cancel: cancel,
        note: (wanted, file) => _links.run(
          id,
          () => _store.addSideFile(
            id,
            file,
            link: (link) => _withSubtitles(
              link,
              (subtitles) => [
                for (final other in subtitles)
                  other.url == wanted.url ? wanted : other,
              ],
            ),
          ),
        ),
      );
      await _links.run(id, () async {
        // Whoever ended it may have written another link.
        if (cancel.isCancelled) return;
        final now = await _store.record(id);
        if (now?.link == null) return;
        final left = _withSubtitles(now!.link, (_) => missing);
        await _store.setLink(
          id,
          now.phase == DownloadPhase.done
              // Its list isn't read again for what it may name.
              ? SavedLink.read(left)?.copyWith(knowsTracks: true).left?.toLink()
              : left,
        );
      });
    } on Object catch (error) {
      _note('subtitles were not saved', error);
    } finally {
      unawaited(tracks?.close());
      _fetching.remove(id);
      over.complete();
      // Whoever has cancelled it asks anew when there is something to fetch.
      if (_fetchAgain.remove(id) && !cancel.isCancelled) {
        unawaited(_fetchSubtitles(id));
      }
    }
  }

  /// Notes in the row that its [link] also has [tracks] to be saved, and answers
  /// what it is then. Null when another link has taken its place meanwhile.
  Future<SavedLink?> _noteTracks(
    DownloadRecord record,
    SavedLink link,
    StreamTracks tracks,
  ) async {
    final there = {for (final it in record.sideFiles) (it.label, it.lang)};
    SavedLink? next;
    await _links.run(record.taskId, () async {
      final now = SavedLink.read((await _store.record(record.taskId))?.link);
      if (now == null || now.address != link.address) return;
      final noted = now.copyWith(
        subtitles: [
          ...now.subtitles,
          for (final it in tracks.wanted)
            if (!there.contains((it.label, it.lang))) it,
        ],
        knowsTracks: true,
      );
      await _store.setLink(record.taskId, noted.toLink());
      next = noted;
    });
    return next;
  }

  static DownloadLink? _withSubtitles(
    DownloadLink? link,
    List<WantedSubtitle> Function(List<WantedSubtitle> subtitles) change,
  ) => switch (SavedLink.read(link)) {
    final saved? => saved.copyWith(subtitles: change(saved.subtitles)).toLink(),
    null => link,
  };

  /// Stops fetching the subtitles of [id], and ends when none is being written.
  Future<void> _endSubtitles(String id) async {
    final fetch = _fetching[id];
    if (fetch == null) return;
    fetch.cancel.cancel();
    await fetch.over.timeout(limit, onTimeout: () {});
  }

  // --- Internals ---

  /// A task id that was never used before. Library keeps the id of one that was
  /// removed hidden for as long as the app runs, so a film that is downloaded
  /// anew needs another.
  String _newId() {
    final random = math.Random.secure();
    final time = _now().millisecondsSinceEpoch.toRadixString(36);
    final drawn = [
      for (var i = 0; i < 10; i++) random.nextInt(36).toRadixString(36),
    ].join();
    return '$ownDownloadIds$time-$drawn';
  }

  int _lastMade = 0;

  /// When a download is made that is made now: later than every one before it.
  /// A person can ask for a season at once, and lists and searches keep the
  /// order of the episodes by this time alone.
  int _madeAt() =>
      _lastMade = math.max(_now().millisecondsSinceEpoch, _lastMade + 1);

  /// Says that something went wrong, and nothing of what it was about: an error's
  /// text can hold a link, a title or a path.
  static void _note(String what, Object error) =>
      talker.warning('Downloads: $what: ${error.runtimeType}');
}

/// What the executor said last of a download: whether it was told to, and
/// whether that was before this start of the app.
final class _Seen {
  const _Seen(
    this.state, {
    this.wasAsked = false,
    this.isFromBefore = false,
    this.isOutdated = false,
  });

  final ExecutorState state;
  final bool wasAsked;
  final bool isFromBefore;

  /// Whether it stood still and was ordered to go on since, and no engine has
  /// said yet that it has heard that. The next pause it tells of is the old one
  /// then. So one that was at work never has this: its next pause is a press.
  final bool isOutdated;

  bool get isAtWork => state.isAtWork;
}

extension on ExecutorState {
  /// Whether it runs, or goes on by itself once it can.
  bool get isAtWork => switch (this) {
    StateQueued() ||
    StateStarting() ||
    StateRunning() ||
    StateWaiting() => true,
    StatePaused() || StateStopped() || StateDone() || StateCancelled() => false,
  };
}

/// What came of the last search for a link in the place of a dead one, so that a
/// long film whose links live an hour gets through the night, and a site isn't
/// asked on and on for links that bring nothing.
final class _Mended {
  _Mended(this._from, {this._times = 0, this._timesAnew = 0});

  /// How much was there before the new link brought anything.
  int _from;

  /// How many links were looked for by itself.
  final int _times;

  /// How often a new link began the film from its start. That is no headway,
  /// however much it brings.
  int _timesAnew;

  /// Whether the download has left the link itself since. One that can be asked for
  /// only once is dead then, however much it would have brought.
  bool _hasRested = false;

  /// What a link has to bring, or a tenth of a film for which that is less.
  static const int _least = 32 * 1024 * 1024;
  static const int _anewMost = 3;

  /// A day of links that live an hour. A site that cuts each one short isn't
  /// asked a hundred times for one film, nor is one whose links are left so often.
  static const int _most = 24;

  /// So many [bytes] are there now. Far fewer than before is another film from
  /// its start; a little less is what the engine fetches once more.
  void saw(int bytes) {
    if (bytes >= _from) return;
    final isAnew = bytes < _from ~/ 2;
    if (isAnew) _timesAnew++;
    _from = isAnew ? 0 : bytes;
  }

  void rested() => _hasRested = true;

  /// Whether the link has brought enough, now that it has died with so many
  /// [bytes] of [total] there, or never had the time to.
  bool wasWorthIt(int bytes, {required int? total}) {
    final least = total == null
        ? _least
        : math.max(1, math.min(_least, total ~/ 10));
    return _times < _most &&
        _timesAnew < _anewMost &&
        (_hasRested || bytes - _from >= least);
  }
}

/// Where a film goes to, without its ending, and where it grows until then.
typedef _Way = ({String target, String part});

/// What one press of a person needs of the device: each folder is made ready
/// once, and the system asks for its leave once at most, however many downloads
/// the press is about.
final class _Press {
  _Press({this.isForAll = false});

  /// Whether it is about all downloads, and not about this one before others.
  final bool isForAll;
  final LeaveQuestion question = LeaveQuestion();
  final Map<String, Future<FolderAnswer>> folders = {};
}

/// What became of a hand-over, and what the row says of it.
enum _HandOver {
  /// The executor has it, or its part is on its way there.
  done,

  /// There is nothing to fetch it with.
  noLink(DownloadProblem.linkExpired),

  /// The executor had no room to write it down.
  noSpace(DownloadProblem.noSpace),

  /// The executor may not write it down.
  noAccess(DownloadProblem.noPermission),

  /// There was no engine to take it. That is no failure: it is handed over when
  /// the app looks next.
  away,

  /// The executor didn't take it, and nobody knows why.
  refused;

  const _HandOver([this.problem]);

  factory _HandOver.after(Object error) => switch (error) {
    DiskException(:final trouble) => switch (problemOfDisk(trouble)) {
      DownloadProblem.noSpace => noSpace,
      DownloadProblem.noPermission => noAccess,
      _ => refused,
    },
    ExecutorAway() => away,
    _ => refused,
  };

  /// What stands in the way of a new place, as [DownloadManager._saveAtNewPlace]
  /// says it.
  factory _HandOver.without(DownloadProblem? problem) => switch (problem) {
    DownloadProblem.noSpace => noSpace,
    DownloadProblem.noPermission => noAccess,
    // The app's own files on iOS. They were only slow, as while the app starts.
    DownloadProblem.other => away,
    _ => refused,
  };

  final DownloadProblem? problem;

  /// Whether it goes on without the person.
  bool get isUnderWay => this == done || this == away;
}

/// How a download stands that is to go on, when the executor may have ended it.
enum _Ended {
  /// It hasn't ended.
  no,

  /// Its film is there, and its row says so now.
  saved,

  /// Its film is on a card that is out. The row says so.
  outOfReach,

  /// Its film is gone. It begins anew.
  lost,
}

/// Runs what has one key one after another, and what has another beside it.
final class _Turns<K> {
  _Turns({this._onIdle});

  /// The last one there was is over.
  final void Function()? _onIdle;
  final Map<K, Future<void>> _last = {};
  int _open = 0;

  /// Whether nothing runs, and nothing waits for its turn.
  bool get isIdle => _open == 0;

  /// Runs [action] after everything before it that has [key], whether that
  /// failed or not. Don't wait in it for a turn of the same key.
  Future<T> run<T>(K key, Future<T> Function() action) {
    // An action runs at once as far as it can, and is counted by then.
    _open++;
    final before = _last[key];
    final result = before == null
        ? Future.sync(action)
        : before.then((_) => action());
    final over = result.then<void>((_) {}, onError: (_) {});
    _last[key] = over;
    unawaited(
      over.whenComplete(() {
        if (identical(_last[key], over)) unawaited(_last.remove(key));
        if (--_open == 0) _onIdle?.call();
      }),
    );
    return result;
  }
}

/// The app's one [DownloadManager].
@Riverpod(keepAlive: true)
DownloadManager downloadManager(Ref ref) {
  final files = ref.watch(savedFilesProvider);
  final places = DownloadPlaces();
  final notices = NoticePermission(
    isTv: () => ref.read(deviceFactsProvider).isTv,
  );
  final manager = DownloadManager(
    store: ref.watch(downloadRecordStoreProvider),
    maker: ref.watch(downloadExecutorProvider),
    files: files,
    copies: ref.watch(savedCopiesProvider),
    removal: ref.watch(savedRemovalProvider),
    places: places,
    folder: ref.watch(downloadFolderProvider),
    newFolder: () async => newDownloadFolder(await files.folders()),
    dropChosen: () =>
        ref.read(preferencesProvider).set(PrefKeys.downloadDirectory, null),
    space: ref.watch(freeSpaceProvider),
    sites: const DownloadSites(),
    check: ref.watch(linkCheckProvider),
    choice: ref.watch(streamChoiceProvider),
    finder: ref.watch(linkFinderProvider),
    sideFiles: () async {
      final dio = ref.read(skyDioProvider);
      final languageName = ref.read(subtitleLanguageNameProvider);
      return SideFiles(
        dio: dio,
        languageName: languageName,
        documents: (await files.folders()).documents,
      );
    },
    streamSubtitles: AppStreamSubtitles(
      asker: ref.watch(siteAskerProvider),
      sites: const DownloadSites(),
      appLanguage: () => ref.read(appLocaleProvider).languageCode,
      languageName: (tag) => ref.read(subtitleLanguageNameProvider)(tag),
    ),
    subtitlesOf: (offered) => subtitlesToSave(
      offered,
      appLanguage: ref.read(appLocaleProvider).languageCode,
      languageName: ref.read(subtitleLanguageNameProvider),
    ),
    ticks: ref.watch(downloadTicksProvider),
    left: leftFilmsOf(ref, places),
    wordsFor: Platform.isAndroid
        ? (record) => orderWordsFor(
            textsIn(ref.read(appLocaleProvider)),
            record,
            isNameWhole: true,
          )
        : null,
    onStarted: () => unawaited(notices.ask()),
    line: ref.watch(playerLineProvider),
    isAtWork: ref.watch(downloadsGoOnProvider),
    isRunning: ref.watch(downloadsRunProvider),
    goesOnByItself:
        !kNoBackgroundUpdates && ref.watch(backgroundUpdatesWantedProvider),
  );
  // Weak: only a person's sign-in is waited for, and nothing is read for it.
  ref.listen(debridSettingsProvider, weak: true, (before, now) {
    final (old, config) = (before?.value, now.value);
    if (old == null || config == null) return;
    // Also when the service has taken the same code once more: the account may
    // have been paid for meanwhile.
    if (config.isConfigured && config.setup != old.setup) {
      unawaited(manager.debridIsBack());
    }
  });
  final searchesRest = ref.watch(restsOutOfSightProvider);
  final lifecycle = AppLifecycleListener(
    onHide: () => unawaited(manager.saveBytes()),
    // Where they never rest, a pause between two searches ends all the same: the
    // computer may have slept, and somebody looks now.
    onShow: searchesRest ? null : manager.searches.resume,
  );
  // Together with the extensions, which answer nobody while the app is out of
  // sight. Where these go on for as long as a link is looked for, so does the
  // search: with nothing to look for it rests anyway.
  if (searchesRest) {
    final controller = ref.watch(appLifecycleControllerProvider);
    controller.addPausable(manager.searches);
    ref.onDispose(() => controller.removePausable(manager.searches));
  }
  ref
    ..onDispose(lifecycle.dispose)
    ..onDispose(() => unawaited(manager.close()));
  return manager;
}

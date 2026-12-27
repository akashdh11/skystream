/// The engine without a screen, in which Android's downloads run (plan 5C).
///
/// **Nothing here may lead to a plugin, to a store, to an extension or to the
/// player** (R3): Kotlin registers none for this engine. A test follows the
/// imports.
library;

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:typed_data' show ByteData;
import 'dart:ui' show Locale;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/headless/bare_messenger.dart';
import 'package:skystream/common/downloads/headless/download_notice.dart';
import 'package:skystream/common/downloads/headless/engine_channel.dart';
import 'package:skystream/common/downloads/headless/engine_name.dart';
import 'package:skystream/common/l10n/app_texts.dart'
    show AssetReader, englishTexts, keepTexts, loadTexts, textsIn;
import 'package:skystream/common/l10n/one_kind_of_figures.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What Kotlin starts, by its name and this library's. The first of [args] is
/// the engine's folder.
@pragma('vm:entry-point')
Future<void> downloadsMain(List<String> args) =>
    HeadlessDownloads(args.first).start();

/// 5B's engine, served to an app that comes and goes, and to Kotlin, which keeps
/// it running and shows what it says.
final class HeadlessDownloads {
  /// The engine whose own folder is [path].
  HeadlessDownloads(
    String path, {
    HeadlessChannel? kotlin,
    EngineDisk disk = const RealDisk(),
    this._name = const IsolateName(),
    this._limits = EngineLimits.withoutScreen,
    AssetReader? read,
  }) : _path = path,
       _read = read ?? _asset,
       _folder = EngineFolder(disk, path),
       _kotlin = kotlin ?? HeadlessChannel();

  final String _path;

  /// It is only read. The loader has the hold of it.
  final EngineFolder _folder;
  final HeadlessChannel _kotlin;
  final EngineName _name;
  final EngineLimits _limits;
  final AssetReader _read;

  late final ExecutorServer _server;
  late final IsolateExecutor _loader;
  late final NoticeBoard _board = NoticeBoard(
    make: _makeNotices,
    show: (notices) => unawaited(_kotlin.notice(notices)),
  );

  /// The language that the app has left.
  Locale _language = const Locale('en');

  /// The one whose texts couldn't be read: they aren't tried for each notice.
  Locale? _unread;

  /// How many films the app still has to find a link for.
  int _withoutLink = 0;

  /// Ends when it has seen what lay there at the start.
  final Completer<void> _hasLooked = Completer();

  /// Whether the app may have left something else since: another language, or
  /// another count.
  bool _isNewBrief = false;

  Map<String, ExecutorState> _states = {};

  /// What the films are called, as it was read. Null for one of which nobody has
  /// said it.
  final Map<String, Future<String?>> _names = {};

  /// Those that the notification's button has paused, those that are done, and
  /// those that have stopped, each since the app was last on the screen. An app
  /// that lives in the background takes a film that is done at once, and the
  /// loader knows it no more. Nobody has told the person yet.
  final Set<String> _paused = {}, _finished = {}, _stopped = {};

  /// What there is to do by the loader itself, once it has said it, and by all:
  /// an app can say that more is coming.
  EngineNeed? _ownNeed, _need;
  ScreenLook _look = ScreenLook.elsewhere;
  Future<bool>? _leaving;

  /// Begins, and goes on with all that is to go on. Without what the app has to
  /// leave for it, it does nothing.
  Future<void> start() async {
    final AppBrief brief;
    switch (await _folder.brief()) {
      case FileFound(:final value):
        brief = value;
      case FileMissing() || FileBroken() || FileNewer():
        return _kotlin.noBrief();
    }
    useOneKindOfFigures();
    _language = _localeOf(brief.language);
    _withoutLink = brief.withoutLink;
    _server = ExecutorServer(
      ({required onFault, required onNeed}) => _loader = IsolateExecutor(
        folder: _path,
        settings: brief.settings,
        witnesses: [for (final address in brief.witnesses) '$address'],
        limits: _limits,
        isAppThere: false,
        onFault: onFault,
        onNeed: (need) {
          _ownNeed = need;
          onNeed(need);
        },
      ),
      name: _name,
      onNeed: _onNeed,
      onGone: (_) => unawaited(_readStates()),
      onExpects: _board.changed,
    );
    _server.events.listen(_onEvent, onDone: () => unawaited(_onLeft()));
    _kotlin.listen(
      leave: _leave,
      network: _server.network,
      pauseAll: _server.pauseAll,
      answers: _server.answers,
      looks: _onLook,
    );
    _server.ticks(wanted: true);
    await _server.start();
    if (_leaving != null) return;
    unawaited(_kotlin.ready());
    await _readStates(isFirst: true).whenComplete(_hasLooked.complete);
  }

  /// Closes the engine's files, and shows the last notices beside it. Whoever
  /// asks a second time waits for the same. False: they may still be open
  /// ([ExecutorServer.leave]).
  Future<bool> _leave() => _leaving ??= _leaveNow();

  Future<bool> _leaveNow() async {
    // Only now does the count matter: nobody is there who finds those links.
    _isNewBrief = true;
    _board.changed();
    final last = _board.last();
    final hasClosed = await _server.leave();
    await last;
    return hasClosed;
  }

  /// The engine has gone, whoever wanted that.
  Future<void> _onLeft() async {
    if (await _leave()) await _kotlin.left();
  }

  void _onNeed(EngineNeed need) {
    _need = need;
    _board.changed();
    unawaited(need is AtWork ? _kotlin.need(need) : _rest(need));
  }

  /// Says what there is to say, and only then that nothing is at work. Whoever
  /// keeps the process lets go of it at that word: from Android 14 on it stands
  /// still soon after, or ends at once when SkyStream was swiped away. Then
  /// nobody would hear in the morning that a film was done in the night.
  Future<void> _rest(EngineNeed need) async {
    // How many need a link counts now.
    _isNewBrief = true;
    try {
      await _hasLooked.future
          .then((_) => _board.atOnce())
          .timeout(const Duration(seconds: 2));
    } on TimeoutException {
      // A disk that hangs. Nothing may be kept for good because of it.
    }
    if (_need == need) await _kotlin.need(need);
  }

  void _onEvent(ExecutorEvent event) {
    final ExecutorEvent(:id, :state, :isTick) = event;
    _states[id] = state;
    if (!isTick) {
      _paused.remove(id);
      final hadStopped = _stopped.remove(id);
      switch (state) {
        // It was handed over, perhaps with a name.
        case StateQueued():
          _finished.remove(id);
          _names.remove(id);
        case StateDone() when _look != ScreenLook.app:
          _finish(id);
        case StatePaused(by: PausedBy.notification):
          _paused.add(id);
        case StateStopped() when _look != ScreenLook.app:
          _stopped.add(id);
        case _:
      }
      if (hadStopped && !_stopped.contains(id)) _board.forgetStopped();
    }
    _board.changed();
  }

  /// [id] is done, and the person is to hear it. Its name is read at once: as
  /// soon as the app has taken the film, there is none.
  void _finish(String id) {
    _finished.add(id);
    _names[id] ??= _folder.name(id);
  }

  /// Asks how all stands: at the start, and when an app has had one forgotten,
  /// which no event tells.
  Future<void> _readStates({bool isFirst = false}) async {
    try {
      _states = await _loader.attach();
    } on Object {
      // It can't run, and says so by its need. Or it leaves.
      return;
    }
    _names.removeWhere(
      (id, _) => !_states.containsKey(id) && !_finished.contains(id),
    );
    if (isFirst) await _tellOfTheDone();
    _board.changed();
  }

  /// What is done at the start no app has seen, so it is told. Not one that was
  /// cancelled while there was no engine: it only waits for the app to delete it.
  Future<void> _tellOfTheDone() async {
    final done = {
      for (final MapEntry(key: id, value: state) in _states.entries)
        if (state is StateDone) id,
    };
    // Before anything is waited for. An app in the background may take one in
    // between, and then nobody but this engine knows of it.
    final names = {for (final id in done) id: _names[id] ?? _folder.name(id)};
    final cancelled = {
      for (final (id, isCancelled) in await Future.wait([
        for (final id in done) _isCancelled(id).then((it) => (id, it)),
      ]))
        if (isCancelled) id,
    };
    if (_look == ScreenLook.app) return;
    for (final id in done.difference(cancelled)) {
      final now = _states[id];
      // It was ordered anew since.
      if (now != null && now is! StateDone) continue;
      _names[id] = names[id]!;
      _finish(id);
    }
  }

  Future<bool> _isCancelled(String id) async {
    try {
      return await _folder.leftOrder(id) == LeftOrder.cancelled;
    } on DiskException {
      return false;
    }
  }

  void _onLook(ScreenLook look) {
    _look = look;
    if (look == ScreenLook.app) {
      _paused.clear();
      _finished.clear();
      _stopped.clear();
      _board.forgetEnded();
    }
    _server.ticks(wanted: look != ScreenLook.off);
    // The person may have chosen another language there.
    _isNewBrief = true;
    _board
      ..isOn = look != ScreenLook.off
      ..changed();
  }

  Future<DownloadNotices> _makeNotices() async {
    if (_isNewBrief) {
      _isNewBrief = false;
      if (await _folder.brief() case FileFound(:final value)) {
        _language = _localeOf(value.language);
        _withoutLink = value.withoutLink;
      }
    }
    final words = await _words();
    final names = <String, String>{};
    for (final id in {..._states.keys, ..._finished}) {
      if (await (_names[id] ??= _folder.name(id)) case final name?) {
        names[id] = name;
      }
    }
    return noticesOf(
      words,
      states: _states,
      names: names,
      paused: _paused,
      finished: _finished,
      stopped: _stopped,
      // While something is at work an app may still come and go on with them.
      withoutLink: _leaving == null && _need is! NothingLeft ? 0 : _withoutLink,
      isMoreComing: _need is AtWork && _ownNeed != null && _ownNeed is! AtWork,
      isSearching: _server.isSearching,
      standing: _board.now,
      isAppInFront: _look == ScreenLook.app,
    );
  }

  /// The app's texts in its language: this engine has a memory of its own, and
  /// reads the file itself. English where that fails.
  Future<AppLocalizations> _words() async {
    final language = _language;
    if (language == _unread) return englishTexts;
    if (!await loadTexts(language, read: _read)) {
      _unread = language;
      return englishTexts;
    }
    final words = textsIn(language);
    keepTexts(language);
    return words;
  }

  /// An asset of the app, without Flutter's bindings, which `rootBundle` needs.
  static Future<ByteData> _asset(String key) async =>
      (await const BareMessenger().send(
        'flutter/assets',
        ByteData.sublistView(utf8.encode(key)),
      ))!;

  static Locale _localeOf(String tag) =>
      AppLocalizations.supportedLocales.firstWhere(
        (locale) => locale.toLanguageTag() == tag,
        orElse: () => const Locale('en'),
      );
}

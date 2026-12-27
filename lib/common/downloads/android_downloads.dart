/// Android's executor as the app makes it (plan 5C, R1 and R3): the engine runs
/// without a screen, the app talks to it, and leaves for it what it has to know.
library;

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show
        AppBrief,
        DownloadExecutor,
        DownloadOrder,
        EngineFolder,
        ExecutorEvent,
        ExecutorSettings,
        ExecutorState,
        FileFound,
        LeftOrder,
        RealDisk,
        RemoteExecutor;
import 'package:skystream/common/downloads/download_executor.dart'
    show RunsAlone;
import 'package:skystream/common/downloads/engine_home.dart';
import 'package:skystream/common/downloads/headless/android_door.dart';
import 'package:skystream/common/downloads/site_check.dart'
    show internetWitnesses;
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/core/logger/app_logger.dart' show talker;

// Only Kotlin calls it, by its name. What nobody in the app imports isn't in it.
export 'package:skystream/common/downloads/headless/headless.dart'
    show downloadsMain;

part 'android_downloads.g.dart';

/// Makes the app's end of the engine without a screen, and keeps what that has
/// to know up to date.
///
/// It says nothing of the network: Kotlin tells the engine, and a second word of
/// the same one would mean that there is another (R6).
final class AndroidDownloads extends EngineHome implements RunsAlone {
  AndroidDownloads({
    required super.support,
    required super.settings,
    required super.changes,
    required super.films,
    required this._language,
    required this._door,
    this._within = const Duration(seconds: 40),
    super.atWork,
  });

  /// The app's language, as it is now. [changes] tells of another one too.
  final Locale Function() _language;
  final HeadlessDoor _door;

  /// How long an order waits for an engine.
  final Duration _within;

  late final EngineFolder _folder = EngineFolder(const RealDisk(), path);

  /// How many need a link before the engine can go on with them. Null until
  /// somebody has counted: what lies there is from an earlier run.
  int? _withoutLink;

  /// Ends with the last of what is to be written for the engine.
  Future<void> _written = Future.value();

  @override
  DownloadExecutor makeEngine() => _Briefed(
    RemoteExecutor(
      _door,
      settings: settings,
      within: _within,
      onFault: EngineHome.onFault,
    ),
    this,
  );

  @override
  void onChange() {
    super.onChange();
    unawaited(_leaveNews());
  }

  /// Without a folder there is nothing for an engine to go on with, and the
  /// folder says that there was a download once ([hasFolder]).
  Future<void> _leaveNews() => _leaveBrief(onlyBeside: true).catchError(_note);

  @override
  Future<void> leaveCount(int withoutLink) async {
    if (_withoutLink == withoutLink) return;
    _withoutLink = withoutLink;
    await _leaveNews();
  }

  @override
  Stream<void> get ready => _door.engines.where((engine) => engine != null);

  @override
  bool get isThere => _door.isThere;

  @override
  void Function() onPauseAll(Future<void> Function() pauseAll) =>
      _door.onPauseAll(pauseAll);

  /// Leaves for the engine what it has to know, as it is when its turn comes:
  /// one after another, the newest last.
  Future<void> _leaveBrief({bool onlyBeside = false}) => _write(() async {
    if (onlyBeside && !await _folder.disk.hasFolder(path)) return;
    final language = _language();
    final words = textsIn(language);
    await _folder.writeBrief(
      AppBrief(
        settings: settings,
        witnesses: [
          for (final address in internetWitnesses) Uri.parse(address),
        ],
        language: language.toLanguageTag(),
        noMemory: words.libraryNoticeNoMemory,
        waiting: words.libraryWaits,
        paused: words.statusPaused,
        withoutLink: _withoutLink ?? 0,
      ),
    );
  });

  @override
  Future<void> leaveOrder(String id, LeftOrder? order) async {
    try {
      await _write(
        () => order == null
            ? _folder.takeBackOrders(id)
            : _folder.leaveOrder(id, order),
      );
    } on Object catch (error) {
      _note(error);
    }
  }

  /// Does [work] in the engine's folder once all before it is done, and nothing
  /// after a reset.
  Future<void> _write(Future<void> Function() work) {
    final write = _written.then((_) async {
      if (!atWork.isOver) await work();
    });
    _written = write.catchError((_) {});
    return write;
  }

  static void _note(Object error) => talker.warning(
    // Its type alone: the text could hold a path.
    'Downloads: nothing was left for the engine (${error.runtimeType})',
  );
}

/// The app's end of the engine, which writes down what the engine has to know
/// before anything is handed over to it.
final class _Briefed implements DownloadExecutor {
  _Briefed(this._remote, this._home);

  final RemoteExecutor _remote;
  final AndroidDownloads _home;

  @override
  Stream<ExecutorEvent> get events => _remote.events;

  /// What was left before still counts when nothing new can be written: no film
  /// is handed over yet. Without any, no engine is asked for. Each one would
  /// only say that it has none, and leave.
  @override
  Future<Map<String, ExecutorState>> attach() async {
    try {
      await _home._leaveBrief();
    } on Object catch (error) {
      if (await _home._folder.brief() is! FileFound) rethrow;
      AndroidDownloads._note(error);
    }
    return _remote.attach();
  }

  /// When what the engine has to know can't be written, the recipe couldn't be
  /// either, and whoever ordered it hears why.
  @override
  Future<void> add(DownloadOrder order) async {
    await _home._leaveBrief();
    await _remote.add(order);
  }

  @override
  Future<void> pause(String id) => _remote.pause(id);

  @override
  Future<void> remove(String id) => _remote.remove(id);

  @override
  Future<void> forget(String id) => _remote.forget(id);

  @override
  void configure(ExecutorSettings settings) => _remote.configure(settings);

  @override
  void network({required bool isThere}) => _remote.network(isThere: isThere);

  @override
  void expects({required bool more, bool isSearching = true}) =>
      _remote.expects(more: more, isSearching: isSearching);

  @override
  void ticks({required bool wanted}) => _remote.ticks(wanted: wanted);

  @override
  void makeWay({required bool wanted}) => _remote.makeWay(wanted: wanted);

  @override
  Stream<bool> get madeWay => _remote.madeWay;

  /// Lets go of the engine, which loads on, and ends when nothing is written any
  /// more.
  @override
  Future<void> close() async {
    await _remote.close();
    await _home._written;
  }
}

/// The app's [AndroidDownloads].
@Riverpod(keepAlive: true)
AndroidDownloads androidDownloads(Ref ref) {
  final home = engineHomeOf(ref);
  final changes = StreamController<void>.broadcast();
  final settings = home.changes.listen(changes.add);
  ref.listen(appLocaleProvider, (_, _) => changes.add(null));
  final downloads = AndroidDownloads(
    support: home.support,
    settings: home.settings,
    changes: changes.stream,
    films: home.films,
    language: () => ref.read(appLocaleProvider),
    door: AndroidDoor(),
  );
  ref.onDispose(() {
    downloads.dispose();
    unawaited(settings.cancel());
    unawaited(changes.close());
  });
  return downloads;
}

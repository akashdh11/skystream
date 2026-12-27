import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ChangeNotifier, immutable;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridProgress, DebridWhy;
import 'package:skystream/common/sources/source_debrid.dart' show DebridToSave;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// How far a link that was picked is on its way to being saved.
@immutable
sealed class DownloadStep {
  const DownloadStep();
}

/// It is a torrent, and nobody has been asked yet: debrid is, once the person
/// has said that they want it (4E-R15).
final class DownloadByDebrid extends DownloadStep {
  const DownloadByDebrid();
}

/// Debrid is asked for the torrent's file, and is as far as [progress] says, null
/// until its first word. The person wants it: it goes on by itself.
final class DownloadFetching extends DownloadStep {
  const DownloadFetching([this.progress]);

  final DebridProgress? progress;
}

/// Its site is asked whether it can be saved. With [isWanted] the person has
/// said so already, and it starts as soon as that is known.
final class DownloadChecking extends DownloadStep {
  const DownloadChecking({this.isWanted = false});

  final bool isWanted;
}

/// It can be saved, or its site is only busy: then it waits for its turn. So does
/// a torrent whose file debrid still fetches ([DownloadProblem.debridFetches]).
final class DownloadReady extends DownloadStep {
  const DownloadReady(this.check);

  final DownloadCheck check;
}

/// It is put in the queue, for which the system may ask the person something.
final class DownloadStarting extends DownloadStep {
  const DownloadStarting(this.check);

  final DownloadCheck check;
}

/// It can't be saved, or not now.
final class DownloadStopped extends DownloadStep {
  const DownloadStopped(
    this.problem, {
    this.isComing = false,
    this.isChosenFolder = false,
  });

  /// Debrid has no link to the torrent's file, because of [why].
  factory DownloadStopped.byDebrid(DebridWhy? why) => switch (why) {
    // Nothing would come of another try: this torrent is no good.
    null => const DownloadStopped(DownloadProblem.unsupported),
    DebridWhy.off ||
    DebridWhy.signIn => const DownloadStopped(DownloadProblem.debridSignIn),
    DebridWhy.account => const DownloadStopped(DownloadProblem.debridAccount),
    DebridWhy.fetching => const DownloadStopped(
      DownloadProblem.debridFetches,
      isComing: true,
    ),
    DebridWhy.busy => const DownloadStopped(DownloadProblem.debridFetches),
  };

  final DownloadProblem problem;

  /// Whether debrid is still at work on it: later the same press finds the file.
  final bool isComing;

  /// Whether it was to go into a folder that the person chose.
  final bool isChosenFolder;
}

/// Whether [problem] speaks against the source that it was met with, which is
/// then marked with it.
///
/// Of a torrent that goes through debrid ([isByDebrid]) that is said only by what
/// it is itself: of no use, or too large for this device. What the service says of
/// itself or of the account does not, nor what is wrong with the one link it made:
/// the next press gets another.
bool speaksAgainstSource(DownloadProblem problem, {required bool isByDebrid}) =>
    switch (problem) {
      DownloadProblem.unsupported ||
      DownloadProblem.noSpace ||
      DownloadProblem.tooLarge => true,
      _ => !isByDebrid,
    };

/// It is there: the page's control says the rest. [isNew] is false when it was
/// there already, as when it was begun elsewhere meanwhile.
final class DownloadBegun extends DownloadStep {
  const DownloadBegun({required this.isNew});

  final bool isNew;
}

/// Whether a person can see the app now.
bool isAppInSight() => switch (WidgetsBinding.instance.lifecycleState) {
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => false,
  AppLifecycleState.resumed || AppLifecycleState.inactive || null => true,
};

/// Asks debrid for the file of one torrent: `debridFileOf`.
typedef AskDebrid = Future<DebridToSave> Function({
  required CallScope scope,
  required void Function(DebridProgress progress) onStep,
});

/// One link on its way to being saved (plan 4E, 4E-R7, steps 3 to 5): it is
/// checked, then the person says yes, then it starts. A yes that comes first is
/// kept until the check has passed.
///
/// For a torrent the yes comes first of all (4E-R15): nothing of it goes to
/// debrid before that. What debrid gives is checked then, and starts. While
/// debrid still fetches the file there is nothing to check: the torrent itself
/// is handed over, and the download waits for it.
///
/// Nothing goes on after [end]: a check ends, and what was just begun is taken
/// back.
final class DownloadFlow extends ChangeNotifier {
  /// Begins with the check of [link], which is to be saved as [item], or as its
  /// [episode]. It starts after [after]: another link of the same, whose place
  /// this one takes, can be about to start, and is taken back first ([gone]).
  ///
  /// A torrent goes through debrid, which `byDebrid` asks once the person wants
  /// it. `canWait` says whether the download may wait until debrid has the file:
  /// not when others are saved after it, each from a link like the one that
  /// debrid makes. With `isFetched` debrid has been asked already, and fetches
  /// the file of [link].
  ///
  /// [known] is what the list has heard of the link, or is about to hear: where
  /// that is all well the site isn't asked again.
  DownloadFlow({
    required this._downloads,
    required this._item,
    required this._episode,
    required this._link,
    this._isInSight = isAppInSight,
    this._after,
    this._byDebrid,
    this._canWait = true,
    this._isFetched = false,
    this._known,
  }) {
    if (_byDebrid != null) {
      _step = const DownloadByDebrid();
    } else {
      unawaited(_check());
    }
  }

  /// One that has come to its end before it began, for whoever shows why.
  DownloadFlow.stopped(
    DownloadStopped step, {
    required this._downloads,
    required this._item,
    required this._episode,
    required this._link,
  }) : _isInSight = isAppInSight,
       _after = null,
       _byDebrid = null,
       _canWait = false,
       _isFetched = false,
       _known = null {
    _step = step;
  }

  final TitleDownloads _downloads;
  final MultimediaItem _item;
  final Episode? _episode;

  /// What is saved: for a torrent debrid's link to its file, once there is one.
  /// The torrent itself while debrid still fetches that.
  StreamResult get link => _link;
  StreamResult _link;

  /// What asks debrid for the file of the link, a torrent, or null for any other.
  final AskDebrid? _byDebrid;

  /// Whether the download may wait until debrid has the file.
  final bool _canWait;

  /// Whether debrid fetches the file of [link], a torrent.
  bool _isFetched;

  /// Asked for once.
  Future<DownloadCheck?>? _known;

  /// What the check said, once it has passed.
  DownloadCheck? get check => _passed;
  DownloadCheck? _passed;

  /// Whether a person can see the app now.
  final bool Function() _isInSight;

  final Future<void>? _after;
  Future<void>? _starting;

  /// How long the link before may take to be taken back: whoever never answers
  /// for it holds up no other.
  static const Duration _longestTakeBack = Duration(seconds: 10);

  /// Completes when nothing of it can start any more, once it has been ended.
  Future<void> get gone async => await (_starting ?? _after);

  DownloadStep _step = const DownloadChecking();

  /// What there is to show.
  DownloadStep get step => _step;

  /// All that this waits for ends with it.
  final CallScope _scope = CallScope();

  void _to(DownloadStep step) {
    if (_scope.isCancelled) return;
    _step = step;
    notifyListeners();
  }

  /// Asks debrid for the torrent's file, and goes on with what it gives.
  Future<void> _fetch(AskDebrid ask) async {
    DebridToSave file;
    try {
      file = await ask(
        scope: _scope,
        onStep: (progress) {
          if (_step is DownloadFetching) _to(DownloadFetching(progress));
        },
      );
    } on Object catch (error) {
      talker.warning('Download: debrid failed (${error.runtimeType})');
      file = (link: null, why: null);
    }
    if (_scope.isCancelled) return;
    if (file.link case final direct?) {
      _link = direct;
    } else if (_canWait && file.why == DebridWhy.fetching) {
      _isFetched = true;
    } else {
      return _to(DownloadStopped.byDebrid(file.why));
    }
    _to(const DownloadChecking(isWanted: true));
    await _check();
  }

  Future<void> _check() async {
    DownloadCheck check;
    try {
      final known = _known;
      _known = null;
      // With nothing to wait for the site is asked now.
      check = switch (known == null ? null : await known) {
        DownloadCheck(problem: null, wantsCheck: false) && final well => well,
        _ when _scope.isCancelled => const DownloadCheck(
          problem: DownloadProblem.other,
        ),
        _ => await _downloads.check(_link, scope: _scope),
      };
    } on Object catch (error) {
      talker.warning('Download: the check failed (${error.runtimeType})');
      check = const DownloadCheck(problem: DownloadProblem.other);
    }
    if (_scope.isCancelled) return;
    final step = _step;
    if (step is! DownloadChecking) return;
    // A check that broke says nothing of the folder either.
    if (_isFetched && check.problem != DownloadProblem.other) {
      // Of a file that debrid doesn't have yet only this is known: where it goes.
      check = DownloadCheck(
        problem: DownloadProblem.debridFetches,
        folder: check.folder,
        hasLostFolder: check.hasLostFolder,
      );
    } else if (!check.canDownload) {
      return _to(DownloadStopped(check.problem ?? DownloadProblem.other));
    }
    _passed = check;
    // Where it goes now is to be read before it begins.
    if (check.hasLostFolder) return _to(DownloadReady(check));
    // Nothing begins behind the back of someone who has left the app meanwhile:
    // the system would ask its questions into the dark. They say it once more.
    if (step.isWanted && _isInSight()) return _begin(check);
    _to(DownloadReady(check));
  }

  /// The person wants it: it starts, or does so once the check has passed.
  void download() {
    switch (_step) {
      case DownloadByDebrid():
        _to(const DownloadFetching());
        unawaited(_fetch(_byDebrid!));
      case DownloadChecking(isWanted: false):
        _to(const DownloadChecking(isWanted: true));
      case DownloadReady(:final check):
        _begin(check);
      case _:
        break;
    }
  }

  /// Asks once more, after the network was gone, or once the person has let the
  /// app save files.
  void again() {
    if (_step is! DownloadStopped) return;
    _to(const DownloadChecking());
    unawaited(_check());
  }

  void _begin(DownloadCheck check) {
    if (_scope.isCancelled) return;
    _to(DownloadStarting(check));
    unawaited(_starting = _start(check));
  }

  Future<void> _start(DownloadCheck check) async {
    if (_after case final after?) {
      await after.timeout(_longestTakeBack, onTimeout: () {});
      if (_scope.isCancelled) return;
    }
    DownloadStart start;
    try {
      start = await _downloads.start(
        DownloadRequest(
          item: _item,
          episode: _episode,
          link: _link,
          bytes: check.bytes,
        ),
      );
    } on Object catch (error) {
      talker.warning('Download: the start failed (${error.runtimeType})');
      start = DownloadStart.failed;
    }
    if (_scope.isCancelled) {
      // Cancelled while the system still asked: it isn't wanted any more.
      if (start != DownloadStart.started) return;
      try {
        await _downloads.cancel(DownloadId.of(_item, _episode));
      } on Object catch (error) {
        talker.warning('Download: it stays (${error.runtimeType})');
      }
      return;
    }
    _to(switch (start) {
      DownloadStart.started => const DownloadBegun(isNew: true),
      DownloadStart.alreadyThere => const DownloadBegun(isNew: false),
      DownloadStart.noPermission => DownloadStopped(
        DownloadProblem.noPermission,
        isChosenFolder: check.folder != null,
      ),
      DownloadStart.noSpace => const DownloadStopped(DownloadProblem.noSpace),
      DownloadStart.failed => const DownloadStopped(DownloadProblem.other),
    });
  }

  /// The person has left it. It says nothing more, and needs its [dispose] all
  /// the same.
  void end() => _scope.cancel();

  @override
  void dispose() {
    end();
    super.dispose();
  }
}

import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;

import 'files/recipe.dart';
import 'plain.dart';

/// Fetches files and says how it goes. It keeps no list of its own that a
/// person sees.
///
/// An executor knows ids, addresses and files, and no titles. No error of its
/// methods, no event and no log line shows an address, a header, a title or a
/// path.
abstract interface class DownloadExecutor {
  /// What happens, from [attach] on.
  Stream<ExecutorEvent> get events;

  /// Starts it, and gives all it knows by the row's id, also what ended while
  /// nobody listened.
  ///
  /// Throws an [ExecutorInUse] when another copy of the app downloads. Then
  /// nothing was started and no file was changed.
  Future<Map<String, ExecutorState>> attach();

  /// Starts a download, or goes on with its part. The same id never runs twice.
  Future<void> add(DownloadOrder order);

  /// Ends when the download stands still. Its part is kept.
  Future<void> pause(String id);

  /// Ends when the download is stopped, its part deleted and forgotten.
  ///
  /// **One whose film has its name already isn't forgotten:** it tells
  /// [StateDone] with the place, also when it has told that before, and says the
  /// same at each [attach], until [forget]. Also when the film got its name in
  /// this very moment, or right before a kill. So the app always hears which file
  /// is this download's, and never has to guess it by a name that somebody
  /// else's file can have too. The film itself is the app's to delete.
  ///
  /// It throws when the drive is away that such a film may lie on.
  Future<void> remove(String id);

  /// The row is done, or is gone: recipe, journal and receipt go. The film
  /// stays.
  Future<void> forget(String id);

  /// Says how many at once, and how names are looked up. It counts at once, for
  /// what starts next.
  void configure(ExecutorSettings settings);

  /// Says whether the system has a network.
  ///
  /// `isThere: true` while there already was one means that it is **another**
  /// one now, from Wi-Fi to mobile data for example. The connections of the old
  /// one can hang for minutes without an error, so one that then brings nothing
  /// for a few seconds is left and asked again.
  void network({required bool isThere});

  /// Says that [more] is coming although nothing may be going on: the app earns
  /// a site's cookies, or looks for the link of the next film. A system that
  /// ends whoever has nothing to do waits for it then, for two minutes at most
  /// each time that it is said. Said right when an event is heard, it comes in
  /// time for the end of the last film.
  ///
  /// Without [isSearching] the app does neither: it only sees what becomes of a
  /// film that has just ended, and more may come of that. Nobody is told then
  /// that something is looked for.
  void expects({required bool more, bool isSearching = true});

  /// Says whether anybody looks. Without that there are no ticks at all; with
  /// it at most two a second for each download.
  void ticks({required bool wanted});

  /// Says whether a film that is being watched needs the line ([wanted]). It
  /// counts for a minute and a half, and is said again before that.
  ///
  /// Meanwhile nothing starts, and what is arriving leaves its line and says
  /// [StateQueued]. When it is over they come back one after the other. One whose
  /// site can't go on in the middle of a film stays: it would lose all it has.
  /// An executor whose files the system fetches does nothing.
  void makeWay({required bool wanted});

  /// Whether a download has left the line because of [makeWay], each time that
  /// this changes.
  Stream<bool> get madeWay;

  /// Ends it. What runs is stopped as by a kill: it goes on at the next
  /// [attach] and [add].
  Future<void> close();
}

/// Another copy of the app has the engine's folder, and downloads.
final class ExecutorInUse implements Exception {
  const ExecutorInUse();

  @override
  String toString() => 'ExecutorInUse';
}

/// A download to start or to go on with: what to fetch, and what iOS shows
/// meanwhile.
final class DownloadOrder with Plain {
  const DownloadOrder(this.recipe, {this.words, this.list});

  factory DownloadOrder.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    final words = from.maybe<Object>('words');
    return DownloadOrder(
      Recipe.fromPlain(from.read<Object>('recipe')),
      words: words == null ? null : OrderWords.fromPlain(words),
      list: from.maybe('list'),
    );
  }

  /// What to fetch, and where to.
  final Recipe recipe;

  /// The words of iOS's notification. Our own engine keeps the name of them, for
  /// Android's: it finds the other words itself.
  final OrderWords? words;

  /// The text of a playlist that an extension has written itself: nobody can ask
  /// for it. The link's address then is that of its first part. It has to come
  /// along once, and the engine keeps it.
  final String? list;

  /// The row's id.
  String get id => recipe.id;

  @override
  Map<String, Object?> toPlain() => {
    'recipe': recipe.toPlain(),
    'words': ?words?.toPlain(),
    'list': ?list,
  };

  @override
  String toString() => 'DownloadOrder($id)';
}

/// What iOS shows for a download, in the app's language. The system takes the
/// words at the hand-over and never asks again.
final class OrderWords with Plain {
  const OrderWords({
    required this.name,
    required this.running,
    required this.finished,
    required this.stopped,
  });

  factory OrderWords.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return OrderWords(
      name: from.read('name'),
      running: from.read('running'),
      finished: from.read('finished'),
      stopped: from.read('stopped'),
    );
  }

  /// The film or the show, never the file.
  final String name;

  /// What the system's own progress says.
  final String running;

  /// What a finished one says.
  final String finished;

  /// What one that stopped says: a reason isn't known when this is written.
  final String stopped;

  @override
  Map<String, Object?> toPlain() => {
    'name': name,
    'running': running,
    'finished': finished,
    'stopped': stopped,
  };

  @override
  String toString() => 'OrderWords';
}

/// Why a download waits. It goes on by itself.
///
/// The names stand in the journal, so a value is never renamed.
enum WaitReason {
  /// There is no network, or one without internet.
  noNetwork,

  /// The site is busy, cuts the line, or serves another film first.
  busy,

  /// The app. The process has ended several times right after this film was
  /// begun, so nobody begins it again without the app. Opening that lets it try
  /// once more.
  app,
}

/// Why a download has ended without its file. Only what is certain is said.
///
/// The names stand in the journal, so a value is never renamed.
enum StopReason {
  /// The site refuses the link.
  refused,

  /// The site wants to see a browser first.
  botCheck,

  /// The site stayed busy, or kept cutting the line.
  busy,

  /// The drive has no room for what is missing.
  noSpace,

  /// The drive can't hold a file of that size.
  tooLarge,

  /// The folder can't be written, or its drive is gone.
  noAccess,

  /// A playlist came in place of a film.
  playlist,

  /// Anything else, a recipe or a journal of a newer version among it.
  other,
}

/// Who stopped a download that is paused.
///
/// The names stand in the journal, so a value is never renamed.
enum PausedBy {
  /// [DownloadExecutor.pause] was called.
  order,

  /// iOS 26's own progress: a person's Cancel there and the system's own end
  /// look the same.
  systemProgress,

  /// Nobody has said so. iOS does that after a swipe.
  nobody,

  /// The person, with the button of Android's notification. The app may not have
  /// been there.
  notification,
}

/// How a download stands.
///
/// Each state can say how far it is: what has arrived and is safe, or while it
/// runs what has arrived, and the size when that is known. A row that is paused
/// or has failed shows that too.
sealed class ExecutorState with Plain {
  const ExecutorState({this.bytes, this.total, this.isSizeGuess = false});

  factory ExecutorState.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    final bytes = from.maybeCount('bytes');
    final total = from.maybeCount('total');
    final isSizeGuess = from.maybe<bool>('guess') ?? false;
    T need<T extends Object>(T? value) => value ?? (throw const NotReadable());
    return switch (from.read<String>('state')) {
      'queued' => StateQueued(
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
      ),
      'starting' => StateStarting(
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
      ),
      'running' => StateRunning(
        bytes: need(bytes),
        total: total,
        isSizeGuess: isSizeGuess,
        speed: from.maybeCount('speed'),
        timeLeft: switch (from.maybeCount('left')) {
          null => null,
          final seconds => Duration(seconds: seconds),
        },
      ),
      'waiting' => StateWaiting(
        need(from.maybeNamed('reason', WaitReason.values)),
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
      ),
      'paused' => StatePaused(
        need(from.maybeNamed('by', PausedBy.values)),
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
      ),
      'cancelled' => const StateCancelled(),
      'done' => StateDone(from.read('path'), size: need(bytes)),
      'stopped' => StateStopped(
        need(from.maybeNamed('reason', StopReason.values)),
        bytes: bytes,
        total: total,
        isSizeGuess: isSizeGuess,
      ),
      _ => throw const NotReadable(),
    };
  }

  /// How much is there, when that is known.
  final int? bytes;

  /// The whole size, when that is known.
  final int? total;

  /// Whether the [total] is only a guess, as of a stream (plan 5D, R11). It is
  /// made so that [bytes] of it are the share that is there. Whoever shows it
  /// says "about", and nobody counts on it.
  final bool isSizeGuess;

  /// The word for this state in the plain form.
  String get _word;

  /// What else the plain form holds.
  Map<String, Object?> get _more => const {};

  @override
  Map<String, Object?> toPlain() => {
    'state': _word,
    'bytes': ?bytes,
    'total': ?total,
    if (isSizeGuess) 'guess': true,
    ..._more,
  };

  /// The state, and nothing of where the file is.
  @override
  String toString() => 'ExecutorState($_word)';
}

/// It waits for its turn.
final class StateQueued extends ExecutorState {
  const StateQueued({super.bytes, super.total, super.isSizeGuess});

  @override
  String get _word => 'queued';
}

/// Its turn has come, and nothing has arrived yet.
final class StateStarting extends ExecutorState {
  const StateStarting({super.bytes, super.total, super.isSizeGuess});

  @override
  String get _word => 'starting';
}

/// It is arriving.
final class StateRunning extends ExecutorState {
  const StateRunning({
    required int super.bytes,
    super.total,
    super.isSizeGuess,
    this.speed,
    this.timeLeft,
  });

  /// Bytes a second, when there is enough to tell.
  final int? speed;

  /// How long it still takes, in whole seconds, when that can be told.
  final Duration? timeLeft;

  @override
  String get _word => 'running';

  @override
  Map<String, Object?> get _more => {
    'speed': ?speed,
    'left': ?timeLeft?.inSeconds,
  };
}

/// It stopped by itself and goes on by itself.
final class StateWaiting extends ExecutorState {
  const StateWaiting(
    this.reason, {
    super.bytes,
    super.total,
    super.isSizeGuess,
  });

  final WaitReason reason;

  @override
  String get _word => 'waiting';

  @override
  Map<String, Object?> get _more => {'reason': reason.name};
}

/// It stands still, and its part is kept.
final class StatePaused extends ExecutorState {
  const StatePaused(this.by, {super.bytes, super.total, super.isSizeGuess});

  final PausedBy by;

  @override
  String get _word => 'paused';

  @override
  Map<String, Object?> get _more => {'by': by.name};
}

/// It was cancelled outside the app, and its part is gone. Only iOS says that.
final class StateCancelled extends ExecutorState {
  const StateCancelled();

  @override
  String get _word => 'cancelled';
}

/// Its file is there, whole and under its name.
final class StateDone extends ExecutorState {
  const StateDone(this.path, {required int size})
    : super(bytes: size, total: size);

  /// The film, with its ending.
  final String path;

  @override
  String get _word => 'done';

  @override
  Map<String, Object?> get _more => {'path': path};
}

/// It has ended without its file, and doesn't go on by itself. Its part is
/// kept.
final class StateStopped extends ExecutorState {
  const StateStopped(
    this.reason, {
    super.bytes,
    super.total,
    super.isSizeGuess,
  });

  final StopReason reason;

  @override
  String get _word => 'stopped';

  @override
  Map<String, Object?> get _more => {'reason': reason.name};
}

/// Something has happened to a download.
final class ExecutorEvent with Plain {
  const ExecutorEvent(this.id, this.state, {this.isTick = false});

  factory ExecutorEvent.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return ExecutorEvent(
      from.read('id'),
      ExecutorState.fromPlain(from.read<Object>('state')),
      isTick: from.read('tick'),
    );
  }

  /// The row's id.
  final String id;

  /// How it stands now.
  final ExecutorState state;

  /// Whether only the numbers are new: nothing to write down.
  final bool isTick;

  @override
  Map<String, Object?> toPlain() => {
    'id': id,
    'state': state.toPlain(),
    'tick': isTick,
  };

  @override
  String toString() => 'ExecutorEvent($id, $state)';
}

/// How many at once, and how names are looked up.
final class ExecutorSettings with Plain {
  const ExecutorSettings({
    required this.filmsAtOnce,
    required this.connections,
    required this.connectionsInAll,
    required this.names,
    this.aheadBytes,
  });

  factory ExecutorSettings.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    final names = PlainReader(from.read<Object>('names'));
    return ExecutorSettings(
      filmsAtOnce: from.read('filmsAtOnce'),
      connections: from.read('connections'),
      connectionsInAll: from.read('connectionsInAll'),
      names: DohSettings(
        enabled: names.read('enabled'),
        provider:
            names.maybeNamed('provider', DohProvider.values) ??
            (throw const NotReadable()),
        customUrl: names.read('customUrl'),
      ),
      aheadBytes: from.maybeCount('aheadBytes'),
    );
  }

  /// How many films run at once.
  final int filmsAtOnce;

  /// How many connections one film has.
  final int connections;

  /// How many connections there are for all films together. Each film has one
  /// all the same.
  final int connectionsInAll;

  /// How the app looks names up.
  final DohSettings names;

  /// How much of all streams may wait in memory. Without it that is what a phone
  /// or a computer has room for.
  final int? aheadBytes;

  @override
  Map<String, Object?> toPlain() => {
    'filmsAtOnce': filmsAtOnce,
    'connections': connections,
    'connectionsInAll': connectionsInAll,
    'names': {
      'enabled': names.enabled,
      'provider': names.provider.name,
      'customUrl': names.customUrl,
    },
    'aheadBytes': ?aheadBytes,
  };

  @override
  String toString() =>
      'ExecutorSettings($filmsAtOnce, $connections, $connectionsInAll)';
}

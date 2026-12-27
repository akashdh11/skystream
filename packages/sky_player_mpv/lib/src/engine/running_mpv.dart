import 'dart:async';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';

/// What came of a command.
@immutable
final class MpvAnswer {
  const MpvAnswer(this.value) : isDone = true;

  /// mpv refused it, or has gone.
  const MpvAnswer.notDone() : value = null, isDone = false;

  final bool isDone;

  /// What the command answers, null for most.
  final Object? value;
}

/// A Matroska file with a picture's track and no picture in it, written out.
const _emptyFilm =
    'hex://'
    '1a45dfa3a34286810142f7810142f2810442f381084282886d6174726f736b61'
    '428781044285810218538067b61549a9668f2ad7b1830f42404d808173574181'
    '731654ae6b9dae9bd7810173c581018381018687565f4d4a504547e086b08110'
    'ba8110';

/// A film mpv has taken on.
@immutable
final class MpvEntry {
  const MpvEntry(this.id, this.hasStarted);

  /// Its number in mpv's playlist, which all that mpv tells of it repeats.
  final int id;

  /// Ends when mpv begins with it. False when it never will: another film took
  /// its place before, or mpv has gone.
  final Future<bool> hasStarted;
}

/// One mpv, from its start until it is lost or ended.
///
/// **No request fails.** What mpv refuses isn't done, and neither is what it still
/// owes when it goes: all of that ends then, and [isGone] says why.
///
/// **It is lost** when it quits by itself, when it had more to tell than it could
/// keep, when it doesn't answer any more, and when it doesn't let go of a film.
/// The last one doesn't show by silence: an mpv whose reader hangs answers
/// everything, and even says that it is idle. Only the [MpvEndFile] of a film says
/// that mpv has left it.
final class RunningMpv {
  RunningMpv(
    this.client, {
    required this.onEvent,
    required this.onLost,
    required this.log,
  }) {
    _events = client.events.listen(_receive);
  }

  /// For the parts of the engine that keep something of their own in mpv. What
  /// they ask for isn't watched over.
  final MpvClient client;

  /// Whether it is our own mpv, which plays the old quality until another one is
  /// there: see [changeAhead].
  late final goesOver = !client.refusedOptions.containsKey(changeAhead);

  /// mpv's name for how many seconds ahead of the film's place it begins with
  /// another track. 0: that place, and all stands until that is there.
  static const changeAhead = 'track-change-ahead';

  /// Gets everything it tells, in order.
  final void Function(MpvEvent event) onEvent;

  /// It was lost: nobody here has ended it.
  final void Function() onLost;

  /// Gets a line for whoever looks for a fault.
  final void Function(String line) log;

  late final StreamSubscription<MpvEvent> _events;

  /// The settings it was sent, each with its last value.
  final Map<String, Object> _sent = {};

  /// What [setting] was set to last, null when it never was.
  Object? sent(String setting) => _sent[setting];

  /// The answers it owes.
  final Set<_Owed<MpvAnswer>> _answers = {};

  /// What each [readAll] under way has so far. mpv may tell a change of it while
  /// the other answers are still to come.
  final Set<Map<String, Object?>> _reads = {};

  /// Whether a film is open in it: one that has started and not ended.
  bool _hasFilm = false;

  /// The end of that film, since it was told to leave it.
  _Owed<bool>? _end;

  /// Whether it shows the last picture of a film that it has left, by
  /// [leavePicture], or is about to.
  bool get holdsPicture => _holdsPicture;
  bool _holdsPicture = false;

  /// The start of [_next], the film it was told to open.
  _Owed<bool>? _start;
  int? _next;

  /// Runs while it owes something. See [_checkOnIt].
  Timer? _timer;

  /// Whether it was lost or ended.
  bool get isGone => _isGone;
  bool _isGone = false;

  /// Whether it is in the middle of telling something: its [MpvSettled] is still
  /// to come.
  bool get isTelling => _isTelling;
  bool _isTelling = false;

  final Set<String> _observed = {};

  /// Has it tell the values of [properties] from now on.
  void observe(Iterable<String> properties) {
    if (_isGone) return;
    try {
      properties.where(_observed.add).forEach(client.observeProperty);
    } on StateError {
      _lose();
    }
  }

  /// The value of [property], null when it has none now.
  Future<Object?> read(String property) async =>
      (await _ask(() => _valueOf(property))).value;

  Future<Object?> _valueOf(String property) async {
    try {
      return await client.getProperty(property);
    } on MpvException catch (refusal) {
      // While `video-params` has no value, mpv finds no `video-params/dw`.
      const none = {MpvError.propertyUnavailable, MpvError.propertyNotFound};
      if (none.contains(refusal.code)) return null;
      rethrow;
    }
  }

  /// The values of [properties], all asked for at once, as they are when the last
  /// answer comes.
  Future<Map<String, Object?>> readAll(List<String> properties) async {
    final values = <String, Object?>{};
    _reads.add(values);
    try {
      await Future.wait([
        for (final name in properties)
          read(name).then((value) => values[name] = value),
      ]);
      return values;
    } finally {
      _reads.remove(values);
    }
  }

  /// Sets [property]. Answers whether that was done.
  Future<bool> set(String property, Object value) async =>
      (await _ask(() => client.setProperty(property, value))).isDone;

  Future<MpvAnswer> command(List<Object?> command) =>
      _ask(() => client.command(command));

  /// Whether there is something in [settings] that it wasn't sent.
  bool lacks(Map<String, Object> settings) => settings.entries.any(_isNew);

  /// Sends what is in [settings] and it wasn't sent, all at once.
  Future<void> follow(Map<String, Object> settings) {
    final news = settings.entries.where(_isNew).toList();
    _sent.addEntries(news);
    return Future.wait([
      for (final MapEntry(key: name, :value) in news) set(name, value),
    ]);
  }

  bool _isNew(MapEntry<String, Object> setting) =>
      _sent[setting.key] != setting.value;

  /// Has it open [address] in place of its film. [options] end with the new one.
  /// Null when that wasn't done.
  Future<MpvEntry?> load(String address, Map<String, String> options) async {
    MpvEntry? entry;
    await _ask(
      () => client.commandNamed('loadfile', {
        'url': address,
        'flags': 'replace',
        'options': options,
      }),
      onDone: (answer) {
        _leaveFilm();
        _holdsPicture = address == _emptyFilm;
        if (answer case {'playlist_entry_id': final int id}) {
          final start = _start = _Owed();
          _next = id;
          entry = MpvEntry(id, start.paid);
        }
      },
    );
    return entry;
  }

  /// Has it open [address] beside its film. See [OpenedAhead].
  Future<void> openAhead(
    String name,
    String address,
    Map<String, String> options,
  ) => _ask(
    () => client.commandNamed('prefetch', {
      'name': name,
      'url': address,
      'options': options,
    }),
  );

  /// Has it let go of what it has opened that way.
  Future<void> closeAhead() => command(const ['prefetch', '', '']);

  /// Has it let go of its film. Ends when it has, or has gone itself.
  Future<void> unload() async {
    await _ask(
      () => client.command(const ['stop']),
      onDone: (_) {
        _leaveFilm();
        _holdsPicture = false;
      },
    );
    await _end?.paid;
  }

  /// Has it let go of its film as [unload] does, but leave the last picture where
  /// it is until the next film has one. mpv keeps a picture for as long as
  /// nothing else shows, and only blanks it when it has no film at all. So it
  /// gets one without a picture, which asks no server for anything. False when it
  /// didn't, and is at its film still.
  Future<bool> leavePicture() async {
    _holdsPicture = true;
    final entry = await load(_emptyFilm, const {});
    await entry?.hasStarted;
    return entry != null;
  }

  /// Ends it. That is over when it has gone, or after the five seconds its client
  /// gives it.
  Future<void> end() {
    _letGo();
    return client.destroy();
  }

  /// It has been told to leave its film. Answers and events come in the order it
  /// made them. So a film that is open by now has yet to end, and one that hasn't
  /// started by now never will.
  void _leaveFilm() {
    if (_hasFilm) _end ??= _Owed();
    _start?.pay(false);
    _start = null;
  }

  void _receive(MpvEvent event) {
    _isTelling = event is! MpvSettled;
    switch (event) {
      case MpvQueueOverflow() || MpvShutdown():
        return _lose();
      case MpvStartFile(:final entryId):
        _hasFilm = true;
        if (entryId == _next) {
          _start?.pay(true);
          _start = null;
        }
      case MpvEndFile(:final replacedBy):
        _hasFilm = false;
        _end?.pay(true);
        _end = null;
        // It was a list, and mpv goes on with what is in it.
        if (replacedBy != null && _start == null) {
          _start = _Owed();
          _next = replacedBy;
        }
      case MpvPropertyChange(:final name, :final value):
        for (final values in _reads) {
          if (values.containsKey(name)) values[name] = value;
        }
      default:
    }
    _watch();
    onEvent(event);
  }

  /// Makes a request. When it was carried out, [onDone] runs ahead of all that
  /// waits for the answer.
  Future<MpvAnswer> _ask(
    Future<Object?> Function() request, {
    void Function(Object? answer)? onDone,
  }) {
    if (_isGone) return Future.value(const MpvAnswer.notDone());
    final owed = _Owed<MpvAnswer>();
    _answers.add(owed);
    _watch();
    unawaited(_await(request, owed, onDone));
    return owed.paid;
  }

  Future<void> _await(
    Future<Object?> Function() request,
    _Owed<MpvAnswer> owed,
    void Function(Object? answer)? onDone,
  ) async {
    var answer = const MpvAnswer.notDone();
    try {
      answer = MpvAnswer(await request());
    } on MpvException catch (refusal) {
      log('$refusal');
    } on StateError {
      _lose(); // It has gone.
    }
    if (_isGone) return;
    _isTelling = true;
    if (answer.isDone) onDone?.call(answer.value);
    _answers.remove(owed);
    owed.pay(answer);
    _watch();
  }

  List<_Owed<bool>> get _owedOfFilm => [?_start, ?_end];
  List<_Owed<Object?>> get _owed => [..._answers, ..._owedOfFilm];

  static int _age(_Owed<Object?> owed) => skyMonotonicMicros() - owed.since;

  /// Has somebody [_checkOnIt] when the oldest of what it owes is late.
  void _watch() {
    if (_isGone) return;
    final owed = _owed;
    if (owed.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer(
        Duration(microseconds: _patience.inMicroseconds - owed.map(_age).max),
        _checkOnIt,
      );
    }
  }

  /// Finds out whether it is lost when something is late. The computer may have
  /// been asleep, or be slow. So mpv is asked for something that costs nothing,
  /// and has its time once more for that.
  Future<void> _checkOnIt() async {
    _timer = null;
    final late = {
      for (final owed in _owed)
        if (_age(owed) >= _patience.inMicroseconds) owed,
    };
    if (late.isEmpty) return _watch();
    final patience = _timer = Timer(_patience, _lose);
    try {
      await client.getProperty('mpv-version');
    } on MpvException {
      // An answer too.
    } on StateError {
      return _lose();
    }
    // Meanwhile it may have done all it owed, or have gone.
    if (!identical(_timer, patience)) return;
    patience.cancel();

    // It is there. Then it only has a lot to do, unless it still keeps a film
    // that it should have left long ago.
    bool keepsFilm() => _owedOfFilm.any(late.contains);
    void goOn() {
      for (final owed in _answers) {
        owed.since = skyMonotonicMicros();
      }
      _timer = null;
      _watch();
    }

    if (!keepsFilm()) return goOn();
    _timer = Timer(_lastChance, () => keepsFilm() ? _lose() : goOn());
  }

  void _lose() {
    if (_isGone) return;
    _letGo();
    onLost();
    // Nothing can end an mpv that hangs, so nobody waits for it. Should it come
    // back after all, it finds that it has to quit.
    unawaited(client.destroy());
  }

  /// Nothing comes of it any more.
  void _letGo() {
    if (_isGone) return;
    _isGone = true;
    _timer?.cancel();
    _timer = null;
    unawaited(_events.cancel());
    for (final owed in _answers) {
      owed.pay(const MpvAnswer.notDone());
    }
    for (final owed in _owedOfFilm) {
      owed.pay(false);
    }
  }

  /// How long anything may take.
  static const _patience = Duration(seconds: 5);

  /// How long it may still keep a film, once it has shown that it is there.
  static const _lastChance = Duration(seconds: 1);
}

/// Something mpv owes [since] then.
final class _Owed<T> {
  int since = skyMonotonicMicros();
  final _paid = Completer<T>();

  Future<T> get paid => _paid.future;

  void pay(T value) => _paid.complete(value);
}

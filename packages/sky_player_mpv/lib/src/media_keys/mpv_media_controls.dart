import 'dart:async';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'remote_inference.dart';
import 'system_controls.dart';

/// The media controls of Windows, which mpv offers by itself.
///
/// A press in them acts on mpv and is told to nobody. So the engine uses its mpv
/// through [watch], where all that is asked of it and all that it tells comes
/// by, and [RemoteInference] finds out what was a press.
///
/// Times are mpv's own.
final class MpvMediaControls implements SystemControls {
  /// [fileNow] stands for the file that mpv is at, and is null while it goes from
  /// one to another. [keep] sets properties of mpv for every film from now on.
  /// [goBack] takes the film back to where it was before a press moved it.
  /// [onCommand] gets what was pressed. [onExplained] hears that [isUnsure] is
  /// over.
  MpvMediaControls({
    required String appName,
    required this._fileNow,
    required this._keep,
    required this._goBack,
    required this._onCommand,
    required this._onExplained,
  }) : _inference = RemoteInference(appName: appName) {
    metadata = null;
  }

  final Object? Function() _fileNow;
  final void Function(Map<String, Object> properties) _keep;
  final void Function(Duration time) _goBack;
  final void Function(RemoteCommand command) _onCommand;
  final void Function() _onExplained;

  final RemoteInference _inference;
  _WatchedMpv? _mpv;
  bool _isLive = false;
  bool _isSeekable = false;

  /// What mpv was told last of whether its bar may be moved. Our build of mpv
  /// asks for it: see `mpv-controls-seek.patch`.
  bool? _canSeek;

  /// What mpv was told last of whether the film is over. It has none any more
  /// then, or another one without a picture, and would say that this plays.
  bool _isOver = false;

  /// Whether mpv has jumped and nobody knows yet what that means. If it was a
  /// button, neither the jump nor an end behind it is to show.
  bool get isUnsure => (_mpv?._unexplained ?? 0) > 0;

  /// What the engine is to use in place of [client], the mpv that runs from now
  /// on.
  MpvClient watch(MpvClient client) => _mpv = _WatchedMpv(client, this);

  @override
  set metadata(MediaMetadata? metadata) {
    _inference.metadata = metadata;
    _keep({'force-media-title': _inference.title});
    _mpv?._writeChapters();
    _offerSeek();
  }

  void _offerSeek() {
    final canSeek = _isSeekable && (_inference.metadata?.canSeek ?? true);
    if (canSeek == _canSeek) return;
    _keep({'user-data/media-controls/can-seek': _canSeek = canSeek});
  }

  @override
  void opened(PlayerSnapshot snapshot) {}

  @override
  void update(PlayerSnapshot snapshot) {
    _isLive = snapshot.isLive;
    _isSeekable = snapshot.isSeekable;
    _offerSeek();
    final isOver = const {
      PlaybackState.ended,
      PlaybackState.failed,
    }.contains(snapshot.state);
    if (isOver == _isOver) return;
    _keep({'user-data/media-controls/is-over': _isOver = isOver});
  }

  @override
  void closed() {}

  @override
  void dispose() {}
}

/// Passes everything on, and has an eye on it.
final class _WatchedMpv implements MpvClient {
  _WatchedMpv(this._client, this._controls) {
    // Ahead of the engine, which has to know of a jump before it works out how
    // things stand.
    _client.events.listen(_see);
    try {
      ['chapters', ..._unwanted].forEach(_client.observeProperty);
    } on StateError {
      // It has gone already, as the engine will find out.
    }
  }

  final MpvClient _client;
  final MpvMediaControls _controls;
  RemoteInference get _inference => _controls._inference;

  /// What the controls can set too, and nobody wants of a film.
  static const _unwanted = ['loop-file', 'loop-playlist', 'shuffle'];

  /// What can have mpv seek to where it is, to draw the picture anew or to fill up
  /// the sound. It does so for the first one always, and for the others mostly in
  /// a pause.
  static const _refreshing = {
    'hwdec',
    'deinterlace',
    'video-rotate',
    'vf',
    'af',
  };

  /// The entry of the film that was asked for last. Null until mpv has said it,
  /// and from the moment mpv is told to leave it: it may still begin with it then.
  int? _entry;

  /// How many times mpv was told to leave its film.
  int _leaves = 0;

  /// What the engine was told last of the film that is open.
  Duration? _position;
  Duration? _length;
  bool? _isPaused;

  bool _hasOwnChapters = false;

  /// How many jumps are being looked into.
  int _unexplained = 0;

  // What the engine asks for.

  @override
  Future<Object?> command(List<Object?> command) {
    Future<Object?> ask() => _client.command(command);
    return switch (command) {
      ['seek', final double time, ...] => _asked(
        MpvAsk.seek,
        ask,
        to: _durationOf(time),
      ),
      ['frame-step' || 'frame-back-step', ...] => _asked(MpvAsk.frameStep, ask),
      ['stop', ...] => _leave(MpvAsk.stop, ask),
      _ => ask(),
    };
  }

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) {
    Future<Object?> ask() => _client.commandNamed(name, args);
    if (name != 'loadfile') return ask();
    final start = switch (args['options']) {
      {'start': final String start} => double.tryParse(start),
      _ => null,
    };
    final entry = _leave(MpvAsk.load, ask, to: _durationOf(start));
    final leave = _leaves;
    _onAnswer(entry, (answer) {
      if (leave != _leaves) return;
      if (answer case {'playlist_entry_id': final int id}) _entry = id;
    });
    return entry;
  }

  Future<T> _leave<T>(MpvAsk what, Future<T> Function() ask, {Duration? to}) {
    _entry = null;
    _leaves++;
    return _asked(what, ask, to: to);
  }

  @override
  Future<void> setProperty(String name, Object value) {
    Future<void> ask() => _client.setProperty(name, value);
    if (name == 'pause') {
      return _asked(value == true ? MpvAsk.pause : MpvAsk.play, ask);
    }
    if (_refreshing.contains(name)) {
      return _asked(MpvAsk.seek, ask, to: _position);
    }
    return ask();
  }

  @override
  Future<Object?> getProperty(String name) {
    final value = _client.getProperty(name);
    switch (name) {
      case 'time-pos':
        _onAnswer(value, (time) => _position = _durationOf(time) ?? _position);
      case 'duration':
        _onAnswer(value, (length) {
          final isNew = _length == null;
          _length = _durationOf(length) ?? _length;
          // Without a length mpv takes no chapters.
          if (isNew && _length != null) _writeChapters();
        });
    }
    return value;
  }

  Future<T> _asked<T>(MpvAsk what, Future<T> Function() ask, {Duration? to}) {
    _inference.asked(what, skyMonotonicMicros(), to: to);
    final answer = ask();
    void note([Object? _]) => _inference.answered(what, skyMonotonicMicros());
    answer.then(note, onError: note).ignore();
    return answer;
  }

  /// Hears the answer ahead of whoever asked. That one gets it as if nobody had
  /// listened: a step later, what mpv tells next could be first.
  static void _onAnswer<T>(Future<T> answer, void Function(T value) hear) =>
      answer.then(hear, onError: (Object _) {}).ignore();

  // What mpv tells.

  void _see(MpvEvent event) {
    switch (event) {
      case MpvPropertyChange(name: 'pause', value: final bool isPaused):
        final hasChanged = _isPaused != null && _isPaused != isPaused;
        _isPaused = isPaused;
        if (!hasChanged) break;
        _pressed(
          _inference.pauseChanged(
            paused: isPaused,
            nowMicros: skyMonotonicMicros(),
          ),
        );
      case MpvPropertyChange(name: 'chapters', value: final int count)
          when _hasOwnChapters && count != _inference.chapters.length:
        // The film has said more about itself.
        _writeChapters();
      case MpvPropertyChange(:final name, :final value)
          when _unwanted.contains(name) &&
              !const [null, false, 'no'].contains(value):
        _onAnswer(_client.setProperty(name, false), (_) {});
      case MpvStartFile(:final entryId) when entryId == _entry:
        _inference.fileStarted();
      case MpvEndFile(:final entryId, :final reason, :final replacedBy):
        if (entryId == _entry && replacedBy != null) _entry = replacedBy;
        _position = _length = null;
        _hasOwnChapters = false;
        if (reason == MpvEndFileReason.stop) _pressed(_inference.fileStopped());
      case MpvSeek():
        unawaited(_explain());
      default:
    }
  }

  void _pressed(RemoteCommand? command) {
    if (command != null) _controls._onCommand(command);
  }

  /// mpv has jumped. Finds out where to, and what that means. By then it can be at
  /// another film, where it means nothing any more.
  Future<void> _explain() async {
    final file = _controls._fileNow();
    if (file == null) return;
    final from = _position;
    final length = _length ?? Duration.zero;
    _unexplained++;
    final [time, isAtEnd] = await Future.wait([
      _read('time-pos'),
      _read('eof-reached'),
    ]);
    final isThere = identical(file, _controls._fileNow());
    if (_durationOf(time) case final to? when isThere) {
      _position = to;
      final jump = _inference.jumped(
        from: from ?? to,
        to: to,
        length: length,
        isAtEnd: isAtEnd == true,
        isLive: _controls._isLive,
        nowMicros: skyMonotonicMicros(),
      );
      if (jump?.goBackTo case final time?) _controls._goBack(time);
      _pressed(jump?.command);
    }
    _unexplained--;
    if (_unexplained == 0) _controls._onExplained();
  }

  /// The value of [property], null when it has none, or mpv has gone.
  Future<Object?> _read(String property) async {
    try {
      return await _client.getProperty(property);
    } on MpvException {
      return null;
    } on StateError {
      return null;
    }
  }

  /// Puts the chapters of the controls in place of the film's own.
  void _writeChapters() {
    final chapters = _inference.chapters;
    // Once they are gone, the film gets its own back with the next load.
    if (_length == null || chapters.isEmpty && !_hasOwnChapters) return;
    _hasOwnChapters = true;
    _onAnswer(_client.setProperty('chapter-list', chapters), (_) {});
  }

  static Duration? _durationOf(Object? seconds) => seconds is num
      ? Duration(
          microseconds: (seconds * Duration.microsecondsPerSecond).round(),
        )
      : null;

  // The rest just passes.

  @override
  String get clientName => _client.clientName;

  @override
  Map<String, int> get refusedOptions => _client.refusedOptions;

  @override
  Stream<MpvEvent> get events => _client.events;

  @override
  bool get isAlive => _client.isAlive;

  @override
  void observeProperty(String name) => _client.observeProperty(name);

  @override
  Future<void> destroy() => _client.destroy();
}

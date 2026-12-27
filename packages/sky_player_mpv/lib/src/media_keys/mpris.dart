import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:dbus/dbus.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'system_controls.dart';

const _root = 'org.mpris.MediaPlayer2';
const _player = 'org.mpris.MediaPlayer2.Player';

/// The media controls of a Linux desktop: the panel's, the lock screen's, the
/// keyboard's and those of a phone that is paired with the computer.
///
/// They talk to a player over the session bus, by the rules of MPRIS 2.2
/// (specifications.freedesktop.org/mpris-spec). The engine says what plays, and
/// carries out what they ask for. Nothing here waits or fails: without a bus
/// there are no controls.
final class MprisControls implements SystemControls {
  MprisControls({
    required this.appId,
    required this.appName,
    String? desktopEntry,
    required void Function(RemoteCommand command) onCommand,
    required void Function() onRaise,
    required void Function(String line) log,
    this._connect = DBusClient.session,
    int? processId,
  }) : // They run in the engine's zone, also when the bus starts them.
       _onCommand = Zone.current.bindUnaryCallback(onCommand),
       _onRaise = Zone.current.bindCallback(onRaise),
       _log = Zone.current.bindUnaryCallback(log),
       desktopEntry = desktopEntry ?? appId,
       _processId = processId ?? pid;

  final String appId;
  final String appName;

  /// The name of the app's desktop file, by which a desktop finds its icon.
  final String desktopEntry;

  final void Function(RemoteCommand command) _onCommand;
  final void Function() _onRaise;
  final void Function(String line) _log;
  final DBusClient Function() _connect;
  final int _processId;

  _Service? _service;
  Future<void> _lastGone = Future.value();
  bool _isDisposed = false;

  /// The log knows that there is no bus: one line, until it works again.
  bool _hasFailed = false;

  MediaMetadata? _metadata;
  PlayerSnapshot _snapshot = const PlayerSnapshot();

  /// Counts the sources that were opened: each is a track of its own.
  int _track = 0;

  /// The length the desktop knows. Null when there is none to know.
  Duration? _length;

  /// What the desktop was told, and null while it is told nothing.
  Map<String, DBusValue>? _told;
  bool _isTelling = false;

  /// Where a desktop thinks the film is: it counts on from the last position it
  /// heard of.
  PlaybackClock _believed = PlaybackClock.zero;

  /// The clock of the last snapshot, to know a jump by.
  PlaybackClock _lastClock = PlaybackClock.zero;

  /// The length of some films is an estimate, which changes all the time.
  static const _lengthStep = Duration(seconds: 1);

  /// Less than this is no jump: the position moves on by whole pictures.
  static const _smallestJump = Duration(milliseconds: 150);

  MediaMetadata? get metadata => _metadata;
  @override
  set metadata(MediaMetadata? metadata) {
    _metadata = metadata;
    _changed();
  }

  /// The controls appear, or show a new track.
  @override
  void opened(PlayerSnapshot snapshot) {
    if (_isDisposed) return;
    _track++;
    _snapshot = snapshot;
    _length = null;
    // By the specification a new track begins at its start.
    _believed = _lastClock = PlaybackClock.zero;
    if (_service == null) {
      final service = _service = _Service(this);
      _lastGone = service.run(after: _lastGone);
    }
    _changed();
  }

  @override
  void update(PlayerSnapshot snapshot) {
    _snapshot = snapshot;
    _changed();
  }

  /// The controls go.
  @override
  void closed() {
    _service?.end();
    _service = null;
    _told = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    closed();
  }

  /// Tells the desktop once for all that changes now.
  void _changed() {
    if (_isTelling) return;
    _isTelling = true;
    scheduleMicrotask(_tell);
  }

  void _tell() {
    _isTelling = false;
    _measure();
    final told = _told;
    if (told == null) return;
    final properties = _told = _properties;
    _service?.tell(
      changed: {
        for (final MapEntry(:key, :value) in properties.entries)
          if (told[key] != value) key: value,
      },
      jumpedTo: _findJump(),
    );
  }

  /// The position, if the desktop has to hear it: when it thinks the film is
  /// somewhere else.
  Duration? _findJump() {
    final now = skyMonotonicMicros();
    final position = _positionOn(_snapshot.clock, now);
    final believed = _positionOn(_believed, now);
    final isOff = _isJump(position, believed);
    // While a film waits for data the desktop counts on. It hears the position
    // when the film goes on, and not all the while.
    final waits =
        _status == _Status.playing &&
        !_snapshot.clock.playing &&
        !_isJump(position, _positionOn(_lastClock, now));
    final isTold = isOff && !waits;
    // Two clocks are never quite the same. What adds up between them while the
    // film plays is nothing to tell; what adds up frame by frame in a pause is.
    final isInStep = !isOff && _snapshot.clock.playing;
    _believe(isTold || isInStep ? position : believed, now);
    return isTold ? position : null;
  }

  static bool _isJump(Duration a, Duration b) => (a - b).abs() > _smallestJump;

  void _believe(Duration position, int nowMicros) {
    _believed = PlaybackClock(
      anchor: position,
      anchorMicros: nowMicros,
      rate: _snapshot.clock.rate,
      playing: _status == _Status.playing,
    );
    _lastClock = _snapshot.clock;
  }

  /// From now on the desktop is told what changes.
  void _startTelling() {
    _told = _properties;
    _believe(_position, skyMonotonicMicros());
  }

  /// There is no bus, or none any more. The next open tries again.
  void _hasLost(Object error) {
    _service = null;
    _told = null;
    if (_hasFailed) return;
    _hasFailed = true;
    _log('No media controls: $error');
  }

  _Status get _status => switch (_snapshot.state) {
    PlaybackState.idle ||
    PlaybackState.ended ||
    PlaybackState.failed => _Status.stopped,
    PlaybackState.opening ||
    PlaybackState.buffering ||
    PlaybackState.ready => _snapshot.paused ? _Status.paused : _Status.playing,
  };

  void _measure() {
    final known = [
      _snapshot.duration,
      ?_metadata?.duration,
    ].firstWhereOrNull((length) => length > Duration.zero);
    final length = _snapshot.isLive ? null : known;
    final told = _length;
    if (length == null ||
        told == null ||
        (length - told).abs() >= _lengthStep) {
      _length = length;
    }
  }

  /// Where the film is by [clock], which knows nothing of its end.
  Duration _positionOn(PlaybackClock clock, int nowMicros) {
    final position = clock.positionAt(nowMicros);
    final length = _length;
    return length != null && position > length ? length : position;
  }

  Duration get _position => _positionOn(_snapshot.clock, skyMonotonicMicros());

  Map<String, DBusValue> get _rootProperties => {
    'CanQuit': const DBusBoolean(false),
    'CanRaise': const DBusBoolean(true),
    'HasTrackList': const DBusBoolean(false),
    'Identity': DBusString(appName),
    'DesktopEntry': DBusString(desktopEntry),
    'SupportedUriSchemes': DBusArray.string([]),
    'SupportedMimeTypes': DBusArray.string([]),
  };

  /// What the desktop is told of. The position isn't among them: it is only
  /// there to be asked for.
  Map<String, DBusValue> get _properties {
    final rate = _snapshot.clock.rate;
    return {
      'PlaybackStatus': DBusString(_status.text),
      'Rate': DBusDouble(rate),
      // The specification wants 1 and the rate itself between the two. Further
      // apart they would offer speeds that nobody can choose here.
      'MinimumRate': DBusDouble(math.min(rate, 1)),
      'MaximumRate': DBusDouble(math.max(rate, 1)),
      'Metadata': DBusDict.stringVariant(_trackMetadata),
      'Volume': DBusDouble(_snapshot.volume),
      'CanGoNext': DBusBoolean(_metadata?.hasNext ?? false),
      'CanGoPrevious': DBusBoolean(_metadata?.hasPrevious ?? false),
      // GNOME hides a player that can't play.
      'CanPlay': const DBusBoolean(true),
      'CanPause': const DBusBoolean(true),
      'CanSeek': DBusBoolean(_canSeek),
      'CanControl': const DBusBoolean(true),
    };
  }

  DBusObjectPath get _trackId => DBusObjectPath('/track/$_track');

  Map<String, DBusValue> get _trackMetadata {
    final title = _clean(_metadata?.title);
    final subtitle = _clean(_metadata?.subtitle);
    final artwork = _metadata?.artwork;
    return {
      'mpris:trackid': _trackId,
      'xesam:title': DBusString(title.isEmpty ? appName : title),
      // Always there: without it GNOME writes "Unknown artist".
      'xesam:artist': DBusArray.string([if (subtitle.isNotEmpty) subtitle]),
      if (_length case final length?)
        'mpris:length': DBusInt64(length.inMicroseconds),
      if (artwork != null && const {'https', 'file'}.contains(artwork.scheme))
        'mpris:artUrl': DBusString('$artwork'),
    };
  }

  /// A bus cuts off whoever sends it this character.
  static String _clean(String? text) =>
      (text ?? '').replaceAll('\u0000', '').trim();

  void _ask(RemoteAction action, {Duration? position}) =>
      _run(() => _onCommand(RemoteCommand(action, position: position)));

  void _raise() => _run(_onRaise);

  /// Runs the engine's code. What fails there is no matter of the bus.
  void _run(void Function() callback) {
    try {
      callback();
    } on Object catch (error) {
      _log('A media control failed: $error');
    }
  }

  void _playPause() =>
      _ask(_status == _Status.playing ? RemoteAction.pause : RemoteAction.play);

  bool get _canSeek => _snapshot.isSeekable && (_metadata?.canSeek ?? true);

  void _next() {
    if (_metadata?.hasNext ?? false) _ask(RemoteAction.next);
  }

  void _previous() {
    if (_metadata?.hasPrevious ?? false) _ask(RemoteAction.previous);
  }

  void _seek(Duration by) {
    if (!_canSeek) return;
    final position = _position;
    final end = _end;
    final isBeyond = end != null && by > end - position;
    // Of a film in the making the end is only what there is of it by now.
    final isTheEnd = _snapshot.seekableEnd == null;
    if (isBeyond && isTheEnd && (_metadata?.hasNext ?? false)) {
      _next();
    } else if (isBeyond && !isTheEnd && !_snapshot.isLive && end <= position) {
      return;
    } else {
      _seekTo(isBeyond ? end : position + by);
    }
  }

  void _setPosition(DBusObjectPath track, Duration position) {
    final length = _length;
    if (track == _trackId &&
        _canSeek &&
        position >= Duration.zero &&
        (length == null || position <= length)) {
      _seekTo(position);
    }
  }

  Duration? get _end => _snapshot.seekableEnd ?? _length;

  /// Asks for [target], or for what is nearest to it in the film.
  void _seekTo(Duration target) {
    final start = _snapshot.seekableStart ?? Duration.zero;
    final end = _end;
    final position = target < start
        ? start
        : end != null && target > end
        ? end
        : target;
    _ask(RemoteAction.seekTo, position: position);
  }

  List<String> get _names {
    final name = '$_root.${appId.split('.').last}';
    return [name, '$name.instance$_processId'];
  }
}

enum _Status {
  playing('Playing'),
  paused('Paused'),
  stopped('Stopped');

  const _Status(this.text);
  final String text;
}

/// One connection to the bus, from its first byte to its last.
final class _Service {
  _Service(this._controls);

  final MprisControls _controls;
  late final _object = _MprisObject(_controls, this);

  final _end = Completer<void>();

  /// The name it has on the bus.
  String? _name;

  /// How long the bus may take over an answer. It is on this computer.
  static const _patience = Duration(seconds: 10);

  /// A zone of its own: when a bus dies, some errors of the package reach
  /// nobody else.
  late final _zone = Zone.current.fork(
    specification: ZoneSpecification(
      handleUncaughtError: (_, _, _, error, _) => _fail(error),
    ),
  );

  bool get hasEnded => _end.isCompleted;

  void end() {
    if (!hasEnded) _end.complete();
  }

  /// The bus has failed. Until a service ends it is the one the controls have.
  void _fail(Object error) {
    if (hasEnded) return;
    end();
    _controls._hasLost(error);
  }

  /// Is on the bus until [end]. It begins [after] the service before it, which
  /// had the same name, and its future ends when it has left the bus.
  Future<void> run({required Future<void> after}) {
    final gone = Completer<void>();
    _zone.run(() async {
      await after;
      try {
        if (!hasEnded) await _live();
      } finally {
        gone.complete();
      }
    });
    return gone.future;
  }

  Future<void> _live() async {
    DBusClient? client;
    try {
      client = _controls._connect();
      await _appear(client).timeout(_patience);
    } on Object catch (error) {
      _fail(error);
    }
    await _end.future;
    if (client != null) await _leave(client);
  }

  /// Gives the name back before it closes. So a call that is still on its way
  /// gets its answer, and the next film finds the name free.
  Future<void> _leave(DBusClient client) async {
    try {
      if (_name case final name?) {
        await client.releaseName(name).timeout(_patience);
      }
    } on Object {
      // The bus has gone, and the name with it.
    }
    await client.close();
  }

  /// Takes a name. A desktop reads everything as soon as it sees one, so all is
  /// ready before that, and no change can get lost in between.
  Future<void> _appear(DBusClient client) async {
    await client.registerObject(_object);
    if (hasEnded) return;
    _controls._startTelling();
    final names = _controls._names;
    for (final name in names) {
      final reply = await client.requestName(
        name,
        flags: {DBusRequestNameFlag.doNotQueue},
      );
      if (reply == DBusRequestNameReply.primaryOwner) {
        _name = name;
        _controls._hasFailed = false;
        return;
      }
    }
    throw StateError('${names.join(' and ')} are taken');
  }

  void tell({
    required Map<String, DBusValue> changed,
    required Duration? jumpedTo,
  }) {
    _zone.run(() {
      if (changed.isNotEmpty) {
        unawaited(
          _object.emitPropertiesChanged(_player, changedProperties: changed),
        );
      }
      if (jumpedTo != null) {
        final position = DBusInt64(jumpedTo.inMicroseconds);
        unawaited(_object.emitSignal(_player, 'Seeked', [position]));
      }
    });
  }
}

/// The player as others see it on the bus.
final class _MprisObject extends DBusObject {
  _MprisObject(this._controls, this._service)
    : super(DBusObjectPath('/org/mpris/MediaPlayer2'));

  final MprisControls _controls;
  final _Service _service;

  /// The methods, and the types of what they take.
  static const _rootMethods = {'Raise': '', 'Quit': ''};
  static const _playerMethods = {
    'Next': '',
    'Previous': '',
    'Pause': '',
    'PlayPause': '',
    'Stop': '',
    'Play': '',
    'Seek': 'x',
    'SetPosition': 'ox',
  };

  Map<String, DBusValue>? _propertiesOf(String interface) =>
      switch (interface) {
        _root => _controls._rootProperties,
        _player => {
          ..._controls._properties,
          'Position': DBusInt64(_controls._position.inMicroseconds),
        },
        _ => null,
      };

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    final DBusMethodCall(:interface, :name, :values) = methodCall;
    final methods = switch (interface) {
      _root => _rootMethods,
      _player => _playerMethods,
      // A call may leave the interface out.
      null => {..._rootMethods, ..._playerMethods},
      _ => null,
    };
    if (methods == null) return DBusMethodErrorResponse.unknownInterface();
    final signature = methods[name];
    if (signature == null) return DBusMethodErrorResponse.unknownMethod();
    if (methodCall.signature.value != signature) {
      return DBusMethodErrorResponse.invalidArgs();
    }
    if (name == 'Quit') return DBusMethodErrorResponse.notSupported();
    // Else the film this was meant for is closed.
    if (!_service.hasEnded) _call(name, values);
    return DBusMethodSuccessResponse();
  }

  void _call(String name, List<DBusValue> values) {
    switch (name) {
      case 'Raise':
        _controls._raise();
      case 'Next':
        _controls._next();
      case 'Previous':
        _controls._previous();
      case 'Pause':
        _controls._ask(RemoteAction.pause);
      case 'PlayPause':
        _controls._playPause();
      case 'Stop':
        _controls._ask(RemoteAction.stop);
      case 'Play':
        _controls._ask(RemoteAction.play);
      case 'Seek':
        _controls._seek(Duration(microseconds: values.single.asInt64()));
      case 'SetPosition':
        _controls._setPosition(
          values.first.asObjectPath(),
          Duration(microseconds: values.last.asInt64()),
        );
    }
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      switch (_propertiesOf(interface)) {
        final properties? => DBusGetAllPropertiesResponse(properties),
        null => DBusMethodErrorResponse.unknownInterface(),
      };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final properties = _propertiesOf(interface);
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    final value = properties[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  /// Nothing can be set from here. A rate of 0 is a pause by the specification.
  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    if (interface == _player &&
        name == 'Rate' &&
        value == const DBusDouble(0)) {
      return handleMethodCall(
        const DBusMethodCall(sender: null, interface: _player, name: 'Pause'),
      );
    }
    final properties = _propertiesOf(interface);
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    return properties.containsKey(name)
        ? DBusMethodErrorResponse.propertyReadOnly()
        : DBusMethodErrorResponse.unknownProperty();
  }

  /// Tools and scripts ask for this before they call anything.
  @override
  List<DBusIntrospectInterface> introspect() => [
    _describe(_root, _rootMethods),
    _describe(
      _player,
      _playerMethods,
      signals: [
        DBusIntrospectSignal('Seeked', args: [_argument('x', isIn: false)]),
      ],
    ),
  ];

  DBusIntrospectInterface _describe(
    String interface,
    Map<String, String> methods, {
    List<DBusIntrospectSignal> signals = const [],
  }) => DBusIntrospectInterface(
    interface,
    methods: [
      for (final MapEntry(key: name, value: types) in methods.entries)
        DBusIntrospectMethod(
          name,
          args: [for (final type in types.split('')) _argument(type)],
        ),
    ],
    signals: signals,
    properties: [
      for (final MapEntry(key: name, :value) in _propertiesOf(
        interface,
      )!.entries)
        DBusIntrospectProperty(
          name,
          value.signature,
          access: DBusPropertyAccess.read,
        ),
    ],
  );

  static DBusIntrospectArgument _argument(String type, {bool isIn = true}) =>
      DBusIntrospectArgument(
        DBusSignature(type),
        isIn ? DBusArgumentDirection.in_ : DBusArgumentDirection.out,
      );
}

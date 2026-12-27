import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/media_keys/mpris.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const _root = 'org.mpris.MediaPlayer2';
const _player = 'org.mpris.MediaPlayer2.Player';
const _name = 'org.mpris.MediaPlayer2.player';
final _path = DBusObjectPath('/org/mpris/MediaPlayer2');

const _minute = Duration(minutes: 1);
const _second = Duration(seconds: 1);
const _length = Duration(minutes: 40);

/// What the engine says first of a new source.
PlayerSnapshot get _opening => const PlayerSnapshot().opening();

/// A client that signs in as somebody, which the package can't find out by
/// itself on a Mac.
DBusClient _clientOf(DBusAddress address) =>
    DBusClient(address, authClient: DBusAuthClient(uid: '1000'));

/// A desktop's end of the bus: it finds the players, reads what they show,
/// calls them and hears what they say, as GNOME, KDE and playerctl do.
final class _Desktop {
  _Desktop._(this.client);

  static Future<_Desktop> on(DBusAddress address) async {
    final desktop = _Desktop._(_clientOf(address));
    final client = desktop.client;
    client.nameOwnerChanged.listen((event) {
      if (!event.name.startsWith('$_root.')) return;
      if (event.newOwner == null) {
        desktop.players.remove(event.name);
      } else {
        desktop.players.add(event.name);
        desktop.onPlayer?.call(event.name);
      }
      desktop._changes.add(null);
    });
    DBusSignalStream(client, path: _path).listen((signal) {
      desktop.heard.add(switch (signal.name) {
        'PropertiesChanged' => signal.values[1].toNative(),
        final other => '$other ${signal.values.single.toNative()}',
      });
      desktop.speakers.add(signal.sender!);
      desktop._changes.add(null);
    });
    // Once this is answered, the bus knows what the client listens to.
    await client.ping();
    return desktop;
  }

  final DBusClient client;
  final _changes = StreamController<void>.broadcast();

  /// The names of the players there are now.
  final players = <String>[];
  void Function(String name)? onPlayer;

  /// What the players said, in order: the properties that changed, or a signal
  /// and its value. And who said it.
  final heard = <Object?>[];
  final speakers = <String>[];

  /// Waits until [isSo], which only something from the bus can bring about.
  Future<void> until(bool Function() isSo) async {
    while (!isSo()) {
      await _changes.stream.first;
    }
  }

  DBusRemoteObject at(String name) =>
      DBusRemoteObject(client, name: name, path: _path);

  Future<Map<String, Object?>> all(
    String interface, {
    String name = _name,
  }) async => {
    for (final MapEntry(:key, :value) in (await at(
      name,
    ).getAllProperties(interface)).entries)
      key: value.toNative(),
  };

  Future<Object?> get(String property, {String name = _name}) async =>
      (await at(name).getProperty(_player, property)).toNative();

  Future<Map<Object?, Object?>> metadata({String name = _name}) async =>
      (await get('Metadata', name: name))! as Map<Object?, Object?>;

  Future<void> call(
    String method, [
    List<DBusValue> values = const [],
    String name = _name,
  ]) async {
    final reply = await at(name).callMethod(_player, method, values);
    expect(reply.returnValues, isEmpty);
  }

  Future<void> seek(Duration by) =>
      call('Seek', [DBusInt64(by.inMicroseconds)]);

  Future<DBusObjectPath> track() async =>
      (await metadata())['mpris:trackid']! as DBusObjectPath;

  Future<void> setPosition(Duration to, {DBusObjectPath? of}) async =>
      call('SetPosition', [of ?? await track(), DBusInt64(to.inMicroseconds)]);
}

/// A client that says when it is connected, and when it has left.
final class _WatchedClient extends DBusClient {
  _WatchedClient(super.address, {this.onConnected, this.onGone})
    : super(authClient: DBusAuthClient(uid: '1000'));

  final void Function()? onConnected;
  final void Function()? onGone;

  @override
  Future<void> registerObject(DBusObject object) async {
    await super.registerObject(object);
    onConnected?.call();
  }

  @override
  Future<void> close() async {
    await super.close();
    onGone?.call();
  }
}

/// A bus that takes the call and never answers.
final class _MuteClient extends DBusClient {
  _MuteClient() : super(DBusAddress.unix(path: '/none'));

  bool isClosed = false;

  @override
  Future<void> registerObject(DBusObject object) => Completer<void>().future;

  @override
  Future<void> close() async => isClosed = true;
}

void main() {
  late Directory folder;
  late DBusServer bus;
  late DBusAddress address;
  late _Desktop desktop;
  late List<RemoteCommand> commands;
  late List<String> log;
  late StreamController<void> logged;
  late int raised;
  final made = <MprisControls>[];

  /// Milliseconds go by on the player's clock.
  void later(int ms) =>
      debugMonotonicMicros = debugMonotonicMicros! + ms * 1000;

  MprisControls controlsWith({
    String appId = 'org.example.player',
    String? desktopEntry,
    DBusClient Function()? connect,
    void Function(RemoteCommand command)? onCommand,
    int processId = 77,
  }) {
    final controls = MprisControls(
      appId: appId,
      appName: 'The Player',
      desktopEntry: desktopEntry,
      onCommand: onCommand ?? commands.add,
      onRaise: () => raised++,
      log: (line) {
        log.add(line);
        logged.add(null);
      },
      connect: connect ?? () => _clientOf(address),
      processId: processId,
    );
    made.add(controls);
    return controls;
  }

  Future<void> untilLogged() async {
    while (log.isEmpty) {
      await logged.stream.first;
    }
  }

  /// A film at [position] that plays, or does what else is asked for.
  PlayerSnapshot film(
    Duration position, {
    PlaybackState state = PlaybackState.ready,
    bool paused = false,
    double rate = 1,
    Duration duration = _length,
    bool isSeekable = true,
    double volume = 1,
  }) => PlayerSnapshot(
    state: state,
    paused: paused,
    clock: PlaybackClock(
      anchor: position,
      anchorMicros: skyMonotonicMicros(),
      rate: rate,
      playing: state == PlaybackState.ready && !paused,
    ),
    duration: duration,
    isSeekable: isSeekable,
    volume: volume,
  );

  /// A player that has opened a film and is on the bus.
  Future<MprisControls> open({
    PlayerSnapshot? snapshot,
    MediaMetadata? metadata = const MediaMetadata(title: 'Film'),
  }) async {
    final controls = controlsWith()
      ..metadata = metadata
      ..opened(_opening)
      ..update(snapshot ?? film(_minute));
    await desktop.until(() => desktop.players.contains(_name));
    return controls;
  }

  /// All the desktop has heard until now. A change of the test's own goes out
  /// behind it, so nothing can still be on its way.
  Future<List<Object?>> heardFrom(MprisControls controls) async {
    await null;
    final MediaMetadata(:title, :hasNext, :hasPrevious) = controls.metadata!;
    controls.metadata = MediaMetadata(
      title: title,
      hasNext: hasNext,
      hasPrevious: !hasPrevious,
    );
    bool isMark(Object? what) =>
        what is Map && what.length == 1 && what.containsKey('CanGoPrevious');
    await desktop.until(() => desktop.heard.any(isMark));
    return desktop.heard.takeWhile((what) => !isMark(what)).toList();
  }

  setUp(() async {
    debugMonotonicMicros = 1000000;
    commands = [];
    log = [];
    logged = StreamController.broadcast();
    raised = 0;
    folder = await Directory.systemTemp.createTemp('bus');
    bus = DBusServer();
    address = await bus.listenAddress(
      DBusAddress.unix(path: '${folder.path}/s'),
    );
    desktop = await _Desktop.on(address);
  });

  tearDown(() async {
    debugMonotonicMicros = null;
    for (final controls in made) {
      controls.dispose();
    }
    made.clear();
    await desktop.client.close();
    await bus.close();
    await folder.delete(recursive: true);
  });

  group('on the bus', () {
    test('it appears with the first open and goes with stop', () async {
      var connections = 0;
      final controls = controlsWith(
        connect: () {
          connections++;
          return _clientOf(address);
        },
      );
      controls
        ..metadata = const MediaMetadata(title: 'Film')
        ..update(const PlayerSnapshot());
      await desktop.client.ping();
      expect(connections, 0);

      controls.opened(_opening);
      await desktop.until(() => desktop.players.contains(_name));
      controls
        ..update(film(_minute, paused: true))
        ..closed();
      await desktop.until(() => desktop.players.isEmpty);
      controls.update(film(_minute));
      expect(desktop.heard, isEmpty);

      controls.opened(_opening);
      await desktop.until(() => desktop.players.contains(_name));
      controls
        ..dispose()
        ..opened(_opening);
      await desktop.until(() => desktop.players.isEmpty);
      await desktop.client.ping();
      expect(connections, 2);
      expect(log, isEmpty);
    });

    test('all a desktop reads is there as soon as the name is', () async {
      final read = Completer<List<Map<String, Object?>>>();
      desktop.onPlayer = (name) => read.complete(
        Future.wait([desktop.all(_root), desktop.all(_player)]),
      );
      controlsWith()
        ..metadata = MediaMetadata(
          title: 'A Show',
          subtitle: 'S1 E2',
          artwork: Uri.parse('https://img.test/a%20b.jpg'),
          duration: _length,
          hasNext: true,
        )
        ..opened(film(_minute, volume: 0.5));
      final [root, player] = await read.future;
      expect(root, {
        'CanQuit': false,
        'CanRaise': true,
        'HasTrackList': false,
        'Identity': 'The Player',
        'DesktopEntry': 'org.example.player',
        'SupportedUriSchemes': <Object?>[],
        'SupportedMimeTypes': <Object?>[],
      });
      final metadata = player.remove('Metadata')! as Map<Object?, Object?>;
      final track = metadata.remove('mpris:trackid')! as DBusObjectPath;
      // The specification keeps that place for itself.
      expect(track.value, isNot(startsWith('/org/mpris')));
      expect(metadata, {
        'xesam:title': 'A Show',
        'xesam:artist': ['S1 E2'],
        'mpris:length': _length.inMicroseconds,
        'mpris:artUrl': 'https://img.test/a%20b.jpg',
      });
      expect(player, {
        'PlaybackStatus': 'Playing',
        'Rate': 1.0,
        'MinimumRate': 1.0,
        'MaximumRate': 1.0,
        'Volume': 0.5,
        'Position': _minute.inMicroseconds,
        'CanGoNext': true,
        'CanGoPrevious': false,
        'CanPlay': true,
        'CanPause': true,
        'CanSeek': true,
        'CanControl': true,
      });
    });

    test('its name is the last part of the app id', () async {
      for (final (appId, name) in [
        ('org.example.My-App', 'My-App'),
        ('plain_player', 'plain_player'),
      ]) {
        final controls = controlsWith(appId: appId)..opened(_opening);
        await desktop.until(() => desktop.players.isNotEmpty);
        expect(desktop.players, ['$_root.$name']);
        final root = await desktop.all(_root, name: '$_root.$name');
        expect(root['DesktopEntry'], appId);
        controls.dispose();
        await desktop.until(() => desktop.players.isEmpty);
      }
    });

    test('a desktop file of another name is named as it is', () async {
      controlsWith(desktopEntry: 'the-player').opened(_opening);
      await desktop.until(() => desktop.players.isNotEmpty);
      expect(desktop.players, ['$_root.player']);
      final root = await desktop.all(_root, name: '$_root.player');
      expect(root['DesktopEntry'], 'the-player');
    });

    test('a second copy of the app disturbs nobody', () async {
      final first = await open();
      final others = <RemoteCommand>[];
      final second = controlsWith(processId: 4711, onCommand: others.add)
        ..metadata = const MediaMetadata(title: 'Another')
        ..opened(film(_second, paused: true));
      const other = '$_name.instance4711';
      await desktop.until(() => desktop.players.contains(other));
      expect((await desktop.metadata())['xesam:title'], 'Film');
      expect((await desktop.metadata(name: other))['xesam:title'], 'Another');

      await desktop.call('PlayPause', const [], other);
      expect(commands, isEmpty);
      expect(others, const [RemoteCommand(RemoteAction.play)]);
      await desktop.call('PlayPause');
      expect(commands, const [RemoteCommand(RemoteAction.pause)]);
      expect(others, hasLength(1));

      second.update(film(_second));
      first.update(film(_minute, paused: true));
      await desktop.until(() => desktop.heard.length == 2);
      expect(desktop.speakers.toSet(), hasLength(2));
      first.dispose();
      await desktop.until(() => desktop.players.length == 1);
      expect(await desktop.get('PlaybackStatus', name: other), 'Playing');
    });

    test('it describes itself to tools that ask', () async {
      await open();
      final node = await desktop.at(_name).introspect();
      Map<String, String> methodsOf(String interface) => {
        for (final method
            in node.interfaces.singleWhere((i) => i.name == interface).methods)
          method.name: [for (final arg in method.args) arg.type.value].join(),
      };
      expect(methodsOf(_root), {'Raise': '', 'Quit': ''});
      expect(methodsOf(_player), {
        'Next': '',
        'Previous': '',
        'Pause': '',
        'PlayPause': '',
        'Stop': '',
        'Play': '',
        'Seek': 'x',
        'SetPosition': 'ox',
      });
      final player = node.interfaces.singleWhere((i) => i.name == _player);
      final types = {for (final p in player.properties) p.name: p.type.value};
      expect(types.keys.toSet(), (await desktop.all(_player)).keys.toSet());
      expect(types['Metadata'], 'a{sv}');
      expect(types['Position'], 'x');
      expect(player.properties.map((p) => p.access).toSet(), {
        DBusPropertyAccess.read,
      });
      expect(player.signals.single.name, 'Seeked');
    });
  });

  group('what it shows', () {
    test('the status follows the snapshot', () async {
      final controls = await open();
      for (final (state, paused, status) in [
        (PlaybackState.opening, false, 'Playing'),
        (PlaybackState.opening, true, 'Paused'),
        (PlaybackState.buffering, false, 'Playing'),
        (PlaybackState.buffering, true, 'Paused'),
        (PlaybackState.ready, false, 'Playing'),
        (PlaybackState.ready, true, 'Paused'),
        (PlaybackState.ended, false, 'Stopped'),
        (PlaybackState.failed, false, 'Stopped'),
        (PlaybackState.idle, false, 'Stopped'),
      ]) {
        controls.update(film(_minute, state: state, paused: paused));
        expect(await desktop.get('PlaybackStatus'), status, reason: '$state');
      }
    });

    test('next is offered only when the metadata has it', () async {
      final controls = await open();
      for (final (hasNext, hasPrevious) in [
        (true, false),
        (false, true),
        (true, true),
        (false, false),
      ]) {
        controls.metadata = MediaMetadata(
          title: 'Film',
          hasNext: hasNext,
          hasPrevious: hasPrevious,
        );
        expect(await desktop.get('CanGoNext'), hasNext);
        expect(await desktop.get('CanGoPrevious'), hasPrevious);
      }
      controls.metadata = null;
      expect(await desktop.get('CanGoNext'), isFalse);
    });

    test('seeking is offered only when it works', () async {
      final controls = await open();
      expect(await desktop.get('CanSeek'), isTrue);
      controls.update(film(_minute, isSeekable: false));
      expect(await desktop.get('CanSeek'), isFalse);
    });

    test('a track id is new for each open', () async {
      final controls = await open();
      final seen = {await desktop.track()};
      for (var i = 0; i < 3; i++) {
        controls.opened(_opening);
        seen.add(await desktop.track());
      }
      controls.closed();
      await desktop.until(() => desktop.players.isEmpty);
      controls.opened(_opening);
      await desktop.until(() => desktop.players.isNotEmpty);
      seen.add(await desktop.track());
      expect(seen, hasLength(5));
    });

    test('any title goes through', () async {
      final controls = await open();
      for (final title in [
        '"Quoted" & <b>bold</b> \'n\' \\more',
        'two\nlines\tand a tab',
        '\u0641\u064A\u0644\u0645 \u200F(2024)\u200F',
        '\u{1F3AC} \u{1F1EE}\u{1F1F3}',
        '${'long ' * 400}title',
      ]) {
        controls.metadata = MediaMetadata(title: title, subtitle: title);
        final metadata = await desktop.metadata();
        expect(metadata['xesam:title'], title);
        expect(metadata['xesam:artist'], [title]);
      }
      // A bus cuts off a client that sends one of these.
      controls.metadata = const MediaMetadata(title: 'a\u0000b\uD83C');
      expect((await desktop.metadata())['xesam:title'], 'ab\uFFFD');
    });

    test('without a title it shows the name of the app', () async {
      final controls = await open(metadata: null);
      expect((await desktop.metadata())['xesam:title'], 'The Player');
      expect((await desktop.metadata())['xesam:artist'], isEmpty);
      controls.metadata = const MediaMetadata(title: ' ', subtitle: ' ');
      expect((await desktop.metadata())['xesam:title'], 'The Player');
      expect((await desktop.metadata())['xesam:artist'], isEmpty);
    });

    test('only addresses a desktop may load go out as the picture', () async {
      final controls = await open();
      for (final (address, isShown) in [
        ('https://img.test/a.jpg?w=1&h=2', true),
        ('file:///home/me/a%20picture.jpg', true),
        ('http://img.test/a.jpg', false),
        ('data:image/png;base64,AAAA', false),
        ('asset/a.jpg', false),
        ('', false),
      ]) {
        controls.metadata = MediaMetadata(
          title: 'Film',
          artwork: Uri.parse(address),
        );
        final metadata = await desktop.metadata();
        expect(metadata['mpris:artUrl'], isShown ? address : null);
      }
    });

    test('the position is worked out when it is asked for', () async {
      await open(snapshot: film(_minute, rate: 1.5));
      later(10000);
      expect(
        await desktop.get('Position'),
        (_minute + _second * 15).inMicroseconds,
      );
      expect(await desktop.get('Rate'), 1.5);
      // It never runs past the end.
      later(_length.inMilliseconds);
      expect(await desktop.get('Position'), _length.inMicroseconds);
    });

    test('the rate lies between its limits, and 1 does, too', () async {
      final controls = await open();
      for (final (rate, slowest, fastest) in [
        (1.5, 1.0, 1.5),
        (0.25, 0.25, 1.0),
        (1.0, 1.0, 1.0),
      ]) {
        controls.update(film(_minute, rate: rate));
        final player = await desktop.all(_player);
        expect(player['Rate'], rate);
        expect(player['MinimumRate'], slowest);
        expect(player['MaximumRate'], fastest);
      }
    });

    test('a length is there only when it is known', () async {
      final controls = await open(
        snapshot: film(_minute, duration: Duration.zero),
      );
      expect(await desktop.metadata(), isNot(contains('mpris:length')));
      // What the app knows of the film, until the film says so itself.
      controls.metadata = const MediaMetadata(title: 'F', duration: _length);
      expect(
        (await desktop.metadata())['mpris:length'],
        _length.inMicroseconds,
      );
      const real = Duration(minutes: 41);
      controls.update(film(_minute, duration: real));
      expect((await desktop.metadata())['mpris:length'], real.inMicroseconds);
      controls.update(
        film(_minute, duration: Duration.zero).copyWith(isLive: true),
      );
      expect(await desktop.metadata(), isNot(contains('mpris:length')));
    });
  });

  group('what it says', () {
    test('nothing goes out while a film simply plays', () async {
      final controls = await open();
      var position = _minute;
      for (var i = 0; i < 2000; i++) {
        later(250);
        // mpv's clock and the computer's never quite agree, and mpv counts
        // whole pictures.
        position += const Duration(milliseconds: 251);
        final behind = Duration(milliseconds: i.isEven ? 0 : 42);
        controls.update(
          film(position - behind).copyWith(
            buffered: position + _second * (i % 7),
            duration: _length + Duration(milliseconds: i % 900),
          ),
        );
        await null;
      }
      expect(await heardFrom(controls), isEmpty);
    });

    test('only what really changed goes out', () async {
      final controls = await open();
      controls.update(film(_minute, volume: 0.3));
      await null;
      controls.update(film(_minute, volume: 0.3, rate: 2));
      await null;
      controls
        ..update(film(_minute, volume: 0.3, rate: 2))
        ..metadata = const MediaMetadata(title: 'Film');
      await null;
      controls.metadata = const MediaMetadata(title: 'Film', hasNext: true);
      await null;
      controls.update(film(_minute, volume: 0.3, rate: 2, paused: true));
      expect(await heardFrom(controls), [
        {'Volume': 0.3},
        {'Rate': 2.0, 'MaximumRate': 2.0},
        {'CanGoNext': true},
        {'PlaybackStatus': 'Paused'},
      ]);
    });

    test('a new film is told at once and in one piece', () async {
      final controls = await open();
      controls
        ..metadata = const MediaMetadata(title: 'Next', hasNext: true)
        ..opened(_opening);
      final [change as Map<Object?, Object?>] = await heardFrom(controls);
      expect(change.keys.toSet(), {'Metadata', 'CanGoNext', 'CanSeek'});
      final metadata = change['Metadata']! as Map<Object?, Object?>;
      expect(metadata['xesam:title'], 'Next');
      expect(metadata, isNot(contains('mpris:length')));
    });

    test('a length that arrives late is told, small steps are not', () async {
      final controls = await open(
        snapshot: film(_minute, duration: Duration.zero),
      );
      for (final more in [0, 900, 2000, 1100]) {
        controls.update(
          film(_minute, duration: _length + Duration(milliseconds: more)),
        );
        await null;
      }
      final lengths = [
        for (final change in await heardFrom(controls))
          ((change! as Map<Object?, Object?>)['Metadata']!
              as Map<Object?, Object?>)['mpris:length'],
      ];
      expect(lengths, [
        _length.inMicroseconds,
        (_length + _second * 2).inMicroseconds,
      ]);
    });

    test('a jump is told, also one of 200 ms', () async {
      final controls = await open();
      later(250);
      const to = Duration(minutes: 1, milliseconds: 450);
      controls.update(film(to));
      await null;
      later(1000);
      controls.update(film(_second * 5));
      expect(await heardFrom(controls), [
        'Seeked ${to.inMicroseconds}',
        'Seeked ${(_second * 5).inMicroseconds}',
      ]);
    });

    test('a jump at another speed is told, and playing on is not', () async {
      final controls = await open(snapshot: film(_minute, rate: 1.5));
      later(1000);
      controls.update(film(_minute + _second * 1.5, rate: 1.5));
      await null;
      later(1000);
      controls.update(film(_minute + _second * 6, rate: 1.5));
      expect(await heardFrom(controls), [
        'Seeked ${(_second * 66).inMicroseconds}',
      ]);
    });

    test('a seek is told when it begins, and when it has taken long', () async {
      final controls = await open();
      const to = Duration(minutes: 30);
      controls.update(film(_minute).seeking(to));
      await null;
      // A desktop counts on meanwhile.
      later(4000);
      controls.update(film(_minute).seeking(to).copyWith(buffered: to));
      await null;
      controls.update(film(to));
      expect(await heardFrom(controls), [
        'Seeked ${to.inMicroseconds}',
        'Seeked ${to.inMicroseconds}',
      ]);
    });

    test('a film that waited for data says where it is', () async {
      final controls = await open();
      later(1000);
      final at = _minute + _second;
      controls.update(film(at, state: PlaybackState.buffering));
      await null;
      later(3000);
      controls.update(
        film(at, state: PlaybackState.buffering).copyWith(buffered: at),
      );
      await null;
      // Whoever asks hears it, and nobody is told so far.
      expect(await desktop.get('Position'), at.inMicroseconds);
      expect(desktop.heard, isEmpty);
      later(1000);
      controls.update(film(at));
      expect(await heardFrom(controls), ['Seeked ${at.inMicroseconds}']);
    });

    test('a pause while it waits for data says where it is', () async {
      final controls = await open();
      controls.update(film(_minute, state: PlaybackState.buffering));
      await null;
      later(3000);
      controls.update(
        film(_minute, state: PlaybackState.buffering, paused: true),
      );
      expect(await heardFrom(controls), [
        {'PlaybackStatus': 'Paused'},
        'Seeked ${_minute.inMicroseconds}',
      ]);
    });

    test('single frames add up', () async {
      final controls = await open(snapshot: film(_minute, paused: true));
      for (var i = 1; i <= 5; i++) {
        later(1000);
        final at = _minute + Duration(milliseconds: 42 * i);
        controls.update(film(at, paused: true));
        await null;
      }
      const at = Duration(minutes: 1, milliseconds: 42 * 4);
      expect(await heardFrom(controls), ['Seeked ${at.inMicroseconds}']);
    });

    test('the end of a film is no jump', () async {
      final controls = await open(snapshot: film(_length - _second));
      // It stands at the last picture for a moment, where a desktop counts on.
      later(1400);
      final last = _length - const Duration(milliseconds: 65);
      controls.update(film(last, state: PlaybackState.ended));
      expect(await heardFrom(controls), [
        {'PlaybackStatus': 'Stopped'},
      ]);
    });

    test('a film that begins in the middle says so', () async {
      final controls = await open();
      const start = Duration(minutes: 12);
      controls.opened(const PlayerSnapshot().opening(start: start));
      final [change, jump] = await heardFrom(controls);
      expect(change! as Map<Object?, Object?>, contains('Metadata'));
      expect(jump, 'Seeked ${start.inMicroseconds}');
    });
  });

  group('what it asks for', () {
    test('PlayPause while playing asks for pause', () async {
      final controls = await open();
      Future<RemoteCommand> press(PlayerSnapshot snapshot) async {
        controls.update(snapshot);
        commands.clear();
        await desktop.call('PlayPause');
        return commands.single;
      }

      const pause = RemoteCommand(RemoteAction.pause);
      const play = RemoteCommand(RemoteAction.play);
      expect(await press(film(_minute)), pause);
      expect(await press(film(_minute, state: PlaybackState.buffering)), pause);
      expect(await press(film(_minute, paused: true)), play);
      expect(await press(film(_length, state: PlaybackState.ended)), play);
    });

    test('each button asks for its own', () async {
      await open(
        metadata: const MediaMetadata(
          title: 'Film',
          hasNext: true,
          hasPrevious: true,
        ),
      );
      for (final (method, action) in [
        ('Play', RemoteAction.play),
        ('Pause', RemoteAction.pause),
        ('Stop', RemoteAction.stop),
        ('Next', RemoteAction.next),
        ('Previous', RemoteAction.previous),
      ]) {
        commands.clear();
        await desktop.call(method);
        expect(commands, [RemoteCommand(action)], reason: method);
      }
    });

    test('Raise asks for the window', () async {
      await open();
      await desktop.at(_name).callMethod(_root, 'Raise', const []);
      expect(raised, 1);
      expect(commands, isEmpty);
    });

    RemoteCommand seekTo(Duration position) =>
        RemoteCommand(RemoteAction.seekTo, position: position);

    test('SetPosition asks for seekTo', () async {
      await open();
      await desktop.setPosition(_second * 30);
      await desktop.setPosition(Duration.zero);
      await desktop.setPosition(_length);
      expect(commands, [
        seekTo(_second * 30),
        seekTo(Duration.zero),
        seekTo(_length),
      ]);
    });

    test('SetPosition outside the film or for another is ignored', () async {
      final controls = await open();
      final track = await desktop.track();
      await desktop.setPosition(-_second);
      await desktop.setPosition(_length + const Duration(microseconds: 1));
      await desktop.setPosition(_second, of: DBusObjectPath('/another/track'));
      controls.opened(film(Duration.zero));
      await desktop.setPosition(_second, of: track);
      expect(commands, isEmpty);
    });

    test('Seek goes on from where the film is now', () async {
      await open();
      later(10000);
      await desktop.seek(_second * 30);
      await desktop.seek(-_second * 30);
      await desktop.seek(-_length);
      expect(commands, [
        seekTo(_second * 100),
        seekTo(_second * 40),
        seekTo(Duration.zero),
      ]);
    });

    /// The furthest a call can ask for.
    const far = Duration(microseconds: 0x7FFFFFFFFFFFFFFF);

    test('Seek beyond the end asks for next, or for the end', () async {
      final controls = await open();
      await desktop.seek(_length);
      await desktop.seek(far);
      expect(commands, [seekTo(_length), seekTo(_length)]);

      commands.clear();
      controls.metadata = const MediaMetadata(title: 'Film', hasNext: true);
      await desktop.seek(_length);
      await desktop.seek(far);
      // Just to the end is not beyond it.
      await desktop.seek(_length - _minute);
      expect(commands, [
        const RemoteCommand(RemoteAction.next),
        const RemoteCommand(RemoteAction.next),
        seekTo(_length),
      ]);
    });

    test('on a live stream both stay inside the window', () async {
      const start = Duration(hours: 1);
      const end = Duration(hours: 2);
      final live = film(
        const Duration(minutes: 115),
        duration: Duration.zero,
      ).copyWith(isLive: true, seekableStart: start, seekableEnd: end);
      await open(
        snapshot: live,
        metadata: const MediaMetadata(title: 'Channel', hasNext: true),
      );
      await desktop.seek(_minute * 10);
      await desktop.seek(far);
      await desktop.seek(-_minute * 10);
      await desktop.seek(-far);
      await desktop.setPosition(_minute);
      expect(commands, [
        seekTo(end),
        seekTo(end),
        seekTo(const Duration(minutes: 105)),
        seekTo(start),
        seekTo(start),
      ]);
    });

    test('of a film in the making both stay inside what there is', () async {
      PlayerSnapshot making(Duration position) => film(
        position,
        duration: Duration.zero,
      ).copyWith(seekableStart: _minute, seekableEnd: _minute * 30);
      final controls = await open(
        snapshot: making(_minute * 25),
        metadata: const MediaMetadata(title: 'Film', hasNext: true),
      );
      expect(await desktop.get('CanSeek'), isTrue);
      await desktop.seek(_minute * 10);
      await desktop.seek(-_minute * 10);
      await desktop.seek(-far);
      expect(commands, [
        seekTo(_minute * 30),
        seekTo(_minute * 15),
        seekTo(_minute),
      ]);

      // What there is of it is no end, so nothing comes next, and a step on never
      // goes back.
      commands.clear();
      controls.update(making(_minute * 30 + _second));
      await desktop.seek(_second * 10);
      await desktop.seek(far);
      expect(commands, isEmpty);
    });

    test('what is not offered has no effect', () async {
      final controls = await open(snapshot: film(_minute, isSeekable: false));
      await desktop.call('Next');
      await desktop.call('Previous');
      await desktop.seek(_second);
      await desktop.seek(_length);
      await desktop.setPosition(_second);
      expect(commands, isEmpty);
      controls.metadata = const MediaMetadata(title: 'Film', hasNext: true);
      await desktop.call('Previous');
      expect(commands, isEmpty);
    });

    test('a seek is offered only where the app wants one, too', () async {
      final controls = await open(snapshot: film(_minute));
      expect(await desktop.get('CanSeek'), isTrue);
      controls.metadata = const MediaMetadata(title: 'Film', canSeek: false);
      expect(await desktop.get('CanSeek'), isFalse);
      await desktop.seek(_second);
      await desktop.setPosition(_second);
      expect(commands, isEmpty);
    });

    test('rate and volume are refused, and a rate of 0 is a pause', () async {
      await open();
      final player = desktop.at(_name);
      for (final (name, value) in [
        ('Rate', const DBusDouble(2)),
        ('Volume', const DBusDouble(0.1)),
        ('Position', const DBusInt64(5)),
        ('CanSeek', const DBusBoolean(false)),
      ]) {
        await expectLater(
          player.setProperty(_player, name, value),
          throwsA(isA<DBusPropertyReadOnlyException>()),
          reason: name,
        );
      }
      await expectLater(
        player.setProperty(_root, 'Fullscreen', const DBusBoolean(true)),
        throwsA(isA<DBusUnknownPropertyException>()),
      );
      expect(commands, isEmpty);
      await player.setProperty(_player, 'Rate', const DBusDouble(0));
      expect(commands, const [RemoteCommand(RemoteAction.pause)]);
    });

    test('what it does not know is refused with the right error', () async {
      await open();
      final player = desktop.at(_name);
      Future<void> call(
        String? interface,
        String method, [
        List<DBusValue> values = const [],
      ]) => player.callMethod(interface, method, values);
      final unknownMethod = throwsA(isA<DBusUnknownMethodException>());
      final unknownInterface = throwsA(isA<DBusUnknownInterfaceException>());
      final invalidArgs = throwsA(isA<DBusInvalidArgsException>());

      await expectLater(
        call(_root, 'Quit'),
        throwsA(isA<DBusNotSupportedException>()),
      );
      await expectLater(
        call(_player, 'OpenUri', const [DBusString('https://a.test/')]),
        unknownMethod,
      );
      await expectLater(call(_root, 'Play'), unknownMethod);
      await expectLater(call(null, 'Dance'), unknownMethod);
      await expectLater(call('org.example.Other', 'Play'), unknownInterface);
      await expectLater(
        call(_player, 'Seek', const [DBusInt32(5)]),
        invalidArgs,
      );
      await expectLater(call(_player, 'Seek'), invalidArgs);
      await expectLater(
        call(_player, 'Play', const [DBusInt32(5)]),
        invalidArgs,
      );
      await expectLater(
        player.getProperty(_player, 'Shuffle'),
        throwsA(isA<DBusUnknownPropertyException>()),
      );
      await expectLater(
        player.getProperty('org.example.Other', 'Rate'),
        unknownInterface,
      );
      await expectLater(
        player.getAllProperties('org.example.Other'),
        unknownInterface,
      );
      expect(commands, isEmpty);
      // The interface may be left out of a call.
      await call(null, 'Play');
      expect(commands, const [RemoteCommand(RemoteAction.play)]);
    });

    test('a call is answered although the app fails at it', () async {
      controlsWith(onCommand: (_) => throw StateError('in the app'))
          .opened(film(_minute));
      await desktop.until(() => desktop.players.isNotEmpty);
      await desktop.call('PlayPause');
      await desktop.call('Play');
      expect(log, hasLength(2));
      expect(log.first, contains('in the app'));
    });

    test('stop in the middle of a call still answers it', () async {
      late final MprisControls controls;
      controls = controlsWith(
        onCommand: (command) {
          commands.add(command);
          controls.closed();
        },
      )..opened(_opening);
      await desktop.until(() => desktop.players.isNotEmpty);
      // The second one was on its way already. Its film is closed.
      await Future.wait([desktop.call('Stop'), desktop.call('PlayPause')]);
      expect(commands, const [RemoteCommand(RemoteAction.stop)]);
      await desktop.until(() => desktop.players.isEmpty);
      expect(log, isEmpty);
    });
  });

  group('when it goes', () {
    test('a call on its way is answered, and a later one refused', () async {
      final controls = controlsWith();
      // It goes right when the desktop finds it, then after a while.
      for (final stays in [false, true]) {
        controls.opened(film(_minute));
        await desktop.until(() => desktop.players.isNotEmpty);
        if (stays) await desktop.metadata();
        controls.closed();
        final calls = <Future<void>>[];
        var waiting = 0;
        while (desktop.players.isNotEmpty) {
          // This bus drops what its socket has no room for. A real one doesn't.
          if (waiting < 8) {
            waiting++;
            calls.add(
              desktop
                  .call('Play')
                  .onError<DBusServiceUnknownException>((_, _) {})
                  .whenComplete(() => waiting--),
            );
          }
          await Future<void>.delayed(Duration.zero);
        }
        await Future.wait(calls);
      }
      // The film they were meant for is closed.
      expect(commands, isEmpty);
    });

    test('a stop and an open at once keep the name', () async {
      final order = <String>[];
      final appeared = <String>[];
      desktop.onPlayer = appeared.add;
      final controls = controlsWith(
        connect: () {
          order.add('comes');
          return _WatchedClient(address, onGone: () => order.add('goes'));
        },
      )..opened(_opening);
      await desktop.until(() => appeared.length == 1);
      for (var i = 0; i < 5; i++) {
        controls
          ..closed()
          ..opened(film(_second * i));
      }
      await desktop.until(() => appeared.length == 2);
      expect(appeared, [_name, _name]);
      expect(desktop.players, [_name]);
      expect(await desktop.get('Position'), (_second * 4).inMicroseconds);
      // The last film waits until the first has given the name back, and those
      // in between never come.
      expect(order, ['comes', 'goes', 'comes']);
      expect(log, isEmpty);
    });

    test('a stop while it connects takes no name', () async {
      final appeared = <String>[];
      desktop.onPlayer = appeared.add;
      final gone = Completer<void>();
      late final MprisControls controls;
      controls = controlsWith(
        connect: () => _WatchedClient(
          address,
          onConnected: () => controls.closed(),
          onGone: gone.complete,
        ),
      )..opened(_opening);
      await gone.future;
      // Whatever the bus said before this answer has arrived with it.
      await desktop.client.ping();
      expect(appeared, isEmpty);
    });

    test('a stop at any moment leaves nothing behind', () async {
      final controls = controlsWith();
      // From the first step of connecting to long after the last.
      for (var steps = 0; steps < 60; steps++) {
        controls.opened(_opening);
        for (var i = 0; i < steps; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        controls.closed();
      }
      // Then only the bus itself and the desktop are there.
      while ((await desktop.client.listNames()).length > 2) {}
      controls.opened(_opening);
      await desktop.until(() => desktop.players.contains(_name));
      expect(log, isEmpty);
    });
  });

  group('when the bus fails', () {
    test('without a bus nothing happens', () async {
      var target = DBusAddress.unix(path: '${folder.path}/none');
      var tries = 0;
      final controls = controlsWith(
        connect: () {
          tries++;
          return _clientOf(target);
        },
      );
      controls
        ..metadata = const MediaMetadata(title: 'Film')
        ..opened(_opening)
        ..update(film(_minute));
      await untilLogged();
      expect(log.single, startsWith('No media controls: '));
      controls
        ..update(film(_second))
        ..closed()
        ..closed();

      // Each film after it tries again, and says nothing new.
      while (tries < 3) {
        controls.opened(_opening);
        await Future<void>.delayed(Duration.zero);
      }
      expect(log, hasLength(1));

      // Until there is one.
      target = address;
      controls
        ..closed()
        ..opened(_opening);
      await desktop.until(() => desktop.players.isNotEmpty);
      expect(log, hasLength(1));
    });

    test('a bus that dies takes only the controls with it', () async {
      final controls = await open();
      Future<void> killTheBus() async {
        await bus.close();
        log.clear();
        while (log.isEmpty) {
          controls.update(film(_minute, paused: true));
          await Future<void>.delayed(Duration.zero);
          controls.update(film(_minute));
          await Future<void>.delayed(Duration.zero);
        }
      }

      await killTheBus();
      controls
        ..update(film(_second))
        ..metadata = null
        ..closed();
      expect(log, hasLength(1));

      // The next film is on the next bus, which may die as well.
      bus = DBusServer();
      address = await bus.listenAddress(
        DBusAddress.unix(path: '${folder.path}/s2'),
      );
      desktop = await _Desktop.on(address);
      controls.opened(film(_second));
      await desktop.until(() => desktop.players.isNotEmpty);
      expect(await desktop.get('PlaybackStatus'), 'Playing');
      await killTheBus();
      expect(log, hasLength(1));
    });

    test('an error that the package lets go of ends the controls', () async {
      controlsWith(
        connect: () => _WatchedClient(
          address,
          onConnected: () => unawaited(Future<void>.error('lost')),
        ),
      ).opened(_opening);
      await untilLogged();
      expect(log, ['No media controls: lost']);
    });

    test('a bus that never answers is given up', () {
      fakeAsync((async) {
        final client = _MuteClient();
        controlsWith(connect: () => client).opened(_opening);
        async.elapse(_second * 9);
        expect(log, isEmpty);
        async.elapse(_second);
        expect(log.single, startsWith('No media controls: '));
        expect(client.isClosed, isTrue);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('a stop leaves nothing of a bus that never answers', () {
      fakeAsync((async) {
        final client = _MuteClient();
        final controls = controlsWith(connect: () => client)..opened(_opening);
        async.elapse(_second);
        controls.closed();
        async.elapse(_second * 9);
        expect(client.isClosed, isTrue);
        expect(async.pendingTimers, isEmpty);
        expect(log, isEmpty);
      });
    });

    test('a third player in one app goes without controls', () async {
      await open();
      controlsWith().opened(_opening);
      await desktop.until(() => desktop.players.length == 2);
      expect(desktop.players, [_name, '$_name.instance77']);
      expect(log, isEmpty);
      controlsWith().opened(_opening);
      await untilLogged();
      expect(log.single, contains(_name));
      expect(desktop.players, hasLength(2));
    });
  });
}

import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const next = 'https://host.example/next.mkv';

// The app asks for anything at any time, and mpv is slow, hangs, breaks off or
// quits, or its window goes. The same number is the same storm each time.
void main() {
  for (final isQuick in [false, true]) {
    group(isQuick ? 'a quick mpv:' : 'a slow mpv:', () {
      for (var number = 1; number <= 60; number++) {
        final platform = MpvPlatform.values[number % 3];
        test('behind storm $number the next film plays', () {
          final mpv = _Mpv(Random(number));
          EngineUnderTest.run(
            platform: platform,
            isQuick: isQuick,
            setUp: mpv.takeOrders,
            (it) {
              final storm = _Storm(it, mpv, Random(-number));
              for (var i = 0; i < 80; i++) {
                storm.blow();
                storm.check();
              }
              storm.calm();
              it.open(next);
              for (var i = 0; i < 20 && it.state != PlaybackState.ready; i++) {
                mpv.goOn(it, isWell: true);
                it.pass(seconds(0.25));
              }
              expect(it.state, PlaybackState.ready);
              expect(it.engine.window?.isVisible, isNot(isFalse));
              expect(it.current.paused, isFalse);
              expect(it.current.duration, seconds(600));
              final (before, rate) = (it.position, it.current.clock.rate);
              expect(before, lessThan(5));
              it.pass(seconds(1));
              expect(it.position, closeTo(before + rate, 0.2));
            },
          );
        });
      }
    });
  }
}

/// What happens to the engine.
final class _Storm {
  _Storm(this.it, this.mpv, this.random);

  final EngineUnderTest it;
  final _Mpv mpv;
  final Random random;
  final List<void Function()> _holds = [];

  /// How many of the things told were checked.
  int _checked = 0;
  bool _hasFailed = false;
  PlaybackState? _shown;

  /// Whether the window is up as far as the app can know. Null while it can't:
  /// what it asked for may still bring it up.
  bool? _isUp;
  int _checkedOfWindow = 0;

  void blow() => switch (random.nextInt(10)) {
    < 3 => _ask(),
    < 7 => mpv.goOn(it),
    < 8 => _holdUp(),
    // Now and then it takes so long that somebody loses patience.
    _ when random.nextInt(20) == 0 => it.pass(seconds(random.nextInt(35))),
    _ => it.pass(Duration(milliseconds: 50 * (1 + random.nextInt(20)))),
  };

  /// Whatever hung goes on, or is given up. Then the window is as the app thinks.
  void calm() {
    for (final letGo in _holds) {
      letGo();
    }
    it.pass(seconds(15));
    check();
    if (_isUp case final isUp?) expect(it.engine.window?.isVisible, isUp);
  }

  void _ask() {
    final place = seconds(random.nextInt(700) - 20);
    final window = it.engine.window;
    switch (random.nextInt(window == null ? 14 : 18)) {
      case 0 || 1 || 2:
        it.hasPicture = random.nextInt(3) > 0;
        if (_isUp == false) _isUp = null;
        it.open(
          'https://host.example/${random.nextInt(9)}.mkv',
          start: random.nextBool() ? null : seconds(random.nextInt(500)),
          autoPlay: random.nextInt(4) > 0,
          isLive: random.nextInt(4) == 0 ? true : null,
        );
        expect(it.current.state, isNot(PlaybackState.idle));
      case 3:
        it.ask((engine) => engine.stop());
      case 4 || 5:
        it.ask(
          (engine) =>
              engine.seekTo(place, mode: SeekMode.values[random.nextInt(2)]),
        );
      case 6:
        it.ask((engine) => engine.pause());
      case 7:
        it.ask((engine) => engine.play());
      case 8:
        it.ask((engine) => engine.setRate(1 + random.nextInt(3) / 2));
      case 9:
        it.ask((engine) => engine.setVolume(random.nextDouble()));
      case 10:
        it.ask((engine) => engine.setScrubbing(random.nextBool()));
      case 11:
        it.ask((engine) => engine.seekToLiveEdge());
      case 12:
        final at = seconds(random.nextInt(600));
        it.ask((engine) => engine.playback.reopen(at));
      case 13:
        it.ask((engine) => engine.playback.pick({'aid': random.nextInt(3)}));
      case 14 || 15:
        it.ask((_) => window!.hide());
        _isUp = false;
      case 16:
        it.ask((_) => window!.show());
        if (_isUp == false) _isUp = null;
      case 17:
        it.ask((_) => window!.place(fullscreen: random.nextBool(), title: '?'));
    }
  }

  /// mpv takes its time with something, or goes on with that.
  void _holdUp() {
    if (_holds.isNotEmpty && random.nextInt(3) > 0) {
      return _holds.removeAt(random.nextInt(_holds.length))();
    }
    if (it.gate == null && random.nextInt(4) == 0) {
      // The next one doesn't even start.
      final gate = it.gate = Completer();
      return _holds.add(() {
        it.gate = null;
        gate.complete();
      });
    }
    final slow = [
      ...['loadfile', 'stop', 'seek', 'pause', 'time-pos', 'duration'],
      if (it.engine.window != null) ...['force-window', 'title'],
    ];
    _holds.add(it.fake.hold(slow[random.nextInt(slow.length)]));
  }

  /// What holds at any time.
  void check() {
    for (final told in it.told.skip(_checked)) {
      if (told case PlayerSnapshot(:final state)) _shown = state;
      if (told case PlayerSnapshot(state: PlaybackState.ready)
          when it.engine.window != null) {
        _isUp = true;
      }
      switch (told) {
        case PlayerSnapshot(state: PlaybackState.opening || PlaybackState.idle):
          _hasFailed = false;
        case PlayerSnapshot(:final state, :final duration, :final clock):
          if (_hasFailed) expect(state, PlaybackState.failed);
          if (duration > Duration.zero) {
            expect(clock.anchor, lessThanOrEqualTo(duration));
          }
          expect(clock.anchor, greaterThanOrEqualTo(Duration.zero));
        case Failed(recoverable: true):
          expect(_hasFailed, isFalse);
          expect(_shown, PlaybackState.buffering);
        case Failed():
          expect(_hasFailed, isFalse);
          _hasFailed = true;
        default:
      }
    }
    _checked = it.told.length;
    final events = it.windowEvents.skip(_checkedOfWindow);
    if (events.contains(const WindowLost())) _isUp = false;
    _checkedOfWindow = it.windowEvents.length;
  }
}

/// What mpv does: each time one step on the way it was sent, or another one.
final class _Mpv {
  _Mpv(this.random);

  final Random random;

  /// The `loadfile` and `stop` commands it has yet to carry out.
  final List<String> _orders = [];
  _Stage _stage = _Stage.idle;

  /// How many of the seeks are over.
  int _sought = 0;

  /// Another one starts.
  void takeOrders(FakeMpvClient fake) {
    _orders.clear();
    _stage = _Stage.idle;
    _sought = 0;
    final load = fake.results['loadfile']!;
    fake.results.addAll({
      'loadfile': (command) {
        _orders.add('loadfile');
        return load(command);
      },
      'stop': (_) {
        _orders.add('stop');
        return null;
      },
    });
  }

  /// When it [isWell] nothing goes wrong.
  void goOn(EngineUnderTest it, {bool isWell = false}) {
    if (it.fake.isDestroyed) return;
    if (_orders.isNotEmpty) {
      if (_stage != _Stage.idle) return _leave(it, MpvEndFileReason.stop);
      final order = _orders.last;
      _orders.clear();
      if (order == 'stop') return;
      _stage = _Stage.begun;
      _sought = _seeksOf(it.fake).length;
      return it.tell((fake) => fake.startFile());
    }
    if (!isWell && random.nextInt(12) == 0) return _goWrong(it);
    switch (_stage) {
      case _Stage.idle:
        break;
      case _Stage.begun:
        _stage = _Stage.loaded;
        it.tell(
          (fake) => fake
            ..properties.addAll({
              'duration': 600.0,
              'seekable': true,
              'eof-reached': false,
              'paused-for-cache': !isWell && random.nextBool(),
              'demuxer-cache-state': cacheOf(600, eof: true),
              'audio-params': const {'samplerate': 48000},
            })
            ..fileLoaded(),
        );
      case _Stage.loaded:
        _stage = _Stage.shown;
        it.show(random.nextInt(4).toDouble());
      case _Stage.shown:
        _playOn(it, isWell: isWell);
    }
  }

  void _playOn(EngineUnderTest it, {required bool isWell}) {
    final seeks = _seeksOf(it.fake);
    if (it.fake.properties['paused-for-cache'] == true) {
      return it.tell(
        (fake) => fake
          ..change('paused-for-cache', false)
          ..change('core-idle', fake.properties['pause'] == true),
      );
    }
    if (_sought < seeks.length) {
      // It carries out the newest one, or one that is older.
      _sought = isWell || random.nextBool() ? seeks.length : _sought + 1;
      it.tell((fake) => fake.change('eof-reached', false));
      return it.land(seeks[_sought - 1]);
    }
    if (isWell) return;
    switch (random.nextInt(4)) {
      case 0:
        it.playOut();
      case 1:
        it.tell(
          (fake) => fake
            ..change('paused-for-cache', true)
            ..change('core-idle', true),
        );
      default:
        it.pass(seconds(random.nextInt(3)));
    }
  }

  /// Where it was told to go.
  static List<double> _seeksOf(FakeMpvClient fake) => [
    for (final command in fake.commands)
      if (command case ['seek', final double target, _]) target,
  ];

  void _goWrong(EngineUnderTest it) {
    switch (random.nextInt(it.windows.isEmpty ? 5 : 6)) {
      case 0:
        it.tell((fake) => fake.emit(const MpvShutdown()));
      case 5:
        it.tell((_) => it.window.close());
      case 1:
        it.tell(
          (fake) => fake.emit(
            const MpvLogMessage(prefix: 'curl', level: 'error', text: 'Oh no'),
          ),
        );
      case _ when _stage == _Stage.idle:
        break;
      case 2:
        _leave(it, MpvEndFileReason.error, error: MpvError.loadingFailed);
      case 3:
        _leave(it, MpvEndFileReason.eof);
      default:
        _leave(it, MpvEndFileReason.stop);
    }
  }

  void _leave(EngineUnderTest it, MpvEndFileReason reason, {int error = 0}) {
    _stage = _Stage.idle;
    it.leave(reason, error: error);
  }
}

enum _Stage { idle, begun, loaded, shown }

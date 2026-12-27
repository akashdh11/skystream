// How a layer of mpv's window comes and goes: by timers of its own, a few
// pictures long, and whole again at the end.

import 'dart:async' show runZonedGuarded;

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_motion.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';

/// A square that tells how much of it is there, instead of moving.
final class _Square extends ChangeNotifier implements OsdMoves {
  _Square(this.motion);

  @override
  final OsdMotion motion;

  /// How much there was in each picture that wasn't whole.
  final parts = <double>[];

  /// Its picture goes wrong.
  bool fails = false;

  double? _width;
  set width(double? width) {
    _width = width;
    notifyListeners();
  }

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => 'beside';

  @override
  OsdScene? scene(OsdLook look) => switch (_width) {
    null => null,
    _ when fails => throw StateError('no picture'),
    final width => OsdScene([
      OsdBox(
        Rect.fromLTWH(0, 0, width, 50),
        id: 'square',
        fill: const Color(0xffffffff),
      ),
    ]),
  };

  @override
  OsdScene moved(OsdScene scene, double there) {
    parts.add(there);
    return OsdScene([OsdGroup(scene.children, opacity: there)]);
  }
}

/// What turns on the square, for as long as it is asked to.
final class _Rider extends ChangeNotifier implements OsdRides {
  bool _turns = false;
  set turns(bool turns) {
    _turns = turns;
    notifyListeners();
  }

  @override
  OsdLayer get on => OsdLayer.panel;

  @override
  Listenable get news => this;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  static const whole = OsdScene([
    OsdBox(Rect.fromLTWH(0, 0, 5, 5), fill: Color(0xffffffff)),
  ]);

  @override
  OsdScene? scene(OsdLook look) => _turns ? whole : null;
}

class _Stage {
  _Stage(this.time, {OsdMotion motion = OsdMotion.fade})
    : square = _Square(motion) {
    host = OsdHost(
      osd,
      views: {OsdLayer.panel: square, OsdLayer.panelWaits: rider},
      moves: (_) => moves,
      onEvent: events.add,
      look: (screen, scale, measure) => OsdLook(
        PlayerMetrics(device: DeviceClass.desktop, window: screen / scale),
        scale: scale,
        measure: measure,
        direction: TextDirection.ltr,
      ),
    );
    pass(100);
    events.clear();
  }

  final FakeAsync time;
  final osd = FakeEngineOsd();
  final events = <OsdEvent>[];
  final _Square square;
  final rider = _Rider();
  late final OsdHost host;
  bool moves = true;

  String? get drawn => osd.layers[OsdLayer.panel.index];
  String? get ridden => osd.layers[OsdLayer.panelWaits.index];
  void pass(int ms) => time.elapse(Duration(milliseconds: ms));

  /// Clicks on the square, and tells which part got it.
  String? click() {
    events.clear();
    osd
      ..move(10, 10)
      ..press('MBTN_LEFT');
    time.flushMicrotasks();
    return events.whereType<OsdPress>().single.id;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(OsdTextMeasurer.load);

  void run(
    String name,
    void Function(_Stage it) body, {
    OsdMotion motion = OsdMotion.fade,
  }) => test(
    name,
    () => fakeAsync((time) {
      final it = _Stage(time, motion: motion);
      body(it);
      it.host.dispose();
      time.flushMicrotasks();
      expect(it.osd.layers, isEmpty);
      expect(time.pendingTimers, isEmpty);
    }),
  );

  run('a layer comes within its time, and is whole then', (it) {
    it.square.width = 100;
    it.pass(0);
    expect(it.square.parts.single, closeTo(0.17, 0.01), reason: 'not empty');
    it.pass(250);
    expect(it.square.parts, hasLength(lessThanOrEqualTo(6)));
    expect(it.square.parts, [...it.square.parts]..sort());
    expect(it.time.pendingTimers, isEmpty);
    final whole = it.drawn;
    it.moves = false;
    it.host.drawAll();
    it.pass(100);
    expect(it.drawn, whole);
  });

  run('one that goes is still seen, and no longer there for the viewer', (it) {
    it.square.width = 100;
    it.pass(300);
    expect(it.click(), 'square');
    it.square.parts.clear();
    it.square.width = null;
    it.pass(50);
    expect(it.drawn, isNotNull);
    expect(it.click(), isNull);
    it.pass(250);
    expect(
      it.square.parts,
      [...it.square.parts]..sort((a, b) => b.compareTo(a)),
    );
    expect(it.drawn, isNull);
    expect(it.time.pendingTimers, isEmpty);
  });

  for (final motion in OsdMotion.values) {
    run('turned round on its way, a ${motion.name} goes on from there', (it) {
      it.square.width = 100;
      it.pass(80);
      final reached = it.square.parts.last;
      expect(reached, inExclusiveRange(0.3, 0.99));
      it.square.width = null;
      it.pass(0);
      final gone = motion
          .way(comes: false)
          .transform(34 / (OsdMotion.time.inMilliseconds * reached));
      expect(it.square.parts.last, closeTo(reached * (1 - gone), 0.01));
      it.square.width = 100;
      it.pass(0);
      expect(it.square.parts.last, greaterThan(reached * (1 - gone)));
      it.pass(300);
      expect(it.time.pendingTimers, isEmpty);
    }, motion: motion);
  }

  run('what changes on its way is drawn as it is by then', (it) {
    it.square.width = 100;
    it.pass(50);
    final before = it.drawn;
    it.square.width = 200;
    it.pass(40);
    expect(it.drawn, isNot(before));
    it.pass(200);
    it.square.width = 200;
    expect(it.square.parts, hasLength(lessThanOrEqualTo(7)));
  });

  run('another size of the screen ends it', (it) {
    it.square.width = 100;
    it.pass(300);
    it.square.width = null;
    it.pass(40);
    it.square.parts.clear();
    it.osd.resize(const Size(1000, 600));
    it.pass(40);
    expect(it.drawn, isNull);
    expect(it.square.parts, isEmpty);
  });

  run('what rides on a layer comes with it, and stands where that stands', (
    it,
  ) {
    final whole = renderScene(_Rider.whole, OsdTextMeasurer.loaded!);
    it.square.width = 100;
    it.rider.turns = true;
    final seen = <String?>{};
    for (var i = 0; i < 20; i++) {
      it.pass(17);
      seen.add(it.ridden);
    }
    expect(seen, hasLength(it.square.parts.toSet().length + 1));
    expect(it.ridden, whole);

    // The layer stands, so what begins to turn on it is there at once.
    it.rider.turns = false;
    it.pass(40);
    expect(it.ridden, isNull);
    it.rider.turns = true;
    it.pass(0);
    expect(it.ridden, whole);
    expect(it.time.pendingTimers, hasLength(lessThanOrEqualTo(1)));
    it.pass(40);
  });

  for (final comes in [true, false]) {
    run('an app that stands still on its way has it ${comes ? 'whole' : 'gone'}'
        ' after it', (it) {
      it.square.width = 100;
      if (!comes) {
        it.pass(300);
        it.square.width = null;
      }
      it.pass(40);
      final half = it.drawn;
      it.time.elapseBlocking(const Duration(seconds: 1));
      it.pass(40);
      expect(it.time.pendingTimers, isEmpty);
      if (!comes) return expect(it.drawn, isNull);
      expect(it.drawn, isNot(half));
      final drawn = it.drawn;
      it.host.drawAll();
      it.pass(40);
      expect(it.drawn, drawn, reason: 'it was whole');
    });
  }

  run('closed on its way it leaves nothing behind', (it) {
    it.square.width = 100;
    it.pass(50);
    expect(it.time.pendingTimers, isNotEmpty);
  });

  test('a picture that goes wrong is asked for no longer than a moment', () {
    final errors = <Object>[];
    runZonedGuarded(
      () => fakeAsync((time) {
        final it = _Stage(time);
        it.square.width = 100;
        it.pass(50);
        it.square.fails = true;
        it.pass(3000);
        expect(time.pendingTimers, isEmpty);
        // The next change finds it whole.
        it.square.fails = false;
        it.square.width = 100;
        it.pass(40);
        final after = it.drawn;
        it.moves = false;
        it.host.drawAll();
        it.pass(40);
        expect(it.drawn, after);
        it.host.dispose();
        time.flushMicrotasks();
      }),
      (error, _) => errors.add(error),
    );
    expect(errors, everyElement(isStateError));
    expect(errors, hasLength(inInclusiveRange(1, 30)));
  });

  run('what may not move any more ends its way at once', (it) {
    it.square.width = 100;
    it.pass(50);
    it.moves = false;
    it.square.parts.clear();
    it.pass(300);
    expect(it.square.parts, isEmpty);
    expect(it.time.pendingTimers, isEmpty);
  });

  run('at once where nothing may move', (it) {
    it.moves = false;
    it.square.width = 100;
    it.pass(0);
    final whole = it.drawn;
    it.pass(300);
    expect(it.drawn, whole);
    it.square.width = null;
    it.pass(40);
    expect(it.drawn, isNull);
    expect(it.square.parts, isEmpty);
  });
}

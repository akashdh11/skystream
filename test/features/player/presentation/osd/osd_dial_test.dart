// The dial for the speed and the volume on mpv's screen: where it stands, what
// the mouse and the keys do with it, and when it goes.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/presentation/osd/osd_dial.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/value_dial.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/osd_scene_painter.dart';

final _l10n = AppLocalizationsEn();

ValueDial? _speed(double rate, {double min = 0.25, double max = 4}) =>
    ValueDial.speed(_l10n, rate: rate, minRate: min, maxRate: max);

ValueDial? _volume(int level, {int min = 0, int max = 200}) =>
    ValueDial.volume(_l10n, level: level, min: min, max: max);

/// A dial on a screen of its own, and an engine that does what it is asked.
class _Stage {
  _Stage(
    ValueDial? dial, {
    this.device = DeviceClass.desktop,
    this.direction = TextDirection.ltr,
    this.button = const Rect.fromLTWH(1300, 740, 40, 40),
  }) : says = ValueNotifier(dial);

  final ValueNotifier<ValueDial?> says;
  final DeviceClass device;
  final TextDirection direction;
  final Rect? button;
  final asked = <int>[];

  /// While it is set the engine takes its time.
  Completer<void>? busy;
  int closed = 0;
  final filmKeys = <String>[];
  final osd = FakeEngineOsd();
  late final dial = OsdDial(
    l10n: () => _l10n,
    onFilmKey: (key, phase, _) => filmKeys.add('${key.name} ${phase.name}'),
  );
  late final OsdHost _host;

  Future<void> show(
    WidgetTester tester, {
    Size? screen,
    double text = 1,
    bool byKey = false,
  }) async {
    osd.resize(
      screen ??
          (device == DeviceClass.tv
              ? const Size(960, 540)
              : const Size(1440, 810)),
    );
    _host = OsdHost(
      osd,
      views: {OsdLayer.dial: dial},
      look: (screen, scale, measure) => OsdLook(
        PlayerMetrics(
          device: device,
          window: screen / scale,
          textScaler: TextScaler.linear(text),
        ),
        scale: scale,
        measure: measure,
        direction: direction,
      ),
      onEvent: dial.on,
    );
    addTearDown(() {
      _host.dispose();
      dial.dispose();
      says.dispose();
    });
    await open(tester, byKey: byKey);
  }

  Future<void> open(WidgetTester tester, {bool byKey = false}) async {
    unawaited(
      dial
          .open(
            PlayerDial(from: PlayerStop.volume, shown: says, set: _set),
            device: device,
            anchor: (_) => button,
            byKey: byKey,
          )
          .then((_) => closed++),
    );
    await rest(tester);
  }

  Future<void> _set(int value) async {
    asked.add(value);
    await busy?.future;
    says.value = says.value?.at(value);
  }

  Future<void> rest(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 40));

  Iterable<(OsdPart, Offset)> get _parts => _host.scenes.values.expand(partsOf);

  Rect? placeOf(String id) => _parts
      .where((found) => found.$1.id == id)
      .map((found) => (found.$1 as OsdBox).rect.shift(found.$2))
      .firstOrNull;
  Rect get sheet => placeOf('dial.ground')!;

  List<String> get texts => [
    for (final (part, _) in _parts)
      if (part case final OsdText text) text.text,
  ];

  /// The value in large figures: it stands right behind the title.
  String get shown => texts[1];

  Offset textAt(String text) => _parts
      .map((found) => found.$1)
      .whereType<OsdText>()
      .firstWhere((part) => part.text == text)
      .at;

  Future<void> moveTo(WidgetTester tester, Offset at) async {
    osd.move(at.dx, at.dy);
    await rest(tester);
  }

  Future<void> clickAt(WidgetTester tester, Offset at) async {
    await moveTo(tester, at);
    osd.press('MBTN_LEFT');
    // Long enough for no second click.
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> click(WidgetTester tester, String id) =>
      clickAt(tester, placeOf(id)!.center);

  /// Each of [keys], as mpv calls them.
  Future<void> keys(WidgetTester tester, String keys) async {
    for (final key in keys.split(' ')) {
      osd.press(key);
      await rest(tester);
    }
  }
}

void main() {
  setUpAll(OsdTextMeasurer.load);

  group('stands', () {
    testWidgets('over its button and level with it', (tester) async {
      final stage = _Stage(_volume(100));
      await stage.show(tester);
      expect(stage.sheet.bottom, lessThan(stage.button!.top));
      expect(stage.sheet.right, stage.button!.right);
      expect(stage.sheet.width, 392);
      expect(stage.placeOf('dial.close'), isNull);
    });

    testWidgets('in the middle on a TV, with a ×', (tester) async {
      final stage = _Stage(_volume(120, min: 100), device: DeviceClass.tv);
      await stage.show(tester);
      expect(stage.sheet.center.dx, closeTo(480, 1));
      expect(stage.sheet.center.dy, closeTo(270, 1));
      await stage.click(tester, 'dial.close');
      expect(stage.closed, 1);
      expect(stage.osd.layers, isEmpty);
    });

    testWidgets('inside the smallest window, large letters included', (
      tester,
    ) async {
      for (final text in [1.0, 1.6]) {
        final stage = _Stage(
          _speed(1.25),
          button: const Rect.fromLTWH(300, 240, 40, 40),
        );
        await stage.show(tester, screen: const Size(360, 260), text: text);
        // Drawn smaller, it stands nearer to the edge.
        final window = (Offset.zero & const Size(360, 260)).deflate(6);
        expect(window.expandToInclude(stage.sheet), window, reason: '$text');
        for (final preset in [50, 400]) {
          final chip = stage.placeOf('dial.preset.$preset')!;
          expect(
            stage.sheet.expandToInclude(chip),
            stage.sheet,
            reason: '$preset at $text',
          );
        }
        stage.dial.close();
      }
    });

    testWidgets('right to left mirrored', (tester) async {
      final stage = _Stage(_volume(50), direction: TextDirection.rtl);
      await stage.show(tester);
      double x(String id) => stage.placeOf(id)!.center.dx;
      expect(x('dial.more'), lessThan(x('dial.less')));
      expect(x('dial.preset.0'), greaterThan(x('dial.preset.200')));
      // A quarter of the way from the end side is three quarters of the value.
      final slider = stage.placeOf('dial.slider')!;
      await stage.clickAt(
        tester,
        slider.centerLeft + Offset(10 + (slider.width - 20) / 4, 0),
      );
      expect(stage.asked, [150]);
    });
  });

  testWidgets('a press works at once, and it follows whoever changes the '
      'value', (tester) async {
    final stage = _Stage(_speed(1));
    await stage.show(tester);
    expect(stage.texts.first, _l10n.playbackSpeed);
    await stage.click(tester, 'dial.more');
    expect(stage.asked, [105]);
    expect(stage.shown, '1.05x');
    await stage.click(tester, 'dial.preset.150');
    expect(stage.asked, [105, 150]);
    stage.says.value = _speed(0.5);
    await stage.rest(tester);
    expect(stage.shown, '0.5x');
    expect(stage.closed, 0);
  });

  testWidgets('clicked twice in a row, + takes two steps', (tester) async {
    final stage = _Stage(_speed(1));
    await stage.show(tester);
    await stage.moveTo(tester, stage.placeOf('dial.more')!.center);
    stage.osd
      ..press('MBTN_LEFT')
      ..down('MBTN_LEFT')
      ..press('MBTN_LEFT_DBL')
      ..up('MBTN_LEFT');
    await stage.rest(tester);
    expect(stage.asked.last, 110);
  });

  group('the slider', () {
    testWidgets('gives the engine the newest value alone while it is dragged', (
      tester,
    ) async {
      final stage = _Stage(_volume(100))..busy = Completer();
      await stage.show(tester);
      final slider = stage.placeOf('dial.slider')!;
      await stage.moveTo(tester, slider.center);
      stage.osd.down('MBTN_LEFT');
      for (var i = 1; i <= 10; i++) {
        await stage.moveTo(
          tester,
          slider.center + Offset(i * slider.width / 24, 0),
        );
      }
      expect(stage.asked, hasLength(1));
      final shown = stage.shown;
      expect(shown, isNot('100%'));
      stage.osd.up('MBTN_LEFT');
      stage.busy!.complete();
      await stage.rest(tester);
      expect(stage.asked, hasLength(2));
      expect('${stage.asked.last}%', shown);
      expect(stage.shown, shown);
      // The release was no click.
      await tester.pump(const Duration(milliseconds: 600));
      expect(stage.asked, hasLength(2));
    });

    testWidgets('goes on under a mouse that leaves it', (tester) async {
      final stage = _Stage(_volume(100));
      await stage.show(tester);
      final slider = stage.placeOf('dial.slider')!;
      await stage.moveTo(tester, slider.center);
      stage.osd.down('MBTN_LEFT');
      await stage.moveTo(tester, slider.center + const Offset(40, 0));
      await stage.moveTo(tester, const Offset(1430, 300));
      expect(stage.asked.last, 200);
      stage.osd.up('MBTN_LEFT');
      await stage.rest(tester);
      expect(stage.closed, 0);
    });

    testWidgets('stays as it is when its thumb is only clicked', (
      tester,
    ) async {
      // Between two steps.
      final stage = _Stage(_volume(102));
      await stage.show(tester);
      final slider = stage.placeOf('dial.slider')!;
      final thumb = slider.left + 10 + (slider.width - 20) * 102 / 200;
      await stage.clickAt(tester, Offset(thumb + 6, slider.center.dy));
      expect(stage.asked, isEmpty);
      await stage.clickAt(tester, Offset(thumb - 40, slider.center.dy));
      expect(stage.asked, hasLength(1));
    });

    testWidgets('has the arrows, which never leave it', (tester) async {
      final stage = _Stage(_volume(190));
      await stage.show(tester, byKey: true);
      expect(stage.dial.focus, 'dial.less');
      stage.osd.down('RIGHT');
      await stage.rest(tester);
      expect(stage.dial.focus, 'dial.slider');
      // The arrow that came here, still held, has done its work.
      stage.osd
        ..repeat('RIGHT')
        ..up('RIGHT');
      await stage.rest(tester);
      expect(stage.asked, isEmpty);
      await stage.keys(tester, 'RIGHT RIGHT RIGHT');
      expect(stage.asked, [195, 200]);
      expect(stage.dial.focus, 'dial.slider');
      await stage.keys(tester, 'LEFT');
      expect(stage.asked.last, 195);
    });
  });

  group('held', () {
    testWidgets(
      '+ goes on by itself, faster after a second, and stops as it is '
      'let go',
      (tester) async {
        final stage = _Stage(_speed(1));
        await stage.show(tester);
        await stage.moveTo(tester, stage.placeOf('dial.more')!.center);
        stage.osd.down('MBTN_LEFT');
        await tester.pump(const Duration(milliseconds: 390));
        expect(stage.asked, isEmpty);
        await tester.pump(const Duration(milliseconds: 20));
        expect(stage.asked, hasLength(1));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final slow = stage.asked.length;
        expect(slow, inInclusiveRange(10, 11));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(stage.asked.length - slow, greaterThan(slow + 5));
        final held = stage.asked.length;
        stage.osd.up('MBTN_LEFT');
        await tester.pump(const Duration(seconds: 1));
        expect(stage.asked, hasLength(held));
        await stage.click(tester, 'dial.more');
        expect(stage.asked, hasLength(held + 1));
      },
    );

    testWidgets('by a mouse that slides off it, it ends', (tester) async {
      final stage = _Stage(_speed(1));
      await stage.show(tester);
      final more = stage.placeOf('dial.more')!;
      await stage.moveTo(tester, more.center);
      stage.osd.down('MBTN_LEFT');
      await tester.pump(const Duration(milliseconds: 410));
      expect(stage.asked, hasLength(1));
      await stage.moveTo(tester, more.center - const Offset(0, 80));
      await tester.pump(const Duration(seconds: 1));
      expect(stage.asked, hasLength(1));
      stage.osd.up('MBTN_LEFT');
      await tester.pump(const Duration(seconds: 1));
      expect(stage.asked, hasLength(1));
    });

    testWidgets('by OK, it goes to the end and keeps the focus', (
      tester,
    ) async {
      final stage = _Stage(_volume(150, min: 100), device: DeviceClass.tv);
      await stage.show(tester, byKey: true);
      expect(stage.dial.focus, 'dial.more');
      stage.osd.down('ENTER');
      await stage.rest(tester);
      expect(stage.asked, [155]);
      for (var i = 0; i < 40; i++) {
        stage.osd.repeat('ENTER');
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(stage.asked, [155, 160, 165, 170, 175, 180, 185, 190, 195, 200]);
      expect(stage.dial.focus, 'dial.more');
      stage.osd.up('ENTER');
      await stage.keys(tester, 'LEFT');
      expect(stage.dial.focus, 'dial.less');
      // Now it is one that can't be got to.
      await stage.keys(tester, 'RIGHT');
      expect(stage.dial.focus, 'dial.less');
    });

    testWidgets('since before it opened, OK takes no step', (tester) async {
      final stage = _Stage(_speed(1), device: DeviceClass.tv);
      await stage.show(tester, byKey: true);
      for (var i = 0; i < 20; i++) {
        stage.osd.repeat('ENTER');
        await tester.pump(const Duration(milliseconds: 50));
      }
      stage.osd.up('ENTER');
      await stage.rest(tester);
      expect(stage.asked, isEmpty);
      expect(stage.closed, 0);
    });
  });

  group('the keys', () {
    testWidgets('go with a remote from + to the preset that is next to the '
        'value, and back', (tester) async {
      final stage = _Stage(_volume(100, min: 100), device: DeviceClass.tv);
      await stage.show(tester, byKey: true);
      expect(stage.dial.focus, 'dial.more');
      // − has nothing to take away.
      await stage.keys(tester, 'LEFT');
      expect(stage.dial.focus, 'dial.more');
      await stage.keys(tester, 'ENTER');
      expect(stage.asked, [105]);
      await stage.keys(tester, 'DOWN');
      expect(stage.dial.focus, 'dial.preset.100');
      await stage.keys(tester, 'RIGHT RIGHT ENTER');
      expect(stage.asked.last, 150);
      await stage.keys(tester, 'UP');
      expect(stage.dial.focus, 'dial.more');
      await stage.keys(tester, 'LEFT');
      expect(stage.dial.focus, 'dial.less');
      await stage.keys(tester, 'UP');
      expect(stage.dial.focus, 'dial.close');
      await stage.keys(tester, 'DOWN');
      expect(stage.dial.focus, 'dial.less');
      await stage.keys(tester, 'ESC');
      expect(stage.closed, 1);
    });

    testWidgets('go round with Tab', (tester) async {
      final stage = _Stage(_volume(200, max: 200));
      await stage.show(tester, byKey: true);
      final way = <String>[];
      for (var i = 0; i < 7; i++) {
        way.add(stage.dial.focus!);
        await stage.keys(tester, 'TAB');
      }
      expect(way, [
        'dial.less',
        'dial.slider',
        for (final preset in [0, 50, 100, 150, 200]) 'dial.preset.$preset',
      ]);
      expect(stage.dial.focus, 'dial.less');
      await stage.keys(tester, 'Shift+TAB');
      expect(stage.dial.focus, 'dial.preset.200');
    });

    testWidgets('only show where they are first after the mouse', (
      tester,
    ) async {
      final stage = _Stage(_volume(100));
      await stage.show(tester);
      expect(stage.dial.focus, isNull);
      await stage.keys(tester, 'ENTER');
      expect(stage.dial.focus, 'dial.less');
      expect(stage.asked, isEmpty);
      await stage.click(tester, 'dial.more');
      expect(stage.dial.focus, isNull);
      await stage.keys(tester, 'LEFT ENTER');
      expect(stage.dial.focus, 'dial.more');
      expect(stage.asked, [105, 110]);
    });

    testWidgets('that play the film stay the film\'s', (tester) async {
      final stage = _Stage(_volume(100));
      await stage.show(tester);
      await stage.keys(tester, 'PLAYPAUSE f');
      expect(stage.filmKeys, ['playPause down', 'playPause up']);
      expect(stage.closed, 0);
    });
  });

  testWidgets('it says what a glyph does, to a mouse that rests and to the '
      'focus at once', (tester) async {
    final stage = _Stage(_volume(100));
    await stage.show(tester);
    await stage.moveTo(tester, stage.placeOf('dial.more')!.center);
    expect(stage.texts, isNot(contains('Increase')));
    await tester.pump(const Duration(milliseconds: 520));
    expect(stage.texts, contains('Increase'));
    await stage.keys(tester, 'LEFT');
    expect(stage.texts, contains('Increase'));
    stage.osd.leave();
    await stage.rest(tester);
    expect(stage.texts, isNot(contains('Increase')));
    expect(stage.texts, contains('Decrease'));
  });

  testWidgets('it closes when the engine can do it no more, and takes a new '
      'range as it comes', (tester) async {
    final stage = _Stage(_speed(3));
    await stage.show(tester, byKey: true);
    expect(stage.texts, contains('4x'));
    await stage.keys(tester, 'DOWN RIGHT');
    expect(stage.dial.focus, 'dial.preset.400');
    stage.says.value = _speed(2, min: 0.5, max: 2);
    await stage.rest(tester);
    expect(stage.texts, isNot(contains('4x')));
    expect(stage.shown, '2x');
    expect(stage.dial.focus, 'dial.less');
    stage.says.value = null;
    await stage.rest(tester);
    expect(stage.closed, 1);
    expect(stage.osd.layers, isEmpty);
  });

  testWidgets('with nothing to choose it never opens', (tester) async {
    final stage = _Stage(_volume(100, min: 100, max: 100));
    await stage.show(tester);
    expect(stage.closed, 1);
    expect(stage.dial.isOpen, isFalse);
  });

  testWidgets('a click beside it closes it, one between its parts does not', (
    tester,
  ) async {
    final stage = _Stage(_volume(100));
    await stage.show(tester);
    await stage.clickAt(tester, stage.sheet.topCenter + const Offset(0, 6));
    expect(stage.closed, 0);
    await stage.clickAt(tester, const Offset(20, 20));
    expect(stage.closed, 1);
    expect(stage.asked, isEmpty);
  });

  testWidgets('figures above the recorded level are amber', (tester) async {
    final stage = _Stage(_volume(100));
    await stage.show(tester);
    Color? colorOf(String text) => stage._parts
        .map((found) => found.$1)
        .whereType<OsdText>()
        .firstWhere((part) => part.text == text && part.size > 20)
        .color;
    final usual = colorOf('100%');
    stage.says.value = _volume(105);
    await stage.rest(tester);
    expect(colorOf('105%'), isNot(usual));
  });
}

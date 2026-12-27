// The dial for the speed and the volume on the screen: where it stands, what a
// finger, a mouse, a keyboard and a remote do with it, and when it goes.
import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        InputModalityScope,
        NfChip,
        NfContext,
        NfSlider,
        NfTheme,
        nfAppShortcuts;
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/features/player/presentation/screen/player_look.dart';
import 'package:skystream/features/player/presentation/screen/value_dial_view.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/value_dial.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1180, 820),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

final _l10n = AppLocalizationsEn();

ValueDial? _speed(double rate, {double min = 0.25, double max = 4}) =>
    ValueDial.speed(_l10n, rate: rate, minRate: min, maxRate: max);

ValueDial? _volume(int level, {int min = 0, int max = 200}) =>
    ValueDial.volume(_l10n, level: level, min: min, max: max);

/// A player's page with one button, which opens the dial, and an engine that
/// does what it is asked.
class _Player {
  _Player(this.device, ValueDial? dial) : says = ValueNotifier(dial);

  final DeviceClass device;
  final ValueNotifier<ValueDial?> says;
  final asked = <int>[];
  final opener = FocusNode();
  bool isOpen = false;

  /// While it is set the engine takes its time.
  Completer<void>? busy;

  Future<void> _set(int value) async {
    asked.add(value);
    await busy?.future;
    says.value = says.value?.at(value);
  }

  Future<void> open(
    WidgetTester tester, {
    Size? window,
    double textScale = 1,
    Locale locale = const Locale('en'),
    TextDirection? direction,
    bool byKey = false,
  }) async {
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(says.dispose);
    addTearDown(opener.dispose);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        shortcuts: nfAppShortcuts(),
        theme: NfTheme.build(device: device),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Directionality(
            textDirection: direction ?? Directionality.of(context),
            child: InputModalityScope(
              television: device == DeviceClass.tv,
              child: FocusEngine(child: child!),
            ),
          ),
        ),
        home: PlayerLook(
          device: device,
          child: ColoredBox(
            color: const Color(0xFF607080),
            child: Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Builder(
                  builder: (context) => Focus(
                    focusNode: opener,
                    onKeyEvent: (_, event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.select) {
                        unawaited(_open(context));
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: GestureDetector(
                      key: const Key('opens'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => unawaited(_open(context)),
                      child: const SizedBox.square(dimension: 48),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    opener.requestFocus();
    await tester.pump();
    if (byKey) {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
    } else {
      await tester.tap(find.byKey(const Key('opens')));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> _open(BuildContext context) async {
    isOpen = true;
    final box = context.findRenderObject()! as RenderBox;
    await showValueDial(
      context,
      dial: says,
      set: _set,
      anchor: box.localToGlobal(Offset.zero) & box.size,
    );
    isOpen = false;
  }
}

final _less = find.bySemanticsLabel('Decrease');
final _more = find.bySemanticsLabel('Increase');
final _dial = find.byType(ValueDialView);

/// The dial's own box, its padding and its edge included.
Rect _surface(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('nf.surface')).first);

String _shown(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('dial.shown'))).data!;

/// The stop that has the focus.
String? _focused() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<NfChip>()
        ?.label ??
    FocusManager.instance.primaryFocus?.debugLabel;

void main() {
  testWidgets('it stands over its button on a tablet and a desktop, and in the '
      'middle elsewhere', (tester) async {
    for (final device in DeviceClass.values) {
      final player = _Player(device, _volume(100));
      await player.open(tester);
      final window = _windows[device]!;
      final at = _surface(tester);
      final button = tester.getRect(find.byKey(const Key('opens')));
      switch (device) {
        case DeviceClass.tablet || DeviceClass.desktop:
          expect(at.bottom, lessThan(button.top), reason: '$device');
          expect(at.right, closeTo(button.right, 1), reason: '$device');
          expect(find.bySemanticsLabel('Close'), findsNothing);
        case DeviceClass.phone || DeviceClass.tv:
          expect(at.center.dx, closeTo(window.width / 2, 1), reason: '$device');
          expect(find.bySemanticsLabel('Close'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('nothing of it leaves a window of 360 dp, large text included', (
    tester,
  ) async {
    for (final device in [
      DeviceClass.phone,
      DeviceClass.tablet,
      DeviceClass.desktop,
    ]) {
      for (final (window, scale) in const [
        (Size(360, 740), 1.0),
        (Size(360, 740), 1.3),
        (Size(740, 360), 1.3),
      ]) {
        final player = _Player(device, _speed(1.25));
        await player.open(tester, window: window, textScale: scale);
        final at = _surface(tester);
        final why = '$device $window $scale';
        expect(at.left, greaterThanOrEqualTo(12), reason: why);
        expect(at.top, greaterThanOrEqualTo(12), reason: why);
        expect(at.right, lessThanOrEqualTo(window.width - 12), reason: why);
        expect(at.bottom, lessThanOrEqualTo(window.height - 12), reason: why);
        for (final text in ['0.5x', '4x']) {
          await tester.ensureVisible(find.text(text));
          final chip = tester.getRect(find.widgetWithText(NfChip, text));
          expect(chip.left, greaterThan(at.left), reason: why);
          expect(chip.right, lessThan(at.right), reason: why);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a finger has 48 dp for each of them', (tester) async {
    for (final device in [DeviceClass.phone, DeviceClass.tablet]) {
      final player = _Player(device, _speed(1));
      await player.open(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a press works at once, and the dial follows whoever changes the '
      'value', (tester) async {
    final player = _Player(DeviceClass.phone, _speed(1));
    await player.open(tester);
    await tester.tap(_more);
    await tester.pump();
    expect(player.asked, [105]);
    expect(_shown(tester), '1.05x');
    await tester.tap(find.text('1.5x'));
    await tester.pump();
    expect(player.asked, [105, 150]);
    // A keyboard, a swipe or a phone's own remote.
    player.says.value = _speed(0.5);
    await tester.pump();
    expect(_shown(tester), '0.5x');
    expect(
      tester.widget<NfChip>(find.widgetWithText(NfChip, '0.5x')).selected,
      isTrue,
    );
    expect(player.isOpen, isTrue);
  });

  testWidgets('a volume above 100 % is amber, and no other', (tester) async {
    final player = _Player(DeviceClass.phone, _volume(100));
    await player.open(tester);
    final figure = find.byKey(const ValueKey('dial.shown'));
    final colors = tester.element(figure).nf.colors;
    (String, Color?) seen() =>
        (_shown(tester), tester.widget<Text>(figure).style?.color);
    expect(seen(), ('100%', colors.text1));
    await tester.tap(_more);
    await tester.pump();
    expect(seen(), ('105%', colors.skip));
    await tester.tap(_less);
    await tester.pump();
    expect(seen(), ('100%', colors.text1));
  });

  testWidgets('a drag gives the engine the newest value alone', (tester) async {
    final player = _Player(DeviceClass.desktop, _volume(100))
      ..busy = Completer();
    await player.open(tester);
    final slider = tester.getRect(find.byType(NfSlider));
    final finger = await tester.startGesture(
      slider.center,
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(Offset(slider.width / 24, 0));
      await tester.pump();
    }
    expect(player.asked, hasLength(1));
    final shown = _shown(tester);
    await finger.up();
    player.busy!.complete();
    await tester.pumpAndSettle();
    expect(player.asked, hasLength(2));
    expect('${player.asked.last}%', shown);
    expect(_shown(tester), shown);
  });

  testWidgets('held, + goes on by itself, faster after a second, and stops as '
      'it is let go', (tester) async {
    final player = _Player(DeviceClass.phone, _speed(1));
    await player.open(tester);
    final finger = await tester.startGesture(tester.getCenter(_more));
    await tester.pump(const Duration(milliseconds: 390));
    expect(player.asked, isEmpty);
    await tester.pump(const Duration(milliseconds: 20));
    expect(player.asked, hasLength(1));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final slow = player.asked.length;
    expect(slow, inInclusiveRange(10, 11));
    // A long press on a button brings its name up, and here it would lie over
    // the value.
    expect(find.text('Increase'), findsNothing);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final fast = player.asked.length - slow;
    expect(fast, greaterThan(slow + 5));
    final held = player.asked.length;
    // The tap that a finger's lifting ends in is no step more.
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
    expect(player.asked, hasLength(held));
    // The next press is one again.
    await tester.tap(_more);
    await tester.pump(const Duration(seconds: 1));
    expect(player.asked, hasLength(held + 1));
  });

  testWidgets('a finger that slides off + ends it', (tester) async {
    final player = _Player(DeviceClass.phone, _speed(1));
    await player.open(tester);
    final finger = await tester.startGesture(tester.getCenter(_more));
    await tester.pump(const Duration(milliseconds: 410));
    await finger.moveBy(const Offset(0, -80));
    await tester.pump(const Duration(seconds: 1));
    expect(player.asked, hasLength(1));
    await finger.up();
    await tester.pump();
    expect(player.asked, hasLength(1));
  });

  group('with a remote', () {
    testWidgets('it starts on +, and the slider is no stop', (tester) async {
      final player = _Player(DeviceClass.tv, _volume(100, min: 100));
      await player.open(tester, byKey: true);
      expect(_focused(), 'dial.more');
      // − has nothing to take away, so the arrow finds nobody there.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.more');
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(player.asked, [105]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.less');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      // 105 % is nearest to the first one, wherever − and + stand over them.
      expect(_focused(), '100%');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.more');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_focused(), '100%');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(player.isOpen, isFalse);
      expect(player.opener.hasPrimaryFocus, isTrue);
    });

    testWidgets('OK held raises it to the end and the focus stays on +', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv, _volume(150, min: 100));
      await player.open(tester, byKey: true);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(player.asked, [155]);
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(player.asked.last, 200);
      expect(player.asked, hasLength(10));
      expect(_focused(), 'dial.more');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.more');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.less');
      // Now it is one that can't be got to.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_focused(), 'dial.less');
    });

    testWidgets('the OK that opened it takes no step while it is still down', (
      tester,
    ) async {
      final player = _Player(DeviceClass.tv, _speed(1));
      await player.open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(_dial, findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(player.asked, isEmpty);
    });
  });

  testWidgets('it closes when the engine can do it no more, and takes a new '
      'range as it comes', (tester) async {
    for (final device in [DeviceClass.phone, DeviceClass.desktop]) {
      final player = _Player(device, _speed(3));
      await player.open(tester);
      expect(find.text('4x'), findsOneWidget);
      player.says.value = _speed(2, min: 0.5, max: 2);
      await tester.pump();
      expect(find.text('4x'), findsNothing);
      expect(_shown(tester), '2x');
      player.says.value = null;
      await tester.pumpAndSettle();
      expect(_dial, findsNothing);
      expect(player.isOpen, isFalse);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with nothing to choose it never opens', (tester) async {
    final player = _Player(DeviceClass.tv, _volume(100, min: 100, max: 100));
    await player.open(tester);
    expect(_dial, findsNothing);
    expect(player.isOpen, isFalse);
  });

  testWidgets('a touch outside closes it, and so does ×', (tester) async {
    for (final device in [DeviceClass.phone, DeviceClass.tablet]) {
      final player = _Player(device, _speed(1));
      await player.open(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(_dial, findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
    final player = _Player(DeviceClass.phone, _speed(1));
    await player.open(tester);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(_dial, findsNothing);
  });

  testWidgets('a screen reader raises and lowers it, and hears what a button '
      'did', (tester) async {
    final semantics = tester.ensureSemantics();
    final player = _Player(DeviceClass.phone, _volume(100));
    await player.open(tester);
    expect(
      tester.getSemantics(find.byType(NfSlider)),
      isSemantics(
        isSlider: true,
        label: 'Volume',
        value: '100%',
        increasedValue: '105%',
        decreasedValue: '95%',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Volume')),
      isSemantics(label: 'Volume', isHeader: true, namesRoute: true),
    );
    final shown = find.byKey(const ValueKey('dial.shown'));
    expect(tester.getSemantics(shown), isSemantics(isLiveRegion: false));
    tester.semantics.tap(find.semantics.byLabel('Increase'));
    await tester.pump();
    expect(
      tester.getSemantics(shown),
      isSemantics(label: '105%', isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('right to left it is mirrored', (tester) async {
    final player = _Player(DeviceClass.desktop, _volume(50));
    await player.open(tester, direction: TextDirection.rtl);
    expect(tester.getCenter(_more).dx, lessThan(tester.getCenter(_less).dx));
    expect(
      tester.getCenter(find.text('0%')).dx,
      greaterThan(tester.getCenter(find.text('200%')).dx),
    );
  });

  group('Pictures:', () {
    setUpAll(loadAppTestFonts);

    testWidgets('golden: what it looks like', skip: skipGoldens, (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        final least = device == DeviceClass.tv ? 100 : 0;
        for (final (name, dial) in [
          ('speed', _speed(1.25)),
          ('volume', _volume(140, min: least)),
          ('volume_end', _volume(200, min: least)),
        ]) {
          final player = _Player(device, dial);
          await player.open(tester, byKey: device == DeviceClass.tv);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/player_dial_${name}_${device.name}.png'),
          );
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });
}

// "Full screen mode" on a desktop: the TV's layout in a window as large as a TV's,
// drawn as large as the screen. What it is drawn over is in `player_over_film`'s.
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skystream/features/player/presentation/screen/tv_look_scale.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';

class _Counts extends StatefulWidget {
  const _Counts();

  @override
  State<_Counts> createState() => _CountsState();
}

class _CountsState extends State<_Counts> {
  int count = 0;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.grab,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => count++),
      child: Text('$count'),
    ),
  );
}

Future<MediaQueryData> _show(
  WidgetTester tester, {
  required TargetPlatform platform,
  DeviceClass device = DeviceClass.tv,
  Size window = const Size(1920, 1080),
}) async {
  tester.view
    ..physicalSize = window * 2
    ..devicePixelRatio = 2
    ..padding = const FakeViewPadding(top: 80)
    ..viewPadding = const FakeViewPadding(top: 80)
    ..systemGestureInsets = const FakeViewPadding(left: 40);
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = platform;
  late MediaQueryData seen;
  await tester.pumpWidget(
    MediaQuery.withClampedTextScaling(
      minScaleFactor: 1.5,
      maxScaleFactor: 1.5,
      child: MaterialApp(
        home: TvLookScale(
          device: device,
          child: Builder(
            builder: (context) {
              seen = MediaQuery.of(context);
              return const Align(
                alignment: Alignment.bottomRight,
                child: SizedBox(width: 100, height: 50, child: _Counts()),
              );
            },
          ),
        ),
      ),
    ),
  );
  debugDefaultTargetPlatformOverride = null;
  return seen;
}

void main() {
  testWidgets('gives its child a TV\'s window, and draws that larger', (
    tester,
  ) async {
    final seen = await _show(tester, platform: TargetPlatform.windows);
    expect(seen.size, const Size(960, 540));
    expect(seen.viewPadding, const EdgeInsets.only(top: 20));
    expect(seen.padding, const EdgeInsets.only(top: 20));
    expect(seen.systemGestureInsets, const EdgeInsets.only(left: 10));
    // As many pixels as there are on the screen.
    expect(seen.size * seen.devicePixelRatio, const Size(3840, 2160));
    expect(seen.textScaler.scale(10), 15);
    expect(
      tester.getRect(find.byType(_Counts)),
      const Rect.fromLTRB(1720, 980, 1920, 1080),
    );
  });

  testWidgets('a tap and the mouse hit what they point at', (tester) async {
    await _show(tester, platform: TargetPlatform.linux);
    await tester.tapAt(const Offset(1730, 990));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    // There it would be without being drawn larger.
    await tester.tapAt(const Offset(1700, 970));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1910, 1070));
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.grab,
    );
    await mouse.removePointer();
  });

  testWidgets('what is in it goes on as the window is pulled larger', (
    tester,
  ) async {
    await _show(
      tester,
      platform: TargetPlatform.macOS,
      window: const Size(900, 500),
    );
    await tester.tap(find.byType(_Counts));
    final seen = await _show(tester, platform: TargetPlatform.macOS);
    expect(seen.size, const Size(960, 540));
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('everywhere else there is nothing round it', (tester) async {
    for (final (platform, device) in const [
      (TargetPlatform.android, DeviceClass.tv),
      (TargetPlatform.windows, DeviceClass.desktop),
      (TargetPlatform.iOS, DeviceClass.phone),
    ]) {
      final seen = await _show(tester, platform: platform, device: device);
      expect(seen.size, const Size(1920, 1080));
      expect(find.byType(FittedBox), findsNothing);
    }
  });
}

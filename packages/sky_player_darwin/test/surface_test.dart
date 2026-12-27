import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/src/surface.dart';

void main() {
  /// What Flutter's engine was asked to make: the views' type and parameters.
  final made = <List<Object?>>[];

  setUp(() {
    made.clear();
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
          if (call.method != 'create') return null;
          final arguments = call.arguments as Map<Object?, Object?>;
          final params = arguments['params'] as Uint8List?;
          made.add([
            arguments['viewType'],
            params == null
                ? null
                : const StandardMessageCodec().decodeMessage(
                    ByteData.sublistView(params),
                  ),
          ]);
          return null;
        });
  });

  /// Shows player 7 above something that counts taps.
  Future<int Function()> show(WidgetTester tester) async {
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
            ),
            Builder(builder: (context) => buildDarwinSurface(context, 7)),
          ],
        ),
      ),
    );
    await tester.pump();
    return () => taps;
  }

  for (final (platform, view) in [
    (TargetPlatform.iOS, UiKitView),
    (TargetPlatform.macOS, AppKitView),
  ]) {
    testWidgets(
      'on ${platform.name} the native view of the player shows, and lets '
      'every tap through',
      (tester) async {
        final taps = await show(tester);
        expect(find.byType(view), findsOneWidget);
        expect(made, [
          [
            'dev.akash.skyplayer/view',
            {'playerId': 7},
          ],
        ]);
        await tester.tapAt(tester.getCenter(find.byType(view)));
        expect(taps(), 1);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'anywhere else there is no native view',
    (tester) async {
      await show(tester);
      expect(made, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant(
      TargetPlatform.values.toSet()
        ..removeAll([TargetPlatform.iOS, TargetPlatform.macOS]),
    ),
  );
}

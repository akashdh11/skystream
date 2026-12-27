import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';

/// Shows the surface of player 7 in front of something that counts taps.
Widget _screen({VoidCallback? onTap, MediaQueryData media = _tv}) => MediaQuery(
  data: media,
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
          ),
        ),
        const Positioned.fill(child: SkyPlayerSurface(playerId: 7)),
      ],
    ),
  ),
);

const _tv = MediaQueryData(size: Size(960, 540), devicePixelRatio: 4);

void main() {
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(
    () => TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null),
  );

  testWidgets('asks for Hybrid Composition, our view type and its player', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    final create = calls.singleWhere((c) => c.method == 'create');
    final arguments = create.arguments as Map<Object?, Object?>;
    expect(arguments['viewType'], 'dev.akash.skyplayer/view');
    // Only initExpensiveAndroidView says `hybrid` without a fallback. Any other
    // way ends in a texture on some devices, which can't hold a SurfaceView.
    expect(arguments['hybrid'], isTrue);
    expect(arguments, isNot(contains('hybridFallback')));
    final params = ByteData.sublistView(arguments['params']! as Uint8List);
    expect(const StandardMessageCodec().decodeMessage(params), {'playerId': 7});
  });

  testWidgets('a view is for one density of the screen, and for any size', (
    tester,
  ) async {
    // Flutter scales a native view by the density at which it was made, for
    // good. So the picture would shrink with the density of another display.
    List<Object?> views(String method) => [
      for (final call in calls)
        if (call.method == method)
          (call.arguments as Map<Object?, Object?>)['id'],
    ];
    await tester.pumpWidget(_screen());
    await tester.pump();
    final first = views('create').single;

    await tester.pumpWidget(
      _screen(media: _tv.copyWith(size: const Size(540, 960))),
    );
    await tester.pump();
    expect(views('create'), [first], reason: 'a turned phone keeps its view');

    await tester.pumpWidget(_screen(media: _tv.copyWith(devicePixelRatio: 2)));
    await tester.pump();
    expect(views('create'), [first, isNot(first)]);
    expect(views('dispose'), [first]);
  });

  testWidgets('lets touches through to what is behind it', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_screen(onTap: () => taps++));
    await tester.pump();

    await tester.tapAt(tester.getCenter(find.byType(SkyPlayerSurface)));
    expect(taps, 1);
    expect(calls.map((c) => c.method), isNot(contains('touch')));
  });

  testWidgets('is no stop for the D-pad or the Tab key', (tester) async {
    final scope = FocusScopeNode();
    addTearDown(scope.dispose);
    await tester.pumpWidget(FocusScope(node: scope, child: _screen()));
    await tester.pump();

    expect(find.byType(SkyPlayerSurface), findsOneWidget);
    expect(scope.traversalDescendants, isEmpty);
  });

  testWidgets('has nothing for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      Semantics(
        container: true,
        label: 'Film',
        textDirection: TextDirection.ltr,
        child: _screen(),
      ),
    );
    await tester.pump();

    expect(find.byType(AndroidViewSurface), findsOneWidget);
    // What the app says about the picture stays as the app says it.
    expect(
      find.semantics.byLabel('Film').evaluate().single,
      isSemantics(label: 'Film', isFocusable: false),
    );
    // A node of the view's own would have Android look into the native view.
    expect(
      find.semantics.byPredicate((node) => node.platformViewId != null),
      findsNothing,
    );
    semantics.dispose();
  });
}

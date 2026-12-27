import 'dart:ui';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:challenge_browser/src/messages.g.dart' hide FocusDirection;
import 'package:challenge_browser/src/view.dart' show debugPictureOnTop, isWaylandEnvironment;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_host.dart';

void main() {
  group('back from another app:', _backFromAnotherApp);
  group("under Flutter's picture:", _seenThroughFlutter);
  group('before it has painted anything:', _covered);
}

/// Every engine shows white until a page has painted something: the app's ground shows in its place.
void _covered() {
  const ground = Color(0xFF101014);
  late FakeHost host;
  late ChallengeBrowser browser;

  void platformViews(Future<Object?>? Function(MethodCall)? answer) => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform_views, answer);

  /// What the page says to whether it has painted something, wherever it is asked.
  void paints(bool answer) => host
    ..evaluateReply = '"$answer"'
    ..evaluateIsolatedReply = '"$answer"'
    ..devToolsReplies = {
      'Page.getFrameTree': '{"frameTree":{"frame":{"id":"F1"}}}',
      'Page.createIsolatedWorld': '{"executionContextId":7}',
      'Runtime.evaluate': '{"result":{"type":"string","value":"$answer"}}',
    };

  setUp(() async {
    ChallengeBrowser.debugResetCapabilities();
    host = FakeHost();
    paints(false);
    browser = await ChallengeBrowser.create();
    // A platform view is there only once the platform has made it, and none before takes a touch.
    platformViews((_) async => null);
  });
  tearDown(() {
    platformViews(null);
    ChallengeBrowser.debugResetCapabilities();
  });

  Future<void> show(WidgetTester tester, {Color? ground = ground}) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: ChallengeBrowserView(browser: browser, ground: ground),
    ),
  );

  final cover = find.byWidgetPredicate((widget) => widget is ColoredBox && widget.color == ground);
  const half = Duration(milliseconds: 500);

  testWidgets('a platform view has it drawn over', (tester) async {
    await show(tester);
    await tester.pump(half);
    expect(cover, findsOneWidget);
    paints(true);
    await tester.pump(half);
    await tester.pump();
    expect(cover, findsNothing);
    expect(host.callsOf('setGround'), isEmpty);
    expect(host.callsOf('evaluate'), isEmpty, reason: 'the page could notice');
    // Shown again, it is as it was.
    await tester.pumpWidget(const SizedBox());
    paints(false);
    await show(tester);
    expect(cover, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // WebKit notes a paint before it is on the screen: the browser's white came between (iOS simulator, 251).
  testWidgets("Apple's WebKit is asked for a frame after the paint", (tester) async {
    await show(tester);
    await tester.pump(half);
    for (final call in host.callsOf('evaluateIsolated')) {
      expect(call.last, contains('requestAnimationFrame(() => requestAnimationFrame('));
    }
    expect(host.callsOf('evaluateIsolated'), isNotEmpty);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}));

  testWidgets('a touch or click shows the page', (tester) async {
    await show(tester);
    await tester.pump(half);
    expect(cover, findsOneWidget);
    await tester.tapAt(tester.getCenter(cover));
    await tester.pump();
    expect(cover, findsNothing);
    final looks = host.callsOf('evaluateIsolated').length;
    await tester.pump(half);
    expect(host.callsOf('evaluateIsolated'), hasLength(looks));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets("a click on what Linux draws there shows the page, and leaves it the keys", (tester) async {
    await show(tester);
    await tester.pump(half);
    tester.binding.focusManager.rootScope.descendants.firstWhere((node) => node.canRequestFocus).requestFocus();
    await tester.pump();
    await tester.tapAt(tester.getCenter(cover));
    await tester.pump();
    expect(cover, findsNothing);
    expect(host.callsOf('setGround').last, [browser.id, null]);
    expect(host.callsOf('refocus'), [
      [browser.id],
    ]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a ground taken away shows the page as it is', (tester) async {
    await show(tester);
    await tester.pump(half);
    await show(tester, ground: null);
    expect(host.callsOf('setGround').last, [browser.id, null]);
    expect(cover, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('another page in its place has its own', (tester) async {
    final first = browser;
    await show(tester);
    await tester.pump(half);
    paints(true);
    await tester.pump(half);
    paints(false);
    browser = await ChallengeBrowser.create();
    await show(tester);
    await tester.pump(half);
    expect(host.callsOf('setGround'), [
      [first.id, 0xFF101014],
      [first.id, null],
      [browser.id, 0xFF101014],
    ]);
    // Gone before it had painted: its window is as every other.
    await tester.pumpWidget(const SizedBox());
    expect(host.callsOf('setGround').last, [browser.id, null]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a window of its own has it for its ground, and white after: many pages count on that', (tester) async {
    await show(tester);
    await tester.pump(half);
    expect(host.callsOf('setGround'), [
      [browser.id, 0xFF101014],
    ]);
    // Linux leaves the window unseen until then, and has it drawn below it, or over the hole for it.
    expect(cover, defaultTargetPlatform == TargetPlatform.linux ? findsOneWidget : findsNothing);
    paints(true);
    await tester.pump(half);
    await tester.pump();
    expect(host.callsOf('setGround').last, [browser.id, null]);
    expect(cover, findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.linux}));

  testWidgets('one that never paints, or never answers, is shown all the same', (tester) async {
    host.capabilities = PageCapabilities(canTap: true, isolatedWorlds: false);
    for (final hangs in [false, true]) {
      host.evaluateHangs = hangs;
      browser = await ChallengeBrowser.create();
      await show(tester);
      await tester.pump(half);
      expect(cover, findsOneWidget, reason: '$hangs');
      for (var i = 0; i < 6; i++) {
        await tester.pump(half);
      }
      await tester.pump();
      expect(cover, findsNothing, reason: '$hangs');
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('without a ground it is shown as it is', (tester) async {
    await show(tester, ground: null);
    await tester.pump(half);
    expect(host.callsOf('evaluateIsolated'), isEmpty);
    expect(cover, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

/// A desktop's page while another app is in front: Flutter parks its own focus then, to give it back after.
void _backFromAnotherApp() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeHost host;
  late ChallengeBrowser browser;
  late FocusNode other;

  setUp(() => host = FakeHost());

  /// A page beside another control, with the keyboard in the page.
  Future<void> open(WidgetTester tester) async {
    FocusManager.instance.listenToApplicationLifecycleChangesIfSupported();
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    other = FocusNode(debugLabel: 'other');
    addTearDown(other.dispose);
    browser = await ChallengeBrowser.create();
    await tester.pumpWidget(_Beside(other: other, browser: browser));
    await tester.pumpAndSettle();
    expect(host.callsOf('focus'), [
      [browser.id, true],
    ]);
  }

  void app(WidgetTester tester, AppLifecycleState state) => tester.binding.handleAppLifecycleStateChanged(state);

  /// What Windows says first: its view lost the keyboard, or has it again.
  void view(WidgetTester tester, ViewFocusState state) => tester.binding.handleViewFocusChanged(
    ViewFocusEvent(viewId: tester.view.viewId, state: state, direction: ViewFocusDirection.undefined),
  );

  Future<void> away(WidgetTester tester) async {
    app(tester, AppLifecycleState.inactive);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    app(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  testWidgets('back from another app, the page goes on where it was, each time', (tester) async {
    await open(tester);
    for (var trip = 1; trip <= 2; trip++) {
      await away(tester);
      expect(host.callsOf('blur'), hasLength(trip));
      expect(host.callsOf('refocus'), hasLength(trip - 1));
      await back(tester);
      expect(host.callsOf('refocus'), hasLength(trip));
    }
    expect(host.callsOf('refocus').last, [browser.id]);
    expect(host.callsOf('focus'), hasLength(1), reason: 'again would start at its first control');
  }, variant: linux);

  testWidgets("it gets the keyboard after Flutter's own view, which asks for it as well", (tester) async {
    await open(tester);
    await away(tester);
    final asked = tester.platformDispatcher.testFocusEvents.length;
    app(tester, AppLifecycleState.resumed);
    await tester.idle();
    expect(tester.platformDispatcher.testFocusEvents, hasLength(asked + 1));
    expect(host.callsOf('refocus'), isEmpty);
    await tester.pump();
    expect(host.callsOf('refocus'), hasLength(1));
  }, variant: linux);

  testWidgets('a page that lost the keyboard first, as the app went, gives up its claim to it too', (tester) async {
    await open(tester);
    await host.emit(browser.id, PageEvent(kind: PageEventKind.blurred));
    await away(tester);
    expect(host.callsOf('blur'), hasLength(1));
    await back(tester);
    expect(host.callsOf('refocus'), hasLength(1));
    expect(host.callsOf('focus'), hasLength(1));
  }, variant: linux);

  testWidgets('the same where the view says that it lost the keyboard before the app does', (tester) async {
    await open(tester);
    view(tester, ViewFocusState.unfocused);
    await tester.pumpAndSettle();
    app(tester, AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(host.callsOf('blur'), hasLength(1));
    view(tester, ViewFocusState.focused);
    app(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(host.callsOf('refocus'), hasLength(1));
    expect(host.callsOf('focus'), hasLength(1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a second trip before the page has the keyboard again changes nothing', (tester) async {
    await open(tester);
    await away(tester);
    app(tester, AppLifecycleState.resumed);
    await tester.idle();
    await away(tester);
    expect(host.callsOf('refocus'), isEmpty);
    await back(tester);
    expect(host.callsOf('refocus'), hasLength(1));
    expect(host.callsOf('focus'), hasLength(1));
  }, variant: linux);

  testWidgets('another control that took the focus meanwhile keeps it, and Tab enters the page at its edge', (
    tester,
  ) async {
    await open(tester);
    await away(tester);
    other.requestFocus();
    await tester.pumpAndSettle();
    await back(tester);
    expect(other.hasFocus, isTrue);
    expect(host.callsOf('refocus'), isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(other.hasFocus, isFalse);
    expect(host.callsOf('refocus'), isEmpty);
    expect(host.callsOf('focus'), [
      [browser.id, true],
      [browser.id, true],
    ]);
  }, variant: linux);

  testWidgets('a click on another control takes the keys at once', (tester) async {
    await open(tester);
    other.requestFocus();
    await tester.pumpAndSettle();
    expect(host.callsOf('blur'), [
      [browser.id],
    ]);
  }, variant: linux);
}

/// Under Wayland Flutter's picture lies over the page, which shows through a hole in it.
void _seenThroughFlutter() {
  const picture = ValueKey('picture');
  const place = Rect.fromLTWH(100, 50, 300, 200);
  final linux = TargetPlatformVariant.only(TargetPlatform.linux);
  late ChallengeBrowser browser;
  late FakeHost host;

  setUp(() async {
    debugPictureOnTop = true;
    host = FakeHost();
    browser = await ChallengeBrowser.create();
  });
  tearDown(() => debugPictureOnTop = null);

  /// A page at [at] on a white ground, under [over], in what [around] puts round it.
  Widget page({Rect at = place, Widget? over, Widget Function(Widget page)? around}) => Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(
      key: picture,
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: at,
              child: (around ?? (page) => page)(ChallengeBrowserView(browser: browser)),
            ),
            ?over,
          ],
        ),
      ),
    ),
  );

  /// How much of the desktop's window shows at each of [points]: 0 for none.
  Future<List<int>> shows(WidgetTester tester, List<Offset> points) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(picture));
    // The picture of the last frame: the page may have asked for another.
    final layer = boundary.debugLayer! as OffsetLayer;
    return (await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & boundary.size);
      final bytes = (await image.toByteData())!;
      final width = image.width;
      image.dispose();
      return [for (final at in points) 255 - bytes.getUint8((at.dy.toInt() * width + at.dx.toInt()) * 4 + 3)];
    }))!;
  }

  /// Just inside [at]'s corners, then just outside of them.
  List<Offset> edges(Rect at) => [
    at.topLeft,
    at.bottomRight - const Offset(1, 1),
    at.topLeft - const Offset(1, 1),
    at.bottomRight,
  ];

  /// Where the page's window was put, in order.
  List<Rect> placed() => [
    for (final [_, frame] in host.callsOf('setFrame'))
      if (frame case final PageFrame at) Rect.fromLTWH(at.left, at.top, at.width, at.height),
  ];

  testWidgets('Wayland: the page shows through where it is, and nowhere else', (tester) async {
    await tester.pumpWidget(page());
    expect(await shows(tester, [place.center]), [0], reason: 'it is not there yet');
    expect(placed(), [place]);
    await tester.pump();
    expect(await shows(tester, [place.center, ...edges(place)]), [255, 255, 255, 0, 0]);
    await tester.pumpAndSettle();
    expect(placed(), [place], reason: 'it stays where it is');
  }, variant: linux);

  testWidgets('it does so where it is moved and made larger', (tester) async {
    await tester.pumpWidget(page());
    await tester.pump();
    const next = Rect.fromLTWH(20, 150, 500, 300);
    await tester.pumpWidget(page(at: next));
    expect(await shows(tester, edges(next)), [255, 255, 0, 0]);
    expect(await shows(tester, [place.topLeft]), [0]);
    await tester.pumpAndSettle();
    expect(placed(), [place, next]);
  }, variant: linux);

  testWidgets('between two pixels it is on whole ones, as its window is', (tester) async {
    await tester.pumpWidget(page(at: const Rect.fromLTWH(100.5, 50.5, 300, 200)));
    await tester.pumpAndSettle();
    expect(await shows(tester, edges(const Rect.fromLTWH(101, 51, 300, 200))), [255, 255, 0, 0]);
  }, variant: linux);

  testWidgets('what the app draws over the page is seen whole', (tester) async {
    final over = Rect.fromCenter(center: place.bottomCenter, width: 80, height: 40);
    await tester.pumpWidget(
      page(
        over: Positioned.fromRect(
          rect: over,
          child: const ColoredBox(color: Color(0xFF202020)),
        ),
      ),
    );
    await tester.pump();
    expect(await shows(tester, [place.center, over.topLeft, over.center]), [255, 0, 0]);
  }, variant: linux);

  testWidgets('a page that is closed leaves no hole', (tester) async {
    await tester.pumpWidget(page());
    await tester.pump();
    await browser.dispose();
    await tester.pumpWidget(page(at: place.shift(const Offset(5, 0))));
    expect(await shows(tester, [place.center]), [0]);
  }, variant: linux);

  testWidgets('X11 and Windows: the page lies over the picture, which has no hole', (tester) async {
    debugPictureOnTop = defaultTargetPlatform == TargetPlatform.windows;
    await tester.pumpWidget(page());
    await tester.pump();
    expect(await shows(tester, [place.center]), [0]);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.windows}));

  testWidgets('the page follows a dialog that still grows round it', (tester) async {
    // What stands round a dialog's page keeps its picture as the dialog grows: a scroll view does.
    await tester.pumpWidget(
      page(
        around: (page) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.9, end: 1),
          duration: const Duration(milliseconds: 240),
          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
          child: RepaintBoundary(child: page),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(placed().last, place);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.windows}));

  test('Wayland is what GTK picks', () {
    expect(isWaylandEnvironment({'WAYLAND_DISPLAY': 'wayland-0'}), isTrue);
    expect(isWaylandEnvironment({'WAYLAND_DISPLAY': 'wayland-0', 'GDK_BACKEND': 'wayland,x11'}), isTrue);
    expect(isWaylandEnvironment({'WAYLAND_DISPLAY': 'wayland-0', 'GDK_BACKEND': 'x11'}), isFalse);
    expect(isWaylandEnvironment({'WAYLAND_DISPLAY': ''}), isFalse);
    expect(isWaylandEnvironment({'DISPLAY': ':0'}), isFalse);
  });
}

/// Another control, and [browser]'s page under it.
class _Beside extends StatelessWidget {
  const _Beside({required this.other, required this.browser});

  final FocusNode other;
  final ChallengeBrowser browser;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xFF000000),
    pageRouteBuilder: <T>(settings, builder) =>
        PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
    home: Column(
      children: [
        Focus(focusNode: other, child: const SizedBox(height: 50, width: 50)),
        Expanded(child: ChallengeBrowserView(browser: browser, autofocus: true)),
      ],
    ),
  );
}

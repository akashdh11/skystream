// Plan 7C, R2 and R3: what a computer says reaches Flutter's animations, the
// binding's flags and the widgets, without moving the app in the tree. (The
// player still asks the engine alone.)
import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:skystream/app/bootstrap/bare_app.dart';
import 'package:skystream/app/desktop/app_binding.dart';
import 'package:skystream/app/desktop/system_access.dart';
import 'package:skystream/app/desktop/system_access_scope.dart';

import '../../support/page_names.dart' show announced;

class _Binding extends AutomatedTestWidgetsFlutterBinding
    with SystemAccessBinding {}

final class _Computer implements SystemAccessSource {
  final StreamController<SystemAccess> says = StreamController();

  @override
  Stream<SystemAccess> watch() => says.stream;
}

/// Counts the times it was made, which is once for as long as it keeps its
/// place in the tree.
class _App extends StatefulWidget {
  const _App(this.seen);

  final List<({bool navigation, bool still})> seen;
  static int made = 0;

  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  @override
  void initState() {
    super.initState();
    _App.made++;
  }

  @override
  Widget build(BuildContext context) {
    widget.seen.add((
      navigation: MediaQuery.accessibleNavigationOf(context),
      still: MediaQuery.disableAnimationsOf(context),
    ));
    return const SizedBox();
  }
}

void main() {
  final binding = _Binding();
  late _Computer computer;
  final seen = <({bool navigation, bool still})>[];

  setUp(() {
    _App.made = 0;
    seen.clear();
    binding.hearSystemAccess(computer = _Computer());
  });
  tearDown(() async {
    computer.says.add(nobodyAsked);
    await pumpEventQueue();
  });

  Future<void> open(WidgetTester tester) =>
      tester.pumpWidget(SystemAccessScope(child: _App(seen)));

  /// The computer says it: one turn until it is heard, one until it is drawn.
  Future<void> say(WidgetTester tester, SystemAccess access) async {
    computer.says.add(access);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('before an answer all is as the engine says, and a late one '
      'reaches the app where it stands', (tester) async {
    await open(tester);
    expect(seen, [(navigation: false, still: false)]);
    expect(
      SemanticsBinding.instance.accessibilityFeatures,
      same(tester.platformDispatcher.accessibilityFeatures),
    );

    await say(tester, (isReaderOn: true, wantsLessMotion: false));
    expect(seen.last, (navigation: true, still: false));
    expect(
      SemanticsBinding.instance.accessibilityFeatures.accessibleNavigation,
      isTrue,
    );
    expect(SemanticsBinding.instance.disableAnimations, isFalse);

    await say(tester, (isReaderOn: false, wantsLessMotion: true));
    expect(seen.last, (navigation: false, still: true));
    expect(SemanticsBinding.instance.disableAnimations, isTrue);
    final said = SemanticsBinding.instance.accessibilityFeatures;
    expect(said.disableAnimations && said.reduceMotion, isTrue);
    expect(_App.made, 1, reason: 'the app was not moved in the tree');
  });

  testWidgets('one that fails changes nothing, and is heard on', (
    tester,
  ) async {
    await open(tester);
    computer.says.addError(StateError('no bus'));
    await tester.pump();
    expect(seen, [(navigation: false, still: false)]);
    await say(tester, (isReaderOn: true, wantsLessMotion: false));
    expect(seen.last.navigation, isTrue);
  });

  testWidgets("the engine's own yes stands, whatever the computer says", (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          accessibleNavigation: true,
          disableAnimations: true,
          boldText: true,
        );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester);
    for (final access in const [
      (isReaderOn: true, wantsLessMotion: false),
      (isReaderOn: false, wantsLessMotion: true),
      nobodyAsked,
    ]) {
      await say(tester, access);
      expect(seen.last, (navigation: true, still: true), reason: '$access');
      final said = SemanticsBinding.instance.accessibilityFeatures;
      expect(
        said.accessibleNavigation && said.disableAnimations && said.boldText,
        isTrue,
        reason: '$access',
      );
      expect(
        SemanticsBinding.instance.disableAnimations,
        isTrue,
        reason: '$access',
      );
    }
  });

  testWidgets("a change of the engine's is heard beside the computer's word", (
    tester,
  ) async {
    await open(tester);
    await say(tester, (isReaderOn: false, wantsLessMotion: true));
    expect(seen.last, (navigation: false, still: true));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    expect(seen.last, (navigation: true, still: true));
    final said = SemanticsBinding.instance.accessibilityFeatures;
    expect(said.accessibleNavigation && said.disableAnimations, isTrue);
  });

  testWidgets(
    'live text below is announced: the engine tells no reader of it',
    (tester) async {
      await tester.pumpWidget(
        SystemAccessScope(
          child: Semantics(
            liveRegion: true,
            label: '3 results',
            textDirection: TextDirection.ltr,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      expect(announced(tester), ['3 results']);
    },
    variant: TargetPlatformVariant.desktop(),
  );

  testWidgets('and on a page that stands in the place of the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      BareApp(
        facts: const DeviceFacts(
          isTv: false,
          isDesktopOs: true,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 8192,
        ),
        locale: const Locale('en'),
        page: Semantics(
          liveRegion: true,
          label: 'SkyStream did not start',
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(announced(tester), ['SkyStream did not start']);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('with less motion a pushed page stands after a frame', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    PageRoute<void> page() => PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => const SizedBox(),
    );
    await tester.pumpWidget(
      SystemAccessScope(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(key: navigator, onGenerateRoute: (_) => page()),
        ),
      ),
    );
    for (final (access, stands) in const [
      ((isReaderOn: false, wantsLessMotion: true), true),
      (nobodyAsked, false),
    ]) {
      await say(tester, access);
      final next = page();
      navigator.currentState!.push(next).ignore();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(next.animation!.isCompleted, stands, reason: '$access');
      await tester.pumpAndSettle();
    }
  });

  testWidgets('with less motion an animation stands at its end after a frame', (
    tester,
  ) async {
    await say(tester, (isReaderOn: false, wantsLessMotion: true));
    final move = AnimationController(
      vsync: tester,
      duration: const Duration(seconds: 1),
    );
    move.forward().ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(move.value, 1);

    await say(tester, nobodyAsked);
    move
      ..value = 0
      ..forward().ignore();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(move.value, closeTo(.06, .001));
    move.dispose();
  });
}

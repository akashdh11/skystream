// Plan 3G (Task 3G-10b; Ruling 3G-13): RouteNote, the note plan 3E made for
// Home (Ruling 3E-58), moved to lib/common/widgets/ so Search can share it.
// It notes the route its child lies in, and the key the focus memory names
// that route by, for a state above it that reads them without depending on
// the route:
// - a page pushed over the note's child and its pop build the note alone:
//   neither its child nor the holder above it is built again;
// - onRoute hears the child's route and its key as the note is first built,
//   and again as the route changes, at the push and at the pop.
//
// The note lies on a page made from a Page with a ValueKey, as go_router's
// pages have one, so the focus memory names its route by the page's key, not
// by the route itself (`FocusMemory.routeKeyOf`). A cover is pushed over it
// and popped with no transition.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusMemory;
import 'package:skystream/common/widgets/route_note.dart';

/// The key of the note's page.
const _pageKey = ValueKey<String>('note.page');

/// What the note's child lies under: the state above the note, which builds
/// it with the child, as Home's screen, rails and hero do.
class _Holder extends StatelessWidget {
  const _Holder({required this.onRoute});

  final void Function(ModalRoute<Object?>? route, Object routeKey) onRoute;

  @override
  Widget build(BuildContext context) =>
      RouteNote(onRoute: onRoute, child: const _Child());
}

/// The note's child.
class _Child extends StatelessWidget {
  const _Child();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// A page of [child] that comes and goes with no transition, its route's
/// settings the page itself, as a page of go_router's has them.
final class _Page extends Page<void> {
  const _Page({required LocalKey super.key, required this.child});

  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => PageRouteBuilder<void>(
    settings: this,
    pageBuilder: (_, _, _) => child,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}

/// The builds of the note, of its holder and of its child, as the framework
/// builds each element (`debugOnRebuildDirtyWidget`), counted from the
/// probe's making to the case's end.
final class _Builds {
  _Builds() {
    final before = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      before?.call(element, builtOnce);
      switch (element.widget) {
        case RouteNote():
          _note++;
        case _Holder():
          _holder++;
        case _Child():
          _child++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = before);
  }

  int _note = 0;
  int _holder = 0;
  int _child = 0;

  /// The builds [body] makes.
  Future<({int note, int holder, int child})> during(
    Future<void> Function() body,
  ) async {
    final (note, holder, child) = (_note, _holder, _child);
    await body();
    return (
      note: _note - note,
      holder: _holder - holder,
      child: _child - child,
    );
  }
}

/// The note on its page, under a navigator over which a cover is pushed and
/// popped.
final class _Note {
  _Note(this.tester);

  final WidgetTester tester;

  /// The navigator's key.
  final _navigator = GlobalKey<NavigatorState>();

  /// Shows the note's page alone, its holder handing [onRoute] to the note.
  Future<void> show({
    required void Function(ModalRoute<Object?>? route, Object routeKey) onRoute,
  }) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Navigator(
        key: _navigator,
        pages: [
          _Page(
            key: _pageKey,
            child: _Holder(onRoute: onRoute),
          ),
        ],
        onDidRemovePage: (_) {},
      ),
    ),
  );

  /// A cover is pushed over the note's page, and its push ends.
  Future<void> push() async {
    unawaited(
      _navigator.currentState!.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const SizedBox.expand(),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// The cover is popped, and its pop ends.
  Future<void> pop() async {
    _navigator.currentState!.pop();
    await tester.pump();
    await tester.pump();
  }
}

/// What [RouteNote.onRoute] heard once: the route, its key, and whether the
/// route was the navigator's current one then.
typedef _Heard = ({ModalRoute<Object?>? route, Object key, bool current});

void main() {
  testWidgets("a push over the note's child and its pop build the note alone, "
      'never the child', (tester) async {
    final builds = _Builds();
    final note = _Note(tester);
    await note.show(onRoute: (_, _) {});
    expect(find.byType(_Child), findsOneWidget);
    final pushed = await builds.during(note.push);
    expect(find.byType(_Child), findsNothing, reason: 'covered');
    expect(pushed.note, greaterThan(0), reason: 'the push builds the note');
    expect(
      (holder: pushed.holder, child: pushed.child),
      (holder: 0, child: 0),
      reason: 'the push builds neither the holder nor the child',
    );
    final popped = await builds.during(note.pop);
    expect(find.byType(_Child), findsOneWidget);
    expect(popped.note, greaterThan(0), reason: 'the pop builds the note');
    expect(
      (holder: popped.holder, child: popped.child),
      (holder: 0, child: 0),
      reason: 'the pop builds neither the holder nor the child',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets("onRoute hears the child's route and its key when the route "
      'changes', (tester) async {
    final heard = <_Heard>[];
    final note = _Note(tester);
    await note.show(
      onRoute: (route, key) =>
          heard.add((route: route, key: key, current: route!.isCurrent)),
    );
    final child = tester.element(find.byType(_Child));
    final route = ModalRoute.of(child)!;
    expect(route.settings, isA<_Page>(), reason: "the child's route");
    expect(
      FocusMemory.routeKeyOf(child),
      _pageKey,
      reason: "the focus memory names the route by its page's key",
    );
    expect(heard, <_Heard>[
      (route: route, key: _pageKey, current: true),
    ], reason: 'as the note is first built');
    var before = heard.length;
    await note.push();
    expect(heard.skip(before), isNotEmpty, reason: 'the push');
    expect(
      heard.skip(before),
      everyElement((route: route, key: _pageKey, current: false)),
      reason: 'the push: the route, its key, and a page over it',
    );
    before = heard.length;
    await note.pop();
    expect(heard.skip(before), isNotEmpty, reason: 'the pop');
    expect(
      heard.skip(before),
      everyElement((route: route, key: _pageKey, current: true)),
      reason: 'the pop: the route, its key, and current again',
    );
    expect(tester.takeException(), isNull);
  });
}

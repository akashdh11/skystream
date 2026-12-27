// A page whose offset a layout corrects (`PagePlace`): what a person looks at
// stays where it is on screen, so the page's scroll listeners hear a new place
// and no move. Home, Explore and the extension pages have their own tests of
// what they keep in place; here it is what the listeners hear.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show PageGlide;
import 'package:skystream/app/shell/chrome_scroll_state.dart';
import 'package:skystream/common/widgets/page_place.dart';

/// A page of one long band under a header.
class _Page extends StatefulWidget {
  const _Page({super.key});

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with PagePlace {
  @override
  final pageHeader = GlobalKey();

  @override
  ModalRoute<Object?>? get pageRoute => null;

  @override
  Object? get pageRouteKey => null;

  double _above = 400;

  ScrollPosition get place => pageScrollable()!.position;

  double _by = 0;

  /// What lies above goes or grows by [by], and the page's offset with it, in the
  /// next frame as it is built.
  void change(double by) => setState(() => _by = by);

  @override
  Widget build(BuildContext context) {
    if (_by != 0) {
      movePage(pageScrollable()!, _by);
      _above += _by;
      _by = 0;
    }
    return CustomScrollView(
      key: const PageStorageKey<String>('page'),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(key: pageHeader, height: _above),
        ),
        SliverList.builder(
          itemCount: 30,
          itemBuilder: (_, index) =>
              SizedBox(height: 100, child: Text('row $index')),
        ),
      ],
    );
  }
}

void main() {
  late ChromeScrollState chrome;
  late List<ScrollNotification> heard;

  Future<_PageState> pump(WidgetTester tester) async {
    chrome = ChromeScrollState();
    addTearDown(chrome.dispose);
    heard = [];
    final page = GlobalKey<_PageState>();
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            heard.add(notification);
            return chrome.handle(notification);
          },
          child: _Page(key: page),
        ),
      ),
    );
    return page.currentState!;
  }

  double top(WidgetTester tester, String row) =>
      tester.getTopLeft(find.text(row)).dy;

  testWidgets('a row that goes above leaves a small pill small, and one that '
      'comes leaves a big one big', (tester) async {
    final page = await pump(tester);
    page.place.jumpTo(600);
    await tester.pump();
    expect(chrome.shrunk, isTrue);
    final was = top(tester, 'row 4');
    heard.clear();
    page.change(-200);
    await tester.pumpAndSettle();
    expect((page.place.pixels, top(tester, 'row 4')), (400, was));
    expect(chrome.shrunk, isTrue, reason: 'nobody scrolled up');
    expect(heard.map((heard) => heard.metrics.pixels).toSet(), {400});
    expect(heard.whereType<ScrollUpdateNotification>().single.scrollDelta, 0);
    expect(heard.last, isA<ScrollEndNotification>());

    page.place.jumpTo(300);
    await tester.pump();
    expect(chrome.shrunk, isFalse);
    page.change(200);
    await tester.pumpAndSettle();
    expect(page.place.pixels, 500);
    expect(chrome.shrunk, isFalse, reason: 'nor down');
    // What a person scrolls themselves counts as before.
    page.place.jumpTo(524);
    await tester.pump();
    expect(chrome.shrunk, isTrue);
  });

  testWidgets('a correction that takes the page to its top brings the pill '
      'back', (tester) async {
    final page = await pump(tester);
    page.place.jumpTo(200);
    await tester.pump();
    expect((chrome.shrunk, chrome.leftTop.value), (true, true));
    page.change(-200);
    await tester.pumpAndSettle();
    expect(page.place.pixels, 0);
    expect((chrome.shrunk, chrome.leftTop.value), (false, false));
  });

  testWidgets('in the middle of a scroll the listeners hear the place as a '
      'step of it', (tester) async {
    final page = await pump(tester);
    page.place.jumpTo(500);
    await tester.pump();
    final finger = await tester.startGesture(const Offset(400, 300));
    await finger.moveBy(const Offset(0, -60));
    await tester.pump();
    final at = page.place.pixels;
    heard.clear();
    page.change(-200);
    await tester.pump();
    await tester.pump();
    expect(page.place.pixels, at - 200);
    expect(heard.single, isA<ScrollUpdateNotification>());
    expect((heard.single as ScrollUpdateNotification).scrollDelta, 0);
    expect(chrome.shrunk, isTrue);
    await finger.up();
    await tester.pumpAndSettle();
    expect(heard.whereType<ScrollEndNotification>(), hasLength(1));
  });

  for (final (name, from, to) in [
    ('up', 1500.0, 0.0),
    ('down', 600.0, 1800.0),
  ]) {
    testWidgets('a glide $name goes on from where a row that went or came put '
        'the page', (tester) async {
      for (final by in [-200.0, 200.0]) {
        final page = await pump(tester);
        page.place.jumpTo(from);
        await tester.pump();
        PageGlide.start(
          page.place,
          to,
          duration: const Duration(milliseconds: 400),
          curve: Curves.linear,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));

        // Where the page stands beside its rows, frame by frame.
        double shown() => page.place.pixels - page._above;
        final way = [shown()];
        page.change(by);
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          way.add(shown());
        }
        await tester.pumpAndSettle();
        final steps = [
          for (var at = 1; at < way.length; at++) way[at] - way[at - 1],
        ];
        expect(
          steps,
          everyElement(from > to ? lessThan(.01) : greaterThan(-.01)),
          reason: 'no step back, by $by',
        );
        expect(
          steps.map((step) => step.abs()),
          everyElement(lessThan(80)),
          reason: 'and none much faster than before, by $by',
        );
        expect(page.place.pixels, from > to ? 0 : to + by);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a glide that a finger ended stays ended', (tester) async {
    final page = await pump(tester);
    page.place.jumpTo(1500);
    await tester.pump();
    PageGlide.start(
      page.place,
      0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.linear,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final finger = await tester.startGesture(const Offset(400, 300));
    await tester.pump();
    final at = page.place.pixels;
    page.change(-200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(page.place.pixels, at - 200);
    await finger.up();
    await tester.pumpAndSettle();
  });
}

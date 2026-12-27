// The page a CloudStream plugin's screen shows where its node is (plan 2F-11;
// Rulings 2F-13, 2F-74 and 2F-75): on Android the plugin's own WebView, lent
// through the platform view `cs3_engine/page`, its focus handed in and out
// (`focus`, `blur`, `pageFocusExit`); on the desktops and iOS the page the
// app opened for the node (`CloudStreamPages`), drawn with
// `ChallengeBrowserView`. A full-screen window's lone page fills it, takes
// the D-pad, and gets its plugin's toasts and, on a desktop, its own × (Back).
// And SkyStream's dialog for a page's own alert, confirm or prompt, in the
// kit's dialog (`showNfDialog`).
//
// v2's extension_page_view_test.dart and extension_page_dialog_test.dart (at
// f5523ae0) are the behaviour kept. The pages are the app's
// `cloudStreamPagesProvider`, overridden with pages over a fake browser
// (support/cloudstream_page_fakes.dart). Right to left is the locale Arabic.
import 'dart:async';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        InitialFocus,
        NfButton,
        NfContext,
        NfDialogSurface,
        NfSheetSurface,
        NfSpinner,
        NfTextField,
        showNfSheet;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CloudStreamPageDialogAnswer,
        CloudStreamPages,
        CloudStreamUiNode,
        CloudStreamUiSession,
        CloudStreamUiWindow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamPagesProvider;
import 'package:skystream/features/extensions/extensions.dart';

import '../../support/app_golden.dart';
import 'support/cloudstream_page_fakes.dart';
import 'support/cloudstream_ui_fakes.dart';

/// A page node, as the engine sends it.
const _page = {'id': 7, 'kind': 'page'};

/// The page the app opened for [_page]: its view's key, by its rid.
const _shown = ValueKey<String>('cs.page.3');

/// What the screen is shown over.
const _below = ValueKey<String>('below');

const _cantShow = "This part can't be shown in SkyStream yet.";

final _node = CloudStreamUiNode.fromJson(_page);

/// A session showing [windows], as the engine's JSON gives them: one window
/// holding [_page] alone unless given.
CloudStreamUiSession _session(
  FakeUiApi api, [
  List<Map<String, Object?>>? windows,
]) {
  final session = CloudStreamUiSession.test(
    api,
    windows: [
      for (final json
          in windows ??
              [
                windowJson('w1', column(1, [_page])),
              ])
        CloudStreamUiWindow.fromJson(json),
    ],
  );
  addTearDown(session.dispose);
  return session;
}

/// [page] between two buttons in a window's focus group, as a window draws a
/// page among its controls; a TV starts on the first button.
Widget _between(Widget page) => InitialFocus(
  stopId: 'cs.node.2',
  child: SingleChildScrollView(
    child: FocusGroup(
      id: 'cs.window.w1',
      kind: FocusGroupKind.list,
      entry: FocusEntry.first,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NfButton(label: 'Before', stopId: 'cs.node.2', onPressed: () {}),
          page,
          NfButton(label: 'After', stopId: 'cs.node.8', onPressed: () {}),
        ],
      ),
    ),
  ),
);

/// Focuses the stop [id], as the app moving the focus does.
void _focusStop(WidgetTester tester, String id) => tester
    .widgetList<FocusStop>(find.byType(FocusStop))
    .firstWhere((stop) => stop.id == id)
    .focusNode
    .requestFocus();

/// Runs half a second of frames: an overlay's entrance or exit. Never
/// settled: a spinner turns for ever.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The button of the page dialog whose stop is [stop].
Finder _button(String stop) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == stop,
  description: 'button $stop',
);

void main() {
  setUpAll(loadAppTestFonts);

  late FakeUiApi api;
  late FakePage browser;
  late FakePageReports reports;
  late CloudStreamPages pages;

  setUp(() {
    api = FakeUiApi();
    browser = FakePage();
    reports = FakePageReports();
    pages = CloudStreamPages(create: () async => browser, desktop: true);
  });
  tearDown(() => pages.dispose());

  /// Shows [child] on a page laid out like [preset], in [locale], over
  /// [over] (the test's pages unless given).
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    bool reduceMotion = false,
    CloudStreamPages? over,
  }) => pumpAppScreen(
    tester,
    child,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [cloudStreamPagesProvider.overrideWithValue(over ?? pages)],
  );

  /// The engine asks [over] (the test's pages unless given) for page 3 at
  /// node 7 of screen 1.
  Future<void> open(
    WidgetTester tester, {
    bool fullScreen = false,
    CloudStreamPages? over,
  }) => tester.runAsync(
    () => (over ?? pages).open(pageOp(fullScreen: fullScreen), reports.call),
  );

  /// Opens [session]'s screen through `showCloudStreamScreen` on a page laid
  /// out like [preset], and lets its entrance run.
  Future<void> openScreen(
    WidgetTester tester,
    CloudStreamUiSession session, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
  }) async {
    await show(tester, const SizedBox.expand(key: _below), preset: preset);
    unawaited(
      showCloudStreamScreen(tester.element(find.byKey(_below)), session),
    );
    await _run(tester);
  }

  group('the JVM pages (the desktops and iOS)', () {
    testWidgets('the page the app opened for its node shows there, drawn '
        'with ChallengeBrowserView; until then a spinner says it is loading', (
      tester,
    ) async {
      answerChallengeHost();
      final challenge = (await tester.runAsync(ChallengeBrowser.create))!;
      browser = FakePage(challenge: challenge);
      final session = _session(api);
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(session: session, node: _node),
        ),
      );
      final semantics = tester.ensureSemantics();
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      semantics.dispose();
      await open(tester);
      await tester.pump();
      await tester.pump();
      expect(find.byType(ChallengeBrowserView), findsOneWidget);
      expect(find.byKey(_shown), findsOneWidget);
      expect(find.byType(NfSpinner), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets("the page takes half the screen's height, between 300 and "
        '440, and leaves room for its window in a short scroll area', (
      tester,
    ) async {
      expect(CloudStreamPageView.heightFor(const Size(400, 800)), 400);
      expect(CloudStreamPageView.heightFor(const Size(400, 400)), 300);
      expect(CloudStreamPageView.heightFor(const Size(1920, 1080)), 440);
      expect(
        CloudStreamPageView.heightFor(const Size(400, 800), room: 400),
        220,
        reason: "its window's words and buttons keep 180",
      );
      expect(
        CloudStreamPageView.heightFor(const Size(400, 800), room: 300),
        150,
        reason: 'never more than half of a short room',
      );
      final session = _session(api);
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(session: session, node: _node),
        ),
      );
      expect(
        tester.getSize(find.byType(CloudStreamPageView)).height,
        844 / 2 + 16,
        reason: 'its height, and 8 above and below',
      );
      await show(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 400,
            child: SingleChildScrollView(
              child: CloudStreamPageView(session: session, node: _node),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.getSize(find.byType(CloudStreamPageView)).height, 220 + 16);
    });

    testWidgets('in a sheet, the page follows the room the keyboard leaves '
        '(review Minor 1): it is measured again as the keyboard opens, and as '
        'it goes', (tester) async {
      final session = _session(api);
      await show(tester, const SizedBox.expand(key: _below));
      unawaited(
        showNfSheet<void>(
          tester.element(find.byKey(_below)),
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Sign in'),
              CloudStreamPageView(session: session, node: _node),
            ],
          ),
        ),
      );
      await _run(tester);
      // The page's own height, its 8 above and below aside, and the most the
      // sheet's scroll area may now be tall.
      double page() =>
          tester.getSize(find.byType(CloudStreamPageView)).height - 16;
      double room() => (tester.renderObject(
        find
            .descendant(
              of: find.byType(NfSheetSurface),
              matching: find.byType(Scrollable),
            )
            .first,
      ) as RenderBox).constraints.maxHeight;
      const screen = Size(390, 844);
      expect(page(), CloudStreamPageView.heightFor(screen, room: room()));
      final open = page();
      // A phone's keyboard, 340 dp at the phone's 3x.
      tester.view.viewInsets = const FakeViewPadding(bottom: 340 * 3);
      addTearDown(tester.view.resetViewInsets);
      await _run(tester);
      expect(page(), lessThan(open), reason: 'the keyboard took room');
      expect(page(), CloudStreamPageView.heightFor(screen, room: room()));
      tester.view.resetViewInsets();
      await _run(tester);
      expect(page(), open, reason: 'and gave it back');
    });

    testWidgets("a page's failure forgotten, as another engine starts, brings "
        'back the spinner (review Minor 2)', (tester) async {
      final failing = CloudStreamPages(
        create: () async => throw StateError('no WebView2'),
      );
      addTearDown(failing.dispose);
      final session = _session(api);
      await open(tester, over: failing);
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(session: session, node: _node),
        ),
        over: failing,
      );
      expect(find.text(_cantShow), findsOneWidget);
      failing.forgetFailures();
      await tester.pump();
      expect(find.text(_cantShow), findsNothing);
      expect(find.byType(NfSpinner), findsOneWidget);
    });

    testWidgets('a Tab back out of the page lands on its stop, which goes on '
        "past it the way the page's FocusExit said; ChallengeBrowserView "
        'moves the focus itself (review Minor 4)', (tester) async {
      answerChallengeHost();
      final challenge = (await tester.runAsync(ChallengeBrowser.create))!;
      browser = FakePage(challenge: challenge);
      final session = _session(api);
      await open(tester);
      await show(
        tester,
        _between(CloudStreamPageView(session: session, node: _node)),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      await tester.pump();
      expectFocus('cs.node.2');
      await press(tester, 'D');
      expectFocus('cs.node.7');
      final inner = FocusManager.instance.primaryFocus!;
      expect(
        FocusStop.idOf(inner),
        isNull,
        reason: "the page's own node, inside its stop",
      );
      // The page says the focus left it backwards, and ChallengeBrowserView,
      // hearing the same event, moves it on from the page's own node, as its
      // _leave does: to the node before that in Tab order, the page's stop.
      browser.controller.add(const FocusExit(FocusDirection.backward));
      inner.previousFocus();
      await tester.pump();
      await tester.pump();
      expectFocus('cs.node.2');
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets("a page under a window on top isn't shown: Windows' and "
        "Linux's would cover that window", (tester) async {
      final session = _session(api, [
        windowJson('w1', column(1, [_page])),
        windowJson('w2', column(100, [textNode(101, 'Are you sure?')])),
      ]);
      await open(tester);
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(session: session, node: _node),
        ),
      );
      expect(find.byKey(_shown), findsNothing);
      expect(find.byType(NfSpinner), findsNothing);
    });

    testWidgets("on Windows and Linux a page shows only while it's wholly in "
        "view: its native window isn't clipped", (tester) async {
      final session = _session(api);
      await open(tester);
      await show(
        tester,
        SingleChildScrollView(
          // Stretched, as a window's rows are: the stand-in page here is a box
          // with no size of its own.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 600),
              CloudStreamPageView(
                session: session,
                node: _node,
                nativeWindow: true,
              ),
              const SizedBox(height: 600),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(_shown), findsNothing, reason: 'partly below the fold');
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -500),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_shown), findsOneWidget, reason: 'wholly in view');
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(_shown),
        findsNothing,
        reason: 'scrolled partly over the top',
      );
    });

    testWidgets("on Windows and Linux every page steps aside while SkyStream "
        "shows a page's dialog, which it would cover", (tester) async {
      final person = Completer<CloudStreamPageDialogAnswer>();
      pages.dialogs = (dialog, gone) => person.future;
      reports.answers['dialog'] = {'show': true};
      final session = _session(api);
      await open(tester);
      await show(
        tester,
        CloudStreamPageView(
          session: session,
          node: _node,
          nativeWindow: true,
          fill: true,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_shown), findsOneWidget);
      await tester.runAsync(() async {
        browser.controller.add(
          const PageDialog(id: 1, kind: DialogKind.alert, message: 'Hi'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      expect(find.byKey(_shown), findsNothing, reason: 'stepped aside');
      await tester.runAsync(() async {
        person.complete((accept: true, text: null));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_shown), findsOneWidget, reason: 'back once it closed');
      expect(browser.answered.single, (id: 1, accept: true, text: null));
    });

    testWidgets("a page that couldn't open says it can't show, and a screen "
        'reader hears so', (tester) async {
      final failing = CloudStreamPages(
        create: () async => throw StateError('no WebView2'),
      );
      addTearDown(failing.dispose);
      final session = _session(api);
      await open(tester, over: failing);
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(session: session, node: _node),
        ),
        over: failing,
      );
      final semantics = tester.ensureSemantics();
      expect(find.text(_cantShow), findsOneWidget);
      expect(find.bySemanticsLabel(_cantShow), findsOneWidget);
      semantics.dispose();
      expect(reports.types, ['closed']);
    });

    testWidgets('the page view is kept across trees while its node stays: '
        "a line put above it doesn't make it anew", (tester) async {
      final session = _session(api);
      await open(tester);
      final children = ValueNotifier<List<Map<String, Object?>>>([_page]);
      addTearDown(children.dispose);
      await show(
        tester,
        SingleChildScrollView(
          child: ValueListenableBuilder<List<Map<String, Object?>>>(
            valueListenable: children,
            builder: (_, children, _) => CloudStreamWindowView(
              window: window('w1', column(1, children)),
              session: session,
            ),
          ),
        ),
      );
      final before = tester.element(find.byKey(_shown));
      // StreamReed's sign-in puts a line above the page as it goes.
      final next = [
        column(8, [textNode(9, 'Signing in…')]),
        _page,
      ];
      session.receive(uiEvent(1, [windowJson('w1', column(1, next))]));
      children.value = next;
      await tester.pump();
      expect(find.text('Signing in…'), findsOneWidget);
      expect(identical(tester.element(find.byKey(_shown)), before), isTrue);
    });

    testWidgets('on TV the D-pad stops at the page as one control, '
        'cs.node.<node>, and moves on past it', (tester) async {
      final session = _session(api);
      await open(tester);
      await show(
        tester,
        _between(CloudStreamPageView(session: session, node: _node)),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('cs.node.2');
      await press(tester, 'D');
      expectFocus('cs.node.7');
      await press(tester, 'D');
      expectFocus('cs.node.8');
      await press(tester, 'U');
      expectFocus('cs.node.7');
      await press(tester, 'U');
      expectFocus('cs.node.2');
    });

    testWidgets('on TV a page that was taken away and comes back has its own '
        'place for the D-pad, not the last (seen on a TV, 25 December 2026)', (
      tester,
    ) async {
      Map<String, Object?> button(int id, String text) => {
        'id': id,
        'kind': 'button',
        'text': text,
        'tappable': true,
      };
      Map<String, Object?> root({required bool page}) =>
          column(1, [button(2, 'Before'), if (page) _page, button(8, 'After')]);
      final session = _session(api, [windowJson('w1', root(page: true))]);
      await open(tester);
      final shown = ValueNotifier(root(page: true));
      addTearDown(shown.dispose);
      await show(
        tester,
        InitialFocus(
          stopId: 'cs.node.2',
          child: SingleChildScrollView(
            child: ValueListenableBuilder<Map<String, Object?>>(
              valueListenable: shown,
              builder: (_, root, _) => CloudStreamWindowView(
                window: window('w1', root),
                session: session,
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('cs.node.2');
      for (final page in [false, true]) {
        session.receive(uiEvent(1, [windowJson('w1', root(page: page))]));
        shown.value = root(page: page);
        await tester.pump();
      }
      expectFocus('cs.node.2');
      await press(tester, 'D');
      expectFocus('cs.node.7');
      await press(tester, 'D');
      expectFocus('cs.node.8');
      await press(tester, 'U');
      expectFocus('cs.node.7');
    });
  });

  testWidgets('on TV a page that has the focus is left where it stands as its '
      'window gets longer', (tester) async {
    Map<String, Object?> line(int id) => {
      'id': id,
      'kind': 'button',
      'text': 'Line $id',
      'tappable': true,
    };
    Map<String, Object?> whole(int lines) => windowJson(
      'w1',
      column(1, [line(2), _page, for (var i = 0; i < lines; i++) line(20 + i)]),
    );
    final session = _session(api, [whole(10)]);
    await openScreen(tester, session, preset: FormFactorPreset.tv);
    await open(tester);
    await _run(tester);
    await press(tester, 'D');
    expectFocus('cs.node.7');
    final position = tester
        .state<ScrollableState>(
          find.ancestor(
            of: find.byType(CloudStreamPageView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    position.jumpTo(position.pixels + 60);
    await _run(tester);
    final offset = position.pixels;
    session.receive(uiEvent(1, [whole(16)]));
    await _run(tester);
    expectFocus('cs.node.7');
    expect(position.pixels, offset);
  });

  group("Android's lent page", () {
    testWidgets("is the platform view cs3_engine/page, by hybrid composition, "
        'made with its screen, its node and keepFocus: a full-screen page '
        "keeps the D-pad and the keyboard, a sheet's lets them go on", (
      tester,
    ) async {
      final made = recordPlatformViews(tester);
      final session = _session(api);
      await show(
        tester,
        CloudStreamPageView(
          session: session,
          node: _node,
          android: true,
          fill: true,
          autofocus: true,
        ),
      );
      await tester.pump();
      await show(
        tester,
        SingleChildScrollView(
          child: CloudStreamPageView(
            session: session,
            node: _node,
            android: true,
          ),
        ),
      );
      await tester.pump();
      expect(
        [for (final view in made) view['viewType']],
        ['cs3_engine/page', 'cs3_engine/page'],
      );
      expect([for (final view in made) view['hybrid']], [true, true]);
      final page = tester.element(find.byType(CloudStreamPageView));
      final ground = page.nf.colors.base.toARGB32();
      expect(
        [for (final view in made) view['params']],
        [
          {'session': 1, 'node': 7, 'keepFocus': true, 'ground': ground},
          {'session': 1, 'node': 7, 'keepFocus': false, 'ground': ground},
        ],
      );
      expect(find.byType(ChallengeBrowserView), findsNothing);
      expect(find.byType(NfSpinner), findsNothing);
    });

    testWidgets('it is laid out in the direction of the app: right to left '
        'in Arabic', (tester) async {
      final made = recordPlatformViews(tester);
      final session = _session(api);
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        await show(
          tester,
          SingleChildScrollView(
            child: CloudStreamPageView(
              session: session,
              node: _node,
              android: true,
            ),
          ),
          locale: locale,
        );
        await tester.pump();
      }
      // Android's View.LAYOUT_DIRECTION_LTR and _RTL.
      expect([for (final view in made) view['direction']], [0, 1]);
    });

    testWidgets('on TV the D-pad reaches it as one stop and hands it the '
        'D-pad, from the side it came (focus); its pageFocusExit moves the '
        'focus out the way it says, back past it too; the app moving the '
        'focus away takes the D-pad back (blur)', (tester) async {
      recordPlatformViews(tester);
      final session = _session(api);
      await show(
        tester,
        _between(
          CloudStreamPageView(session: session, node: _node, android: true),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expectFocus('cs.node.2');
      Future<void> exit(String direction) async {
        session.receive({
          'event': 'pageFocusExit',
          'session': 1,
          'node': 7,
          'direction': direction,
        });
        await tester.pump();
        await tester.pump();
      }

      await press(tester, 'D');
      expectFocus('cs.node.7');
      await exit('down');
      expectFocus('cs.node.8');
      await press(tester, 'U');
      expectFocus('cs.node.7');
      await exit('up');
      expectFocus('cs.node.2');
      await press(tester, 'D');
      await exit('forward');
      expectFocus('cs.node.8');
      await press(tester, 'U');
      await exit('backward');
      expectFocus('cs.node.2');
      await press(tester, 'D');
      _focusStop(tester, 'cs.node.8');
      await tester.pump();
      expectFocus('cs.node.8');
      expect(api.sent, [
        '7 focus true',
        '7 focus false',
        '7 focus true',
        '7 focus false',
        '7 focus true',
        '7 blur null',
      ]);
      expect(session.actionsSent, 0);
    });
  });

  group("Android's lent page, on a TV", () {
    testWidgets('keeps its keys after an arrow that led nowhere: the next one '
        'is the page\'s, not the way out of it', (tester) async {
      recordPlatformViews(tester);
      final session = _session(api);
      await show(
        tester,
        _between(
          CloudStreamPageView(session: session, node: _node, android: true),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      Future<void> exit(String direction) async {
        session.receive({
          'event': 'pageFocusExit',
          'session': 1,
          'node': 7,
          'direction': direction,
        });
        await tester.pump();
        await tester.pump();
      }

      await press(tester, 'D');
      expectFocus('cs.node.7');
      for (final nowhere in ['right', 'left']) {
        await exit(nowhere);
        expectFocus('cs.node.7');
        // The page has the key: it goes to its next field, or says it left.
        await press(tester, 'D');
        expectFocus('cs.node.7');
      }
      await exit('down');
      expectFocus('cs.node.8');
      expect(api.sent, ['7 focus true'], reason: 'it knows that it left');
    });

    testWidgets('has the remote where it was again, once a window over its own '
        'has closed, whatever was pressed there; an arrow still takes it to '
        'the first control or the last', (tester) async {
      recordPlatformViews(tester);
      final own = windowJson('w1', column(1, [_page]));
      final session = _session(api, [own]);
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await show(
        tester,
        _between(
          ListenableBuilder(
            listenable: Listenable.merge([session, shown]),
            builder: (_, _) => shown.value
                ? CloudStreamPageView(
                    session: session,
                    node: _node,
                    android: true,
                  )
                : const SizedBox(),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      await press(tester, 'D');
      expectFocus('cs.node.7');
      expect(api.sent, ['7 focus true']);
      // The view under another window stays in a sheet, and goes on a TV.
      for (final stays in [true, false]) {
        api.sent.clear();
        session.receive(
          uiEvent(1, [own, windowJson('w2', textNode(20, 'Go on?'))]),
        );
        shown.value = stays;
        await tester.pump();
        _focusStop(tester, 'cs.node.8');
        await tester.pump();
        await press(tester, 'U');
        expectFocus('cs.node.2');
        session.receive(uiEvent(1, [own]));
        shown.value = true;
        await tester.pump();
        api.sent.clear();
        _focusStop(tester, 'cs.node.7');
        await tester.pump();
        await tester.pump();
        expectFocus('cs.node.7');
        expect(api.sent, ['7 focus null'], reason: 'stays: $stays');
        // Made anew, it is the last stop of this group, which has no order.
        if (!stays) break;
        _focusStop(tester, 'cs.node.8');
        await tester.pump();
        api.sent.clear();
        await press(tester, 'U');
        expect(api.sent, ['7 focus false']);
      }
    });

    testWidgets('is entered from its side by an arrow that is held, too', (
      tester,
    ) async {
      recordPlatformViews(tester);
      final session = _session(api);
      await show(
        tester,
        _between(
          Column(
            children: [
              NfButton(label: 'Next', stopId: 'cs.node.3', onPressed: () {}),
              CloudStreamPageView(session: session, node: _node, android: true),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expectFocus('cs.node.3');
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      expectFocus('cs.node.7');
      expect(api.sent, ['7 focus true']);
    });
  });

  group('a full-screen window', () {
    testWidgets('its lone page fills the room under Close, takes the D-pad '
        "on TV, and gets its plugin's toasts though it opened before its "
        'window asked for the whole screen', (tester) async {
      final session = _session(api, [
        windowJson('w1', column(1, [_page]), fullScreen: true),
      ]);
      await openScreen(tester, session, preset: FormFactorPreset.tv);
      await open(tester);
      await tester.pump();
      await tester.pump();
      final size = tester.getSize(find.byType(CloudStreamPageView));
      expect(size.width, 960);
      expect(size.height, greaterThan(440), reason: 'not a sheet\'s page');
      expect(
        tester.getRect(find.byType(CloudStreamPageView)).top,
        greaterThanOrEqualTo(tester.getRect(iconButtonNamed('Close')).bottom),
        reason: 'Close covers none of it',
      );
      expectFocus('cs.node.7');
      expect(
        browser.scripts.where((script) => script.contains('__cs3Toast')),
        hasLength(1),
        reason: "for the page's next documents",
      );
      expect(
        browser.evaluated.where((script) => script.contains('__cs3Toast')),
        hasLength(1),
        reason: 'and the one it shows now',
      );
    });

    testWidgets("a desktop page's own × is Back for its screen: the top "
        "window's close goes to the plugin", (tester) async {
      final session = _session(api, [
        windowJson('w1', column(1, [_page]), fullScreen: true),
      ]);
      await openScreen(tester, session);
      await open(tester, fullScreen: true);
      await tester.pump();
      await tester.runAsync(() async {
        browser.controller.add(const ScriptMessage('{"cs3-back":1}'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      await tester.pump();
      expect(api.sent, ['1 close null']);
    });

    testWidgets("a dialog over the page's window hides the page, which is "
        'not made anew and keeps its page; it is back once the dialog goes', (
      tester,
    ) async {
      final base = windowJson('w1', column(1, [_page]), fullScreen: true);
      final session = _session(api, [base]);
      await openScreen(tester, session);
      await open(tester);
      await tester.pump();
      expect(find.byKey(_shown), findsOneWidget);
      final view = tester.element(find.byType(CloudStreamPageView));
      session.receive(
        uiEvent(1, [base, windowJson('w2', textNode(20, 'Leave the game?'))]),
      );
      await _run(tester);
      expect(find.text('Leave the game?'), findsOneWidget);
      expect(
        find.byKey(_shown),
        findsNothing,
        reason: 'a page that is a window of its own would cover the dialog',
      );
      expect(browser.disposed, isFalse);
      expect(
        identical(tester.element(find.byType(CloudStreamPageView)), view),
        isTrue,
      );
      session.receive(uiEvent(1, [base]));
      await _run(tester);
      expect(find.byKey(_shown), findsOneWidget);
      expect(
        identical(tester.element(find.byType(CloudStreamPageView)), view),
        isTrue,
      );
    });
  });

  group("a page's own dialog (showNfDialog)", () {
    /// Shows [dialog] over a page laid out like [preset], in [locale], and
    /// lets its entrance run; its answer lands in the list returned.
    Future<List<CloudStreamPageDialogAnswer>> ask(
      WidgetTester tester,
      PageDialog dialog, {
      Future<void>? gone,
      VoidCallback? onForceClose,
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
      Locale? locale,
    }) async {
      final answers = <CloudStreamPageDialogAnswer>[];
      await show(
        tester,
        const SizedBox.expand(key: _below),
        preset: preset,
        locale: locale,
      );
      unawaited(
        showCloudStreamPageDialog(
          tester.element(find.byKey(_below)),
          dialog,
          gone: gone,
          onForceClose: onForceClose,
        ).then(answers.add),
      );
      await _run(tester);
      return answers;
    }

    testWidgets("a prompt shows its message and its default text; OK answers "
        "the field's text", (tester) async {
      final answers = await ask(
        tester,
        const PageDialog(
          id: 1,
          kind: DialogKind.prompt,
          message: 'Your name?',
          defaultText: 'Player',
        ),
      );
      expect(find.text('Your name?'), findsOneWidget);
      expect(find.widgetWithText(NfTextField, 'Player'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'Tester');
      await tester.tap(_button('cs.page-dialog.ok'));
      await _run(tester);
      expect(answers, [(accept: true, text: 'Tester')]);
      expect(find.text('Your name?'), findsNothing);
    });

    testWidgets('it says whose page asks, over what the page says, and cuts '
        "both of the page's texts", (tester) async {
      final answers = await ask(
        tester,
        PageDialog(
          id: 1,
          kind: DialogKind.prompt,
          message: 'm' * 100000,
          defaultText: 'd' * 100000,
          url: Uri.parse('https://trakt.test.nimbus.test/login?key=k3y'),
        ),
      );
      expect(find.text('trakt.test.nimbus.test').hitTestable(), findsOneWidget);
      final message = find.textContaining('mmm');
      expect(tester.widget<Text>(message).data, hasLength(2000));
      expect(find.textContaining('k3y'), findsNothing);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, hasLength(2000));
      await tester.binding.handlePopRoute();
      await _run(tester);
      expect(answers, [(accept: false, text: null)]);
      await ask(
        tester,
        PageDialog(
          id: 2,
          kind: DialogKind.alert,
          message: 'Saved',
          url: Uri.parse('about:blank'),
        ),
      );
      expect(
        tester.getRect(find.text('A web page')).bottom,
        lessThan(tester.getRect(find.text('Saved')).top),
      );
    });

    for (final (preset, scale, keyboard) in [
      (FormFactorPreset.phonePortrait, 1.0, 320.0),
      (FormFactorPreset.phonePortrait, 2.0, 320.0),
      (FormFactorPreset.desktop, 1.0, 0.0),
      (FormFactorPreset.tv, 1.0, 0.0),
    ]) {
      testWidgets(
        'the site of a prompt stays in sight, however long the message, '
        'and so does its field: ${preset.name}, text × $scale',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          const own = 'login.of-nimbus.test';
          final long = 'trakt.test.${'a.' * 60}$own';
          for (final (host, shown) in [
            (own, own),
            (long, '…${long.substring(long.length - 60)}'),
          ]) {
            await ask(
              tester,
              PageDialog(
                id: 1,
                kind: DialogKind.prompt,
                message: 'Sign in${'\n' * 80}Your password',
                url: Uri.parse('https://$host/'),
              ),
              preset: preset,
            );
            tester.view.viewInsets = FakeViewPadding(
              bottom: keyboard * tester.view.devicePixelRatio,
            );
            addTearDown(tester.view.resetViewInsets);
            await _run(tester);
            // A TV shows the message from its top, and the field at a press.
            if (preset.isTv) {
              await press(tester, 'D');
              await press(tester, 'U');
              expectFocus('cs.page-dialog.field');
              await _run(tester);
            }
            final site = find.text(shown);
            expect(site.hitTestable(), findsOneWidget, reason: host);
            final height =
                tester.view.physicalSize.height / tester.view.devicePixelRatio;
            expect(
              tester.getRect(find.byType(EditableText)).bottom,
              lessThan(height - keyboard),
            );
            expect(
              tester.getRect(site).bottom,
              lessThan(tester.getRect(find.byType(EditableText)).top),
            );
            await tester.binding.handlePopRoute();
            await _run(tester);
          }
        },
      );
    }

    testWidgets('from right to left the site and its words stand as they are '
        'written', (tester) async {
      await ask(
        tester,
        PageDialog(
          id: 1,
          kind: DialogKind.alert,
          message: 'Saved.\nGo on?',
          url: Uri.parse('https://123.nimbus.test/'),
        ),
        locale: const Locale('ar'),
      );
      expect(find.text('\u2068123.nimbus.test\u2069'), findsOneWidget);
      expect(
        find.text('\u2068Saved.\u2069\n\u2068Go on?\u2069'),
        findsOneWidget,
      );
    });

    testWidgets('a confirm has Cancel and OK, and Cancel answers no; an alert '
        'has OK alone', (tester) async {
      final answers = await ask(
        tester,
        const PageDialog(
          id: 1,
          kind: DialogKind.confirm,
          message: 'Keep playing?',
        ),
      );
      expect(find.widgetWithText(NfButton, 'Cancel'), findsOneWidget);
      await tester.tap(_button('cs.page-dialog.cancel'));
      await _run(tester);
      expect(answers, [(accept: false, text: null)]);
      final alert = await ask(
        tester,
        const PageDialog(id: 2, kind: DialogKind.alert, message: 'Game ready'),
      );
      expect(_button('cs.page-dialog.cancel'), findsNothing);
      await tester.tap(find.widgetWithText(NfButton, 'OK'));
      await _run(tester);
      expect(alert, [(accept: true, text: null)]);
    });

    testWidgets('Back cancels it, and it closes by itself, cancelled, when its '
        'page goes', (tester) async {
      final answers = await ask(
        tester,
        const PageDialog(id: 1, kind: DialogKind.prompt, message: 'Your name?'),
      );
      await tester.binding.handlePopRoute();
      await _run(tester);
      expect(answers, [(accept: false, text: null)]);
      final gone = Completer<void>();
      final closed = await ask(
        tester,
        const PageDialog(id: 2, kind: DialogKind.alert, message: 'Held'),
        gone: gone.future,
      );
      expect(find.text('Held'), findsOneWidget);
      gone.complete();
      await _run(tester);
      expect(find.text('Held'), findsNothing);
      expect(closed, [(accept: false, text: null)]);
    });

    testWidgets('its buttons sit at the end: Cancel then OK, mirrored right '
        'to left', (tester) async {
      const confirm = PageDialog(
        id: 1,
        kind: DialogKind.confirm,
        message: 'Keep playing?',
      );
      await ask(tester, confirm);
      expect(
        tester.getCenter(_button('cs.page-dialog.cancel')).dx,
        lessThan(tester.getCenter(_button('cs.page-dialog.ok')).dx),
      );
      await ask(tester, confirm, locale: const Locale('ar'));
      expect(
        tester.getCenter(_button('cs.page-dialog.cancel')).dx,
        greaterThan(tester.getCenter(_button('cs.page-dialog.ok')).dx),
      );
    });

    for (final reduceMotion in [true, false]) {
      testWidgets('Reduce Motion $reduceMotion: the dialog '
          '${reduceMotion ? 'fades in at its size' : 'grows as it enters'}, '
          'and answers the same', (tester) async {
        // The app reads Reduce Motion from the platform, as a device does.
        debugSemanticsDisableAnimations = false;
        addTearDown(() => debugSemanticsDisableAnimations = null);
        final answers = <CloudStreamPageDialogAnswer>[];
        await show(
          tester,
          const SizedBox.expand(key: _below),
          reduceMotion: reduceMotion,
        );
        unawaited(
          showCloudStreamPageDialog(
            tester.element(find.byKey(_below)),
            const PageDialog(id: 1, kind: DialogKind.alert, message: 'Saved'),
          ).then(answers.add),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        // As drawn: the entrance scales what is laid out.
        final entering = tester.getRect(find.byType(NfDialogSurface)).width;
        await _run(tester);
        final resting = tester.getRect(find.byType(NfDialogSurface)).width;
        expect(entering == resting, reduceMotion);
        await tester.tap(_button('cs.page-dialog.ok'));
        await _run(tester);
        expect(answers, [(accept: true, text: null)]);
      });
    }

    testWidgets('on TV an alert and a confirm start on OK and a prompt on its '
        'field; the D-pad reaches Cancel, and OK on it answers no', (
      tester,
    ) async {
      await ask(
        tester,
        const PageDialog(id: 1, kind: DialogKind.alert, message: 'Saved'),
        preset: FormFactorPreset.tv,
      );
      expectFocus('cs.page-dialog.ok');
      await ask(
        tester,
        const PageDialog(id: 2, kind: DialogKind.prompt, message: 'Name?'),
        preset: FormFactorPreset.tv,
      );
      expectFocus('cs.page-dialog.field');
      final answers = await ask(
        tester,
        const PageDialog(id: 3, kind: DialogKind.confirm, message: 'Quit?'),
        preset: FormFactorPreset.tv,
      );
      expectFocus('cs.page-dialog.ok');
      await press(tester, 'L');
      expectFocus('cs.page-dialog.cancel');
      await press(tester, 'O');
      await _run(tester);
      expect(answers, [(accept: false, text: null)]);
    });

    for (final (preset, locale) in [
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.desktop, null),
      (FormFactorPreset.desktop, const Locale('ar')),
      (FormFactorPreset.tv, null),
    ]) {
      testWidgets('with a way to end its window it has one button more, on '
          '${preset.name}${locale == null ? '' : ' right to left'}: it stands '
          'last, under the others, and answers no first (plan 6D-4b)', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final answers = <CloudStreamPageDialogAnswer>[];
        final heard = <int>[];
        for (final kind in DialogKind.values) {
          final asked = await ask(
            tester,
            PageDialog(id: 1, kind: kind, message: 'Go on?'),
            preset: preset,
            locale: locale,
            onForceClose: () => heard.add(answers.length),
          );
          Rect at(String part) =>
              tester.getRect(_button('cs.page-dialog.$part'));
          final apart = preset.isTv ? 0 : 48;
          expect(
            at('force').top - at('ok').bottom,
            greaterThanOrEqualTo(apart),
            reason: '$kind',
          );
          if (kind == DialogKind.alert) {
            expect(_button('cs.page-dialog.cancel'), findsNothing);
          } else {
            expect(
              at('cancel').center.dx < at('ok').center.dx,
              locale == null,
              reason: '$kind',
            );
            expect(at('cancel').bottom, at('ok').bottom, reason: '$kind');
          }
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await tester.tap(_button('cs.page-dialog.force'));
          await _run(tester);
          expect(asked, [(accept: false, text: null)]);
          answers.addAll(asked);
          expect(find.text('Go on?'), findsNothing);
        }
        expect(heard, [0, 1, 2]);
        semantics.dispose();
      });
    }

    for (final (kind, order) in [
      (DialogKind.alert, ['ok', 'force']),
      (DialogKind.confirm, ['cancel', 'ok', 'force']),
      (DialogKind.prompt, ['field', 'cancel', 'ok', 'force']),
    ]) {
      testWidgets('with a way to end its window, the keys come to that last: '
          'Tab through a ${kind.name} on a desktop, ↓ on a TV (plan 6D-4b)', (
        tester,
      ) async {
        await ask(
          tester,
          PageDialog(id: 1, kind: kind, message: 'Go on?'),
          preset: FormFactorPreset.desktop,
          onForceClose: () {},
        );
        final from = kind == DialogKind.prompt ? 'field' : 'ok';
        final met = <String>[];
        for (var i = 0; i < order.length; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          met.add(focusedStopId()!);
        }
        final start = order.indexOf(from);
        expect(met, [
          for (var i = 1; i <= order.length; i++)
            'cs.page-dialog.${order[(start + i) % order.length]}',
        ]);
        await tester.tap(_button('cs.page-dialog.ok'));
        await _run(tester);

        await ask(
          tester,
          PageDialog(id: 2, kind: kind, message: 'Go on?'),
          preset: FormFactorPreset.tv,
          onForceClose: () {},
        );
        expectFocus('cs.page-dialog.$from');
        if (kind == DialogKind.prompt) {
          await press(tester, 'D');
          expect(
            focusedStopId(),
            anyOf('cs.page-dialog.ok', 'cs.page-dialog.cancel'),
          );
        }
        await press(tester, 'D');
        expectFocus('cs.page-dialog.force');
        await press(tester, 'U');
        expect(
          focusedStopId(),
          anyOf('cs.page-dialog.ok', 'cs.page-dialog.cancel'),
        );
        await press(tester, 'O');
        await _run(tester);
        expect(find.text('Go on?'), findsNothing);
      });
    }

    testWidgets('a screen reader hears whose page asks and its message as the '
        'name of the dialog, and its buttons by their words', (tester) async {
      final semantics = tester.ensureSemantics();
      await ask(
        tester,
        PageDialog(
          id: 1,
          kind: DialogKind.confirm,
          message: 'Quit?',
          url: Uri.parse('https://site.example/a'),
        ),
      );
      expect(
        tester.getSemantics(find.text('Quit?')),
        isSemantics(label: 'site.example\nQuit?', namesRoute: true),
      );
      expect(
        tester.getSemantics(_button('cs.page-dialog.ok')),
        isSemantics(label: 'OK', isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(_button('cs.page-dialog.cancel')),
        isSemantics(label: 'Cancel', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });
  });
}

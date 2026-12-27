import 'dart:async' show Completer, unawaited;
import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse, HttpExceptionWithStatus;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_provider.dart'
    show buildArtworkProvider;
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/artwork_release.dart'
    show artworkReleaseDelay;
import 'package:nightfall/src/kit/hero/hero_slots.dart' show HeroSlots;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';

// Plan 3C, Task 3C-10 (Rulings 3C-4, 3C-5, 3C-6, 3C-10, 3C-11, 3C-24, 3C-29,
// 3C-31 to 3C-33 and 3C-40): the hero rotates. A 5 s one-shot dwell armed only
// once first focus has landed, its pauses, the next slide's precache only while
// rotating and only after the last change settled, every key the hero no
// longer needs evicted, new slides kept by key, and the desktop queue and
// pause.
//
// A decode, a precache's included, completes only in real time, so these
// tests alternate fake-time pumps with real-time rounds inside `runAsync`
// (M13). The kit has no `fake_async` dependency.

const String _provider = 'Nimbus';
const String _type = 'Movie';
const List<String> _titles = [
  'Glass Harbor',
  'Lumen',
  'Night Tide',
  'Ember Coast',
  'Salt Line',
  'Paper Moon',
  'Low Tide',
];

String _b(int i) => 'https://img.example/backdrop-$i.png';
String _l(int i) => 'https://img.example/logo-$i.png';

/// Each slide's headers, one map for each, so that a request records the very
/// map its slide gave and a record that holds it compares equal.
final List<Map<String, String>> _backdropHeaders = [
  for (var i = 0; i < _titles.length; i++)
    {'Referer': 'https://nimbus.example/$i'},
];
final List<Map<String, String>> _logoHeaders = [
  for (var i = 0; i < _titles.length; i++)
    {'Referer': 'https://logos.example/$i'},
];
Map<String, String> _bh(int i) => _backdropHeaders[i];
Map<String, String> _lh(int i) => _logoHeaders[i];

/// Slide [i]: its title, and a backdrop with headers of its own unless [art]
/// is false, and a logo with headers of its own when [logo] is true.
NfHeroSlide _slide(int i, {bool art = true, bool logo = false}) => NfHeroSlide(
  key: 'slide-$i',
  title: _titles[i],
  backdropUrl: art ? _b(i) : null,
  backdropHeaders: art ? _bh(i) : null,
  logoUrl: logo ? _l(i) : null,
  logoHeaders: logo ? _lh(i) : null,
  provider: _provider,
  type: _type,
);

/// The first [count] slides.
List<NfHeroSlide> _slides(int count, {bool art = true, bool logo = false}) => [
  for (var i = 0; i < count; i++) _slide(i, art: art, logo: logo),
];

String _position(int number, int count) => '$number of $count';

void _none() {}

/// Play and More info.
List<NfHeroAction> _actions(int slide) => const [
  NfHeroAction(
    id: 'play',
    label: 'Play',
    onPressed: _none,
    kind: NfHeroActionKind.primary,
    icon: NfIcons.play,
  ),
  NfHeroAction(
    id: 'info',
    label: 'More info',
    onPressed: _none,
    icon: NfIcons.info,
  ),
];

const String _queueLabel = 'Up next in Trending';
const String _pauseLabel = 'Pause slideshow';
const String _playLabel = 'Play slideshow';
const String _previousLabel = 'Previous slide';
const String _nextLabel = 'Next slide';

/// A hero `hero` of [slides].
Widget _hero(
  List<NfHeroSlide> slides, {
  int initialSlide = 0,
  ValueChanged<int>? onOpen,
  ValueChanged<int>? onSlideChanged,
  bool initiallyPaused = false,
  ValueChanged<bool>? onPausedChanged,
  String? queueLabel,
  String? pauseLabel,
  String? playLabel,
  String? previousLabel,
  String? nextLabel,
}) => NfHero(
  id: 'hero',
  slides: slides,
  positionLabel: _position,
  actionsFor: _actions,
  onOpen: onOpen,
  onSlideChanged: onSlideChanged,
  initialSlide: initialSlide,
  onPausedChanged: onPausedChanged,
  initiallyPaused: initiallyPaused,
  queueLabel: queueLabel,
  pauseLabel: pauseLabel,
  playLabel: playLabel,
  previousLabel: previousLabel,
  nextLabel: nextLabel,
);

/// A hero whose slides [list] gives, as a screen's feed replaces them.
Widget _fed(
  ValueNotifier<List<NfHeroSlide>> list, {
  int initialSlide = 0,
  ValueChanged<int>? onOpen,
}) => ValueListenableBuilder<List<NfHeroSlide>>(
  valueListenable: list,
  builder: (context, slides, _) =>
      _hero(slides, initialSlide: initialSlide, onOpen: onOpen),
);

/// [child] at the top start of the page, as a screen's first band.
Widget _top(Widget child) =>
    Align(alignment: AlignmentDirectional.topStart, child: child);

/// [child] under a screen reader: the media query's `accessibleNavigation`
/// on, copied from the one above, so the hero keeps its window's size, pixel
/// ratio and text scale (Ruling 3C-40, N2).
Widget _reader(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
    child: child,
  ),
);

/// [child] under a `TickerMode` that [tickers] turns on and off, and under a
/// screen reader while [reader] says so, the media query copied from the one
/// above, as [_reader] does.
Widget _flips(
  ValueNotifier<bool> tickers,
  ValueNotifier<bool> reader,
  Widget child,
) => ListenableBuilder(
  listenable: Listenable.merge([tickers, reader]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(accessibleNavigation: reader.value),
    child: TickerMode(enabled: tickers.value, child: child!),
  ),
  child: child,
);

/// An `NfArtworkScope` over the navigator, of [cache].
Widget Function(Widget) _scope(BaseCacheManager cache) =>
    (navigator) => NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: cache,
      child: navigator,
    );

const NfHeroTransitionPhase _start = NfHeroTransitionPhase.start;
const NfHeroTransitionPhase _fadeEnd = NfHeroTransitionPhase.fadeEnd;
const NfHeroTransitionPhase _settled = NfHeroTransitionPhase.settled;

/// The length of a frame in these tests.
const Duration _aFrame = Duration(milliseconds: 16);

/// Just short of a dwell, and just past it.
const Duration _justShort = Duration(milliseconds: 4900);
const Duration _justPast = Duration(milliseconds: 200);

const LogicalKeyboardKey _left = LogicalKeyboardKey.arrowLeft;
const LogicalKeyboardKey _right = LogicalKeyboardKey.arrowRight;

final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));
final Finder _content = find.byKey(const ValueKey<String>('nf.hero.content'));
final Finder _titleBox = find.byKey(const ValueKey<String>('nf.hero.title'));
final Finder _dashes = find.byKey(const ValueKey<String>('nf.hero.dashes'));
final Finder _queue = find.byType(NfHeroQueue);
final Finder _toggle = find.byWidgetPredicate(
  (w) => w is NfIconButton && w.stopId == 'hero.pause',
);

Finder _slot(int i) => find.byKey(ValueKey<String>('nf.hero.slot.$i'));

Finder _slotArtwork(int i) =>
    find.descendant(of: _slot(i), matching: find.byType(NfArtwork));

/// The queue's [k]th thumbnail.
Finder _thumb(int k) =>
    find.descendant(of: _queue, matching: find.byType(NfArtwork)).at(k);

/// The queue's [k]th thumbnail's control, the `NfInteractive` that a tap on
/// the thumbnail lands on (Ruling 3C-62, m11).
Finder _thumbControl(int k) =>
    find.descendant(of: _queue, matching: find.byType(NfInteractive)).at(k);

/// The art's control: the `NfInteractive` round the art's box.
Finder _artControl() =>
    find.ancestor(of: _art, matching: find.byType(NfInteractive)).first;

/// The title [Text] the content shows.
Text _titleText(WidgetTester tester) => tester.widget<Text>(
  find.descendant(of: _titleBox, matching: find.byType(Text)),
);

/// The title the content shows.
String _title(WidgetTester tester) => _titleText(tester).data!;

/// The logo's artwork in the title's box: none while the title is drawn.
final Finder _logos = find.descendant(
  of: _titleBox,
  matching: find.byType(NfArtwork),
);

/// Slot [i] as it stands: its opacity now, whether its tickers are on, and the
/// backdrop it holds.
({double opacity, bool live, String? url}) _slotState(
  WidgetTester tester,
  int i,
) => (
  opacity: tester.widget<FadeTransition>(_slot(i)).opacity.value,
  live: TickerMode.valuesOf(tester.element(_slotArtwork(i))).enabled,
  url: tester.widget<NfArtwork>(_slotArtwork(i)).url,
);

/// The queue as it is drawn: its thumbnails' URLs and the position over them.
({List<String?> thumbs, String position}) _queueState(WidgetTester tester) => (
  thumbs: [
    for (final artwork in tester.widgetList<NfArtwork>(
      find.descendant(of: _queue, matching: find.byType(NfArtwork)),
    ))
      artwork.url,
  ],
  position: tester
      .widget<NfHeroQueue>(_queue)
      .positionLabel(
        tester.widget<NfHeroQueue>(_queue).current + 1,
        tester.widget<NfHeroQueue>(_queue).slides.length,
      ),
);

/// Checks that the queue draws [thumbs] and [position].
void _expectQueue(WidgetTester tester, List<String> thumbs, String position) {
  final queue = _queueState(tester);
  expect(queue.thumbs, thumbs);
  expect(queue.position, position);
}

/// The URL of the logo the content shows.
String? _logoUrl(WidgetTester tester) => tester
    .widget<NfArtwork>(
      find.descendant(of: _titleBox, matching: find.byType(NfArtwork)),
    )
    .url;

/// Performs [action] on the art's node, as a screen reader does.
void _perform(WidgetTester tester, SemanticsAction action) {
  final node = tester.getSemantics(_artControl());
  node.owner!.performAction(node.id, action);
}

/// Sends [key] down and up, as a remote does, and draws no frame.
Future<void> _send(WidgetTester tester, LogicalKeyboardKey key) =>
    tester.sendKeyEvent(key, platform: 'android');

/// Focuses the stop [id] on the hero's route, as a request to enter it does,
/// and draws the frame after it.
Future<void> _focusStop(WidgetTester tester, String id) async {
  final at = tester.element(find.byType(NfHero));
  expect(
    FocusEngine.of(at).focusStop(FocusMemory.routeKeyOf(at), id),
    isTrue,
    reason: id,
  );
  await tester.pump();
}

/// Tab, or Shift+Tab when [back], and the frame after it.
Future<void> _tab(WidgetTester tester, {bool back = false}) async {
  if (back) {
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.shiftLeft,
      platform: 'android',
    );
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'android');
  if (back) {
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.shiftLeft,
      platform: 'android',
    );
  }
  await tester.pump();
}

/// Pumps a page of a hero of seven slides, with previous, next and the toggle
/// where [labels] gives them their labels, the queue too unless [queue] is
/// false, as on Explore, and 24 dp under it a row of one button, `'row.below'`,
/// in a list group, as a browse page lays a rail under its hero. A [header]
/// puts a row of one button, `'header.above'`, over it. The backdrops never
/// load.
Future<void> _pumpBand(
  WidgetTester tester, {
  TextDirection direction = TextDirection.ltr,
  FormFactorPreset preset = FormFactorPreset.desktop,
  bool labels = true,
  bool queue = true,
  bool header = false,
  bool reduceMotion = false,
}) => pumpKit(
  tester,
  FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    child: _top(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header)
            const FocusGroup(
              id: 'header',
              kind: FocusGroupKind.row,
              child: NfButton(
                label: 'Above',
                onPressed: _none,
                stopId: 'header.above',
              ),
            ),
          _hero(
            _slides(7),
            queueLabel: labels && queue ? _queueLabel : null,
            pauseLabel: labels ? _pauseLabel : null,
            playLabel: labels ? _playLabel : null,
            previousLabel: labels ? _previousLabel : null,
            nextLabel: labels ? _nextLabel : null,
          ),
          const SizedBox(height: 24),
          const FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            child: NfButton(
              label: 'Below',
              onPressed: _none,
              stopId: 'row.below',
            ),
          ),
        ],
      ),
    ),
  ),
  preset: preset,
  direction: direction,
  reduceMotion: reduceMotion,
  around: _scope(NeverAnsweringCacheManager()),
);

void main() {
  // The image cache outlives a test, and what these tests count is in it.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  group('rotation', () {
    testWidgets(
      'the next slide fades in every 5 s, changes start 5 s apart, and after the last slide comes the first',
      (tester) async {
        final hook = _Hook(tester);
        final changed = <int>[];
        await pumpKit(
          tester,
          _top(_hero(_slides(3, art: false), onSlideChanged: changed.add)),
        );
        final mounted = _now(tester);
        // Nothing is armed before the rotation starts, a frame after mount.
        expect(hook.phases, isEmpty);
        await _pass(tester, const Duration(seconds: 16));
        await _toRest(tester, hook);
        expect(changed, [1, 2, 0]);
        expect(_title(tester), 'Glass Harbor');
        expect(
          [for (final at in hook.timesOf(_start)) at.difference(mounted)],
          const [
            Duration(seconds: 5),
            Duration(seconds: 10),
            Duration(seconds: 15),
          ],
        );
        // Each is a whole change, the incoming backdrop faded in over its
        // 400 ms.
        expect(hook.phases, [
          for (var change = 0; change < 3; change++) ...[
            _start,
            _fadeEnd,
            _settled,
          ],
        ]);
      },
    );

    testWidgets(
      "a hero focused at launch, on the TV preset with InitialFocus on '<id>.art', asks the cache manager for its current backdrop alone, and the image cache tracks one backdrop decode",
      (tester) async {
        // Ruling 3C-31 (I2): first focus lands in a microtask after the first
        // frame, before the rotation's zero-delay timer starts it, so the
        // hero is paused before anything is armed.
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          InitialFocus(stopId: 'hero.art', child: _top(_hero(slides))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await tester.pump();
        expectFocus('hero.art');
        await settle(tester);
        await _pass(tester, const Duration(seconds: 12));
        await settle(tester);
        final keys = _backdropKeys(tester, slides, cache);
        expect(cache.requestedUrls, [_b(0)]);
        expect([for (final key in keys) _tracked(key)], [true, false, false]);
        expect(hook.phases, isEmpty);
      },
    );
  });

  group('the pauses', () {
    testWidgets(
      'focus shown inside the hero pauses it; focus left on a hero button by a tap on a phone does not',
      (tester) async {
        final hook = _Hook(tester);
        // A desktop's keyboard focus on the art.
        await pumpKit(
          tester,
          _top(_hero(_slides(3, art: false))),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'D');
        expectFocus('hero.art');
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: 'focus shown on the art');

        // A phone: the keys show focus, on Play.
        await pumpKit(tester, _top(_hero(_slides(3, art: false))));
        await press(tester, 'D D');
        expectFocus('hero.play');
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: 'focus shown on Play');
        // A tap on Play hides focus and leaves it there: it rotates, from a
        // fresh 5 s.
        await tester.tap(find.widgetWithText(NfButton, 'Play'));
        await tester.pump();
        expect(focusedStopId(), 'hero.play');
        await _pass(tester, _justShort);
        expect(hook.count(_start), 0);
        await _pass(tester, _justPast);
        expect(hook.count(_start), 1);

        // Focus put on a hero button with no key, as an overlay that a tap
        // opened gives it back to the button that opened it: inside, and
        // unshown, so it rotates.
        hook.clear();
        await pumpKit(tester, _top(_hero(_slides(3, art: false))));
        tester
            .widget<InkWell>(
              find.descendant(
                of: find.widgetWithText(NfButton, 'More info'),
                matching: find.byType(InkWell),
              ),
            )
            .focusNode!
            .requestFocus();
        await tester.pump();
        expect(focusedStopId(), 'hero.info');
        await _pass(tester, const Duration(milliseconds: 5100));
        expect(hook.count(_start), 1, reason: 'focus inside, unshown');
      },
    );

    testWidgets(
      'a hero under half in view pauses, judged from the scroll position: 49 % in view paused, 51 % rotating',
      (tester) async {
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _hero(_slides(3, art: false)),
                const SizedBox(height: 2000),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final height = tester.getSize(find.byType(NfHero)).height;
        expect(height, 640);
        // 49 % in view: paused.
        position.jumpTo(height * 0.51);
        await tester.pump();
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: '49 % in view');
        // 51 %: it rotates, from a fresh 5 s.
        position.jumpTo(height * 0.49);
        await tester.pump();
        await _pass(tester, _justShort);
        expect(hook.count(_start), 0);
        await _pass(tester, _justPast);
        expect(hook.count(_start), 1, reason: '51 % in view');
        await _toRest(tester, hook);
        // A layout that leaves less of it in view with no scroll, a shorter
        // window, is read after that frame: 432 dp tall, 118 of them in view.
        tester.view.physicalSize = const Size(1440, 600);
        await tester.pump();
        expect(tester.getSize(find.byType(NfHero)).height, 432);
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 1, reason: '27 % in view');
      },
    );

    testWidgets(
      'a scroll heard inside a build is read once that frame is laid out: a view that keeps the hero in place as content grows above it leaves it rotating',
      (tester) async {
        // Ruling 3C-62, m7 (X1). A reading inside the build would measure
        // the hero where the last layout left it against the new offset, and
        // no layout of the hero comes after it: its box keeps its size.
        final hook = _Hook(tester);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        final grown = ValueNotifier(false);
        addTearDown(grown.dispose);
        await pumpKit(
          tester,
          SingleChildScrollView(
            controller: controller,
            child: ValueListenableBuilder<bool>(
              valueListenable: grown,
              builder: (context, on, hero) {
                // 800 dp come above the hero, and the view scrolls as far in
                // this same build, so the hero stays where it was.
                if (on && controller.offset == 0) controller.jumpTo(800);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: on ? 800 : 0),
                    hero!,
                    const SizedBox(height: 2000),
                  ],
                );
              },
              child: _hero(_slides(3, art: false)),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.pump(Duration.zero);
        grown.value = true;
        await tester.pump();
        expect(controller.offset, 800);
        expect(tester.getRect(find.byType(NfHero)).top, 0);
        // Wholly in view: its first dwell ends in a change.
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.count(_start), 1);
      },
    );

    testWidgets('TickerMode off pauses it', (tester) async {
      final hook = _Hook(tester);
      final on = ValueNotifier(true);
      addTearDown(on.dispose);
      await pumpKit(tester, _top(hideable(on, _hero(_slides(3, art: false)))));
      await _pass(tester, const Duration(seconds: 2));
      on.value = false;
      await tester.pump();
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 0);
      on.value = true;
      await tester.pump();
      await _pass(tester, _justShort);
      expect(hook.count(_start), 0);
      await _pass(tester, _justPast);
      expect(hook.count(_start), 1);
      await _toRest(tester, hook);

      // Moved under a TickerMode that is off, with no rebuild of its own:
      // read again as it moves (`activate`).
      final hidden = ValueNotifier(false);
      addTearDown(hidden.dispose);
      final key = GlobalKey();
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: hidden,
          builder: (context, off, _) => Column(
            children: [
              TickerMode(
                enabled: true,
                child: off
                    ? const SizedBox.shrink()
                    : KeyedSubtree(
                        key: key,
                        child: _hero(_slides(3, art: false)),
                      ),
              ),
              TickerMode(
                enabled: false,
                child: off
                    ? KeyedSubtree(
                        key: key,
                        child: _hero(_slides(3, art: false)),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      hook.clear();
      await _pass(tester, const Duration(seconds: 2));
      hidden.value = true;
      await tester.pump();
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 0, reason: 'moved under tickers off');
    });

    testWidgets(
      'an open kit overlay pauses it, and its close starts a fresh dwell',
      (tester) async {
        // The hero's route lies in a navigator of its own, as a shell's tab
        // does, and the overlay goes on the root navigator: the hero's route
        // stays current, and only the count of open overlays can tell.
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          Navigator(
            onGenerateRoute: (settings) => PageRouteBuilder<void>(
              settings: settings,
              pageBuilder: (_, _, _) => _top(_hero(_slides(3, art: false))),
            ),
          ),
        );
        final context = tester.element(find.byType(NfHero));
        expect(NfOverlayRoute.openCount.value, 0);
        await _pass(tester, const Duration(seconds: 2));
        unawaited(
          showNfDialog<void>(
            context,
            title: 'A dialog',
            builder: (_) => const Text('Inside'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Inside'), findsOneWidget);
        expect(NfOverlayRoute.openCount.value, 1);
        expect(ModalRoute.isCurrentOf(context), isTrue);
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: 'the dialog is open');
        Navigator.of(context, rootNavigator: true).pop();
        await tester.pumpAndSettle();
        expect(NfOverlayRoute.openCount.value, 0);
        await _pass(tester, const Duration(milliseconds: 4700));
        expect(hook.count(_start), 0, reason: 'a fresh 5 s from the close');
        await _pass(tester, const Duration(milliseconds: 500));
        expect(hook.count(_start), 1);
      },
    );

    testWidgets(
      'a kit overlay route disposed without its install leaves the count of open overlays as it was',
      (tester) async {
        // Ruling 3C-62, m7 (X6): a route counts from its install to its
        // disposal, and one never installed counts for nothing.
        expect(NfOverlayRoute.openCount.value, 0);
        NfOverlayRoute<void>(
          kind: OverlayKind.dialog560,
          builder: (_) => const SizedBox(),
        ).dispose();
        expect(NfOverlayRoute.openCount.value, 0);
      },
    );

    testWidgets(
      "a page pushed over the hero's route pauses it at once, before its transition ends",
      (tester) async {
        // M7: TickerMode turns off under an opaque page only once its
        // transition has ended; the route's own `isCurrent` turns at once.
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(_slides(3, art: false))));
        final context = tester.element(find.byType(NfHero));
        // The first dwell ends at 5 s: the push comes 100 ms before.
        await _pass(tester, _justShort);
        final page = MaterialPageRoute<void>(
          builder: (_) => const ColoredBox(color: Color(0xFF000000)),
        );
        unawaited(Navigator.of(context).push(page));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(page.animation!.status, AnimationStatus.forward);
        expect(hook.count(_start), 0, reason: 'paused at the push');
        await tester.pumpAndSettle();
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: 'covered');
        // Popped: its route is current again at the pop, and it rotates from
        // a fresh 5 s, counted from the frame that sees it.
        Navigator.of(context).pop();
        final popped = _now(tester);
        await tester.pumpAndSettle();
        await _pass(
          tester,
          const Duration(milliseconds: 4900) - _now(tester).difference(popped),
        );
        expect(hook.count(_start), 0);
        await _pass(tester, const Duration(milliseconds: 500));
        expect(hook.count(_start), 1);
      },
    );

    testWidgets(
      'hidden, paused, detached and inactive each pause it; a null lifecycle state reads as resumed',
      (tester) async {
        // M6, and Ruling 3C-5: every state but resumed pauses, inactive
        // included. The hero follows the lifecycle as an observer, so a jump
        // from one state to any other is heard.
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(_slides(3, art: false))));
        expect(tester.binding.lifecycleState, isNull);
        await _pass(tester, const Duration(milliseconds: 5100));
        expect(hook.count(_start), 1, reason: 'null reads as resumed');
        await _toRest(tester, hook);
        for (final state in const [
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.detached,
          AppLifecycleState.inactive,
        ]) {
          final starts = hook.count(_start);
          tester.binding.handleAppLifecycleStateChanged(state);
          // Past the dwell's end, and short of the idle minute over the four.
          await _pass(tester, const Duration(seconds: 6));
          expect(hook.count(_start), starts, reason: state.name);
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
          await _pass(tester, _justShort);
          expect(hook.count(_start), starts, reason: '${state.name}: fresh');
          await _pass(tester, _justPast);
          expect(hook.count(_start), starts + 1, reason: state.name);
          await _toRest(tester, hook);
        }
      },
    );

    testWidgets(
      '60 s with no key or pointer event pauses it, and the next event starts a fresh dwell',
      (tester) async {
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(_slides(3, art: false))));
        // A change every 5 s for a minute, and then none.
        await _pass(tester, const Duration(seconds: 61));
        final rotated = hook.count(_start);
        expect(rotated, inInclusiveRange(11, 12));
        await _pass(tester, const Duration(seconds: 20));
        expect(hook.count(_start), rotated, reason: 'idle');
        // A key that steers nothing is someone at the device: a fresh 5 s.
        await tester.sendKeyEvent(
          LogicalKeyboardKey.shiftLeft,
          platform: 'android',
        );
        await _pass(tester, _justShort);
        expect(hook.count(_start), rotated);
        await _pass(tester, _justPast);
        expect(hook.count(_start), rotated + 1);
      },
    );

    testWidgets(
      'under Reduce Motion it does not rotate on its own, and turning Reduce Motion off starts a dwell',
      (tester) async {
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(_slides(3, art: false))),
          reduceMotion: true,
        );
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0);
        setReduceMotion(tester, false);
        await tester.pump();
        await _pass(tester, _justShort);
        expect(hook.count(_start), 0);
        await _pass(tester, _justPast);
        expect(hook.count(_start), 1);
      },
    );

    testWidgets('a screen reader stops it, and pages still work', (
      tester,
    ) async {
      // Review Focus 5.
      final handle = tester.ensureSemantics();
      final hook = _Hook(tester);
      await pumpKit(
        tester,
        _top(_reader(_hero(_slides(3, art: false), onOpen: (_) {}))),
      );
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 0);
      _perform(tester, SemanticsAction.increase);
      await _toRest(tester, hook);
      expect(_title(tester), 'Lumen');
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(label: 'Lumen, 2 of 3'),
      );
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 1, reason: 'the page alone');
      handle.dispose();
    });

    testWidgets('the end of a pause never changes slide at once: a fresh 5 s', (
      tester,
    ) async {
      final hook = _Hook(tester);
      await pumpKit(
        tester,
        _top(_hero(_slides(3, art: false))),
        preset: FormFactorPreset.desktop,
      );
      await _pass(tester, const Duration(seconds: 2));
      // Focus shown on the art, 3 s before the dwell would end, and held
      // past it.
      await press(tester, 'D');
      expectFocus('hero.art');
      await _pass(tester, const Duration(seconds: 10));
      expect(hook.count(_start), 0);
      // A pointer hides focus, which stays on the art: the pause ends, and
      // nothing changes before a fresh 5 s.
      await tester.tapAt(const Offset(4, 896));
      await tester.pump();
      expect(focusedStopId(), 'hero.art');
      await _pass(tester, _justShort);
      expect(hook.count(_start), 0);
      await _pass(tester, _justPast);
      expect(hook.count(_start), 1);
    });

    testWidgets('a pause never cuts a fade short', (tester) async {
      final hook = _Hook(tester);
      await pumpKit(
        tester,
        _top(_hero(_slides(3, art: false))),
        preset: FormFactorPreset.desktop,
      );
      await _pass(tester, _justShort);
      // In frames, into the change's fade.
      await _frames(tester, const Duration(milliseconds: 300));
      expect(hook.phases, [_start]);
      // Focus shown on the art mid-fade: paused, and the fade runs on.
      await press(tester, 'D');
      expectFocus('hero.art');
      expect(hook.phases, [_start]);
      await _until(tester, hook, _fadeEnd);
      final fade = hook
          .timesOf(_fadeEnd)
          .single
          .difference(hook.timesOf(_start).single);
      // Its whole 400 ms, and the frame past it that completes it, from a
      // start inside a frame.
      expect(fade.inMilliseconds, inInclusiveRange(400, 432));
      await _toRest(tester, hook);
      expect(hook.phases, [_start, _fadeEnd, _settled]);
      expect(_title(tester), 'Lumen');
      // And then it holds still.
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 1);
    });

    testWidgets(
      'a pause or a resume that changes nothing on screen asks for no frame',
      (tester) async {
        final hook = _Hook(tester);
        // Its TickerMode and a screen reader, flipped above it (Ruling 3C-62,
        // m7).
        final tickers = ValueNotifier(true);
        final reader = ValueNotifier(false);
        addTearDown(tickers.dispose);
        addTearDown(reader.dispose);
        await pumpKit(
          tester,
          _top(_flips(tickers, reader, _hero(_slides(3, art: false)))),
          reduceMotion: true,
        );
        // Reduce Motion off at 2.5 s, so the dwells end off the minute: 7.5 s,
        // 12.5 s and so on. It is not input, so the idle time runs on.
        await _pass(tester, const Duration(milliseconds: 2500));
        setReduceMotion(tester, false);
        await tester.pump();
        await _pass(tester, const Duration(seconds: 56, milliseconds: 500));
        expect(tester.binding.hasScheduledFrame, isFalse);
        final starts = hook.count(_start);
        expect(starts, greaterThan(0));
        // Idle at 60 s: held, with no frame asked for.
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'idle');
        // A key that steers nothing ends it, and asks for none either.
        await tester.sendKeyEvent(
          LogicalKeyboardKey.shiftLeft,
          platform: 'android',
        );
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'a key');
        // Inactive and back, which leave frames on.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'inactive');
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'resumed');
        // Its tickers off and on, and a screen reader on and off: each flip
        // draws the frame of its own rebuild, and the hero asks for none after
        // it.
        for (final (why, flip) in [
          ('tickers off', () => tickers.value = false),
          ('tickers on', () => tickers.value = true),
          ('a screen reader', () => reader.value = true),
          ('no screen reader', () => reader.value = false),
        ]) {
          flip();
          await tester.pump();
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
        expect(hook.count(_start), starts);
        // They held and released it all the same: 5 s on, a change.
        await _pass(tester, _justShort);
        expect(hook.count(_start), starts);
        await _pass(tester, _justPast);
        expect(hook.count(_start), starts + 1);
      },
    );
  });

  group('the precache', () {
    testWidgets(
      "the next slide's backdrop and logo are precached when a dwell starts, and only while rotating",
      (tester) async {
        final slides = _slides(3, logo: true);
        final cache = await _decodable(tester, slides);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        // At mount, what the hero shows, with their headers.
        expect(
          _asked(cache),
          unorderedEquals([(_b(0), _bh(0)), (_l(0), _lh(0))]),
        );
        // The rotation starts a frame later, its zero-delay timer: the dwell,
        // and with it the next slide's backdrop and logo, with their headers.
        await tester.pump(Duration.zero);
        expect(
          _asked(cache).skip(2),
          unorderedEquals([(_b(1), _bh(1)), (_l(1), _lh(1))]),
        );
        // Decoded at the slot's art box (cover) and at the title box
        // (contain): the keys the next slide's artwork asks for.
        final backdrop = _backdropKey(tester, cache, slides[1]);
        final logo = _logoKey(tester, cache, slides[1]);
        await _realUntil(tester, () => _kept(backdrop) && _kept(logo));
        expect([_kept(backdrop), _kept(logo)], [true, true]);

        // Not rotating, under a screen reader: nothing is precached, its
        // dwell or not.
        imageCache
          ..clear()
          ..clearLiveImages();
        final quiet = await _decodable(tester, slides);
        await pumpKit(
          tester,
          _top(_reader(_hero(slides))),
          preset: FormFactorPreset.desktop,
          around: _scope(quiet),
        );
        await tester.pump(Duration.zero);
        await _pass(tester, const Duration(seconds: 12));
        expect(quiet.requestedUrls, unorderedEquals([_b(0), _l(0)]));
      },
    );

    testWidgets(
      "a slide's precached logo is whole on the first frame of its change, on a phone and a TV",
      (tester) async {
        // Plan 3S, Task 3S-1a: a logo's place is empty while it loads, so one
        // that had to load would leave a hole in its slide.
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          final slides = _slides(3, logo: true);
          final cache = await _decodable(tester, slides);
          final hook = _Hook(tester);
          await pumpKit(
            tester,
            _top(_hero(slides)),
            preset: preset,
            around: _scope(cache),
          );
          await settle(tester);
          await tester.pump(Duration.zero);
          final backdrop = _backdropKey(tester, cache, slides[1]);
          final logo = _logoKey(tester, cache, slides[1]);
          await _realUntil(tester, () => _kept(backdrop) && _kept(logo));
          await _passUntil(tester, hook, _start);
          await tester.pump();
          expect(_logoUrl(tester), _l(1), reason: preset.name);
          final drawn = tester.renderObject(_logos);
          expect(drawn, paints..something(pictureAt(1)), reason: preset.name);
          expect(drawn, isNot(paints..rect()), reason: preset.name);
        }
      },
    );

    testWidgets('a paused hero precaches nothing', (tester) async {
      // Paused before its rotation starts: nothing.
      final slides = _slides(3);
      final cache = await _decodable(tester, slides);
      await pumpKit(
        tester,
        _top(_hero(slides)),
        preset: FormFactorPreset.desktop,
        around: _scope(cache),
      );
      await press(tester, 'D');
      expectFocus('hero.art');
      await _pass(tester, const Duration(seconds: 12));
      expect(cache.requestedUrls, [_b(0)]);

      // Paused once its precache is done: it is kept, and nothing more is
      // asked.
      imageCache
        ..clear()
        ..clearLiveImages();
      final second = await _decodable(tester, slides);
      await pumpKit(
        tester,
        _top(_hero(slides)),
        preset: FormFactorPreset.desktop,
        around: _scope(second),
      );
      await tester.pump(Duration.zero);
      final next = _backdropKey(tester, second, slides[1]);
      await _realUntil(tester, () => _kept(next));
      await press(tester, 'D');
      expectFocus('hero.art');
      await _pass(tester, const Duration(seconds: 12));
      expect(second.requestedUrls, [_b(0), _b(1)]);
      expect(_kept(next), isTrue);
    });

    testWidgets(
      "after a change the next precache asks the cache manager only once the outgoing backdrop's key is untracked",
      (tester) async {
        final slides = _slides(3);
        final host = _NotingHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
        );
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(slides)), around: _scope(host));
        await settle(tester);
        final keys = _backdropKeys(tester, slides, host);
        host.onAsk = () => _tracked(keys[0]);
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => _kept(keys[1]));
        // The dwell's end: the change to the second slide, its fade, the
        // first slide's decode let go at the fade's end, and the settle.
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect([for (final (url, _) in host.noted) url], [_b(0), _b(1), _b(2)]);
        expect(host.noted.last, (_b(2), false));
      },
    );

    testWidgets(
      "at a change's start the incoming backdrop shows on its first frame from the memory cache: the cache manager is asked nothing and no fade runs",
      (tester) async {
        // I4: precached at the incoming slot's art box, with its headers.
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(slides)), around: _scope(cache));
        await settle(tester);
        await tester.pump(Duration.zero);
        final next = _backdropKey(tester, cache, slides[1]);
        await _realUntil(tester, () => _kept(next));
        final asked = cache.requests.length;
        await _pass(tester, _justShort);
        await _frames(tester, const Duration(milliseconds: 112));
        expect(hook.phases, [_start]);
        // The change's first frame has been drawn: slot 1 shows the second
        // backdrop whole, its own 120 ms fade never run, nothing under it.
        final image = tester.widget<Image>(
          find.descendant(of: _slot(1), matching: find.byType(Image)),
        );
        expect(image.opacity!.value, 1.0);
        expect(await _slotKey(tester, 1), next);
        final drawn = tester.renderObject(_slotArtwork(1));
        expect(drawn, paints..something(pictureAt(1)));
        expect(drawn, isNot(paints..rect()));
        expect(cache.requests.skip(asked), isEmpty);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
      },
    );

    testWidgets(
      'over three changes on the TV preset, slides with logos, imageCache.currentSize + pendingImageCount never passes 4: the current backdrop and logo and the next backdrop and logo',
      (tester) async {
        // I3 (Ruling 3C-32): the outgoing logo is evicted at a change's start,
        // and the outgoing backdrop at its fade's end.
        final slides = _slides(4, logo: true);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        var most = 0;
        void note() => most = math.max(
          most,
          imageCache.currentSize + imageCache.pendingImageCount,
        );
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await settle(tester);
        note();
        await tester.pump(Duration.zero);
        note();
        for (var change = 1; change <= 3; change++) {
          final next = slides[change];
          final backdrop = _backdropKey(tester, cache, next);
          final logo = _logoKey(tester, cache, next);
          await _realUntil(
            tester,
            () => _kept(backdrop) && _kept(logo),
            each: note,
          );
          expect([_kept(backdrop), _kept(logo)], [true, true]);
          await _passUntil(tester, hook, _settled, each: note);
          await _realUntil(tester, () => false, limit: _shortReal, each: note);
          expect(_logoUrl(tester), _l(change));
        }
        expect(hook.count(_settled), 3);
        expect(most, 4);
      },
    );

    testWidgets(
      "a change waits for the next slide's precache, and starts when it completes",
      (tester) async {
        // Review Focus 1: a slow next backdrop.
        final slides = _slides(3);
        final gate = Completer<void>();
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): gate},
        );
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(slides)), around: _scope(host));
        await settle(tester);
        await tester.pump(Duration.zero);
        expect(host.requestedUrls, [_b(0), _b(1)]);
        // Its dwell ends at 5 s, and the change waits.
        await _pass(tester, const Duration(seconds: 8));
        expect(hook.phases, isEmpty, reason: 'the change waits');
        expect(_title(tester), 'Glass Harbor');
        // The answer comes: once the decode is in, the change starts.
        gate.complete();
        await _realUntil(tester, () => hook.count(_start) == 1);
        expect(hook.phases, [_start]);
        await tester.pump();
        expect(
          tester
              .widget<Image>(
                find.descendant(of: _slot(1), matching: find.byType(Image)),
              )
              .opacity!
              .value,
          1.0,
          reason: 'from the memory cache',
        );
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        // The second backdrop was asked for once, by its precache; after the
        // change settled, the third's precache.
        expect(host.requestedUrls, [_b(0), _b(1), _b(2)]);
      },
    );

    testWidgets(
      'a backdrop whose precache fails after the dwell has ended shows its surface for that turn, and its slide asks for no fetch while it shows',
      (tester) async {
        // I5 and Review Focus 1. The second backdrop's host answers late, and
        // with a 404: it has no file.
        final slides = _slides(3);
        final gate = Completer<void>();
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): gate},
          failFirst: {_b(1)},
        );
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero(slides)), around: _scope(host));
        await settle(tester);
        await tester.pump(Duration.zero);
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.phases, isEmpty, reason: 'the change waits');
        // The 404 lands after the dwell's end: nothing is cached, and the
        // change starts at once, its slot given no URL. The host serves the
        // file from then on.
        gate.complete();
        await tester.pump();
        expect(hook.phases, [_start]);
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: null));
        await _toRest(tester, hook);
        int asksOfTheSecond() =>
            host.requestedUrls.where((url) => url == _b(1)).length;
        // Its turn: the kit's surface, and no fetch of its backdrop, to the
        // next change's start, once the third slide's precache is in.
        final keys = _backdropKeys(tester, slides, host);
        await _realUntil(tester, () => _kept(keys[2]));
        await _passUntil(tester, hook, _start);
        expect(asksOfTheSecond(), 1);
        await _toRest(tester, hook);
        expect(_title(tester), 'Night Tide');
        // It is precached again when it is next: after the first slide, whose
        // precache comes in first.
        await _realUntil(tester, () => _kept(keys[0]));
        await _passUntil(tester, hook, _settled);
        expect(_title(tester), 'Glass Harbor');
        await tester.pump();
        expect(asksOfTheSecond(), 2);
        // This time it decodes, and the slide shows its picture, in slot 0
        // this turn: the surface lasted its one turn.
        await _realUntil(tester, () => _kept(keys[1]));
        await _passUntil(tester, hook, _start);
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b(1)));
      },
    );

    testWidgets(
      'a precache made at a box the hero no longer lays out is evicted after that frame, and the next one is made at the new box',
      (tester) async {
        // Beyond the brief's list: the art's box follows the window, and a
        // precache is decoded for one box.
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        await tester.pump(Duration.zero);
        final before = _backdropKey(tester, cache, slides[1]);
        await _realUntil(tester, () => _kept(before));
        tester.view.physicalSize = const Size(1280, 900);
        await tester.pump();
        expect(_tracked(before), isFalse);
        // A dwell's end finds no precache for the next slide, and makes it at
        // the new box, which the change then waits for.
        final after = _backdropKey(tester, cache, slides[1]);
        expect(after, isNot(before));
        await _pass(tester, const Duration(seconds: 6));
        await _realUntil(tester, () => _kept(after));
        expect(_kept(after), isTrue);
      },
    );

    testWidgets(
      "a change of the art's box while the dwell's change waits for the next slide's precache makes that precache again at the new box, and the change starts once it completes",
      (tester) async {
        // Ruling 3C-62, I1 (the review's P16): a window narrowed, or a phone
        // turned, while the next backdrop loads over a slow network.
        final slides = _slides(3);
        final gate = Completer<void>();
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): gate},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        await tester.pump(Duration.zero);
        int asksOfTheSecond() =>
            host.requestedUrls.where((url) => url == _b(1)).length;
        expect(asksOfTheSecond(), 1);
        final before = _backdropKey(tester, host, slides[1]);
        // 1 and 2: the second backdrop is held back, and the dwell ends; the
        // change waits for it.
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.phases, isEmpty, reason: 'the change waits');
        // 3: the window narrows, and the art's box with it. The precache at
        // the old box is evicted after that frame, and one is made at the new
        // box: the cache manager is asked for the second backdrop again.
        tester.view.physicalSize = const Size(1280, 900);
        await tester.pump();
        final after = _backdropKey(tester, host, slides[1]);
        expect(after, isNot(before));
        expect(_tracked(before), isFalse);
        expect(_tracked(after), isTrue, reason: 'its load on its way');
        await _realUntil(tester, () => asksOfTheSecond() == 2);
        expect(asksOfTheSecond(), 2);
        expect(hook.phases, isEmpty, reason: 'the change waits for it');
        // 4: the answer comes. The change starts once the precache at the new
        // box is in, and only once.
        gate.complete();
        await _realUntil(tester, () => hook.count(_start) == 1);
        expect(hook.phases, [_start]);
        expect(_kept(after), isTrue);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        expect(hook.count(_start), 1);
      },
    );

    testWidgets(
      "a page taken back before its frame, while the dwell's change waits, makes the next slide's precache again, and the change starts once it completes",
      (tester) async {
        // Ruling 3C-62, I1's audit: the page dropped the precache, and the
        // page back to the slide that shows gives the hidden slot back.
        final slides = _slides(4);
        final gate = Completer<void>();
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): gate},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        await tester.pump(Duration.zero);
        int asksOfTheSecond() =>
            host.requestedUrls.where((url) => url == _b(1)).length;
        final next = _backdropKey(tester, host, slides[1]);
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.phases, isEmpty, reason: 'the change waits');
        // Two pages before a frame: to the third slide, which drops the
        // second slide's precache, and back to the first, the slide that
        // shows.
        final slots = tester.state(find.byType(NfHero)) as HeroSlots;
        slots.pageTo(2);
        slots.pageTo(0);
        await tester.pump();
        expect(_title(tester), 'Glass Harbor');
        expect(hook.phases, isEmpty);
        // The precache is made again before that frame, for the same picture
        // at the same box: it shares the load the dropped one had on its way,
        // which the eviction after the frame leaves to it. The cache manager
        // is asked nothing more, and the change waits for that load.
        expect(_tracked(next), isTrue, reason: 'kept for the precache');
        await _realUntil(tester, () => false, limit: _shortReal);
        expect(asksOfTheSecond(), 1);
        expect(hook.phases, isEmpty, reason: 'the change waits');
        gate.complete();
        await _realUntil(tester, () => hook.count(_start) == 1);
        expect(hook.phases, [_start]);
        // The slide shows its picture, from the memory cache.
        await tester.pump();
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b(1)));
        expect(await _slotKey(tester, 1), next);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
      },
    );

    testWidgets(
      "after a failed precache, a change of the art's box precaches the slide afresh, and it shows its picture when that one succeeds",
      (tester) async {
        // Ruling 3C-62, m7 (X2): the surface shown for a failed precache goes
        // with that precache. The second backdrop's host fails once, at once,
        // and serves the file after.
        final slides = _slides(3);
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): Completer<void>()..complete()},
          failFirst: {_b(1)},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asksOfTheSecond() =>
            host.requestedUrls.where((url) => url == _b(1)).length;
        final before = _backdropKey(tester, host, slides[1]);
        // The dwell starts, and the second backdrop's precache fails.
        await tester.pump(Duration.zero);
        await _realUntil(
          tester,
          () => asksOfTheSecond() == 1 && !_tracked(before),
        );
        await tester.pump();
        expect(hook.phases, isEmpty);
        // The window narrows before the dwell's end: the hidden slot, which
        // the failure gave no URL, is drawn so, and the precache goes.
        tester.view.physicalSize = const Size(1280, 900);
        await tester.pump();
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: null));
        final after = _backdropKey(tester, host, slides[1]);
        expect(after, isNot(before));
        // The dwell's end makes a fresh precache, at the new box, which
        // succeeds; the change waits for it, and the slide shows its picture,
        // from the memory cache.
        await _pass(tester, const Duration(seconds: 6));
        await _realUntil(tester, () => hook.count(_start) == 1);
        expect(asksOfTheSecond(), 2);
        expect(hook.phases, [_start]);
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b(1)));
        expect(await _slotKey(tester, 1), after);
        await _toRest(tester, hook);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b(1)));
      },
    );

    testWidgets(
      "a logo whose precache fails is asked for no more: its slide draws its title for that turn, with one request by settled and no frame after it",
      (tester) async {
        // Ruling 3C-67, M1 (the final review's probe L1): the backdrop's rule
        // (Ruling 3C-33), mirrored for the logo. The second logo's host is
        // down: its first answer is a 404 at once, and a second request's
        // would come after settled, a 404 too.
        final slides = _slides(3, logo: true);
        final late = Completer<void>();
        final host = _DeadHost(
          files: {
            for (final s in slides) ...{
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
              if (s.logoUrl != _l(1))
                s.logoUrl!: [await pngFile(tester, 160, 90)],
            },
          },
          dead: {_l(1)},
          late: late,
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asks() => host.requestedUrls.where((url) => url == _l(1)).length;
        // The dwell starts: the second slide's backdrop and logo are
        // precached, and the logo's answer is the 404.
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => asks() == 1);
        await tester.pump();
        // The dwell's end: the change starts, its precache done.
        await _pass(tester, const Duration(seconds: 6));
        await _realUntil(tester, () => hook.count(_start) == 1);
        await _toRest(tester, hook);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        // The content draws the second slide's title as a slide with no logo
        // has it, display at 700 in its own case, and asks for no logo: its
        // precache alone asked for it.
        final type = NfType.forDevice(DeviceClass.desktop);
        final title = _titleText(tester);
        expect(
          [title.data, title.style],
          [
            'Lumen',
            type.display.copyWith(fontWeight: FontWeight.w700, color: _text1),
          ],
        );
        expect(_logos, findsNothing);
        expect(asks(), 1, reason: 'one request by settled');
        expect(tester.binding.hasScheduledFrame, isFalse);
        // What a second request would have heard comes now: none was made,
        // and nothing asks for a frame.
        late.complete();
        expect(await _framesAskedInReal(tester), isFalse);
        expect(asks(), 1);
        expect(_title(tester), 'Lumen');
      },
    );

    testWidgets(
      "a slide whose logo's precache failed draws its title to the next change's start, and its logo on a later turn whose precache succeeds",
      (tester) async {
        // Ruling 3C-67, M1: the title lasts its slide's turn. The second
        // logo's host fails once, at once, and serves the file after.
        final slides = _slides(3, logo: true);
        final host = _GatedHost(
          files: {
            for (final s in slides) ...{
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
              s.logoUrl!: [await pngFile(tester, 160, 90)],
            },
          },
          gates: {_l(1): Completer<void>()..complete()},
          failFirst: {_l(1)},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asks() => host.requestedUrls.where((url) => url == _l(1)).length;
        final logo = _logoKey(tester, host, slides[1]);
        Object backdrop(int i) => _backdropKey(tester, host, slides[i]);
        Object logoOf(int i) => _logoKey(tester, host, slides[i]);
        await tester.pump(Duration.zero);
        await _realUntil(
          tester,
          () => asks() == 1 && !_tracked(logo) && _kept(backdrop(1)),
        );
        await tester.pump();
        await _passUntil(tester, hook, _start);
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_logos, findsNothing);
        await _toRest(tester, hook);
        // Its turn: the title, and its logo asked for no more, to the next
        // change's start, once the third slide's precache is in.
        await _realUntil(tester, () => _kept(backdrop(2)) && _kept(logoOf(2)));
        await _pass(tester, const Duration(seconds: 4));
        expect(hook.count(_start), 1, reason: 'still its turn');
        expect(_title(tester), 'Lumen');
        expect(_logos, findsNothing);
        expect(asks(), 1);
        await _passUntil(tester, hook, _start);
        await tester.pump();
        expect(_logoUrl(tester), _l(2));
        await _toRest(tester, hook);
        // Then the first slide, whose precache comes in first, and the
        // second's precache again: its logo decodes this time.
        await _realUntil(tester, () => _kept(backdrop(0)) && _kept(logoOf(0)));
        await _passUntil(tester, hook, _settled);
        expect(_logoUrl(tester), _l(0));
        await _realUntil(tester, () => _kept(backdrop(1)) && _kept(logo));
        expect(asks(), 2, reason: 'its precache, once a turn');
        // Its turn this time: the logo, from the memory cache, asked for by
        // nothing more.
        await _passUntil(tester, hook, _start);
        await tester.pump();
        expect(_logoUrl(tester), _l(1));
        expect(await _logoImageKey(tester), logo);
        await _toRest(tester, hook);
        expect(asks(), 2);
      },
    );

    testWidgets(
      "a logo that failed while its slide showed, as the first one's may, is asked for again on the slide's next turn, and shows",
      (tester) async {
        // Plan 3S, Task 3S-1a: no precache comes before the first slide, so
        // its logo fails in its place. Its host fails once, at once, and
        // serves the file after.
        final slides = _slides(2, logo: true);
        final host = _GatedHost(
          files: {
            for (final s in slides) ...{
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
              s.logoUrl!: [await pngFile(tester, 160, 90)],
            },
          },
          gates: {_l(0): Completer<void>()..complete()},
          failFirst: {_l(0)},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asks() => host.requestedUrls.where((url) => url == _l(0)).length;
        Object backdrop(int i) => _backdropKey(tester, host, slides[i]);
        expect(_title(tester), 'Glass Harbor');
        expect(_logos, findsNothing);
        expect(asks(), 1);
        // The second slide's turn, with the first's precache: its logo is
        // asked for again, and decodes.
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => _kept(backdrop(1)));
        await _passUntil(tester, hook, _settled);
        expect(_logoUrl(tester), _l(1));
        final logo = _logoKey(tester, host, slides[0]);
        await _realUntil(tester, () => _kept(backdrop(0)) && _kept(logo));
        expect(asks(), 2);
        // The first's turn again: its logo, from the memory cache.
        await _passUntil(tester, hook, _start);
        await tester.pump();
        expect(_logoUrl(tester), _l(0));
        expect(await _logoImageKey(tester), logo);
        await _toRest(tester, hook);
        expect(asks(), 2);
      },
    );

    testWidgets(
      "with the logos' host down, each slide draws its title for its turn and its logo is asked for once a turn, by its precache, though new slides arrive mid-turn",
      (tester) async {
        // Ruling 3C-67, M1: a slide's title lasts its turn, though the next
        // slide's precache fails too, and the hero builds again meanwhile.
        // The second and the third logos are 404s, at once.
        final slides = _slides(3, logo: true);
        final cache = FakeArtworkCacheManager(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
            _l(0): [await pngFile(tester, 160, 90)],
          },
        );
        final list = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(list.dispose);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_fed(list)),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        List<int> asks() => [
          for (var i = 1; i <= 2; i++)
            cache.requestedUrls.where((url) => url == _l(i)).length,
        ];
        Object backdrop(int i) => _backdropKey(tester, cache, slides[i]);
        Object logo(int i) => _logoKey(tester, cache, slides[i]);
        await tester.pump(Duration.zero);
        await _realUntil(
          tester,
          () => asks()[0] == 1 && !_tracked(logo(1)) && _kept(backdrop(1)),
        );
        await tester.pump();
        await _passUntil(tester, hook, _settled);
        expect(_title(tester), 'Lumen');
        // The third slide's precache: its logo's 404 too.
        await _realUntil(
          tester,
          () => asks()[1] == 1 && !_tracked(logo(2)) && _kept(backdrop(2)),
        );
        await tester.pump();
        // New slides, the same three, mid-turn: the hero builds again, and
        // the second slide keeps its title.
        list.value = [...slides];
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_logos, findsNothing);
        await _realUntil(tester, () => false, limit: _shortReal);
        expect(asks(), [1, 1]);
        await _passUntil(tester, hook, _settled);
        expect(_title(tester), 'Night Tide');
        expect(_logos, findsNothing);
        expect(asks(), [1, 1]);
        // The first slide's logo shows, and the second's is precached again:
        // a 404 again, and its title again for its turn.
        await _realUntil(tester, () => _kept(backdrop(0)));
        await _passUntil(tester, hook, _settled);
        expect(_logoUrl(tester), _l(0));
        await _realUntil(
          tester,
          () => asks()[0] == 2 && !_tracked(logo(1)) && _kept(backdrop(1)),
        );
        await tester.pump();
        await _passUntil(tester, hook, _settled);
        expect(_title(tester), 'Lumen');
        expect(_logos, findsNothing);
        // In its turn, the third slide's precache asks for its logo again,
        // and nothing else asks for either.
        await _realUntil(
          tester,
          () => asks()[1] == 2 && !_tracked(logo(2)) && _kept(backdrop(2)),
        );
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(asks(), [2, 2]);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      "after a failed logo precache, a change of the art's box precaches the slide afresh, and its logo shows when that one succeeds",
      (tester) async {
        // Ruling 3C-67, M1: the title shown for a failed precache goes with
        // that precache, as the backdrop's surface does (Ruling 3C-62, m7).
        // The second logo's host fails once, at once, and serves the file
        // after.
        final slides = _slides(3, logo: true);
        final host = _GatedHost(
          files: {
            for (final s in slides) ...{
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
              s.logoUrl!: [await pngFile(tester, 160, 90)],
            },
          },
          gates: {_l(1): Completer<void>()..complete()},
          failFirst: {_l(1)},
        );
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asks() => host.requestedUrls.where((url) => url == _l(1)).length;
        final before = _logoKey(tester, host, slides[1]);
        // The dwell starts, and the second logo's precache fails.
        await tester.pump(Duration.zero);
        await _realUntil(
          tester,
          () =>
              asks() == 1 &&
              !_tracked(before) &&
              _kept(_backdropKey(tester, host, slides[1])),
        );
        await tester.pump();
        expect(hook.phases, isEmpty);
        // The window narrows before the dwell's end: the precache goes, and
        // the title with it.
        tester.view.physicalSize = const Size(1280, 900);
        await tester.pump();
        // The dwell's end makes a fresh precache at the new boxes, which
        // succeeds; the change waits for it, and the slide shows its logo,
        // from the memory cache.
        await _pass(tester, const Duration(seconds: 6));
        await _realUntil(tester, () => hook.count(_start) == 1);
        expect(asks(), 2);
        await tester.pump();
        expect(_logoUrl(tester), _l(1));
        expect(await _logoImageKey(tester), _logoKey(tester, host, slides[1]));
        await _toRest(tester, hook);
        expect(asks(), 2);
      },
    );

    testWidgets(
      "with the shown slide's and the next slide's backdrops both dead, the shown slot stays on its surface, and new slides ask for each once more: no third request, and no frame at rest",
      (tester) async {
        // Ruling 3C-68, N1 (the re-review's probe E2): the backdrop's mark is
        // held for its slide's turn, as the logo's is (Ruling 3C-67, M1), so
        // the next slide's failed precache leaves the one that shows its own.
        // New slides were loaded anew, and end both marks (plan 3S): a picture
        // may have failed for want of a connection alone.
        // The second and third backdrops are dead: the first request of each
        // fails at once, and a second request's answer comes after the gate, a
        // 404 too.
        final slides = _slides(3);
        final gate = Completer<void>();
        final host = _DeadHost(
          files: {
            _b(0): [await pngFile(tester, 160, 90)],
          },
          dead: {_b(1), _b(2)},
          late: gate,
        );
        final list = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(list.dispose);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_fed(list)),
          preset: FormFactorPreset.desktop,
          around: _scope(host),
        );
        await settle(tester);
        int asks(String url) =>
            host.requestedUrls.where((u) => u == url).length;
        // The second slide's precache fails, and its change shows its
        // surface, in slot 1.
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => asks(_b(1)) == 1);
        await tester.pump();
        await _pass(tester, const Duration(seconds: 6));
        await _realUntil(tester, () => hook.count(_start) == 1);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: null));
        // In its turn, the third slide's precache fails too.
        await _realUntil(tester, () => asks(_b(2)) == 1);
        await tester.pump();
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: null));
        expect(asks(_b(1)), 1, reason: 'its precache alone asked for it');
        // New slides, the same three in a new list, mid-turn: the slot that
        // shows asks once more, and so does the next slide's precache. Nothing
        // asks for a frame while they wait.
        list.value = [...slides];
        await tester.pump();
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b(1)));
        await _realUntil(tester, () => asks(_b(1)) == 2 && asks(_b(2)) == 2);
        await _realUntil(tester, () => false, limit: _shortReal);
        expect(
          [hook.changing, tester.binding.hasScheduledFrame],
          [false, false],
        );
        // Dead again: the slot says so, and then all is at rest, with no third
        // request.
        gate.complete();
        final broken = find.descendant(
          of: _slotArtwork(1),
          matching: find.byIcon(NfIcons.imageOff),
        );
        await _realUntil(tester, () => broken.evaluate().isNotEmpty);
        expect(broken, findsOneWidget);
        await tester.pump();
        expect(await _framesAskedInReal(tester), isFalse);
        expect([asks(_b(1)), asks(_b(2))], [2, 2]);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b(1)));
      },
    );

    testWidgets(
      "a two-slide hero whose second backdrop is dead: at the change back to the first, the outgoing slot takes the dead URL hidden, and the precache that fails next points it at the surface again",
      (tester) async {
        // Ruling 3C-68 (the re-review's trace of the two-slide case): the
        // slot the second slide left takes that slide's own backdrop at the
        // fade's end, hidden, so it fetches nothing; the next failed precache
        // points it at the surface. The precache gives the slot no build of
        // its own, so a build of the page above shows what it holds.
        final slides = _slides(2);
        final cache = FakeArtworkCacheManager(
          files: {
            _b(0): [await pngFile(tester, 160, 90)],
          },
        );
        final again = ValueNotifier<int>(0);
        addTearDown(again.dispose);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(
            ValueListenableBuilder<int>(
              valueListenable: again,
              builder: (context, _, _) => _hero(slides),
            ),
          ),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        int asks() => cache.requestedUrls.where((u) => u == _b(1)).length;
        final dead = _backdropKey(tester, cache, slides[1]);
        Future<void> buildAgain() async {
          again.value++;
          await tester.pump();
        }

        // The second slide's precache fails: the hidden slot takes its
        // surface.
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => asks() == 1 && !_tracked(dead));
        await buildAgain();
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: null));
        // Its turn: the surface.
        await _passUntil(tester, hook, _settled);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: null));
        // The change back to the first slide: at its fade's end the slot the
        // second slide left takes that slide's own backdrop, hidden, and
        // fetches nothing.
        await _passUntil(tester, hook, _fadeEnd);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(1)));
        await _toRest(tester, hook);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(1)));
        // The precache that follows fails, and points it at the surface
        // again.
        await _realUntil(tester, () => asks() == 2 && !_tracked(dead));
        await buildAgain();
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: null));
        // The second slide's next turn: the surface; its backdrop was asked
        // for by its two precaches alone.
        await _passUntil(tester, hook, _settled);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: null));
        expect(asks(), 2);
      },
    );

    testWidgets(
      "a hero that leaves the tree evicts its next slide's precache after that frame",
      (tester) async {
        // Ruling 3C-62, m7 (X4): concern 8.
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        final shown = ValueNotifier(true);
        addTearDown(shown.dispose);
        await pumpKit(
          tester,
          _top(
            ValueListenableBuilder<bool>(
              valueListenable: shown,
              builder: (context, on, hero) => on ? hero! : const SizedBox(),
              child: _hero(slides),
            ),
          ),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        await tester.pump(Duration.zero);
        final next = _backdropKey(tester, cache, slides[1]);
        await _realUntil(tester, () => _kept(next));
        expect(_kept(next), isTrue);
        shown.value = false;
        await tester.pump();
        expect(find.byType(NfHero), findsNothing);
        expect(_tracked(next), isFalse);
      },
    );
  });

  group('the hidden slot always lets go', () {
    testWidgets('a two-slide hero over three dwells', (tester) async {
      // Ruling 3C-29 (b): every change of a two-slide hero leaves the slot it
      // left holding the next slide, live at 0, so nothing of either backdrop
      // is let go or precached again.
      final slides = _slides(2);
      final cache = await _decodable(tester, slides);
      final hook = _Hook(tester);
      await pumpKit(tester, _top(_hero(slides)), around: _scope(cache));
      await settle(tester);
      final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
      await tester.pump(Duration.zero);
      await _realUntil(
        tester,
        () => _kept(decodes.keys[1]),
        each: decodes.note,
      );
      for (var dwell = 1; dwell <= 3; dwell++) {
        final why = 'dwell $dwell';
        await _passUntil(tester, hook, _fadeEnd, each: decodes.note);
        expect(await _framesAskedFor(tester, decodes), 1, reason: why);
        expect(hook.phases.last, _settled, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        await _heldAfterTheRelease(tester, decodes, [0, 1], reason: why);
      }
      expect(cache.requestedUrls, [_b(0), _b(1)]);
      expect(decodes.most, 2);
    });

    testWidgets(
      'a page back on a focused three-slide TV hero whose next slide is precached evicts the precache; after its settled, a wait of artworkReleaseDelay plus a frame finds no frame scheduled and the slide it left still tracked, as the next',
      (tester) async {
        // R1.
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides, initialSlide: 1)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await settle(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
        // Rotating, with nothing focused: the third slide is precached.
        await tester.pump(Duration.zero);
        await _realUntil(
          tester,
          () => _kept(decodes.keys[2]),
          each: decodes.note,
        );
        expect(decodes.tracked, [1, 2]);
        // Focused: paused, and the precache kept.
        await press(tester, 'D');
        expectFocus('hero.art');
        expect(decodes.tracked, [1, 2]);
        // Back to the first slide: the hidden slot, pointed at it in a frame
        // of its own, leaves the precache, evicted after that frame.
        await _send(tester, _left);
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(0)));
        expect(decodes.tracked, [1]);
        await _frame(tester, decodes);
        expect(_title(tester), 'Glass Harbor');
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        // The slot it left keeps the second slide, the next, live at 0.
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b(1)));
        await _heldAfterTheRelease(tester, decodes, [
          0,
          1,
        ], reason: 'after the back page');
        expect(decodes.most, 2);
      },
    );

    testWidgets("a thumbnail to slide +2 evicts the next slide's precache", (
      tester,
    ) async {
      final slides = _slides(5);
      final cache = await _decodable(tester, slides);
      final hook = _Hook(tester);
      await pumpKit(
        tester,
        _top(_hero(slides, queueLabel: _queueLabel)),
        preset: FormFactorPreset.desktop,
        around: _scope(cache),
      );
      await settle(tester);
      final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
      await tester.pump(Duration.zero);
      await _realUntil(
        tester,
        () => _kept(decodes.keys[1]),
        each: decodes.note,
      );
      expect(decodes.tracked, [0, 1]);
      // The queue's second thumbnail is the third slide: the hidden slot is
      // pointed there in a frame of its own, and the next slide's precache is
      // evicted after it.
      await tester.tap(_thumbControl(1));
      await _frame(tester, decodes);
      expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(2)));
      expect(decodes.tracked, [0]);
      await _frame(tester, decodes);
      expect(_title(tester), 'Night Tide');
      await settle(tester);
      decodes.note();
      await _toRest(tester, hook, decodes);
      // No frame after its settled (brief :127; Ruling 3C-62, m3), once the
      // artworks' own loads are in: the thumbnails the change gave new
      // slides, and the fourth slide's precache, which the rotation makes.
      await _loadsIn(tester, decodes, () => _kept(decodes.keys[3]));
      await _heldAfterTheRelease(tester, decodes, [
        2,
        3,
      ], reason: 'after the thumbnail');
      expect(decodes.most, 2);
    });

    testWidgets(
      "a thumbnail to slide +2 after a page back by one: the held slot hides as it is pointed at the thumbnail's slide, lets go of its decode after that frame, and asks the cache manager for nothing until it shows",
      (tester) async {
        // N1. A screen reader holds the rotation, so no precache comes in.
        final slides = _slides(5);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(
            _reader(_hero(slides, initialSlide: 1, queueLabel: _queueLabel)),
          ),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
        // Back by one: the slot it left holds the second slide, as the next.
        await press(tester, 'D');
        expectFocus('hero.art');
        await _send(tester, _left);
        await _frame(tester, decodes);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b(1)));
        expect(decodes.tracked, [0, 1]);
        // On the first slide the queue is the second, third and fourth: its
        // second thumbnail is slide +2. The held slot hides as it takes it.
        final asked = cache.requests.length;
        await tester.tap(_thumbControl(1));
        await _frame(tester, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b(2)));
        expect(decodes.tracked, [0]);
        expect(cache.requests.skip(asked), isEmpty);
        // It shows in the next frame, and fetches then.
        await _frame(tester, decodes);
        expect(_title(tester), 'Night Tide');
        expect(cache.requestedUrls.skip(asked), contains(_b(2)));
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        // No frame after its settled (brief :127; Ruling 3C-62, m3), once the
        // thumbnails the change gave new slides are in.
        await _loadsIn(tester, decodes);
        await _heldAfterTheRelease(tester, decodes, [
          2,
        ], reason: 'after the thumbnail');
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'new slides without the next one evict its precache, even one in flight',
      (tester) async {
        // Review Focus 3. On its way: the second backdrop's answer never
        // comes.
        final slides = _slides(4);
        final host = _GatedHost(
          files: {
            for (final s in slides)
              s.backdropUrl!: [await pngFile(tester, 160, 90)],
          },
          gates: {_b(1): Completer<void>()},
        );
        final list = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(list.dispose);
        await pumpKit(tester, _top(_fed(list)), around: _scope(host));
        await settle(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, host))..note();
        await tester.pump(Duration.zero);
        expect(imageCache.statusForKey(decodes.keys[1]).pending, isTrue);
        // New slides without the second: the hidden slot is pointed at the
        // new next, the third, in a frame of its own, hidden, and the load on
        // its way is evicted after that frame.
        list.value = [slides[0], slides[2], slides[3]];
        await _frame(tester, decodes);
        expect(_title(tester), 'Glass Harbor');
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(2)));
        expect(_tracked(decodes.keys[1]), isFalse);
        expect(decodes.most, 2);

        // Done: the same, with the second backdrop decoded.
        imageCache
          ..clear()
          ..clearLiveImages();
        final cache = await _decodable(tester, slides);
        final again = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(again.dispose);
        await pumpKit(tester, _top(_fed(again)), around: _scope(cache));
        await settle(tester);
        final done = _Decodes(_backdropKeys(tester, slides, cache))..note();
        await tester.pump(Duration.zero);
        await _realUntil(tester, () => _kept(done.keys[1]), each: done.note);
        again.value = [slides[0], slides[2], slides[3]];
        await _frame(tester, done);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(2)));
        expect(_tracked(done.keys[1]), isFalse);
        // Rotating, the new next is precached in its place.
        await _realUntil(tester, () => _kept(done.keys[2]), each: done.note);
        expect(done.tracked, [0, 2]);
        expect(done.most, 2);
      },
    );

    testWidgets(
      'new slides on a two-slide hero, both slots held: the held slot pointed at the new next lets go of its decode after that frame, and fetches nothing until it shows',
      (tester) async {
        // N1 and Review Focus 3. A screen reader holds the rotation and pages.
        final handle = tester.ensureSemantics();
        final slides = _slides(3);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        final list = ValueNotifier<List<NfHeroSlide>>([slides[0], slides[1]]);
        addTearDown(list.dispose);
        await pumpKit(
          tester,
          _top(_reader(_fed(list, onOpen: (_) {}))),
          around: _scope(cache),
        );
        await settle(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
        _perform(tester, SemanticsAction.increase);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        // Both slots hold a decode: the second slide shows, the first is held.
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b(0)));
        expect(decodes.tracked, [0, 1]);
        final asked = cache.requests.length;
        // New slides: the second stays, the first goes, a third comes. The
        // held slot is pointed at it, hides in that build, and lets go of the
        // first slide's decode after that frame, asking for nothing.
        list.value = [slides[1], slides[2]];
        await _frame(tester, decodes);
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b(2)));
        expect(decodes.tracked, [1]);
        expect(cache.requests.skip(asked), isEmpty);
        // It fetches when it shows: a page there.
        _perform(tester, SemanticsAction.increase);
        await _frame(tester, decodes);
        expect(_title(tester), 'Night Tide');
        expect(cache.requestedUrls.skip(asked), [_b(2)]);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        // No frame after its settled (brief :127; Ruling 3C-62, m3), its
        // backdrop's own load in; the slot it left holds the second slide, the
        // next.
        await _loadsIn(tester, decodes);
        await _heldAfterTheRelease(tester, decodes, [
          1,
          2,
        ], reason: 'after the page');
        expect(decodes.most, 2);
        handle.dispose();
      },
    );
  });

  group('new slides', () {
    testWidgets(
      'new slides keep the current slide by key, its index following',
      (tester) async {
        // Review Focus 3.
        final handle = tester.ensureSemantics();
        final slides = _slides(5);
        final cache = NeverAnsweringCacheManager();
        final hook = _Hook(tester);
        final list = ValueNotifier<List<NfHeroSlide>>(slides.sublist(0, 3));
        addTearDown(list.dispose);
        await pumpKit(
          tester,
          _top(_reader(_fed(list, initialSlide: 1, onOpen: (_) {}))),
          around: _scope(cache),
        );
        expect(_title(tester), 'Lumen');
        final asked = cache.requests.length;
        // Two slides come before it: Lumen stays, fourth of five.
        list.value = [slides[3], slides[4], slides[0], slides[1], slides[2]];
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(hook.phases, isEmpty);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Lumen, 4 of 5'),
        );
        expect(
          [for (var i = 0; i < 5; i++) _dashColor(tester, i)],
          [_otherDash, _otherDash, _otherDash, _accent, _otherDash],
        );
        // Its slot keeps its picture, and the hidden one takes the new next,
        // the third slide, hidden.
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b(1)));
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b(2)));
        expect(cache.requests.skip(asked), isEmpty);
        // Pages count from its new place.
        _perform(tester, SemanticsAction.increase);
        await tester.pump();
        expect(_title(tester), 'Night Tide');
        // Mid-fade, slides that keep the incoming one, now first of two: the
        // fade runs on, and it stays.
        await tester.pump(const Duration(milliseconds: 120));
        list.value = [slides[2], slides[1]];
        await _toRest(tester, hook);
        expect(_title(tester), 'Night Tide');
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Night Tide, 1 of 2'),
        );
        expect(tester.binding.hasScheduledFrame, isFalse);
        handle.dispose();
      },
    );

    testWidgets('new slides without the current one fade to the first', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final slides = _slides(4, art: false);
      final hook = _Hook(tester);
      final list = ValueNotifier<List<NfHeroSlide>>(slides.sublist(0, 3));
      addTearDown(list.dispose);
      await pumpKit(
        tester,
        _top(_reader(_fed(list, initialSlide: 1, onOpen: (_) {}))),
      );
      list.value = [slides[3], slides[2]];
      await tester.pump();
      // In that frame the content still shows Lumen, as its slot does, while
      // the hidden slot is pointed at the new first slide; the change to it
      // starts once the frame is drawn, and its fade in the next.
      expect(_title(tester), 'Lumen');
      expect(hook.phases, [_start]);
      await tester.pump();
      expect(_title(tester), 'Ember Coast');
      await _toRest(tester, hook);
      expect(hook.phases, [_start, _fadeEnd, _settled]);
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(label: 'Ember Coast, 1 of 2'),
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      handle.dispose();
    });

    testWidgets(
      'new slides that replace both slides mid-fade peak at two backdrop decodes, not three, and leave no stale decode',
      (tester) async {
        // Ruling 3C-61. The current slide, mid-fade, is gone: the fade goes
        // to its end, as for a page, and the change to the new first slide
        // follows its settle.
        final handle = tester.ensureSemantics();
        final slides = _slides(4);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        final list = ValueNotifier<List<NfHeroSlide>>([slides[0], slides[1]]);
        addTearDown(list.dispose);
        await pumpKit(
          tester,
          _top(_reader(_fed(list, onOpen: (_) {}))),
          around: _scope(cache),
        );
        await settle(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
        _perform(tester, SemanticsAction.increase);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _frame(tester, decodes, const Duration(milliseconds: 200));
        expect(decodes.tracked, [0, 1]);
        list.value = [slides[2], slides[3]];
        await _frame(tester, decodes);
        // The fade's end comes in the frame of the new slides, with no time
        // passing, as for a page.
        expect(hook.phases, [_start, _fadeEnd]);
        await _toRest(tester, hook, decodes);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(_title(tester), 'Night Tide');
        expect(decodes.tracked, [2]);
        expect(decodes.most, 2);
        expect(hook.count(_settled), 2);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        handle.dispose();
      },
    );

    testWidgets('fewer slides arriving mid-fade leave no frame after settled', (
      tester,
    ) async {
      // 3C-9's M5, which the new-slides path replaces.
      final handle = tester.ensureSemantics();
      final slides = _slides(4, art: false);
      final hook = _Hook(tester);
      final list = ValueNotifier<List<NfHeroSlide>>(slides);
      addTearDown(list.dispose);
      await pumpKit(tester, _top(_reader(_fed(list, onOpen: (_) {}))));
      // One slide fewer, the incoming one kept.
      _perform(tester, SemanticsAction.increase);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      list.value = [slides[0], slides[1], slides[3]];
      await _until(tester, hook, _settled);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.delayed(artworkReleaseDelay + _aFrame);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_title(tester), 'Lumen');
      // Two fewer, the incoming one gone: settled, then the change to the
      // first, and nothing after its settled.
      hook.clear();
      _perform(tester, SemanticsAction.increase);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      list.value = [slides[0]];
      await _toRest(tester, hook);
      expect(hook.phases, [
        _start,
        _fadeEnd,
        _settled,
        _start,
        _fadeEnd,
        _settled,
      ]);
      expect(_title(tester), 'Glass Harbor');
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.delayed(artworkReleaseDelay + _aFrame);
      expect(tester.binding.hasScheduledFrame, isFalse);
      handle.dispose();
    });

    testWidgets(
      'a slide asked for during a change, and new slides before its change starts: it goes to that slide by its key, and to none when it is gone',
      (tester) async {
        // Beyond the brief's list: a page during a fade leaves an index to go
        // to, which new slides must not leave pointing at another slide, or
        // past their end.
        final handle = tester.ensureSemantics();
        final slides = _slides(4, art: false);
        final hook = _Hook(tester);
        final list = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(list.dispose);
        await pumpKit(tester, _top(_reader(_fed(list, onOpen: (_) {}))));
        // Forward, and during the fade forward again: the fade ends, and the
        // change to Night Tide waits for this one's settle.
        _perform(tester, SemanticsAction.increase);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        _perform(tester, SemanticsAction.increase);
        expect(hook.phases, [_start, _fadeEnd]);
        // New slides before the settle frame: Night Tide is first now.
        list.value = [slides[2], slides[1], slides[0]];
        await _toRest(tester, hook);
        expect(_title(tester), 'Night Tide');
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Night Tide, 1 of 3'),
        );
        // The asked slide gone, its index past the new end: the hero stays on
        // the slide it went to.
        hook.clear();
        list.value = slides;
        await _toRest(tester, hook);
        _perform(tester, SemanticsAction.decrease);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        _perform(tester, SemanticsAction.increase);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        // Asks for Ember Coast, the fourth.
        _perform(tester, SemanticsAction.increase);
        list.value = [slides[2], slides[1]];
        await _toRest(tester, hook);
        expect(tester.takeException(), isNull);
        expect(_title(tester), 'Night Tide');
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Night Tide, 1 of 2'),
        );
        handle.dispose();
      },
    );

    testWidgets(
      "a change's start gives its slot the asked slide, whose key new slides keep it by, though the slot held another slide's picture",
      (tester) async {
        // Ruling 3C-61: `_start`'s key step. The third slide shares the
        // first's picture; at the change to the second, the slot it left
        // keeps that picture for the third, the next.
        final handle = tester.ensureSemantics();
        const echo = NfHeroSlide(
          key: 'echo',
          title: 'Echo',
          backdropUrl: 'https://img.example/backdrop-0.png',
          backdropHeaders: {'Referer': 'https://nimbus.example/0'},
        );
        final slides = [_slide(0), _slide(1), echo];
        final cache = NeverAnsweringCacheManager();
        final hook = _Hook(tester);
        final list = ValueNotifier<List<NfHeroSlide>>(slides);
        addTearDown(list.dispose);
        await pumpKit(
          tester,
          _top(_reader(_fed(list, onOpen: (_) {}))),
          around: _scope(cache),
        );
        _perform(tester, SemanticsAction.increase);
        await _toRest(tester, hook);
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b(0)));
        // Back to the first: the slot shows its picture already, so the change
        // starts at once, and the slot takes the first slide, its key and all.
        _perform(tester, SemanticsAction.decrease);
        await tester.pump();
        expect(_title(tester), 'Glass Harbor');
        await _toRest(tester, hook);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Glass Harbor, 1 of 3'),
        );
        // New slides keep it by that key, not the third's.
        list.value = [_slide(1), _slide(0), echo];
        await tester.pump();
        expect(_title(tester), 'Glass Harbor');
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Glass Harbor, 2 of 3'),
        );
        handle.dispose();
      },
    );
  });

  group('the queue and the toggle', () {
    testWidgets(
      "on a large window the queue shows nfCaps(queueLabel) and '1 of 7' over the next four thumbnails and their titles, redrawn only at a change's start",
      (tester) async {
        final slides = _slides(7);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides, queueLabel: _queueLabel)),
          preset: FormFactorPreset.desktop,
          around: _scope(NeverAnsweringCacheManager()),
        );
        expect(_queue, findsOneWidget);
        final type = NfType.forDevice(DeviceClass.desktop);
        final label = tester.widget<Text>(
          find.descendant(
            of: _queue,
            matching: find.text('UP NEXT IN TRENDING'),
          ),
        );
        expect(
          label.style,
          // As the line over the title: text-1, tracked by 0.14 em.
          type.caption.copyWith(
            fontWeight: FontWeight.w600,
            color: _text1,
            letterSpacing: .14 * 13,
          ),
        );
        expect(label.semanticsLabel, _queueLabel);
        final thumbs = tester.widgetList<NfArtwork>(
          find.descendant(of: _queue, matching: find.byType(NfArtwork)),
        );
        expect(
          [
            for (final t in thumbs)
              (t.url, t.kind, t.width, t.height, t.headers, t.fallbackTitle),
          ],
          [
            for (final i in [1, 2, 3, 4])
              (_b(i), ArtworkKind.backdrop, 136.0, 77.0, _bh(i), _titles[i]),
          ],
        );
        final position = find.descendant(
          of: _queue,
          matching: find.text('1 of 7'),
        );
        // As strong as the words before it.
        expect(
          tester.widget<Text>(position).style,
          type.caption.copyWith(
            fontWeight: FontWeight.w600,
            color: _text1,
            // Its spaces are 2 dp wider than the font's own, so that they show.
            wordSpacing: 1 / 6 * 13,
          ),
        );
        // At the art's bottom end, as far in as the words are at its start and
        // as far up as the dashes; 12 dp between two, 8 to a title.
        final art = tester.getRect(_art);
        final queue = tester.getRect(_queue);
        expect(queue.right, art.right - 48);
        expect(queue.bottom, art.bottom - 40);
        expect(queue.width, 4 * 136 + 3 * 12);
        expect(tester.getRect(_thumb(3)).right, queue.right);
        expect(
          tester.getRect(_thumb(1)).left - tester.getRect(_thumb(0)).right,
          12,
        );
        final title = find.descendant(
          of: _thumbControl(0),
          matching: find.text('Lumen'),
        );
        expect(
          tester.widget<Text>(title.last).style,
          type.label.copyWith(color: _text1),
        );
        expect(
          tester.getRect(title.last).top - tester.getRect(_thumb(0)).bottom,
          8,
        );
        expect(tester.getRect(title.last).bottom, queue.bottom);
        // A page: redrawn at the change's start, and not after.
        await press(tester, 'D');
        expectFocus('hero.art');
        await _send(tester, _right);
        expect(hook.phases, [_start]);
        expect(_queueState(tester).position, '1 of 7', reason: 'not yet built');
        await tester.pump();
        _expectQueue(tester, [_b(2), _b(3), _b(4), _b(5)], '2 of 7');
        await _until(tester, hook, _fadeEnd);
        await _toRest(tester, hook);
        _expectQueue(tester, [_b(2), _b(3), _b(4), _b(5)], '2 of 7');
        // It shows no seconds: nothing asks for a frame at rest.
        await tester.binding.delayed(const Duration(seconds: 3));
        expect(tester.binding.hasScheduledFrame, isFalse);
        // After the last slide come the first ones.
        await pumpKit(
          tester,
          _top(_hero(slides, initialSlide: 5, queueLabel: _queueLabel)),
          preset: FormFactorPreset.desktop,
          around: _scope(NeverAnsweringCacheManager()),
        );
        _expectQueue(tester, [_b(6), _b(0), _b(1), _b(2)], '6 of 7');
        // Off large windows there is none, its label given or not.
        for (final preset in const [
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            _top(_hero(slides, queueLabel: _queueLabel)),
            preset: preset,
            around: _scope(NeverAnsweringCacheManager()),
          );
          expect(_queue, findsNothing, reason: preset.name);
        }
      },
    );

    testWidgets(
      'a thumbnail pages to its slide, and the thumbnails that left are evicted',
      (tester) async {
        final slides = _slides(7);
        final cache = await _decodable(tester, slides);
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_reader(_hero(slides, queueLabel: _queueLabel))),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await settle(tester);
        final thumbs = [for (final s in slides) _thumbKey(tester, cache, s)];
        expect(
          [for (final key in thumbs) _tracked(key)],
          [false, true, true, true, true, false, false],
        );
        // The third thumbnail is the fourth slide. A tap on its title is its
        // tap too, and not the art's, which would open the slide that shows.
        await tester.tapAt(
          tester.getRect(_thumbControl(2)).bottomCenter - const Offset(0, 4),
        );
        await tester.pump();
        await tester.pump();
        expect(_title(tester), 'Ember Coast');
        _expectQueue(tester, [_b(4), _b(5), _b(6), _b(0)], '4 of 7');
        // The thumbnails that left, the fourth slide's among them, are
        // evicted after the change's first frame.
        expect(
          [for (final key in thumbs.sublist(1, 4)) _tracked(key)],
          [false, false, false],
        );
        await settle(tester);
        await _toRest(tester, hook);
        expect(
          [for (final key in thumbs) _tracked(key)],
          [true, false, false, false, true, true, true],
        );
      },
    );

    testWidgets(
      'the queue asks for and keeps the pictures it draws and no other: three at 1200 dp, and in a window dragged narrower those that left are evicted',
      (tester) async {
        final slides = _slides(7);
        final cache = await _decodable(tester, slides);
        Future<List<int>> tracked(double width) async {
          tester.view.physicalSize = Size(width, 900);
          await tester.pump();
          await settle(tester);
          return [
            for (final (i, slide) in slides.indexed)
              if (_tracked(_thumbKey(tester, cache, slide))) i,
          ];
        }

        await pumpKit(
          tester,
          _top(_reader(_hero(slides, queueLabel: _queueLabel))),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        expect(await tracked(1440), [1, 2, 3, 4]);
        expect(await tracked(1200), [1, 2, 3]);
        // Below a large window there is no queue.
        expect(await tracked(1100), isEmpty);
        expect(_queue, findsNothing);
        expect(cache.requestedUrls.toSet(), {
          for (var i = 0; i < 5; i++) _b(i),
        });
      },
    );

    testWidgets('a hero that starts paused holds still until its toggle, which '
        'shows play, is pressed; each press is told', (tester) async {
      final hook = _Hook(tester);
      final told = <bool>[];
      await pumpKit(
        tester,
        _top(
          _hero(
            _slides(3, art: false),
            initiallyPaused: true,
            onPausedChanged: told.add,
            pauseLabel: _pauseLabel,
            playLabel: _playLabel,
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(tester.widget<NfIconButton>(_toggle).tooltip, _playLabel);
      await _pass(tester, const Duration(seconds: 12));
      expect(hook.count(_start), 0);
      expect(told, isEmpty);

      await tester.tap(_toggle);
      await tester.pump();
      expect(told, [false]);
      expect(tester.widget<NfIconButton>(_toggle).tooltip, _pauseLabel);
      await _pass(tester, _justShort);
      expect(hook.count(_start), 0);
      await _pass(tester, _justPast);
      expect(hook.count(_start), 1);
      await settle(tester);
      await tester.tap(_toggle);
      expect(told, [false, true]);
    });

    testWidgets(
      'the pause toggle holds rotation until pressed again, its tooltip naming what a press does; it is absent under Reduce Motion, on a TV and on a one-slide hero',
      (tester) async {
        // M20.
        final hook = _Hook(tester);
        final slides = _slides(3, art: false);
        await pumpKit(
          tester,
          _top(_hero(slides, pauseLabel: _pauseLabel, playLabel: _playLabel)),
          preset: FormFactorPreset.desktop,
        );
        NfIconButton toggle() => tester.widget<NfIconButton>(_toggle);
        expect(
          [
            toggle().icon,
            toggle().tooltip,
            toggle().style,
            toggle().size,
            toggle().stopId,
          ],
          [
            NfIcons.pause,
            _pauseLabel,
            NfIconButtonStyle.floating,
            NfButtonSize.s,
            'hero.pause',
          ],
        );
        await tester.tap(_toggle);
        await tester.pump();
        expect([toggle().icon, toggle().tooltip], [NfIcons.play, _playLabel]);
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: "a person's pause");
        // A pointer, focus and keys elsewhere end nothing: only a press does.
        await tester.tapAt(const Offset(4, 896));
        await _pass(tester, const Duration(seconds: 6));
        expect(hook.count(_start), 0);
        await tester.tap(_toggle);
        await tester.pump();
        expect([toggle().icon, toggle().tooltip], [NfIcons.pause, _pauseLabel]);
        await _pass(tester, _justShort);
        expect(hook.count(_start), 0);
        await _pass(tester, _justPast);
        expect(hook.count(_start), 1);

        // Absent under Reduce Motion, on a TV, with a label missing and on a
        // one-slide hero. Phones and tablets have it too (plan 7C, R7:
        // nf_hero_touch_pause_test.dart).
        for (final (why, preset, reduce, heroSlides, pause) in [
          (
            'Reduce Motion',
            FormFactorPreset.desktop,
            true,
            slides,
            _pauseLabel,
          ),
          ('tv', FormFactorPreset.tv, false, slides, _pauseLabel),
          ('no pause label', FormFactorPreset.desktop, false, slides, null),
          (
            'one slide',
            FormFactorPreset.desktop,
            false,
            [slides[0]],
            _pauseLabel,
          ),
        ]) {
          await pumpKit(
            tester,
            _top(_hero(heroSlides, pauseLabel: pause, playLabel: _playLabel)),
            preset: preset,
            reduceMotion: reduce,
          );
          expect(_toggle, findsNothing, reason: why);
        }
      },
    );

    testWidgets(
      "under a screen reader the toggle is absent, with no stop, the words where they were, and a person's pause keeps its state",
      (tester) async {
        // Ruling 3C-62, m4: a screen reader holds the rotation already, as
        // Reduce Motion does.
        final hook = _Hook(tester);
        final slides = _slides(3, art: false);
        final reader = ValueNotifier(true);
        addTearDown(reader.dispose);
        final tickers = ValueNotifier(true);
        addTearDown(tickers.dispose);
        await pumpKit(
          tester,
          _top(
            _flips(
              tickers,
              reader,
              _hero(slides, pauseLabel: _pauseLabel, playLabel: _playLabel),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final pauseStop = find.byWidgetPredicate(
          (w) => w is FocusStop && w.id == 'hero.pause',
        );
        double lift() =>
            tester.getRect(_art).bottom - tester.getRect(_content).bottom;
        expect(_toggle, findsNothing);
        expect(pauseStop, findsNothing);
        expect(lift(), 64);
        // No screen reader: the toggle, beside the dashes. A person pauses.
        reader.value = false;
        await tester.pump();
        expect(_toggle, findsOneWidget);
        expect(pauseStop, findsOneWidget);
        expect(lift(), 64);
        await tester.tap(_toggle);
        await tester.pump();
        expect(tester.widget<NfIconButton>(_toggle).icon, NfIcons.play);
        // A screen reader again: gone, and the content stays where it was.
        reader.value = true;
        await tester.pump();
        expect(_toggle, findsNothing);
        expect(pauseStop, findsNothing);
        expect(lift(), 64);
        // Its end: the person's pause still holds, and the toggle says so.
        reader.value = false;
        await tester.pump();
        expect(tester.widget<NfIconButton>(_toggle).icon, NfIcons.play);
        await _pass(tester, const Duration(seconds: 12));
        expect(hook.count(_start), 0, reason: "the person's pause");
      },
    );

    testWidgets('a one-slide hero given a queueLabel draws no queue', (
      tester,
    ) async {
      // Ruling 3C-62, m5: nothing comes next. The toggle and the dashes skip
      // a one-slide hero too.
      await pumpKit(
        tester,
        _top(_hero(_slides(1), queueLabel: _queueLabel)),
        preset: FormFactorPreset.desktop,
        around: _scope(NeverAnsweringCacheManager()),
      );
      expect(_queue, findsNothing);
      expect(find.text('UP NEXT IN TRENDING'), findsNothing);
      expect(find.text('1 of 1'), findsNothing);
      // Two slides draw it.
      await pumpKit(
        tester,
        _top(_hero(_slides(2), queueLabel: _queueLabel)),
        preset: FormFactorPreset.desktop,
        around: _scope(NeverAnsweringCacheManager()),
      );
      _expectQueue(tester, [_b(1)], '1 of 2');
    });

    testWidgets(
      "on a large window the toggle's 32 dp disc is centred on the dashes and moves nothing, whatever Reduce Motion says, in LTR and in RTL",
      (tester) async {
        // Plan 3S, Task 3S-1a: the dashes are the last line, 40 dp up and 4
        // high, and the buttons end 20 over them, with a toggle or without.
        final slides = _slides(3, art: false);
        for (final direction in TextDirection.values) {
          for (final reduce in [false, true]) {
            final why = '${direction.name} Reduce Motion $reduce';
            await pumpKit(
              tester,
              _top(
                _hero(slides, pauseLabel: _pauseLabel, playLabel: _playLabel),
              ),
              preset: FormFactorPreset.desktop,
              direction: direction,
              reduceMotion: reduce,
            );
            final art = tester.getRect(_art);
            final dashes = tester.getRect(_dashes);
            expect(
              tester.getRect(_content).bottom,
              art.bottom - 64,
              reason: why,
            );
            expect(dashes.center.dy, art.bottom - 42, reason: why);
            if (reduce) {
              expect(_toggle, findsNothing, reason: why);
              continue;
            }
            final toggle = tester.getRect(_toggle);
            // A whole touch target round the disc (plan 7C, R7).
            expect(toggle.size, const Size(48, 48), reason: why);
            final disc = tester.getRect(
              find.descendant(
                of: _toggle,
                matching: find.byKey(const ValueKey<String>('nf.surface')),
              ),
            );
            expect(disc.size, const Size(32, 32), reason: why);
            expect(disc.center, toggle.center, reason: why);
            expect(toggle.center.dy, dashes.center.dy, reason: why);
            // After the dashes.
            if (direction == TextDirection.ltr) {
              expect(toggle.left, greaterThan(dashes.right), reason: why);
            } else {
              expect(toggle.right, lessThan(dashes.left), reason: why);
            }
          }
        }
        await pumpKit(
          tester,
          _top(_hero(slides)),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getRect(_content).bottom,
          tester.getRect(_art).bottom - 64,
        );
      },
    );

    testWidgets(
      "the queue sits at the art's bottom end, the left in RTL, with the toggle's 40 dp disc at its heading's end, over the last thumbnail's; it moves nothing under Reduce Motion",
      (tester) async {
        // Plan 3S, decision 7.
        for (final direction in TextDirection.values) {
          final rtl = direction == TextDirection.rtl;
          Future<Rect> queueWith({required bool reduceMotion}) async {
            await pumpKit(
              tester,
              _top(
                _hero(
                  _slides(7),
                  queueLabel: _queueLabel,
                  pauseLabel: _pauseLabel,
                  playLabel: _playLabel,
                ),
              ),
              preset: FormFactorPreset.desktop,
              direction: direction,
              reduceMotion: reduceMotion,
              around: _scope(NeverAnsweringCacheManager()),
            );
            return tester.getRect(_queue);
          }

          final art = tester.getRect;
          final still = await queueWith(reduceMotion: true);
          expect(_toggle, findsNothing, reason: direction.name);
          final label = find.descendant(
            of: _queue,
            matching: find.text('UP NEXT IN TRENDING'),
          );
          final labelStill = tester.getRect(label);
          final queue = await queueWith(reduceMotion: false);
          expect(queue, still, reason: direction.name);
          expect(tester.getRect(label), labelStill, reason: direction.name);
          expect(
            rtl ? queue.left : queue.right,
            rtl ? art(_art).left + 48 : art(_art).right - 48,
            reason: direction.name,
          );
          // The dashes start on the gutter at the start edge.
          expect(
            rtl ? tester.getRect(_dashes).right : tester.getRect(_dashes).left,
            rtl ? art(_art).right - 48 : art(_art).left + 48,
            reason: direction.name,
          );
          // A target of 48 dp, whose disc ends with the last thumbnail, 12 dp
          // over it.
          final toggle = tester.getRect(_toggle);
          expect(toggle.size, const Size(48, 48), reason: direction.name);
          expect(
            tester.widget<NfIconButton>(_toggle).size,
            NfButtonSize.m,
            reason: direction.name,
          );
          final last = tester.getRect(_thumb(3));
          expect(
            rtl ? toggle.left + 4 : toggle.right - 4,
            rtl ? last.left : last.right,
            reason: direction.name,
          );
          expect(last.top - (toggle.bottom - 4), 12, reason: direction.name);
          expect(
            toggle.center.dy,
            tester.getRect(label).center.dy,
            reason: direction.name,
          );
        }
      },
    );

    testWidgets(
      "the queue golden's specimen draws on desktop, in both directions, loading",
      (tester) async {
        for (final direction in TextDirection.values) {
          final shot = await pumpSpecimen(
            tester,
            const _QueueSpecimen(),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: direction.name);
          final size = tester.getSize(shot);
          expect(size.width, lessThanOrEqualTo(1440), reason: direction.name);
          expect(size.height, lessThanOrEqualTo(900), reason: direction.name);
          expect(_queue, findsOneWidget);
          expect(
            find.byWidgetPredicate(
              (w) => w is NfIconButton && w.stopId == 'specimen.pause',
            ),
            findsOneWidget,
          );
          for (var k = 0; k < 4; k++) {
            expect(
              tester.renderObject(_thumb(k)),
              paints..something(surfaceAt(1)),
              reason: '${direction.name} thumbnail $k',
            );
          }
        }
      },
    );
  });

  group("the band's keys with the queue and the toggle", () {
    // Ruling 3C-62, m1: on a large window, the queue and the toggle in the
    // band's keys. The 3C-9 rules hold everywhere else.
    testWidgets(
      'Tab goes through the art, the actions in order, previous, next, the toggle, then the thumbnails, and Shift+Tab back, with the queue and without, in LTR and in RTL',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final queue in [true, false]) {
            final why = '${direction.name}, queue $queue';
            final order = [
              'hero.art',
              'hero.play',
              'hero.info',
              'hero.previous',
              'hero.next',
              'hero.pause',
              if (queue)
                for (var k = 0; k < 4; k++) 'hero.queue.$k',
              'row.below',
            ];
            await _pumpBand(tester, direction: direction, queue: queue);
            await press(tester, 'D');
            expectFocus('hero.art');
            final forward = [focusedStopId()];
            for (var i = 1; i < order.length; i++) {
              await _tab(tester);
              forward.add(focusedStopId());
            }
            expect(forward, order, reason: why);
            // Back, from the row under the hero: into the band at its last
            // part.
            final back = [focusedStopId()];
            for (var i = 1; i < order.length; i++) {
              await _tab(tester, back: true);
              back.add(focusedStopId());
            }
            expect(back, order.reversed, reason: why);
          }
        }
      },
    );

    testWidgets(
      'without a queue Down from any action focuses the toggle; Down from it leaves the band; Up returns to the action focused last, or the first; the start direction goes over next and previous to the last action; in LTR and in RTL',
      (tester) async {
        for (final direction in TextDirection.values) {
          final end = direction == TextDirection.ltr ? 'R' : 'L';
          final start = direction == TextDirection.ltr ? 'L' : 'R';
          await _pumpBand(tester, direction: direction, queue: false);
          await press(tester, 'D D');
          expectFocus('hero.play');
          await press(tester, 'D');
          expectFocus('hero.pause');
          await press(tester, 'U');
          expectFocus('hero.play');
          // The end direction stops at the last action.
          await press(tester, '$end $end');
          expectFocus('hero.info');
          await press(tester, 'D');
          expectFocus('hero.pause');
          // The action focused last, and nothing beyond the toggle.
          await press(tester, 'U');
          expectFocus('hero.info');
          await press(tester, 'D $end');
          expectFocus('hero.pause');
          await press(tester, start);
          expectFocus('hero.next');
          await press(tester, start);
          expectFocus('hero.previous');
          await press(tester, start);
          expectFocus('hero.info');
          // Down from the toggle leaves the band for the row under it.
          await press(tester, 'D D');
          expectFocus('row.below');

          // No action focused yet: Up lands on the first.
          await _pumpBand(tester, direction: direction, queue: false);
          await _focusStop(tester, 'hero.pause');
          expectFocus('hero.pause');
          await press(tester, 'U');
          expectFocus('hero.play');
          // From previous and next too, and Down leaves the band.
          for (final disc in ['hero.previous', 'hero.next']) {
            await _focusStop(tester, disc);
            await press(tester, 'U');
            expectFocus('hero.play');
            await _focusStop(tester, disc);
            await press(tester, 'D');
            expectFocus('row.below');
          }
        }
        // Where the toggle does not show, under Reduce Motion, Down from an
        // action is previous's.
        await _pumpBand(tester, queue: false, reduceMotion: true);
        expect(_toggle, findsNothing);
        await press(tester, 'D D D');
        expectFocus('hero.previous');
        await press(tester, 'D');
        expectFocus('row.below');
      },
    );

    testWidgets(
      'with the queue Down from an action leaves the band; the end direction from the last action focuses the first thumbnail, and the start direction from that one the last action; the queue is walked along, Up from it is the toggle and then the art; in LTR and in RTL',
      (tester) async {
        // Plan 3S, Task 3S-3: the queue is a row, with the toggle over its end.
        for (final direction in TextDirection.values) {
          final ltr = direction == TextDirection.ltr;
          final end = ltr ? 'R' : 'L';
          final start = ltr ? 'L' : 'R';
          await _pumpBand(tester, direction: direction);
          await press(tester, 'D D');
          expectFocus('hero.play');
          await press(tester, 'D');
          expectFocus('row.below');
          await press(tester, 'U');
          expectFocus('hero.play');
          // Along the row first, then to the queue, and along that to its end.
          await press(tester, '$end $end');
          expectFocus('hero.queue.0');
          await press(tester, start);
          expectFocus('hero.info');
          await press(tester, '$end $end $end $end $end');
          expectFocus('hero.queue.3');
          await press(tester, start);
          expectFocus('hero.queue.2');
          // The toggle is over them, and leads back to the one focused last.
          await press(tester, 'U');
          expectFocus('hero.pause');
          await press(tester, 'D');
          expectFocus('hero.queue.2');
          await press(tester, 'U $end');
          expectFocus('hero.pause');
          await press(tester, 'U');
          expectFocus('hero.art');
          await _focusStop(tester, 'hero.info');
          // Down from a thumbnail leaves the band.
          await press(tester, '$end D');
          expectFocus('row.below');
          // No thumbnail focused yet: Down from the toggle is the one under it.
          await _pumpBand(tester, direction: direction);
          await _focusStop(tester, 'hero.pause');
          await press(tester, 'D');
          expectFocus('hero.queue.3');
        }
        // With no toggle over them, Up from a thumbnail is next's.
        await _pumpBand(tester, reduceMotion: true);
        await _focusStop(tester, 'hero.queue.1');
        await press(tester, 'U');
        expectFocus('hero.next');
      },
    );

    testWidgets(
      'over the queue the start and end directions walk previous, next and the toggle, from the last action and no further than the toggle; Up from each focuses the art, and Down the thumbnail focused last, or the one under them; in LTR and in RTL',
      (tester) async {
        for (final direction in TextDirection.values) {
          final ltr = direction == TextDirection.ltr;
          final end = ltr ? 'R' : 'L';
          final start = ltr ? 'L' : 'R';
          const discs = ['hero.previous', 'hero.next', 'hero.pause'];
          await _pumpBand(tester, direction: direction);
          await _focusStop(tester, discs.first);
          for (final disc in discs) {
            expectFocus(disc);
            await press(tester, end);
          }
          for (final disc in discs.reversed) {
            expectFocus(disc);
            await press(tester, start);
          }
          expectFocus('hero.info');
          for (final disc in discs) {
            await _focusStop(tester, disc);
            await press(tester, 'U');
            expectFocus('hero.art');
            await _focusStop(tester, disc);
            await press(tester, 'D');
            expectFocus('hero.queue.3');
          }
          await _focusStop(tester, 'hero.queue.1');
          await _focusStop(tester, discs.first);
          await press(tester, 'D');
          expectFocus('hero.queue.1');
        }
      },
    );

    testWidgets(
      'Down from the page\'s header lands on the art, and from every stop of the hero Down reaches the row under it and Up the header, with the queue and without, in LTR and in RTL',
      (tester) async {
        // Off a TV: a keyboard gets through the hero whichever part it is on.
        for (final direction in TextDirection.values) {
          for (final queue in [true, false]) {
            Future<void> pump() => _pumpBand(
              tester,
              direction: direction,
              queue: queue,
              header: true,
            );
            await pump();
            await _focusStop(tester, 'header.above');
            await press(tester, 'D');
            expectFocus('hero.art');
            for (final part in [
              'art',
              'play',
              'info',
              'previous',
              'next',
              'pause',
              if (queue) ...['queue.0', 'queue.3'],
            ]) {
              for (final (key, to) in [
                ('D', 'row.below'),
                ('U', 'header.above'),
              ]) {
                await pump();
                await _focusStop(tester, 'hero.$part');
                final way = <String?>[focusedStopId()];
                while (way.last != to && way.length < 6) {
                  await press(tester, key);
                  way.add(focusedStopId());
                }
                expect(
                  way.last,
                  to,
                  reason: '${direction.name}, queue $queue: $way',
                );
              }
            }
          }
        }
      },
    );

    testWidgets(
      'on a large window with none of them, the keys are as before, in LTR and in RTL',
      (tester) async {
        for (final direction in TextDirection.values) {
          final end = direction == TextDirection.ltr ? 'R' : 'L';
          await _pumpBand(tester, direction: direction, labels: false);
          expect(_queue, findsNothing);
          expect(_toggle, findsNothing);
          await press(tester, 'D D');
          expectFocus('hero.play');
          // The end direction stops at the last action.
          await press(tester, '$end $end');
          expectFocus('hero.info');
          // Down leaves the band.
          await press(tester, 'D');
          expectFocus('row.below');
          // Tab: the art, the actions, then the row under the hero.
          await press(tester, 'U U');
          expectFocus('hero.art');
          final forward = [focusedStopId()];
          for (var i = 0; i < 3; i++) {
            await _tab(tester);
            forward.add(focusedStopId());
          }
          expect(forward, [
            'hero.art',
            'hero.play',
            'hero.info',
            'row.below',
          ], reason: direction.name);
        }
      },
    );

    testWidgets(
      'a TV\'s hero shows no previous, next, queue or toggle, its labels given: Down and Tab leave its one stop for the row under it, in LTR and in RTL',
      (tester) async {
        for (final direction in TextDirection.values) {
          await _pumpBand(
            tester,
            direction: direction,
            preset: FormFactorPreset.tv,
          );
          expect(_queue, findsNothing);
          expect(find.byType(NfIconButton), findsNothing);
          // A TV's hero lays its frame out in a LayoutBuilder, so its stop
          // registers after the row's: a key shows focus, and the art is
          // focused by its id.
          await press(tester, 'D');
          await _focusStop(tester, 'hero.art');
          await press(tester, 'D');
          expectFocus('row.below');
          await press(tester, 'U');
          expectFocus('hero.art');
          await _tab(tester);
          expectFocus('row.below');
          await _tab(tester, back: true);
          expectFocus('hero.art');
        }
      },
    );
  });

  // Seven slides, the first showing, with previous, next, the queue and the
  // toggle; the
  // backdrops and thumbnails loading.
  kitGolden(
    'nf_hero_queue',
    () => const _QueueSpecimen(),
    presets: const [FormFactorPreset.desktop],
  );
}

const Color _text1 = Color(0xFFF5F5F5);
const Color _accent = Color(0xFFE6E6E6);
const Color _otherDash = Color.from(alpha: .65, red: 1, green: 1, blue: 1);

/// The colour of the [i]th dash.
Color? _dashColor(WidgetTester tester, int i) =>
    ((tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byKey(ValueKey<String>('nf.hero.dash.$i')),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration)
            as BoxDecoration)
        .color;

/// The fake clock's time.
DateTime _now(WidgetTester tester) => tester.binding.clock.now();

/// What `NfHero.transitionHook` reports, in order, with the fake clock's time
/// of each.
final class _Hook {
  _Hook(WidgetTester tester) {
    NfHero.transitionHook = (phase) {
      phases.add(phase);
      times.add(_now(tester));
    };
    addTearDown(() => NfHero.transitionHook = null);
  }

  final List<NfHeroTransitionPhase> phases = [];
  final List<DateTime> times = [];

  int count(NfHeroTransitionPhase phase) =>
      phases.where((p) => p == phase).length;

  List<DateTime> timesOf(NfHeroTransitionPhase phase) => [
    for (final (i, p) in phases.indexed)
      if (p == phase) times[i],
  ];

  /// Whether a change has started and not settled.
  bool get changing => count(_start) > count(_settled);

  void clear() {
    phases.clear();
    times.clear();
  }
}

/// Lets [total] of fake time go by: 16 ms frames while a frame is asked for,
/// else up to a second at a time. A timer ends at its own time inside a step.
Future<void> _pass(WidgetTester tester, Duration total) async {
  var left = total;
  while (left > Duration.zero) {
    final step = tester.binding.hasScheduledFrame
        ? _aFrame
        : const Duration(seconds: 1);
    final take = step < left ? step : left;
    await tester.pump(take);
    left -= take;
  }
}

/// Lets [total] of fake time go by in 16 ms frames, so a change that starts
/// inside it draws its frames at their own times.
Future<void> _frames(WidgetTester tester, Duration total) async {
  var left = total;
  while (left > Duration.zero) {
    final take = _aFrame < left ? _aFrame : left;
    await tester.pump(take);
    left -= take;
  }
}

/// Draws 16 ms frames until the hook reports [phase] once more than it has,
/// for at most 2 s.
Future<void> _until(
  WidgetTester tester,
  _Hook hook,
  NfHeroTransitionPhase phase, [
  _Decodes? decodes,
]) async {
  final before = hook.count(phase);
  for (var i = 0; i < 125 && hook.count(phase) == before; i++) {
    await tester.pump(_aFrame);
    decodes?.note();
  }
  expect(hook.count(phase), before + 1, reason: 'no $phase was reported');
}

/// Lets fake time go by, in 16 ms frames, until the hook reports [phase] once
/// more than it has, for at most 7 s: a dwell and a change. [each] runs after
/// every frame.
Future<void> _passUntil(
  WidgetTester tester,
  _Hook hook,
  NfHeroTransitionPhase phase, {
  void Function()? each,
}) async {
  final before = hook.count(phase);
  for (var i = 0; i < 440 && hook.count(phase) == before; i++) {
    await tester.pump(_aFrame);
    each?.call();
  }
  expect(hook.count(phase), before + 1, reason: 'no $phase was reported');
}

/// Draws 16 ms frames while a change is in progress or a frame is asked for,
/// for at most 2 s.
Future<void> _toRest(
  WidgetTester tester,
  _Hook hook, [
  _Decodes? decodes,
]) async {
  for (
    var i = 0;
    i < 125 && (hook.changing || tester.binding.hasScheduledFrame);
    i++
  ) {
    await tester.pump(_aFrame);
    decodes?.note();
  }
  expect(hook.changing, isFalse, reason: 'a change has not settled');
}

/// How many frames are drawn, one after another, while one is asked for: at
/// most 10.
Future<int> _framesAskedFor(WidgetTester tester, [_Decodes? decodes]) async {
  var frames = 0;
  while (tester.binding.hasScheduledFrame && frames < 10) {
    await tester.pump();
    decodes?.note();
    frames++;
  }
  return frames;
}

/// Draws a frame [after] from now, and notes the decodes once it is drawn.
Future<void> _frame(
  WidgetTester tester,
  _Decodes decodes, [
  Duration after = Duration.zero,
]) async {
  await tester.pump(after);
  decodes.note();
}

/// A short wait in real time, for what is not waited for otherwise.
const Duration _shortReal = Duration(milliseconds: 300);

/// Lets real time pass, 50 ms a round with a frame after each, until [done]
/// holds, for at most [limit]; no fake time passes. [each] runs after every
/// frame.
Future<void> _realUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration limit = const Duration(seconds: 2),
  void Function()? each,
}) async {
  final clock = Stopwatch()..start();
  while (!done() && clock.elapsed < limit) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    each?.call();
  }
}

/// Lets real time pass for [limit], 50 ms a round with a frame after each,
/// and says whether a frame was asked for in any round, as the round's real
/// time or its frame ended; no fake time passes.
Future<bool> _framesAskedInReal(
  WidgetTester tester, {
  Duration limit = _shortReal,
}) async {
  var asked = false;
  final clock = Stopwatch()..start();
  while (clock.elapsed < limit) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    asked = asked || tester.binding.hasScheduledFrame;
    await tester.pump();
    asked = asked || tester.binding.hasScheduledFrame;
  }
  return asked;
}

/// Lets the artworks' own loads come in after a change has settled: in real
/// time, until every artwork on screen shows its picture and [done] holds;
/// then the frames their fades ask for, noting [decodes] after each (Ruling
/// 3C-62, m3).
Future<void> _loadsIn(
  WidgetTester tester,
  _Decodes decodes, [
  bool Function()? done,
]) async {
  await settle(tester, until: done);
  decodes.note();
  for (var i = 0; i < 125 && tester.binding.hasScheduledFrame; i++) {
    await tester.pump(_aFrame);
    decodes.note();
  }
}

/// Checks what Ruling 3C-40 (R1) asks after a `settled`: once
/// `artworkReleaseDelay` and a frame have passed, no frame is scheduled and
/// [slides]' backdrop decodes are still tracked. A frame drawn then lets
/// nothing go.
Future<void> _heldAfterTheRelease(
  WidgetTester tester,
  _Decodes decodes,
  List<int> slides, {
  required String reason,
}) async {
  await tester.binding.delayed(artworkReleaseDelay + _aFrame);
  expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
  expect(decodes.tracked, slides, reason: reason);
  await _frame(tester, decodes);
  expect(decodes.tracked, slides, reason: reason);
}

/// A cache manager with a small PNG for each backdrop and logo of [slides],
/// which records every request.
Future<FakeArtworkCacheManager> _decodable(
  WidgetTester tester,
  List<NfHeroSlide> slides,
) => cacheFor(
  tester,
  [
    for (final s in slides) ...[
      if (s.backdropUrl != null) s.backdropUrl!,
      if (s.logoUrl != null) s.logoUrl!,
    ],
  ],
  w: 160,
  h: 90,
);

/// Every request [cache] was asked, with its headers.
List<(String, Map<String, String>?)> _asked(FakeArtworkCacheManager cache) => [
  for (final r in cache.requests) (r.url, r.headers),
];

/// The image cache's key of a decode of [url] at [size], made where
/// `NfArtwork` and `precacheArtwork` make it.
Object _keyOf(
  WidgetTester tester,
  BaseCacheManager cache, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  BoxFit fit = BoxFit.cover,
  Map<String, String>? headers,
}) => ArtworkRegistry.keyOf(
  buildArtworkProvider(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: cache,
    devicePixelRatio: tester.view.devicePixelRatio,
    url: url,
    kind: kind,
    size: size,
    fit: fit,
    headers: headers,
  ).image,
)!;

/// The key of [slide]'s backdrop at the hero's art box.
Object _backdropKey(
  WidgetTester tester,
  BaseCacheManager cache,
  NfHeroSlide slide,
) => _keyOf(
  tester,
  cache,
  url: slide.backdropUrl!,
  kind: ArtworkKind.backdrop,
  size: tester.getSize(_art),
  headers: slide.backdropHeaders,
);

/// The keys of [slides]' backdrops at the hero's art box.
List<Object> _backdropKeys(
  WidgetTester tester,
  List<NfHeroSlide> slides,
  BaseCacheManager cache,
) => [for (final s in slides) _backdropKey(tester, cache, s)];

/// The key of [slide]'s logo at the title box, contained.
Object _logoKey(
  WidgetTester tester,
  BaseCacheManager cache,
  NfHeroSlide slide,
) => _keyOf(
  tester,
  cache,
  url: slide.logoUrl!,
  kind: ArtworkKind.logo,
  size: tester.getSize(_titleBox),
  fit: BoxFit.contain,
  headers: slide.logoHeaders,
);

/// The key of [slide]'s queue thumbnail, 160 × 90 dp.
Object _thumbKey(
  WidgetTester tester,
  BaseCacheManager cache,
  NfHeroSlide slide,
) => _keyOf(
  tester,
  cache,
  url: slide.backdropUrl!,
  kind: ArtworkKind.backdrop,
  size: const Size(136, 77),
  headers: slide.backdropHeaders,
);

/// The key of the image cache that slot [i]'s `Image` resolves.
Future<Object> _slotKey(WidgetTester tester, int i) => tester
    .widget<Image>(find.descendant(of: _slot(i), matching: find.byType(Image)))
    .image
    .obtainKey(ImageConfiguration.empty);

/// The key of the image cache that the logo's `Image` resolves.
Future<Object> _logoImageKey(WidgetTester tester) => tester
    .widget<Image>(find.descendant(of: _logos, matching: find.byType(Image)))
    .image
    .obtainKey(ImageConfiguration.empty);

bool _tracked(Object key) => imageCache.statusForKey(key).tracked;

bool _kept(Object key) => imageCache.statusForKey(key).keepAlive;

/// Which slides' backdrop decodes at the hero's box the image cache tracks,
/// and the most it has tracked at once over the frames noted.
final class _Decodes {
  _Decodes(this.keys);

  final List<Object> keys;

  int most = 0;

  List<int> get tracked => [
    for (final (slide, key) in keys.indexed)
      if (_tracked(key)) slide,
  ];

  void note() => most = math.max(most, tracked.length);
}

/// A cache manager whose answer for each URL of [gates] waits for its gate,
/// then is the fake's: the file, or a 404 for a URL with none. The answer is
/// forwarded event by event, never with `yield*`: a forwarded error would not
/// reach an `await for` under the fake clock (`_SlowHost`). Every other URL is
/// answered at once. A request is recorded as it is made.
class _GatedHost extends ScriptedArtworkCacheManager {
  _GatedHost({super.files, required this.gates, this.failFirst = const {}});

  final Map<String, Completer<void>> gates;

  /// URLs whose first answer, once its gate opens, is a 404 whatever file
  /// there is: a host that fails once and serves the file after.
  final Set<String> failFirst;

  final Set<String> _failed = {};

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    final gate = gates[url];
    if (gate == null) return null;
    final fails = failFirst.contains(url) && _failed.add(url);
    final answer = fails
        ? _notFound(url, headers)
        : fakeStream(url, headers: headers);
    return () async* {
      await gate.future;
      await for (final response in answer) {
        yield response;
      }
    }();
  }

  /// A 404 for [url], recorded as the fake records its requests.
  Stream<FileResponse> _notFound(String url, Map<String, String>? headers) {
    requests.add((url: url, headers: headers));
    return Stream<FileResponse>.error(
      HttpExceptionWithStatus(
        404,
        'Invalid statusCode: 404',
        uri: Uri.parse(url),
      ),
    );
  }
}

/// A cache manager that answers as the fake does, but whose host is down for
/// each URL of [dead]: the first request of one fails at once, with a 404,
/// and each one after it fails once [late] opens, as a dead host's does some
/// seconds on (the final review's probe L1). A request is recorded as it is
/// made.
class _DeadHost extends ScriptedArtworkCacheManager {
  _DeadHost({super.files, required this.dead, required this.late});

  final Set<String> dead;
  final Completer<void> late;

  final Set<String> _failed = {};

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    if (!dead.contains(url)) return null;
    requests.add((url: url, headers: headers));
    final error = HttpExceptionWithStatus(
      404,
      'Invalid statusCode: 404',
      uri: Uri.parse(url),
    );
    if (_failed.add(url)) return Stream<FileResponse>.error(error);
    Stream<FileResponse> afterLate() async* {
      await late.future;
      throw error;
    }

    return afterLate();
  }
}

/// A cache manager that answers as the fake does, and notes with each request
/// what [onAsk] says at that moment.
class _NotingHost extends ScriptedArtworkCacheManager {
  _NotingHost({super.files});

  bool Function()? onAsk;

  final List<(String, bool)> noted = [];

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) {
    noted.add((url, onAsk?.call() ?? false));
    return null;
  }
}

/// The queue golden's specimen: its own `NfArtworkScope` over a cache manager
/// that never answers, so the backdrops and the thumbnails show their loading
/// surfaces. Seven slides, the first showing, the queue and the toggle.
class _QueueSpecimen extends StatefulWidget {
  const _QueueSpecimen();

  @override
  State<_QueueSpecimen> createState() => _QueueSpecimenState();
}

class _QueueSpecimenState extends State<_QueueSpecimen> {
  final _cache = NeverAnsweringCacheManager();

  late final List<NfHeroSlide> _seven = _slides(7);

  @override
  Widget build(BuildContext context) => NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: _cache,
    child: NfHero(
      id: 'specimen',
      slides: _seven,
      positionLabel: _position,
      actionsFor: _actions,
      queueLabel: _queueLabel,
      pauseLabel: _pauseLabel,
      playLabel: _playLabel,
      previousLabel: _previousLabel,
      nextLabel: _nextLabel,
    ),
  );
}

import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show RenderAnimatedOpacity, RenderOpacity, RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_provider.dart'
    show buildArtworkProvider;
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/artwork_release.dart'
    show artworkReleaseDelay;
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-9 (Rulings 3C-3, 3C-7, 3C-9, 3C-29 (b), 3C-30, 3C-35 and
// 3C-40), and plan 3S, Task 3S-1b: the hero's slide change, its settle frame,
// paging by key, fling and semantics, the keys of a TV's one stop and the debug
// hook.
//
// The rotation comes with Task 3C-10 (Ruling 3C-35): each test ends within
// 5 s of the hero's mount or its last change, and counts fetches and decodes
// from a baseline taken after mount.

const String _provider = 'Nimbus';
const String _type = 'Movie';

/// Three slides with no art, as a CloudStream hero's are.
const List<NfHeroSlide> _plain = [
  NfHeroSlide(
    key: 'glass-harbor',
    title: 'Glass Harbor',
    provider: _provider,
    type: _type,
  ),
  NfHeroSlide(key: 'lumen', title: 'Lumen', provider: _provider, type: _type),
  NfHeroSlide(
    key: 'night-tide',
    title: 'Night Tide',
    provider: _provider,
    type: _type,
  ),
];

const String _b0 = 'https://img.example/backdrop-0.png';
const String _b1 = 'https://img.example/backdrop-1.png';
const String _b2 = 'https://img.example/backdrop-2.png';
const String _b3 = 'https://img.example/backdrop-3.png';
const Map<String, String> _h0 = {'Referer': 'https://nimbus.example/0'};
const Map<String, String> _h1 = {'Referer': 'https://nimbus.example/1'};
const Map<String, String> _h2 = {'Referer': 'https://nimbus.example/2'};
const Map<String, String> _h3 = {'Referer': 'https://nimbus.example/3'};

const NfHeroSlide _s0 = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  backdropUrl: _b0,
  backdropHeaders: _h0,
  provider: _provider,
  type: _type,
);
const NfHeroSlide _s1 = NfHeroSlide(
  key: 'lumen',
  title: 'Lumen',
  backdropUrl: _b1,
  backdropHeaders: _h1,
  provider: _provider,
  type: _type,
);
const NfHeroSlide _s2 = NfHeroSlide(
  key: 'night-tide',
  title: 'Night Tide',
  backdropUrl: _b2,
  backdropHeaders: _h2,
  provider: _provider,
  type: _type,
);
const NfHeroSlide _s3 = NfHeroSlide(
  key: 'ember-coast',
  title: 'Ember Coast',
  backdropUrl: _b3,
  backdropHeaders: _h3,
  provider: _provider,
  type: _type,
);

/// Another slide with the first slide's backdrop, URL and headers: the same
/// picture, which a slot that shows the first need not let go (Ruling 3C-60,
/// I1).
const NfHeroSlide _echo = NfHeroSlide(
  key: 'echo',
  title: 'Echo',
  backdropUrl: _b0,
  backdropHeaders: _h0,
  provider: _provider,
  type: _type,
);

/// The first slide's backdrop URL with other headers: another picture to the
/// image cache.
const Map<String, String> _hElsewhere = {
  'Referer': 'https://elsewhere.example/',
};
const NfHeroSlide _echoElsewhere = NfHeroSlide(
  key: 'echo',
  title: 'Echo',
  backdropUrl: _b0,
  backdropHeaders: _hElsewhere,
  provider: _provider,
  type: _type,
);

/// A slide with no backdrop among slides with one.
const NfHeroSlide _bare = NfHeroSlide(
  key: 'bare',
  title: 'Bare',
  provider: _provider,
  type: _type,
);

/// Slides with backdrops, each with headers of its own.
const List<NfHeroSlide> _two = [_s0, _s1];
const List<NfHeroSlide> _three = [_s0, _s1, _s2];
const List<NfHeroSlide> _four = [_s0, _s1, _s2, _s3];

const Color _accent = Color(0xFFE6E6E6);

/// A dash of a slide that isn't the one that shows.
const Color _otherDash = Color.from(alpha: .65, red: 1, green: 1, blue: 1);

String _position(int number, int count) => '$number of $count';

void _none() {}

/// Play, More info and Bookmark: the three kinds.
List<NfHeroAction> _threeActions(int slide) => const [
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
  NfHeroAction(
    id: 'bookmark',
    label: 'Bookmark',
    onPressed: _none,
    kind: NfHeroActionKind.icon,
    icon: NfIcons.bookmark,
    selectedIcon: NfIcons.bookmarked,
  ),
];

/// A hero `hero` of [slides].
Widget _hero({
  List<NfHeroSlide> slides = _plain,
  int initialSlide = 0,
  List<NfHeroAction> Function(int slide)? actionsFor = _threeActions,
  ValueChanged<int>? onOpen,
  bool Function()? onUp,
  ValueChanged<int>? onSlideChanged,
}) => NfHero(
  id: 'hero',
  slides: slides,
  positionLabel: _position,
  actionsFor: actionsFor,
  onOpen: onOpen,
  onUp: onUp,
  onSlideChanged: onSlideChanged,
  initialSlide: initialSlide,
);

/// [child] at the top start of the page, as a screen's first band.
Widget _top(Widget child) =>
    Align(alignment: AlignmentDirectional.topStart, child: child);

/// [child] with its rotation held, for a test whose counts the rotation's
/// precache at mount would enter (Task 3C-10, Rulings 3C-35 and 3C-40, N2): a
/// screen reader's media query, copied from the one above, so the hero keeps
/// its window's size, pixel ratio and text scale.
Widget _held(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
    child: child,
  ),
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

/// The fade's length, `NfMotion.enter`.
const Duration _fade = Duration(milliseconds: 400);

const LogicalKeyboardKey _left = LogicalKeyboardKey.arrowLeft;
const LogicalKeyboardKey _right = LogicalKeyboardKey.arrowRight;

final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));
final Finder _content = find.byKey(const ValueKey<String>('nf.hero.content'));
final Finder _titleBox = find.byKey(const ValueKey<String>('nf.hero.title'));

Finder _slot(int i) => find.byKey(ValueKey<String>('nf.hero.slot.$i'));

Finder _slotArtwork(int i) =>
    find.descendant(of: _slot(i), matching: find.byType(NfArtwork));

/// The art's control: the `NfInteractive` round the art's box.
Finder _artControl() =>
    find.ancestor(of: _art, matching: find.byType(NfInteractive)).first;

/// The title the content shows.
String _title(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: _titleBox, matching: find.byType(Text)))
    .data!;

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

/// The slots' keys in the order they paint: the last paints on top.
List<Key?> _paintOrder(WidgetTester tester) => [
  for (final child
      in tester
          .widget<Stack>(
            find.ancestor(of: _slot(0), matching: find.byType(Stack)).first,
          )
          .children)
    child.key,
];

const List<Key> _slot0Above = [
  ValueKey<String>('nf.hero.slot.1'),
  ValueKey<String>('nf.hero.slot.0'),
];
const List<Key> _slot1Above = [
  ValueKey<String>('nf.hero.slot.0'),
  ValueKey<String>('nf.hero.slot.1'),
];

/// Whether an opacity layer, animated or not, lies between the hero's root
/// and its content.
bool _contentUnderAFade(WidgetTester tester) {
  final root = tester.renderObject(find.byType(NfHero));
  for (
    RenderObject? at = tester.renderObject(_content).parent;
    at != null && !identical(at, root);
    at = at.parent
  ) {
    if (at is RenderAnimatedOpacity || at is RenderOpacity) return true;
  }
  return false;
}

/// Sends [key] down and up, as a remote does, and draws no frame.
Future<void> _send(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key, platform: 'android');
}

/// Focuses the art, with the first arrow that lands on the band's first stop,
/// and lets its ring grow in.
Future<void> _focusArt(WidgetTester tester) async {
  await press(tester, 'D');
  expectFocus('hero.art');
  await tester.pumpAndSettle();
}

/// [page] with its first focus on the art, as TV Home has it. On a TV the
/// hero builds its stops as it is laid out (its band spans the width it is
/// given), after a page's stops below it have registered, so the first arrow
/// would land on one of those.
Widget _firstFocusOnArt(Widget page) =>
    InitialFocus(stopId: 'hero.art', child: page);

/// Waits for the art to take its first focus, from [_firstFocusOnArt], and
/// lets its ring grow in.
Future<void> _firstFocus(WidgetTester tester) async {
  await tester.pump();
  expectFocus('hero.art');
  await tester.pumpAndSettle();
}

/// Lets the artwork on screen load, in real time, and its fade end.
Future<void> _load(WidgetTester tester) async {
  await settle(tester);
  await tester.pumpAndSettle();
}

/// A cache manager with a small PNG for each backdrop of [slides], which
/// records every request.
Future<FakeArtworkCacheManager> _decodable(
  WidgetTester tester,
  List<NfHeroSlide> slides,
) => cacheFor(tester, [for (final s in slides) s.backdropUrl!], w: 160, h: 90);

/// The image cache's key of the backdrop of each of [slides] at the hero's art
/// box: the decode its slots ask for, made where `NfArtwork` and
/// `precacheArtwork` make it.
List<Object> _backdropKeys(
  WidgetTester tester,
  List<NfHeroSlide> slides,
  BaseCacheManager cache,
) {
  final box = tester.getSize(_art);
  return [
    for (final slide in slides)
      ArtworkRegistry.keyOf(
        buildArtworkProvider(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: cache,
          devicePixelRatio: tester.view.devicePixelRatio,
          url: slide.backdropUrl!,
          kind: ArtworkKind.backdrop,
          size: box,
          fit: BoxFit.cover,
          headers: slide.backdropHeaders,
        ).image,
      )!,
  ];
}

/// The key of the image cache that slot [i]'s `Image` resolves.
Future<Object> _slotKey(WidgetTester tester, int i) => tester
    .widget<Image>(find.descendant(of: _slot(i), matching: find.byType(Image)))
    .image
    .obtainKey(ImageConfiguration.empty);

/// Which slides' backdrop decodes at the hero's box the image cache tracks,
/// and the most it has tracked at once over the frames noted.
final class _Decodes {
  _Decodes(this.keys);

  final List<Object> keys;

  int most = 0;

  /// The slides whose backdrop the image cache tracks: loading, decoded, or
  /// listened to.
  List<int> get tracked => [
    for (final (slide, key) in keys.indexed)
      if (imageCache.statusForKey(key).tracked) slide,
  ];

  void note() => most = math.max(most, tracked.length);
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

/// What `NfHero.transitionHook` reports, in order, and whether a frame was
/// scheduled as each step was reported.
final class _Hook {
  _Hook(WidgetTester tester) {
    NfHero.transitionHook = (phase) {
      phases.add(phase);
      scheduled.add(tester.binding.hasScheduledFrame);
    };
    addTearDown(() => NfHero.transitionHook = null);
  }

  final List<NfHeroTransitionPhase> phases = [];
  final List<bool> scheduled = [];

  int count(NfHeroTransitionPhase phase) =>
      phases.where((p) => p == phase).length;

  /// Whether a change has started and not settled.
  bool get changing => count(_start) > count(_settled);

  /// Whether a frame was scheduled as each change started.
  List<bool> get scheduledAtStart => [
    for (final (i, phase) in phases.indexed)
      if (phase == _start) scheduled[i],
  ];

  void clear() {
    phases.clear();
    scheduled.clear();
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

/// Draws 16 ms frames while a change is in progress or a frame is asked for,
/// for at most 2 s: every change asked for has settled when it returns.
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

/// Checks what Ruling 3C-40 (R1) asks after a `settled`: once
/// `artworkReleaseDelay` and a frame have passed, when a slot that kept its own
/// props would have let its decode go, no frame is scheduled and [slides]'
/// backdrop decodes are still tracked. A frame drawn then lets nothing go.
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

/// Performs [action] on the art's node, as a screen reader does.
void _perform(WidgetTester tester, SemanticsAction action) {
  final node = tester.getSemantics(_artControl());
  node.owner!.performAction(node.id, action);
}

/// What was announced to a screen reader since the last call: each message
/// with its direction.
List<(String, TextDirection)> _announced(WidgetTester tester) => [
  for (final a in tester.takeAnnouncements()) (a.message, a.textDirection),
];

/// The scroll actions, which a node over the art must not offer: the fling's
/// detector pages by velocity, and a reader's scroll would carry none.
const List<SemanticsAction> _scrolls = [
  SemanticsAction.scrollLeft,
  SemanticsAction.scrollRight,
  SemanticsAction.scrollUp,
  SemanticsAction.scrollDown,
];

/// [node]'s rect in the view's logical pixels: the transforms up to the root,
/// whose child scales by the device pixel ratio, undone by that ratio.
Rect _logicalRect(WidgetTester tester, SemanticsNode node) {
  var rect = node.rect;
  for (SemanticsNode? at = node; at != null; at = at.parent) {
    final transform = at.transform;
    if (transform != null) rect = MatrixUtils.transformRect(transform, rect);
  }
  final ratio = tester.view.devicePixelRatio;
  return Rect.fromLTRB(
    rect.left / ratio,
    rect.top / ratio,
    rect.right / ratio,
    rect.bottom / ratio,
  );
}

void main() {
  // The image cache outlives a test, and what these tests count is in it.
  setUp(
    () => imageCache
      ..clear()
      ..clearLiveImages(),
  );

  group('the change', () {
    testWidgets(
      'a page fades the incoming backdrop alone over 400 ms: not done at 399 ms, done at 400; the content switches at the start',
      (tester) async {
        final hook = _Hook(tester);
        final changed = <int>[];
        await pumpKit(
          tester,
          _top(_hero(slides: _three, onSlideChanged: changed.add)),
          preset: FormFactorPreset.tv,
          around: _scope(NeverAnsweringCacheManager()),
        );
        await _focusArt(tester);
        expect(_title(tester), 'Glass Harbor');
        expect(_paintOrder(tester), _slot0Above);
        // The end direction on the art pages. The change starts with the key:
        // the hook and onSlideChanged hear of it before its first frame.
        await _send(tester, _right);
        expect(
          [hook.phases, changed],
          [
            [_start],
            [1],
          ],
        );
        await tester.pump();
        // The change's first frame. The content shows the incoming slide at
        // once, with no animation: its title, its dash and its name.
        expect(_title(tester), 'Lumen');
        expect(
          [_dashColor(tester, 0), _dashColor(tester, 1)],
          [_otherDash, _accent],
        );
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Lumen, 2 of 3'),
        );
        // Slot 1 comes in above slot 0, which stays whole and live under it.
        expect(_paintOrder(tester), _slot1Above);
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b1));
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b0));
        // The incoming backdrop alone fades: the hero's only fades are its two
        // slots, and none lies over its content.
        expect(
          find.descendant(
            of: find.byType(NfHero),
            matching: find.byType(FadeTransition),
          ),
          findsNWidgets(2),
        );
        expect(_contentUnderAFade(tester), isFalse);
        // On enterCurve: a quarter of the time in.
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          _slotState(tester, 1).opacity,
          closeTo(const NfMotion().enterCurve.transform(0.25), 1e-9),
        );
        expect(_slotState(tester, 0).opacity, 1.0);
        // Not done at 399 ms.
        await tester.pump(const Duration(milliseconds: 299));
        expect(_slotState(tester, 1).opacity, lessThan(1.0));
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b0));
        expect(hook.phases, [_start]);
        // Done at 400: the incoming backdrop is whole.
        await tester.pump(const Duration(milliseconds: 1));
        expect(_slotState(tester, 1).opacity, 1.0);
        // The fade's last frame is its status listener's, the first past
        // 400 ms: an AnimationController completes once its time has passed
        // (`_InterpolationSimulation.isDone`). The outgoing slot goes to 0.
        await tester.pump(const Duration(milliseconds: 1));
        expect(hook.phases, [_start, _fadeEnd]);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b1));
        expect(_slotState(tester, 0).opacity, 0.0);
        expect(_title(tester), 'Lumen');
        expect(changed, [1]);
        await _toRest(tester, hook);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
      },
    );

    testWidgets(
      "on a three-slide hero, the fade's last frame hides the outgoing slot and gives it the slide after the new current one: its key is untracked by the image cache once the next frame is drawn",
      (tester) async {
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _three);
        // A phone: the arrows page the art on every device.
        await pumpKit(
          tester,
          _top(_held(_hero(slides: _three))),
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _three, cache))..note();
        // The keys are those the slots ask the image cache for.
        expect(await _slotKey(tester, 0), decodes.keys[0]);
        expect(decodes.tracked, [0]);
        final baseline = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        // The incoming backdrop loads in place, as a page's does.
        await settle(tester);
        decodes.note();
        expect(await _slotKey(tester, 1), decodes.keys[1]);
        expect(decodes.tracked, [0, 1]);
        // Through the fade, slot 0 keeps its slide and its decode under the
        // incoming one.
        await _frame(tester, decodes, _fade);
        expect(hook.phases, [_start]);
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b0));
        expect(decodes.tracked, [0, 1]);
        // The fade's last frame: in its build slot 0 hides at 0 and takes the
        // slide after the new current one, which it does not fetch; once the
        // frame is drawn, the decode it showed is out of the image cache.
        await _frame(tester, decodes, _aFrame);
        expect(hook.phases, [_start, _fadeEnd]);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b2));
        expect(decodes.tracked, [1]);
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        // The settle frame, and after it nothing comes back.
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(decodes.tracked, [1]);
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'a change asks for exactly one frame after its fade, and none after it settles',
      (tester) async {
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _three);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: _three))),
          preset: FormFactorPreset.desktop,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _three, cache))..note();
        expect(decodes.tracked, [0]);
        await _send(tester, _right);
        await _frame(tester, decodes);
        await _until(tester, hook, _fadeEnd, decodes);
        // The outgoing decode's eviction asks for a frame, and so does the
        // settle frame: they are one frame.
        expect(await _framesAskedFor(tester, decodes), 1);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(tester.binding.hasScheduledFrame, isFalse);
        // None after, either: a slot that kept its decode would let it go a
        // second after the fade.
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(decodes.tracked, [1]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      "a change between slides with no backdrop settles: hasScheduledFrame is true after the fade's last frame, and false after settled",
      (tester) async {
        // Ruling 3C-30: nothing is evicted, so the settle frame is asked for
        // by the hero itself, after the fade's last frame.
        final hook = _Hook(tester);
        await pumpKit(tester, _top(_hero()), preset: FormFactorPreset.tv);
        await _focusArt(tester);
        await _send(tester, _right);
        await tester.pump();
        await tester.pump(_fade);
        expect(hook.phases, [_start]);
        await tester.pump(_aFrame);
        expect(hook.phases, [_start, _fadeEnd]);
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump();
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets(
      'a next slide with no backdrop: after the fade\'s last frame only the current backdrop is tracked, and after settled and artworkReleaseDelay no frame is scheduled',
      (tester) async {
        // Ruling 3C-60, M4: the outgoing slot hides on a slide with no
        // backdrop in the fade's last frame, and its decode, dropped while
        // hidden, goes after that frame (3C-8's rule, Ruling 3C-56).
        const slides = [_s0, _s1, _bare];
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _two);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: slides))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _two, cache))..note();
        final baseline = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        expect(decodes.tracked, [0, 1]);
        await _until(tester, hook, _fadeEnd, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: null));
        expect(decodes.tracked, [1]);
        expect(await _framesAskedFor(tester, decodes), 1);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(decodes.tracked, [1]);
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'transitionHook reports start, fadeEnd and settled, once each and in order, for every change; a hero removed mid-change reports settled',
      (tester) async {
        final hook = _Hook(tester);
        final shown = ValueNotifier(true);
        addTearDown(shown.dispose);
        await pumpKit(
          tester,
          _top(
            ValueListenableBuilder<bool>(
              valueListenable: shown,
              builder: (context, on, _) =>
                  on ? _hero() : const SizedBox.shrink(),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await _focusArt(tester);
        // Forward, forward, and back by one, which points the hidden slot at
        // the asked slide in a frame of its own first.
        for (final key in [_right, _right, _left]) {
          await _send(tester, key);
          await _toRest(tester, hook);
        }
        expect(_title(tester), 'Lumen');
        // A page during a fade: its change settles, then the asked one runs.
        await _send(tester, _right);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await _send(tester, _left);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        expect(hook.phases, [
          for (var change = 0; change < 5; change++) ...[
            _start,
            _fadeEnd,
            _settled,
          ],
        ]);
        // Each start was reported before the hero asked for a frame.
        expect(hook.scheduledAtStart, List.filled(5, false));
        // Removed in the middle of its fade, the hero reports settled.
        hook.clear();
        await _send(tester, _right);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        shown.value = false;
        await tester.pump();
        expect(hook.phases, [_start, _settled]);
        await tester.pump(const Duration(seconds: 1));
        expect(hook.phases, [_start, _settled]);
        // Removed after its fade, before the settle frame: settled once.
        hook.clear();
        shown.value = true;
        await tester.pump();
        await _focusArt(tester);
        await _send(tester, _right);
        await tester.pump();
        await _until(tester, hook, _fadeEnd);
        shown.value = false;
        await tester.pump();
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        await tester.pump(const Duration(seconds: 1));
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        // Removed at rest, or before its change has started, it reports
        // nothing.
        hook.clear();
        shown.value = true;
        await tester.pump();
        await _focusArt(tester);
        shown.value = false;
        await tester.pump();
        shown.value = true;
        await tester.pump();
        await _focusArt(tester);
        // On the third slide the hidden slot holds the first, so a page back
        // to the second points it there in a frame of its own first. Removed
        // while that frame is to come, the hero has started nothing.
        await _send(tester, _right);
        await _toRest(tester, hook);
        await _send(tester, _right);
        await _toRest(tester, hook);
        hook.clear();
        await _send(tester, _left);
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(hook.phases, isEmpty);
      },
    );
  });

  group('the held slot', () {
    testWidgets(
      'a two-slide hero paged three times asks for exactly one frame after each fade; after each settled, a wait of artworkReleaseDelay plus a frame (tester.binding.delayed) finds no frame scheduled and both slides\' decodes still tracked',
      (tester) async {
        // Ruling 3C-29 (b): every change of a two-slide hero leaves the slot
        // it left holding the next slide, live, at 0 under the other.
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _two);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: _two))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _two, cache))..note();
        expect(decodes.tracked, [0]);
        final baseline = cache.requests.length;
        for (final (page, key, slide, heldSlot) in [
          (1, _right, 1, 0),
          (2, _left, 0, 1),
          (3, _right, 1, 0),
        ]) {
          final why = 'page $page';
          await _send(tester, key);
          await _frame(tester, decodes);
          // The second slide loads in place on the first page; after that,
          // each slide shows from the decode its slot held.
          if (page == 1) {
            await settle(tester);
            decodes.note();
          }
          await _until(tester, hook, _fadeEnd, decodes);
          expect(await _framesAskedFor(tester, decodes), 1, reason: why);
          expect(hook.phases.last, _settled, reason: why);
          expect(_slotState(tester, heldSlot), (
            opacity: 0.0,
            live: true,
            url: _two[1 - slide].backdropUrl,
          ), reason: why);
          expect(_slotState(tester, 1 - heldSlot), (
            opacity: 1.0,
            live: true,
            url: _two[slide].backdropUrl,
          ), reason: why);
          await _heldAfterTheRelease(tester, decodes, [0, 1], reason: why);
        }
        expect(hook.phases, [
          for (var change = 0; change < 3; change++) ...[
            _start,
            _fadeEnd,
            _settled,
          ],
        ]);
        // Each backdrop was fetched once: nothing of either was let go.
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'a three-slide hero paged forward then back by one: after the back page\'s settled, a wait of artworkReleaseDelay plus a frame finds no frame scheduled and the slide it left still tracked, as the next; the image cache never tracks three backdrop decodes',
      (tester) async {
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _three);
        await pumpKit(
          tester,
          _top(_hero(slides: _three)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _three, cache))..note();
        // Forward: slot 0 hides at the fade's end with the third slide.
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(decodes.tracked, [1]);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b2));
        // Back by one: slot 0 is pointed at the first slide in a frame of its
        // own, then shows it, and loads it again in place.
        await _send(tester, _left);
        await _frame(tester, decodes);
        await _frame(tester, decodes);
        expect(_title(tester), 'Glass Harbor');
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(hook.phases, [
          _start,
          _fadeEnd,
          _settled,
          _start,
          _fadeEnd,
          _settled,
        ]);
        // The slot it left keeps the second slide, the next one, live at 0.
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b1));
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b0));
        await _heldAfterTheRelease(tester, decodes, [
          0,
          1,
        ], reason: 'after the back page');
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'a four-slide hero on its third slide paged back twice: the held slot, pointed at the first slide, hides in that build and lets go of the third slide\'s decode after that frame, asks the cache manager for nothing until it shows, and the image cache never tracks three backdrop decodes',
      (tester) async {
        // Ruling 3C-40 (N1).
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _four);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: _four, initialSlide: 2))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _four, cache))..note();
        expect(decodes.tracked, [2]);
        final baseline = cache.requests.length;
        // Back once: the third slide's slot holds it at the fade's end, as
        // the next.
        await _send(tester, _left);
        await _frame(tester, decodes);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b2));
        await _heldAfterTheRelease(tester, decodes, [
          1,
          2,
        ], reason: 'after the first page back');
        // Back again: the held slot is pointed at the first slide. It hides
        // in that build, lets go of the third slide's decode once that frame
        // is drawn, and fetches nothing.
        final asked = cache.requests.length;
        await _send(tester, _left);
        await _frame(tester, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b0));
        expect(_title(tester), 'Lumen');
        expect(decodes.tracked, [1]);
        expect(cache.requestedUrls.skip(asked), isEmpty);
        // It shows in the next frame, and fetches the first slide then.
        await _frame(tester, decodes);
        expect(_title(tester), 'Glass Harbor');
        expect(_slotState(tester, 0).live, isTrue);
        expect(cache.requestedUrls.skip(asked), [_b0]);
        await settle(tester);
        decodes.note();
        await _toRest(tester, hook, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b1));
        expect(decodes.tracked, [0, 1]);
        expect(cache.requestedUrls.skip(baseline), [_b1, _b0]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'two different slides with one backdrop URL and the same headers are held across a change: after settled, a wait of artworkReleaseDelay plus a frame finds no frame scheduled and the decode still tracked, and the next change asks the cache manager for nothing',
      (tester) async {
        // Ruling 3C-60, I1: the held rule compares backdrop requests. The
        // first and the third slides are other slides with one picture.
        const slides = [_s0, _s1, _echo];
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _two);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: slides))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _two, cache))..note();
        // The third slide's decode is the first's, under one key.
        expect(_backdropKeys(tester, const [_echo], cache), [decodes.keys[0]]);
        expect(decodes.tracked, [0]);
        final baseline = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _until(tester, hook, _fadeEnd, decodes);
        // The slide after the second is the third, whose backdrop is the one
        // slot 0 shows: it keeps it, held, live at 0.
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b0));
        expect(decodes.tracked, [0, 1]);
        expect(await _framesAskedFor(tester, decodes), 1);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        await _heldAfterTheRelease(tester, decodes, [
          0,
          1,
        ], reason: 'the same backdrop, held');
        // The change to the third slide shows it at once, from the decode the
        // slot held: the cache manager is asked for nothing.
        final asked = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        expect(_title(tester), 'Echo');
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b0));
        await _toRest(tester, hook, decodes);
        expect(cache.requests.skip(asked), isEmpty);
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        // The slide after the third is the first, whose picture slot 0 shows:
        // slot 1 hides on it and lets go of the second slide's decode.
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b0));
        expect(decodes.tracked, [0]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'a page taken back while the change settles, toward another slide with the same picture: the held slot stays held, and nothing asks for a frame after settled, even a second later',
      (tester) async {
        // Ruling 3C-60, I1: the settle compares backdrops too, before it
        // points the hidden slot anywhere.
        const slides = [_s0, _s1, _echo];
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _two);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: slides))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _two, cache))..note();
        final baseline = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _frame(tester, decodes, const Duration(milliseconds: 200));
        // Back during the fade: slot 0 keeps the first slide, held. Forward
        // again before the settle frame: the change stays on the second, whose
        // next slide is the third, with the first's picture.
        await _send(tester, _left);
        await _send(tester, _right);
        await _toRest(tester, hook, decodes);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(_title(tester), 'Lumen');
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b0));
        await _heldAfterTheRelease(tester, decodes, [
          0,
          1,
        ], reason: 'held through the settle');
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        // Slot 0 shows the third slide's picture under the first's key: a page
        // to the third starts at once, with no frame of its own, and fetches
        // nothing.
        final asked = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        expect(_title(tester), 'Echo');
        await _toRest(tester, hook, decodes);
        expect(cache.requests.skip(asked), isEmpty);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'the same backdrop URL with other headers is not held: the outgoing slot lets go of its decode after the fade\'s last frame, and the next change fetches the URL with its own headers',
      (tester) async {
        // Ruling 3C-60, I1: headers are part of the request, as they are of
        // the image cache's key.
        const slides = [_s0, _s1, _echoElsewhere];
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _two);
        await pumpKit(
          tester,
          _top(_held(_hero(slides: slides))),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, slides, cache))..note();
        expect(decodes.keys[2], isNot(decodes.keys[0]));
        final baseline = cache.requests.length;
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _until(tester, hook, _fadeEnd, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b0));
        expect(decodes.tracked, [1]);
        expect(await _framesAskedFor(tester, decodes), 1);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await _send(tester, _right);
        await _frame(tester, decodes);
        expect(_title(tester), 'Echo');
        expect(
          [for (final r in cache.requests.skip(baseline)) (r.url, r.headers)],
          [(_b1, _h1), (_b0, _hElsewhere)],
        );
        await _toRest(tester, hook, decodes);
        expect(decodes.most, 2);
      },
    );
  });

  group('paging', () {
    testWidgets(
      'a page during a fade jumps it to its end, settles, then fades to the asked slide; the image cache never tracks three backdrop decodes at the hero\'s box',
      (tester) async {
        final hook = _Hook(tester);
        final cache = await _decodable(tester, _three);
        await pumpKit(
          tester,
          _top(_hero(slides: _three)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _three, cache))..note();
        await _send(tester, _right);
        await _frame(tester, decodes);
        await settle(tester);
        decodes.note();
        await _frame(tester, decodes, const Duration(milliseconds: 200));
        expect(_slotState(tester, 1).opacity, inExclusiveRange(0.0, 1.0));
        expect(decodes.tracked, [0, 1]);
        // The second page jumps the fade to its end: its fadeEnd comes with
        // the key.
        await _send(tester, _right);
        expect(hook.phases, [_start, _fadeEnd]);
        // That frame: the incoming slot whole, the outgoing one at 0, hidden,
        // holding the asked slide, its decode let go once the frame is drawn.
        // The content still shows the second slide.
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b1));
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b2));
        expect(_title(tester), 'Lumen');
        expect(decodes.tracked, [1]);
        // The settle frame; the change to the asked slide starts after it.
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd, _settled, _start]);
        await _frame(tester, decodes);
        expect(_title(tester), 'Night Tide');
        expect(_paintOrder(tester), _slot0Above);
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b2));
        expect(_slotState(tester, 1), (opacity: 1.0, live: true, url: _b1));
        // It fades over its full length.
        await _frame(tester, decodes, const Duration(milliseconds: 399));
        expect(_slotState(tester, 0).opacity, lessThan(1.0));
        expect(hook.phases.last, _start);
        await _toRest(tester, hook, decodes);
        expect(hook.phases, [
          _start,
          _fadeEnd,
          _settled,
          _start,
          _fadeEnd,
          _settled,
        ]);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b0));
        expect(decodes.most, 2);

        // A page back during a fade: the asked slide is the one the outgoing
        // slot shows, which it keeps, held, and the change to it starts as the
        // first settles, with no frame of its own.
        hook.clear();
        imageCache
          ..clear()
          ..clearLiveImages();
        await pumpKit(
          tester,
          _top(_hero(slides: _three)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _load(tester);
        await _focusArt(tester);
        final back = _Decodes(_backdropKeys(tester, _three, cache))..note();
        await _send(tester, _right);
        await _frame(tester, back);
        await settle(tester);
        back.note();
        await _frame(tester, back, const Duration(milliseconds: 200));
        await _send(tester, _left);
        expect(hook.phases, [_start, _fadeEnd]);
        await _frame(tester, back);
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b0));
        expect(back.tracked, [0, 1]);
        await _frame(tester, back);
        expect(hook.phases, [_start, _fadeEnd, _settled, _start]);
        await _frame(tester, back);
        expect(_title(tester), 'Glass Harbor');
        expect(_paintOrder(tester), _slot0Above);
        await _toRest(tester, hook, back);
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b1));
        expect(back.tracked, [0, 1]);
        expect(back.most, 2);
      },
    );

    testWidgets(
      'pages that come before their frame: two point the hidden slot once, one taken back changes nothing, and one taken back during a change leaves the hidden slot on the next slide',
      (tester) async {
        // Beyond the brief's list: what Ruling 3C-7's paging does with pages
        // that come faster than frames.
        final hook = _Hook(tester);
        final cache = NeverAnsweringCacheManager();
        await pumpKit(
          tester,
          _top(_hero(slides: _four, initialSlide: 2)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _focusArt(tester);
        // Fetches count from here (Ruling 3C-35).
        final baseline = cache.requestedUrls.length;
        final decodes = _Decodes(_backdropKeys(tester, _four, cache))..note();
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b3));
        // Back, and forward again, before the hidden slot's frame: it is given
        // back what it held, and nothing changes.
        await _send(tester, _left);
        await _send(tester, _right);
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b3));
        expect(_title(tester), 'Night Tide');
        await _toRest(tester, hook);
        expect(
          [hook.phases, cache.requestedUrls.skip(baseline)],
          [isEmpty, isEmpty],
        );
        // Back twice before that frame: the hidden slot is pointed at the
        // first slide in it, and one change goes there.
        await _send(tester, _left);
        await _send(tester, _left);
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b0));
        expect(
          [hook.phases, cache.requestedUrls.skip(baseline)],
          [
            [_start],
            isEmpty,
          ],
        );
        await _toRest(tester, hook, decodes);
        expect(_title(tester), 'Glass Harbor');
        expect(
          [hook.phases, cache.requestedUrls.skip(baseline)],
          [
            [_start, _fadeEnd, _settled],
            [_b0],
          ],
        );
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b1));
        // Forward, and during its fade back and forward again: the page back
        // keeps the first slide's slot held, and the page taken back leaves the
        // change where it is. That slot, on a slide that is not the next, hides
        // on the next in a frame of its own and lets go of its decode, before
        // the change settles: settled comes after that frame and the one that
        // disposes the decode, and nothing asks for a frame after it (Ruling
        // 3C-60, M2).
        hook.clear();
        await _send(tester, _right);
        await _frame(tester, decodes);
        await _frame(tester, decodes, const Duration(milliseconds: 200));
        await _send(tester, _left);
        await _send(tester, _right);
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b0));
        expect(decodes.tracked, [0, 1]);
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd]);
        await _frame(tester, decodes);
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b2));
        expect(decodes.tracked, [1]);
        expect(hook.phases, [_start, _fadeEnd]);
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(_title(tester), 'Lumen');
        expect(cache.requestedUrls.skip(baseline), [_b0, _b1]);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      'three quick pages: the re-point the change must make comes before its settled, and the next change starts with it, so nothing asks for a frame between them or after the last',
      (tester) async {
        // Beyond the brief's list (Ruling 3C-60, M2): the third page lands on
        // a slide the hidden slot does not hold, after the fade's end gave it
        // the second's.
        final hook = _Hook(tester);
        final cache = NeverAnsweringCacheManager();
        await pumpKit(
          tester,
          _top(_hero(slides: _four)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _focusArt(tester);
        final decodes = _Decodes(_backdropKeys(tester, _four, cache))..note();
        await _send(tester, _right);
        await _frame(tester, decodes);
        await _frame(tester, decodes, const Duration(milliseconds: 200));
        // The second page takes the fade to its end, and the outgoing slot the
        // third slide; the third, before any frame, asks for the fourth.
        await _send(tester, _right);
        await _send(tester, _right);
        expect(hook.phases, [_start, _fadeEnd]);
        await _frame(tester, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b2));
        // The settle frame: the hidden slot is pointed at the fourth first.
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd]);
        await _frame(tester, decodes);
        expect(_slotState(tester, 0), (opacity: 0.0, live: false, url: _b3));
        expect(hook.phases, [_start, _fadeEnd]);
        // The frame after it: settled, and the change to the fourth starts in
        // the same callback, before it asks for a frame.
        await _frame(tester, decodes);
        expect(hook.phases, [_start, _fadeEnd, _settled, _start]);
        expect(hook.scheduledAtStart, [false, false]);
        await _toRest(tester, hook, decodes);
        expect(_title(tester), 'Ember Coast');
        expect(hook.phases, [
          _start,
          _fadeEnd,
          _settled,
          _start,
          _fadeEnd,
          _settled,
        ]);
        expect(tester.binding.hasScheduledFrame, isFalse);
        await tester.binding.delayed(artworkReleaseDelay + _aFrame);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(decodes.most, 2);
      },
    );

    testWidgets(
      "a page to a slide the hidden slot doesn't hold points it there in a frame of its own, and the fade starts in the next frame",
      (tester) async {
        final hook = _Hook(tester);
        final cache = NeverAnsweringCacheManager();
        await pumpKit(
          tester,
          _top(_hero(slides: _four, initialSlide: 2)),
          preset: FormFactorPreset.tv,
          around: _scope(cache),
        );
        await _focusArt(tester);
        // Fetches count from here (Ruling 3C-35).
        final baseline = cache.requestedUrls.length;
        // Slot 0 shows the third slide; slot 1 holds the fourth, hidden.
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b2));
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b3));
        // Back: the second slide, which slot 1 doesn't hold.
        await _send(tester, _left);
        await tester.pump();
        // A frame of its own: slot 1 takes the second slide, still hidden,
        // and fetches nothing. Nothing else changes.
        expect(_slotState(tester, 1), (opacity: 0.0, live: false, url: _b1));
        expect(_slotState(tester, 0), (opacity: 1.0, live: true, url: _b2));
        expect(_paintOrder(tester), _slot0Above);
        expect(_title(tester), 'Night Tide');
        expect(cache.requestedUrls.skip(baseline), isEmpty);
        // The change starts once that frame is drawn, and its fade in the
        // next frame.
        expect(hook.phases, [_start]);
        await tester.pump();
        expect(_title(tester), 'Lumen');
        expect(_paintOrder(tester), _slot1Above);
        expect(_slotState(tester, 1), (opacity: 0.0, live: true, url: _b1));
        expect(cache.requestedUrls.skip(baseline), [_b1]);
        await tester.pump(_fade);
        expect(_slotState(tester, 1).opacity, 1.0);
        expect(hook.phases, [_start]);
        await _toRest(tester, hook);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        // Slot 0 holds the third slide, the next, live at 0.
        expect(_slotState(tester, 0), (opacity: 0.0, live: true, url: _b2));
      },
    );

    testWidgets(
      'a fling toward the start shows the next slide and toward the end the previous, and never wraps',
      (tester) async {
        for (final direction in TextDirection.values) {
          final why = direction.name;
          final hook = _Hook(tester);
          final opened = <int>[];
          await pumpKit(
            tester,
            _top(_hero(onOpen: opened.add)),
            direction: direction,
          );
          // The start is the left in LTR and the right in RTL.
          final startward = direction == TextDirection.ltr
              ? const Offset(-150, 0)
              : const Offset(150, 0);
          Future<void> fling(Offset by) async {
            await tester.fling(_artControl(), by, 1000);
            await _toRest(tester, hook);
          }

          await fling(startward);
          expect(_title(tester), 'Lumen', reason: why);
          await fling(startward);
          expect(_title(tester), 'Night Tide', reason: why);
          // On the last slide a fling toward the start does nothing.
          await fling(startward);
          expect(_title(tester), 'Night Tide', reason: why);
          await fling(-startward);
          expect(_title(tester), 'Lumen', reason: why);
          await fling(-startward);
          expect(_title(tester), 'Glass Harbor', reason: why);
          // On the first, a fling toward the end does nothing.
          await fling(-startward);
          expect(_title(tester), 'Glass Harbor', reason: why);
          // Nor does an upward one, nor a slow drag.
          await fling(const Offset(0, -150));
          await tester.dragFrom(tester.getCenter(_artControl()), startward);
          await _toRest(tester, hook);
          expect(_title(tester), 'Glass Harbor', reason: why);
          expect(hook.count(_start), 4, reason: why);
          // A fling opens nothing.
          expect(opened, isEmpty, reason: why);
          NfHero.transitionHook = null;
        }
      },
    );

    testWidgets('a screen reader pages with increase and decrease', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final hook = _Hook(tester);
      await pumpKit(tester, _top(_hero(onOpen: (_) {})));
      // The art is a button that offers increase on the first slide, and no
      // decrease: a page never wraps.
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(
          label: 'Glass Harbor, 1 of 3',
          isButton: true,
          hasTapAction: true,
          hasIncreaseAction: true,
          hasDecreaseAction: false,
        ),
      );
      _perform(tester, SemanticsAction.increase);
      await _toRest(tester, hook);
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(
          label: 'Lumen, 2 of 3',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      _perform(tester, SemanticsAction.increase);
      await _toRest(tester, hook);
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(
          label: 'Night Tide, 3 of 3',
          hasIncreaseAction: false,
          hasDecreaseAction: true,
        ),
      );
      _perform(tester, SemanticsAction.decrease);
      await _toRest(tester, hook);
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(label: 'Lumen, 2 of 3'),
      );
      expect(hook.count(_settled), 3);
      // A hero of one slide offers neither.
      await pumpKit(
        tester,
        _top(
          _hero(
            slides: const [NfHeroSlide(key: 'solo', title: 'Solo')],
          ),
        ),
      );
      expect(
        tester.getSemantics(_artControl()),
        isSemantics(
          label: 'Solo, 1 of 1',
          hasIncreaseAction: false,
          hasDecreaseAction: false,
        ),
      );
      handle.dispose();
    });

    testWidgets(
      'a screen reader hears the slide it pages to: increase and decrease each announce its name once, in the art\'s own words, and a key, a fling or a tap announce nothing',
      (tester) async {
        // Ruling 3C-60, M3: the art's name stays as Ruling 3C-8 has it, and a
        // reader's page announces the name of the slide it goes to.
        final handle = tester.ensureSemantics();
        final hook = _Hook(tester);
        final opened = <int>[];
        await pumpKit(
          tester,
          _top(_hero(onOpen: opened.add)),
          preset: FormFactorPreset.tv,
        );
        _announced(tester);
        // The first slide offers increase alone.
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(
            label: 'Glass Harbor, 1 of 3',
            hasIncreaseAction: true,
            hasDecreaseAction: false,
          ),
        );
        _perform(tester, SemanticsAction.increase);
        await _toRest(tester, hook);
        expect(_announced(tester), [('Lumen, 2 of 3', TextDirection.ltr)]);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(label: 'Lumen, 2 of 3'),
        );
        _perform(tester, SemanticsAction.decrease);
        await _toRest(tester, hook);
        expect(_announced(tester), [
          ('Glass Harbor, 1 of 3', TextDirection.ltr),
        ]);
        // A key pages with nothing announced, to the last slide, which offers
        // decrease alone.
        await _focusArt(tester);
        await press(tester, 'R');
        await _toRest(tester, hook);
        await press(tester, 'R');
        await _toRest(tester, hook);
        expect(_title(tester), 'Night Tide');
        expect(_announced(tester), isEmpty);
        expect(
          tester.getSemantics(_artControl()),
          isSemantics(
            label: 'Night Tide, 3 of 3',
            hasIncreaseAction: false,
            hasDecreaseAction: true,
          ),
        );
        // A tap opens the slide and announces nothing.
        await tester.tap(_artControl());
        await tester.pump();
        expect(
          [opened, _announced(tester)],
          [
            [2],
            isEmpty,
          ],
        );
        expect(hook.count(_start), 4);
        // A fling pages with nothing announced.
        await pumpKit(tester, _top(_hero()));
        _announced(tester);
        await tester.fling(_artControl(), const Offset(-150, 0), 1000);
        await _toRest(tester, hook);
        expect(_title(tester), 'Lumen');
        expect(_announced(tester), isEmpty);
        // In right-to-left text the announcement reads that way.
        await pumpKit(
          tester,
          _top(_hero()),
          preset: FormFactorPreset.tv,
          direction: TextDirection.rtl,
        );
        _announced(tester);
        _perform(tester, SemanticsAction.increase);
        await _toRest(tester, hook);
        expect(_announced(tester), [('Lumen, 2 of 3', TextDirection.rtl)]);
        handle.dispose();
      },
    );
  });

  group("the band's keys", () {
    testWidgets(
      'TV: the end direction on the art pages forward, and on the last slide stays; the start direction pages back, and on slide 1 reaches the edge rule',
      (tester) async {
        final hook = _Hook(tester);
        final edges = <TraversalDirection>[];
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            onEdge: (direction) {
              edges.add(direction);
              return false;
            },
            child: _top(_hero()),
          ),
          preset: FormFactorPreset.tv,
        );
        await _focusArt(tester);
        for (final (key, title) in [
          ('R', 'Lumen'),
          ('R', 'Night Tide'),
          // The last slide: used, and focus stays on the art, where the
          // engine would have moved it to the actions.
          ('R', 'Night Tide'),
          ('L', 'Lumen'),
          ('L', 'Glass Harbor'),
        ]) {
          await press(tester, key);
          await _toRest(tester, hook);
          expect(_title(tester), title);
          expectFocus('hero.art');
        }
        expect([hook.count(_start), edges], [4, isEmpty]);
        // Beyond the brief's name: an arrow pressed with a modifier steers
        // nothing, as the engine reads it (Ctrl and an arrow is a scroll), so
        // it pages nothing either.
        for (final modifier in [
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.controlLeft,
        ]) {
          await tester.sendKeyDownEvent(modifier, platform: 'android');
          await tester.sendKeyEvent(_right, platform: 'android');
          await tester.sendKeyUpEvent(modifier, platform: 'android');
          await _toRest(tester, hook);
          expect(_title(tester), 'Glass Harbor', reason: modifier.keyLabel);
          expectFocus('hero.art');
        }
        expect(hook.count(_start), 4);
        // Slide 1: the start direction is the engine's, whose edge rule
        // reaches the group round the hero.
        await press(tester, 'L');
        await _toRest(tester, hook);
        expect(edges, [TraversalDirection.left]);
        expect(_title(tester), 'Glass Harbor');
        expect(hook.count(_start), 4);
      },
    );

    testWidgets(
      'TV: a held arrow does what one press does: it pages once, stays on the last slide, and never runs on from slide 1 to the edge rule',
      (tester) async {
        final hook = _Hook(tester);
        final edges = <TraversalDirection>[];
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            onEdge: (direction) {
              edges.add(direction);
              return false;
            },
            child: _top(_hero()),
          ),
          preset: FormFactorPreset.tv,
        );
        await _focusArt(tester);
        // Held for five repeats, 50 ms apart: the fade it started runs on,
        // neither cut short nor queued again.
        await hold(tester, 'R', repeats: 5);
        expect(hook.phases, [_start]);
        await _toRest(tester, hook);
        expect([_title(tester), hook.count(_start)], ['Lumen', 1]);
        await press(tester, 'R');
        await _toRest(tester, hook);
        expect(_title(tester), 'Night Tide');
        // The last slide.
        hook.clear();
        await hold(tester, 'R', repeats: 5);
        await _toRest(tester, hook);
        expect([_title(tester), hook.count(_start)], ['Night Tide', 0]);
        // The start direction, held, pages back once, to slide 1 too.
        for (final title in ['Lumen', 'Glass Harbor']) {
          hook.clear();
          await hold(tester, 'L', repeats: 5);
          await _toRest(tester, hook);
          expect([_title(tester), hook.count(_start)], [title, 1]);
        }
        expect(edges, isEmpty);
        // Pressed there, it is the edge rule's, once.
        await hold(tester, 'L', repeats: 5);
        expect(edges, [TraversalDirection.left]);
        expectFocus('hero.art');
      },
    );

    testWidgets(
      'TV: Up calls onUp; when onUp returns false the press goes on to the engine, which finds nothing above here',
      (tester) async {
        var ups = 0;
        var moves = true;
        // What reaches the widgets round the hero: a press the hero used
        // stops before them.
        final passed = <LogicalKeyboardKey>[];
        Widget around(Widget child) => Focus(
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) passed.add(event.logicalKey);
            return KeyEventResult.ignored;
          },
          child: child,
        );
        bool onUp() {
          ups++;
          return moves;
        }

        await pumpKit(
          tester,
          around(_top(_hero(onUp: onUp))),
          preset: FormFactorPreset.tv,
        );
        await _focusArt(tester);
        passed.clear();
        // onUp says it moved focus: the press is used.
        await press(tester, 'U');
        expect([ups, passed], [1, isEmpty]);
        expectFocus('hero.art');
        // It says it did not: the press goes on, past the hero, to the
        // engine, which finds nothing above, and focus stays.
        moves = false;
        await press(tester, 'U');
        expect(
          [ups, passed],
          [
            2,
            [LogicalKeyboardKey.arrowUp],
          ],
        );
        expectFocus('hero.art');

        // Beyond the brief's name, M9's point: with a stop above, the engine
        // that the press goes on to finds it.
        ups = 0;
        await pumpKit(
          tester,
          _top(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NfButton(
                  label: 'Above',
                  onPressed: _none,
                  stopId: 'above',
                ),
                _hero(onUp: onUp),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D');
        expectFocus('above');
        await press(tester, 'D');
        expectFocus('hero.art');
        moves = true;
        await press(tester, 'U');
        expect(ups, 1);
        expectFocus('hero.art');
        moves = false;
        await press(tester, 'U');
        expect(ups, 2);
        expectFocus('above');
        // Without onUp, the press is the engine's.
        await pumpKit(
          tester,
          _top(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NfButton(
                  label: 'Above',
                  onPressed: _none,
                  stopId: 'above',
                ),
                _hero(),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D D U');
        expectFocus('above');
      },
    );

    testWidgets(
      'TV: Down goes from the card to the row below it, whatever actions its slide would have, and Up comes back; held, Down goes on through the page',
      (tester) async {
        // Plan 3S, decision 6 (H3), instead of Ruling 3C-9's Down into the
        // actions.
        await pumpKit(
          tester,
          _firstFocusOnArt(
            _top(
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hero(),
                  for (final row in ['below', 'next']) ...[
                    const SizedBox(height: 24),
                    FocusGroup(
                      id: '$row-row',
                      kind: FocusGroupKind.row,
                      child: NfButton(
                        label: row,
                        onPressed: _none,
                        stopId: 'row.$row',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await _firstFocus(tester);
        await press(tester, 'D');
        expectFocus('row.below');
        await press(tester, 'U');
        expectFocus('hero.art');
        await hold(tester, 'D', repeats: 1);
        expectFocus('row.next');
      },
    );

    testWidgets(
      'Down from the art enters the actions on the first that can take focus: a disabled one cannot',
      (tester) async {
        List<NfHeroAction> unplayable(int slide) => const [
          NfHeroAction(
            id: 'play',
            label: 'Play',
            onPressed: null,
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
        await pumpKit(tester, _top(_hero(actionsFor: unplayable)));
        await _focusArt(tester);
        await press(tester, 'D');
        expectFocus('hero.info');
        // With none at all, the press is not used: the art keeps focus.
        await pumpKit(tester, _top(_hero(actionsFor: null)));
        await _focusArt(tester);
        await press(tester, 'D');
        expectFocus('hero.art');
      },
    );

    testWidgets('focusing the hero scrolls its page to the start (pageStart)', (
      tester,
    ) async {
      // The hero directly inside its page's scroll view, below a page
      // header's room. 160 dp above a 280 dp card in a 540 dp view: centring
      // the card, the engine's reveal of a clipped band with no policy, would
      // leave the page 30 dp down, and the page start brings it to 0.
      await pumpKit(
        tester,
        _firstFocusOnArt(
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 160),
                _hero(actionsFor: null),
                const SizedBox(height: 240),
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
        preset: FormFactorPreset.tv,
      );
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      await _firstFocus(tester);
      expect(position.pixels, 0);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('row.below');
      expect(position.pixels, greaterThan(0));
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('hero.art');
      expect(position.pixels, 0);
    });

    // Ruling 3C-67, M2 (the final review's probe B1): the same page, with a
    // page group in each place a screen may put one. Inside the scroll view,
    // as the extensions screen has it, that group is the outermost one
    // between the scroll view and the art, so its band policy, none, would
    // centre the card and leave the page 30 dp down; the hero's own page
    // start wins there.
    for (final group in ['none', 'round the scroll view', 'inside it']) {
      testWidgets(
        'focusing the hero again brings its page back to the start, with a page group: $group',
        (tester) async {
          Widget column = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 160),
              _hero(actionsFor: null),
              const SizedBox(height: 240),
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
          );
          if (group == 'inside it') {
            column = FocusGroup(
              id: 'page',
              kind: FocusGroupKind.list,
              child: column,
            );
          }
          Widget page = SingleChildScrollView(child: column);
          if (group == 'round the scroll view') {
            page = FocusGroup(
              id: 'page',
              kind: FocusGroupKind.list,
              child: page,
            );
          }
          await pumpKit(
            tester,
            _firstFocusOnArt(page),
            preset: FormFactorPreset.tv,
          );
          final position = tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position;
          await _firstFocus(tester);
          expect(position.pixels, 0);
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('row.below');
          expect(position.pixels, greaterThan(0));
          await press(tester, 'U');
          await tester.pumpAndSettle();
          expectFocus('hero.art');
          expect(position.pixels, 0);
        },
      );
    }

    testWidgets(
      'in RTL Left pages forward and Right on slide 1 reaches the edge rule',
      (tester) async {
        final hook = _Hook(tester);
        final edges = <TraversalDirection>[];
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            onEdge: (direction) {
              edges.add(direction);
              return false;
            },
            child: _top(_hero()),
          ),
          preset: FormFactorPreset.tv,
          direction: TextDirection.rtl,
        );
        await _focusArt(tester);
        for (final (key, title) in [
          ('L', 'Lumen'),
          ('L', 'Night Tide'),
          ('L', 'Night Tide'),
          ('R', 'Lumen'),
          ('R', 'Glass Harbor'),
        ]) {
          await press(tester, key);
          await _toRest(tester, hook);
          expect(_title(tester), title);
          expectFocus('hero.art');
        }
        expect(edges, isEmpty);
        await press(tester, 'R');
        await _toRest(tester, hook);
        expect(edges, [TraversalDirection.right]);
        expect([_title(tester), hook.count(_start)], ['Glass Harbor', 4]);
      },
    );
  });

  group('the structure', () {
    testWidgets(
      'the slots keep their elements across a change, and each is still a RepaintBoundary',
      (tester) async {
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides: _three)),
          preset: FormFactorPreset.tv,
          around: _scope(NeverAnsweringCacheManager()),
        );
        await _focusArt(tester);
        final slots = [tester.element(_slot(0)), tester.element(_slot(1))];
        final artworks = [
          tester.element(_slotArtwork(0)),
          tester.element(_slotArtwork(1)),
        ];
        void check(String when) {
          for (final i in [0, 1]) {
            expect(tester.element(_slot(i)), same(slots[i]), reason: when);
            expect(
              tester.element(_slotArtwork(i)),
              same(artworks[i]),
              reason: when,
            );
            // FadeTransition › TickerMode › RepaintBoundary › Stack › NfArtwork.
            final fade = tester.widget<FadeTransition>(_slot(i));
            final boundary = (fade.child! as TickerMode).child;
            expect(boundary, isA<RepaintBoundary>(), reason: when);
            expect(
              (boundary as RepaintBoundary).child,
              isA<Stack>(),
              reason: when,
            );
            expect(
              tester.renderObject(
                find.descendant(
                  of: _slot(i),
                  matching: find.byType(RepaintBoundary),
                ),
              ),
              isA<RenderRepaintBoundary>(),
              reason: when,
            );
          }
          expect(
            tester.renderObject(find.byType(NfHero)),
            isA<RenderRepaintBoundary>(),
            reason: when,
          );
        }

        // Forward twice, and back by one through a frame of its own.
        for (final key in [_right, _right, _left]) {
          await _send(tester, key);
          await tester.pump();
          check('at the start');
          await tester.pump(const Duration(milliseconds: 200));
          check('in the fade');
          await _until(tester, hook, _fadeEnd);
          check('at the fade\'s end');
          await _toRest(tester, hook);
          check('settled');
        }
        expect(_title(tester), 'Lumen');
      },
    );

    testWidgets(
      'no node over the art offers a scroll action: the fling\'s detector adds nothing to semantics, and the art is one button',
      (tester) async {
        // Ruling 3C-60, M6: the detector's own semantics would offer a reader
        // a scroll left and right, which page nothing, since the drag end it
        // makes carries no velocity.
        final handle = tester.ensureSemantics();
        await pumpKit(tester, _top(_hero(onOpen: (_) {})));
        final art = tester.getRect(_art);
        final node = tester.getSemantics(_artControl());
        // The art's own node covers the art: the rects are read alike.
        expect(_logicalRect(tester, node), rectMoreOrLessEquals(art));
        expect(
          [
            node.childrenCount,
            node.getSemanticsData().hasAction(SemanticsAction.increase),
          ],
          [0, isTrue],
        );
        expect(
          find.semantics.byPredicate(
            (candidate) =>
                _scrolls.any(candidate.getSemanticsData().hasAction) &&
                _logicalRect(tester, candidate).overlaps(art),
          ),
          findsNothing,
        );
        handle.dispose();
      },
    );

    testWidgets(
      'under Reduce Motion a page still fades over 400 ms, and nothing scales or moves',
      (tester) async {
        // Reduce Motion as pumpKit sets it, which runs a controller of the
        // normal behaviour at a twentieth of its length: the fade's own keeps
        // its 400 ms (`AnimationBehavior.preserve`).
        final hook = _Hook(tester);
        await pumpKit(
          tester,
          _top(_hero(slides: _three)),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
          around: _scope(NeverAnsweringCacheManager()),
        );
        await _focusArt(tester);
        await _send(tester, _right);
        await tester.pump();
        expect(_slotState(tester, 1).opacity, 0.0);
        // Nothing of the hero scales or moves while it fades.
        expect(await movingBoxes(tester), isEmpty);
        for (final scale in tester.widgetList<AnimatedScale>(
          find.descendant(
            of: find.byType(NfHero),
            matching: find.bySubtype<AnimatedScale>(),
          ),
        )) {
          expect([scale.scale, scale.duration], [1.0, Duration.zero]);
        }
        expect(_contentUnderAFade(tester), isFalse);
        // 80 ms in: not done at 399 ms, done at 400.
        await tester.pump(const Duration(milliseconds: 319));
        expect(_slotState(tester, 1).opacity, lessThan(1.0));
        expect(hook.phases, [_start]);
        await tester.pump(const Duration(milliseconds: 1));
        expect(_slotState(tester, 1).opacity, 1.0);
        await _toRest(tester, hook);
        expect(hook.phases, [_start, _fadeEnd, _settled]);
        expect(_slotState(tester, 0).opacity, 0.0);
      },
    );
  });
}

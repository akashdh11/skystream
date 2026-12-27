import 'dart:async' show runZonedGuarded;
import 'dart:ui' as ui show Image;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart'
    show MethodCall, MissingPluginException, PlatformException, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry, ReleasableArtwork;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart' show FakeArtworkCacheManager;
import '../support/kit_harness.dart';

void main() {
  // The image cache is the app's one, and every test shares it: `configure`
  // resizes it, and what these tests count is in it. Each test leaves it as
  // Flutter makes it, and empty.
  tearDown(
    () => PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages()
      ..maximumSize = 1000
      ..maximumSizeBytes = 100 << 20,
  );

  testWidgets(
    "configure sizes the image cache and can cap Skia's resource cache",
    (tester) async {
      final calls = <MethodCall>[];
      _answerSkia(tester, (call) async {
        calls.add(call);
        return null;
      });
      ArtworkMemoryPolicy.configure(maxBytes: 42 << 20);
      final c = PaintingBinding.instance.imageCache;
      expect(
        [c.maximumSizeBytes, c.maximumSize, calls.length],
        [42 << 20, 300, 0],
      );
      ArtworkMemoryPolicy.configure(
        maxBytes: 42 << 20,
        maxEntries: 120,
        gpuResourceCacheBytes: 32 << 20,
      );
      expect(
        [c.maximumSize, calls.single.method, calls.single.arguments],
        [120, 'Skia.setResourceCacheMaxBytes', 32 << 20],
      );
    },
  );

  /// Calls `configure` with a cap for Skia's cache, as the app does on a device
  /// with little RAM, and says whether it returned and which errors it left
  /// uncaught.
  Future<({bool returned, List<Object> uncaught})> configureWithSkiaCap(
    WidgetTester tester,
  ) async {
    var returned = false;
    final uncaught = await _uncaughtErrors(tester, () {
      ArtworkMemoryPolicy.configure(
        maxBytes: 42 << 20,
        gpuResourceCacheBytes: 32 << 20,
      );
      returned = true;
    });
    return (returned: returned, uncaught: uncaught);
  }

  // `configure` does not wait for the engine's answer, so an error in it has no
  // caller to go to: the one that is expected, a platform with no handler for
  // the channel, has to be caught where the call is made.
  testWidgets(
    'a platform with no Skia channel is not an error: the cache is sized, and nothing is left uncaught',
    (tester) async {
      _answerSkia(tester, (call) async => throw MissingPluginException());
      final done = await configureWithSkiaCap(tester);
      expect(
        [
          done.returned,
          done.uncaught,
          PaintingBinding.instance.imageCache.maximumSizeBytes,
        ],
        [true, isEmpty, 42 << 20],
      );
    },
  );

  // Only that one exception is expected. Anything else the channel says is a
  // fault, and is reported where an uncaught error is, and not swallowed.
  testWidgets(
    'any other error of the Skia channel is reported, and configure has returned all the same',
    (tester) async {
      _answerSkia(tester, (call) async => throw PlatformException(code: 'gpu'));
      final done = await configureWithSkiaCap(tester);
      expect(
        [
          done.returned,
          done.uncaught,
          PaintingBinding.instance.imageCache.maximumSizeBytes,
        ],
        [
          true,
          [isA<PlatformException>()],
          42 << 20,
        ],
      );
    },
  );

  /// Memory pressure, for any motion setting and text direction: one artwork is
  /// shown, another is hidden and well inside its second, and the pressure lets
  /// the hidden one go at once and empties the cache.
  Future<void> pressureReleasesHiddenArtwork(
    WidgetTester tester, {
    bool reduceMotion = false,
    TextDirection direction = TextDirection.ltr,
  }) async {
    final shown = ValueNotifier(true);
    final cache = await cacheFor(tester, [u, otherUrl]);
    await scoped(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          posterArtwork,
          hideable(
            shown,
            const NfArtwork(
              url: otherUrl,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
            ),
          ),
        ],
      ),
      reuse: cache,
      reduceMotion: reduceMotion,
      direction: direction,
    );
    await settle(tester);
    shown.value = false;
    // Well inside the 1 s grace.
    await tester.pump(const Duration(milliseconds: 200));
    ArtworkMemoryPressureObserver().didHaveMemoryPressure();
    await tester.pump();
    final c = PaintingBinding.instance.imageCache;
    expect([c.currentSize, c.liveImageCount], [0, 0]);
    expect(
      [
        artworkImageAt(0).evaluate().length,
        artworkImageAt(1).evaluate().length,
      ],
      [1, 0],
    );
    // The visible artwork keeps painting what it shows: its own `Image` holds
    // the picture, whatever the cache forgot, and the frames after the pressure
    // (in which the cache lets go of what it held) do not take it away.
    await tester.pump(const Duration(milliseconds: 16));
    final picture = tester
        .widget<RawImage>(
          find.descendant(
            of: find.byType(NfArtwork).first,
            matching: find.byType(RawImage),
          ),
        )
        .image;
    expect([picture != null, picture?.debugDisposed], [true, false]);
    expect(
      tester.renderObject(find.byType(NfArtwork).first),
      paints..something(pictureAt(1)),
    );
  }

  testWidgets(
    'memory pressure: hidden artwork lets go at once, the cache empties, visible artwork keeps painting',
    (tester) => pressureReleasesHiddenArtwork(tester),
  );

  // Under Reduce Motion a visible `Image` stops listening after its first frame
  // (1F Ruling 2), so the cache does not count what it shows live; and a hidden
  // `Image` that resolves its provider again, as it does when its ticker mode
  // changes, has the cache track its key as live with nothing listening (1F
  // Ruling 19). That entry goes either through `clearLiveImages()` or through
  // the release's own eviction after the frame, so this variant cannot tell the
  // two apart: the default-motion variants are what pin `clearLiveImages()`.
  testWidgets(
    'memory pressure: hidden artwork lets go at once, the cache empties, visible artwork keeps painting, under Reduce Motion',
    (tester) => pressureReleasesHiddenArtwork(tester, reduceMotion: true),
  );

  testWidgets(
    'memory pressure: hidden artwork lets go at once, the cache empties, visible artwork keeps painting, right to left',
    (tester) =>
        pressureReleasesHiddenArtwork(tester, direction: TextDirection.rtl),
  );

  // The artwork lets go before the cache is cleared. Both orders end in the
  // same cache, so the only place to see it is the moment the registry asks an
  // artwork to let go.
  testWidgets('asks artwork to let go before it clears the cache', (
    tester,
  ) async {
    await scoped(tester, posterArtwork);
    await settle(tester);
    final c = PaintingBinding.instance.imageCache;
    expect([c.currentSize, c.liveImageCount], [1, 1]);
    final seen = <List<int>>[];
    final spy = _AskedToLetGo(
      () => seen.add([c.currentSize, c.liveImageCount]),
    );
    ArtworkRegistry.attach(spy);
    addTearDown(() => ArtworkRegistry.detach(spy));
    ArtworkMemoryPressureObserver().didHaveMemoryPressure();
    expect(seen, [
      [1, 1],
    ]); // asked while the cache still held the picture
    expect([c.currentSize, c.liveImageCount], [0, 0]);
  });

  // What the clear is for: the decodes that the cache keeps for artwork that is
  // gone, for a rail that is scrolled back (1F Ruling 18). The cache lets go of
  // its hold on them in a callback after the next frame, and nothing was hidden
  // here for a release to ask for one: the frame is the observer's own request
  // (1F Ruling 27).
  testWidgets(
    'memory pressure frees what the cache kept for artwork that is gone, in the next frame',
    (tester) async {
      await scoped(tester, posterArtwork);
      await settle(tester);
      await tester.pumpAndSettle();
      final picture = shownRaw(tester).image!;
      await pumpKit(tester, const SizedBox());
      final c = PaintingBinding.instance.imageCache;
      expect(
        [c.currentSize, picture.debugGetOpenHandleStackTraces()],
        [1, isNotEmpty],
      );
      // No frame is on its way, so one that is scheduled after the call is the
      // call's own, and a single `pump` is all that the handles wait for.
      expect(tester.binding.hasScheduledFrame, isFalse);
      ArtworkMemoryPressureObserver().didHaveMemoryPressure();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      expect(
        [
          c.currentSize,
          c.liveImageCount,
          picture.debugGetOpenHandleStackTraces(),
        ],
        [0, 0, isEmpty],
      );
    },
  );

  // A released artwork lets go of its `Image` in its next build, and the cache
  // lets go of what it drops in a callback after the next frame. While the app
  // is hidden or paused frames are off: `scheduleFrame`, which every `setState`
  // and `ensureVisualUpdate` end in, schedules none, and a warning would free
  // nothing until the app came back (1F Ruling 27). The observer forces one.
  testWidgets(
    'memory pressure asks for a frame, a forced one while frames are off',
    (tester) async {
      final observer = ArtworkMemoryPressureObserver();
      // Frames on, and nothing mounted that a release or a clear could ask a frame
      // for: one that is scheduled after the call is the call's own.
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.hasScheduledFrame, isFalse);
      observer.didHaveMemoryPressure();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      // Frames off, and an artwork hidden and well inside its second.
      final shown = ValueNotifier(true);
      await scoped(tester, hideable(shown, posterArtwork));
      await settle(tester);
      await tester.pumpAndSettle();
      final picture = shownRaw(tester).image!;
      shown.value = false;
      await tester.pump(); // hidden: its second starts
      await tester.pump(const Duration(milliseconds: 200));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      expect(
        [tester.binding.framesEnabled, tester.binding.hasScheduledFrame],
        [false, false],
      );
      observer.didHaveMemoryPressure();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      // That one frame built the surface in the artwork's place, and let the
      // cache go of what it held, and nothing asks for another.
      expect(
        [
          artworkImage().evaluate().length,
          picture.debugGetOpenHandleStackTraces(),
          tester.binding.hasScheduledFrame,
        ],
        [0, isEmpty, false],
      );
    },
  );

  // A characterisation of `ensureVisualUpdate`, which adds no frame to one that
  // is being drawn: a call in the middle of a build, here, is served by the frame
  // it comes in, for the callbacks that the clear leaves run when that frame
  // ends. Whether a frame is scheduled is read inside the build, before and
  // after the call: replacing the tree schedules one of its own, which would
  // hide the call's.
  //
  // It is not a promise that a call inside a build is supported. It is not,
  // while hidden artwork exists: the release of that artwork is a `setState`,
  // and Flutter throws "setState() or markNeedsBuild() called during build".
  // This tree has none that stays mounted, so there is none to throw.
  testWidgets(
    'memory pressure in the middle of a frame is served by that frame, and asks for no other',
    (tester) async {
      await scoped(tester, posterArtwork);
      await settle(tester);
      await tester.pumpAndSettle();
      final picture = shownRaw(tester).image!;
      SchedulerPhase? phase;
      var scheduled = <bool>[];
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            if (phase == null) {
              phase = tester.binding.schedulerPhase;
              final before = tester.binding.hasScheduledFrame;
              ArtworkMemoryPressureObserver().didHaveMemoryPressure();
              scheduled = [before, tester.binding.hasScheduledFrame];
            }
            return const SizedBox();
          },
        ),
      );
      expect(
        [phase, scheduled, picture.debugGetOpenHandleStackTraces()],
        [
          SchedulerPhase.persistentCallbacks,
          [false, false],
          isEmpty,
        ],
      );
    },
  );

  // A failed artwork shows its failed placeholder, builds no `Image` and is never
  // released (1F Ruling 22), and the cache holds nothing of it, so the pressure
  // has nothing to take and nothing to start: no request is made again, whether
  // the artwork is shown, hidden and inside its second (where only the
  // pressure's release could let it go), or hidden for longer.
  testWidgets(
    'a failed artwork keeps its failed placeholder through pressure, visible and hidden, with no new request',
    (tester) async {
      final shown = ValueNotifier(true);
      final cache = await scoped(
        tester,
        hideable(
          shown,
          const NfArtwork(
            url: missingUrl,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
          ),
        ),
      );
      await settle(tester);
      final glyph = find.byIcon(NfIcons.imageOff, skipOffstage: false);
      Future<void> pressure() async {
        ArtworkMemoryPressureObserver().didHaveMemoryPressure();
        await tester.pump();
        await settle(tester);
      }

      expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
      await pressure(); // shown
      expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
      shown.value = false;
      await tester.pump(); // hidden: its second starts
      await tester.pump(const Duration(milliseconds: 200));
      await pressure(); // hidden, and inside its second
      expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
      await tester.pump(const Duration(seconds: 2));
      await pressure(); // hidden, and its second is long over
      expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
      shown.value = true;
      await tester.pump();
      await settle(tester); // shown again
      expect([glyph.evaluate().length, cache.requests.length], [1, 1]);
    },
  );

  // A load that is on its way when the pressure comes: the cache lets go of its
  // own claim on it, and the artwork that waits for the picture still gets it,
  // and paints it. The cache keeps nothing of it.
  testWidgets(
    'a load in flight when pressure lands keeps painting when it lands, uncached',
    (tester) async {
      final cache = await scoped(tester, posterArtwork);
      // No real time has passed, so the file is not read: the load is on its way.
      final c = PaintingBinding.instance.imageCache;
      expect([c.pendingImageCount, c.liveImageCount, c.currentSize], [1, 1, 0]);
      ArtworkMemoryPressureObserver().didHaveMemoryPressure();
      expect([c.pendingImageCount, c.liveImageCount, c.currentSize], [0, 0, 0]);
      await tester.pump();
      await settle(tester);
      await tester.pumpAndSettle(); // the fade is over
      expect(artworkRender(tester), paints..something(pictureAt(1)));
      expect(
        [
          c.pendingImageCount,
          c.liveImageCount,
          c.currentSize,
          cache.requests.length,
        ],
        [0, 0, 0, 1],
      );
    },
  );

  // `trimUnshown` (1F Ruling 33): 1G calls it when the player comes on top, so
  // that the browse images nothing shows are freed before playback. It is the
  // image cache's `clear()` and a frame, and no more: what an artwork shows
  // stays live, and keeps painting from its own handle.
  group('trimUnshown', () {
    /// A visible poster of [u], and a second artwork of [otherUrl] that the
    /// returned notifier unmounts: its decode stays in the image cache, for a
    /// rail that is scrolled back. The first picture and the second's are read
    /// once both have faded in.
    Future<
      ({
        ValueNotifier<bool> second,
        ui.Image visible,
        ui.Image gone,
        FakeArtworkCacheManager cache,
      })
    >
    pumpVisibleAndGone(WidgetTester tester) async {
      final second = ValueNotifier(true);
      final cache = await cacheFor(tester, [u, otherUrl]);
      await scoped(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            posterArtwork,
            ValueListenableBuilder<bool>(
              valueListenable: second,
              builder: (context, on, _) => on
                  ? const NfArtwork(
                      url: otherUrl,
                      kind: ArtworkKind.poster,
                      width: 112,
                      height: 168,
                    )
                  : const SizedBox(),
            ),
          ],
        ),
        reuse: cache,
      );
      await settle(tester);
      await tester.pumpAndSettle();
      ui.Image pictureOf(int index) => tester
          .widget<RawImage>(
            find.descendant(
              of: find.byType(NfArtwork).at(index),
              matching: find.byType(RawImage),
            ),
          )
          .image!;
      return (
        second: second,
        visible: pictureOf(0),
        gone: pictureOf(1),
        cache: cache,
      );
    }

    testWidgets(
      'frees what the cache kept for artwork that is gone, in the next frame, and an artwork that shows its picture keeps painting it, live',
      (tester) async {
        final pumped = await pumpVisibleAndGone(tester);
        pumped.second.value = false;
        await tester.pump();
        final c = PaintingBinding.instance.imageCache;
        // Two decodes are kept, and one of them is shown.
        expect(
          [
            c.currentSize,
            c.liveImageCount,
            pumped.gone.debugGetOpenHandleStackTraces(),
          ],
          [2, 1, isNotEmpty],
        );
        // No frame is on its way, so the one that comes is the call's own.
        expect(tester.binding.hasScheduledFrame, isFalse);
        ArtworkMemoryPolicy.trimUnshown();
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump();
        // The cache keeps nothing, and the gone picture has no handle left. The
        // shown one is still live, and still painted from its own handle.
        expect(
          [
            c.currentSize,
            c.liveImageCount,
            pumped.gone.debugGetOpenHandleStackTraces(),
            pumped.visible.debugDisposed,
          ],
          [0, 1, isEmpty, false],
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.renderObject(find.byType(NfArtwork)),
          paints..something(pictureAt(1)),
        );
        expect(pumped.cache.requests.length, 2); // nothing was fetched again
      },
    );

    // It is `clear()` and a frame, and not the pressure observer's whole answer:
    // hidden artwork keeps what it shows until its own second is over.
    testWidgets(
      'does not release hidden artwork: it lets go when its second is over, as it does without a trim',
      (tester) async {
        final shown = ValueNotifier(true);
        await scoped(tester, hideable(shown, posterArtwork));
        await settle(tester);
        await tester.pumpAndSettle();
        shown.value = false;
        await tester.pump(); // hidden: its second starts
        await tester.pump(const Duration(milliseconds: 200));
        final picture = shownRaw(tester).image!;
        ArtworkMemoryPolicy.trimUnshown();
        await tester.pump();
        expect(
          [artworkImage().evaluate().length, picture.debugDisposed],
          [1, false],
        );
        // Its second is not cut short, and the end of it releases as it always
        // does.
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump();
        expect(artworkImage().evaluate().length, 0);
      },
    );

    // The frame is what lets the cache dispose its handles (1F Ruling 27), and
    // frames are off while the app is hidden: the request is forced then.
    testWidgets('asks for a frame, a forced one while frames are off', (
      tester,
    ) async {
      final pumped = await pumpVisibleAndGone(tester);
      pumped.second.value = false;
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      expect(
        [tester.binding.framesEnabled, tester.binding.hasScheduledFrame],
        [false, false],
      );
      ArtworkMemoryPolicy.trimUnshown();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      expect(pumped.gone.debugGetOpenHandleStackTraces(), isEmpty);
    });
  });

  // 1G's `MemoryPressureBus` calls the observer; nothing else does. Flutter's
  // own response to the system's message runs whether or not it is added.
  testWidgets(
    'does not register itself: the binding calls it once it is added, and not before',
    (tester) async {
      final shown = ValueNotifier(true);
      await scoped(tester, hideable(shown, posterArtwork));
      await settle(tester);
      shown.value = false;
      await tester.pump(); // hidden: its second starts
      final observer = ArtworkMemoryPressureObserver();
      Future<void> systemSaysMemoryIsLow() async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.system.name,
          SystemChannels.system.codec.encodeMessage(<String, dynamic>{
            'type': 'memoryPressure',
          }),
          (_) {},
        );
        await tester.pump();
      }

      // Made, and not added: the artwork is still inside its second.
      await systemSaysMemoryIsLow();
      expect(artworkImage().evaluate().length, 1);
      tester.binding.addObserver(observer);
      addTearDown(() => tester.binding.removeObserver(observer));
      await systemSaysMemoryIsLow();
      expect(artworkImage().evaluate().length, 0);
    },
  );

  // The registry stays the kit's own (1F Ruling 3), and the file is exported with
  // a `show` list, as the other artwork files are.
  test('the barrel exports the two memory names, with a show list, and keeps the registry and the release mixin to the kit', () {
    final exports = barrelExports();
    expect(exports['src/artwork/artwork_memory.dart'], {
      'ArtworkMemoryPolicy',
      'ArtworkMemoryPressureObserver',
    });
    expect(
      exports.keys.where(
        (path) =>
            path.endsWith('artwork_registry.dart') ||
            path.endsWith('artwork_release.dart'),
      ),
      isEmpty,
    );
  });
}

/// Answers the Skia channel with [handler], and takes the answer away when the
/// test ends: flutter_test keeps a mock handler from one test to the next.
void _answerSkia(
  WidgetTester tester,
  Future<Object?>? Function(MethodCall call) handler,
) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.skia, handler);
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.skia, null),
  );
}

/// The errors that [body], or what it started, leaves uncaught.
///
/// The test's own zone fails the test on one, so what is meant to leave one
/// runs in a zone of its own. Microtasks run before the errors are read.
Future<List<Object>> _uncaughtErrors(
  WidgetTester tester,
  void Function() body,
) async {
  final errors = <Object>[];
  runZonedGuarded(body, (error, stack) => errors.add(error));
  await tester.idle();
  return errors;
}

/// An artwork on the registry's list that says when it is asked to let go.
class _AskedToLetGo implements ReleasableArtwork {
  _AskedToLetGo(this.onRelease);

  final void Function() onRelease;

  @override
  void releaseIfHidden() => onRelease();
}

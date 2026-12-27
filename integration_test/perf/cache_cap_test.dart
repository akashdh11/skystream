// The image cache's cap, measured (plan 3B, Ruling 3B-23): D7's two floors,
// "no re-decodes on scroll-back" and "one hero backdrop", as a measurement of
// TV-low's cap, kTvLowImageCacheMb (plan 3E's lever 2, Rulings 3E-24 and
// 3E-28, N9): the cap of a TV of the low RAM class, whose hero decodes its
// backdrops at kTvLowBackdropDecodeScale, ¾ of their drawn width, as Home's
// hero does there. It holds the kit's hero-and-rails screen (plan 3C, Ruling
// 3C-25) at three slides, KitHeroRailsPerfScreen(slides: 3, posters: 20,
// backdropDecodeScale: kTvLowBackdropDecodeScale), the rail focused, so that
// the hero rotates. With three slides the next backdrop is held by the image
// cache alone until its change, precached over what the rail has decoded
// (F§3.7). After the hero's first change settles, Right is held to card 19
// and Left back to card 0, at 200 ms a card: a walk of about 8 s, which spans
// a change.
//
// Its cap is set with ArtworkMemoryPolicy.configure before the pump: n MiB
// when the drive passes --dart-define=PERF_IMAGE_CACHE_MB=n, n a whole number
// above 0, and else, with no define or any other value, the cap the app gives
// TV-low at the view's size, lowClassImageCacheBytes(kTvLowImageCacheMb,
// <the view's physical size>, ceilingMb: 96): the suite starts no app to read
// the device's RAM, and at 1080p the bound never acts. The low class's other
// devices keep kLowClassImageCacheMb, which plan 3B's exit measured here with
// whole backdrops (Ruling 3B-72).
//
// It reports cache_cap:
// - mb: the cap, in MiB;
// - changes: the hero's changes started in the walk. The test fails at 0,
//   before it reports, since such a walk held no backdrop;
// - poster_redecodes: the loads that missed the cache again for a poster, over
//   the whole test. For each label of CountingImageCache.loadsByLabel that
//   holds `/poster/`, its misses beyond the first. A label is the loaded
//   image's debugLabel, its URL and its resize (F§5.5), since a cache key
//   cannot tell a poster from a backdrop, so a backdrop's planned
//   re-precache, a cycle later, never counts (Ruling 3B-33, I4);
// - backdrop_misses: the walk's changes that add no record of a `/backdrop/`
//   URL to ArtworkDecodeAudit.records between their start and their settled.
//   The audit's length is taken at each start, through HeroChanges' onPhase,
//   with no URL bookkeeping (Ruling 3B-33, M18). A precache the cache let go
//   shows the slide's surface and fetches nothing (Ruling 3C-6), so it leaves
//   no record.
// With no define it expects both counts at 0, as cache_cap.poster_redecodes
// and cache_cap.backdrop_misses do on TV-low in tool/perf/budgets.yaml. With
// one it only reports, so that a cap below the floor can be read.
//
// Plan 3E's exit chooses TV-low's cap at 1080p on the TV emulator: three
// runs at each candidate, and the least whose three read both counts at 0
// (Task 3E-13's Step 5; tool/perf/README.md, "The cache's cap").
// run_android.sh drives it as it drives every suite, with no define, so each
// Android run measures the cap the app ships, at its display, and
// tool/perf/require/android.txt requires its four metrics.
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md). On Android,
// --keep-app-running keeps the drive from uninstalling, as it ends, an app id
// it worked out before the build: on a fresh tree, the production app's. The
// force-stop then stops the app it leaves running. At a candidate cap, here
// 24 MiB:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview \
//   --dart-define=PERF_IMAGE_CACHE_MB=24 \
//   --no-dds --keep-app-running --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/cache_cap_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// With none, the cap the app ships, and the expects:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/cache_cap_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// At 1080p each drive goes under tool/perf/at_1080p.sh, which force-stops the
// app itself (tool/perf/README.md, "At 1080p"). On macOS, the same with
// -d macos, and without --keep-app-running and the force-stop.

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkDecodeAudit, ArtworkMemoryPolicy, NfHero, NfHeroTransitionPhase;
import 'package:sky_core/sky_core.dart'
    show kTvLowBackdropDecodeScale, kTvLowImageCacheMb;
import 'package:sky_test/sky_test.dart' show expectFocus, hold;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show lowClassImageCacheBytes;

import 'support/hero_changes.dart';
import 'support/hero_rails_screen.dart';
import 'support/kit_rail_screen.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';

/// The cap a drive asks for, as `--dart-define=PERF_IMAGE_CACHE_MB=<n>`: n MiB
/// when n is a whole number above 0. Empty when the drive passes none.
const _capDefine = String.fromEnvironment('PERF_IMAGE_CACHE_MB');

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('a walk over the rail under a three-slide hero, across a '
      'change, decodes no poster again and shows every backdrop', (
    tester,
  ) async {
    // The rail's cards, and the hero's slides, each with a picture of its own.
    const cards = 20;
    // Three slides: the next backdrop is held by the cache alone until its
    // change.
    const slides = 3;
    // The define's cap, or none for anything but a whole number above 0.
    final definedMb = switch (int.tryParse(_capDefine)) {
      final mb? when mb > 0 => mb,
      _ => null,
    };
    final capBytes = definedMb != null
        ? definedMb << 20
        : lowClassImageCacheBytes(
            kTvLowImageCacheMb,
            tester.view.physicalSize,
            ceilingMb: 96,
          );
    final served = await PosterServer.start(count: cards, backdrops: slides);
    addTearDown(served.close);
    // Emptied, so every first load of a poster or a backdrop is a fetch and a
    // decode.
    await perfCacheManager.emptyCache();
    final cache = binding.imageLoads;
    final (bytesBefore, entriesBefore) = (
      cache.maximumSizeBytes,
      cache.maximumSize,
    );
    addTearDown(
      () => ArtworkMemoryPolicy.configure(
        maxBytes: bytesBefore,
        maxEntries: entriesBefore,
      ),
    );
    ArtworkMemoryPolicy.configure(maxBytes: capBytes);
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    // Every miss from the first frame on: poster_redecodes is the whole
    // test's.
    cache.resetLoads();
    // backdrop_misses: each change that starts in the walk notes how many
    // records the audit holds, and at its settled it misses its backdrop
    // when none of those added since is a backdrop's. A change still open as
    // the walk ends is judged at its settled.
    var walking = false;
    int? openedAt;
    var backdropMisses = 0;
    final changes = HeroChanges.install(
      onPhase: (phase) {
        switch (phase) {
          case NfHeroTransitionPhase.start:
            if (walking) openedAt = ArtworkDecodeAudit.records.length;
          case NfHeroTransitionPhase.fadeEnd:
            break;
          case NfHeroTransitionPhase.settled:
            final from = openedAt;
            openedAt = null;
            if (from != null &&
                !ArtworkDecodeAudit.records
                    .skip(from)
                    .any((r) => r.url.contains('/backdrop/'))) {
              backdropMisses++;
            }
        }
      },
    );
    addTearDown(changes.uninstall);
    await tester.pumpWidget(
      KitHeroRailsPerfScreen(
        posterBaseUrl: served.baseUrl,
        cacheManager: perfCacheManager,
        slides: slides,
        posters: cards,
        // TV-low's backdrops, whose cap this measures (plan 3E's lever 2).
        backdropDecodeScale: kTvLowBackdropDecodeScale,
      ),
    );
    // Under Reduce Motion the hero would not change slide, and the walk would
    // span no change.
    expectAnimationsOn(
      tester,
      find.byType(NfHero),
      why: 'the walk would span no slide change',
    );
    // The first change. From its settled the next backdrop is precached, and
    // held by the cache alone until the next change, in the walk.
    await changes.untilSettled(within: const Duration(seconds: 20));
    final startedBefore = changes.started;
    walking = true;
    // As in the decode suite: each hold ends on the rail's last card, or its
    // first, each card on screen long enough to show its picture.
    await hold(
      tester,
      'R',
      repeats: cards - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    expectFocus('perf-rail.${cards - 1}');
    await hold(
      tester,
      'L',
      repeats: cards - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    expectFocus('perf-rail.0');
    walking = false;
    final walked = changes.started - startedBefore;
    // A change still open as the walk ends is the walk's: its settled judges
    // its backdrop. None can start while it is open.
    if (changes.changing) {
      await changes.untilSettled(within: const Duration(seconds: 2));
    }
    final posterRedecodes = [
      for (final MapEntry(key: label, value: misses)
          in cache.loadsByLabel.entries)
        if (label.contains('/poster/')) misses - 1,
    ].fold(0, (sum, again) => sum + again);
    // A walk with no change in it held no backdrop: it fails before it
    // reports, so that a run that measured nothing reads as missing.
    expect(
      walked,
      greaterThan(0),
      reason:
          'no slide change started in the walk, so the cap held no backdrop '
          'through it',
    );
    reportPerf(binding, 'cache_cap', {
      'mb': capBytes / (1 << 20),
      'changes': walked,
      'poster_redecodes': posterRedecodes,
      'backdrop_misses': backdropMisses,
    });
    if (definedMb == null) {
      expect(
        posterRedecodes,
        0,
        reason:
            'cache_cap.poster_redecodes: the cap let go of posters the walk '
            'came back to, and they were decoded again',
      );
      expect(
        backdropMisses,
        0,
        reason:
            'cache_cap.backdrop_misses: $backdropMisses of $walked changes in '
            'the walk showed no backdrop, the cap having let go of the '
            'precache',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}

// Decode sizes on a device: every poster on the kit's 50-card rail decodes at
// the size it is drawn at, plus 5 % at most (spec §7). 1F's
// ArtworkDecodeAudit records each decode when its poster first shows. The test
// holds Right to the rail's last card, checks that the audit saw every poster,
// and checks every record's box, decoded width and excess (decode.*).
//
// Then the same over the kit's hero-and-rails screen (plan 3C, Ruling 3C-25):
// its hero's two backdrops, served at 4,096 px (Ruling 3C-39), and its rail's
// 20 posters. The test waits for the hero's first change, which shows the
// second backdrop from its precache at the incoming slot's box, and holds
// Right to the last card. The latest record of each of the 22 URLs is checked:
// a backdrop's box is the hero's laid-out art, on a TV a card a gutter in from
// each side and 280 dp tall (plan 3S, decision 6), decoded as a cover fit of a
// 16:9 picture, and a poster's the poster's. It reports decode_hero_rails,
// with decoded_mb, the bytes those records hold, for 3B's calibration (D7).
//
// The driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout
// is Timeout.none, so each test passes its own. Phase 3's TV checks also run
// it at 1080p (tool/perf/README.md, "At 1080p").
//
// It runs at the device's own pixel ratio, so a TV card on a 2.0 device is
// checked against twice its dp width: the over-ask that the images audit found
// (docs/superpowers/redesign/audit/perf-03-images-memory.md, #3).
//
// It runs only through `flutter drive`, with the flags below. The 1J plan says
// why for each, in Global Constraints, "How the suites run"
// (docs/superpowers/redesign/phase-1/1j-performance-harness.md). On Android,
// --keep-app-running keeps the drive from uninstalling, as it ends, an app id
// it worked out before the build: on a fresh tree, the production app's. The
// force-stop then stops the app it leaves running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/decode_audit_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/decode_audit_test.dart -d macos
// ```

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkDecodeAudit,
        ArtworkDecodeRecord,
        ArtworkKind,
        NfContext,
        NfHero,
        NfRail,
        quantizeDecodeWidth;
import 'package:sky_test/sky_test.dart' show expectFocus, hold;

import 'support/hero_changes.dart';
import 'support/hero_rails_screen.dart';
import 'support/kit_rail_screen.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/poster_server.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('every poster decodes at its drawn size, plus 5 % at most', (
    tester,
  ) async {
    // The rail's cards, each with a poster of its own.
    const cards = 50;
    // Decoded pixels to each drawn pixel at most: the drawn size plus 5 %.
    // It is decode.max_over_drawn_ratio in tool/perf/budgets.yaml.
    const maxOverDrawnRatio = 1.05;
    final posters = await PosterServer.start(count: cards);
    addTearDown(posters.close);
    await perfCacheManager.emptyCache();
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    await tester.pumpWidget(
      KitRailPerfScreen(
        posterBaseUrl: posters.baseUrl,
        cacheManager: perfCacheManager,
        cards: cards,
      ),
    );
    // Perf runs measure with animations on, and every kit suite checks it.
    expectAnimationsOn(tester, find.byType(NfRail));
    await waitForIdle(binding);
    // The key going down moves focus one card, and each repeat one more, so
    // with cards - 2 repeats the hold ends on the last card. A repeat every
    // 200 ms leaves each card on screen long enough to show its picture, and a
    // decode's size doesn't depend on the hold's speed.
    await hold(
      tester,
      'R',
      repeats: cards - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    // The rail builds its cards as they scroll in, so a hold that moved
    // nothing would audit the first screenful alone, and pass.
    expectFocus('perf-rail.${cards - 1}');
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final context = tester.element(find.byType(NfRail));
    final art = context.nf.sizes.poster;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final records = ArtworkDecodeAudit.records
        .where((r) => r.url.startsWith(posters.baseUrl))
        .toList();
    expect(records, isNotEmpty, reason: 'the rail must decode as it scrolls');
    final urls = records.map((r) => r.url).toSet().length;
    reportPerf(binding, 'decode', {
      'max_over_drawn_ratio': records.map((r) => r.excess).reduce(math.max),
      'urls': urls,
    });
    expect(
      urls,
      cards,
      reason:
          'the audit saw $urls of $cards posters: a card scrolled out before '
          'its picture showed, or a fetch failed',
    );
    // The drawn width put on the decode ladder, and never wider than the
    // source, since a decode never scales a picture up.
    final expectedWidth = math.min(
      PosterServer.sourceWidth,
      quantizeDecodeWidth(art.width * dpr),
    );
    // A profile build strips dart:ui's toString, and a Size prints as
    // "Instance of 'Size'", so each reason gives the sides themselves.
    for (final r in records) {
      expect(
        r.box,
        art,
        reason:
            '${r.url} was drawn in a ${r.box.width} × ${r.box.height} dp box, '
            'and a poster is drawn at ${art.width} × ${art.height} dp',
      );
      expect(
        r.decoded.width,
        expectedWidth,
        reason:
            '${r.url} decoded at ${r.decoded.width} × ${r.decoded.height} px, '
            'and a ${art.width} dp poster at DPR $dpr decodes $expectedWidth '
            'px wide',
      );
      expect(
        r.excess,
        lessThanOrEqualTo(maxOverDrawnRatio),
        reason:
            '${r.url} decoded ${r.excess} pixels to each pixel drawn, over the '
            '$maxOverDrawnRatio limit',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('every backdrop and poster of the hero-and-rails screen '
      'decodes at its drawn size, plus 5 % at most', (tester) async {
    // The rail's cards, and the hero's slides, each with a picture of its
    // own.
    const cards = 20;
    const slides = 2;
    // It is decode_hero_rails.max_over_drawn_ratio in tool/perf/budgets.yaml.
    const maxOverDrawnRatio = 1.05;
    final served = await PosterServer.start(count: cards, backdrops: slides);
    addTearDown(served.close);
    await perfCacheManager.emptyCache();
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    final changes = HeroChanges.install();
    addTearDown(() {
      changes.uninstall();
      binding.excluding = null;
    });
    await tester.pumpWidget(
      KitHeroRailsPerfScreen(
        posterBaseUrl: served.baseUrl,
        cacheManager: perfCacheManager,
        slides: slides,
        posters: cards,
      ),
    );
    // Under Reduce Motion the hero would not rotate, and its second
    // backdrop would never show.
    expectAnimationsOn(tester, find.byType(NfHero));
    // The first change shows the second backdrop, precached at the incoming
    // slot's box, so both backdrops have shown.
    await changes.untilSettled(within: const Duration(seconds: 20));
    // As on the 50-card rail: the hold ends on the last card, each card on
    // screen long enough to show its picture.
    await hold(
      tester,
      'R',
      repeats: cards - 2,
      initialDelay: const Duration(milliseconds: 400),
      interval: const Duration(milliseconds: 200),
      wait: realDelay,
    );
    expectFocus('perf-rail.${cards - 1}');
    await waitForIdle(binding, quiet: const Duration(seconds: 2));
    final context = tester.element(find.byType(NfHero));
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // The hero's art as it is laid out: from edge to edge, and on a TV a card,
    // a gutter in from each side.
    final heroArt = Size(
      tester.getSize(find.byType(NfHero)).width -
          2 * NfHero.artFrameOf(context).inset,
      NfHero.heightOf(context),
    );
    final poster = context.nf.sizes.poster;
    final records = ArtworkDecodeAudit.records
        .where((r) => r.url.startsWith(served.baseUrl))
        .toList();
    expect(records, isNotEmpty, reason: 'the screen must decode its art');
    // The latest record of each URL: the decode that shows it now.
    final latest = <String, ArtworkDecodeRecord>{
      for (final r in records) r.url: r,
    };
    reportPerf(binding, 'decode_hero_rails', {
      'max_over_drawn_ratio': records.map((r) => r.excess).reduce(math.max),
      'urls': latest.length,
      'decoded_mb': latest.values.fold<double>(
        0,
        (mb, r) => mb + r.decoded.width * r.decoded.height * 4 / (1 << 20),
      ),
    });
    expect(
      latest.length,
      cards + slides,
      reason:
          'the audit saw ${latest.length} of $cards posters and $slides '
          'backdrops: a card scrolled out before its picture showed, the '
          'second backdrop never showed, or a fetch failed',
    );
    // A cover fit decodes a picture at the width it is drawn at: the box's,
    // or, in a box narrower than the source's shape, the width the box's
    // height gives that shape. That width goes on the decode ladder, and
    // never past the source, since a decode never scales a picture up. A
    // poster's box is its own 2:3. The hero's art is wider than 16:9 on a
    // TV and on the desktop, so a backdrop decodes at the box's width there,
    // and at its height's 16:9 on a phone, the nightly emulator's.
    for (final r in latest.values) {
      final (what, kind, box, source) = r.url.contains('/backdrop/')
          ? (
              "the hero's art",
              ArtworkKind.backdrop,
              heroArt,
              PosterServer.backdropWidth,
            )
          : ('a poster', ArtworkKind.poster, poster, PosterServer.sourceWidth);
      expect(r.kind, kind, reason: r.url);
      final drawn = math.max(box.width, box.height * kind.nominalAspect!);
      final expectedWidth = math.min(source, quantizeDecodeWidth(drawn * dpr));
      // A profile build strips dart:ui's toString, and a Size prints as
      // "Instance of 'Size'", so each reason gives the sides themselves.
      expect(
        r.box,
        box,
        reason:
            '${r.url} was drawn in a ${r.box.width} × ${r.box.height} dp '
            'box, and $what is ${box.width} × ${box.height} dp',
      );
      expect(
        r.decoded.width,
        expectedWidth,
        reason:
            '${r.url} decoded at ${r.decoded.width} × ${r.decoded.height} '
            'px, and $what, drawn $drawn dp wide at DPR $dpr, decodes '
            '$expectedWidth px wide',
      );
    }
    for (final r in records) {
      expect(
        r.excess,
        lessThanOrEqualTo(maxOverDrawnRatio),
        reason:
            '${r.url} decoded ${r.excess} pixels to each pixel drawn, over '
            'the $maxOverDrawnRatio limit',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}

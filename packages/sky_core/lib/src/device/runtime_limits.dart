import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'ram_class.dart';

/// The image cache's cap on the ≤ 2 GB class at a 1080p display, in MB (D7).
///
/// [RuntimeLimits.forDevice] gives it to a device of [RamClass.low] that is no
/// TV, whatever the RAM; a TV of the class gets [kTvLowImageCacheMb]. The app
/// scales it by the display's pixels above 1080p's, bounds it by
/// [imageCacheMbForRam] and never sets less than one backdrop decoded across
/// the display (plan 3B, Ruling 3B-21).
///
/// It is plan 3B's measurement on the TV emulator at 1080p (Rulings 3B-22 and
/// 3B-72): the least of 14, 18, 22, 24, 26 and 28 at which 3C's hero-and-rails
/// screen, at three slides, walked its rail of 20 posters across a slide
/// change with no poster decoded again and every backdrop shown, in each of
/// three runs. The shown and the next backdrop and the 20 posters decode to
/// 22.25 MB: at 22 one poster was decoded again on every walk, and at 14 and
/// 18 eleven or twelve. A new measurement sets it here, in this one line.
const int kLowClassImageCacheMb = 24;

/// The fraction of its drawn width that a hero's backdrop is decoded at on
/// TV-low, a TV of the low RAM class: ¾ (plan 3E's lever 2, Ruling 3E-24).
/// Under the hero's scrim a backdrop decoded at ¾ looks the same, and holds
/// about 44 % less, ¾ of each side. Every other device decodes its backdrops
/// whole.
const double kTvLowBackdropDecodeScale = 0.75;

/// The image cache's cap on TV-low, a TV of the ≤ 2 GB class, at a 1080p
/// display, in MB (plan 3E, Rulings 3E-24 and 3E-28, N9): TV-low's own, as its
/// hero's backdrops decode at [kTvLowBackdropDecodeScale], so its floors are
/// met with smaller backdrops than [kLowClassImageCacheMb]'s were.
///
/// [RuntimeLimits.forDevice] gives it to a TV of [RamClass.low] whatever the
/// RAM, and the app scales and bounds it as it does the low class's cap.
///
/// Measured 2026-12-02 at 1080p on the TV emulator (Television_4K,
/// `wm size 1920x1080`, density 320), the hero's backdrops at
/// [kTvLowBackdropDecodeScale]: `cache_cap_test` three runs at each of 14, 16,
/// 18, 20, 22 and 24 MiB, each a fresh install. At 14 every run decoded 3
/// posters again (`cache_cap.poster_redecodes` 3, 3, 3); at 16 and every
/// candidate above it, each of the three runs decoded no poster again and
/// missed no backdrop (`poster_redecodes` and `backdrop_misses` 0). 16 is the
/// least (Task 3E-13's Step 5; Ruling 3E-24, lever 2). A new measurement sets
/// it here, in this one line.
const int kTvLowImageCacheMb = 16;

/// The image cache that [totalRamMb] of RAM gives by itself, in MB: a 24th of
/// it, kept between 32 and 96 MB. It is the mid and high classes' cap, and the
/// most the low class's scaled cap may reach.
int imageCacheMbForRam(int totalRamMb) => (totalRamMb ~/ 24).clamp(32, 96);

/// How much a device may be asked to do at once, so a 1 GB TV stick stays
/// smooth and a desktop is not held back (spec §7).
@immutable
final class RuntimeLimits {
  const RuntimeLimits({
    required this.jsConcurrency,
    required this.cs3Concurrency,
    required this.jsHeapStartMb,
    required this.jsHeapSafeMaxMb,
    required this.botCheckPages,
    required this.imageMemoryCacheMb,
  });

  /// The limits for a device of [ramClass] that has [totalRamMb] of RAM, a TV
  /// when [isTv].
  ///
  /// The class sets the concurrency and start-heap limits, and the image
  /// cache's cap: [RamClass.low], the OEM-flagged included, gets
  /// [kLowClassImageCacheMb] whatever its RAM, or, on a TV, TV-low's
  /// [kTvLowImageCacheMb] (plan 3E, N9); and [RamClass.mid] and
  /// [RamClass.high] get [imageCacheMbForRam], a 24th of the RAM between 32
  /// and 96 MB, a TV or not.
  static RuntimeLimits forDevice({
    required RamClass ramClass,
    required int totalRamMb,
    bool isTv = false,
  }) {
    final jsHeapSafeMaxMb = totalRamMb >= 1024
        ? math.max(256, math.min(512, totalRamMb ~/ 4))
        : 128;
    return switch (ramClass) {
      RamClass.low => RuntimeLimits(
        jsConcurrency: 2,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: jsHeapSafeMaxMb,
        botCheckPages: 1,
        imageMemoryCacheMb: isTv ? kTvLowImageCacheMb : kLowClassImageCacheMb,
      ),
      RamClass.mid => RuntimeLimits(
        jsConcurrency: 4,
        cs3Concurrency: 2,
        jsHeapStartMb: 128,
        jsHeapSafeMaxMb: jsHeapSafeMaxMb,
        botCheckPages: 2,
        imageMemoryCacheMb: imageCacheMbForRam(totalRamMb),
      ),
      RamClass.high => RuntimeLimits(
        jsConcurrency: 8,
        cs3Concurrency: 4,
        jsHeapStartMb: 256,
        jsHeapSafeMaxMb: jsHeapSafeMaxMb,
        botCheckPages: 2,
        imageMemoryCacheMb: imageCacheMbForRam(totalRamMb),
      ),
    };
  }

  /// JS calls running at once.
  final int jsConcurrency;

  /// CloudStream calls running at once.
  final int cs3Concurrency;

  /// The memory limit, in MB, that each JS runtime starts with. It is raised
  /// per plugin after that (spec §5.11).
  final int jsHeapStartMb;

  /// The most memory, in MB, that a JS runtime may be raised to: a quarter of
  /// the RAM kept between 256 and 512 MB, or 128 MB under 1 GB (Ruling 2D-7).
  final int jsHeapSafeMaxMb;

  /// Bot-check pages open at once.
  final int botCheckPages;

  /// The cap of the memory cache for decoded images, in MB: on the low class
  /// [kLowClassImageCacheMb], or on a TV of it [kTvLowImageCacheMb], the
  /// figure at a 1080p display, which the app scales to its display and
  /// bounds by [imageCacheMbForRam]; on the others [imageCacheMbForRam].
  final int imageMemoryCacheMb;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RuntimeLimits &&
          other.jsConcurrency == jsConcurrency &&
          other.cs3Concurrency == cs3Concurrency &&
          other.jsHeapStartMb == jsHeapStartMb &&
          other.jsHeapSafeMaxMb == jsHeapSafeMaxMb &&
          other.botCheckPages == botCheckPages &&
          other.imageMemoryCacheMb == imageMemoryCacheMb;

  @override
  int get hashCode => Object.hash(
    jsConcurrency,
    cs3Concurrency,
    jsHeapStartMb,
    jsHeapSafeMaxMb,
    botCheckPages,
    imageMemoryCacheMb,
  );

  @override
  String toString() =>
      'RuntimeLimits(jsConcurrency: $jsConcurrency, '
      'cs3Concurrency: $cs3Concurrency, '
      'jsHeapStartMb: $jsHeapStartMb, '
      'jsHeapSafeMaxMb: $jsHeapSafeMaxMb, '
      'botCheckPages: $botCheckPages, '
      'imageMemoryCacheMb: $imageMemoryCacheMb)';
}

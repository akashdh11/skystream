/// Plan 3F (Ruling 3F-16) and plan 3S (decision 8): how large a hero's backdrops
/// are decoded, written once, so that Home's hero and Explore's read one rule.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Size;
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, DeviceClass, artworkDecodeTarget;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, kTvLowBackdropDecodeScale;

/// The widest a phone and a tablet decode a hero's backdrop, in pixels.
const int _phoneWidest = 1280;
const int _tabletWidest = 1920;

/// The fraction of its drawn width each backdrop of a hero decodes at, where
/// the hero's [art] is drawn at [devicePixelRatio] on a [device] of [facts].
///
/// - **On TV-low,** a TV of the low RAM class ([DeviceFacts.isTvLow]),
///   [kTvLowBackdropDecodeScale], ¾, under the hero's scrim (plan 3E's lever
///   2, Rulings 3E-24 and 3E-28, N9). Any other TV, and a desktop, decode them
///   whole.
/// - **On a phone** one that decodes at most 1,280 pixels wide, either way up,
///   **and on a tablet** 1,920 (plan 3S, decision 8). A phone's art is taller
///   than 16:9, so a backdrop that fills it is drawn wider than the screen:
///   2,667 pixels behind a 390 dp phone at 3x, 16 MB a slide, from TMDB's
///   original file, where this decodes 1,272 from its `w1280`. The facts can't
///   tell a phone from a tablet, which is why the [device] is asked for.
///
/// A hero hands it to the kit as `NfHero.backdropDecodeScale`: Home's and
/// Explore's do. No other file under `lib/` writes the scale
/// (`written_once_test`).
double heroBackdropScaleOf(
  DeviceFacts facts, {
  required DeviceClass device,
  required Size art,
  required double devicePixelRatio,
}) {
  if (facts.isTvLow) return kTvLowBackdropDecodeScale;
  final widest = switch (device) {
    DeviceClass.phone => _phoneWidest,
    DeviceClass.tablet => _tabletWidest,
    DeviceClass.desktop || DeviceClass.tv => null,
  };
  if (widest == null) return 1;
  final drawn = artworkDecodeTarget(
    box: art,
    devicePixelRatio: devicePixelRatio,
    kind: ArtworkKind.backdrop,
  ).resolverWidth;
  // A decode is up to 5 % wider than what is asked for: the kit puts it up
  // onto a ladder (`quantizeDecodeWidth`).
  return math.min(1, widest / 1.05 / drawn);
}

// Plan 3F (Task 3F-11; Ruling 3F-16) and plan 3S (Task 3S-1a, decision 8): how
// large a hero's backdrops are decoded, written once in heroBackdropScaleOf,
// which Home's hero and Explore's read. On TV-low, a TV of the low RAM class by
// the device's facts (DeviceFacts.isTvLow), each at ¾ of its drawn width (plan
// 3E, Rulings 3E-24 and 3E-28, N9); on a phone and a tablet, no wider than
// 1,280 and 1,920 px; whole on every other TV and on a desktop.
//
// Every device is made up.
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, DeviceClass, artworkDecodeTarget;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, kTvLowBackdropDecodeScale;
import 'package:skystream/common/artwork/tmdb_artwork_url_resolver.dart';
import 'package:skystream/common/widgets/hero_backdrop_scale.dart';

/// A made-up device of [ram] MB: a TV when [tv], else a desktop when
/// [desktop], else a phone or a tablet; flagged low by its OEM when [flagged].
DeviceFacts _device({
  int ram = 4096,
  bool tv = false,
  bool desktop = false,
  bool flagged = false,
}) => DeviceFacts(
  isTv: tv,
  isDesktopOs: desktop,
  osLowRamFlag: flagged,
  is32BitUserland: false,
  totalRamMb: ram,
);

/// What a backdrop across [art] at [ratio] decodes to and fetches at [scale],
/// as the kit's `NfArtwork.decodeScale` does: the decode's width, and the size
/// TMDB is asked for.
({int width, String size}) _asked(Size art, double ratio, double scale) {
  final target = artworkDecodeTarget(
    box: art,
    devicePixelRatio: ratio * scale,
    kind: ArtworkKind.backdrop,
  );
  final url = const TmdbArtworkUrlResolver().resolve(
    'https://image.tmdb.org/t/p/original/made-up.jpg',
    kind: ArtworkKind.backdrop,
    physicalWidth: target.resolverWidth,
  );
  return (width: target.width!, size: Uri.parse(url).pathSegments[2]);
}

void main() {
  test('¾ on TV-low, and whole on every other TV and on a desktop, whatever '
      'the art', () {
    // Lever 2's scale is sky_core's one constant.
    expect(kTvLowBackdropDecodeScale, 0.75);
    for (final (why, facts, device, scale) in [
      // TV-low: a TV of the low class, by its RAM or by its OEM's flag.
      ('a stick of 1 GB', _device(ram: 1024, tv: true), DeviceClass.tv, 0.75),
      ('a TV of 2 GB', _device(ram: 2048, tv: true), DeviceClass.tv, 0.75),
      (
        'a TV of 4 GB, flagged low',
        _device(tv: true, flagged: true),
        DeviceClass.tv,
        0.75,
      ),
      ('a TV of 4 GB', _device(tv: true), DeviceClass.tv, 1.0),
      ('a TV of 8 GB', _device(ram: 8192, tv: true), DeviceClass.tv, 1.0),
      (
        'a desktop of 2 GB',
        _device(ram: 2048, desktop: true),
        DeviceClass.desktop,
        1.0,
      ),
      (
        'a desktop of 16 GB',
        _device(ram: 16384, desktop: true),
        DeviceClass.desktop,
        1.0,
      ),
    ]) {
      // The device is of the class the case names.
      expect(facts.isTvLow, scale < 1, reason: why);
      for (final art in const [Size(960, 300), Size(3840, 1200)]) {
        expect(
          heroBackdropScaleOf(
            facts,
            device: device,
            art: art,
            devicePixelRatio: 2,
          ),
          scale,
          reason: '$why, $art',
        );
      }
    }
  });

  test('a phone decodes a backdrop 1,280 px wide at most and never asks TMDB '
      'for the original, a tablet 1,920 px', () {
    for (final (why, device, art, ratio, width, size) in const [
      // A cover fit draws a backdrop as wide as the art, or as 16:9 makes it
      // from the art's height, whichever is more: 889 dp of a phone's 390.
      (
        'a phone, 2,667 px drawn',
        DeviceClass.phone,
        Size(390, 500),
        3.0,
        1272,
        'w1280',
      ),
      (
        'the same phone sideways, 2,532 px',
        DeviceClass.phone,
        Size(844, 273),
        3.0,
        1272,
        'w1280',
      ),
      (
        'a small phone, 1,365 px',
        DeviceClass.phone,
        Size(360, 384),
        2.0,
        1272,
        'w1280',
      ),
      // Under the most it may be, it is decoded whole.
      (
        'a weak phone, 1,024 px',
        DeviceClass.phone,
        Size(360, 384),
        1.5,
        1024,
        'w1280',
      ),
      (
        'a tablet upright, 2,204 px',
        DeviceClass.tablet,
        Size(834, 620),
        2.0,
        1879,
        'original',
      ),
      (
        'a tablet sideways, 2,388 px',
        DeviceClass.tablet,
        Size(1194, 542.1),
        2.0,
        1879,
        'original',
      ),
      (
        'a weak tablet, 1,102 px',
        DeviceClass.tablet,
        Size(800, 620),
        1.0,
        1117,
        'w1280',
      ),
    ]) {
      // The low class is no reason of its own off a TV.
      for (final ram in [1024, 8192]) {
        final scale = heroBackdropScaleOf(
          _device(ram: ram),
          device: device,
          art: art,
          devicePixelRatio: ratio,
        );
        expect(_asked(art, ratio, scale), (
          width: width,
          size: size,
        ), reason: '$why, $ram MB');
      }
    }

    // Whatever the window and the density: never more than the most, never
    // more than is drawn, and all of a small one.
    for (final (device, most) in const [
      (DeviceClass.phone, 1280),
      (DeviceClass.tablet, 1920),
    ]) {
      for (var width = 200.0; width <= 1400; width += 37) {
        for (final ratio in const [1.0, 1.5, 2.0, 2.625, 3.0, 3.5, 4.0]) {
          final art = Size(width, width / 3);
          final scale = heroBackdropScaleOf(
            _device(),
            device: device,
            art: art,
            devicePixelRatio: ratio,
          );
          final why = '${device.name} $width at $ratio';
          expect(scale, inInclusiveRange(double.minPositive, 1), reason: why);
          final decoded = _asked(art, ratio, scale).width;
          final whole = _asked(art, ratio, 1).width;
          expect(decoded, lessThanOrEqualTo(most), reason: why);
          expect(decoded, lessThanOrEqualTo(whole), reason: why);
          if (width * ratio <= most / 1.05) {
            expect(scale, 1, reason: why);
          }
        }
      }
    }
  });
}

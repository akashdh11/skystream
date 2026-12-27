// Plan 5D (R3): which sizes a download leaves out, because this device can't show
// them.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/shown_pictures.dart';
import 'package:skystream/common/playback/picture_decoders.dart';

PictureDecoder _chip(int? maxHeight, {bool hasTenBits = true}) =>
    PictureDecoder(
      isHardware: true,
      hasTenBits: hasTenBits,
      maxHeight: maxHeight,
    );

PictureDecoder _processor(int? maxHeight) =>
    PictureDecoder(isHardware: false, hasTenBits: true, maxHeight: maxHeight);

void main() {
  /// The most lines of a picture that says [codec]: the longest beginning
  /// counts, and null is any height.
  int? most(Map<String, int> shown, String codec) {
    final beginnings = shown.keys.where(codec.startsWith).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return beginnings.isEmpty ? null : shown[beginnings.first];
  }

  const old = 'avc1.640028';
  const eight = 'hvc1.1.6.l120';
  const ten = 'hev1.2.4.l150';
  const vision = 'dvh1.05.06';
  const visionOverTen = 'dvhe.08.06';
  const av1 = 'av01.0.08m.10';

  test('a format without a decoder of the device is shown up to 720 lines on a '
      "phone, by the player's own, and never on a TV", () {
    final device = {PictureFormat.avc: _chip(1080)};
    final phone = showsAtMostOf(device, isTv: false);
    for (final codec in [eight, ten, av1]) {
      expect(most(phone, codec), 720, reason: codec);
    }
    // The player's own take no HDR, and Dolby Vision always is.
    expect((most(phone, vision), most(phone, visionOverTen)), (0, 0));
    final tv = showsAtMostOf(device, isTv: true);
    for (final codec in [eight, ten, vision, visionOverTen, av1]) {
      expect(most(tv, codec), 0, reason: codec);
    }
    for (final shown in [phone, tv]) {
      expect(most(shown, 'mp4a.40.2'), isNull);
    }
    // Every device shows H.264.
    final without = showsAtMostOf({
      PictureFormat.hevc: _chip(1080),
    }, isTv: true);
    expect(most(without, old), isNull);
  });

  test('a device that names no decoder at all has said nothing', () {
    for (final isTv in [true, false]) {
      expect(showsAtMostOf(const {}, isTv: isTv), isEmpty);
    }
  });

  test('a chip shows what it says, on a TV as on a phone', () {
    for (final isTv in [true, false]) {
      final shown = showsAtMostOf({
        PictureFormat.avc: _chip(1080),
        PictureFormat.hevc: _chip(1440),
        PictureFormat.av1: _chip(null),
      }, isTv: isTv);
      expect(most(shown, old), 1080);
      expect(most(shown, eight), 1440);
      expect(most(shown, ten), 1440);
      expect(most(shown, visionOverTen), 1440);
      expect(most(shown, vision), 0);
      expect(most(shown, av1), isNull);
    }
  });

  test('the processor shows 720 lines on a phone, and nothing on a TV', () {
    final device = {
      PictureFormat.hevc: _processor(null),
      PictureFormat.av1: _processor(480),
    };
    final phone = showsAtMostOf(device, isTv: false);
    expect((most(phone, eight), most(phone, av1)), (720, 480));
    final tv = showsAtMostOf(device, isTv: true);
    expect((most(tv, eight), most(tv, av1)), (0, 0));
  });

  test('a chip that knows eight bits only leaves ten to the processor', () {
    final device = {
      PictureFormat.hevc: _chip(2160, hasTenBits: false),
      PictureFormat.dolbyVision: _chip(null),
    };
    final phone = showsAtMostOf(device, isTv: false);
    expect((most(phone, eight), most(phone, ten)), (2160, 720));
    expect(most(phone, visionOverTen), 0);
    // One that runs on the processor and knows ten bits does.
    expect(
      most(
        showsAtMostOf({PictureFormat.hevc: _processor(null)}, isTv: false),
        visionOverTen,
      ),
      720,
    );
    // Its own chip has no limit, whatever the one for H.265 has.
    expect(most(phone, vision), greaterThan(4320));
    expect(most(showsAtMostOf(device, isTv: true), ten), 0);
  });
}

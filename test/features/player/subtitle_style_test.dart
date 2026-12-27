/// How SkyStream's own subtitle lines look by the viewer's settings, and the
/// font each platform names.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/engine_settings.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

void main() {
  group('the size', () {
    double at(double size) => subtitleFontSize(
      PlayerSettings(subtitleSize: size),
      const Size(1920, 1080),
    );

    test('is a twenty-fourth of the picture at the setting\'s start, and twice '
        'that at twice the setting', () {
      expect(at(22), 45);
      expect(at(44), 90);
      expect(at(0), 45, reason: 'no size is the default size');
    });

    test('moves with every step', () {
      for (var size = 11.0; size <= 80; size++) {
        expect(at(size), greaterThan(at(size - 1)), reason: '$size');
      }
    });

    test('stays between those of the setting', () {
      expect(at(200), at(80));
      expect(at(5), 1080 / 60);
    });
  });

  test('a subtitle file has the font and the colours the engine is given', () {
    const viewer = PlayerSettings(
      subtitleColor: 0x11223344,
      subtitleBackgroundColor: 0x55667788,
      subtitleBackgroundOpacity: 0.75,
      subtitleTextOpacity: 0.5,
      subtitleFont: SubtitleFont.serif,
    );
    for (final settings in [
      const PlayerSettings(),
      viewer,
      for (final opacity in [-1.0, 0.0, 0.004, 1.0, 2.0]) ...[
        viewer.copyWith(subtitleBackgroundOpacity: opacity),
        viewer.copyWith(subtitleTextOpacity: opacity),
      ],
      for (final font in SubtitleFont.values)
        viewer.copyWith(subtitleFont: font),
    ]) {
      final style = engineSubtitleStyleFrom(settings);
      final look = sideCarLookFrom(settings);
      expect(look.fontFamily, style.fontFamily);
      expect(look.color.toARGB32(), style.textArgb);
      expect(look.outlineColor.toARGB32(), style.edgeArgb);
      final box = style.backgroundArgb;
      expect(look.backgroundColor?.toARGB32(), box >>> 24 == 0 ? isNull : box);
    }
  });

  group('subtitleFontFamily', () {
    test('names a family each platform has, and none for the default', () {
      const families = <TargetPlatform, (String, String)>{
        TargetPlatform.android: ('serif', 'monospace'),
        TargetPlatform.iOS: ('Times New Roman', 'Menlo'),
        TargetPlatform.macOS: ('Times New Roman', 'Menlo'),
        TargetPlatform.windows: ('Times New Roman', 'Consolas'),
        TargetPlatform.linux: ('serif', 'monospace'),
      };
      for (final MapEntry(key: platform, value: (serif, monospace))
          in families.entries) {
        expect(
          subtitleFontFamily(SubtitleFont.serif, platform: platform),
          serif,
          reason: '$platform',
        );
        expect(
          subtitleFontFamily(SubtitleFont.monospace, platform: platform),
          monospace,
          reason: '$platform',
        );
        expect(
          subtitleFontFamily(SubtitleFont.standard, platform: platform),
          isNull,
          reason: '$platform',
        );
      }
    });

    test('reads the platform the app runs on', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(subtitleFontFamily(SubtitleFont.monospace), 'Consolas');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

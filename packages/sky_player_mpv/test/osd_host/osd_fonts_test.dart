import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/osd_host/osd_fonts.dart';

void main() {
  const file = 'InstrumentSans-Regular.ttf';

  /// Where the fonts are found on a made-up machine that has [files].
  String? find(
    MpvPlatform platform,
    String programFolder, {
    Set<String> files = const {},
    String? fontsDir,
  }) => findOsdFonts(
    MpvEngineConfig(fontsDir: fontsDir),
    MpvHostInfo(
      platform: platform,
      programFolder: programFolder,
      fileExists: files.contains,
    ),
  );

  test('the fonts folder is found next to the program', () {
    const windows =
        r'C:\Program Files\App\data\flutter_assets\packages\sky_player_mpv'
        r'\assets\osd_fonts';
    expect(
      find(
        MpvPlatform.windows,
        r'C:\Program Files\App',
        files: {'$windows\\$file'},
      ),
      windows,
    );

    const linux =
        '/opt/app/data/flutter_assets/packages/sky_player_mpv/assets/osd_fonts';
    expect(find(MpvPlatform.linux, '/opt/app', files: {'$linux/$file'}), linux);
  });

  test('on macOS it is inside App.framework', () {
    const folder =
        '/Applications/App.app/Contents/Frameworks/App.framework/Resources'
        '/flutter_assets/packages/sky_player_mpv/assets/osd_fonts';
    expect(
      find(
        MpvPlatform.macos,
        '/Applications/App.app/Contents/MacOS',
        files: {'$folder/$file'},
      ),
      folder,
    );
  });

  test('the configured folder wins', () {
    expect(find(MpvPlatform.linux, '/opt/app', fontsDir: '/fonts'), '/fonts');
  });

  test('there is none where the fonts are not', () {
    for (final platform in MpvPlatform.values) {
      expect(find(platform, '/opt/app'), isNull);
    }
  });

  test('the package has the file it goes by', () {
    expect(File('assets/osd_fonts/$file').existsSync(), isTrue);
  });
}

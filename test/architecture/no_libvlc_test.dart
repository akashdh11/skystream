// The app plays with its own engines: `sky_player_android`,
// `sky_player_darwin` and `sky_player_mpv`. libVLC and the package that held it
// are gone from every platform, and nothing brings them back: no code, no build
// file, no workflow, no package's dependency and no text names them, but for the
// few places below. VLC as another player on the device stays.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/extension_link_rules.dart' show trackedOrNewFiles;

/// The package, the library and its Apple build, as code, build files and
/// packages write them; its Java classes; the switch that chose it; what came
/// with it on Windows and Linux; and where a build fetched it. The addresses of
/// VideoLAN's other work, `code.videolan.org/videolan/dav1d`, are none of it.
final _names = RegExp(
  r'vlc_player|libvlc|VLCKit|VlcPlayer|(?<!\.)org[./]videolan|SKY_FORCE_VLC'
  r'|vlc-cache-gen|vlc-plugin|vlc-bin|dart_vlc|install\b.*\svlc(\s|$)'
  r'|(download|get)\.videolan|videolan/vlc',
  caseSensitive: false,
);

/// VLC as another player: the app asks Android whether it is there, and hands
/// it a link. Only its id may stand in these files.
const _otherPlayer = {
  'android/app/src/main/AndroidManifest.xml',
  'android/app/src/test/kotlin/dev/akash/cloudstream/PlayerIntentTest.kt',
  'lib/common/playback/external_players.dart',
  'test/app/storage/old_player_leftover_test.dart',
  'test/common/playback/external_call_test.dart',
  'test/common/playback/external_players_test.dart',
  'test/common/playback/external_start_test.dart',
  'test/features/player/presentation/player_startup_test.dart',
};

/// The files that go on talking of the old engine, each with the reason.
const _talkOfIt = {
  'packages/cs3_engine/CHANGELOG.md': 'history',
  'packages/sky_player_mpv/test/engine/real_length_test.dart':
      'the film that the old engine took for longer than it is',
  'test/platform/windows_installer_test.dart':
      'what an update takes away on Windows',
  'tool/qoe/README.md': 'its saved figures, which the engines are held against',
  'tool/qoe/report.py': 'the same',
  'tool/qoe/test_report.py': 'the same',
};

/// Windows' installer takes away what versions 2.8 and 2.9 put beside the app.
/// Its lines that delete, and the question whether they are there, may name it.
const _installer = 'windows/packaging/exe/setup.iss';
final _takesAway = RegExp(
  r'^Type: (files|filesandordirs); Name: "\{app\}\\[^"]+"; '
  r'Check: (HasOldPlayer|IsRestOfOldPlayerGone)$'
  r"|^  Result := FileExists\(ExpandConstant\('\{app\}\\vlc_player_plugin\.dll'\)\);$"
  r"|^(  Result :=|   )( IsGone\('[\w.-]+'\)( and|;))+$",
);

const _thisFile = 'test/architecture/no_libvlc_test.dart';

/// Whether the file at [path] may name libVLC, whatever is in it.
bool _mayName(String path) =>
    path == _thisFile || path == 'CHANGELOG.md' || _talkOfIt.containsKey(path);

/// What names libVLC in the file at [path], whose text is [text], or null.
String? _finding(String path, String text) {
  if (_mayName(path)) return null;
  if (RegExp('^(ios|macos)/vendor/').hasMatch(path)) {
    return "$path: a pod's own description beside the app";
  }
  if (_names.hasMatch(path)) return '$path: its name';
  for (final (index, line) in text.split('\n').indexed) {
    if (path == _installer && _takesAway.hasMatch(line.trimRight())) continue;
    final rest = _otherPlayer.contains(path)
        ? line.replaceAll(RegExp(r'org\.videolan\.vlc\b'), '')
        : line;
    if (_names.hasMatch(rest)) return '$path:${index + 1}: ${line.trim()}';
  }
  return null;
}

/// The text of the file at [path], or null when it is none: a picture, a font,
/// a library.
String? _textOf(String path) {
  final bytes = File(path).readAsBytesSync();
  if (bytes.take(8000).contains(0)) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

void main() {
  test('nothing names libVLC', () {
    final read = <String>{};
    final findings = <String>[];
    for (final path in trackedOrNewFiles()) {
      if (_mayName(path)) continue;
      final text = _textOf(path);
      if (text != null) read.add(path);
      if (_finding(path, text ?? '') case final finding?) findings.add(finding);
    }
    expect(findings, isEmpty, reason: findings.join('\n'));
    // It has read what builds, packs and describes the app on each platform.
    expect(
      read,
      containsAll([
        '.github/workflows/ci.yml',
        '.github/workflows/compat.yml',
        '.github/workflows/go-artifacts.yml',
        '.github/workflows/preview.yml',
        '.github/workflows/release.yml',
        'README.md',
        'Website/index.html',
        'analysis_options.yaml',
        'android/app/build.gradle.kts',
        'android/app/proguard-rules.pro',
        'ios/Podfile',
        'ios/Runner.xcodeproj/project.pbxproj',
        'lib/l10n/app_en.arb',
        'linux/flutter/generated_plugins.cmake',
        'linux/packaging/appimage/AppRun',
        'linux/packaging/deb/make_config.yaml',
        'macos/Podfile.lock',
        'pubspec.lock',
        'pubspec.yaml',
        'scripts/build_appimage.sh',
        'tool/qoe/vm/vm_steps.py',
        'windows/flutter/generated_plugin_registrant.cc',
        'windows/packaging/exe/setup.iss',
      ]),
    );
  });

  test('each file that may name it still does', () {
    for (final path in [..._otherPlayer, ..._talkOfIt.keys]) {
      expect(_textOf(path), matches(_names), reason: 'take $path off its list');
    }
  });

  test('VLC as another player is still asked for', () {
    for (final path in _otherPlayer) {
      expect(_textOf(path), contains('org.videolan.vlc'), reason: path);
    }
    expect(
      _textOf('ios/Runner/Info.plist'),
      allOf(
        contains('<string>vlc</string>'),
        contains('<string>vlc-x-callback</string>'),
      ),
    );
  });

  for (final (path, text, found) in const [
    // The package itself, whatever is in it.
    ('packages/vlc_player/pubspec.yaml', '', 1),
    ('packages/vlc_player/example/macos/a.png', '', 1),
    ('packages/a/ios/VlcPlayerPlugin.swift', '', 1),
    ('pubspec.yaml', '    path: packages/vlc_player', 1),
    ('pubspec.lock', '  vlc_player:', 1),
    ('analysis_options.yaml', '    - "packages/vlc_player/**"', 1),
    ('lib/app/a.dart', "import 'package:vlc_player/vlc_player.dart';", 1),
    ('lib/app/a.dart', "bool.fromEnvironment('SKY_FORCE_VLC')", 1),
    ('lib/app/a.dart', '// as libVLC does', 1),
    ('lib/app/a.dart', "// as VLC's own player does", 0),
    ('lib/l10n/app_en.arb', '"a": "Plays with libVLC"', 1),
    ('lib/l10n/app_en.arb', '"a": "Open in VLC"', 0),

    // Android.
    ('android/app/build.gradle.kts', 'implementation("org.videolan:x:3")', 1),
    ('android/app/proguard-rules.pro', '-keep class org.videolan.** {}', 1),
    ('android/settings.gradle.kts', '// libvlc-all, once', 1),
    ('android/app/src/main/kotlin/A.kt', '"org.videolan.vlc"', 1),
    ('packages/a/android/a.kt', 'import org.videolan.libvlc.A', 1),
    ('packages/a/android/a.c', 'FindClass(e, "org/videolan/A")', 1),
    ('packages/a/android/a.c', '"(Lorg/videolan/A;)V"', 1),
    ('packages/a/android/a.kt', "// VLC's floor", 0),

    // Apple's systems.
    ('ios/Podfile', "  pod 'VLCKit', :podspec => 'vendor/a.json'", 1),
    ('ios/Podfile', "  pod 'MobileVLCKit'", 1),
    ('ios/vendor/a.podspec.json', '', 1),
    ('ios/Runner.xcodeproj/project.pbxproj', '"VLCKit.framework"', 1),
    ('ios/Runner/Info.plist', '<string>vlc</string>', 0),
    ('macos/Podfile.lock', '  - vlc_player (2.1.3):', 1),
    ('macos/Podfile.lock', '  - flutter_js_ng (0.0.1):', 0),
    ('macos/Flutter/GeneratedPluginRegistrant.swift', 'import vlc_player', 1),

    // Windows and Linux.
    ('windows/flutter/generated_plugin_registrant.cc', 'VlcPlayerPlugin', 1),
    ('windows/packaging/exe/setup.iss', r'"{app}\vlc-cache-gen.exe"', 1),
    (
      'windows/packaging/exe/setup.iss',
      r'Type: files; Name: "{app}\libvlc.dll"; Check: HasOldPlayer',
      0,
    ),
    (
      'windows/packaging/exe/setup.iss',
      r'Type: files; Name: "{app}\vlc_player_plugin.dll"; Check: IsRestOfOldPlayerGone',
      0,
    ),
    (
      'windows/packaging/exe/setup.iss',
      "  Result := IsGone('libvlc.dll') and IsGone('libvlccore.dll') and",
      0,
    ),
    (
      'windows/packaging/exe/setup.iss',
      r'Source: "libvlc.dll"; DestDir: "{app}"; Check: HasOldPlayer',
      1,
    ),
    (
      'windows/packaging/b.iss',
      r'Type: files; Name: "{app}\libvlc.dll"; Check: HasOldPlayer',
      1,
    ),
    ('windows/CMakeLists.txt', 'https://get.videolan.org/a.7z', 1),
    ('linux/packaging/deb/make_config.yaml', '  - libvlc5', 1),
    ('linux/packaging/deb/make_config.yaml', '  - vlc-plugin-base', 1),
    ('linux/packaging/appimage/AppRun', '(libvlccore.so.*)', 1),
    ('.github/workflows/ci.yml', 'apt-get install -y libvlc-dev', 1),
    ('README.md', 'sudo apt install vlc-plugin-base', 1),
    ('README.md', 'sudo apt install -y mpv vlc', 1),
    ('README.md', 'install VLC, or another player', 0),
    ('pubspec.yaml', '  dart_vlc: ^0.4.0', 1),
    ('windows/CMakeLists.txt', '"https://a.net/videolan/vlc/a.7z"', 1),
    ('packages/a/LICENSE', 'Copyright 2018, VideoLAN and dav1d authors', 0),
    ('packages/a/build.sh', 'https://code.videolan.org/videolan/dav1d', 0),

    // The places that may.
    ('lib/common/playback/external_players.dart', "'org.videolan.vlc',", 0),
    ('lib/common/playback/external_players.dart', "'org.videolan.libvlc'", 1),
    ('lib/common/playback/a.dart', "'org.videolan.vlc',", 1),
    ('tool/qoe/report.py', "# libVLC's figures", 0),
    ('tool/qoe/run.sh', '# libVLC', 1),
    ('packages/flutter_torrent_server/go_src/web/a.go', '// libVLC', 1),
    ('packages/flutter_torrent_server/lib/a.dart', '// libVLC', 1),
  ]) {
    test('"${text.trim()}" in $path: $found', () {
      expect(_finding(path, text), found == 1 ? isNotNull : isNull);
    });
  }
}

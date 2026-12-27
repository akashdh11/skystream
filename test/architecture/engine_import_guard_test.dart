// The player's code knows the port and no engine behind it: each platform's
// engine announces itself through `SkyPlayerPlatform`, so one can be put in
// place of another without a change to the player.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/dart_sources.dart';

const _port = 'package:sky_player_platform_interface/';

/// The engines' packages. None is imported in the app, but for [_osd] and [_mpv].
const _engines = [
  'package:sky_player_android/',
  'package:sky_player_darwin/',
  'package:sky_player_mpv/',
];

/// The toolkit that draws the player's controls in mpv's own window, and the
/// one folder that draws with it.
const _osd = 'package:sky_player_mpv/osd.dart';
const _osdsPlace = 'lib/features/player/presentation/osd/';

/// Where the app sets its desktop engine up, and the one file that does.
const _mpv = 'package:sky_player_mpv/sky_player_mpv.dart';
const _mpvsPlace = 'lib/app/desktop/desktop_engine.dart';

/// Where the app counts and empties what it keeps on the disk. The engines of
/// Android and Apple's systems keep films there, which is no part of the port:
/// mpv does not.
const _cachesPlace = 'lib/app/storage/app_caches.dart';

/// Where the app asks Android's engine what the device can show, which is no part
/// of the port either.
const _devicesPlace = 'lib/app/playback/playback_overrides.dart';
const _android = 'package:sky_player_android/sky_player_android.dart';

const _cached = ['package:sky_player_android/', 'package:sky_player_darwin/'];

/// What is wrong with importing or exporting [uri] in the file at [path], or
/// null.
String? _wrong(String path, String uri) {
  if (path == _cachesPlace && _cached.any(uri.startsWith)) return null;
  if (path == _devicesPlace && uri == _android) return null;
  if (uri == _osd) {
    return path.startsWith(_osdsPlace) ? null : "mpv's window outside osd/";
  }
  if (uri == _mpv && path == _mpvsPlace) return null;
  if (_engines.any(uri.startsWith)) return 'an engine by its name';
  if (uri == '${_port}pigeon.dart') return "the engines' bridge";
  if (uri == '${_port}testing.dart') return 'the fake engine';
  return null;
}

/// The findings in [file], a line each.
List<String> _findings(SourceFile file) => [
  for (final directive in directivesOf(file))
    if (_wrong(file.path, directive.uri) case final wrong?)
      '${file.path}:${directive.line}: $wrong (${directive.uri})',
];

void main() {
  test("the app's code names no engine", () {
    final files = [
      for (final path in dartFilesUnder(Directory('lib'))) 'lib/$path',
    ];
    expect(files, hasLength(greaterThan(500)));
    expect(loadSources(files).expand(_findings), isEmpty);
  });

  for (final (path, uri, found) in [
    ('lib/app/a.dart', _mpv, 1),
    ('lib/app/desktop/a.dart', _mpv, 1),
    (_mpvsPlace, _mpv, 0),
    (_mpvsPlace, 'package:sky_player_mpv/src/engine/mpv_options.dart', 1),
    (_mpvsPlace, 'package:sky_player_android/sky_player_android.dart', 1),
    ('lib/features/player/data/a.dart', 'package:sky_player_android/a.dart', 1),
    ('lib/app/a.dart', 'package:sky_player_darwin/a.dart', 1),
    (_cachesPlace, 'package:sky_player_android/a.dart', 0),
    (_cachesPlace, 'package:sky_player_darwin/a.dart', 0),
    (_cachesPlace, 'package:sky_player_mpv/a.dart', 1),
    (_devicesPlace, _android, 0),
    (_devicesPlace, 'package:sky_player_darwin/sky_player_darwin.dart', 1),
    (_devicesPlace, _mpv, 1),
    ('${_osdsPlace}a.dart', _osd, 0),
    ('${_osdsPlace}scenes/a.dart', _osd, 0),
    ('${_osdsPlace}a.dart', _mpv, 1),
    ('${_osdsPlace}a.dart', 'package:sky_player_mpv/src/osd/scene.dart', 1),
    ('${_osdsPlace}a.dart', 'package:sky_player_android/osd.dart', 1),
    ('lib/features/player/presentation/osd_view.dart', _osd, 1),
    ('lib/features/player/presentation/screen/a.dart', _osd, 1),
    ('lib/app/a.dart', _osd, 1),
    ('lib/features/player/data/a.dart', '${_port}pigeon.dart', 1),
    ('lib/app/a.dart', '${_port}testing.dart', 1),
    ('lib/app/a.dart', '${_port}sky_player_platform_interface.dart', 0),
  ]) {
    for (final word in ['import', 'export']) {
      test('$word of $uri in $path: $found', () {
        final file = parseSource(path, "$word '$uri';\nclass A {}\n");
        expect(_findings(file), hasLength(found));
      });
    }
  }
}

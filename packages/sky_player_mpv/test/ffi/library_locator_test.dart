import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/ffi/library_locator.dart';

void main() {
  const wayland = {'WAYLAND_DISPLAY': 'wayland-0'};

  /// The plan for a made-up machine.
  MpvLibraryPlan plan(
    MpvPlatform platform, {
    String? libraryPath,
    Map<String, String> environment = const {},
    Set<String> files = const {},
  }) => planLibmpv(
    MpvEngineConfig(libraryPath: libraryPath),
    MpvHostInfo(
      platform: platform,
      programFolder: platform == MpvPlatform.windows
          ? r'C:\Program Files\App'
          : '/opt/app',
      environment: environment,
      fileExists: files.contains,
    ),
  );

  test('the config path wins', () {
    expect(
      plan(
        MpvPlatform.linux,
        libraryPath: '/home/me/libmpv.so.2',
        environment: {'SKY_MPV_LIBRARY': '/build/libmpv.so.2'},
      ).candidates,
      [
        '/home/me/libmpv.so.2',
        '/build/libmpv.so.2',
        '/opt/app/lib/libmpv.so.2',
        'libmpv.so.2',
      ],
    );
  });

  test('the environment variable comes next', () {
    expect(
      plan(
        MpvPlatform.windows,
        environment: {'SKY_MPV_LIBRARY': r'D:\build\libmpv-2.dll'},
      ).candidates,
      [r'D:\build\libmpv-2.dll', r'C:\Program Files\App\libmpv-2.dll'],
    );
    // Set to nothing is not set.
    expect(
      plan(
        MpvPlatform.windows,
        environment: {'SKY_MPV_LIBRARY': ''},
      ).candidates,
      [r'C:\Program Files\App\libmpv-2.dll'],
    );
  });

  test('Windows looks next to the program', () {
    expect(plan(MpvPlatform.windows).candidates, [
      r'C:\Program Files\App\libmpv-2.dll',
    ]);
  });

  test('Linux looks in lib next to the program, then the system', () {
    expect(plan(MpvPlatform.linux).candidates, [
      '/opt/app/lib/libmpv.so.2',
      'libmpv.so.2',
    ]);
  });

  test("macOS development looks in Homebrew's folders", () {
    expect(plan(MpvPlatform.macos).candidates, [
      '/opt/homebrew/lib/libmpv.2.dylib',
      '/usr/local/lib/libmpv.2.dylib',
    ]);
  });

  test('mpv 0.42 is the oldest that will do', () {
    // Its client API is 2.6: 2 in the upper 16 bits, 6 in the lower.
    expect(oldestMpvApi, 131078);
    expect(isMpvApiUsable(2 << 16 | 6), isTrue);
    expect(isMpvApiUsable(2 << 16 | 5), isFalse);
    expect(isMpvApiUsable(1 << 16 | 109), isFalse);
  });

  test('a later one will do while its major version is the same', () {
    expect(isMpvApiUsable(2 << 16 | 7), isTrue);
    expect(isMpvApiUsable(3 << 16), isFalse);
    expect(isMpvApiUsable(3 << 16 | 6), isFalse);
  });

  test("the number of C's locale category fits the system", () {
    expect(plan(MpvPlatform.linux).lcNumeric, 1);
    expect(plan(MpvPlatform.macos).lcNumeric, 4);
    expect(plan(MpvPlatform.windows).lcNumeric, isNull);
  });

  test('the first certificate bundle that exists is used', () {
    const bundles = [
      '/etc/ssl/certs/ca-certificates.crt',
      '/etc/pki/tls/certs/ca-bundle.crt',
      // Fedora 44 began to drop the two above.
      '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',
      '/etc/ssl/ca-bundle.pem',
      '/etc/ssl/cert.pem',
    ];
    for (final (i, bundle) in bundles.indexed) {
      expect(
        plan(MpvPlatform.linux, files: bundles.skip(i).toSet()).platformOptions,
        {'tls-ca-file': bundle},
      );
    }
    expect(plan(MpvPlatform.linux).platformOptions, isEmpty);
  });

  test('Windows needs no options, and a Mac one for whoever works on it', () {
    // They have certificates of their own, and no Wayland, whatever a
    // variable says.
    for (final (platform, options) in [
      (MpvPlatform.windows, <String, String>{}),
      (MpvPlatform.macos, {'focus-on': 'never'}),
    ]) {
      final other = plan(
        platform,
        environment: wayland,
        files: {'/etc/ssl/cert.pem'},
      );
      expect(other.platformOptions, options, reason: platform.name);
    }
  });

  test('Wayland is mpv\'s own choice, on an old system too', () {
    expect(
      plan(MpvPlatform.linux, environment: wayland).platformOptions,
      isEmpty,
    );
  });

  test('what a libmpv lacks is known from the error of loading it', () {
    const path = '/app/lib/libmpv.so.2';
    String? lacking(String why, {String path = path}) =>
        lackingLibrary("Failed to load dynamic library '$path': $why", path);

    const noFile = 'cannot open shared object file: No such file or directory';
    expect(lacking('libXss.so.1: $noFile'), 'libXss.so.1');
    // The C library says it in the viewer's language.
    expect(
      lacking('libva-drm.so.2: Kann die Datei nicht öffnen: Nicht gefunden'),
      'libva-drm.so.2',
    );
    // It isn't there itself, or something else is wrong.
    expect(lacking('$path: $noFile'), isNull);
    expect(lacking('libmpv.so.2: $noFile', path: 'libmpv.so.2'), isNull);
    expect(lacking('$path: undefined symbol: pow'), isNull);
    expect(lacking("/lib/libc.so.6: version `GLIBC_2.38' not found"), isNull);
  });

  test('a missing and an old library say what to do', () {
    final linux = plan(MpvPlatform.linux);
    expect(
      linux.missingText,
      'The player library is missing. Reinstall the app, or install mpv 0.42 '
      'or newer (libmpv.so.2).',
    );
    expect(
      linux.tooOldText,
      'The player library is too old. Install mpv 0.42 or newer '
      '(libmpv.so.2), or reinstall the app.',
    );
    // An mpv installed on Windows brings no library the app would find.
    final windows = plan(MpvPlatform.windows);
    expect(
      windows.missingText,
      'The player library is missing. Reinstall the app.',
    );
    expect(
      windows.tooOldText,
      'The player library is too old. Reinstall the app.',
    );
  });
}

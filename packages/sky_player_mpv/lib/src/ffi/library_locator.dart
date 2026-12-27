import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../engine/host_info.dart';
import '../sky_player_mpv.dart';

/// The oldest libmpv that will do, as `mpv_client_api_version` says it: 2.6,
/// which came with mpv 0.42.
const oldestMpvApi = (2 << 16) | 6;

/// Whether a libmpv of this [version] will do. One with a later major version
/// won't: mpv means to give its enums other numbers then (client.h:234).
bool isMpvApiUsable(int version) =>
    version >= oldestMpvApi && version >> 16 == oldestMpvApi >> 16;

/// What it takes to run libmpv on a machine.
@immutable
final class MpvLibraryPlan {
  const MpvLibraryPlan({
    required this.candidates,
    required this.platformOptions,
    required this.lcNumeric,
    required this.missingText,
    required this.tooOldText,
  });

  /// The libraries to try, one after the other.
  final List<String> candidates;

  /// The start-up options this machine needs.
  final Map<String, String> platformOptions;

  /// The number of `LC_NUMERIC` in the system's C library. `setlocale` has to
  /// set it to "C" before there is an mpv, or mpv refuses to be made. Null where
  /// nothing needs to be set.
  final int? lcNumeric;

  /// What to tell the viewer when none of [candidates] loads.
  final String missingText;

  /// What to tell the viewer when the library is not [isMpvApiUsable].
  final String tooOldText;
}

/// Works out where libmpv is on [host], and what it needs there.
MpvLibraryPlan planLibmpv(MpvEngineConfig config, MpvHostInfo host) {
  final fromEnvironment = host.environment['SKY_MPV_LIBRARY'] ?? '';
  final isWindows = host.platform == MpvPlatform.windows;
  final isLinux = host.platform == MpvPlatform.linux;

  final certificates = isLinux
      ? _certificateBundles.where(host.fileExists).firstOrNull
      : null;

  return MpvLibraryPlan(
    candidates: [
      ?config.libraryPath,
      if (fromEnvironment.isNotEmpty) fromEnvironment,
      ...switch (host.platform) {
        MpvPlatform.windows => [
          p.windows.join(host.programFolder, 'libmpv-2.dll'),
        ],
        MpvPlatform.linux => [
          p.posix.join(host.programFolder, 'lib', 'libmpv.so.2'),
          'libmpv.so.2',
        ],
        MpvPlatform.macos => const [
          '/opt/homebrew/lib/libmpv.2.dylib',
          '/usr/local/lib/libmpv.2.dylib',
        ],
      },
    ],
    platformOptions: {
      'tls-ca-file': ?certificates,
      // A Mac is for development only. A window that a test brings up there must
      // not take the keyboard from whoever is typing.
      if (host.platform == MpvPlatform.macos) 'focus-on': 'never',
    },
    lcNumeric: switch (host.platform) {
      MpvPlatform.windows => null,
      MpvPlatform.linux => 1,
      MpvPlatform.macos => 4,
    },
    // Windows has no libmpv of its own to fall back on.
    missingText: isWindows
        ? 'The player library is missing. Reinstall the app.'
        : 'The player library is missing. Reinstall the app, or install mpv '
              '0.42 or newer (libmpv.so.2).',
    tooOldText: isWindows
        ? 'The player library is too old. Reinstall the app.'
        : 'The player library is too old. Install mpv 0.42 or newer '
              '(libmpv.so.2), or reinstall the app.',
  );
}

/// The system library that a libmpv needs and doesn't find, from the [error] that
/// loading it from [path] ended with. Linux names that library there, but the
/// libmpv itself when that is what's missing. Null when it is anything else.
String? lackingLibrary(String error, String path) {
  final name = RegExp(r"': (lib[^/\s:]+): ").firstMatch(error)?.group(1);
  return name == path ? null : name;
}

/// Where Linux systems keep the certificates they trust, in one file. The libmpv
/// the app brings along can't know which system it runs on.
const _certificateBundles = [
  '/etc/ssl/certs/ca-certificates.crt', // Debian, Ubuntu, Arch
  '/etc/pki/tls/certs/ca-bundle.crt', // Red Hat, older Fedora
  '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem', // Fedora 44 and newer
  '/etc/ssl/ca-bundle.pem', // openSUSE
  '/etc/ssl/cert.pem', // Alpine
];

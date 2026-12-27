import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../ffi/host_memory.dart';
import '../media_keys/system_sleep.dart';
import 'memory_share.dart';
import 'screen_sizes.dart';

/// The systems the engine runs on.
enum MpvPlatform {
  windows,
  linux,

  /// Only to develop this package: the app plays with another engine there.
  macos,
}

/// What the engine needs to know of the machine it runs on. Tests make their
/// own.
@immutable
final class MpvHostInfo {
  /// A made-up machine. Unless told otherwise it has no files, is online, and
  /// nobody knows of a screen.
  const MpvHostInfo({
    required this.platform,
    required this.programFolder,
    this.environment = const {},
    this.fileExists = _no,
    this.hasNetwork = _yes,
    this.addresses = _unknown,
    this.time = DateTime.now,
    this.memory = _unknownMemory,
    this.sleep = _sleepless,
    this.screens = _none,
  });

  /// This machine.
  factory MpvHostInfo.current() => MpvHostInfo(
    platform: MpvPlatform.values.byName(Platform.operatingSystem),
    programFolder: p.dirname(Platform.resolvedExecutable),
    environment: Platform.environment,
    fileExists: _fileExists,
    hasNetwork: _hasNetwork,
    addresses: _ownAddresses,
    memory: hostMemory,
    sleep: SystemSleep.ofThisSystem,
    screens: _screens,
  );

  final MpvPlatform platform;

  /// The folder of the running program. What the app brings along is found from
  /// here.
  final String programFolder;

  /// The environment variables.
  final Map<String, String> environment;

  /// Whether there is a file at a path.
  final bool Function(String path) fileExists;

  /// Whether it is on any network. One that reaches only itself isn't.
  final Future<bool> Function() hasNetwork;

  /// Its addresses on the networks it is on. Null when nobody knows.
  final Future<Set<String>?> Function() addresses;

  /// The time of day. Unlike the clock a film plays by it goes on while the
  /// computer sleeps.
  final DateTime Function() time;

  /// Its memory at this moment. Null when nobody knows.
  final HostMemory? Function() memory;

  /// Hears that it goes to sleep. Null where nobody says so.
  final SystemSleepFactory sleep;

  /// Its screens at this moment. See [ScreenSizes].
  final List<HostScreen> Function() screens;

  /// Whether mpv would try Wayland. It goes by these two variables.
  bool get isWaylandSession =>
      _isSet('WAYLAND_DISPLAY') || _isSet('WAYLAND_SOCKET');

  bool _isSet(String variable) => (environment[variable] ?? '').isNotEmpty;

  static bool _no(String _) => false;

  static Future<bool> _yes() async => true;

  static Future<Set<String>?> _unknown() async => null;

  static HostMemory? _unknownMemory() => null;

  static SystemSleep? _sleepless({
    required String appName,
    required Future<void> Function() onSleep,
    required void Function(String line) log,
  }) => null;

  static List<HostScreen> _none() => const [];

  static List<HostScreen> _screens() => [
    for (final screen in PlatformDispatcher.instance.displays)
      (size: screen.size, scale: screen.devicePixelRatio),
  ];

  static Future<bool> _hasNetwork() async =>
      // If nobody knows, the server is to blame.
      (await _ownAddresses())?.isNotEmpty ?? true;

  static Future<Set<String>?> _ownAddresses() async {
    try {
      return {
        for (final network in await NetworkInterface.list())
          for (final address in network.addresses) address.address,
      };
    } on Exception {
      return null;
    }
  }

  static bool _fileExists(String path) => File(path).existsSync();
}

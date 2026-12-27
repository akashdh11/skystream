import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:skystream/common/updates/release.dart';

/// What this copy of the app runs on, as far as the choice of a file goes.
@immutable
sealed class UpdateTarget {
  const UpdateTarget();

  /// What the platform says of itself.
  static Future<UpdateTarget> ofThisDevice() async {
    if (Platform.isAndroid) {
      return AndroidTarget(
        (await DeviceInfoPlugin().androidInfo).supportedAbis,
      );
    }
    if (Platform.isWindows) {
      final cpu = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? '';
      return WindowsTarget(isArm: cpu.toLowerCase().contains('arm'));
    }
    if (Platform.isMacOS) {
      final cpu = (await DeviceInfoPlugin().macOsInfo).arch;
      return MacTarget(isArm: cpu.toLowerCase().contains('arm'));
    }
    if (Platform.isLinux) {
      final built = Platform.version.toLowerCase();
      return LinuxTarget(
        isArm: built.contains('arm') || built.contains('aarch64'),
        install: linuxInstallOf(
          environment: Platform.environment,
          executable: Platform.resolvedExecutable,
        ),
      );
    }
    return const NoFileTarget();
  }

  /// The file of [files] an update of this copy installs, or null when there is
  /// none, and the release's page is what helps then.
  ///
  /// A file that names a processor this device can't run is never chosen, and a
  /// debug build neither. One that names none serves every processor.
  ReleaseFile? choose(List<ReleaseFile> files) => _choose([
    for (final file in files)
      if (_Named(file) case final named when !named.has('debug')) named,
  ])?.file;

  _Named? _choose(List<_Named> files);
}

/// A file with its name in small letters.
final class _Named {
  _Named(this.file) : name = file.name.toLowerCase();

  final ReleaseFile file;
  final String name;

  bool has(String word) => name.contains(word);
  bool hasAny(List<String> words) => words.any(name.contains);
}

const _arm = ['arm64', 'aarch64'];
const _x64 = ['x64', 'x86_64', 'amd64'];

/// Every processor an Android file can be named for, `armeabi` before v7 too.
const _androidProcessors = ['arm64', 'aarch64', 'armeabi', 'armv7', 'x86'];

/// Android: the file for the device's best processor, else the universal one.
final class AndroidTarget extends UpdateTarget {
  const AndroidTarget(this.processors);

  /// The device's processors, the best first, as Android names them:
  /// `arm64-v8a`, `armeabi-v7a`.
  final List<String> processors;

  @override
  _Named? _choose(List<_Named> files) {
    final ours = [
      for (final file in files)
        if (file.has('android') && file.name.endsWith('.apk')) file,
    ];
    for (final processor in processors) {
      final name = processor.toLowerCase();
      for (final file in ours) {
        // `x86` is in `x86_64`, which an older device can't run.
        if (file.has(name) && !(name == 'x86' && file.has('x86_64'))) {
          return file;
        }
      }
    }
    return ours.where((file) => file.has('universal')).firstOrNull ??
        ours.where((file) => !file.hasAny(_androidProcessors)).firstOrNull;
  }
}

/// Windows: an installer before a bare folder. A PC with an ARM processor runs
/// the other kind too, where there is none for it.
final class WindowsTarget extends UpdateTarget {
  const WindowsTarget({required this.isArm});

  final bool isArm;

  @override
  _Named? _choose(List<_Named> files) => _byProcessor(
    [
      for (final file in files)
        if (file.has('windows')) file,
    ],
    isArm: isArm,
    armRunsBoth: true,
    endings: const ['.exe', '.msix', '.zip'],
  );
}

/// A Mac: the disk image before the archive. One with an ARM processor runs the
/// other kind too, where there is none for it.
final class MacTarget extends UpdateTarget {
  const MacTarget({required this.isArm});

  final bool isArm;

  @override
  _Named? _choose(List<_Named> files) => _byProcessor(
    [
      for (final file in files)
        if (file.has('mac')) file,
    ],
    isArm: isArm,
    armRunsBoth: true,
    endings: const ['.dmg', '.zip'],
  );
}

/// Linux: the format the app was installed in, so that an update never puts a
/// second copy beside the one running.
final class LinuxTarget extends UpdateTarget {
  const LinuxTarget({required this.isArm, required this.install});

  final bool isArm;
  final LinuxInstall install;

  @override
  _Named? _choose(List<_Named> files) => _byProcessor(
    [
      for (final file in files)
        if (file.has('linux')) file,
    ],
    isArm: isArm,
    armRunsBoth: false,
    endings: [install.ending],
  );
}

/// iPhone and iPad, where no file of a release can be installed.
final class NoFileTarget extends UpdateTarget {
  const NoFileTarget();

  @override
  _Named? _choose(List<_Named> files) => null;
}

/// The first of [files] in the order of: its processor (ours, then none named,
/// then the other one where [armRunsBoth] and [isArm]), its ending.
_Named? _byProcessor(
  List<_Named> files, {
  required bool isArm,
  required bool armRunsBoth,
  required List<String> endings,
}) {
  final (ours, others) = isArm ? (_arm, _x64) : (_x64, _arm);
  final kinds = <bool Function(_Named file)>[
    (file) => file.hasAny(ours),
    (file) => !file.hasAny(_arm) && !file.hasAny(_x64),
    if (isArm && armRunsBoth) (file) => file.hasAny(others),
  ];
  for (final isKind in kinds) {
    for (final ending in endings) {
      for (final file in files) {
        if (isKind(file) && file.name.endsWith(ending)) return file;
      }
    }
  }
  return null;
}

/// How the app was installed on Linux. An update comes in the same form.
enum LinuxInstall {
  /// An AppImage.
  appImage('.appimage'),

  /// The .deb.
  deb('.deb'),

  /// Anything else: the tarball, unpacked wherever its owner chose.
  tarball('.tar.gz');

  const LinuxInstall(this.ending);

  /// How the release's file for it ends, in small letters.
  final String ending;
}

/// Where the .deb installs the app (fastforge's `/opt/<package_name>`).
const _debFolder = '/opt/skystream';

/// How the app runs on Linux, from its [environment] and the path of its
/// [executable].
///
/// The AppImage runtime sets `APPIMAGE` and `APPDIR` and runs the binary from
/// inside `APPDIR`. Both variables pass to whatever the app starts, so the
/// binary's own path decides: another AppImage that started this one leaves
/// them behind for a binary outside its `APPDIR`.
@visibleForTesting
LinuxInstall linuxInstallOf({
  required Map<String, String> environment,
  required String executable,
}) {
  final appDir = environment['APPDIR'] ?? '';
  if ((environment['APPIMAGE'] ?? '').isNotEmpty &&
      appDir.isNotEmpty &&
      p.isWithin(appDir, executable)) {
    return LinuxInstall.appImage;
  }
  if (p.isWithin(_debFolder, executable)) return LinuxInstall.deb;
  return LinuxInstall.tarball;
}

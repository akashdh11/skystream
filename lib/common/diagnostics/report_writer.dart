import 'dart:io' show Platform;
import 'dart:isolate' show Isolate;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show AppChannel, CrashRecord, CrashStore, DeviceFacts, LogRing;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/app_info/left_in_v2.dart'
    show leftInV2Provider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/app_report.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show crashStoreProvider, logRingProvider;
import 'package:skystream/common/diagnostics/log_tail.dart'
    show LoggedEntry, readAppLog;

part 'report_writer.g.dart';

/// How long the system gets to say what it is. The report does without then.
const Duration _systemLimit = Duration(seconds: 2);

/// Writes the report about this app on this device.
@Riverpod(keepAlive: true)
ReportWriter reportWriter(Ref ref) => ReportWriter(
  version: () => ref.read(keptAppVersionProvider.future),
  device: ref.watch(deviceFactsProvider),
  crashes: ref.watch(crashStoreProvider),
  ring: ref.watch(logRingProvider),
  missing: ref.watch(leftInV2Provider),
);

/// Gathers what [appReport] tells of, and has it written on a worker.
///
/// What can't be found out is left out, and nothing here fails for it: a report
/// is asked for when something is wrong already.
final class ReportWriter {
  /// A writer that asks [version] and [system], and reads [crashes] and the log.
  const ReportWriter({
    required Future<String> Function() version,
    required DeviceFacts device,
    required CrashStore crashes,
    required LogRing ring,
    Future<List<String>> Function() missing = _nothing,
    Future<String> Function() system = _thisSystem,
    DateTime Function() now = DateTime.now,
    Future<List<LoggedEntry>> Function(LogRing ring) read = readAppLog,
    Future<String> Function(String Function() work) run = Isolate.run<String>,
  }) : _version = version,
       _device = device,
       _crashes = crashes,
       _ring = ring,
       _missing = missing,
       _system = system,
       _now = now,
       _read = read,
       _run = run;

  final Future<String> Function() _version;
  final DeviceFacts _device;
  final CrashStore _crashes;
  final LogRing _ring;

  /// What the import from version 2 couldn't bring over.
  final Future<List<String>> Function() _missing;
  final Future<String> Function() _system;
  final DateTime Function() _now;

  /// Reads the log, on a worker too.
  final Future<List<LoggedEntry>> Function(LogRing ring) _read;

  /// Runs work off this isolate. A widget test has no time for a worker, and
  /// gives its own.
  final Future<String> Function(String Function() work) _run;

  /// The report as it is now, [most] characters long at most. Its log is [log],
  /// the newest entry first, or the one that is read now.
  Future<String> write({List<LoggedEntry>? log, int? most}) async {
    final (version, system, missing, crashes, entries) = await (
      _orElse(_version, 'of an unknown version'),
      _orElse(_system, Platform.operatingSystem),
      _orElse(_missing, const <String>[]),
      _crashes.recent(limit: 100),
      log == null ? _read(_ring) : Future.value(log),
    ).wait;
    return _written(
      _run,
      ReportHead(
        app: '${AppChannel.current.displayName} $version',
        system: system,
        device: _device,
        written: _now(),
        missing: missing,
      ),
      crashes,
      entries,
      most,
    );
  }

  static Future<List<String>> _nothing() async => const [];

  static Future<T> _orElse<T>(Future<T> Function() ask, T otherwise) async {
    try {
      return await ask().timeout(_systemLimit);
    } on Object {
      return otherwise;
    }
  }

  // Its closure takes along only what it needs: this object can't go.
  static Future<String> _written(
    Future<String> Function(String Function() work) run,
    ReportHead head,
    List<CrashRecord> crashes,
    List<LoggedEntry> log,
    int? most,
  ) => run(() => appReport(head: head, crashes: crashes, log: log, most: most));
}

Future<String> _thisSystem() async =>
    systemLine(await DeviceInfoPlugin().deviceInfo);

/// What a report says of the system in [info]: its version and the model of the
/// device.
///
/// Nothing that a person gave a name: the computer's, the phone's and the
/// account's are often the person's own. And no number that belongs to this one
/// device.
String systemLine(BaseDeviceInfo info) => switch (info) {
  AndroidDeviceInfo(:final version, :final manufacturer, :final model) =>
    'Android ${version.release} (SDK ${version.sdkInt}), $manufacturer $model',
  IosDeviceInfo(:final systemName, :final systemVersion, :final utsname) =>
    '$systemName $systemVersion, ${utsname.machine}',
  MacOsDeviceInfo(
    :final majorVersion,
    :final minorVersion,
    :final patchVersion,
    :final model,
    :final arch,
  ) =>
    'macOS $majorVersion.$minorVersion.$patchVersion, $model ($arch)',
  // Windows 11 calls itself "Windows 10" here, so the build says which it is.
  WindowsDeviceInfo(
    :final editionId,
    :final displayVersion,
    :final buildNumber,
  ) =>
    'Windows ${buildNumber >= 22000 ? '11' : '10'} $editionId $displayVersion '
        '($buildNumber)',
  LinuxDeviceInfo(:final prettyName) => prettyName,
  _ => Platform.operatingSystem,
};

/// What the file of a report from [time] is called. It sorts by time, and no
/// system refuses a character of it.
String reportFileName(DateTime time) {
  String two(int number) => '$number'.padLeft(2, '0');
  return 'skystream-report-${time.year}-${two(time.month)}-${two(time.day)}-'
      '${two(time.hour)}${two(time.minute)}${two(time.second)}.txt';
}

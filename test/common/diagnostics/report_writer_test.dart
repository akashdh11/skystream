import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data' show Uint8List;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        CrashKind,
        CrashRecord,
        CrashStore,
        DeviceFacts,
        LogEntry,
        LogLevel,
        LogRing;
import 'package:skystream/common/diagnostics/log_tail.dart' show LoggedEntry;
import 'package:skystream/common/diagnostics/report_writer.dart';

const _tv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: true,
  is32BitUserland: true,
  totalRamMb: 1900,
);

final class _Crashes implements CrashStore {
  final List<CrashRecord> records = [];

  @override
  Future<List<CrashRecord>> recent({int limit = 20}) async =>
      records.take(limit).toList();

  @override
  Future<void> record(CrashRecord r) async => records.insert(0, r);

  @override
  Future<bool> clear() async => true;
}

void main() {
  final now = DateTime.utc(2026, 12, 22, 21, 5);
  late _Crashes crashes;
  late LogRing ring;

  setUp(() {
    crashes = _Crashes();
    ring = LogRing();
  });

  ReportWriter writer({
    Future<String> Function()? version,
    Future<String> Function()? system,
    Future<List<String>> Function()? missing,
  }) => ReportWriter(
    version: version ?? () async => '3.0.0 +50',
    device: _tv,
    crashes: crashes,
    ring: ring,
    system: system ?? () async => 'Android 12 (SDK 31), Maker Box',
    missing: missing ?? () async => const [],
    now: () => now,
  );

  test('puts together what the app is, its crashes and the log', () async {
    await crashes.record(
      CrashRecord(time: now, kind: CrashKind.exit, message: 'ANR'),
    );
    final report = await writer().write(
      log: [
        LoggedEntry(time: now, level: LogLevel.info, text: 'the one shown'),
      ],
    );
    expect(report, startsWith('SkyStream'));
    expect(report.split('\n').first, endsWith(' 3.0.0 +50'));
    expect(report, contains('\nAndroid 12 (SDK 31), Maker Box\n'));
    expect(report, contains('TV, 1900 MB'));
    expect(report, contains('exit: ANR'));
    expect(report, contains(' I the one shown'));
  });

  test('reads the log itself when it is given none', () async {
    ring.add(
      LogEntry(time: now, level: LogLevel.info, message: 'from the ring'),
    );
    expect(await writer().write(), contains(' I from the ring'));
  });

  test('is written also when the version or the system says nothing', () async {
    final report = await writer(
      version: () => throw StateError('no'),
      system: () async => throw UnsupportedError('no'),
    ).write(log: const []);
    expect(report, contains('of an unknown version'));
    expect(report, contains(Platform.operatingSystem));
  });

  test('names the parts of version 2 that are missing; a database that says '
      'nothing costs only that line', () async {
    expect(
      await writer(missing: () async => ['bookmarks']).write(log: const []),
      contains('Not taken over from version 2: bookmarks'),
    );
    expect(
      await writer(missing: () => throw StateError('no database'))
          .write(log: const []),
      allOf(contains('Maker Box'), isNot(contains('Not taken over'))),
    );
  });

  testWidgets('waits two seconds for one that hangs', (tester) async {
    final written = ReportWriter(
      version: () => Completer<String>().future,
      device: _tv,
      crashes: crashes,
      ring: ring,
      system: () async => 'a system',
      now: () => now,
      run: (work) async => work(),
    ).write(log: const []);
    var done = false;
    unawaited(written.then((_) => done = true));
    await tester.pump(const Duration(milliseconds: 1900));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue);
  });

  group('what it says of the system', () {
    // What a person called their device, or what tells it from all others.
    const personal = 'fixture-personal';

    test('is its version and the model, and nothing personal', () {
      final said = {
        for (final info in [
          MacOsDeviceInfo.setMockInitialValues(
            computerName: personal,
            hostName: personal,
            arch: 'arm64',
            model: 'Mac15,3',
            modelName: 'MacBook Pro',
            kernelVersion: 'Darwin 27',
            osRelease: 'Version 26.3',
            majorVersion: 26,
            minorVersion: 3,
            patchVersion: 0,
            activeCPUs: 8,
            memorySize: 1,
            cpuFrequency: 1,
            systemGUID: personal,
          ),
          LinuxDeviceInfo(
            name: 'Ubuntu',
            id: 'ubuntu',
            prettyName: 'Ubuntu 26.04 LTS',
            machineId: personal,
          ),
        ])
          systemLine(info),
      };
      expect(said, {'macOS 26.3.0, Mac15,3 (arm64)', 'Ubuntu 26.04 LTS'});
    });

    test('calls Windows 11 by its build', () {
      WindowsDeviceInfo windows(int build) => WindowsDeviceInfo(
        computerName: personal,
        numberOfCores: 8,
        systemMemoryInMegabytes: 16000,
        userName: personal,
        majorVersion: 10,
        minorVersion: 0,
        buildNumber: build,
        platformId: 2,
        csdVersion: '',
        servicePackMajor: 0,
        servicePackMinor: 0,
        suitMask: 0,
        productType: 1,
        reserved: 0,
        buildLab: '',
        buildLabEx: '',
        displayVersion: '24H2',
        editionId: 'Core',
        productId: personal,
        productName: 'Windows 10 Home',
        registeredOwner: personal,
        releaseId: '',
        deviceId: personal,
        digitalProductId: Uint8List(0),
        installDate: DateTime(2026),
      );
      expect(systemLine(windows(26100)), 'Windows 11 Core 24H2 (26100)');
      expect(systemLine(windows(19045)), 'Windows 10 Core 24H2 (19045)');
    });
  });

  test("a report's file is named by its time", () {
    expect(
      reportFileName(DateTime(2026, 1, 2, 3, 4, 5)),
      'skystream-report-2026-01-02-030405.txt',
    );
  });
}

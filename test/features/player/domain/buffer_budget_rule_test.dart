import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/features/player/domain/buffer_budget_rule.dart';
import 'package:skystream/features/player/domain/network_buffer.dart';

const _mib = 1 << 20;

const _phonesAndMacs = [
  TargetPlatform.android,
  TargetPlatform.iOS,
  TargetPlatform.macOS,
];
const _windowsAndLinux = [TargetPlatform.windows, TargetPlatform.linux];

/// What the player planned for one open. A test names what it is about.
BufferPlan plan({
  BufferMedia media = BufferMedia.httpFile,
  int capMb = 64,
  int targetSeconds = 180,
  int bitrateKbps = 8000,
  int? adaptiveSeconds,
  BitrateSource bitrateFrom = BitrateSource.assumed,
}) => BufferPlan(
  media: media,
  capMb: capMb,
  targetSeconds: targetSeconds,
  bitrateKbps: bitrateKbps,
  bitrateFrom: bitrateFrom,
  adaptiveSeconds: adaptiveSeconds,
);

void main() {
  group('a 2 GB TV box', () {
    BufferPlan planned(BufferMedia media, {int freeMb = 1200, int? pickedMb}) =>
        bufferPlanFor(
          media: media,
          memory: DeviceMemory(totalMb: 2048, freeMb: freeMb),
          fallbackRamMb: 4096,
          metered: false,
          label: '1080p',
          overrideMb: pickedMb,
        );

    /// The bytes in memory, and those on disk.
    (int, int) film({int freeMb = 1200, int? pickedMb}) {
      final budget = budgetFromPlan(
        planned(BufferMedia.httpFile, freeMb: freeMb, pickedMb: pickedMb),
        platform: TargetPlatform.android,
        television: true,
        userBufferMb: pickedMb,
      );
      return (budget.maxBytes, budget.diskCacheBytes);
    }

    test('holds 128 MiB of a film in memory and none of it on its flash', () {
      expect(film(), (128 * _mib, 0));
    });

    test('holds half of that when less than 512 MB is free', () {
      expect(film(freeMb: 500), (64 * _mib, 0));
    });

    test('holds 512 MiB when the viewer picked 1 GB', () {
      expect(film(pickedMb: 1024), (512 * _mib, 0));
    });

    /// TorrServer's cache in MB, and the engine's bytes.
    (int?, int) torrent({int? pickedMb}) {
      final torrentPlan = planned(BufferMedia.torrent, pickedMb: pickedMb);
      final budget = budgetFromPlan(
        torrentPlan,
        platform: TargetPlatform.android,
        television: true,
        userBufferMb: pickedMb,
      );
      return (torrentPlan.torrentCacheMb, budget.maxBytes);
    }

    test('gives a torrent 128 MB in TorrServer and 64 in the engine', () {
      expect(torrent(), (128, 64 * _mib));
    });

    test('gives TorrServer alone the size the viewer picked', () {
      expect(torrent(pickedMb: 512), (512, 64 * _mib));
    });
  });

  group('the memory', () {
    int memory(
      TargetPlatform platform, {
      required int capMb,
      int? pickedMb,
      BufferMedia media = BufferMedia.httpFile,
    }) => budgetFromPlan(
      plan(media: media, capMb: capMb),
      platform: platform,
      userBufferMb: pickedMb,
    ).maxBytes;

    test("is the device's cap on Android, iOS and macOS", () {
      for (final platform in _phonesAndMacs) {
        expect(memory(platform, capMb: 64), 64 * _mib, reason: '$platform');
        expect(memory(platform, capMb: 1024), 1024 * _mib, reason: '$platform');
      }
    });

    test("is the device's cap on Windows and Linux too, 512 MiB at most", () {
      for (final platform in _windowsAndLinux) {
        expect(memory(platform, capMb: 128), 128 * _mib, reason: '$platform');
        expect(memory(platform, capMb: 1024), 512 * _mib, reason: '$platform');
      }
    });

    test('of a computer is a sixteenth of its RAM, and half of that when '
        'little is free', () {
      int computer({required int totalMb, required int freeMb}) =>
          budgetFromPlan(
            bufferPlanFor(
              media: BufferMedia.httpFile,
              memory: DeviceMemory(totalMb: totalMb, freeMb: freeMb),
              fallbackRamMb: 4096,
              metered: false,
            ),
            platform: TargetPlatform.windows,
          ).maxBytes;
      expect(
        [
          computer(totalMb: 4096, freeMb: 2000),
          computer(totalMb: 4096, freeMb: 900),
          computer(totalMb: 8192, freeMb: 5000),
          computer(totalMb: 32768, freeMb: 20000),
        ],
        [256 * _mib, 128 * _mib, 512 * _mib, 512 * _mib],
      );
    });

    test('is the size the viewer picked, less than Auto or more', () {
      for (final platform in _phonesAndMacs) {
        expect(
          [
            memory(platform, capMb: 256, pickedMb: 64),
            memory(platform, capMb: 64, pickedMb: 128),
          ],
          [64 * _mib, 128 * _mib],
          reason: '$platform',
        );
      }
      for (final platform in _windowsAndLinux) {
        expect(
          [
            memory(platform, capMb: 256, pickedMb: 128),
            memory(platform, capMb: 512, pickedMb: 1024),
          ],
          [128 * _mib, 1024 * _mib],
          reason: '$platform',
        );
      }
    });

    test('of a picked size stops at four times the cap', () {
      for (final platform in _phonesAndMacs) {
        expect(
          [
            memory(platform, capMb: 64, pickedMb: 1024),
            memory(platform, capMb: 27, pickedMb: 512),
          ],
          [256 * _mib, 108 * _mib],
          reason: '$platform',
        );
      }
    });

    test('of a picked size stops at 512 MiB on Windows and Linux, if that is '
        'more', () {
      for (final platform in _windowsAndLinux) {
        expect(
          [
            memory(platform, capMb: 64, pickedMb: 1024),
            memory(platform, capMb: 200, pickedMb: 1024),
          ],
          [512 * _mib, 800 * _mib],
          reason: '$platform',
        );
      }
    });

    test('of a torrent is 64 MiB, or the cap where that is less', () {
      int torrent(TargetPlatform platform, int capMb) =>
          memory(platform, capMb: capMb, media: BufferMedia.torrent);
      for (final platform in [..._phonesAndMacs, ..._windowsAndLinux]) {
        expect(
          [torrent(platform, 1024), torrent(platform, 48)],
          [64 * _mib, 48 * _mib],
          reason: '$platform',
        );
      }
    });

    test('of a torrent is the same whatever size the viewer picked', () {
      for (final platform in [..._phonesAndMacs, ..._windowsAndLinux]) {
        for (final pickedMb in [32, 1024]) {
          expect(
            memory(
              platform,
              capMb: 256,
              pickedMb: pickedMb,
              media: BufferMedia.torrent,
            ),
            64 * _mib,
            reason: '$platform, $pickedMb MB picked',
          );
        }
      }
    });

    test('of anything but a torrent goes by the cap', () {
      for (final media in BufferMedia.values) {
        if (media == BufferMedia.torrent) continue;
        expect(
          memory(TargetPlatform.android, capMb: 256, media: media),
          256 * _mib,
          reason: '$media',
        );
      }
    });

    test('is never nothing, which the port refuses', () {
      expect(memory(TargetPlatform.android, capMb: 0), greaterThan(0));
      expect(
        memory(TargetPlatform.android, capMb: 64, pickedMb: 0),
        greaterThan(0),
      );
    });
  });

  group('the disk cache', () {
    int disk(TargetPlatform platform, BufferMedia media) =>
        budgetFromPlan(plan(media: media), platform: platform).diskCacheBytes;

    test(
      'is 256 MiB for HLS and DASH on phones and Macs, and 1 GiB for a film in '
      'one file on Android',
      () {
        for (final platform in _phonesAndMacs) {
          expect(
            disk(platform, BufferMedia.adaptive),
            256 * _mib,
            reason: '$platform',
          );
        }
        expect(disk(TargetPlatform.android, BufferMedia.httpFile), 1024 * _mib);
      },
    );

    test('leaves out live streams, torrents and files on the device', () {
      for (final platform in _phonesAndMacs) {
        for (final media in [
          BufferMedia.live,
          BufferMedia.torrent,
          BufferMedia.local,
        ]) {
          expect(disk(platform, media), 0, reason: '$platform, $media');
        }
      }
    });

    test('leaves out a television', () {
      for (final platform in _phonesAndMacs) {
        for (final media in BufferMedia.values) {
          final budget = budgetFromPlan(
            plan(media: media),
            platform: platform,
            television: true,
          );
          expect(budget.diskCacheBytes, 0, reason: '$platform, $media');
        }
      }
    });

    test('leaves out every other platform', () {
      for (final platform in TargetPlatform.values) {
        if (_phonesAndMacs.contains(platform)) continue;
        for (final media in BufferMedia.values) {
          expect(disk(platform, media), 0, reason: '$platform, $media');
        }
      }
    });
  });

  group('the length', () {
    /// A cap of 512 MB, so that every size on offer counts in full.
    int seconds({
      BufferMedia media = BufferMedia.httpFile,
      TargetPlatform platform = TargetPlatform.android,
      int capMb = 512,
      int targetSeconds = 180,
      int bitrateKbps = 8000,
      int? adaptiveSeconds,
      int? pickedMb,
      Duration? picked,
    }) => budgetFromPlan(
      plan(
        media: media,
        capMb: capMb,
        targetSeconds: targetSeconds,
        bitrateKbps: bitrateKbps,
        adaptiveSeconds: adaptiveSeconds,
      ),
      platform: platform,
      userBufferMb: pickedMb,
      userMaxBuffer: picked,
    ).maxBuffer.inSeconds;

    test("is the plan's: its HLS or DASH seconds, else its target", () {
      const windows = TargetPlatform.windows;
      expect(seconds(platform: windows, targetSeconds: 60), 60);
      expect(seconds(platform: windows, targetSeconds: 360), 360);
      expect(seconds(adaptiveSeconds: 42), 42);
    });

    test("stays the plan's when Auto may hold more", () {
      expect(seconds(platform: TargetPlatform.windows), 180);
      expect(seconds(platform: TargetPlatform.linux, capMb: 1024), 180);
    });

    test('is never under 15 s', () {
      expect(seconds(adaptiveSeconds: 5), 15);
    });

    test('is what the viewer picked, from one minute to thirty', () {
      expect(
        seconds(adaptiveSeconds: 42, picked: const Duration(minutes: 10)),
        600,
      );
      expect(
        seconds(targetSeconds: 360, picked: const Duration(seconds: 90)),
        90,
      );
      expect(seconds(picked: const Duration(seconds: 5)), 60);
      expect(seconds(picked: const Duration(hours: 2)), 1800);
    });

    test('of a file is what the picked size holds, when that is more than '
        'planned', () {
      expect(seconds(pickedMb: 512), 536);
      // 64 MB hold 67 s.
      expect(seconds(targetSeconds: 60, pickedMb: 64), 67);
      expect(seconds(platform: TargetPlatform.windows, pickedMb: 64), 180);
    });

    test('of a file counts only as much of that size as the device may '
        'hold', () {
      // 256 of the 1024 MB, and 512 on Windows.
      expect(seconds(capMb: 64, pickedMb: 1024), 268);
      expect(
        seconds(platform: TargetPlatform.windows, capMb: 64, pickedMb: 1024),
        536,
      );
    });

    test('of a file stops at thirty minutes, whatever that size holds', () {
      // 1 GB would hold 4294 s at 2 Mbit/s.
      expect(seconds(bitrateKbps: 2000, pickedMb: 1024), 1800);
    });

    test('is the one the viewer picked, when they picked a size too', () {
      expect(seconds(pickedMb: 512, picked: const Duration(seconds: 90)), 90);
      expect(seconds(pickedMb: 64, picked: const Duration(minutes: 10)), 600);
    });

    test("stays the plan's for all but a file, whatever size was picked", () {
      expect(
        seconds(
          media: BufferMedia.adaptive,
          adaptiveSeconds: 42,
          pickedMb: 512,
        ),
        42,
      );
      for (final media in [
        BufferMedia.live,
        BufferMedia.torrent,
        BufferMedia.local,
      ]) {
        // At 2 Mbit/s even a torrent's 64 MiB would hold more: 268 s.
        expect(
          seconds(media: media, bitrateKbps: 2000, pickedMb: 512),
          180,
          reason: '$media',
        );
      }
    });
  });

  group('a film from the web on iPhone, iPad and Mac', () {
    /// How many seconds, and how many MiB in memory and on disk.
    (int, int, int) film({
      TargetPlatform platform = TargetPlatform.macOS,
      BufferMedia media = BufferMedia.httpFile,
      int capMb = 1024,
      int targetSeconds = 360,
      int bitrateKbps = 21000,
      BitrateSource from = BitrateSource.sizeAndRuntime,
      int? pickedMb,
      Duration? picked,
    }) {
      final budget = budgetFromPlan(
        plan(
          media: media,
          capMb: capMb,
          targetSeconds: targetSeconds,
          bitrateKbps: bitrateKbps,
          bitrateFrom: from,
        ),
        platform: platform,
        userBufferMb: pickedMb,
        userMaxBuffer: picked,
      );
      return (
        budget.maxBuffer.inSeconds,
        budget.maxBytes ~/ _mib,
        budget.diskCacheBytes ~/ _mib,
      );
    }

    test('has two minutes ahead, and the bytes they and 30 s behind take', () {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        expect(film(platform: platform), (120, 376, 0), reason: '$platform');
      }
      expect(film(targetSeconds: 180, bitrateKbps: 8000), (120, 144, 0));
      // A minute on mobile data.
      expect(film(targetSeconds: 60), (60, 226, 0));
    });

    test('never holds more in memory than the device may, and the disk takes '
        'what is over', () {
      expect(film(capMb: 256), (120, 256, 120));
      expect(film(capMb: 64), (120, 64, 256));
    });

    test('holds up to the cap where its size or its length is unknown', () {
      for (final from in [BitrateSource.label, BitrateSource.assumed]) {
        expect(film(from: from), (120, 1024, 0), reason: '$from');
        expect(film(from: from, capMb: 256), (120, 256, 120), reason: '$from');
      }
    });

    test('holds 64 MiB at least, whatever its label says of its size', () {
      expect(film(targetSeconds: 180, bitrateKbps: 400), (120, 64, 0));
    });

    test('holds what the viewer picked', () {
      expect(film(pickedMb: 1024), (409, 1024, 256));
      expect(film(pickedMb: 64), (360, 64, 256));
      expect(film(picked: const Duration(minutes: 10)), (600, 1024, 256));
    });

    test('is no example for Windows and Linux, nor for all else on these', () {
      expect(film(platform: TargetPlatform.windows), (360, 512, 0));
      expect(film(platform: TargetPlatform.linux), (360, 512, 0));
      expect(film(media: BufferMedia.adaptive), (360, 1024, 256));
      expect(film(media: BufferMedia.live), (360, 1024, 0));
      expect(film(media: BufferMedia.torrent), (360, 64, 0));
      expect(film(media: BufferMedia.local), (360, 1024, 0));
    });
  });

  group('a film from the web on Android', () {
    /// How many seconds, and how many MiB in memory and on disk.
    (int, int, int) film({
      BufferMedia media = BufferMedia.httpFile,
      int targetSeconds = 360,
      bool television = false,
      int? pickedMb,
      Duration? picked,
    }) {
      final budget = budgetFromPlan(
        plan(media: media, targetSeconds: targetSeconds, bitrateKbps: 21000),
        platform: TargetPlatform.android,
        television: television,
        userBufferMb: pickedMb,
        userMaxBuffer: picked,
      );
      return (
        budget.maxBuffer.inSeconds,
        budget.maxBytes ~/ _mib,
        budget.diskCacheBytes ~/ _mib,
      );
    }

    test('has two minutes ahead, or one on mobile data, and up to 1 GiB on '
        'disk for them', () {
      expect(film(), (120, 64, 1024));
      expect(film(targetSeconds: 180), (120, 64, 1024));
      expect(film(targetSeconds: 60), (60, 64, 1024));
    });

    test('has the length and the memory the viewer picked', () {
      expect(film(picked: const Duration(minutes: 10)), (600, 64, 1024));
      // 128 MB hold 51 s, and the disk the rest. 1 GB may be 256 here: 102 s.
      expect(film(pickedMb: 128), (120, 128, 1024));
      expect(film(pickedMb: 1024), (120, 256, 1024));
    });

    test('has all of it in memory on a television', () {
      expect(film(television: true), (360, 64, 0));
    });

    test('is the only one: all else keeps its length and 256 MiB at most', () {
      expect(film(media: BufferMedia.adaptive), (360, 64, 256));
      expect(film(media: BufferMedia.live), (360, 64, 0));
      expect(film(media: BufferMedia.torrent), (360, 64, 0));
      expect(film(media: BufferMedia.local), (360, 64, 0));
    });
  });

  test('playback starts at 1 s, and goes on after a stall at 3 s', () {
    for (final platform in TargetPlatform.values) {
      final budget = budgetFromPlan(plan(), platform: platform);
      expect(
        (budget.startBuffer, budget.afterRebuffer),
        (const Duration(seconds: 1), const Duration(seconds: 3)),
        reason: '$platform',
      );
    }
  });

  test('30 s stay for seeking back, but not of a file on the device', () {
    Duration back(BufferMedia media) => budgetFromPlan(
      plan(media: media),
      platform: TargetPlatform.android,
    ).backBuffer;
    for (final media in BufferMedia.values) {
      expect(
        back(media),
        media == BufferMedia.local
            ? Duration.zero
            : const Duration(seconds: 30),
        reason: '$media',
      );
    }
  });

  test('loading goes on until 15 s are ahead, never more than the length', () {
    for (final planned in [1, 20, 180]) {
      for (final picked in [null, Duration.zero, const Duration(hours: 2)]) {
        for (final pickedMb in [null, 1]) {
          final budget = budgetFromPlan(
            plan(targetSeconds: planned),
            platform: TargetPlatform.android,
            userBufferMb: pickedMb,
            userMaxBuffer: picked,
          );
          final reason = 'planned $planned s, picked $picked and $pickedMb MB';
          expect(budget.minBuffer, const Duration(seconds: 15), reason: reason);
          expect(
            budget.maxBuffer,
            greaterThanOrEqualTo(budget.minBuffer),
            reason: reason,
          );
        }
      }
    }
  });
}

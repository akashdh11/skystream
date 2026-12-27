// SkyStream's shelf on a device (plan 6C, task 6C-4), without its page: the
// real app, and in its stores 41 repositories, 40 with 30 extensions each and
// one whose list is 4 MiB, and 300 installed extensions of theirs. It listens
// to `extensionShelfProvider` as a hub does, and reports extshelf:
// - open_first_ms and open_whole_ms, from the first listener until the view of
//   what is installed, and until the view with the last row;
// - open_max_gap_ms, the longest the UI isolate was held up meanwhile. The
//   plan's budget is 16 ms (6C-4), judged by whoever delivers;
// - large_ms and large_max_gap_ms, the same from a check that changed the
//   4 MiB list alone until its rows are there;
// - again_ms and again_max_gap_ms, from an install until it is told of, for
//   which nothing is decoded.
//
// And its memory, sampled at three steps, each once the app is idle on it:
// 1. `bare`: no sooner than 60 s after the start, the rows in the stores and no
//    shelf;
// 2. `shelf-open`: every list read, a hub listening;
// 3. `shelf-freed`: two minutes and ten seconds after the last hub went, to be
//    read beside `bare`.
//
// Once the app is idle on a step it prints `PERF_TOUR step=<name> budget=no`,
// then dwells 6 s, and it ends with `PERF_TOUR budget=done` and `PERF_TOUR
// done`: the memory tour's protocol (memory_tour_test.dart).
// tool/perf/memory_tour.sh reads the lines from logcat, and saves `dumpsys
// meminfo` 1.5 s after each step. The rows come off the app in a finally,
// whatever the test found.
//
// It samples with adb, so it runs on Android only, and only through
// memory_tour.sh --target, on a fresh boot with the run first, into a folder of
// its own (tool/perf/README.md, "The memory suites"). One run gives the times
// too, as the drive is a profile build:
//
// ```
// bash tool/perf/at_1080p.sh --serial SERIAL -- \
//   bash tool/perf/memory_tour.sh --serial SERIAL \
//   --target integration_test/perf/memory_shelf_test.dart \
//   --out build/perf-shelf-1080/memory_shelf.memory_tour.json
// cp build/perf/extshelf.perf.json build/perf-shelf-1080/
// ```
//
// The live binding's default timeout is Timeout.none, so the test passes its
// own: 12 minutes, inside the script's deadline.

// The PERF_TOUR lines are the memory tour's protocol with memory_tour.sh.
// ignore_for_file: avoid_print

import 'dart:convert' show jsonEncode;
import 'dart:developer' show Timeline;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionPluginRecord, ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart' show ShelfView;
import 'package:sky_test/sky_test.dart' show MaxGapProbe;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/background/background_updates_provider.dart'
    show backgroundUpdatesWantedProvider;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider, extensionRepositoryStoreProvider;
import 'package:skystream/common/extensions/extension_shelves.dart';

import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

const _sky = ExtensionSystem.skystream;

/// How long after the start `bare` is sampled at the soonest (I8).
const _reclaimed = Duration(seconds: 60);

const _repositories = 40;
const _entriesEach = 30;
const _installed = 300;
const _largeBytes = 4 * 1024 * 1024;

String _urlOf(int i) => 'https://shelf$i.invalid/repo.json';
final String _largeUrl = _urlOf(_repositories);

Map<String, Object?> _entry(String id, int version) => {
  'packageName': id,
  'name': 'Provider $id',
  'version': version,
  'url': 'https://files.invalid/$id.sky',
  'description':
      'What $id does, in the words of the one who made it: films and series '
      'from one site, with subtitles in the languages it has.',
  'iconUrl': 'https://files.invalid/$id.png',
  'authors': ['Someone', 'Someone else'],
  'languages': ['en', 'hi'],
  'categories': ['Movie', 'TvSeries'],
  'fileSize': 48213,
  'status': 1,
};

String _listing(int repository, List<Map<String, Object?>> entries) =>
    jsonEncode({
      'manifest': {
        'name': 'Repository $repository',
        'id': 'shelf.$repository',
        'pluginLists': ['https://shelf$repository.invalid/plugins.json'],
      },
      'lists': [
        {
          'url': 'https://shelf$repository.invalid/plugins.json',
          'etag': null,
          'plugins': entries,
        },
      ],
    });

String _large(int version) {
  final one = jsonEncode(_entry('shelf.large.p00000', version)).length + 1;
  return _listing(_repositories, [
    for (var i = 0; i < _largeBytes ~/ one; i++)
      _entry('shelf.large.p${'$i'.padLeft(5, '0')}', version),
  ]);
}

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("SkyStream's shelf: 40 lists and one of 4 MiB, a change of the "
      'large one, an install, and its memory', (tester) async {
    final app = await startApp(
      tester,
      binding,
      // The app's own update pass comes 30 s in, and would ask 41 hosts that
      // don't exist while the times are taken.
      overrides: [backgroundUpdatesWantedProvider.overrideWithValue(false)],
    );
    expectAnimationsOn(tester, find.byType(AppShell));
    final container = app.container;
    final repositories = container.read(extensionRepositoryStoreProvider);
    final plugins = container.read(extensionPluginStoreProvider);
    const installed = ExtensionId(_sky, 'shelf.r0.p0');
    ExtensionId before(int i) => ExtensionId(
      _sky,
      'shelf.r${i % _repositories}.p${1 + i ~/ _repositories}',
    );

    Future<void> store(String url, String listing) {
      final at = DateTime.now().toUtc();
      return repositories.recordCheck(
        _sky,
        url,
        at: at,
        updatedAt: at,
        listingJson: listing,
      );
    }

    ProviderSubscription<AsyncValue<ShelfView>>? hub;
    ShelfView? view() => hub?.read().value;

    /// How long [act] takes until [done], in ms, and the longest gap then.
    Future<({num ms, num gap})> measured(
      Future<void> Function() act,
      bool Function() done,
      String what,
    ) async {
      final probe = MaxGapProbe.start();
      final since = Timeline.now;
      await act();
      await pollUntil(done, within: const Duration(seconds: 60), what: what);
      final ms = (Timeline.now - since) / 1000;
      return (ms: ms, gap: probe.stop().inMicroseconds / 1000);
    }

    try {
      for (var i = 0; i <= _repositories; i++) {
        await repositories.upsert(
          ExtensionRepository(
            system: _sky,
            url: _urlOf(i),
            kind: ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.now().toUtc(),
            position: 1000 + i,
          ),
        );
        await store(
          _urlOf(i),
          i == _repositories
              ? _large(1)
              : _listing(i, [
                  for (var p = 0; p < _entriesEach; p++)
                    _entry('shelf.r$i.p$p', 1),
                ]),
        );
      }
      // Switched off, all of them, so that the app doesn't try to run them:
      // they have no files.
      await plugins.setEnabled(installed, false);
      for (var i = 0; i < _installed; i++) {
        await plugins.upsert(
          ExtensionPluginRecord(
            id: before(i),
            name: 'Provider ${before(i).id}',
            repositoryUrl: _urlOf(i % _repositories),
            installedVersion: '1',
            enabled: false,
          ),
        );
      }
      await realDelay(
        _reclaimed - Duration(microseconds: Timeline.now - app.startedAt),
      );
      await waitForIdle(binding);
      print('PERF_TOUR step=bare budget=no');
      await realDelay(const Duration(seconds: 6));

      num? first;
      final open = await measured(
        () async {
          final since = Timeline.now;
          hub = container.listen(extensionShelfProvider(_sky), (_, next) {
            if (next.hasValue) first ??= (Timeline.now - since) / 1000;
          });
        },
        () => (view()?.repositories?.length ?? 0) > _repositories,
        "the shelf's last row",
      );
      reportPerf(binding, 'extshelf', {
        'open_first_ms': first!,
        'open_whole_ms': open.ms,
        'open_max_gap_ms': open.gap,
      });

      // The text is made before the clock starts: a check makes it on a
      // worker, and this one on the UI isolate.
      final changed = _large(2);
      final large = await measured(
        () => store(_largeUrl, changed),
        () => view()!.repositories!.last.items!.first.version == '2',
        'the changed list',
      );
      final again = await measured(
        () => plugins.setInstalled(
          installed,
          version: '1',
          repositoryUrl: _urlOf(0),
        ),
        () => view()!.installed.any((one) => one.item.id == installed),
        'the install',
      );
      reportPerf(binding, 'extshelf', {
        'large_ms': large.ms,
        'large_max_gap_ms': large.gap,
        'again_ms': again.ms,
        'again_max_gap_ms': again.gap,
      });
      await waitForIdle(binding);
      print('PERF_TOUR step=shelf-open budget=no');
      await realDelay(const Duration(seconds: 6));

      hub!.close();
      hub = null;
      await realDelay(kShelfKept + const Duration(seconds: 10));
      final kept = container.read(extensionShelfProvider(_sky).exists);
      await waitForIdle(binding);
      print('PERF_TOUR step=shelf-freed budget=no');
      await realDelay(const Duration(seconds: 6));
      print('PERF_TOUR budget=done');
      print('PERF_TOUR done');
      // Once every sample is taken.
      expect(kept, isFalse, reason: 'the shelf is freed two minutes on');
    } finally {
      hub?.close();
      await plugins.remove(installed);
      for (var i = 0; i < _installed; i++) {
        await plugins.remove(before(i));
      }
      for (var i = 0; i <= _repositories; i++) {
        await repositories.remove(_sky, _urlOf(i));
      }
    }
    app.restore();
  }, timeout: const Timeout(Duration(minutes: 12)));
}

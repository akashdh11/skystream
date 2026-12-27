/// The perf run (`.github/workflows/perf.yml`): the emulator it measures
/// on, when it runs, and how `tool/perf/run_android.sh`,
/// `tool/perf/memory_tour.sh` and `tool/perf/search60.sh` drive the suites.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';

void main() {
  final yaml = loadYaml(
    File('.github/workflows/perf.yml').readAsStringSync(),
  ) as YamlMap;
  final job = (yaml['jobs'] as YamlMap)['android-emulator'] as YamlMap;
  final steps = (job['steps'] as YamlList).cast<YamlMap>();
  final runner = steps.firstWhere(
    (s) => '${s['uses']}'.startsWith('reactivecircus/android-emulator-runner'),
  );
  final emulator = runner['with'] as YamlMap;
  test(
    'the emulator is API 30, x86_64, a pinned Pixel 6 profile, with 2 GB',
    () => expect(
      (
        emulator['api-level'],
        emulator['arch'],
        emulator['profile'],
        emulator['ram-size'],
      ),
      (30, 'x86_64', 'pixel_6', '2048M'),
    ),
  );
  test(
    'the emulator keeps animations on, so nothing measures Reduce Motion fades',
    () => expect(emulator['disable-animations'], isFalse),
  );
  // As every app build since plan 2A: the Go artifacts are not committed.
  test(
    "the measured app gets this commit's TorrServer from go-artifacts.yml",
    () {
      final go = (yaml['jobs'] as YamlMap)['go'] as YamlMap;
      expect(go['uses'], './.github/workflows/go-artifacts.yml');
      expect(job['needs'], 'go');
      final get = steps.singleWhere(
        (s) => s['uses'] == './.github/actions/torrserver',
      );
      expect((get['with'] as YamlMap)['artifact'], 'torrserver-android');
      expect((get['with'] as YamlMap)['key'], r'${{ needs.go.outputs.key }}');
      expect(
        steps.where((s) => '${s['run']}'.contains('assets/torrserver')),
        isEmpty,
        reason: 'the action leaves only the Android library in place',
      );
    },
  );

  test('it runs by hand alone', () {
    expect((yaml['on'] as YamlMap).keys, ['workflow_dispatch']);
  });
  test('it runs the preview flavor from a clean results folder, and compares the results', () {
    expect(
      File('tool/perf/run_android.sh').readAsStringSync(),
      allOf(contains('--flavor preview'), contains('rm -rf build/perf')),
    );
    // Every drive keeps the app (Ruling F4) and skips DDS (Ruling F2): no
    // `flutter drive` command may lack either flag. Continuation lines are
    // joined first, and comments are skipped.
    for (final script in [
      'tool/perf/run_android.sh',
      'tool/perf/memory_tour.sh',
      'tool/perf/search60.sh',
    ]) {
      final commands = File(script)
          .readAsStringSync()
          .replaceAll('\\\n', ' ')
          .split('\n');
      final drives = commands
          .where(
            (l) => l.contains('flutter drive') && !l.trimLeft().startsWith('#'),
          )
          .toList();
      expect(drives, isNotEmpty, reason: '$script runs no drive');
      for (final line in drives) {
        expect(
          line,
          allOf(contains('--keep-app-running'), contains('--no-dds')),
          reason: '$script: $line',
        );
      }
    }
    expect(
      jobRuns('.github/workflows/perf.yml', 'android-emulator').join('\n'),
      contains('tool/perf/compare.dart'),
    );
  });
  // Before the driver connects, a drive waits for the VM service without a
  // limit, so an app that crashes at start would hang until the job's timeout,
  // and a job cancelled that way skips the compare and the upload.
  test("a hung drive fails the emulator step within the job's time, so the job "
      'still compares and uploads', () {
    expect(
      runner['timeout-minutes'],
      allOf(
        isA<int>(),
        greaterThan(0),
        lessThan(job['timeout-minutes'] as int),
      ),
    );
  });
  // Ruling 3T-68, from plan 3T's exit round: 13.8 min on the phone emulator
  // before search60, which still counts 3.1 (Ruling 2K-54), so a cold runner's
  // whole run is about (13.8 + 3.1) min × 6, 106 with the emulator's boot; the
  // step 1.5 times that, rounded up, and the job 30 minutes more.
  test("the suites step has 180 minutes and the job 210, as plan 3F's exit "
      'measured them', () {
    expect((runner['timeout-minutes'], job['timeout-minutes']), (180, 210));
  });
  // search60 runs last, through tool/perf/search60.sh with its default
  // deadline: a search60 drive that hangs must be stopped by that deadline
  // inside the step's time, so that run_android.sh still prints its summary
  // and the compare still runs.
  test("search60.sh's default deadline is 2400 s, inside the suites step's "
      'time', () {
    final deadline = RegExp(
      r"^serial='' .*\bdeadline_s=(\d+)$",
      multiLine: true,
    ).firstMatch(File('tool/perf/search60.sh').readAsStringSync())?[1];
    expect(deadline, '2400');
    expect(
      int.parse(deadline!) / 60,
      lessThan(runner['timeout-minutes'] as int),
    );
  });
  test('it compares whenever the suites ran, a failed suite included, and not '
      'after an earlier step failed', () {
    final id = runner['id'];
    expect(id, isA<String>(), reason: 'the compare reads the step by its id');
    final compare = steps.singleWhere(
      (s) => '${s['run']}'.contains('tool/perf/compare.dart'),
    );
    expect(
      compare['if'],
      "\${{ !cancelled() && steps.$id.outcome != 'skipped' }}",
    );
  });
  // packages/nightfall/test/kit_purity_test.dart holds four workflows to one
  // pin, and this one is not among them, so a bump of ci.yml's pin that missed
  // this file would move the numbers under the baseline.
  test('it builds with the Flutter that ci.yml pins', () {
    final ci = loadYaml(
      File('.github/workflows/ci.yml').readAsStringSync(),
    ) as YamlMap;
    expect(
      (yaml['env'] as YamlMap)['FLUTTER_VERSION'],
      allOf(isNotNull, (ci['env'] as YamlMap)['FLUTTER_VERSION']),
    );
  });
  // `--require` makes a metric that was never measured a finding, not a pass.
  // Each kind of run has one list, which perf.yml and the README read with
  // `paste`, so that a metric added to a run is added once, and no copy of the
  // list can fall behind.
  group('one --require list per kind of run, read and never copied', () {
    const android = 'tool/perf/require/android.txt';
    const desktop = 'tool/perf/require/desktop.txt';
    const tour = 'tool/perf/require/tour.txt';
    const search60 = 'tool/perf/require/search60.txt';
    const homeCached = 'tool/perf/require/home_cached.txt';
    const tv = 'tool/perf/require/tv.txt';
    String reads(String list) => list == tv
        // A TV's run makes what every device makes, and its own.
        ? '--require "\$(cat $android $tv | paste -sd, -)"'
        : '--require "\$(paste -sd, $list)"';
    for (final list in [android, desktop, tour, search60, homeCached]) {
      test('$list holds one metric per line, sorted, with no blank, comment '
          'or repeat', () {
        final text = File(list).readAsStringSync();
        expect(text, endsWith('\n'), reason: 'paste reads whole lines');
        final metrics = text.substring(0, text.length - 1).split('\n');
        for (final metric in metrics) {
          expect(
            metric,
            matches(RegExp(r'^[a-z][a-z0-9_]*(\.[A-Za-z0-9_]+)+$')),
            reason: 'paste would pass "$metric" to --require as it is',
          );
        }
        expect(metrics, [...metrics]..sort(), reason: 'sorted');
        expect(metrics.toSet(), hasLength(metrics.length), reason: 'repeats');
      });
    }
    test("android.txt requires the tour's samples outside the spec's tour, "
        'which every Android run takes', () {
      expect(
        File(android).readAsLinesSync(),
        containsAll(const [
          'memory.tour_devpage_pss_mb',
          'memory.tour_player_pss_mb',
          'memory.tour_background_pss_mb',
          'memory.tour_trimmed_pss_mb',
        ]),
      );
      expect(
        File(tour).readAsLinesSync().where((m) => m.endsWith('_pss_mb')),
        isEmpty,
        reason: "an operator's tour has no step outside the spec's tour",
      );
    });
    // Spec §7's search budget (Ruling 2K-11): run_android.sh runs search60
    // last, so every Android run measures both, and a search60 run judged
    // alone needs them too. The Java heap is reported, never budgeted.
    test("android.txt holds search60's two budgeted names, and search60.txt "
        'holds them alone', () {
      const budgeted = [
        'memory.search60_pss_peak_mb',
        'memory.search60_repeat_growth_mb',
      ];
      expect(File(android).readAsLinesSync(), containsAll(budgeted));
      expect(File(search60).readAsLinesSync(), budgeted);
      final metrics =
          (loadYaml(File('tool/perf/budgets.yaml').readAsStringSync())
                  as YamlMap)['metrics']
              as YamlMap;
      for (final metric in budgeted) {
        expect(metrics.containsKey(metric), isTrue, reason: metric);
      }
      expect(metrics.containsKey('memory.search60_java_heap_mb'), isFalse);
    });
    // Plan 3E (I7; Ruling 3E-22): startup.home_cached_ms is a step of its own,
    // home_cached.sh, judged with its own list. The workflow's run doesn't make
    // it, so android.txt, which perf.yml requires, must not name it.
    test('tool/perf/require/home_cached.txt holds startup.home_cached_ms '
        "alone, budgeted, and android.txt doesn't hold it", () {
      expect(File(homeCached).readAsLinesSync(), ['startup.home_cached_ms']);
      final metrics =
          (loadYaml(File('tool/perf/budgets.yaml').readAsStringSync())
                  as YamlMap)['metrics']
              as YamlMap;
      expect(
        metrics['startup.home_cached_ms'],
        isNotNull,
        reason: 'its line in budgets.yaml judges it',
      );
      expect(
        File(android).readAsLinesSync(),
        isNot(contains('startup.home_cached_ms')),
        reason:
            "the workflow's run never measures it, so it would read missing",
      );
    });
    // Plan 3T (Ruling 3T-17): every Android run makes Search's hold,
    // search_dpad_hold_test, CI's pixel_6 included, so android.txt, which
    // perf.yml requires, names its timeline's six names and its frames' seven,
    // as Home's hold has them. The grid's timed presses are a TV's alone: a
    // phone can't make search_key_to_focus or search_type, which their
    // budgets read as not measured, so android.txt must name neither, and on
    // a TV the suite's own check stands in for the require.
    // Plan 3F's hold (Ruling 3F-24), explore_dpad_hold_test, joins them on
    // every Android run, so android.txt names its six and its frames' seven
    // as well, and the title names the three holds (Ruling 3F-87).
    // Plan 4A's holds of a title's links, sources_dpad_hold_test, come after
    // them, the panel's and the player's. The hold of plan 4B's title page is
    // a TV's alone, with its timed presses: a phone has no first focus there.
    test("android.txt holds the names of Home's, Search's, Explore's and the "
        "links' holds and their frames, and none of the TV-only metrics of "
        "Search and the title page", () {
      final lines = File(android).readAsLinesSync();
      List<String> namedFor(String prefix) => [
        for (final metric in lines)
          if (metric.startsWith('$prefix.')) metric.substring(prefix.length),
      ];
      const timeline = [
        '.build_p90_ms',
        '.build_p99_ms',
        '.build_worst_ms',
        '.raster_p90_ms',
        '.raster_p99_ms',
        '.raster_worst_ms',
      ];
      const frames = [
        '.build_p90_ms',
        '.build_p99_ms',
        '.build_worst_ms',
        '.frames',
        '.raster_p90_ms',
        '.raster_p99_ms',
        '.raster_worst_ms',
      ];
      for (final hold in [
        'home_hold',
        'search_hold',
        'explore_hold',
        'sources_hold',
        'source_rows_hold',
      ]) {
        expect(namedFor(hold), timeline, reason: "$hold: the timeline's six");
        expect(
          namedFor('${hold}_frames'),
          frames,
          reason: "${hold}_frames: the recorder's seven",
        );
      }
      expect(
        [
          for (final metric in lines)
            if (metric.startsWith('search_key_to_focus.') ||
                metric.startsWith('search_type.') ||
                metric.startsWith('title_hold') ||
                metric.startsWith('title_key_to_focus.'))
              metric,
        ],
        isEmpty,
        reason: 'a phone never makes them, so they would read missing',
      );
      final metrics =
          (loadYaml(File('tool/perf/budgets.yaml').readAsStringSync())
                  as YamlMap)['metrics']
              as YamlMap;
      for (final metric in [
        'search_key_to_focus.max_ms',
        'search_type.max_ms',
        'title_hold.build_p90_ms',
        'title_key_to_focus.max_ms',
      ]) {
        expect(
          metrics[metric],
          isNotNull,
          reason: '$metric: budgeted, so a run without it reads not measured',
        );
      }
    });
    test("perf.yml's Compare step reads android.txt, and lists no metric "
        'itself', () {
      final run =
          '${steps.singleWhere((s) => '${s['run']}'.contains('tool/perf/compare.dart'))['run']}';
      expect(run, contains(reads(android)));
      for (final metric in File(android).readAsLinesSync()) {
        expect(run, isNot(contains(metric)), reason: 'a copy of $metric');
      }
    });
    test("the README judges each run's folder by that run's list: "
        'android.txt and tv.txt on a TV, desktop.txt on a desktop, tour.txt for a '
        'tour alone, search60.txt for search60 alone, home_cached.txt for '
        "Home's cached start", () {
      // The README's commands, with continuation lines joined.
      final commands = File('tool/perf/README.md')
          .readAsStringSync()
          .replaceAll('\\\n', ' ')
          .split('\n')
          .where(
            (l) =>
                l.contains('tool/perf/compare.dart') &&
                RegExp(
                  r'--results build/perf(-manual|-search60(-\d+)?|-home-cached)?'
                  r'(\s|$)',
                ).hasMatch(l),
          )
          .toList();
      String listFor(String command) => command.contains('build/perf-manual')
          ? tour
          : command.contains('build/perf-search60')
          ? search60
          : command.contains('build/perf-home-cached')
          ? homeCached
          : RegExp(r'--class desktop(\s|$)').hasMatch(command)
          ? desktop
          : RegExp(r'--class tv_low(\s|$)').hasMatch(command)
          ? tv
          : android;
      expect(
        [for (final command in commands) listFor(command)],
        containsAll([tv, desktop, tour, search60, homeCached]),
        reason: '$commands',
      );
      // Each command reads its own run's list from its file, and copies none.
      for (final command in commands) {
        expect(command, contains(reads(listFor(command))), reason: command);
      }
    });
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/compare.dart' show runCompare;
import '../../tool/perf/src/perf_compare.dart';

const _yaml = '''
metrics:
  rail_hold.build_p90_ms: {max: {tv_low: 8}}
  idle_kit.requests_5s: {max: {all: 0}}
  memory.tour_pss_peak_mb: {max: {tv_low: 220}}
tolerances:
  time_ms: {relative: 0.10, absolute: 2}
  memory_mb: {relative: 0.10, absolute: 5}
  count: {absolute: 0}
''';

/// A results folder from a run that started at [startedAtMs], deleted after the test.
Directory _run({int startedAtMs = 0}) {
  final dir = Directory.systemTemp.createTempSync('perf');
  addTearDown(() => dir.deleteSync(recursive: true));
  File('${dir.path}/run.json')
      .writeAsStringSync('{"startedAtMs": $startedAtMs}');
  return dir;
}

void main() {
  final budgets = Budgets.parse(_yaml);
  test('a value at the limit passes and one above fails', () {
    expect(
      checkBudgets(
        {'rail_hold.build_p90_ms': 8},
        budgets,
        deviceClass: 'tv_low',
      ),
      isEmpty,
    );
    expect(
      checkBudgets(
        {'rail_hold.build_p90_ms': 8.1},
        budgets,
        deviceClass: 'tv_low',
      ).single.kind,
      FindingKind.overBudget,
    );
  });
  test(
    'a budget for all classes applies to each',
    () => expect(
      checkBudgets(
        {'idle_kit.requests_5s': 1},
        budgets,
        deviceClass: 'phone_low',
      ),
      hasLength(1),
    ),
  );
  test('a required metric that was not measured fails; others pass as not measured', () {
    expect(
      checkBudgets(
        {},
        budgets,
        deviceClass: 'tv_low',
        required: {'idle_kit.requests_5s'},
      ).single.kind,
      FindingKind.missing,
    );
    expect(checkBudgets({}, budgets, deviceClass: 'tv_low'), isEmpty);
  });
  test('a regression needs both the relative and the absolute margin', () {
    // Base 5 ms: worse means above 5.5 ms (10 %) and above 7 ms (2 ms).
    expect(
      checkRegressions(
        {'rail_hold.build_p90_ms': 7.5},
        {'rail_hold.build_p90_ms': 5},
        budgets,
      ).single.kind,
      FindingKind.regression,
    );
    expect(
      checkRegressions(
        {'rail_hold.build_p90_ms': 6.5},
        {'rail_hold.build_p90_ms': 5},
        budgets,
      ),
      isEmpty,
    );
    expect(
      checkRegressions(
        {'rail_hold.build_p90_ms': 6.9},
        {'rail_hold.build_p90_ms': 6},
        budgets,
      ),
      isEmpty,
    );
    expect(
      checkRegressions(
        {'idle_kit.requests_5s': 1},
        {'idle_kit.requests_5s': 0},
        budgets,
      ),
      hasLength(1),
    );
  });
  test(
    'a baseline metric missing from the results is missing',
    () => expect(
      checkRegressions({}, {'rail_hold.build_p90_ms': 5}, budgets).single.kind,
      FindingKind.missing,
    ),
  );
  test('start-up micros become milliseconds and meminfo KB become MB', () {
    final dir = _run();
    File('${dir.path}/start_up_info.json')
        .writeAsStringSync('{"timeToFirstFrameRasterizedMicros": 2345678}');
    File('${dir.path}/memory_tour.json').writeAsStringSync(
      '{"peakPssKb": 225280, "killLines": [], "processLost": false}',
    );
    final r = collectResults(dir);
    expect(r['startup.engine_first_frame_ms'], closeTo(2345.678, 1e-6));
    expect(r['memory.tour_pss_peak_mb'], 220);
    expect((r['memory.lmk_kills'], r['memory.process_lost']), (0, 0));
  });
  test('timeline summaries map onto the rail metrics', () {
    final dir = _run();
    File('${dir.path}/rail_hold_timeline.timeline_summary.json')
        .writeAsStringSync(
          '{"frame_count": 150, "90th_percentile_frame_build_time_millis": 7.5, "worst_frame_rasterizer_time_millis": 31.0}',
        );
    expect(collectResults(dir), containsPair('rail_hold.build_p90_ms', 7.5));
    expect(
      collectResults(dir),
      containsPair('rail_hold.raster_worst_ms', 31.0),
    );
  });
  test('a hold with no frames is missing, not a pass', () {
    final dir = _run();
    File('${dir.path}/rail_hold_timeline.timeline_summary.json')
        .writeAsStringSync(
          '{"frame_count": 0, "90th_percentile_frame_build_time_millis": 0}',
        );
    expect(
      collectResults(dir).keys.where((k) => k.startsWith('rail_hold.')),
      isEmpty,
    );
  });
  test('a file from before the run reads as missing', () {
    final dir = _run(startedAtMs: DateTime.now().millisecondsSinceEpoch);
    File('${dir.path}/start_up_info.json')
      ..writeAsStringSync('{"timeToFirstFrameRasterizedMicros": 2345678}')
      ..setLastModifiedSync(DateTime(2020));
    expect(
      collectResults(dir).containsKey('startup.engine_first_frame_ms'),
      isFalse,
    );
  });
  test('the committed budgets carry the spec 7 values', () {
    final b = Budgets.parse(File('tool/perf/budgets.yaml').readAsStringSync());
    // The desktop's only start-up measure. On Android it reads above the true
    // cold start, which cold_start.fully_drawn_ms judges, so it is reported
    // there, and still compared with a baseline (1J's final wave).
    expect(b.max['startup.engine_first_frame_ms'], {'desktop': 1000});
    expect(b.max['cold_start.fully_drawn_ms'], {
      'tv_low': 2500,
      'phone_low': 1500,
    });
    expect(b.max['rail_hold.build_p90_ms'], {'tv_low': 8});
    expect(b.max['rail_hold.raster_p90_ms'], {'tv_low': 12});
    expect(b.max['rail_hold.build_worst_ms'], {'tv_low': 50});
    expect(b.max['key_to_focus.max_ms'], {'tv_low': 50});
    expect(b.max['idle_shell.requests_5s'], {'all': 0});
    expect(b.max['ui.after_start_max_gap_ms'], {'tv_low': 16});
    expect(b.max['ui.tab_switch_max_gap_ms'], {'tv_low': 50});
    expect(b.max['memory.tour_pss_peak_mb'], {'tv_low': 220});
    expect(b.max['decode.max_over_drawn_ratio'], {'all': 1.05});
  });

  // Everything below covers what the ten tests above leave open.

  group('the budgets file', () {
    Budgets committed() =>
        Budgets.parse(File('tool/perf/budgets.yaml').readAsStringSync());

    test(
      'the committed budgets hold the other spec 7 lines, and nothing else',
      () {
        final b = committed();
        expect(b.max['startup.home_cached_ms'], {'tv_low': 3500});
        expect(b.max['idle_kit.requests_5s'], {'all': 0});
        expect(b.max['rail_hold.raster_worst_ms'], {'tv_low': 50});
        expect(b.max['memory.lmk_kills'], {'all': 0});
        expect(b.max['memory.process_lost'], {'all': 0});
        expect(b.max['memory.search60_pss_peak_mb'], {'tv_low': 280});
        expect(b.max['memory.search60_repeat_growth_mb'], {'tv_low': 10});
        // The kit's hero-and-rails screen (plan 3C, Ruling 3C-25): no frame
        // outside the hero's slide changes, one change per 5 s at most, and
        // every decode at its drawn size plus 5 %.
        expect(b.max['idle_kit_hero.requests_5s'], {'all': 0});
        expect(b.max['idle_kit_hero.transitions_per_5s'], {'all': 1});
        expect(b.max['decode_hero_rails.max_over_drawn_ratio'], {'all': 1.05});
        // The return to Search, held to a tab switch's line (plan 3I, decision
        // 26).
        expect(b.max['ui.search_return_max_gap_ms'], {'tv_low': 50});
        // The low class's image cache cap, measured (plan 3B, Ruling 3B-23):
        // no poster decoded again on the walk back, and no slide change in
        // the walk whose backdrop the cache let go, judged on TV-low alone.
        expect(b.max['cache_cap.poster_redecodes'], {'tv_low': 0});
        expect(b.max['cache_cap.backdrop_misses'], {'tv_low': 0});
        expect(
          b.max.keys,
          unorderedEquals(const [
            'cold_start.fully_drawn_ms',
            'startup.engine_first_frame_ms',
            'startup.home_cached_ms',
            'idle_kit.requests_5s',
            'idle_kit_hero.requests_5s',
            'idle_kit_hero.transitions_per_5s',
            'idle_shell.requests_5s',
            'rail_hold.build_p90_ms',
            'rail_hold.raster_p90_ms',
            'rail_hold.build_worst_ms',
            'rail_hold.raster_worst_ms',
            'key_to_focus.max_ms',
            'ui.after_start_max_gap_ms',
            'ui.tab_switch_max_gap_ms',
            'ui.search_return_max_gap_ms',
            'memory.tour_pss_peak_mb',
            'memory.lmk_kills',
            'memory.process_lost',
            'memory.search60_pss_peak_mb',
            'memory.search60_repeat_growth_mb',
            'decode.max_over_drawn_ratio',
            'decode_hero_rails.max_over_drawn_ratio',
            'cache_cap.poster_redecodes',
            'cache_cap.backdrop_misses',
            'home_hold.build_p90_ms',
            'home_hold.raster_p90_ms',
            'home_hold.build_worst_ms',
            'home_hold.raster_worst_ms',
            'home_key_to_focus.max_ms',
            'idle_home.requests_5s',
            'idle_home_paused.requests_5s',
            'hero.transitions_per_5s',
            'hero.transition_max_ms',
            'search_hold.build_p90_ms',
            'search_hold.raster_p90_ms',
            'search_hold.build_worst_ms',
            'search_hold.raster_worst_ms',
            'search_key_to_focus.max_ms',
            'search_type.max_ms',
            'explore_hold.build_p90_ms',
            'explore_hold.raster_p90_ms',
            'explore_hold.build_worst_ms',
            'explore_hold.raster_worst_ms',
            'explore_key_to_focus.max_ms',
            'idle_explore.requests_5s',
            'idle_explore_paused.requests_5s',
            'explore_hero.transitions_per_5s',
            'explore_hero.transition_max_ms',
            'idle_library.requests_5s',
            'library_progress.build_p90_ms',
            'library_hold.build_p90_ms',
            'library_hold.raster_p90_ms',
            'library_hold.build_worst_ms',
            'library_hold.raster_worst_ms',
            'library_key_to_focus.max_ms',
            'library_open.max_gap_ms',
            'library_after_open.max_gap_ms',
            'library_import.ui_max_gap_ms',
            'settings_page.first_build_ms',
            'settings_hold.build_p90_ms',
            'settings_hold.raster_p90_ms',
            'settings_hold.build_worst_ms',
            'settings_hold.raster_worst_ms',
            'settings_key_to_focus.max_ms',
            'settings_preview.build_worst_ms',
            'idle_settings.requests_5s',
            'extension_hub_page.first_build_ms',
            'extension_hub_work.fill_max_gap_ms',
            'extension_hub_work.check_max_gap_ms',
            'extension_hub_work.filter_max_gap_ms',
            'extension_hub_hold.build_p90_ms',
            'extension_hub_hold.raster_p90_ms',
            'extension_hub_hold.build_worst_ms',
            'extension_hub_hold.raster_worst_ms',
            'extension_hub_key_to_focus.max_ms',
            'idle_extension_hub.requests_5s',
            'player_idle.hidden_requests_30s',
            'player_idle.paused_requests_30s',
            'player_idle.bars_requests_30s',
            'sources_hold.build_p90_ms',
            'sources_hold.raster_p90_ms',
            'sources_hold.build_worst_ms',
            'sources_hold.raster_worst_ms',
            'sources_key_to_focus.max_ms',
            'sources_arriving.build_p90_ms',
            'sources_arriving.raster_p90_ms',
            'sources_arriving.build_worst_ms',
            'sources_arriving.raster_worst_ms',
            'idle_sources.requests_5s',
            'source_rows_hold.build_p90_ms',
            'source_rows_hold.raster_p90_ms',
            'source_rows_hold.build_worst_ms',
            'source_rows_hold.raster_worst_ms',
            'source_rows_checking.build_p90_ms',
            'source_rows_checking.raster_p90_ms',
            'source_rows_checking.build_worst_ms',
            'source_rows_checking.raster_worst_ms',
            'sources_landing.build_worst_ms',
            'source_rows_landing.build_worst_ms',
            'idle_source_rows.requests_5s',
            'title_page.open_max_gap_ms',
            'title_page.places_max_gap_ms',
            'title_page.details_max_gap_ms',
            'title_page.return_max_gap_ms',
            'title_hold.build_p90_ms',
            'title_hold.raster_p90_ms',
            'title_hold.build_worst_ms',
            'title_hold.raster_worst_ms',
            'title_key_to_focus.max_ms',
            'idle_title.requests_5s',
          ]),
        );
      },
    );

    // Search on the real app (plan 3T, Ruling 3T-17): its D-pad hold at
    // Home's hold's lines, and on a TV a single press on the letter grid to
    // visible focus and an OK to the field's change, each at Home's key to
    // focus. Their p90s and the recorder's cross-check are reported, never
    // judged, as Home's are.
    test('search_hold, search_key_to_focus and search_type are budgeted on '
        "tv_low at Home's lines", () {
      final b = committed();
      for (final (search, home) in const [
        ('search_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('search_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('search_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('search_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('search_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
        ('search_type.max_ms', 'home_key_to_focus.max_ms'),
      ]) {
        expect(b.max[search], isNotNull, reason: search);
        expect(b.max[search], b.max[home], reason: '$search at $home\'s line');
      }
      expect(b.max['search_hold.build_p90_ms'], {'tv_low': 8});
      expect(b.max['search_hold.raster_p90_ms'], {'tv_low': 12});
      expect(b.max['search_hold.build_worst_ms'], {'tv_low': 50});
      expect(b.max['search_hold.raster_worst_ms'], {'tv_low': 50});
      expect(b.max['search_key_to_focus.max_ms'], {'tv_low': 50});
      expect(b.max['search_type.max_ms'], {'tv_low': 50});
      expect(
        [
          for (final metric in b.max.keys)
            if (metric.startsWith('search_') &&
                (metric.endsWith('_p99_ms') ||
                    metric.endsWith('.p90_ms') ||
                    metric.startsWith('search_hold_frames.')))
              metric,
        ],
        isEmpty,
        reason:
            'the p99s, the p90s of the timed presses and the frames are '
            'reported, not judged',
      );
    });

    // Library on the real app (plan 5A, task 5A-11): a hold and a press at
    // Home's lines, rest at rest, and a big library's opening as any page's.
    test(
      "Library is budgeted at Home's lines, and its opening as a page's",
      () {
        final b = committed();
        for (final (library, other) in const [
          ('idle_library.requests_5s', 'idle_home.requests_5s'),
          ('library_hold.build_p90_ms', 'home_hold.build_p90_ms'),
          ('library_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
          ('library_hold.build_worst_ms', 'home_hold.build_worst_ms'),
          ('library_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
          ('library_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
          ('library_open.max_gap_ms', 'ui.tab_switch_max_gap_ms'),
          ('library_after_open.max_gap_ms', 'ui.after_start_max_gap_ms'),
          ('library_import.ui_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ]) {
          expect(b.max[library], isNotNull, reason: library);
          expect(b.max[library], b.max[other], reason: "$library at $other's");
        }
      },
    );

    // Explore on the real app (plan 3F, Rulings 3F-24 and 3F-25): its D-pad
    // hold and a single press to visible focus at Home's lines on TV-low, and
    // Explore at rest, its hero rotating and paused, at Home's lines for
    // every class. The p99s, the p90 of the timed presses and the recorder's
    // cross-check are reported, never judged, as Home's are.
    test('explore_hold and explore_key_to_focus are budgeted on tv_low at '
        "Home's lines, and Explore's idle at Home's for every class", () {
      final b = committed();
      for (final (explore, home) in const [
        ('explore_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('explore_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('explore_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('explore_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('explore_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
        ('idle_explore.requests_5s', 'idle_home.requests_5s'),
        ('idle_explore_paused.requests_5s', 'idle_home_paused.requests_5s'),
        ('explore_hero.transitions_per_5s', 'hero.transitions_per_5s'),
        ('explore_hero.transition_max_ms', 'hero.transition_max_ms'),
      ]) {
        expect(b.max[explore], isNotNull, reason: explore);
        expect(b.max[explore], b.max[home], reason: "$explore at $home's line");
      }
      expect(b.max['explore_hold.build_p90_ms'], {'tv_low': 8});
      expect(b.max['explore_hold.raster_p90_ms'], {'tv_low': 12});
      expect(b.max['explore_hold.build_worst_ms'], {'tv_low': 50});
      expect(b.max['explore_hold.raster_worst_ms'], {'tv_low': 50});
      expect(b.max['explore_key_to_focus.max_ms'], {'tv_low': 50});
      expect(b.max['idle_explore.requests_5s'], {'all': 0});
      expect(b.max['idle_explore_paused.requests_5s'], {'all': 0});
      expect(b.max['explore_hero.transitions_per_5s'], {'all': 1});
      expect(b.max['explore_hero.transition_max_ms'], {'all': 420});
      expect(
        [
          for (final metric in b.max.keys)
            if (metric.startsWith('explore_') &&
                (metric.endsWith('_p99_ms') ||
                    metric.endsWith('.p90_ms') ||
                    metric.startsWith('explore_hold_frames.')))
              metric,
        ],
        isEmpty,
        reason:
            'the p99s, the p90 of the timed presses and the frames are '
            'reported, not judged',
      );
    });

    // An extension hub with 1,200 extensions (plan 6C, §9), in the same way.
    test("an extension hub is budgeted on tv_low at Home's lines, and at rest "
        'for every class', () {
      final b = committed();
      for (final (hub, other) in const [
        ('extension_hub_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('extension_hub_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('extension_hub_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('extension_hub_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('extension_hub_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
        ('extension_hub_page.first_build_ms', 'ui.tab_switch_max_gap_ms'),
        ('extension_hub_work.fill_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ('extension_hub_work.check_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ('extension_hub_work.filter_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ('idle_extension_hub.requests_5s', 'idle_home.requests_5s'),
      ]) {
        expect(b.max[hub], isNotNull, reason: hub);
        expect(b.max[hub], b.max[other], reason: "$hub at $other's line");
      }
    });

    // Settings on the real app (plan 6A, §9): its hold and a press at Home's
    // lines, its first build at a page's, the page beside the list at the
    // isolate's, and Settings at rest for every class.
    test(
      "Settings is budgeted on tv_low at Home's lines, and at rest for every "
      'class',
      () {
        final b = committed();
        for (final (settings, other) in const [
          ('settings_hold.build_p90_ms', 'home_hold.build_p90_ms'),
          ('settings_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
          ('settings_hold.build_worst_ms', 'home_hold.build_worst_ms'),
          ('settings_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
          ('settings_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
          ('settings_page.first_build_ms', 'ui.tab_switch_max_gap_ms'),
          ('settings_preview.build_worst_ms', 'ui.after_start_max_gap_ms'),
          ('idle_settings.requests_5s', 'idle_home.requests_5s'),
        ]) {
          expect(b.max[settings], isNotNull, reason: settings);
          expect(
            b.max[settings],
            b.max[other],
            reason: "$settings at $other's line",
          );
        }
      },
    );
    // A title's page (plan 4B, §6) and its links (plan 4A), the list alone in
    // the panel's look and the player's: a film may play under both, so they
    // are held to Home's lines, also while links arrive and are checked. The
    // page's first build is a page's, and what lands on it later keeps to the
    // isolate's line.
    test("a title's page and its links are budgeted at Home's lines", () {
      final b = committed();
      for (final (sources, home) in const [
        ('sources_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('sources_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('sources_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('sources_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('sources_arriving.build_p90_ms', 'home_hold.build_p90_ms'),
        ('sources_arriving.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('sources_arriving.build_worst_ms', 'home_hold.build_worst_ms'),
        ('sources_arriving.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('sources_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
        ('idle_sources.requests_5s', 'idle_home.requests_5s'),
        ('source_rows_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('source_rows_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('source_rows_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('source_rows_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('source_rows_checking.build_p90_ms', 'home_hold.build_p90_ms'),
        ('source_rows_checking.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('source_rows_checking.build_worst_ms', 'home_hold.build_worst_ms'),
        ('source_rows_checking.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('idle_source_rows.requests_5s', 'idle_home.requests_5s'),
        ('title_page.open_max_gap_ms', 'ui.tab_switch_max_gap_ms'),
        ('title_page.places_max_gap_ms', 'ui.tab_switch_max_gap_ms'),
        ('title_page.details_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ('title_page.return_max_gap_ms', 'ui.after_start_max_gap_ms'),
        ('title_hold.build_p90_ms', 'home_hold.build_p90_ms'),
        ('title_hold.raster_p90_ms', 'home_hold.raster_p90_ms'),
        ('title_hold.build_worst_ms', 'home_hold.build_worst_ms'),
        ('title_hold.raster_worst_ms', 'home_hold.raster_worst_ms'),
        ('title_key_to_focus.max_ms', 'home_key_to_focus.max_ms'),
        ('idle_title.requests_5s', 'idle_home.requests_5s'),
      ]) {
        expect(b.max[sources], isNotNull, reason: sources);
        expect(b.max[sources], b.max[home], reason: "$sources at $home's line");
      }
    });

    test("the committed budgets hold plan 3E's lines", () {
      final b = committed();
      // Home on the real app (plan 3E, Ruling 3E-18): its D-pad hold, held to
      // the rail's lines, and key press to visible focus.
      expect(b.max['home_hold.build_p90_ms'], {'tv_low': 8});
      expect(b.max['home_hold.raster_p90_ms'], {'tv_low': 12});
      expect(b.max['home_hold.build_worst_ms'], {'tv_low': 50});
      expect(b.max['home_hold.raster_worst_ms'], {'tv_low': 50});
      expect(b.max['home_key_to_focus.max_ms'], {'tv_low': 50});
      // Home at rest, its hero rotating and paused: no frame outside the
      // hero's slide changes, and one change per 5 s at most.
      expect(b.max['idle_home.requests_5s'], {'all': 0});
      expect(b.max['idle_home_paused.requests_5s'], {'all': 0});
      expect(b.max['hero.transitions_per_5s'], {'all': 1});
      // A change from its start to its fade's end: the fade's 400 ms and one
      // frame at 50 Hz, since the end is heard in the frame the fade completes
      // in (Ruling 3E-21).
      expect(b.max['hero.transition_max_ms'], {'all': 420});
    });

    test('every committed limit names a device class, or all', () {
      for (final entry in committed().max.entries) {
        expect(
          entry.value.keys,
          everyElement(isIn(['all', ...kDeviceClasses])),
          reason: entry.key,
        );
      }
    });

    test('the committed tolerances are the QoE rule, a memory margin and a ratio margin', () {
      final b = committed();
      (double, num) of(String metric) =>
          (b.toleranceFor(metric).relative, b.toleranceFor(metric).absolute);
      expect(of('x_ms'), (0.10, 2));
      expect(of('x_mb'), (0.10, 5));
      expect(of('x_ratio'), (0, 0.02));
      expect(of('x_kills'), (0, 0));
    });

    test('a tolerance comes from the end of the metric name', () {
      final b = Budgets.parse('''
metrics: {a_ms: {max: {tv_low: 1}}}
tolerances:
  time_ms: {relative: 0.1, absolute: 2}
  memory_mb: {relative: 0.2, absolute: 5}
  ratio: {relative: 0.3, absolute: 0.02}
  count: {relative: 0.4, absolute: 1}
''');
      (double, num) of(String metric) =>
          (b.toleranceFor(metric).relative, b.toleranceFor(metric).absolute);
      expect(of('rail_hold.build_p90_ms'), (0.1, 2));
      expect(of('memory.tour_pss_peak_mb'), (0.2, 5));
      expect(of('decode.max_over_drawn_ratio'), (0.3, 0.02));
      expect(of('idle_kit.requests_5s'), (0.4, 1));
      expect(of('memory.lmk_kills'), (0.4, 1));
      // The end of the name decides, not a part of it.
      expect(of('rail_ms_total'), (0.4, 1));
      expect(of('peak_mb_count'), (0.4, 1));
      expect(of('over_ratio_count'), (0.4, 1));
    });

    test('a tolerance nobody defined allows no margin', () {
      final t = budgets.toleranceFor('decode.max_over_drawn_ratio');
      expect((t.relative, t.absolute), (0, 0));
      expect(const Tolerance().relative, 0);
      expect(const Tolerance().absolute, 0);
    });

    test('a class limit beats all, which is the fallback', () {
      final b = Budgets.parse('metrics: {m_ms: {max: {all: 0, desktop: 2}}}');
      expect(b.limitFor('m_ms', 'desktop'), 2);
      expect(b.limitFor('m_ms', 'tv_low'), 0);
      expect(b.limitFor('other_ms', 'tv_low'), isNull);
      expect(checkBudgets({'m_ms': 1}, b, deviceClass: 'desktop'), isEmpty);
      expect(checkBudgets({'m_ms': 1}, b, deviceClass: 'tv_low'), hasLength(1));
    });

    test('a malformed file is rejected, never half-read', () {
      const ok = 'metrics: {a_ms: {max: {tv_low: 8}}}';
      for (final bad in [
        '',
        '- a_ms',
        'tolerances: {time_ms: {relative: 0.1}}',
        '$ok\nmetrix: {}',
        'metrics: {a_ms: {tv_low: 8}}',
        'metrics: {a_ms: {max: [8]}}',
        'metrics: {a_ms: {max: {tv_low: fast}}}',
        'metrics: {a_ms: {max: {}}}',
        'metrics: {a_ms: {max: {tv_low: 8}, note: x}}',
        'metrics: {a_ms: {max: {tv_low: 8}}, a_ms: {max: {tv_low: 9}}}',
        // A class that is not one would never match, and drop the budget.
        'metrics: {a_ms: {max: {tv_lo: 8}}}',
        'metrics: {a_ms: {max: {TV_LOW: 8}}}',
        'metrics: {a_ms: {max: {emulator: 8}}}',
        'metrics: {a_ms: {max: {tv_low: 8, tv_lo: 9}}}',
        // A limit nothing exceeds is no budget.
        'metrics: {a_ms: {max: {tv_low: .nan}}}',
        'metrics: {a_ms: {max: {tv_low: .inf}}}',
        'metrics: {a_ms: {max: {tv_low: -.inf}}}',
        '$ok\ntolerances: [time_ms]',
        '$ok\ntolerances: {time_ms: [0.1]}',
        '$ok\ntolerances: {time_ms: {rel: 0.1}}',
        '$ok\ntolerances: {time_ms: {relative: ten}}',
        '$ok\ntolerances: {time_ms: {absolute: -1}}',
        '$ok\ntolerances: {time_ms: {relative: -0.1}}',
      ]) {
        expect(() => Budgets.parse(bad), throwsFormatException, reason: bad);
      }
      expect(() => Budgets.parse(ok), returnsNormally);
      expect(
        Budgets.parse('$ok\ntolerances: {time_ms: {}}')
            .toleranceFor('x_ms')
            .absolute,
        0,
      );
    });

    test('a class that is not a device class is named with its metric', () {
      for (final bad in ['tv_lo', 'TV_LOW', 'emulator']) {
        expect(
          () => Budgets.parse('metrics: {a_ms: {max: {$bad: 8}}}'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(contains('a_ms'), contains(bad)),
            ),
          ),
          reason: bad,
        );
      }
    });

    test('a limit that is not finite names its metric and class', () {
      for (final bad in ['.nan', '.inf', '-.inf']) {
        expect(
          () => Budgets.parse('metrics: {a_ms: {max: {desktop: $bad}}}'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(contains('a_ms'), contains('desktop')),
            ),
          ),
          reason: bad,
        );
      }
    });

    test('all and every device class are accepted', () {
      for (final deviceClass in ['all', ...kDeviceClasses]) {
        expect(Budgets.parse('metrics: {a_ms: {max: {$deviceClass: 8}}}').max, {
          'a_ms': {deviceClass: 8},
        }, reason: deviceClass);
      }
    });

    test('a YAML syntax error says where', () {
      expect(
        () => Budgets.parse('metrics: ['),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('line 1'),
          ),
        ),
      );
    });
  });

  group('checking budgets', () {
    test('a budget that names other classes does not judge this one', () {
      expect(
        checkBudgets(
          {'rail_hold.build_p90_ms': 500},
          budgets,
          deviceClass: 'phone_low',
        ),
        isEmpty,
      );
    });

    test('a finding carries the value and the limit', () {
      final over = checkBudgets(
        {'rail_hold.build_p90_ms': 8.1},
        budgets,
        deviceClass: 'tv_low',
      ).single;
      expect(
        (over.metric, over.kind, over.value, over.limit),
        ('rail_hold.build_p90_ms', FindingKind.overBudget, 8.1, 8),
      );
      final missing = checkBudgets(
        {},
        budgets,
        deviceClass: 'tv_low',
        required: {'rail_hold.build_p90_ms'},
      ).single;
      expect(
        (missing.metric, missing.kind, missing.value, missing.limit),
        ('rail_hold.build_p90_ms', FindingKind.missing, null, 8),
      );
    });

    test('a required metric needs no budget, and a measured one passes', () {
      final missing = checkBudgets(
        {},
        budgets,
        deviceClass: 'tv_low',
        required: {'startup.engine_first_frame_ms'},
      ).single;
      expect(
        (missing.metric, missing.kind, missing.limit),
        ('startup.engine_first_frame_ms', FindingKind.missing, null),
      );
      expect(
        checkBudgets(
          {'startup.engine_first_frame_ms': 1},
          budgets,
          deviceClass: 'tv_low',
          required: {'startup.engine_first_frame_ms'},
        ),
        isEmpty,
      );
    });

    test('every breach is reported, in metric order', () {
      final found = checkBudgets(
        {
          'rail_hold.build_p90_ms': 9,
          'memory.tour_pss_peak_mb': 230,
          'idle_kit.requests_5s': 3,
        },
        budgets,
        deviceClass: 'tv_low',
      );
      expect(found.map((f) => f.metric), [
        'idle_kit.requests_5s',
        'memory.tour_pss_peak_mb',
        'rail_hold.build_p90_ms',
      ]);
    });
  });

  group('checking regressions', () {
    const metric = 'rail_hold.build_p90_ms';

    test(
      'better, equal and exactly at the margin all pass; a hair over fails',
      () {
        expect(checkRegressions({metric: 3}, {metric: 5}, budgets), isEmpty);
        expect(checkRegressions({metric: 5}, {metric: 5}, budgets), isEmpty);
        expect(checkRegressions({metric: 7}, {metric: 5}, budgets), isEmpty);
        expect(
          checkRegressions({metric: 7.01}, {metric: 5}, budgets),
          hasLength(1),
        );
      },
    );

    test('a large base is held to the relative margin', () {
      expect(checkRegressions({metric: 109}, {metric: 100}, budgets), isEmpty);
      expect(
        checkRegressions({metric: 111}, {metric: 100}, budgets),
        hasLength(1),
      );
    });

    test('a finding carries the value and the margin it passed', () {
      final f = checkRegressions({metric: 7.5}, {metric: 5}, budgets).single;
      expect(
        (f.metric, f.kind, f.value, f.limit),
        (metric, FindingKind.regression, 7.5, 7),
      );
    });

    test('memory is judged in MB, a ratio by its absolute margin, a count by any rise', () {
      final b = Budgets.parse(
        File('tool/perf/budgets.yaml').readAsStringSync(),
      );
      const pss = 'memory.tour_pss_peak_mb';
      // 20 MB: 10 % is 2 MB, so the 5 MB margin governs, up to 25.
      expect(checkRegressions({pss: 24}, {pss: 20}, b), isEmpty);
      expect(checkRegressions({pss: 26}, {pss: 20}, b), hasLength(1));
      // 200 MB: 10 % is 20 MB, up to 220.
      expect(checkRegressions({pss: 219}, {pss: 200}, b), isEmpty);
      expect(checkRegressions({pss: 221}, {pss: 200}, b), hasLength(1));
      const ratio = 'decode.max_over_drawn_ratio';
      expect(checkRegressions({ratio: 1.019}, {ratio: 1.0}, b), isEmpty);
      expect(checkRegressions({ratio: 1.021}, {ratio: 1.0}, b), hasLength(1));
      expect(
        checkRegressions({'memory.lmk_kills': 0}, {'memory.lmk_kills': 0}, b),
        isEmpty,
      );
      expect(
        checkRegressions({'memory.lmk_kills': 1}, {'memory.lmk_kills': 0}, b),
        hasLength(1),
      );
    });

    test('a metric no budget names is reported, not judged', () {
      expect(
        checkRegressions(
          {'rail_hold_frames.count': 900},
          {'rail_hold_frames.count': 10},
          budgets,
        ),
        isEmpty,
      );
    });

    test(
      'a baseline metric that was not measured is missing, budgeted or not',
      () {
        // Given out of order, reported in metric order.
        final found = checkRegressions({}, {
          'rail_hold_frames.count': 10,
          metric: 5,
        }, budgets);
        expect(found.map((f) => (f.metric, f.kind)), [
          (metric, FindingKind.missing),
          ('rail_hold_frames.count', FindingKind.missing),
        ]);
      },
    );

    test('a metric the baseline lacks is not compared', () {
      expect(checkRegressions({metric: 500}, {}, budgets), isEmpty);
    });
  });

  group('collecting results', () {
    void write(Directory dir, String name, String text) =>
        File('${dir.path}/$name').writeAsStringSync(text);

    test(
      'a perf file contributes its metrics under its name, numbers only',
      () {
        final dir = _run();
        write(
          dir,
          'key_to_focus.perf.json',
          '{"name": "key_to_focus", "metrics": {"p90_ms": 31.5, "max_ms": 44, "note": "x", "gone": null}}',
        );
        write(
          dir,
          'idle_kit.perf.json',
          '{"name": "idle_kit", "metrics": {"requests_5s": 0}}',
        );
        expect(collectResults(dir), {
          'key_to_focus.p90_ms': 31.5,
          'key_to_focus.max_ms': 44,
          'idle_kit.requests_5s': 0,
        });
      },
    );

    test('a perf file takes its name from the file when it does not say', () {
      final dir = _run();
      write(dir, 'decode.perf.json', '{"metrics": {"urls": 12}}');
      expect(collectResults(dir), {'decode.urls': 12});
    });

    test('a perf file says its own name, whatever the file is called', () {
      final dir = _run();
      write(
        dir,
        'other.perf.json',
        '{"name": "idle_kit", "metrics": {"requests_5s": 0}}',
      );
      expect(collectResults(dir), {'idle_kit.requests_5s': 0});
    });

    test('the rail metrics come from the right timeline keys', () {
      final dir = _run();
      write(dir, 'rail_hold_timeline.timeline_summary.json', '''
{"frame_count": 10,
 "90th_percentile_frame_build_time_millis": 1.5,
 "99th_percentile_frame_build_time_millis": 2.5,
 "worst_frame_build_time_millis": 3.5,
 "90th_percentile_frame_rasterizer_time_millis": 4.5,
 "99th_percentile_frame_rasterizer_time_millis": 5.5,
 "worst_frame_rasterizer_time_millis": 6.5,
 "average_frame_build_time_millis": 9.5}''');
      expect(collectResults(dir), {
        'rail_hold.build_p90_ms': 1.5,
        'rail_hold.build_p99_ms': 2.5,
        'rail_hold.build_worst_ms': 3.5,
        'rail_hold.raster_p90_ms': 4.5,
        'rail_hold.raster_p99_ms': 5.5,
        'rail_hold.raster_worst_ms': 6.5,
      });
    });

    test('a summary without a frame count is missing too', () {
      final dir = _run();
      write(
        dir,
        'rail_hold_timeline.timeline_summary.json',
        '{"90th_percentile_frame_build_time_millis": 4}',
      );
      expect(collectResults(dir), isEmpty);
    });

    // Home's D-pad hold (plan 3E, Ruling 3E-18) reads as the rail's: the same
    // six keys, and nothing at all from a hold that drew no frames.
    test("home_hold_timeline's summary reads into home_hold.*, and a hold of "
        'no frames into nothing', () {
      const home = '''
{"frame_count": 10,
 "90th_percentile_frame_build_time_millis": 1.5,
 "99th_percentile_frame_build_time_millis": 2.5,
 "worst_frame_build_time_millis": 3.5,
 "90th_percentile_frame_rasterizer_time_millis": 4.5,
 "99th_percentile_frame_rasterizer_time_millis": 5.5,
 "worst_frame_rasterizer_time_millis": 6.5,
 "average_frame_build_time_millis": 9.5}''';
      final dir = _run();
      write(dir, 'home_hold_timeline.timeline_summary.json', home);
      expect(collectResults(dir), {
        'home_hold.build_p90_ms': 1.5,
        'home_hold.build_p99_ms': 2.5,
        'home_hold.build_worst_ms': 3.5,
        'home_hold.raster_p90_ms': 4.5,
        'home_hold.raster_p99_ms': 5.5,
        'home_hold.raster_worst_ms': 6.5,
      });
      // A frame count of 0, or none: Home's hold reads nothing, and the
      // rail's beside it still reads.
      for (final text in [
        home.replaceFirst('"frame_count": 10', '"frame_count": 0'),
        home.replaceFirst('"frame_count": 10,', ''),
      ]) {
        final both = _run();
        write(both, 'home_hold_timeline.timeline_summary.json', text);
        write(
          both,
          'rail_hold_timeline.timeline_summary.json',
          '{"frame_count": 20, "90th_percentile_frame_build_time_millis": 7}',
        );
        expect(collectResults(both), {
          'rail_hold.build_p90_ms': 7,
        }, reason: text);
      }
    });

    // Search's D-pad hold (plan 3T, Ruling 3T-17) reads as Home's: the same
    // six keys, each into its own hold beside Home's, and nothing at all from
    // a hold that drew no frames.
    test("search_hold_timeline's summary is read into search_hold.*, as "
        "home_hold's", () {
      const search = '''
{"frame_count": 10,
 "90th_percentile_frame_build_time_millis": 1.5,
 "99th_percentile_frame_build_time_millis": 2.5,
 "worst_frame_build_time_millis": 3.5,
 "90th_percentile_frame_rasterizer_time_millis": 4.5,
 "99th_percentile_frame_rasterizer_time_millis": 5.5,
 "worst_frame_rasterizer_time_millis": 6.5,
 "average_frame_build_time_millis": 9.5}''';
      final dir = _run();
      write(dir, 'search_hold_timeline.timeline_summary.json', search);
      expect(collectResults(dir), {
        'search_hold.build_p90_ms': 1.5,
        'search_hold.build_p99_ms': 2.5,
        'search_hold.build_worst_ms': 3.5,
        'search_hold.raster_p90_ms': 4.5,
        'search_hold.raster_p99_ms': 5.5,
        'search_hold.raster_worst_ms': 6.5,
      });
      // Beside Home's, each reads into its own.
      final beside = _run();
      write(beside, 'search_hold_timeline.timeline_summary.json', search);
      write(
        beside,
        'home_hold_timeline.timeline_summary.json',
        '{"frame_count": 20, "90th_percentile_frame_build_time_millis": 7}',
      );
      expect(collectResults(beside), {
        'search_hold.build_p90_ms': 1.5,
        'search_hold.build_p99_ms': 2.5,
        'search_hold.build_worst_ms': 3.5,
        'search_hold.raster_p90_ms': 4.5,
        'search_hold.raster_p99_ms': 5.5,
        'search_hold.raster_worst_ms': 6.5,
        'home_hold.build_p90_ms': 7,
      });
      // A frame count of 0, or none: Search's hold reads nothing, as Home's.
      for (final text in [
        search.replaceFirst('"frame_count": 10', '"frame_count": 0'),
        search.replaceFirst('"frame_count": 10,', ''),
      ]) {
        final none = _run();
        write(none, 'search_hold_timeline.timeline_summary.json', text);
        expect(collectResults(none), isEmpty, reason: text);
      }
    });

    // The hold of any suite reads as Home's, each into its own: a hold that a
    // list here left out would read missing in every run.
    test("the timeline summary of every suite's hold is read into its own "
        'metrics', () {
      final holds = {
        for (final file in Directory('integration_test/perf').listSync())
          if (file is File)
            for (final key in RegExp(
              r"'(\w+_hold)(?:_timeline)?'",
            ).allMatches(file.readAsStringSync()))
              key[1]!,
      };
      expect(
        holds,
        containsAll([
          'home_hold',
          'settings_hold',
          'sources_hold',
          'source_rows_hold',
          'title_hold',
        ]),
      );
      final dir = _run();
      for (final (index, hold) in holds.indexed) {
        write(
          dir,
          '${hold}_timeline.timeline_summary.json',
          '{"frame_count": 20, '
              '"90th_percentile_frame_build_time_millis": $index}',
        );
      }
      expect(collectResults(dir), {
        for (final (index, hold) in holds.indexed) '$hold.build_p90_ms': index,
      });
    });

    // Explore's D-pad hold (plan 3F, Ruling 3F-24) reads as Home's and
    // Search's: the same six names, each into its own hold beside theirs,
    // and nothing at all from a hold that drew no frames.
    test("explore_hold_timeline's summary is read into explore_hold.*, as "
        "home_hold's", () {
      const explore = '''
{"frame_count": 10,
 "90th_percentile_frame_build_time_millis": 1.5,
 "99th_percentile_frame_build_time_millis": 2.5,
 "worst_frame_build_time_millis": 3.5,
 "90th_percentile_frame_rasterizer_time_millis": 4.5,
 "99th_percentile_frame_rasterizer_time_millis": 5.5,
 "worst_frame_rasterizer_time_millis": 6.5,
 "average_frame_build_time_millis": 9.5}''';
      final dir = _run();
      write(dir, 'explore_hold_timeline.timeline_summary.json', explore);
      expect(collectResults(dir), {
        'explore_hold.build_p90_ms': 1.5,
        'explore_hold.build_p99_ms': 2.5,
        'explore_hold.build_worst_ms': 3.5,
        'explore_hold.raster_p90_ms': 4.5,
        'explore_hold.raster_p99_ms': 5.5,
        'explore_hold.raster_worst_ms': 6.5,
      });
      // Beside Home's and Search's, each reads into its own.
      final beside = _run();
      write(beside, 'explore_hold_timeline.timeline_summary.json', explore);
      write(
        beside,
        'home_hold_timeline.timeline_summary.json',
        '{"frame_count": 20, "90th_percentile_frame_build_time_millis": 7}',
      );
      write(
        beside,
        'search_hold_timeline.timeline_summary.json',
        '{"frame_count": 20, "90th_percentile_frame_build_time_millis": 8}',
      );
      expect(collectResults(beside), {
        'explore_hold.build_p90_ms': 1.5,
        'explore_hold.build_p99_ms': 2.5,
        'explore_hold.build_worst_ms': 3.5,
        'explore_hold.raster_p90_ms': 4.5,
        'explore_hold.raster_p99_ms': 5.5,
        'explore_hold.raster_worst_ms': 6.5,
        'home_hold.build_p90_ms': 7,
        'search_hold.build_p90_ms': 8,
      });
      // A frame count of 0, or none: Explore's hold reads nothing, as Home's.
      for (final text in [
        explore.replaceFirst('"frame_count": 10', '"frame_count": 0'),
        explore.replaceFirst('"frame_count": 10,', ''),
      ]) {
        final none = _run();
        write(none, 'explore_hold_timeline.timeline_summary.json', text);
        expect(collectResults(none), isEmpty, reason: text);
      }
    });

    test('each start-up trace has its own metric', () {
      final dir = _run();
      write(
        dir,
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2000000}',
      );
      write(
        dir,
        'start_up_info_first_install.json',
        '{"timeToFirstFrameRasterizedMicros": 3000000}',
      );
      write(
        dir,
        'start_up_info_after_update.json',
        '{"timeToFirstFrameRasterizedMicros": 2500000}',
      );
      expect(collectResults(dir), {
        'startup.engine_first_frame_ms': 2000,
        'startup.first_install_engine_first_frame_ms': 3000,
        'startup.after_update_engine_first_frame_ms': 2500,
      });
    });

    test(
      'a start-up trace with no rasterized frame time is not a measurement',
      () {
        final dir = _run();
        write(dir, 'start_up_info.json', '{"timeToFirstFrameMicros": 2000000}');
        expect(collectResults(dir), isEmpty);
      },
    );

    test('kills are counted and a lost process reads 1', () {
      final dir = _run();
      write(
        dir,
        'memory_tour.json',
        '{"peakPssKb": 1536, "killLines": ["am_kill a", "lmkd b"], "processLost": true}',
      );
      expect(collectResults(dir), {
        'memory.tour_pss_peak_mb': 1.5,
        'memory.lmk_kills': 2,
        'memory.process_lost': 1,
      });
    });

    test("each of the tour's unbudgeted samples is a metric of its own, in MB: "
        'the largest when a name comes twice, and none for a budgeted '
        'step', () {
      final dir = _run();
      write(dir, 'memory_tour.json', '''
{"peakPssKb": 2048, "killLines": [], "processLost": false, "steps": [
  {"name": "home", "budgeted": true, "totalPssKb": 2048},
  {"name": "devpage", "budgeted": false, "totalPssKb": 3072},
  {"name": "player", "budgeted": false, "totalPssKb": 4096},
  {"name": "player", "budgeted": false, "totalPssKb": 5120},
  {"name": "background", "budgeted": false, "totalPssKb": 1024},
  {"name": "trimmed", "budgeted": false, "totalPssKb": 512},
  {"name": "title-1", "budgeted": true, "totalPssKb": 1024}
]}
''');
      expect(collectResults(dir), {
        'memory.tour_pss_peak_mb': 2,
        'memory.tour_devpage_pss_mb': 3,
        'memory.tour_player_pss_mb': 5,
        'memory.tour_background_pss_mb': 1,
        'memory.tour_trimmed_pss_mb': 0.5,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
      });
    });

    test('the swap peaks and the pressure kills are read, and no budget '
        'judges them', () {
      final dir = _run();
      write(
        dir,
        'memory_tour.json',
        '{"peakPssKb": 1024, "swapPssPeakKb": 2048, "pssSwapPeakKb": 3072, '
            '"pressureKills": 18, "killLines": [], "processLost": false}',
      );
      final metrics = collectResults(dir);
      expect(metrics, {
        'memory.tour_pss_peak_mb': 1,
        'memory.tour_swap_pss_peak_mb': 2,
        'memory.tour_pss_swap_peak_mb': 3,
        'memory.pressure_kills': 18,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
      });
      final committed = Budgets.parse(
        File('tool/perf/budgets.yaml').readAsStringSync(),
      );
      for (final metric in [
        'memory.tour_swap_pss_peak_mb',
        'memory.tour_pss_swap_peak_mb',
        'memory.pressure_kills',
        'memory.tour_devpage_pss_mb',
        'memory.tour_player_pss_mb',
        'memory.tour_background_pss_mb',
        'memory.tour_trimmed_pss_mb',
      ]) {
        expect(committed.max.containsKey(metric), isFalse, reason: metric);
      }
    });

    test(
      'a tour file missing a field leaves that metric out, never as zero',
      () {
        final dir = _run();
        write(
          dir,
          'memory_tour.json',
          '{"peakPssKb": null, "killLines": null}',
        );
        expect(collectResults(dir), isEmpty);
      },
    );

    test('search60.json gives the first peak, the growth to the second net of '
        'the Java heap, and the Java heap at the first and its growth, in '
        'MB', () {
      final dir = _run();
      write(dir, 'search60.json', '''
{"mix": "offline", "processLost": false, "killLines": [], "searches": [
  {"search": 1, "samples": [], "peakPssKb": 102400, "peakJavaHeapKb": 20480},
  {"search": 2, "samples": [], "peakPssKb": 107520, "peakJavaHeapKb": 30720}
]}
''');
      // Both searches give their heap: (105 - 30) - (100 - 20) = -5 MB, where
      // the whole PSS grew by 5 MB and the heap by 10 (Ruling 2K-64).
      expect(collectResults(dir), {
        'memory.search60_pss_peak_mb': 100,
        'memory.search60_repeat_growth_mb': -5,
        'memory.search60_java_heap_mb': 20,
        'memory.search60_java_heap_growth_mb': 10,
      });
    });

    // Ruling 2K-64: spec §7 reports the CloudStream Java heap apart, since
    // Android returns it lazily, so the growth a second search adds is judged
    // net of it, and the heap's own growth is reported beside it, unjudged.
    test("search60's growth is read net of the Java heap when both searches "
        "give theirs, as before when one doesn't, and the heap's growth "
        'apart', () {
      for (final (text, metrics) in [
        // (110 - 23) - (100 - 20) = 7 MB: the whole PSS grew by 10 MB, and the
        // heap by 3.
        (
          '{"searches": [{"peakPssKb": 102400, "peakJavaHeapKb": 20480}, '
              '{"peakPssKb": 112640, "peakJavaHeapKb": 23552}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 7,
            'memory.search60_java_heap_mb': 20,
            'memory.search60_java_heap_growth_mb': 3,
          },
        ),
        // A heap that shrank: its growth reads below zero, as it is, and the
        // growth net of it is (110 - 15) - (100 - 20) = 15 MB.
        (
          '{"searches": [{"peakPssKb": 102400, "peakJavaHeapKb": 20480}, '
              '{"peakPssKb": 112640, "peakJavaHeapKb": 15360}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 15,
            'memory.search60_java_heap_mb': 20,
            'memory.search60_java_heap_growth_mb': -5,
          },
        ),
        // Only the first gives its heap: the whole PSS's growth, as before,
        // and no heap growth.
        (
          '{"searches": [{"peakPssKb": 102400, "peakJavaHeapKb": 20480}, '
              '{"peakPssKb": 112640}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 10,
            'memory.search60_java_heap_mb': 20,
          },
        ),
        // Only the second gives it.
        (
          '{"searches": [{"peakPssKb": 102400}, '
              '{"peakPssKb": 112640, "peakJavaHeapKb": 23552}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 10,
          },
        ),
        // A null heap is none.
        (
          '{"searches": [{"peakPssKb": 102400, "peakJavaHeapKb": 20480}, '
              '{"peakPssKb": 112640, "peakJavaHeapKb": null}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 10,
            'memory.search60_java_heap_mb': 20,
          },
        ),
        // Neither gives it.
        (
          '{"searches": [{"peakPssKb": 102400}, {"peakPssKb": 112640}]}',
          {
            'memory.search60_pss_peak_mb': 100,
            'memory.search60_repeat_growth_mb': 10,
          },
        ),
        // Both heaps and no peak PSS: the heaps alone feed the heap's growth.
        (
          '{"searches": [{"peakJavaHeapKb": 20480}, '
              '{"peakJavaHeapKb": 23552}]}',
          {
            'memory.search60_java_heap_mb': 20,
            'memory.search60_java_heap_growth_mb': 3,
          },
        ),
      ]) {
        final dir = _run();
        write(dir, 'search60.json', text);
        expect(collectResults(dir), metrics, reason: text);
      }
    });

    test('without both peaks no search60 metric is read, so --require reads '
        'them missing', () {
      // As search60.sh writes a run that did not finish: samples, no peaks.
      final dir = _run();
      write(dir, 'search60.json', '''
{"processLost": false, "searches": [
  {"search": 1, "samples": [{"atMs": 0, "file": "meminfo-search60-1-1.txt",
    "totalPssKb": 102400, "javaHeapKb": 20480}]},
  {"search": 2, "samples": []}
]}
''');
      final metrics = collectResults(dir);
      expect(metrics, isEmpty);
      final required = File('tool/perf/require/search60.txt')
          .readAsLinesSync()
          .toSet();
      final findings = checkBudgets(
        metrics,
        Budgets.parse(File('tool/perf/budgets.yaml').readAsStringSync()),
        deviceClass: 'tv_low',
        required: required,
      );
      expect(
        [for (final f in findings) (f.metric, f.kind, f.limit)],
        [
          ('memory.search60_pss_peak_mb', FindingKind.missing, 280),
          ('memory.search60_repeat_growth_mb', FindingKind.missing, 10),
        ],
      );
    });

    test('a growth below zero reads as it is', () {
      final dir = _run();
      write(
        dir,
        'search60.json',
        '{"searches": [{"peakPssKb": 102400}, {"peakPssKb": 97280}]}',
      );
      expect(collectResults(dir), {
        'memory.search60_pss_peak_mb': 100,
        'memory.search60_repeat_growth_mb': -5,
      });
    });

    test('each search60 metric is left out alone when what feeds it is '
        'missing', () {
      for (final (text, metrics) in [
        // The first search's peak with no Java heap row, and no second search.
        (
          '{"searches": [{"peakPssKb": 102400}]}',
          {'memory.search60_pss_peak_mb': 100},
        ),
        // No first peak: no growth either, whatever the second says.
        (
          '{"searches": [{"samples": []}, {"peakPssKb": 107520}]}',
          <String, num>{},
        ),
        ('{"searches": null}', <String, num>{}),
        ('{"processLost": true}', <String, num>{}),
      ]) {
        final dir = _run();
        write(dir, 'search60.json', text);
        expect(collectResults(dir), metrics, reason: text);
      }
    });

    test('files that are not results are ignored', () {
      final dir = _run();
      write(dir, 'rail_hold_timeline.timeline.json', 'not json, and large');
      write(dir, 'notes.txt', 'hello');
      Directory('${dir.path}/sub').createSync();
      File('${dir.path}/sub/memory_tour.json').writeAsStringSync(
        '{"peakPssKb": 1024, "killLines": [], "processLost": false}',
      );
      // Only an exact name, or the exact .perf.json suffix, is a result: a
      // backup or a longer name is not.
      write(dir, 'x.perf.json.bak', '{"name": "x", "metrics": {"a": 1}}');
      write(dir, 'x.perf.jsonl', '{"name": "x", "metrics": {"a": 1}}');
      write(
        dir,
        'memory_tour.json.bak',
        '{"peakPssKb": 1024, "killLines": [], "processLost": false}',
      );
      final scan = scanResults(dir);
      expect(scan.metrics, isEmpty);
      expect(scan.stale, isEmpty);
    });

    test('every file is stale without run.json, and the scan says so', () {
      final dir = Directory.systemTemp.createTempSync('perf');
      addTearDown(() => dir.deleteSync(recursive: true));
      write(
        dir,
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2345678}',
      );
      write(
        dir,
        'memory_tour.json',
        '{"peakPssKb": 1024, "killLines": [], "processLost": false}',
      );
      final scan = scanResults(dir);
      expect(scan.metrics, isEmpty);
      expect(scan.startedAtMs, isNull);
      // In name order, whatever order the file system lists them in.
      expect(scan.stale, ['memory_tour.json', 'start_up_info.json']);
      expect(collectResults(dir), isEmpty);
    });

    test('an unusable run.json is the same as none', () {
      for (final text in [
        '',
        'not json',
        '[]',
        '{}',
        '{"startedAtMs": "now"}',
        // Seconds, not milliseconds, would make every file look fresh: below
        // 1e11, and not 0, it is taken to be seconds.
        '{"startedAtMs": 1700000000}',
        '{"startedAtMs": 99999999999}',
        '{"startedAtMs": 1}',
        '{"startedAtMs": -1}',
        // A float is not whole milliseconds.
        '{"startedAtMs": 1700000000000.0}',
        '{"startedAtMs": 1.7e12}',
      ]) {
        final dir = Directory.systemTemp.createTempSync('perf');
        addTearDown(() => dir.deleteSync(recursive: true));
        write(dir, 'run.json', text);
        write(
          dir,
          'start_up_info.json',
          '{"timeToFirstFrameRasterizedMicros": 2345678}',
        );
        final scan = scanResults(dir);
        expect(scan.startedAtMs, isNull, reason: text);
        expect(scan.stale, ['start_up_info.json'], reason: text);
        expect(scan.metrics, isEmpty, reason: text);
      }
    });

    test('run.json is usable at 0 and from 1e11 milliseconds on', () {
      for (final start in [
        0,
        100000000000,
        DateTime(2021).millisecondsSinceEpoch,
      ]) {
        final dir = _run(startedAtMs: start);
        write(
          dir,
          'start_up_info.json',
          '{"timeToFirstFrameRasterizedMicros": 2000000}',
        );
        final scan = scanResults(dir);
        expect(scan.startedAtMs, start, reason: '$start');
        expect(scan.stale, isEmpty, reason: '$start');
        expect(scan.metrics, {
          'startup.engine_first_frame_ms': 2000,
        }, reason: '$start');
      }
    });

    test('only the file from before the run is left out, and it is named', () {
      final dir = _run(startedAtMs: DateTime(2021).millisecondsSinceEpoch);
      write(
        dir,
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2000000}',
      );
      // Stale, and not even valid JSON: it is never read.
      File('${dir.path}/memory_tour.json')
        ..writeAsStringSync('{"peakPssKb": ')
        ..setLastModifiedSync(DateTime(2020));
      final scan = scanResults(dir);
      expect(scan.stale, ['memory_tour.json']);
      expect(scan.startedAtMs, DateTime(2021).millisecondsSinceEpoch);
      expect(scan.metrics, {'startup.engine_first_frame_ms': 2000});
    });

    test('a file modified at the very start of the run is fresh, a millisecond earlier is stale', () {
      // A whole second, so a coarse file system keeps it exact.
      const start = 1700000000000;
      final dir = _run(startedAtMs: start);
      File('${dir.path}/start_up_info.json')
        ..writeAsStringSync('{"timeToFirstFrameRasterizedMicros": 2000000}')
        ..setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(start));
      expect(collectResults(dir), {'startup.engine_first_frame_ms': 2000});
      File('${dir.path}/run.json')
          .writeAsStringSync('{"startedAtMs": ${start + 1}}');
      expect(collectResults(dir), isEmpty);
    });

    test('a results file that is not valid JSON is an error that names it', () {
      final dir = _run();
      write(dir, 'memory_tour.json', '{"peakPssKb": 22');
      expect(
        () => collectResults(dir),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('memory_tour.json'),
          ),
        ),
      );
    });

    test('a results file that is not an object is an error that names it', () {
      for (final name in [
        'start_up_info.json',
        'idle_kit.perf.json',
        'rail_hold_timeline.timeline_summary.json',
      ]) {
        final dir = _run();
        write(dir, name, '[1, 2]');
        expect(
          () => collectResults(dir),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(name),
            ),
          ),
          reason: name,
        );
      }
    });

    test(
      'a perf file whose metrics are not an object is an error that names it',
      () {
        final dir = _run();
        write(dir, 'idle_kit.perf.json', '{"name": "idle_kit", "metrics": 3}');
        expect(
          () => collectResults(dir),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('idle_kit.perf.json'),
            ),
          ),
        );
      },
    );
  });

  group('compare.dart', () {
    late Directory results;
    late Directory work;
    late String budgetsFile;

    setUp(() {
      results = _run();
      work = Directory.systemTemp.createTempSync('perf');
      addTearDown(() => work.deleteSync(recursive: true));
      budgetsFile = '${work.path}/budgets.yaml';
      File(budgetsFile).writeAsStringSync(_yaml);
    });

    void write(String name, String text) =>
        File('${results.path}/$name').writeAsStringSync(text);

    void measure({num buildP90 = 7.5, num? pss, num idle = 0}) {
      write(
        'idle_kit.perf.json',
        '{"name": "idle_kit", "metrics": {"requests_5s": $idle}}',
      );
      write(
        'rail_hold_timeline.timeline_summary.json',
        '{"frame_count": 150, "90th_percentile_frame_build_time_millis": $buildP90, "99th_percentile_frame_build_time_millis": 12}',
      );
      if (pss != null) {
        write(
          'memory_tour.json',
          '{"peakPssKb": ${pss * 1024}, "killLines": [], "processLost": false}',
        );
      }
    }

    ({int code, String out, String err}) compare(List<String> args) {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = runCompare(args, out: out, err: err);
      return (code: code, out: out.toString(), err: err.toString());
    }

    List<String> judge(String deviceClass, [List<String> more = const []]) => [
      '--results',
      results.path,
      '--budgets',
      budgetsFile,
      '--class',
      deviceClass,
      ...more,
    ];

    /// Makes the run start at [startedAtMs], so older files are stale.
    void startedAt(int startedAtMs) =>
        File('${results.path}/run.json')
            .writeAsStringSync('{"startedAtMs": $startedAtMs}');

    /// Writes a results file from before the run: last modified in 2020.
    void writeStale(String name, String text) => File('${results.path}/$name')
      ..writeAsStringSync(text)
      ..setLastModifiedSync(DateTime(2020));

    /// The call that needs only --results: record the run's metrics in [path].
    ({int code, String out, String err}) writeBaseline(String path) =>
        compare(['--results', results.path, '--write-baseline', path]);

    /// A table row with its padding collapsed: the cells are at least two spaces apart.
    String row(String out, String metric) {
      final rows = out
          .split('\n')
          .where((l) => l.startsWith('$metric '))
          .toList();
      expect(rows, hasLength(1), reason: 'one row for $metric in:\n$out');
      return rows.single.trim().replaceAll(RegExp(r'\s{2,}'), ' ');
    }

    /// The metric of each table row, in the order printed.
    List<String> metricsListed(String out) {
      final lines = out.split('\n');
      final header = lines.indexWhere((l) => l.startsWith('metric '));
      expect(header, isNonNegative, reason: 'no table in:\n$out');
      return [
        for (final l in lines.skip(header + 1).takeWhile((l) => l.isNotEmpty))
          l.split(' ').first,
      ];
    }

    test('a run inside its budgets exits 0, with one row per metric', () {
      measure(pss: 210);
      final r = compare(judge('tv_low'));
      expect(r.err, isEmpty);
      expect(r.code, 0, reason: r.out);
      expect(metricsListed(r.out), [
        'idle_kit.requests_5s',
        'memory.lmk_kills',
        'memory.process_lost',
        'memory.tour_pss_peak_mb',
        'rail_hold.build_p90_ms',
        'rail_hold.build_p99_ms',
      ]);
      expect(
        row(r.out, 'idle_kit.requests_5s'),
        'idle_kit.requests_5s 0 0 - ok',
      );
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 7.5 8 - ok',
      );
      expect(
        row(r.out, 'memory.tour_pss_peak_mb'),
        'memory.tour_pss_peak_mb 210 220 - ok',
      );
      // Measured, but nobody budgets it: reported, not judged.
      expect(
        row(r.out, 'rail_hold.build_p99_ms'),
        'rail_hold.build_p99_ms 12 - - reported',
      );
      expect(r.out, contains('PASS: no findings.'));
      expect(r.out, contains('device class: tv_low'));
      expect(r.out, contains('(6 metrics)'));
      expect(r.out, contains('budgets: $budgetsFile'));
      expect(r.out, isNot(contains('baseline:')));
    });

    test(
      'a budgeted metric nobody measured is a row that says so, and passes',
      () {
        measure();
        final r = compare(judge('tv_low'));
        expect(r.code, 0, reason: r.out);
        expect(
          row(r.out, 'memory.tour_pss_peak_mb'),
          'memory.tour_pss_peak_mb - 220 - not measured',
        );
      },
    );

    // Ruling 3T-17: a phone's run of Search's hold makes search_hold.* and
    // search_hold_frames.*, which android.txt requires, and neither metric of
    // the grid's timed presses, a TV's alone. Judged as perf.yml judges CI's
    // pixel_6, on the committed budgets with android.txt's names of the hold
    // required, the two read "not measured", and the run passes. Required,
    // either would fail it: so android.txt names neither.
    test('the two TV-only metrics, unmade on a phone, read not measured and '
        'pass', () {
      write('search_hold_timeline.timeline_summary.json', '''
{"frame_count": 150,
 "90th_percentile_frame_build_time_millis": 6,
 "99th_percentile_frame_build_time_millis": 9,
 "worst_frame_build_time_millis": 12,
 "90th_percentile_frame_rasterizer_time_millis": 7,
 "99th_percentile_frame_rasterizer_time_millis": 10,
 "worst_frame_rasterizer_time_millis": 14}''');
      write(
        'search_hold_frames.perf.json',
        '{"name": "search_hold_frames", "metrics": {"frames": 150, '
            '"build_p90_ms": 6, "build_p99_ms": 9, "build_worst_ms": 12, '
            '"raster_p90_ms": 7, "raster_p99_ms": 10, "raster_worst_ms": 14}}',
      );
      final required = [
        for (final metric in File(
          'tool/perf/require/android.txt',
        ).readAsLinesSync())
          if (metric.startsWith('search_')) metric,
      ];
      expect(required, hasLength(13), reason: "the hold's six and seven");
      List<String> judged(List<String> names) => [
        '--results',
        results.path,
        '--budgets',
        'tool/perf/budgets.yaml',
        '--class',
        'emulator',
        '--require',
        names.join(','),
      ];
      final r = compare(judged(required));
      expect(r.code, 0, reason: r.out);
      for (final metric in [
        'search_key_to_focus.max_ms',
        'search_type.max_ms',
      ]) {
        expect(
          row(r.out, metric),
          '$metric - (50) - not measured',
          reason: 'budgeted on tv_low, unmade on a phone',
        );
      }
      expect(
        row(r.out, 'search_hold.build_p90_ms'),
        'search_hold.build_p90_ms 6 (8) - reported',
      );
      expect(r.out, contains('PASS: no findings.'));
      for (final metric in [
        'search_key_to_focus.max_ms',
        'search_type.max_ms',
      ]) {
        final strict = compare(judged([...required, metric]));
        expect(strict.code, 1, reason: '$metric required: ${strict.out}');
        expect(row(strict.out, metric), '$metric - (50) - FAIL missing');
      }
    });

    test('a budget for another class is not a row', () {
      measure();
      final r = compare(judge('phone_low'));
      expect(r.code, 0, reason: r.out);
      expect(r.out, isNot(contains('memory.tour_pss_peak_mb')));
      expect(
        row(r.out, 'idle_kit.requests_5s'),
        'idle_kit.requests_5s 0 0 - ok',
      );
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 7.5 - - reported',
      );
    });

    test('a breach exits 1 and the row says over budget', () {
      measure(buildP90: 9, pss: 230);
      final r = compare(judge('tv_low'));
      expect(r.code, 1);
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 9 8 - FAIL over budget',
      );
      expect(
        row(r.out, 'memory.tour_pss_peak_mb'),
        'memory.tour_pss_peak_mb 230 220 - FAIL over budget',
      );
      expect(r.out, contains('FAIL: 2 findings.'));
    });

    test(
      'a required metric that was not measured exits 1; one that was does not',
      () {
        measure();
        final missing = compare(
          judge('tv_low', ['--require', 'memory.tour_pss_peak_mb']),
        );
        expect(missing.code, 1);
        expect(
          row(missing.out, 'memory.tour_pss_peak_mb'),
          'memory.tour_pss_peak_mb - 220 - FAIL missing',
        );
        expect(missing.out, contains('FAIL: 1 finding.'));
        // Spaces around a name and an empty entry are not part of it.
        final spaced = compare(
          judge('tv_low', [
            '--require',
            'idle_kit.requests_5s, rail_hold.build_p90_ms,',
          ]),
        );
        expect(spaced.code, 0, reason: spaced.out);
      },
    );

    test('a required metric no budget names still gets its row', () {
      measure();
      final r = compare(
        judge('tv_low', ['--require=startup.engine_first_frame_ms']),
      );
      expect(r.code, 1);
      expect(
        row(r.out, 'startup.engine_first_frame_ms'),
        'startup.engine_first_frame_ms - - - FAIL missing',
      );
    });

    test('a baseline catches a regression, and a metric that vanished', () {
      measure(buildP90: 7.5, pss: 210);
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync(
        '{"rail_hold.build_p90_ms": 5, "rail_hold.build_p99_ms": 1, "memory.tour_pss_peak_mb": 210, "startup.engine_first_frame_ms": 2000}',
      );
      final r = compare(judge('tv_low', ['--baseline', baseline]));
      expect(r.code, 1);
      expect(r.out, contains('baseline: $baseline'));
      // 12 against a baseline of 1, but nobody budgets it: shown, not judged.
      expect(
        row(r.out, 'rail_hold.build_p99_ms'),
        'rail_hold.build_p99_ms 12 - 1 reported',
      );
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 7.5 8 5 FAIL regression',
      );
      expect(
        row(r.out, 'memory.tour_pss_peak_mb'),
        'memory.tour_pss_peak_mb 210 220 210 ok',
      );
      expect(
        row(r.out, 'startup.engine_first_frame_ms'),
        'startup.engine_first_frame_ms - - 2000 FAIL missing',
      );
      expect(r.out, contains('FAIL: 2 findings.'));
    });

    test('a metric over its limit and over its baseline reads both', () {
      measure(buildP90: 9);
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync('{"rail_hold.build_p90_ms": 5}');
      final r = compare(judge('tv_low', ['--baseline', baseline]));
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 9 8 5 FAIL over budget + regression',
      );
      expect(r.out, contains('FAIL: 2 findings.'));
    });

    test('a metric that is both required and baselined is one finding', () {
      measure();
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync('{"memory.tour_pss_peak_mb": 200}');
      final r = compare(
        judge('tv_low', [
          '--baseline',
          baseline,
          '--require',
          'memory.tour_pss_peak_mb',
        ]),
      );
      expect(r.code, 1);
      expect(
        row(r.out, 'memory.tour_pss_peak_mb'),
        'memory.tour_pss_peak_mb - 220 200 FAIL missing',
      );
      expect(r.out, contains('FAIL: 1 finding.'));
    });

    test('an emulator is judged on regressions only, with the tv_low limits for reference', () {
      measure(buildP90: 20, pss: 400, idle: 5);
      final r = compare(judge('emulator'));
      expect(r.code, 0, reason: r.out);
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 20 (8) - reported',
      );
      expect(
        row(r.out, 'memory.tour_pss_peak_mb'),
        'memory.tour_pss_peak_mb 400 (220) - reported',
      );
      // `all` limits are not judged either.
      expect(
        row(r.out, 'idle_kit.requests_5s'),
        'idle_kit.requests_5s 5 (0) - reported',
      );
      expect(r.out, contains('emulator'));
      expect(r.out, contains('PASS: no findings.'));
    });

    test(
      'an emulator still fails a regression, and a missing required metric',
      () {
        measure(buildP90: 20);
        final baseline = '${work.path}/baseline.json';
        File(baseline).writeAsStringSync(
          '{"rail_hold.build_p90_ms": 5, "idle_kit.requests_5s": 0}',
        );
        final r = compare(
          judge('emulator', [
            '--baseline',
            baseline,
            '--require',
            'memory.tour_pss_peak_mb',
          ]),
        );
        expect(r.code, 1);
        expect(
          row(r.out, 'rail_hold.build_p90_ms'),
          'rail_hold.build_p90_ms 20 (8) 5 FAIL regression',
        );
        expect(
          row(r.out, 'idle_kit.requests_5s'),
          'idle_kit.requests_5s 0 (0) 0 ok',
        );
        expect(
          row(r.out, 'memory.tour_pss_peak_mb'),
          'memory.tour_pss_peak_mb - (220) - FAIL missing',
        );
        expect(r.out, contains('FAIL: 2 findings.'));
      },
    );

    test('a baseline written from a run passes against that run, and fails against a worse one', () {
      measure(buildP90: 5, pss: 200);
      final baseline = '${work.path}/baseline.json';
      final written = writeBaseline(baseline);
      expect(written.code, 0, reason: written.err);
      expect(jsonDecode(File(baseline).readAsStringSync()), {
        'idle_kit.requests_5s': 0,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
        'memory.tour_pss_peak_mb': 200,
        'rail_hold.build_p90_ms': 5,
        'rail_hold.build_p99_ms': 12,
      });
      expect(compare(judge('emulator', ['--baseline', baseline])).code, 0);
      measure(buildP90: 7.5, pss: 200);
      expect(compare(judge('emulator', ['--baseline', baseline])).code, 1);
    });

    test(
      'a baseline is written with sorted keys, and a missing folder is made',
      () {
        measure(pss: 200);
        final baseline = '${work.path}/nested/dir/baseline.json';
        expect(writeBaseline(baseline).code, 0);
        final keys = (jsonDecode(
          File(baseline).readAsStringSync(),
        ) as Map<String, Object?>).keys.toList();
        expect(keys, [...keys]..sort());
        expect(File(baseline).readAsStringSync(), endsWith('\n'));
      },
    );

    test('writing a baseline needs only --results, and judges nothing', () {
      measure(buildP90: 99);
      final baseline = '${work.path}/baseline.json';
      final r = writeBaseline(baseline);
      expect(r.code, 0, reason: r.err);
      expect(r.err, isEmpty);
      expect(r.out, contains('Recorded 3 metrics'));
      expect(r.out, isNot(contains('FAIL')));
    });

    test('writing a baseline needs no budgets file, and judging says it is missing', () {
      measure();
      // The default budgets path is relative, so a folder without it shows
      // whether a run reads the budgets at all.
      final original = Directory.current;
      addTearDown(() => Directory.current = original);
      Directory.current = work;
      final baseline = '${work.path}/baseline.json';
      final written = writeBaseline(baseline);
      expect(written.code, 0, reason: written.err);
      expect(File(baseline).existsSync(), isTrue);
      final judged = compare(['--results', results.path, '--class', 'tv_low']);
      expect(judged.code, 2);
      expect(judged.err, contains('tool/perf/budgets.yaml'));
    });

    test('writing a baseline refuses when a results file is stale, names it, and writes nothing', () {
      startedAt(DateTime(2021).millisecondsSinceEpoch);
      measure();
      writeStale(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2345678}',
      );
      writeStale(
        'memory_tour.json',
        '{"peakPssKb": 1024, "killLines": [], "processLost": false}',
      );
      // In a folder that does not exist yet: refusing must not make it.
      final baseline = '${work.path}/nested/dir/baseline.json';
      final r = writeBaseline(baseline);
      expect(r.code, 1);
      expect(r.err, isEmpty);
      expect(r.out, contains('No baseline was written to $baseline'));
      // Left out, a stale file's metrics would be skipped by every later
      // comparison without a word.
      expect(r.out, contains('leave their metrics out'));
      expect(r.out, isNot(contains('Recorded')));
      // Each stale file is named, and only the stale ones.
      expect(r.out, contains('start_up_info.json'));
      expect(r.out, contains('memory_tour.json'));
      expect(r.out, isNot(contains('idle_kit.perf.json')));
      // Nothing was written, not even the folder.
      expect(File(baseline).existsSync(), isFalse);
      expect(Directory('${work.path}/nested').existsSync(), isFalse);
    });

    test('writing a baseline leaves an existing baseline untouched when a results file is stale', () {
      startedAt(DateTime(2021).millisecondsSinceEpoch);
      measure();
      writeStale(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2345678}',
      );
      const earlier = '{"rail_hold.build_p90_ms": 5}';
      final baseline = File('${work.path}/baseline.json')
        ..writeAsStringSync(earlier)
        ..setLastModifiedSync(DateTime(2020));
      final r = writeBaseline(baseline.path);
      expect(r.code, 1);
      expect(baseline.readAsStringSync(), earlier);
      // Not even rewritten with the same text.
      expect(
        baseline.lastModifiedSync().millisecondsSinceEpoch,
        DateTime(2020).millisecondsSinceEpoch,
      );
    });

    test('writing a baseline from a folder with no run.json refuses: every file is stale', () {
      File('${results.path}/run.json').deleteSync();
      measure();
      final baseline = '${work.path}/baseline.json';
      final r = writeBaseline(baseline);
      expect(r.code, 1);
      // The stale files are the reason, not that nothing was measured.
      expect(r.out, contains('leave their metrics out'));
      expect(r.out, isNot(contains('Nothing was measured')));
      expect(r.out, contains('run.json'));
      expect(r.out, contains('idle_kit.perf.json'));
      expect(r.out, contains('rail_hold_timeline.timeline_summary.json'));
      expect(File(baseline).existsSync(), isFalse);
    });

    test('a stale file stops the baseline when the run is also judged', () {
      startedAt(DateTime(2021).millisecondsSinceEpoch);
      measure();
      writeStale(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2345678}',
      );
      final baseline = '${work.path}/baseline.json';
      final r = compare(judge('tv_low', ['--write-baseline', baseline]));
      expect(r.code, 1);
      expect(File(baseline).existsSync(), isFalse);
      expect(r.out, contains('leave their metrics out'));
      expect(
        row(r.out, 'start_up_info.json'),
        'start_up_info.json - - - FAIL stale',
      );
    });

    test('writing a baseline can also judge the run', () {
      measure(buildP90: 99);
      final baseline = '${work.path}/baseline.json';
      final r = compare(judge('tv_low', ['--write-baseline', baseline]));
      expect(File(baseline).existsSync(), isTrue);
      expect(r.code, 1);
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 99 8 - FAIL over budget',
      );
    });

    test('a baseline is not written from a run that measured nothing', () {
      final baseline = '${work.path}/baseline.json';
      final r = writeBaseline(baseline);
      expect(r.code, 1);
      expect(File(baseline).existsSync(), isFalse);
      expect(r.out, contains('Nothing was measured'));
    });

    test('a run that measured nothing is not a pass', () {
      final r = compare(judge('tv_low'));
      expect(r.code, 1);
      expect(r.out, contains('FAIL: nothing was measured'));
      expect(r.out, isNot(contains('PASS')));
    });

    test('a stale file is named, and its metrics read as missing', () {
      startedAt(DateTime(2021).millisecondsSinceEpoch);
      measure(pss: 200);
      writeStale(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2345678}',
      );
      final r = compare(
        judge('tv_low', ['--require', 'startup.engine_first_frame_ms']),
      );
      expect(r.code, 1);
      expect(r.out, contains('start_up_info.json'));
      expect(r.out, contains('stale'));
      expect(
        row(r.out, 'startup.engine_first_frame_ms'),
        'startup.engine_first_frame_ms - - - FAIL missing',
      );
      // The file is a finding of its own, beside the metric it hid.
      expect(
        row(r.out, 'start_up_info.json'),
        'start_up_info.json - - - FAIL stale',
      );
      expect(r.out, contains('FAIL: 2 findings.'));
    });

    test('a stale file fails the run and is named, though nothing requires its metrics', () {
      startedAt(DateTime(2021).millisecondsSinceEpoch);
      measure();
      writeStale(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 9000000}',
      );
      writeStale(
        'memory_tour.json',
        '{"peakPssKb": 1024, "killLines": [], "processLost": false}',
      );
      // The budgets judge tv_low only, but a stale file fails every class.
      for (final deviceClass in [...kDeviceClasses, 'emulator']) {
        final r = compare(judge(deviceClass));
        expect(r.code, 1, reason: deviceClass);
        expect(
          row(r.out, 'memory_tour.json'),
          'memory_tour.json - - - FAIL stale',
          reason: deviceClass,
        );
        expect(
          row(r.out, 'start_up_info.json'),
          'start_up_info.json - - - FAIL stale',
          reason: deviceClass,
        );
        expect(r.out, contains('FAIL: 2 findings.'), reason: deviceClass);
        expect(r.out, isNot(contains('PASS')), reason: deviceClass);
      }
    });

    test('a folder with no run.json says every file is stale', () {
      File('${results.path}/run.json').deleteSync();
      write(
        'idle_kit.perf.json',
        '{"name": "idle_kit", "metrics": {"requests_5s": 0}}',
      );
      final r = compare(judge('tv_low'));
      expect(r.code, 1);
      expect(r.out, contains('run.json'));
      expect(r.out, contains('idle_kit.perf.json'));
      expect(
        row(r.out, 'idle_kit.perf.json'),
        'idle_kit.perf.json - - - FAIL stale',
      );
    });

    test('a run.json in seconds says so, and every file is stale', () {
      startedAt(1700000000);
      measure();
      final r = compare(judge('tv_low'));
      expect(r.code, 1);
      expect(r.out, contains('run.json'));
      expect(r.out, contains('milliseconds'));
      expect(
        row(r.out, 'idle_kit.perf.json'),
        'idle_kit.perf.json - - - FAIL stale',
      );
    });

    test('without --budgets the committed file is used', () {
      ({int code, String out, String err}) judgeClass(String deviceClass) =>
          compare(['--results', results.path, '--class', deviceClass]);
      write(
        'cold_start.perf.json',
        '{"name": "cold_start", "metrics": {"fully_drawn_ms": 2600}}',
      );
      final r = judgeClass('tv_low');
      expect(r.code, 1);
      expect(
        row(r.out, 'cold_start.fully_drawn_ms'),
        'cold_start.fully_drawn_ms 2600 2500 - FAIL over budget',
      );
      write(
        'cold_start.perf.json',
        '{"name": "cold_start", "metrics": {"fully_drawn_ms": 2400}}',
      );
      expect(judgeClass('tv_low').code, 0);
      expect(judgeClass('phone_low').code, 1);
      // Only Android has the cold start, so no budget names the others.
      expect(judgeClass('desktop').code, 0);
      expect(judgeClass('ios').code, 0);
      // The engine's first frame is judged on the desktop alone, and reported
      // on Android, where it reads above the true cold start.
      write(
        'start_up_info.json',
        '{"timeToFirstFrameRasterizedMicros": 2400000}',
      );
      final tv = judgeClass('tv_low');
      expect(tv.code, 0, reason: tv.out);
      expect(
        row(tv.out, 'startup.engine_first_frame_ms'),
        'startup.engine_first_frame_ms 2400 - - reported',
      );
      final desktop = judgeClass('desktop');
      expect(desktop.code, 1);
      expect(
        row(desktop.out, 'startup.engine_first_frame_ms'),
        'startup.engine_first_frame_ms 2400 1000 - FAIL over budget',
      );
    });

    test(
      'numbers print whole, or to three decimals without trailing zeros',
      () {
        write(
          'fmt.perf.json',
          '{"name": "fmt", "metrics": {"whole": 100.0, "ratio": 1.05, "long": 2345.678, "tiny": 0.0004, "half": 0.5, "round": 3.14159, "int": 7, "zero": 0.0}}',
        );
        final r = compare(judge('emulator'));
        expect(row(r.out, 'fmt.zero'), 'fmt.zero 0 - - reported');
        expect(row(r.out, 'fmt.whole'), 'fmt.whole 100 - - reported');
        expect(row(r.out, 'fmt.ratio'), 'fmt.ratio 1.05 - - reported');
        expect(row(r.out, 'fmt.long'), 'fmt.long 2345.678 - - reported');
        expect(row(r.out, 'fmt.tiny'), 'fmt.tiny 0.0004 - - reported');
        expect(row(r.out, 'fmt.half'), 'fmt.half 0.5 - - reported');
        expect(row(r.out, 'fmt.round'), 'fmt.round 3.142 - - reported');
        expect(row(r.out, 'fmt.int'), 'fmt.int 7 - - reported');
      },
    );

    test(
      'a failing row shows enough digits to tell the value from the limit',
      () {
        // The committed budgets: the decode ratio is at most 1.05 for every class.
        write(
          'decode.perf.json',
          '{"name": "decode", "metrics": {"max_over_drawn_ratio": 1.0504}}',
        );
        final ratio = compare(['--results', results.path, '--class', 'tv_low']);
        expect(ratio.code, 1);
        // Three decimals would print 1.05 against 1.05.
        expect(
          row(ratio.out, 'decode.max_over_drawn_ratio'),
          'decode.max_over_drawn_ratio 1.0504 1.05 - FAIL over budget',
        );
        measure(buildP90: 8.0004);
        final build = compare(judge('tv_low'));
        expect(build.code, 1);
        expect(
          row(build.out, 'rail_hold.build_p90_ms'),
          'rail_hold.build_p90_ms 8.0004 8 - FAIL over budget',
        );
      },
    );

    test('a failing regression row shows the digits that put it over', () {
      measure(buildP90: 7.0004);
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync('{"rail_hold.build_p90_ms": 5}');
      final r = compare(judge('tv_low', ['--baseline', baseline]));
      expect(r.code, 1);
      // 7.0004 is over the 7 ms margin by a hair, which three decimals hide.
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 7.0004 8 5 FAIL regression',
      );
    });

    test(
      'a failing row shows the digits of the limit and the baseline too',
      () {
        // A limit finer than three decimals: rounding it would print 8.0005
        // against 8, or for a limit of 1.0499 and a value of 1.05, 1.05 against 1.05.
        File(budgetsFile).writeAsStringSync(
          'metrics: {rail_hold.build_p90_ms: {max: {tv_low: 8.0004}}}',
        );
        measure(buildP90: 8.0005);
        final over = compare(judge('tv_low'));
        expect(over.code, 1);
        expect(
          row(over.out, 'rail_hold.build_p90_ms'),
          'rail_hold.build_p90_ms 8.0005 8.0004 - FAIL over budget',
        );
        // The same for a baseline finer than three decimals.
        File(budgetsFile).writeAsStringSync(_yaml);
        measure(buildP90: 7.0005);
        final baseline = '${work.path}/baseline.json';
        File(baseline).writeAsStringSync('{"rail_hold.build_p90_ms": 5.0004}');
        final regressed = compare(judge('tv_low', ['--baseline', baseline]));
        expect(regressed.code, 1);
        expect(
          row(regressed.out, 'rail_hold.build_p90_ms'),
          'rail_hold.build_p90_ms 7.0005 8 5.0004 FAIL regression',
        );
      },
    );

    test('a passing row is still rounded to three decimals', () {
      measure(buildP90: 7.9996);
      final r = compare(judge('tv_low'));
      expect(r.code, 0, reason: r.out);
      expect(
        row(r.out, 'rail_hold.build_p90_ms'),
        'rail_hold.build_p90_ms 8 8 - ok',
      );
    });

    test('-h is --help', () {
      final r = compare(['-h']);
      expect(r.code, 0);
      expect(r.out, contains('Usage:'));
    });

    test('--help prints the usage and exits 0', () {
      final r = compare(['--help']);
      expect(r.code, 0);
      for (final option in [
        '--results',
        '--budgets',
        '--class',
        '--baseline',
        '--require',
        '--write-baseline',
      ]) {
        expect(r.out, contains(option));
      }
      expect(r.err, isEmpty);
    });

    test('each command line mistake exits 2, says why on stderr, and prints nothing to stdout', () {
      measure();
      // A baseline that exists and holds a metric, so that for --baseline
      // without --class that is the only fault.
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync('{"idle_kit.requests_5s": 0}');
      final dir = results.path;
      final nope = '${work.path}/nope';
      // Each row is the arguments and the fragments the explanation must hold.
      for (final (args, reasons) in <(List<String>, List<String>)>[
        ([], ['--results is required']),
        (['--class', 'tv_low'], ['--results is required']),
        (['--results', dir], ['--class is required']),
        (['--results', dir, '--baseline', baseline], ['--class is required']),
        (['--results', dir, 'tv_low'], ['Unexpected argument "tv_low"']),
        (
          ['--results', dir, '--bogus', 'x', '--class', 'tv_low'],
          ['Unknown option "--bogus"'],
        ),
        (['--results'], ['Option "--results" needs a value']),
        (['--results', dir, '--class'], ['Option "--class" needs a value']),
        (
          ['--results', dir, '--class', '--require', 'x'],
          ['Option "--class" needs a value'],
        ),
        (['--results', dir, '--class', 'toaster'], ['--class must be one of']),
        (
          [
            '--results',
            dir,
            '--baseline',
            baseline,
            '--write-baseline',
            '$baseline.new',
          ],
          ['--baseline judges the run, so it needs --class'],
        ),
        (
          [
            '--results',
            dir,
            '--require',
            'x',
            '--write-baseline',
            '$baseline.new',
          ],
          ['--require judges the run, so it needs --class'],
        ),
        (
          [
            '--results',
            dir,
            '--budgets',
            budgetsFile,
            '--write-baseline',
            '$baseline.new',
          ],
          ['--budgets judges the run, so it needs --class'],
        ),
        (['--results', nope, '--class', 'tv_low'], ['does not exist', 'nope']),
        (
          ['--results', dir, '--budgets', '$nope.yaml', '--class', 'tv_low'],
          ['nope.yaml'],
        ),
        (
          [
            '--results',
            dir,
            '--budgets',
            budgetsFile,
            '--baseline',
            '$nope.json',
            '--class',
            'tv_low',
          ],
          ['nope.json'],
        ),
      ]) {
        final r = compare(args);
        expect(r.code, 2, reason: '$args');
        for (final reason in reasons) {
          expect(r.err, contains(reason), reason: '$args');
        }
        expect(r.out, isEmpty, reason: '$args');
        expect(File('$baseline.new').existsSync(), isFalse, reason: '$args');
      }
    });

    test('an unusable budgets or baseline file exits 2 and names the file', () {
      measure();
      File(budgetsFile).writeAsStringSync('metrics: [');
      final badBudgets = compare(judge('tv_low'));
      expect(badBudgets.code, 2);
      expect(badBudgets.err, contains('budgets.yaml'));
      expect(badBudgets.out, isEmpty);
      File(budgetsFile).writeAsStringSync(_yaml);
      for (final text in [
        'not json',
        '[1]',
        '{"a": "x"}',
        '{"a": null}',
        '{}',
      ]) {
        final baseline = '${work.path}/baseline.json';
        File(baseline).writeAsStringSync(text);
        final r = compare(judge('tv_low', ['--baseline', baseline]));
        expect(r.code, 2, reason: text);
        expect(r.err, contains('baseline.json'), reason: text);
        expect(r.out, isEmpty, reason: text);
      }
    });

    test('an empty baseline is refused: it would compare nothing', () {
      measure();
      final baseline = '${work.path}/baseline.json';
      File(baseline).writeAsStringSync('{}');
      for (final deviceClass in ['tv_low', 'emulator']) {
        final r = compare(judge(deviceClass, ['--baseline', baseline]));
        expect(r.code, 2, reason: deviceClass);
        expect(r.err, contains('baseline.json'), reason: deviceClass);
        expect(r.err, contains('no metrics'), reason: deviceClass);
        expect(r.out, isEmpty, reason: deviceClass);
      }
    });

    test('a corrupt results file exits 2 and names the file', () {
      write('memory_tour.json', '{"peakPssKb": ');
      final r = compare(judge('tv_low'));
      expect(r.code, 2);
      expect(r.err, contains('memory_tour.json'));
    });

    test('a failed usage prints the usage after the reason', () {
      final r = compare(['--class', 'tv_low']);
      expect(r.err, contains('--results is required'));
      expect(r.err, contains('Usage:'));
    });
  });
}

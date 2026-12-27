import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../test_driver/perf_driver.dart';

Map<String, Object?> _event(String name, String phase, int micros) => {
  'name': name,
  'ph': phase,
  'ts': micros,
};

/// A timeline as `traceAction` reports it, of two frames: built in 4 ms and
/// 9 ms, and rasterized in 6 ms and 11 ms.
Map<String, Object?> _timeline() => {
  'traceEvents': [
    _event('Frame', 'B', 1000),
    _event('Frame', 'E', 5000),
    _event('GPURasterizer::Draw', 'B', 5000),
    _event('GPURasterizer::Draw', 'E', 11000),
    _event('Frame', 'B', 17000),
    _event('Frame', 'E', 26000),
    _event('GPURasterizer::Draw', 'B', 26000),
    _event('GPURasterizer::Draw', 'E', 37000),
  ],
};

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('perf_driver_test.'));
  tearDown(() => dir.deleteSync(recursive: true));

  String text(String name) => File('${dir.path}/$name').readAsStringSync();
  Object? json(String name) => jsonDecode(text(name));
  List<String> written(Directory folder) =>
      [for (final f in folder.listSync()) f.uri.pathSegments.last]..sort();

  test('a _timeline entry is written with its summary, both pretty', () async {
    await writePerfResults({
      'rail_hold_timeline': _timeline(),
    }, directory: dir.path);
    expect(written(dir), [
      'rail_hold_timeline.timeline.json',
      'rail_hold_timeline.timeline_summary.json',
    ]);
    expect(
      json('rail_hold_timeline.timeline_summary.json'),
      allOf(
        containsPair('frame_count', 2),
        containsPair('worst_frame_build_time_millis', 9.0),
        containsPair('worst_frame_rasterizer_time_millis', 11.0),
      ),
    );
    expect(json('rail_hold_timeline.timeline.json'), _timeline());
    expect(
      text('rail_hold_timeline.timeline_summary.json'),
      contains('\n  "frame_count": 2,\n'),
    );
  });

  test('a timeline under a key of any name is written as one: '
      "ui_isolate_test's opt-in ui_after_start", () async {
    await writePerfResults({
      'ui_after_start': _timeline(),
      'ui': {'after_start_max_gap_ms': 21.5},
    }, directory: dir.path);
    expect(written(dir), [
      'ui.perf.json',
      'ui_after_start.timeline.json',
      'ui_after_start.timeline_summary.json',
    ]);
    expect(json('ui_after_start.timeline.json'), _timeline());
  });

  test('any other map is written as its name and metrics', () async {
    await writePerfResults({
      'idle_kit': {'requests_5s': 0},
      'key_to_focus': {'p90_ms': 12.5, 'max_ms': 31},
    }, directory: dir.path);
    expect(written(dir), ['idle_kit.perf.json', 'key_to_focus.perf.json']);
    expect(json('idle_kit.perf.json'), {
      'name': 'idle_kit',
      'metrics': {'requests_5s': 0},
    });
    expect(json('key_to_focus.perf.json'), {
      'name': 'key_to_focus',
      'metrics': {'p90_ms': 12.5, 'max_ms': 31},
    });
  });

  test('other values are skipped', () async {
    await writePerfResults({
      'screenshots': [
        {
          'screenshotName': 'home',
          'bytes': [1, 2],
        },
      ],
      'note': 'text',
      'count': 3,
      'nothing': null,
      'old_timeline': 'not a timeline',
    }, directory: dir.path);
    expect(written(dir), isEmpty);
  });

  test('no report data writes nothing', () async {
    await writePerfResults(null, directory: dir.path);
    expect(written(dir), isEmpty);
  });

  test(
    'a timeline with nothing to summarise is noted, and the rest is written',
    () async {
      final printed = <String>[];
      await runZoned(
        () => writePerfResults({
          'empty_timeline': {
            'traceEvents': [_event('Other', 'B', 1)],
          },
          // Frames, but not one raster event to measure.
          'unrastered_timeline': {
            'traceEvents': [
              _event('Frame', 'B', 1000),
              _event('Frame', 'E', 5000),
            ],
          },
          'idle_kit': {'requests_5s': 0},
        }, directory: dir.path),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.add(line),
        ),
      );
      expect(written(dir), [
        'empty_timeline.timeline.json',
        'idle_kit.perf.json',
        'unrastered_timeline.timeline.json',
      ]);
      expect(printed, [
        startsWith(
          'perf_driver: empty_timeline has nothing to summarise: Bad state: ',
        ),
        startsWith(
          'perf_driver: unrastered_timeline has nothing to summarise: '
          'Bad state: ',
        ),
      ]);
    },
  );

  test('the results go to build/perf by default', () async {
    final before = Directory.current;
    addTearDown(() => Directory.current = before);
    Directory.current = dir;
    await writePerfResults({
      'idle_kit': {'requests_5s': 0},
      'rail_hold_timeline': _timeline(),
    });
    expect(written(Directory('${dir.path}/build/perf')), [
      'idle_kit.perf.json',
      'rail_hold_timeline.timeline.json',
      'rail_hold_timeline.timeline_summary.json',
    ]);
  });
}

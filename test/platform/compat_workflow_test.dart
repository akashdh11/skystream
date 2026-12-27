/// The compatibility suite's network run (`.github/workflows/compat.yml`;
/// plan 2K, Task 2K-10; Rulings 2K-7, 2K-30 (M5) and 2K-36): when it runs,
/// what its token may do, and what each leg runs.
///
/// Both legs run third-party code: the host leg the live Stremio add-ons and
/// the Nuvio template, the desktop leg the fetched CloudStream plugins inside
/// the app. So it runs by hand alone, its token reads the repository and
/// nothing more, and nothing it fetched leaves the runner.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'support/workflows.dart';

void main() {
  test('it runs by hand alone', () {
    final workflow = _workflow();
    final on = workflow['on'] as YamlMap;
    expect(on.keys.toSet(), {'workflow_dispatch'});
    // One run at a time on a branch: a new one waits for the one in progress.
    expect(workflow['concurrency'], r'compat-${{ github.ref }}');
  });

  // packages/nightfall/test/kit_purity_test.dart holds four workflows to one
  // pin, and this one is not among them.
  test('it builds with the Flutter that ci.yml pins, and reads the repository '
      'only', () {
    final workflow = _workflow();
    final ci = loadYaml(File(_ci).readAsStringSync()) as YamlMap;
    expect(
      (workflow['env'] as YamlMap)['FLUTTER_VERSION'],
      allOf(isNotNull, (ci['env'] as YamlMap)['FLUTTER_VERSION']),
    );
    final flutter = [
      for (final job in _legs)
        for (final step in _steps(job))
          if ('${step['uses']}'.startsWith('subosito/flutter-action@')) step,
    ];
    expect(flutter, hasLength(_legs.length));
    for (final step in flutter) {
      expect(
        (step['with'] as YamlMap)['flutter-version'],
        r'${{ env.FLUTTER_VERSION }}',
      );
    }
    // The token reads the repository and does nothing else, no job widens it,
    // and no secret reaches a job: no key or value of the parsed workflow,
    // whose comments the parse drops, names the secrets.
    expect(workflow['permissions'], {'contents': 'read'});
    for (final MapEntry(key: name, value: job) in _jobs().entries) {
      expect(
        (job as YamlMap).keys,
        isNot(contains('permissions')),
        reason: '$name',
      );
    }
    final texts = _texts(workflow).toList();
    expect(texts, contains(_fetch), reason: 'the walk reaches the steps');
    expect(texts.where((text) => text.contains('secrets')), isEmpty);
    // Nor does a checkout leave the token in .git/config, where the plugins
    // the legs run could read it (Ruling 2K-45, m5).
    final checkouts = [
      for (final job in _legs)
        for (final step in _steps(job))
          if ('${step['uses']}'.startsWith('actions/checkout@')) step,
    ];
    expect(checkouts, hasLength(_legs.length));
    for (final step in checkouts) {
      expect((step['with'] as YamlMap?)?['persist-credentials'], isFalse);
    }
  });

  test('the host leg fetches the set, then runs the compat-live tests, and '
      'never selects the live tag', () {
    expect((_jobs()['host'] as YamlMap)['runs-on'], 'ubuntu-latest');
    final commands = _commands('host');
    // The packages, the generated code, the host's QuickJS library for the
    // FFI tests, the set, then the tests.
    final order = [
      commands.indexOf('flutter pub get'),
      commands.indexOf('dart run tool/codegen.dart'),
      commands.indexOf(r'lib="$(tool/quickjs/build_host_lib.sh)"'),
      commands.indexOf(r'echo "LIBQUICKJSC_TEST_PATH=$lib" >> "$GITHUB_ENV"'),
      commands.indexOf(_fetch),
      commands.indexOf(_hostFiles),
      commands.indexOf(_hostTests),
    ];
    expect(order, everyElement(isNonNegative), reason: '$commands');
    expect(order, [...order]..sort(), reason: '$commands');
    // Every tag a line of either leg selects is compat-live: never live, nor
    // manual, the DRM test's own (Ruling 2K-8).
    expect(
      [
        for (final job in _legs)
          for (final command in _commands(job))
            for (final m in RegExp(
              r'(?<!\S)(?:--tags|-t)(?:=|\s+)(\S+)',
            ).allMatches(command))
              m[1],
      ],
      ['compat-live'],
    );
  });

  test('the desktop leg gets TorrServer, Java and the runtime, fetches the '
      "set, and runs the device suite under xvfb with COMPAT_E2E and the set's "
      'address', () {
    final jobs = _jobs();
    final desktop = jobs['desktop'] as YamlMap;
    // This commit's TorrServer, from go-artifacts.yml, as perf.yml's go job
    // gives it.
    expect(
      (jobs['go'] as YamlMap)['uses'],
      './.github/workflows/go-artifacts.yml',
    );
    expect(desktop['needs'], ['go', 'libmpv']);
    expect(desktop['runs-on'], 'ubuntu-latest');
    final steps = _steps('desktop');
    // The one step that [test] picks: [what].
    int indexOf(String what, bool Function(YamlMap step) test) {
      final found = [
        for (var i = 0; i < steps.length; i++)
          if (test(steps[i])) i,
      ];
      expect(found, hasLength(1), reason: what);
      return found.single;
    }

    final torrServer = indexOf(
      'TorrServer',
      (s) => s['uses'] == './.github/actions/torrserver',
    );
    expect(
      {...steps[torrServer]['with'] as YamlMap},
      {
        'artifact': 'torrserver-linux-amd64',
        'key': r'${{ needs.go.outputs.key }}',
        'expect': 'assets/torrserver/TorrServer-linux-amd64',
      },
    );
    final java = indexOf(
      'Java',
      (s) => '${s['uses']}'.startsWith('actions/setup-java@'),
    );
    final jdk = steps[java]['with'] as YamlMap;
    expect((jdk['distribution'], jdk['java-version']), ('temurin', '21'));
    final runtime = indexOf(
      'the runtime',
      (s) =>
          _script(s) ==
          r'dart run packages/cs3_engine/tool/build_runtime.dart '
              r'--java-home "$JAVA_HOME"',
    );
    final linux = indexOf(
      'the Linux target',
      (s) => _script(s) == 'flutter config --enable-linux-desktop',
    );
    final fetch = indexOf('the fetch', (s) => _script(s) == _fetch);
    final servers = indexOf(
      'the servers',
      (s) => _script(s).contains('http.server'),
    );
    final suite = indexOf('the suite', (s) => _script(s) == _deviceSuite);
    expect(runtime, greaterThan(java));
    for (final setUp in [torrServer, java, runtime, linux]) {
      expect(setUp, lessThan(fetch));
    }
    expect(servers, greaterThan(fetch));
    expect(suite, greaterThan(servers));
    // The fixture's folder on 8765 and the fetched set on 8766, each bound to
    // 127.0.0.1, as the Mac serves them to macOS (Ruling 2K-4): the suite's
    // two addresses.
    expect(
      _script(steps[servers]),
      allOf(contains(_fixtureServer), contains(_setServer)),
    );
    for (final file in [
      'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3',
      'integration_test/compat/compat_test.dart',
    ]) {
      expect(File(file).existsSync(), isTrue, reason: file);
    }
  });

  // Ruling 2K-30, M5: the leg isn't in ci.yml's Ubuntu 22.04 container, which
  // runs its steps as root and reads the JDK's architecture from its matrix.
  test('the desktop leg installs its Linux dependencies with sudo apt-get, '
      'and its Java step names architecture x64', () {
    expect((_jobs()['desktop'] as YamlMap).keys, isNot(contains('container')));
    final apt = [
      for (final command in _commands('desktop'))
        if (command.contains('apt-get')) command,
    ];
    expect(apt, hasLength(2));
    for (final command in apt) {
      expect(command, startsWith('sudo apt-get '));
    }
    // ci.yml's set, with python3 for the two servers.
    final ci = jobRuns(
      _ci,
      'build-linux',
    ).singleWhere((r) => r.contains('libwebkit2gtk-4.1-dev'));
    expect(_installed(apt.join('\n')), {..._installed(_joined(ci)), 'python3'});
    final java = _steps('desktop')
        .singleWhere((s) => '${s['uses']}'.startsWith('actions/setup-java@'));
    expect((java['with'] as YamlMap)['architecture'], 'x64');
  });

  // Ruling 2K-30, M5: the fetch exits 1 on one moved, missing or failed
  // plugin, and every row still reports its own fate: a fetch that ran ends
  // `failure`, not `skipped`. After a failed set-up step the fetch is
  // skipped, and so are they, so nothing fails a second time (Ruling 2K-45,
  // m3). The steps before the fetch run on success alone.
  test(r"every step after a leg's fetch runs if: ${{ !cancelled() && "
      r"steps.fetch.outcome != 'skipped' }}: the desktop's servers and both "
      'tests', () {
    for (final job in _legs) {
      final steps = _steps(job);
      final fetch = steps.indexWhere((s) => _script(s) == _fetch);
      expect(fetch, isNonNegative, reason: job);
      expect(steps[fetch]['id'], 'fetch', reason: job);
      final after = steps.sublist(fetch + 1);
      expect(
        [for (final step in after) step['if']],
        everyElement(_afterFetch),
        reason: job,
      );
      expect(
        [for (final step in steps.take(fetch + 1)) step['if']],
        everyElement(isNull),
        reason: job,
      );
      expect([
        for (final step in after)
          if (_script(step).contains('http.server'))
            'servers'
          else
            _script(step),
      ], job == 'host' ? [_hostRun] : ['servers', _deviceSuite]);
    }
  });

  // The COMPAT lines are in each job's log. The go job's call uploads
  // TorrServer as go-artifacts.yml builds it from this commit, for the
  // desktop leg to download: SkyStream's own build, nothing fetched.
  test('nothing is uploaded: no step uses upload-artifact', () {
    final steps = _everyStep();
    expect(steps, isNotEmpty);
    // The legs' steps use four actions alone, so no cache, upload or release
    // action sits in a leg, before its fetch or after it, and none of the
    // four saves a cache: one the fetched plugins could have written into,
    // which other workflows restore (Ruling 2K-45, m1 and m5). The local
    // actions' own steps are the step's.
    expect([
      for (final step in steps) step['uses'],
    ], containsAll(_localActions));
    for (final local in _localActions) {
      expect(_actionSteps(local), isNotEmpty, reason: local);
    }
    expect(_actionFaults(steps), isEmpty);
  });

  // Ruling 2K-46: the guard above, each fault planted among the workflow's
  // own steps or its local action's, and refused alone.
  group('the guard on actions refuses', () {
    test('./.github/actions/torrserver-x, a copy of the local action whose '
        'name only starts with its own', () {
      final steps = [
        ..._everyStep(),
        _plantedStep('uses: ./.github/actions/torrserver-x'),
      ];
      expect(
        _actionFaults(steps, actionSteps: (_) => _actionSteps(_torrServer)),
        ['./.github/actions/torrserver-x: not an action the legs may use'],
      );
    });

    test("actions/cache among a local action's own steps", () {
      final planted = [
        ..._actionSteps(_torrServer),
        _plantedStep('''
uses: actions/cache@v4
with:
  path: ~/.pub-cache
  key: pub
'''),
      ];
      expect(_actionFaults(_everyStep(), actionSteps: (_) => planted), [
        for (final local in _localActions)
          '$local: actions/cache@v4 saves a cache',
      ]);
    });

    test("a cache input set true among a local action's own steps", () {
      final planted = [
        ..._actionSteps(_torrServer),
        _plantedStep('''
uses: subosito/flutter-action@v2
with:
  channel: stable
  cache: true
'''),
      ];
      expect(_actionFaults(_everyStep(), actionSteps: (_) => planted), [
        for (final local in _localActions)
          '$local: subosito/flutter-action@v2 sets cache: true',
      ]);
    });
  });
}

const _compat = '.github/workflows/compat.yml';
const _ci = '.github/workflows/ci.yml';

/// The two jobs that run tests.
const _legs = ['host', 'desktop'];

/// The fetch, as both legs run it: into `build/compat`, the tool's default.
const _fetch = 'dart run tool/compat/fetch.dart fetch';

/// The `if:` of each step after a leg's fetch, whose `id` is `fetch`: run
/// whatever the fetch exits, but not when it never ran (Ruling 2K-45, m3).
const _afterFetch = r"${{ !cancelled() && steps.fetch.outcome != 'skipped' }}";

/// The marketplace actions a step of the legs may use (Ruling 2K-45, m1):
/// such a `uses` starts with one of these.
const _marketplace = [
  'actions/checkout@',
  'subosito/flutter-action@',
  'actions/setup-java@',
];

/// The local actions a step of the legs may use, matched whole (Ruling 2K-46):
/// the desktop leg's TorrServer and its player's libmpv.
const _localActions = [_torrServer, './.github/actions/libmpv'];
const _torrServer = './.github/actions/torrserver';

/// The host leg's tests: the files tagged compat-live and no others, since a run
/// without names loads every file under test/ first, for longer than the job
/// has. A `manual` test stays out all the same (Ruling 2K-36).
const _hostFiles =
    r"""grep -rl "^@Tags(\['compat-live'\])" test --include='*_test.dart' |""";
const _hostTests =
    'xargs flutter test --run-skipped --tags compat-live --exclude-tags manual';
const _hostRun = 'set -euo pipefail\n$_hostFiles\n  $_hostTests';

/// The desktop leg's tests: the device suite, with the fixture's address and
/// the fetched set's (Ruling 2K-7).
const _deviceSuite =
    'xvfb-run -a flutter test --no-pub --dart-define=SKYSTREAM_CHANNEL=preview '
    '--dart-define=COMPAT_E2E=true '
    '--dart-define=CS3_TEST_EXTENSION=http://127.0.0.1:8765/SkyStreamTest.cs3 '
    '--dart-define=COMPAT_SET=http://127.0.0.1:8766 '
    'integration_test/compat/compat_test.dart -d linux';

/// The two servers, as `integration_test/compat/compat_test.dart`'s "Running
/// it" serves them.
const _fixtureServer =
    'python3 -m http.server 8765 --bind 127.0.0.1 '
    '--directory packages/cs3_engine/engine/test-fixtures';
const _setServer =
    'python3 -m http.server 8766 --bind 127.0.0.1 --directory build/compat';

/// The workflow, parsed. Each test reads it.
YamlMap _workflow() => loadYaml(File(_compat).readAsStringSync()) as YamlMap;

/// The workflow's jobs, by name.
YamlMap _jobs() => _workflow()['jobs'] as YamlMap;

/// The steps of [job], in order.
List<YamlMap> _steps(String job) =>
    ((_jobs()[job] as YamlMap)['steps'] as YamlList).cast<YamlMap>();

/// Every job's steps, in order. The go job calls a workflow, and has none.
List<YamlMap> _everyStep() => [
  for (final job in _jobs().values)
    ...(((job as YamlMap)['steps'] as YamlList?) ?? const []).cast<YamlMap>(),
];

/// A step a case plants, from its YAML.
YamlMap _plantedStep(String yaml) => loadYaml(yaml) as YamlMap;

/// [step]'s `cache` input, as text: null when it sets none, or sets false.
String? _cache(YamlMap step) => switch ((step['with'] as YamlMap?)?['cache']) {
  null || false => null,
  final cache => '$cache',
};

/// What breaks the legs' rules on actions in [steps], a workflow's steps,
/// with the local actions' own steps read through [actionSteps]: a line a
/// fault, none when nothing does (Ruling 2K-45, m1 and m5; Ruling 2K-46).
///
/// Each `uses` is one of [_localActions] or starts with one of [_marketplace],
/// and no step sets a `cache` input but false. A local action's own steps are
/// the step's: none uses `actions/cache` or sets a `cache` input but false. No
/// step of either uses `actions/upload-artifact`.
List<String> _actionFaults(
  List<YamlMap> steps, {
  List<YamlMap> Function(String uses) actionSteps = _actionSteps,
}) {
  final local = [
    for (final action in _localActions)
      if (steps.any((step) => step['uses'] == action))
        for (final step in actionSteps(action)) (action, step),
  ];
  return [
    for (final step in steps)
      if (step['uses'] case final uses?) ...[
        if (!_localActions.contains(uses) &&
            !_marketplace.any('$uses'.startsWith))
          '$uses: not an action the legs may use',
        if (_cache(step) case final cache?) '$uses sets cache: $cache',
      ],
    for (final (action, step) in local) ...[
      if ('${step['uses']}' case final uses
          when uses.startsWith('actions/cache'))
        '$action: $uses saves a cache',
      if (_cache(step) case final cache?)
        '$action: ${step['uses']} sets cache: $cache',
    ],
    for (final step in [...steps, for (final (_, step) in local) step])
      if ('${step['uses']}' case final uses
          when uses.startsWith('actions/upload-artifact'))
        '$uses uploads',
  ];
}

/// [script] with its continuation lines joined.
String _joined(String script) =>
    script.replaceAll(RegExp(r'[ \t]*\\\n[ \t]*'), ' ');

/// [step]'s `run:` without its full-line shell comments, as [jobRuns] reads a
/// script, so that a comment cannot satisfy a test, with its continuation
/// lines joined and its ends trimmed. Empty for a step that runs nothing.
String _script(YamlMap step) => _joined(
  [
    for (final line in '${step['run'] ?? ''}'.split('\n'))
      if (!line.trimLeft().startsWith('#')) line,
  ].join('\n'),
).trim();

/// The commands [job] runs, one a line, in step order: [jobRuns]' scripts with
/// their continuation lines joined, each line trimmed, blank lines dropped.
List<String> _commands(String job) => [
  for (final script in jobRuns(_compat, job))
    for (final line in _joined(script).split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
];

/// Every key and scalar of [node], a parsed workflow or a part of one, as
/// text, depth first.
Iterable<String> _texts(Object? node) sync* {
  switch (node) {
    case YamlMap():
      for (final MapEntry(:key, :value) in node.entries) {
        yield '$key';
        yield* _texts(value);
      }
    case YamlList():
      for (final item in node) {
        yield* _texts(item);
      }
    case null:
      break;
    default:
      yield '$node';
  }
}

/// The steps of the local composite action [uses] names
/// (`./.github/actions/<name>`), from its `action.yml`.
List<YamlMap> _actionSteps(String uses) {
  final action = loadYaml(
    File('${uses.substring(2)}/action.yml').readAsStringSync(),
  ) as YamlMap;
  return ((action['runs'] as YamlMap)['steps'] as YamlList).cast<YamlMap>();
}

/// The packages the `apt-get install` lines of [script] install.
Set<String> _installed(String script) => {
  for (final line in script.split('\n'))
    if (RegExp(r'apt-get install\s').firstMatch(line) case final m?)
      for (final word in line.substring(m.end).split(RegExp(r'\s+')))
        if (word.isNotEmpty && !word.startsWith('-')) word,
};

// What the CloudStream runtime's tests share (plan 2F-5): the runtime over a
// real LaneScheduler, a fake engine, a fake clock and a failure store that
// records each row.
//
// The engine. Cs3Client is final, so its engine is faked where the client
// lets a test fake it: Cs3Client.transportFactory builds the transport in the
// client's own worker isolate, which is real. The rig's transport there
// ([relayEngine]) relays every request to the rig, on the test's isolate, and
// the rig plays the engine ([FakeEngine]). It answers what a test leaves to it
// (hello, loads, unloads, cancel, memory and gc; what a new engine is told,
// and the app's web replies: plan 2F-7; a plugin's screens: openSettings and
// openPopups, each with its first windows sent before its answer as the real
// engine's can come, uiAction and closeUi: plan 2F-9; what a page does,
// webPage: plan 2F-11; whose a stream's handle is, video, and DNS over HTTPS,
// setDns and dnsReply: plan NP-05), holds the provider calls for the test to
// answer, emits events, and ends as a dead desktop process ends, or as a
// worker that crashed. Each client the runtime starts gets an engine of its
// own, which numbers its screens from 1 as the real one does.
//
// The clock ([FakeTime]). The runtime and its load policy read it, the person
// backstops read its monotonic time, and every timer of [FakeTime.long] (10 s)
// or more started while a test runs in [CloudStreamRig.run] is its: the scheduler's backstops and its 10 s cancel
// grace, the runtime's idle tick, its load backstop, the switch's 10 s wait
// and a screen's open backstop fire only as the test advances the time. With
// the grace on this clock, a lane slot frees early only when its run returns.
// Shorter timers (the 100 ms cancel retry, memory()'s 5 s, a screen's 300 ms
// typing pause and its 2 s wait for its first windows) are real, unless a test
// gives the rig a shorter limit. fake_async can't drive isolates; this keeps
// the event loop real.

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show DohResolver;

import '../skystream/skystream_rig.dart' show FakeStreamAddresses, Proxied;

/// The app version the runtime writes on its failure rows.
const kRigAppVersion = '3.0.0+300';

/// The repository slug of every rig plugin.
const _slug = 'a1b2c3d4e5';

/// A rig over a `cloudstream` lane of [lane] slots, closed after the test.
/// [web] is the runtime's web port, [pages] the pages its plugins' screens show
/// (plan 2F-11), and [doh] the app's DNS over HTTPS resolver, none when null.
/// With [processWide], each engine is one that outlives its client, as
/// Android's and iOS's does (Ruling 2F-95): its client says so, and needs the
/// test binding, as a channel's would. Its clock keeps the timers of [fakeFrom]
/// or more.
CloudStreamRig cloudStreamRig({
  int lane = 1,
  RamClass ramClass = RamClass.low,
  CloudStreamWeb? web,
  CloudStreamPages? pages,
  DohResolver? doh,
  bool processWide = false,
  Duration fakeFrom = FakeTime.long,
}) {
  final rig = CloudStreamRig(
    lane: lane,
    ramClass: ramClass,
    web: web,
    pages: pages,
    doh: doh,
    processWide: processWide,
    fakeFrom: fakeFrom,
  );
  addTearDown(rig.close);
  return rig;
}

/// The id of the rig plugin [name].
ExtensionId csId(String name) =>
    ExtensionId(ExtensionSystem.cloudstream, '$_slug/$name');

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

/// One window of a plugin's screen as the engine sends it in a `ui` event:
/// window [id] of [kind], whose root, view [root], is a text saying [text].
Map<String, Object?> uiWindow(
  String text, {
  String id = 'w1',
  int root = 1,
  String kind = 'sheet',
}) => {
  'id': id,
  'kind': kind,
  'root': {'id': root, 'kind': 'text', 'text': text},
};

final class CloudStreamRig {
  CloudStreamRig({
    int lane = 1,
    RamClass ramClass = RamClass.low,
    CloudStreamWeb? web,
    CloudStreamPages? pages,
    DohResolver? doh,
    bool processWide = false,
    Duration fakeFrom = FakeTime.long,
  }) : scheduler = RecordingScheduler(
         LaneScheduler(limits: LaneLimits(js: 4, cloudstream: lane, http: 4)),
       ),
       time = FakeTime(from: fakeFrom) {
    _control.listen(_onEngine);
    Cs3Client.transportFactory = relayEngine(
      _control.sendPort,
      processWide: processWide,
    );
    failures = RecordingFailureStore(_db);
    runtime = CloudStreamRuntime(
      scheduler: scheduler,
      startEngine: _startEngine,
      addresses: addresses,
      failures: failures,
      appVersion: kRigAppVersion,
      ramClass: ramClass,
      log: (line, {bool warning = false}) => logs.add(line),
      reportError: (worker, error, stack) => reports.add('$worker: $error'),
      clock: time.clock,
      monotonic: () => time.elapsed,
      web: web,
      pages: pages,
      doh: doh,
    );
  }

  final RecordingScheduler scheduler;
  final FakeTime time;

  /// The local stream addresses the runtime was given: a recording fake.
  final addresses = RigAddresses();
  final _db = AppDatabase.memory();
  late final RecordingFailureStore failures;
  late final CloudStreamRuntime runtime;
  final logs = <String>[];

  /// What the runtime reported: an engine that stopped by itself.
  final reports = <String>[];

  /// What the clients' `onWorkerError` heard: a worker that died, which the
  /// app's starter reports (Ruling 2F-49).
  final workerErrors = <String>[];
  final _control = ReceivePort();

  /// How many engines the runtime started.
  int starts = 0;

  /// While set, a start fails with it.
  Object? startFailure;

  /// Every engine the runtime started, in order.
  final engines = <FakeEngine>[];

  /// The engine started last.
  FakeEngine get engine => engines.last;

  /// Every request any engine was sent, in order.
  final requests = <FakeRequest>[];

  /// What `hello` answers as the heap's limit; none when null.
  int? helloMaxMemoryMb = 2048;

  /// What `hello` answers as the plugins the engine has loaded, as one a
  /// runtime before this one left them in does (Ruling 2F-95); none when
  /// null.
  int? helloPlugins;

  /// Paths whose `loadPlugin` and `reloadPlugin` the rig holds for the test.
  final heldLoads = <String>{};

  /// Paths whose `unloadPlugin` the rig holds for the test, as an engine whose
  /// unload waits on a plugin's own code.
  final heldUnloads = <String>{};

  /// What `loadPlugin` and `reloadPlugin` fail with, by path: an error type
  /// and message.
  final loadErrors = <String, (String, String)>{};

  /// How many cancels to come answer `{cancelled: false}` and end nothing, as
  /// a cancel that overtook its request does.
  int cancelsOvertaken = 0;

  /// What the requests the rig answers by itself fail with instead, by
  /// method: an error type and message.
  final failing = <String, (String, String)>{};

  /// Methods whose requests the rig leaves unanswered, for the test to answer
  /// or let wait.
  final held = <String>{};

  /// While true, the engine waits for no resolve's page any more: its
  /// `webStarted` answers false.
  bool pagesUnwanted = false;

  /// Addresses a resolve's `webCaptured` answers true for: the engine has
  /// what it waited for. Any other answers false.
  final capturedDone = <String>{};

  /// What a page's `webPage` answers, by its type (plan 2F-11): an answering
  /// call's `{value}`, `{error}` or `{}`, a page dialog's `{accept, text?}`
  /// or `{show: true}`. Any other type answers true, as the engine does; a
  /// `call` not given answers `{}` (undefined) and a `dialog` cancel, as the
  /// engine with no pages does.
  final pageAnswers = <String, Map<String, Object?>>{};

  /// The path of the plugin whose interceptor each handle names, as the engine
  /// spells it: what `video` answers (plan NP-05). It fails for any other
  /// handle, as the engine does for one it doesn't know.
  final videoHandles = <String, String>{};

  /// The engine's endpoint, which `video` answers with when it is asked for.
  static final videoEndpoint = (port: 40123, token: 'ab' * 32);

  /// What `video` answers for a handle of the plugin at [path].
  static Map<String, Object?> videoAnswerFor(
    String path, {
    required bool endpoint,
  }) => {
    'plugin': path,
    if (endpoint) ...{'port': videoEndpoint.port, 'token': videoEndpoint.token},
  };

  /// Provider names a load answers with instead of its source's, by path: an
  /// engine that reports what the stored list lacks.
  final loadedProviders = <String, List<String>>{};

  /// The first windows of a screen the app opens, by method (`openSettings`,
  /// `openPopups`): sent in its `ui` event before the engine answers with its
  /// session, as the real engine's can come. None sends no event.
  final openWindows = <String, List<Map<String, Object?>>>{
    'openSettings': [uiWindow('Early')],
    'openPopups': [uiWindow('Kept')],
  };

  /// The sources the rig made, by path.
  final _sources = <String, CloudStreamPluginSource>{};

  Future<Cs3Client> _startEngine() async {
    starts++;
    if (startFailure case final failure?) throw failure;
    return Cs3Client.start(
      dataDir: '/data/cloudstream/engine',
      onWorkerError: (error, _) => workerErrors.add('$error'),
    );
  }

  /// Runs [body] in the fake clock's zone ([FakeTime]).
  Future<T> run<T>(Future<T> Function() body) => time.zone.run(body);

  /// A source for the plugin [name]: one provider named [name] on
  /// `https://<name>.test` unless [providers] says otherwise.
  CloudStreamPluginSource source(
    String name, {
    int version = 1,
    List<String>? providers,
    int extractors = 0,
    bool? hasSettings,
    bool? hadSettings,
    String? path,
    List<String> sections = const [],
    bool hasMainPage = false,
    bool oneSectionAtATime = false,
  }) {
    final source = CloudStreamPluginSource(
      id: csId(name),
      name: name,
      version: '$version',
      repositoryUrl: 'https://repo.test/plugins.json',
      url: 'https://repo.test/$name.cs3',
      filePath: path ?? '/data/cloudstream/plugins/$_slug/$name.cs3',
      providers: [
        for (final provider in providers ?? [name])
          CloudStreamProviderInfo(
            name: provider,
            mainUrl: 'https://${name.toLowerCase()}.test',
            lang: 'en',
            types: const ['Movie'],
            hasMainPage: hasMainPage || sections.isNotEmpty,
            sections: sections,
            oneSectionAtATime: oneSectionAtATime,
          ),
      ],
      extractors: extractors,
      hasSettings: hasSettings,
      hadSettings: hadSettings,
    );
    _sources[source.filePath] = source;
    return source;
  }

  /// Registers the plugin [name] ([source]) and gives its id.
  ExtensionId register(
    String name, {
    int version = 1,
    List<String>? providers,
    int extractors = 0,
    bool? hasSettings,
    bool? hadSettings,
    String? path,
    List<String> sections = const [],
    bool hasMainPage = false,
    bool oneSectionAtATime = false,
  }) {
    final made = source(
      name,
      version: version,
      providers: providers,
      extractors: extractors,
      hasSettings: hasSettings,
      hadSettings: hadSettings,
      path: path,
      sections: sections,
      hasMainPage: hasMainPage,
      oneSectionAtATime: oneSectionAtATime,
    );
    runtime.register(made);
    return made.id;
  }

  /// The path of [id]'s registered source.
  String pathOf(ExtensionId id) =>
      runtime.sources.firstWhere((source) => source.id == id).filePath;

  /// A provider call of [id]'s first provider: `search` unless [method] says.
  Future<Object?> search(
    ExtensionId id, {
    String method = 'search',
    String query = 'q',
    CallScope? scope,
    CallPriority priority = CallPriority.onScreen,
    Duration engineBound = const Duration(seconds: 60),
    Cs3ResultParser? parse,
  }) {
    final source = runtime.sources.firstWhere((source) => source.id == id);
    return runtime.call(
      id,
      method,
      {
        'provider': source.providers.isEmpty
            ? source.name
            : source.providers.first.name,
        'query': query,
      },
      scope: scope ?? CallScope(),
      priority: priority,
      engineBound: engineBound,
      parse: parse,
    );
  }

  /// Loads [id] through a call, and answers the call.
  Future<void> loadThroughCall(ExtensionId id) async {
    final call = search(id);
    (await next('search', path: pathOf(id))).answer({'items': <Object?>[]});
    await call;
  }

  /// The requests of [method], in order.
  List<FakeRequest> requestsOf(String method) => [
    for (final request in requests)
      if (request.method == method) request,
  ];

  /// The paths the engines were asked to unload, in order.
  List<String> get unloads => [
    for (final request in requestsOf('unloadPlugin'))
      request.params['path']! as String,
  ];

  /// The paths the engines were asked to load, in order.
  List<String> get loads => [
    for (final request in requestsOf('loadPlugin'))
      request.params['path']! as String,
  ];

  /// The first request of [method] (for [path], when given) that no earlier
  /// [next] gave, waiting up to [within] for it.
  Future<FakeRequest> next(
    String method, {
    String? path,
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (true) {
      for (final request in requests) {
        if (request.method != method || request._taken) continue;
        if (path != null && request.path != path) continue;
        request._taken = true;
        return request;
      }
      if (watch.elapsed > within) fail('no $method request came');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Answers [load], a held `loadPlugin` or `reloadPlugin`, as the engine
  /// would.
  void answerLoad(FakeRequest load) => load.answer(loadAnswerFor(load.path!));

  /// What `loadPlugin` answers for [path]: its source's providers and
  /// extractors.
  Map<String, Object?> loadAnswerFor(String path) {
    final source = _sources[path];
    return {
      'plugin': source?.name ?? 'Unknown',
      'version': int.tryParse(source?.version ?? '') ?? 1,
      'providers': [
        for (final provider
            in source?.providers ?? const <CloudStreamProviderInfo>[])
          for (final name in loadedProviders[path] ?? [provider.name])
            {
              'name': name,
              'mainUrl': provider.mainUrl,
              'lang': provider.lang,
              'types': provider.types,
              'hasMainPage': provider.hasMainPage,
              'sections': provider.sections,
              if (provider.oneSectionAtATime) 'sequentialMainPage': true,
            },
      ],
      'extractors': source?.extractors ?? 0,
      'hasSettings': source?.hasSettings ?? false,
      'notes': <String, Object?>{},
      'ms': 12,
    };
  }

  /// Waits, in real time, until [done].
  Future<void> eventually(
    FutureOr<bool> Function() done, {
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (!await done()) {
      if (watch.elapsed > within) fail('it never happened');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Lets what is under way reach the engine and come back, in real time: for
  /// checking that something did not happen.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  /// Returns once the runtime has heard every event the engine emitted
  /// before: events and answers come back from the worker in the order the
  /// engine sent them, so a round trip's answer comes after them.
  Future<void> heardEvents() async {
    expect(await runtime.memory(), isNotNull);
  }

  void _onEngine(Object? message) {
    switch (message) {
      case ['up', final SendPort port]:
        engines.add(FakeEngine._(port, engines.length + 1));
      case ['request', final SendPort port, final int id, final String json]:
        final engine = engines.firstWhere((engine) => engine._port == port);
        final decoded = jsonDecode(json) as Map<String, dynamic>;
        final request = FakeRequest._(
          engine,
          id,
          decoded['method'] as String,
          Map<String, dynamic>.from(decoded['params'] as Map),
        );
        requests.add(request);
        engine.requests.add(request);
        _byDefault(request);
      case ['closed', final SendPort port]:
        engines.firstWhere((engine) => engine._port == port).closed = true;
    }
  }

  /// Answers what the engine answers by itself. Provider calls wait for the
  /// test.
  void _byDefault(FakeRequest request) {
    if (held.contains(request.method)) return;
    if (failing[request.method] case (final type, final message)) {
      request.fail(type, message);
      return;
    }
    switch (request.method) {
      case 'setRepositories':
        final repositories = request.params['repositories'] as List<Object?>;
        request.answer({'repositories': repositories.length});
      case 'setLanguage':
        request.answer({'language': request.params['language']});
      case 'setClearances':
        // The count of sites it took, as the engine answers.
        request.answer((request.params['sites'] as List<Object?>).length);
      case 'setDns':
        request.answer({'on': request.params['on']});
      case 'webReply' || 'webScript' || 'dnsReply':
        request.answer(true);
      case 'webPage':
        final type = request.params['type'];
        request.answer(
          pageAnswers[type] ??
              switch (type) {
                'call' => <String, Object?>{},
                'dialog' => {'accept': false},
                _ => true,
              },
        );
      case 'webStarted':
        request.answer(!pagesUnwanted);
      case 'webCaptured':
        request.answer(capturedDone.contains(request.params['url']));
      case 'hello':
        request.answer({
          'engine': '0.4.0',
          'platform': 'fake',
          'maxMemoryMb': ?helloMaxMemoryMb,
          'usedMemoryMb': 10,
          'plugins': ?helloPlugins,
        });
      case 'loadPlugin' || 'reloadPlugin':
        if (heldLoads.contains(request.path)) return;
        if (loadErrors[request.path] case (final type, final message)) {
          request.fail(type, message);
          return;
        }
        answerLoad(request);
      case 'unloadPlugin':
        if (heldUnloads.contains(request.path)) return;
        request.answer({'unloaded': true});
      case 'cancel':
        final target = request.engine._byId(request.params['id'] as int);
        if (cancelsOvertaken > 0) {
          cancelsOvertaken--;
          request.answer({'cancelled': false});
        } else if (target == null || target.answered) {
          request.answer({'cancelled': false});
        } else {
          target.fail('Cancelled', 'the app cancelled it');
          request.answer({'cancelled': true});
        }
      case 'openSettings' || 'openPopups':
        // A screen of its own: its first windows go first, then its answer.
        final session = request.engine.nextScreen++;
        final windows = openWindows[request.method] ?? const [];
        if (windows.isNotEmpty) {
          request.engine.emit({
            'event': 'ui',
            'session': session,
            'plugin': request.params['path'],
            'windows': windows,
          });
        }
        request.answer({'session': session});
      case 'uiAction':
        request.answer({'done': true});
      case 'closeUi':
        request.answer({'closed': true});
      case 'video':
        final plugin = videoHandles[request.params['handle']];
        if (plugin == null) {
          request.fail('java.lang.IllegalArgumentException', 'unknown handle');
          return;
        }
        final endpoint = request.params['endpoint'] == true;
        request.answer(videoAnswerFor(plugin, endpoint: endpoint));
      case 'memory' || 'gc':
        request.answer({
          'maxMemoryMb': 512,
          'totalMemoryMb': 128,
          'usedMemoryMb': 64,
        });
    }
  }

  /// Closes the rig, once: a second call gives the first's future, so that
  /// its database's close, which lowers drift's count of open databases each
  /// time, runs once however often the rig is closed (re-review N1).
  Future<void> close() => _closing ??= _close();

  Future<void>? _closing;

  Future<void> _close() async {
    try {
      await runtime.close();
      await scheduler.close();
    } finally {
      // Whatever failed above, later tests' clients get their own engine.
      Cs3Client.transportFactory = null;
      _control.close();
      await _db.close();
    }
  }
}

/// One engine the runtime started, as the rig plays it.
final class FakeEngine {
  FakeEngine._(this._port, this.number);

  /// The relay in the client's worker.
  final SendPort _port;

  /// 1 for the first engine the runtime started, 2 for the next, and so on.
  final int number;

  /// Every request it was sent, in order.
  final requests = <FakeRequest>[];

  /// Whether the client closed it.
  bool closed = false;

  /// The session its next screen the app opens gets: screens are numbered
  /// from 1 on each engine, as the real one numbers them.
  int nextScreen = 1;

  /// Sends [event] to the client, as the engine's events come.
  void emit(Map<String, Object?> event) =>
      _port.send(['event', jsonEncode(event)]);

  /// Ends the engine as a desktop `java` exits: the requests it leaves fail
  /// with a [StateError] holding [reason].
  void die(String reason) => _port.send(['die', reason]);

  /// Crashes the client's worker isolate, the relay's home, with an error
  /// nothing catches: the worker dies, not the engine.
  void crashWorker() => _port.send(const ['crash']);

  FakeRequest? _byId(int id) {
    for (final request in requests) {
      if (request.id == id) return request;
    }
    return null;
  }
}

/// One request an engine was sent.
final class FakeRequest {
  FakeRequest._(this.engine, this.id, this.method, this.params);

  final FakeEngine engine;
  final int id;
  final String method;
  final Map<String, dynamic> params;

  static final Stopwatch _clock = Stopwatch()..start();

  /// When the engine got it, on a clock all requests share: what lies between
  /// two of them says how long the client waited, however late a busy machine
  /// lets the test look.
  final Duration at = _clock.elapsed;

  /// Whether it has been answered.
  bool answered = false;

  bool _taken = false;

  /// The plugin's path: a provider call's `plugin`, a load's `path`.
  String? get path => (params['plugin'] ?? params['path']) as String?;

  void answer(Object? result) => _send({'id': id, 'result': result});

  /// Fails it as the engine fails one: its error object.
  void fail(
    String type,
    String message, {
    bool outOfMemory = false,
    int? maxMemoryMb,
  }) => _send({
    'id': id,
    'error': {
      'type': type,
      'message': message,
      if (outOfMemory) 'outOfMemory': true,
      'maxMemoryMb': ?maxMemoryMb,
    },
  });

  void _send(Map<String, Object?> response) {
    if (answered) return;
    answered = true;
    engine._port.send(['answer', id, jsonEncode(response)]);
  }

  @override
  String toString() => 'FakeRequest($method #$id $params)';
}

/// The transport the client's worker builds: every request goes to [rig], on
/// the test's isolate, and its answer comes back. A closure that holds only
/// [rig] and [processWide], so it can be sent to the worker.
///
/// With [processWide] it stands for Android's and iOS's engine, which the
/// whole process shares: it says its events come on the channel, so its
/// client tells it outlives the client. Its events still come through the
/// worker, and nothing comes on the channel.
Cs3TransportFactory relayEngine(SendPort rig, {bool processWide = false}) =>
    (_, _, _) async => _RelayEngine(rig, processWide: processWide);

/// A request's way to the rig and back, in the client's worker.
final class _RelayEngine implements Cs3Transport {
  _RelayEngine(this._rig, {required bool processWide})
    : eventsOnChannel = processWide {
    _rig.send(['up', _inbox.sendPort]);
  }

  final SendPort _rig;
  late final RawReceivePort _inbox = RawReceivePort(_onRig, 'fake engine');
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  final _events = StreamController<String>.broadcast();
  final _ended = Completer<String>();

  @override
  final bool eventsOnChannel;

  @override
  int? get pid => null;

  @override
  Stream<String> get events => _events.stream;

  @override
  Future<String> get ended => _ended.future;

  @override
  Future<Map<String, dynamic>> send(int id, String request) {
    if (_ended.isCompleted) {
      return Future.error(StateError('the fake engine has ended'));
    }
    final answer = _pending[id] = Completer<Map<String, dynamic>>();
    _rig.send(['request', _inbox.sendPort, id, request]);
    return answer.future;
  }

  void _onRig(Object? message) {
    switch (message) {
      case ['answer', final int id, final String json]:
        _pending.remove(id)?.complete(jsonDecode(json) as Map<String, dynamic>);
      case ['event', final String json]:
        _events.add(json);
      case ['die', final String reason]:
        _end(reason);
      case ['crash']:
        // Uncaught in the worker, whose errors are fatal: the worker dies.
        Timer.run(() => throw StateError('a bug in the worker'));
    }
  }

  void _end(String reason) {
    if (_ended.isCompleted) return;
    // Before the requests it leaves fail, as Cs3Transport.ended asks.
    _ended.complete(reason);
    final left = [..._pending.values];
    _pending.clear();
    for (final answer in left) {
      answer.completeError(StateError(reason));
    }
  }

  @override
  Future<void> close() async {
    _rig.send(['closed', _inbox.sendPort]);
    _end('the engine was closed');
    _inbox.close();
  }
}

/// A clock only the test moves, and the long timers that go with it.
///
/// [clock] reads [now], the wall clock; [elapsed] is the monotonic time, as a
/// `Stopwatch` counts it. [advance] moves both; [jumpWall] moves the wall
/// clock alone, as a device's moves when the network sets its time. A timer
/// of `from` ([long]) or more made in [zone] is this clock's: it fires when
/// [advance] passes its time, which is monotonic, as a real timer's is. A
/// shorter one is real, and so is everything else in the zone, isolates and
/// ports included.
final class FakeTime {
  FakeTime({Duration from = long}) {
    zone = Zone.current.fork(
      specification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) =>
            duration >= from
            ? _add(duration, once: callback)
            : parent.createTimer(zone, duration, callback),
        createPeriodicTimer: (self, parent, zone, period, callback) =>
            period >= from
            ? _add(period, periodic: callback)
            : parent.createPeriodicTimer(zone, period, callback),
      ),
    );
  }

  /// The shortest timer the fake clock keeps, unless it is made with another.
  static const long = Duration(seconds: 10);

  DateTime _now = DateTime.utc(2026, 11, 12, 9);
  Duration _elapsed = Duration.zero;
  int _made = 0;
  final _timers = <_FakeTimer>[];
  late final Zone zone;

  DateTime get now => _now;

  late final Clock clock = Clock(() => _now);

  /// The monotonic time: what [advance] has moved, and [jumpWall] never.
  Duration get elapsed => _elapsed;

  /// The wall clock jumps by [by], which may be negative: the monotonic time
  /// and every timer stay as they are.
  void jumpWall(Duration by) => _now = _now.add(by);

  /// The timers waiting for the clock: each one's duration or period.
  List<Duration> get pending => [for (final timer in _timers) timer.duration];

  /// Moves the clock on by [by], firing each timer that falls due on the way,
  /// in order. What a timer sets off runs before the next one fires.
  Future<void> advance(Duration by) async {
    final end = _elapsed + by;
    while (true) {
      _FakeTimer? next;
      for (final timer in _timers) {
        if (timer.due > end) continue;
        if (next == null ||
            timer.due < next.due ||
            (timer.due == next.due && timer.made < next.made)) {
          next = timer;
        }
      }
      if (next == null) break;
      if (next.due > _elapsed) _move(next.due - _elapsed);
      next._fire();
      await Future<void>.delayed(Duration.zero);
    }
    _move(end - _elapsed);
    await Future<void>.delayed(Duration.zero);
  }

  /// Both clocks on by [by].
  void _move(Duration by) {
    _now = _now.add(by);
    _elapsed += by;
  }

  Timer _add(
    Duration duration, {
    void Function()? once,
    void Function(Timer)? periodic,
  }) {
    final timer = _FakeTimer(
      this,
      duration,
      _elapsed + duration,
      _made++,
      once: once,
      periodic: periodic,
    );
    _timers.add(timer);
    return timer;
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(
    this._time,
    this.duration,
    this.due,
    this.made, {
    this.once,
    this.periodic,
  });

  final FakeTime _time;
  final Duration duration;

  /// When it fires, on the monotonic time.
  Duration due;
  final int made;
  final void Function()? once;
  final void Function(Timer)? periodic;
  var _active = true;
  var _tick = 0;

  @override
  bool get isActive => _active;

  @override
  int get tick => _tick;

  @override
  void cancel() {
    _active = false;
    _time._timers.remove(this);
  }

  void _fire() {
    _tick++;
    if (periodic case final periodic?) {
      due += duration;
      periodic(this);
      return;
    }
    cancel();
    once!();
  }
}

/// The rig's [StreamAddresses]: a recording [FakeStreamAddresses], whose
/// `proxy` fails with [failure] while it is set.
final class RigAddresses implements StreamAddresses {
  final _inner = FakeStreamAddresses();

  /// While set, `proxy` throws it.
  Object? failure;

  /// Every `proxy` call it was given.
  List<Proxied> get proxied => _inner.proxied;

  @override
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  }) async {
    if (failure case final failure?) throw failure;
    return _inner.proxy(
      url,
      headers: headers,
      rules: rules,
      clearanceCookies: clearanceCookies,
    );
  }

  @override
  Future<String> servePlaylist(String m3u8) => _inner.servePlaylist(m3u8);
}

/// A failure store that keeps each row it is given, then stores it.
final class RecordingFailureStore extends ExtensionFailureStore {
  RecordingFailureStore(super.db);

  final rows = <({ExtensionId id, String kind, String message, String? app})>[];

  @override
  Future<void> record(
    ExtensionId id,
    String kind,
    String message, {
    String? appVersion,
    bool ifNone = false,
  }) async {
    if (ifNone && await has(id, kind: kind)) return;
    rows.add((id: id, kind: kind, message: message, app: appVersion));
    await super.record(id, kind, message, appVersion: appVersion);
  }
}

/// The scheduler the runtime runs on, keeping every call it is given.
final class RecordingScheduler implements ExtensionScheduler {
  RecordingScheduler(this._inner);

  final LaneScheduler _inner;
  final calls = <ExtensionCall<Object?>>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    calls.add(call);
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final all = calls.toList();
    this.calls.addAll(all);
    return _inner.runAll(all);
  }

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  Future<void> close() => _inner.close();
}

// Plan 3D's fakes and fixtures for Home's data (lib/common/home/), which the
// tests of the view, the choice, the sources, the feed and Continue watching
// share. Every package, plugin, provider and name in it is made up.
import 'dart:async';

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        BatchedStatements,
        DatabaseConnection,
        QueryExecutor,
        QueryExecutorUser,
        QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderObserver, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart'
    show Fake, TestFailure, addTearDown;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        ProviderTitle,
        SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        HomeSnapshotStore,
        Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionFailure,
        kHomeFeedMaxItems,
        kHomeFeedMaxSections;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        dataReadyProvider,
        extensionPluginStoreProvider,
        homeSnapshotStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, HostChecks, hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableState;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/home/home_check.dart' show HomeCheck;
import 'package:skystream/common/home/home_feed.dart' show HomeSection;
import 'package:skystream/common/home/home_providers.dart'
    show HomeProvider, HomeProviders, homeProvidersProvider;
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/home/section_paging.dart';

import '../../../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../../../app/support/test_js_pool.dart'
    show testJsPool, testSkyStreamRuntime;

/// A SkyStream plugin's base provider, ready, at its first registration.
const alphaBase = HomeProvider(
  id: 'skystream:dev.skystream.home.alpha',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.alpha'),
  name: 'Alpha',
  registration: '1',
  state: SearchableState.ready,
);

/// A sub-provider of the SkyStream plugin `Alpha`, ready, at its plugin's
/// first registration.
const alphaSub = HomeProvider(
  id: 'skystream:dev.skystream.home.alpha::sub1',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.alpha'),
  provider: 'sub1',
  name: 'Alpha One',
  pluginName: 'Alpha',
  registration: '1',
  state: SearchableState.ready,
);

/// A CloudStream provider with a main page, ready, its registration the
/// version of its plugin's source as the CloudStream runtime registered it.
const homeCs = HomeProvider(
  id: 'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
  plugin: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
  provider: 'Home Provider',
  name: 'Home Provider',
  registration: '1.0.0',
  state: SearchableState.ready,
);

/// [provider]'s entry in the searchable-providers view, which Home's view is
/// made from: its id, system, plugin, provider, name and state. Continue
/// watching's labels are read off these entries.
SearchableProvider searchableEntryOf(HomeProvider provider) =>
    SearchableProvider(
      id: provider.id,
      system: provider.plugin.system,
      plugin: provider.plugin,
      provider: provider.provider,
      name: provider.name,
      state: provider.state,
    );

/// A section [key] of [count] titles of the provider [of], `<key> 1` to
/// `<key> <count>`, each a movie at an address of its own with a poster.
HomeSection homeSection(
  String key,
  int count, {
  required HomeProvider of,
  bool live = false,
}) => HomeSection(key, [
  for (var i = 1; i <= count; i++)
    BrowseItem(
      title: '$key $i',
      target: ProviderTitle(
        of.plugin,
        'https://home.test/$key/$i',
        provider: of.provider,
        name: '$key $i',
      ),
      posterUrl: 'https://img.home.test/$key/$i.jpg?w=342&s=a%20b',
      type: MultimediaContentType.movie,
      year: 2020 + i % 5,
    ),
], live: live);

/// Home's sources for the feed's tests: each [sections] call is recorded
/// ([calls]), and the test gives its answers ([answer]) and its end ([close],
/// or [fail] after any answers), as the real sources end (Ruling 3D-12).
/// [section] answers from [sectionItems], by key.
///
/// It refuses, by throwing a [TestFailure], what the real sources never give
/// (I2), so that no test leans on a shape they can't have: see
/// [FakeSectionsCall.answer], [FakeSectionsCall.close] and
/// [FakeSectionsCall.fail]. A call asks nothing of a SkyStream provider's
/// home but its whole, so its `from`, `taken` and `skipped` don't bind its
/// answer, as they don't bind the real one.
final class FakeHomeSources implements HomeSources {
  /// Each [sections] call, in order.
  final calls = <FakeSectionsCall>[];

  /// What [section] answers as a section's first page, by the key exactly as
  /// asked: a key not here is a section the provider lacks, and answers null.
  final sectionItems = <String, List<BrowseItem>>{};

  /// The pages after it, from the second on, by the key too, given by request
  /// [sectionRequest]. A section with none here has no pages, as SkyStream's.
  final sectionPages = <String, List<List<BrowseItem>>>{};
  int sectionRequest = 0;

  /// Whether the last of [sectionPages] says all the same that one follows, as
  /// an extension that says nothing about it does.
  bool alwaysHasNext = false;

  /// Each [section] call, in order: what it was asked with (plan 3E, M9).
  final sectionReads = <FakeSectionRead>[];

  /// What each [section] call fails with while set, in place of its answer,
  /// as the runtime typed it.
  Object? sectionError;

  @override
  Stream<HomeAnswer> sections(
    HomeProvider provider, {
    required CallScope scope,
    required CallPriority priority,
    int from = 0,
    Set<String> taken = const {},
    Set<String> skipped = const {},
  }) {
    if (from < 0) {
      throw TestFailure('FakeHomeSources: from $from: the real sources throw');
    }
    if (provider.plugin.system
        case ExtensionSystem.stremio || ExtensionSystem.nuvio) {
      throw TestFailure(
        'FakeHomeSources: ${provider.id}: Home lists no Stremio add-on and no '
        'Nuvio scraper',
      );
    }
    final call = FakeSectionsCall._(
      provider,
      scope: scope,
      priority: priority,
      from: from,
      taken: Set.unmodifiable(taken),
      skipped: Set.unmodifiable(skipped),
    );
    calls.add(call);
    return call._answers.stream;
  }

  @override
  Future<HomeSectionPage?> section(
    HomeProvider provider,
    String key, {
    int page = 1,
    int? request,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    sectionReads.add(
      FakeSectionRead._(
        provider,
        key,
        page: page,
        request: request,
        scope: scope,
        priority: priority,
      ),
    );
    if (sectionError case final error?) throw error;
    final first = sectionItems[key];
    if (first == null) return null;
    final later = sectionPages[key];
    if (later == null) return HomeSectionPage(page == 1 ? first : const []);
    if (page > later.length + 1) return null;
    return HomeSectionPage(
      page == 1 ? first : later[page - 2],
      paging: (
        request: sectionRequest,
        hasNext: alwaysHasNext || page <= later.length,
      ),
    );
  }

  /// Gives [answer] to the last [sections] call ([FakeSectionsCall.answer]).
  void answer(HomeAnswer answer) => _last.answer(answer);

  /// Ends the last [sections] call ([FakeSectionsCall.close]).
  void close() => _last.close();

  /// Ends the last [sections] call with [failure] ([FakeSectionsCall.fail]).
  void fail(ExtensionFailure failure) => _last.fail(failure);

  FakeSectionsCall get _last {
    if (calls.isEmpty) {
      throw TestFailure('FakeHomeSources: no sections call to answer yet');
    }
    return calls.last;
  }
}

/// One [FakeHomeSources.section] call: what it was asked with (plan 3E, M9).
final class FakeSectionRead {
  FakeSectionRead._(
    this.provider,
    this.key, {
    required this.page,
    required this.request,
    required this.scope,
    required this.priority,
  });

  /// The provider asked for.
  final HomeProvider provider;

  /// The section's key, as asked.
  final String key;

  /// The page of it, from 1, and the request known to give it, if any.
  final int page;
  final int? request;

  /// The scope it was asked under.
  final CallScope scope;

  /// The priority it was asked at.
  final CallPriority priority;

  /// The provider's id, the key and the priority: never the scope.
  @override
  String toString() =>
      'FakeSectionRead(${provider.id}, $key, ${priority.name})';
}

/// One [FakeHomeSources.sections] call: what it was asked with, and what the
/// test gives it.
final class FakeSectionsCall {
  FakeSectionsCall._(
    this.provider, {
    required this.scope,
    required this.priority,
    required this.from,
    required this.taken,
    required this.skipped,
  }) {
    // A controller runs its onCancel once its done event is delivered too:
    // that is no stop, since the call had ended.
    _answers = StreamController<HomeAnswer>(
      onCancel: () {
        if (!_ended) _cancelled = true;
      },
    );
  }

  /// The provider asked for.
  final HomeProvider provider;

  /// The scope it was asked under.
  final CallScope scope;

  /// The priority it was asked at.
  final CallPriority priority;

  /// The first request asked.
  final int from;

  /// The keys given before [from].
  final Set<String> taken;

  /// The names the answers before [from] skipped (Ruling 3D-33(a)), which the
  /// walk named, apart from [taken]: CloudStream's, never counted.
  final Set<String> skipped;

  late final StreamController<HomeAnswer> _answers;
  bool _cancelled = false;

  /// Whether the test has ended it.
  bool _ended = false;

  /// The answers given, the last's request, their sections' keys, and the
  /// names they skipped.
  int _given = 0;
  int? _lastRequest;
  final _keys = <String>{};
  final _skippedHere = <String>{};

  /// Whether its provider is SkyStream's: a home that comes whole, as one
  /// answer of request 0, or fails with none.
  bool get _skyStream => provider.plugin.system == ExtensionSystem.skystream;

  /// The sections counted toward [kHomeFeedMaxSections]: those given, and
  /// for CloudStream [taken]'s; never a skipped name.
  int get _counted => _keys.length + (_skyStream ? 0 : taken.length);

  /// Whether its listener stopped listening before the test ended it: false
  /// for a call the test closed or failed, as for one the real sources
  /// ended.
  bool get cancelled => _cancelled;

  /// Gives [answer], after refusing what the real sources never give:
  /// - anything after the end;
  /// - an answer of no section, a section not live, an empty section, or
  ///   one past [kHomeFeedMaxItems] titles;
  /// - a key, or a skipped name, the walk named already: given or skipped in
  ///   this call, in this answer, or in [taken] or [skipped] (CloudStream's);
  /// - past [kHomeFeedMaxSections] sections, [taken]'s counted among them
  ///   and [skipped]'s not (CloudStream's);
  /// - SkyStream: a second answer, or a request other than 0;
  /// - CloudStream: a request before [from], or not after the last.
  void answer(HomeAnswer answer) {
    final sections = answer.sections;
    final request = answer.request;
    if (_ended) _refuse('$answer after the end');
    if (sections.isEmpty) _refuse('$answer: an answer holds a section');
    bool named(String name) =>
        _keys.contains(name) ||
        _skippedHere.contains(name) ||
        (!_skyStream && (taken.contains(name) || skipped.contains(name)));
    final keys = <String>{};
    for (final section in sections) {
      final key = section.key;
      if (!section.live) _refuse('$section in $answer: every section is live');
      if (section.items.isEmpty) _refuse('$section in $answer: empty');
      if (section.items.length > kHomeFeedMaxItems) {
        _refuse('$section in $answer: past $kHomeFeedMaxItems titles');
      }
      if (named(key) || !keys.add(key)) {
        _refuse('$section in $answer: its key named already');
      }
    }
    for (final name in answer.skipped) {
      if (named(name) || keys.contains(name)) {
        _refuse('$answer: its skipped $name named already');
      }
    }
    if (_counted + keys.length > kHomeFeedMaxSections) {
      _refuse(
        '$answer: past $kHomeFeedMaxSections sections, with ${_keys.length} '
        'given${_skyStream ? '' : ' and ${taken.length} taken'}',
      );
    }
    if (_skyStream) {
      if (_given > 0) _refuse("$answer: a SkyStream home's second answer");
      if (request != 0) _refuse('$answer: a SkyStream home is request 0');
    } else {
      if (request < from) _refuse('$answer: a request before from $from');
      if (_lastRequest case final last? when request <= last) {
        _refuse('$answer: a request not after request $last');
      }
    }
    _given++;
    _lastRequest = request;
    _keys.addAll(keys);
    _skippedHere.addAll(answer.skipped);
    _answers.add(answer);
  }

  /// Ends it, as the real sources end a home that closes: once.
  void close() {
    if (_ended) _refuse('a close after the end');
    _ended = true;
    unawaited(_answers.close());
  }

  /// Ends it with [failure], after refusing what the real sources never end
  /// with: anything after the end; a failure after a SkyStream home's
  /// answer, which lands whole or not at all; a failure once the cut has
  /// come in its answers, where the real sources stop with none (Ruling
  /// 3D-29); and, once [taken] holds the cut before anything is asked (its
  /// keys alone, never [skipped]'s names), any failure but
  /// `ExtensionCancelled`, which the real sources give for a provider their
  /// runtime no longer serves, telling it before the count, and otherwise
  /// close at once.
  void fail(ExtensionFailure failure) {
    if (_ended) _refuse('$failure after the end');
    if (_skyStream && _given > 0) {
      _refuse("$failure after a SkyStream home's answer");
    }
    if (_counted >= kHomeFeedMaxSections &&
        (_given > 0 || failure is! ExtensionCancelled)) {
      _refuse('$failure after the ${kHomeFeedMaxSections}th section');
    }
    _ended = true;
    _answers.addError(failure);
    unawaited(_answers.close());
  }

  /// Fails the test: the real sources never give [what].
  Never _refuse(String what) => throw TestFailure(
    'FakeHomeSources: ${provider.id}: the real sources never give $what',
  );
}

/// The check of [host] while it wants a person, as Home's feed gives it; none
/// for no host.
HomeCheck? checkWanted(String? host) =>
    host == null ? null : HomeCheck(host, HostCheckState.needsPerson);

/// Host checks for the feed's tests (Ruling 3D-13): the checks the test sets
/// ([checks]), each with its host, state, times and sources; a change the
/// test fires ([emit]); and each [verify] recorded ([verifyCalls]) and
/// answered as the test says ([verifyAnswer]).
///
/// [latestFor] and [since] answer from [checks] as `AppHostChecks` answers
/// from the clearance's: a check counts from its `metAt` at [since] on, and
/// one whose sources hold `cs3` counts for every `cs3:` source.
///
/// It is ready unless made otherwise, as the app's clearance is once its
/// `init()` has completed, and then [changes] is one broadcast stream that a
/// listen reaches at once. Made not ready, it is `AppHostChecks` over a
/// clearance whose `init()` runs until [makeReady] (Ruling 3D-32): [latestFor]
/// and [since] find nothing, [verify] answers false and asks nothing, and each
/// read of [changes] is a stream of its own, which takes one listener and
/// forwards the changes from readiness on, missing those before. So no test
/// passes on the fake that would fail on the real seam.
final class FakeHostChecks implements HostChecks {
  /// Host checks that are [ready], or that become so at [makeReady].
  FakeHostChecks({bool ready = true}) : _ready = ready {
    if (ready) _readied.complete();
  }

  /// The checks this run, in the order they were first met, as the test
  /// sets them.
  final checks = <HostCheck>[];

  /// Each host [verify] was asked for, in order.
  final verifyCalls = <String>[];

  /// What the last [verify] of each host was given to ask whether the person is
  /// still there.
  final verifyWanted = <String, bool Function()?>{};

  /// What [verify] answers for a host, whether it cleared: false for every
  /// host unless the test says otherwise. A test holds a verify open by
  /// answering with a future it completes later.
  Future<bool> Function(String host) verifyAnswer = (_) async => false;

  final _changes = StreamController<void>.broadcast();
  bool _ready;
  final _readied = Completer<void>();

  /// Makes it ready, as the clearance's `init()` completing does: a read of
  /// [changes] made before forwards from now on.
  void makeReady() {
    if (_ready) return;
    _ready = true;
    _readied.complete();
  }

  @override
  Stream<void> get changes => _ready
      ? _changes.stream
      : Stream.fromFuture(_readied.future).asyncExpand((_) => _changes.stream);

  /// Fires [changes], as the clearance does after a check changes.
  void emit() => _changes.add(null);

  /// Whether anyone listens to the changes.
  bool get listening => _changes.hasListener;

  @override
  HostCheck? latestFor(String checkSource, {required DateTime since}) {
    HostCheck? latest;
    for (final check in this.since(since, sources: {checkSource})) {
      if (latest == null || check.metAt.isAfter(latest.metAt)) latest = check;
    }
    return latest;
  }

  @override
  List<HostCheck> since(DateTime since, {Set<String>? sources}) => [
    if (_ready)
      for (final check in checks)
        if (!check.metAt.isBefore(since) &&
            (sources == null ||
                sources.any(
                  (source) =>
                      check.sources.contains(source) ||
                      source.startsWith('cs3:') &&
                          check.sources.contains('cs3'),
                )))
          check,
  ];

  @override
  Future<bool> verify(String host, {bool Function()? stillWanted}) async {
    if (!_ready) return false;
    verifyCalls.add(host);
    verifyWanted[host] = stillWanted;
    return verifyAnswer(host);
  }

  @override
  void unsilence(String host) {
    if (!_ready) return;
    for (final (index, check) in checks.indexed) {
      if (check.host == host) checks[index] = silencedAs(check, false);
    }
  }
}

/// [check] as it stands, but for whether its host is [silenced].
HostCheck silencedAs(HostCheck check, bool silenced) => HostCheck(
  host: check.host,
  state: check.state,
  since: check.since,
  metAt: check.metAt,
  elsewhere: check.elsewhere,
  movedFrom: check.movedFrom,
  silenced: silenced,
  sources: check.sources,
);

/// The plugin store of the feed's tests: [list] gives the [records] of the
/// system asked, or throws [failure] for a system of [failing], as
/// `test/app/support/test_cloudstream.dart`'s `NoInstalledPlugins` fakes one;
/// while [hold] is set, each [list] waits for it first. Each read is noted in
/// [reads]; anything else fails the test.
final class FakePluginRows extends Fake implements ExtensionPluginStore {
  FakePluginRows({this.records = const [], this.failure, this.failing});

  /// The rows, of any system, installed or not, as [list] finds them when it
  /// is called: a test may change a list it gave.
  final List<ExtensionPluginRecord> records;

  /// What [list] throws for a system of [failing], when given.
  final Object? failure;

  /// The systems whose [list] throws [failure]: every system when null.
  final Set<ExtensionSystem>? failing;

  /// While set, each [list] waits for it before it answers.
  Completer<void>? hold;

  /// The system of each [list], in order.
  final reads = <ExtensionSystem>[];

  @override
  Future<List<ExtensionPluginRecord>> list(ExtensionSystem system) async {
    reads.add(system);
    if (hold case final hold?) await hold.future;
    final failing = this.failing;
    if (failure case final failure?
        when failing == null || failing.contains(system)) {
      throw failure;
    }
    return [
      for (final record in records)
        if (record.id.system == system) record,
    ];
  }
}

/// What reaches a database through drift's [QueryInterceptor]: each open it
/// passes on ([opens]), and each statement, by its SQL ([statements]), each
/// of a batch's runs among them. Its values are not kept.
final class StatementCounter extends QueryInterceptor {
  /// How many times the database was asked to be open: once before each
  /// statement it runs, the first opening it.
  var opens = 0;

  /// Each statement run, in order.
  final statements = <String>[];

  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) {
    opens++;
    return super.ensureOpen(executor, user);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) {
    for (final run in statements.arguments) {
      this.statements.add(statements.statements[run.statementIndex]);
    }
    return super.runBatched(executor, statements);
  }

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runCustom(executor, statement, args);
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runInsert(executor, statement, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runUpdate(executor, statement, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runDelete(executor, statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}

/// A phone of 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Runs [computation] on this isolate: the snapshot store's worker in the
/// feed's tests, so its encodes and decodes run in the test's own time.
Future<R> inlineWorker<R>(FutureOr<R> Function() computation) async =>
    computation();

/// A database in memory over [executor], `NativeDatabase.memory()` unless
/// given, whose query streams close as soon as their last listener goes
/// (drift's `closeStreamsSynchronously`), not one turn later on a timer. A
/// widget test's fake clock runs no timer once its body has ended, and the
/// tear-down's close of the database waits for that one: so a case whose
/// last step leaves Home, which cancels Continue watching's history stream,
/// would never end (Ruling 3D-39, M6).
AppDatabase _testDatabase([QueryExecutor? executor]) => AppDatabase(
  DatabaseConnection(
    executor ?? NativeDatabase.memory(),
    closeStreamsSynchronously: true,
  ),
);

/// [defaults], but those whose provider [overrides] overrides, then
/// [overrides]: a test's own override wins over a container's default.
List<Override> _overridden(List<Override> defaults, List<Override> overrides) {
  final taken = {for (final override in overrides) override.origin};
  return [
    for (final override in defaults)
      if (!taken.contains(override.origin)) override,
    ...overrides,
  ];
}

/// A container over the real Home-providers view and the real
/// searchable-providers view, for the feed's data-layer tests (I5, Ruling
/// 3D-20), built as the searchable view's own tests build theirs: the real
/// stores, every one sharing one database in memory, counted by [statements]
/// and closing its streams at once ([_testDatabase]), as
/// `appDatabaseProvider`, the snapshot store with an inline worker;
/// [preferences]; the rigs' runtimes (SkyStream's on
/// `testJsPool`, `testCloudStreamRuntime`, and a Stremio runtime that cannot
/// be built, which fails Stremio alone); a phone of 4 GB and a launch that
/// leaves extensions in. The feed's sources are [sources] (an empty
/// [FakeHomeSources] unless given) and its host checks a [FakeHostChecks];
/// `dataReadyProvider` is [dataReady]. [overrides] win over these. Disposed,
/// and the database closed, at the test's end.
({ProviderContainer container, StatementCounter statements}) realViewContainer({
  required Preferences preferences,
  required Future<void> dataReady,
  FakeHomeSources? sources,
  List<Override> overrides = const [],
}) {
  final statements = StatementCounter();
  final db = _testDatabase(NativeDatabase.memory().interceptWith(statements));
  final container = ProviderContainer(
    overrides: _overridden([
      appDatabaseProvider.overrideWithValue(db),
      preferencesProvider.overrideWithValue(preferences),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      deviceFactsProvider.overrideWithValue(_phone),
      dataReadyProvider.overrideWith((ref) => dataReady),
      jsPoolProvider.overrideWith(testJsPool),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
      stremioRuntimeProvider.overrideWith(
        (ref) => throw StateError('no Stremio runtime in these tests'),
      ),
      homeSnapshotStoreProvider.overrideWith(
        (ref) => HomeSnapshotStore(
          ref.watch(appDatabaseProvider),
          runInWorker: inlineWorker,
        ),
      ),
      homeSourcesProvider.overrideWithValue(sources ?? FakeHomeSources()),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ], overrides),
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  return (container: container, statements: statements);
}

/// The overrides that run 3D's real feed over fakes, which [homeContainer]
/// builds its container from (plan 3E, Task 3E-9b): public, so that a router
/// app runs the same feed (`pumpRouterApp`'s overrides).
///
/// They give [preferences], which hold the choice; the feed's sources
/// [sources], host checks [checks] and plugin rows [plugins], each an empty
/// fake unless given; the snapshot store [snapshots], by default the real one
/// over a database in memory that closes its streams at once
/// ([_testDatabase]), with an inline worker, that database being
/// `appDatabaseProvider`'s, so every store over it, the history's and the
/// bookmarks' among them, is real and in memory (with a store given, no
/// database is made, so a test can make several containers with no two
/// databases open); the Home-providers view [providers], which gives nothing
/// unless given; `dataReadyProvider` completed, or [dataReady]; and a launch
/// that leaves extensions in, which plan 3E's controller reads (Ruling
/// 3E-36).
///
/// A database made here is closed at the test's end, after whatever was
/// built over it: a tear-down added later runs first, as a container's
/// dispose does, and a router app's scope goes as the test's widgets are
/// taken down, before any tear-down. Its streams close as their last
/// listener goes, so a case whose last step leaves Home never waits on a
/// timer fake time doesn't run (Ruling 3D-39, M6). A close still waiting
/// after 10 s fails the test by name, a query still running: something kept
/// Home's feed or history alive past the case. No timeout ends a tear-down
/// that never ends, so the close bounds its own wait (Ruling 3E-55(d)).
List<Override> homeOverrides({
  required Preferences preferences,
  FakeHomeSources? sources,
  FakeHostChecks? checks,
  HomeSnapshotStore? snapshots,
  Stream<HomeProviders>? providers,
  Future<void>? dataReady,
  FakePluginRows? plugins,
}) {
  final db = snapshots == null ? _testDatabase() : null;
  if (db != null) {
    addTearDown(
      () => db.close().timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TestFailure(
          'the test database did not close: a query still runs, so something '
          "kept Home's feed or history alive past the case",
        ),
      ),
    );
  }
  return [
    if (db != null) appDatabaseProvider.overrideWithValue(db),
    preferencesProvider.overrideWithValue(preferences),
    dataReadyProvider.overrideWith((ref) => dataReady ?? Future<void>.value()),
    homeSnapshotStoreProvider.overrideWithValue(
      snapshots ?? HomeSnapshotStore(db!, runInWorker: inlineWorker),
    ),
    homeSourcesProvider.overrideWithValue(sources ?? FakeHomeSources()),
    hostChecksProvider.overrideWithValue(checks ?? FakeHostChecks()),
    extensionPluginStoreProvider.overrideWithValue(plugins ?? FakePluginRows()),
    homeProvidersProvider.overrideWith((ref) => providers ?? _noView(ref)),
    safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
  ];
}

/// A container for the feed's tests, over [homeOverrides] of [preferences],
/// [sources], [checks], [snapshots], [providers], [dataReady] and
/// [plugins]. [overrides] win over these, and [observers] observe it (plan
/// 3E's controller tests watch the feed's builds so). Disposed, and its
/// database closed after it, at the test's end.
ProviderContainer homeContainer({
  required Preferences preferences,
  FakeHomeSources? sources,
  FakeHostChecks? checks,
  HomeSnapshotStore? snapshots,
  Stream<HomeProviders>? providers,
  Future<void>? dataReady,
  FakePluginRows? plugins,
  List<Override> overrides = const [],
  List<ProviderObserver> observers = const [],
}) {
  final container = ProviderContainer(
    overrides: _overridden(
      homeOverrides(
        preferences: preferences,
        sources: sources,
        checks: checks,
        snapshots: snapshots,
        providers: providers,
        dataReady: dataReady,
        plugins: plugins,
      ),
      overrides,
    ),
    observers: observers,
  );
  // Added after the database's close, so it runs before it.
  addTearDown(container.dispose);
  return container;
}

/// A view that gives nothing, as one not made yet.
Stream<HomeProviders> _noView(Ref ref) {
  final none = StreamController<HomeProviders>();
  ref.onDispose(none.close);
  return none.stream;
}

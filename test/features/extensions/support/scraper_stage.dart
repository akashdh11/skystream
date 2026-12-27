// Nuvio's hub in a test's hands (plan 6G, 6G-2): repositories whose scrapers are
// on or off, a catalog that switches them, and a runtime whose tests the test
// ends. The shelf says a switch as the app's does, a moment after its write.
//
// Every scraper, site and address is made up, and each host ends in `.test`.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogRemoval,
        ExtensionCancelled,
        ShelfFailure,
        ShelfInstalled,
        ShelfItem,
        ShelfMark,
        ShelfRepository,
        ShelfView,
        SkyStreamRegistered,
        shelfSearchText,
        shelfTokenOf;
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsMissingProvider;
import 'package:skystream/features/extensions/application/hub_runtime.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';

import '../domain/support/hub_shelf.dart' show addressOf, repositoryOf, tokenOf;
import 'hub_fakes.dart';

/// The id of the scraper [name] of [repository]: one id for each repository that
/// lists it.
ExtensionId scraperId(String name, {String repository = 'orbit'}) =>
    ExtensionId(ExtensionSystem.nuvio, '$repository/$name');

/// What names its row on the page of all that is on.
String scraperKey(String name, {String repository = 'orbit'}) =>
    shelfTokenOf(scraperId(name, repository: repository).key);

/// What names its row on the page of its repository, and among a search's.
String scraperListedKey(String name, {String repository = 'orbit'}) =>
    '${tokenOf(repository)}-${scraperKey(name, repository: repository)}';

ShelfItem scraperOf(
  String name, {
  String repository = 'orbit',
  String? title,
  String? version = '1.0',
  bool isNew = false,
  Set<ShelfMark> marks = const {},
  List<String> formats = const [],
  List<String> languages = const [],
  List<String> types = const [],
  String? description,
}) => ShelfItem(
  id: scraperId(name, repository: repository),
  token: scraperKey(name, repository: repository),
  name: title ?? name,
  version: version,
  isNew: isNew,
  marks: marks,
  formats: [...formats],
  languages: [...languages],
  types: [...types],
  description: description,
  searchText: shelfSearchText(
    name: title ?? name,
    packageName: name,
    languages: languages,
    description: description,
  ),
);

/// A shelf of [repositories], by their names, of which those in [on] are on. As
/// on the app's, what this device can't run never is.
ShelfView scraperShelf(
  Map<String, List<ShelfItem>?> repositories, {
  Set<ExtensionId> on = const {},
  Map<ExtensionId, ShelfFailure> failures = const {},
  ShelfRepository Function(String name, List<ShelfItem>? items)? make,
}) => ShelfView(
  installed: [
    for (final MapEntry(key: name, value: items) in repositories.entries)
      for (final item in items ?? const <ShelfItem>[])
        if (on.contains(item.id) && !item.marks.contains(ShelfMark.notHere))
          ShelfInstalled(
            item: item,
            version: item.version ?? '',
            enabled: true,
            repository: tokenOf(name),
            fromOwn: true,
            failure: failures[item.id],
          ),
  ],
  repositories: [
    for (final MapEntry(key: name, value: items) in repositories.entries)
      make?.call(name, items) ??
          repositoryOf(name, items: items, checkedAt: DateTime(2026, 12, 20)),
  ],
);

/// One test a person asked for.
final class StagedTest {
  StagedTest(this.id, this.scope);

  final ExtensionId id;
  final CallScope scope;
  final Completer<HubTest> _end = Completer();

  void end(HubTest test) => _end.complete(test);
}

/// Nuvio's hub, with everything round it in the test's hands.
final class ScraperStage implements HubRuntime {
  ScraperStage(
    Map<String, List<ShelfItem>?> repositories, {
    Set<ExtensionId> on = const {},
    this.failures = const {},
    this.make,
  }) : _repositories = {...repositories},
       _on = {...on},
       hub = HubStage(system: ExtensionSystem.nuvio) {
    hub
      ..shelve(_view)
      ..catalog.onSetEnabled = (id, isOn) async {
        await hold?.future;
        if (switchError case final error?) throw error;
        isOn ? _on.add(id) : _on.remove(id);
        shelve();
      }
      ..catalog.onRemove = (url) async {
        final gone = _nameOf(url);
        for (final item in _repositories.remove(gone) ?? const <ShelfItem>[]) {
          _on.remove(item.id);
        }
        shelve();
      }
      // As the app's: it names what this device can't run too.
      ..catalog.onPlan = (url) async => CatalogRemoval(
        goes: [
          for (final item in _repositories[_nameOf(url)] ?? const <ShelfItem>[])
            if (_on.contains(item.id)) item.id,
        ],
      );
  }

  final HubStage hub;
  final Map<String, List<ShelfItem>?> _repositories;
  final Set<ExtensionId> _on;

  /// How a repository of a name is made, where a test needs more of it.
  final ShelfRepository Function(String name, List<ShelfItem>? items)? make;
  Map<ExtensionId, ShelfFailure> failures;

  /// While set, a switch waits for it before it is written.
  Completer<void>? hold;

  /// While set, a switch fails with it.
  Object? switchError;

  /// The tests, in order.
  final List<StagedTest> tests = [];

  /// Each "Turn all on" and "Turn all off", in order.
  final List<({String url, bool enabled})> switchedAll = [];

  Set<ExtensionId> get on => {..._on};

  /// Somebody else switches [name] on.
  void turnOn(String name) {
    _on.add(scraperId(name));
    shelve();
  }

  String _nameOf(String url) =>
      _repositories.keys.firstWhere((name) => addressOf(name) == url);

  ShelfView get _view =>
      scraperShelf(_repositories, on: _on, failures: failures, make: make);

  /// While set, the shelf tells of nothing that is written.
  bool isStill = false;

  /// Puts the shelf there as it is by now.
  void shelve() {
    if (!isStill) hub.shelve(_view);
  }

  /// The list of [repository] is [items] from now on.
  void lists(String repository, List<ShelfItem> items) {
    _repositories[repository] = items;
    shelve();
  }

  Ref? _besides;
  Map<ExtensionId, String> _leftOut = const {};

  /// Those that are on and run beside no other: the name of the one that runs in
  /// their place.
  set leftOut(Map<ExtensionId, String> value) {
    _leftOut = value;
    _besides?.invalidateSelf();
  }

  Ref? _locks;
  Set<ExtensionId> _locked = const {};

  /// Those whose saved password can't be read any more.
  set passwordsMissing(Set<ExtensionId> value) {
    _locked = value;
    _locks?.invalidateSelf();
  }

  /// What a page takes beside [HubStage.overrides].
  late final List<Override> overrides = [
    hubRuntimeProvider.overrideWith((ref, system) => this),
    hubLeftOutProvider.overrideWith((ref, system) {
      _besides = ref;
      return _leftOut;
    }),
    nuvioPasswordsMissingProvider.overrideWith((ref) {
      _locks = ref;
      return _locked;
    }),
  ];

  // The runtime.

  @override
  List<SkyStreamRegistered> get registered => const [];

  @override
  Future<void> loadAgain(ExtensionId id) async {}

  /// Whose settings changed without a form, in order.
  final List<ExtensionId> changed = [];

  @override
  void settingsChanged(ExtensionId id) => changed.add(id);

  @override
  Future<HubTest> test(ExtensionId id, {required CallScope scope}) {
    final test = StagedTest(id, scope);
    tests.add(test);
    return Future.any([
      test._end.future,
      scope.whenCancelled.then((_) => throw ExtensionCancelled(id)),
    ]);
  }

  @override
  Future<int> setAllEnabled(bool enabled, {required String url}) async {
    switchedAll.add((url: url, enabled: enabled));
    await hold?.future;
    if (switchError case final error?) throw error;
    var count = 0;
    for (final item in _repositories[_nameOf(url)] ?? const <ShelfItem>[]) {
      if (item.marks.contains(ShelfMark.notHere)) continue;
      if (enabled ? _on.add(item.id) : _on.remove(item.id)) count++;
    }
    shelve();
    return count;
  }
}

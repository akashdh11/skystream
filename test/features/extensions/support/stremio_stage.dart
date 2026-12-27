// What stands round Stremio's page in its tests (plan 6G-4): the person's add-ons
// on the shelf and in the runtime, a catalog whose work changes both a moment
// later, as the app's store does, and Stremio's directory, which answers when the
// test says so. The page's controllers are the app's own.
//
// Every add-on is made up and its host ends in `.test`; each address holds a key
// ([StagedAddon.key]), and nothing of it may show anywhere.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart'
    show Fake, Finder, WidgetTester, find;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, RamClass;
import 'package:sky_data/sky_data.dart' show ExtensionIds, ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/features/extensions/application/stremio_page_controller.dart';
import 'package:skystream/features/extensions/application/stremio_page_state.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/presentation/stremio_page.dart';

import '../../../support/fake_extension_http.dart';
import 'hub_fakes.dart';
import 'hub_pump.dart' show hubStop;

/// The page's group, and what every stop on it starts with.
const String stremioGroup = 'settings-stremio';

/// The group of its tabs, whose stops end in the name of a `StremioTab`.
const String stremioTabs = 'settings-stremio-tabs';

/// An add-on called [name], at a host of its own, as a test puts it on the page
/// or into the directory.
final class StagedAddon {
  const StagedAddon(
    this.name, {
    this.on = true,
    this.checkedAt,
    this.fault,
    this.isRead = true,
    this.version = '1.0.0',
    this.description,
    this.resources = const ['catalog', 'meta'],
    this.catalogs = const [],
    this.types = const ['movie', 'series'],
    this.isConfigurable = false,
    this.needsSetup = false,
    this.id,
    this.at,
  });

  /// Cinemeta, at the app's own address.
  const StagedAddon.cinemeta({bool on = true})
    : this(
        'Cinemeta',
        on: on,
        id: 'com.linvo.cinemeta',
        at: StremioBuiltIns.cinemetaUrl,
      );

  /// OpenSubtitles v3, at the app's own address.
  const StagedAddon.openSubtitles()
    : this(
        'OpenSubtitles v3',
        resources: const ['subtitles'],
        id: 'org.stremio.opensubtitlesv3',
        at: StremioBuiltIns.openSubtitlesUrl,
      );

  final String name;
  final bool on;
  final DateTime? checkedAt;
  final CatalogFault? fault;

  /// Whether its manifest was ever read.
  final bool isRead;
  final String version;
  final String? description;
  final List<String> resources, types;

  /// The types of its catalogs, each called as its type.
  final List<String> catalogs;
  final bool isConfigurable, needsSetup;

  /// Its manifest's id, and its address; null for made-up ones after its name.
  final String? id, at;

  /// What a person's own address can hold.
  static const String key = 'k3y7q2m9x';

  String get host => '${name.toLowerCase().replaceAll(' ', '-')}.test';
  String get url => at ?? 'https://$host/$key/manifest.json';
  String get token => shelfTokenOf(url);

  /// Its row, and its entry in Discover.
  String get stop => '$stremioGroup.addon-$token';
  String get entryStop =>
      '$stremioGroup.found-${shelfTokenOf(ExtensionIds.stremio(url).key)}';

  Map<String, Object?> get _json => {
    'id': id ?? 'test.${name.toLowerCase().replaceAll(' ', '.')}',
    'name': name,
    'version': version,
    'description': ?description,
    'resources': resources,
    'types': types,
    'catalogs': [
      for (final type in catalogs) {'type': type, 'id': type, 'name': type},
    ],
    'behaviorHints': {
      'configurable': isConfigurable,
      'configurationRequired': needsSetup,
    },
  };

  StremioManifest get manifest => StremioManifest.parse(_json)!;

  /// It as a row shows it.
  ShelfItem get item => StremioCommunityAddon.of(registered).item;

  StagedAddon turned({required bool on}) => StagedAddon(
    name,
    on: on,
    checkedAt: checkedAt,
    fault: fault,
    isRead: isRead,
    version: version,
    description: description,
    resources: resources,
    catalogs: catalogs,
    types: types,
    isConfigurable: isConfigurable,
    needsSetup: needsSetup,
    id: id,
    at: at,
  );

  /// It on the shelf, at the place [position].
  ShelfRepository shelved(int position, {ShelfItem? item}) => ShelfRepository(
    token: token,
    url: url,
    kind: ExtensionRepository.addonKind,
    position: position,
    enabled: on,
    name: isRead ? name : null,
    host: at == null ? host : Uri.parse(url).host,
    checkedAt: checkedAt,
    fault: fault,
    items: isRead ? [item ?? this.item] : null,
  );

  StremioAddon get registered => StremioAddon(
    id: ExtensionIds.stremio(url),
    manifestUrl: url,
    manifest: isRead ? manifest : null,
    enabled: on,
  );
}

/// The directory with [addons] in it, as the app reads Stremio's own.
StremioDirectoryList directoryOf(List<StagedAddon> addons) =>
    StremioDirectoryList(
      parseStremioDirectory([
        for (final one in addons)
          {'transportUrl': one.url, 'manifest': one._json},
      ])!,
    );

/// [count] made-up add-ons, called `Addon 0000` and so on.
List<StagedAddon> manyAddons(int count, {String prefix = 'Addon'}) => [
  for (var i = 0; i < count; i++)
    StagedAddon(
      '$prefix ${'$i'.padLeft(4, '0')}',
      description: 'Films and series of the kind ${i % 7}.',
    ),
];

/// One question for the directory: the test ends it.
final class StagedAsk {
  StagedAsk._(this.scope, {required this.refresh});

  final CallScope scope;
  final bool refresh;
  final Completer<StremioDirectory> _answer = Completer();

  void answer(StremioDirectory directory) => _answer.complete(directory);
}

/// Stremio's page with everything round it in the test's hands.
final class StremioStage {
  /// A page with [addons], in their order; null for add-ons that nobody has read
  /// yet. With a [directory] each question for it is answered at once.
  StremioStage({List<StagedAddon>? addons = const [], this.directory})
    : hub = HubStage(system: ExtensionSystem.stremio) {
    hub.catalog
      ..onForgetAddon = _forget
      ..onAddAgain = ((addon, scope) => _addAgain(addon))
      ..onMove = _move
      ..onSetEnabled = ((id, on) async {
        await _worked();
        _later(() {
          final at = this.addons.indexWhere(
            (one) => ExtensionIds.stremio(one.url) == id,
          );
          this.addons[at] = this.addons[at].turned(on: on);
        });
      })
      ..onAdd = ((address, scope) => _add(address))
      ..onAddListed = ((address, scope) => _add(address, mayReplace: false));
    if (addons != null) put(addons);
  }

  final HubStage hub;

  /// The person's add-ons, in their order.
  List<StagedAddon> addons = [];

  /// What may be added, by its address: what the directory lists, and what a test
  /// has beside it.
  final List<StagedAddon> known = [];

  /// Holds each work until the test lets it go; [error] ends it in that.
  Completer<void>? hold;
  CatalogError? error;

  /// Each move that the store was asked for, in order: which, and by how many.
  final List<(String name, int by)> moves = [];

  /// The addresses that were removed and given back, in order.
  final List<String> forgotten = [], givenBack = [];

  StremioDirectory? directory;

  /// Every question for the directory, in order.
  final List<StagedAsk> asks = [];

  StremioRuntime runtime = _made();

  static StremioRuntime _made() => StremioRuntime(
    scheduler: LaneScheduler(
      limits: const LaneLimits(js: 1, cloudstream: 1, http: 2),
    ),
    http: FakeExtensionHttp(),
    clearance: _NoClearance(),
    ramClass: RamClass.high,
  );

  /// The runtime is built anew, as when the device's memory is known: what the
  /// old one was asked ends unanswered.
  void renew(ProviderContainer container) {
    runtime = _made()..setAddons([for (final one in addons) one.registered]);
    for (final ask in asks) {
      if (ask._answer.isCompleted) continue;
      ask._answer.completeError(
        ExtensionCancelled(ExtensionIds.stremio('made up')),
      );
    }
    container.invalidate(stremioRuntimeProvider);
  }

  final Map<String, ShelfItem> _items = {};
  final Map<ForgottenAddon, ({String url, int at})> _gone = Map.identity();

  /// Puts [now] on the shelf, and tells the runtime.
  void put(List<StagedAddon> now) {
    addons = [...now];
    hub.shelve(
      ShelfView(
        installed: const [],
        repositories: [
          for (final (at, one) in now.indexed)
            // The shelf keeps what it has read, as the app's does.
            one.shelved(
              at,
              item: one.isRead
                  ? _items['${one.url} ${one._json}'] ??= one.item
                  : null,
            ),
        ],
      ),
    );
    runtime.setAddons([for (final one in now) one.registered]);
  }

  Future<void> _worked() async {
    await hold?.future;
    if (error case final error?) throw error;
  }

  /// How long after a work the shelf and the runtime hear of it; null for right
  /// after it.
  Duration? tells;

  /// Does [change], and tells of it a moment later.
  void _later(void Function() change) {
    change();
    switch (tells) {
      case final wait?:
        Timer(wait, () => put(addons));
      case null:
        scheduleMicrotask(() => put(addons));
    }
  }

  /// Puts [one] at the place [at], and gives whether another setup of the same
  /// add-on went for it, as the app's store does (6G-R9).
  bool _takes(StagedAddon one, {required int at}) {
    final other = addons.indexWhere((it) => it._json['id'] == one._json['id']);
    _later(() {
      if (other < 0) {
        addons.insert(at.clamp(0, addons.length), one);
      } else {
        forgotten.add(addons[other].url);
        addons[other] = one;
      }
    });
    return other >= 0;
  }

  Future<ForgottenAddon?> _forget(String url) async {
    await _worked();
    final at = addons.indexWhere((one) => one.url == url);
    if (at < 0) return null;
    forgotten.add(url);
    known.add(addons[at]);
    _later(() => addons.removeAt(at));
    final addon = ForgottenAddon.of(
      ExtensionRepository(
        system: ExtensionSystem.stremio,
        url: url,
        kind: ExtensionRepository.addonKind,
        state: ExtensionRepository.activeState,
        position: at,
        enabled: true,
        addedAt: DateTime.utc(2026),
      ),
    );
    _gone[addon] = (url: url, at: at);
    return addon;
  }

  Future<CatalogRepositoryView> _addAgain(ForgottenAddon addon) async {
    await _worked();
    final (:url, :at) = _gone[addon]!;
    givenBack.add(url);
    final one = known.firstWhere((one) => one.url == url);
    return _viewOf(one, replaced: _takes(one, at: at));
  }

  Future<CatalogRepositoryView> _add(
    String address, {
    bool mayReplace = true,
  }) async {
    await _worked();
    final one = known.firstWhere(
      (one) => one.url == address,
      orElse: () => throw CatalogNotARepository(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        host: Uri.parse(address).host,
      ),
    );
    final there = addons
        .where(
          (it) =>
              it.url == one.url ||
              (!mayReplace && it._json['id'] == one._json['id']),
        )
        .firstOrNull;
    if (there != null) {
      throw CatalogAlreadyAdded(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        url: there.url,
        name: there.name,
      );
    }
    return _viewOf(one, replaced: _takes(one, at: addons.length));
  }

  CatalogRepositoryView _viewOf(StagedAddon one, {required bool replaced}) =>
      CatalogRepositoryView(
        url: one.url,
        kind: ExtensionRepository.addonKind,
        position: addons.length,
        enabled: true,
        name: one.name,
        needsSetup: one.needsSetup,
        replaced: replaced,
        onlyBrowses: one.manifest.onlyBrowses,
      );

  Future<({int place, int of})?> _move(String url, int by) async {
    moves.add((addons.firstWhere((one) => one.url == url).name, by));
    await _worked();
    final from = addons.indexWhere((one) => one.url == url);
    if (from < 0) return null;
    final to = (from + by).clamp(0, addons.length - 1);
    _later(() => addons.insert(to, addons.removeAt(from)));
    return (place: to + 1, of: addons.length);
  }

  /// Lists [listed] in the directory, each of which can be added.
  void lists(List<StagedAddon> listed) {
    known.addAll(listed);
    directory = directoryOf(listed);
  }

  /// The overrides beside [HubStage.overrides].
  List<Override> get more => [
    stremioRuntimeProvider.overrideWith((ref) {
      final one = runtime;
      ref.onDispose(one.close);
      return one;
    }),
    stremioPageControllerProvider.overrideWith(() => _StagedPage(this)),
    debridStandingProvider.overrideWith(_Debrid.new),
  ];

  /// Debrid stands otherwise from now on, as a play finds out.
  void debridTurns(ProviderContainer container, DebridStanding standing) =>
      (container.read(debridStandingProvider.notifier) as _Debrid).say(
        standing,
      );

  Future<StremioDirectory> _load(CallScope scope, {required bool refresh}) {
    final ask = StagedAsk._(scope, refresh: refresh);
    asks.add(ask);
    if (directory case final directory?) ask.answer(directory);
    return Future.any([
      ask._answer.future,
      scope.whenCancelled.then(
        (_) => throw ExtensionCancelled(ExtensionIds.stremio('made up')),
      ),
    ]);
  }
}

/// The page's own controller, whose directory the stage gives.
class _StagedPage extends StremioPageController {
  _StagedPage(this._stage);

  final StremioStage _stage;

  @override
  Future<StremioDirectory> load(CallScope scope, {required bool refresh}) =>
      _stage._load(scope, refresh: refresh);
}

class _Debrid extends DebridStandingNotifier {
  @override
  DebridStanding build() => const DebridOff();

  void say(DebridStanding standing) => state = standing;
}

final class _NoClearance extends Fake implements ClearanceAccess {}

/// The controller and the state of the page on the screen.
StremioPageController stremioPageOf(WidgetTester tester) =>
    stremioContainerOf(tester).read(stremioPageControllerProvider.notifier);
StremioPageState stremioStateOf(WidgetTester tester) =>
    stremioContainerOf(tester).read(stremioPageControllerProvider);
StremioRows stremioRowsOf(WidgetTester tester) => stremioStateOf(tester).rows;

ProviderContainer stremioContainerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(StremioPage)));

/// The row of [addon], the person's, its switch, and its button.
Finder addonRow(StagedAddon addon) => hubStop(addon.stop);
Finder addonSwitch(StagedAddon addon) => hubStop('${addon.stop}.toggle');
Finder addonControl(StagedAddon addon) => hubStop('${addon.stop}.control');

/// The row of [addon] in Discover, and its control.
Finder entryRow(StagedAddon addon) => hubStop(addon.entryStop);
Finder entryControl(StagedAddon addon) => hubStop('${addon.entryStop}.control');

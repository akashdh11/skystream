// What the tests of the Stremio add-ons' catalogs share (plan 3S, Task 3S-8):
// made-up add-ons, each at an address that holds a made-up key; the
// extensions' HTTP port faked for their catalogs, which answers, holds, fails
// and is cancelled by catalog; and a container with a real Stremio runtime
// over it and a searchable-providers view the test gives.
//
// What a test reads of a request is its add-on's host and its catalog, never
// its address, so nothing printed holds the key.
import 'dart:async';
import 'dart:convert' show jsonEncode, utf8;
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

/// The made-up key every add-on's address holds.
const kMadeUpAddonKey = 'made-up-addon-k3y';

/// The manifest's address of the add-on at [host].
String addonAddress(String host) =>
    'https://$host/$kMadeUpAddonKey/manifest.json';

/// The ref of the add-on at [host].
String addonRefAt(String host) =>
    stremioAddonRef(ExtensionIds.stremio(addonAddress(host)));

/// The add-on at [host], named [name] (else its host), that serves
/// [resources] with [catalogs] ([catalogOf]).
StremioAddon addonAt(
  String host, {
  String? name,
  String version = '1.0.0',
  String description = '',
  String? logo,
  List<Object?> resources = const ['catalog'],
  List<Map<String, Object?>> catalogs = const [],
  bool enabled = true,
}) => StremioAddon(
  id: ExtensionIds.stremio(addonAddress(host)),
  manifestUrl: StremioAddress.normalize(addonAddress(host)),
  manifest: StremioManifest.parse({
    'id': 'test.$host',
    'name': name ?? host,
    'version': version,
    'description': description,
    'logo': ?logo,
    'types': ['movie', 'series'],
    'resources': resources,
    'catalogs': catalogs,
  }),
  enabled: enabled,
);

/// A catalog of a manifest: `type/id`, named [name] (else its id), with the
/// genres it lists and the extras it takes besides.
Map<String, Object?> catalogOf(
  String type,
  String id, {
  String? name,
  List<String> genres = const [],
  List<Map<String, Object?>> extra = const [],
}) => {
  'type': type,
  'id': id,
  'name': name ?? id,
  'extra': [
    if (genres.isNotEmpty) {'name': 'genre', 'options': genres},
    ...extra,
  ],
};

/// A catalog's entry as an add-on sends it: the film [id], named for it, with
/// [fields] over that.
Map<String, Object?> entryOf(String id, [Map<String, Object?>? fields]) => {
  'id': id,
  'type': 'movie',
  'name': 'Made-up $id',
  ...?fields,
};

/// A catalog's entries: [count] films, `<prefix>1` on, each with a poster and
/// a background.
List<Map<String, Object?>> entriesOf(int count, {String prefix = 'tt'}) => [
  for (var at = 1; at <= count; at++)
    entryOf('$prefix$at', {
      'poster': 'https://img.test/$prefix$at.jpg',
      'background': 'https://img.test/$prefix$at-wide.jpg',
    }),
];

/// One request a catalog was asked.
final class CatalogAsk {
  CatalogAsk._(this.catalog, this._scope);

  /// The add-on's host and the catalog, with what was asked besides:
  /// `a.test movie/top`, or `a.test movie/top skip=100`.
  final String catalog;

  final CallScope _scope;
  final _answer = Completer<Object>();

  /// Whether its call was cancelled.
  bool get cancelled => _scope.isCancelled;

  /// Whether it still waits: neither answered nor cancelled.
  bool get waiting => !_answer.isCompleted && !cancelled;

  /// Answers it [entries], when its catalog holds its requests.
  void answer(List<Map<String, Object?>> entries) => _answer.complete(entries);

  /// Fails it, when its catalog holds its requests: the network is out.
  void fail() => _answer.complete(const _Offline());

  /// Has it want a bot check passed, when its catalog holds its requests.
  void wantCheck() => _answer.complete(const _Refused(403, check: true));
}

/// The network is out.
final class _Offline {
  const _Offline();
}

/// Answers with [status], and a bot check's header while [check].
final class _Refused {
  const _Refused(this.status, {this.check = false});

  final int status;
  final bool check;
}

/// Holds each request until the test answers it.
final class _Held {
  const _Held();
}

/// The extensions' HTTP port, faked for the add-ons' catalogs: each answers
/// what the test gave it, by its host and catalog as [CatalogAsk.catalog]
/// names them, and 404, so nothing, until then. A cancelled request ends as
/// the app's port ends one.
final class FakeCatalogHttp implements ExtensionHttp {
  final _answers = <String, Object>{};

  /// Every request sent, in order.
  final asks = <CatalogAsk>[];

  /// What each request asked, in order.
  List<String> get asked => [for (final ask in asks) ask.catalog];

  /// The last request [catalog] was sent.
  CatalogAsk last(String catalog) =>
      asks.lastWhere((ask) => ask.catalog == catalog);

  /// How many requests [catalog] was sent.
  int count(String catalog) =>
      asks.where((ask) => ask.catalog == catalog).length;

  /// [catalog] answers [entries] from now on.
  void give(String catalog, List<Map<String, Object?>> entries) =>
      _answers[catalog] = entries;

  /// [catalog] fails from now on: the network is out.
  void fail(String catalog) => _answers[catalog] = const _Offline();

  /// [catalog] answers [status] from now on.
  void refuse(String catalog, int status) =>
      _answers[catalog] = _Refused(status);

  /// [catalog]'s host wants a bot check passed from now on.
  void wantCheck(String catalog) =>
      _answers[catalog] = const _Refused(403, check: true);

  /// [catalog] holds each request from now on, until [CatalogAsk.answer],
  /// [CatalogAsk.fail] or [CatalogAsk.wantCheck].
  void hold(String catalog) => _answers[catalog] = const _Held();

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final ask = CatalogAsk._(_nameOf(request.url), scope);
    asks.add(ask);
    var answer = _answers[ask.catalog] ?? const _Refused(404);
    if (answer is _Held) {
      final watch = CallScope(parent: scope);
      try {
        final released = await Future.any<Object?>([
          ask._answer.future,
          watch.whenCancelled.then((_) => null),
        ]);
        if (released == null) {
          throw const ExtensionHttpException('the request was cancelled');
        }
        answer = released;
      } finally {
        watch.detach();
      }
    }
    switch (answer) {
      case _Offline():
        throw const ExtensionHttpException('no network');
      case _Refused(:final status, :final check):
        return _response(request.url, status, '', {
          if (check) 'cf-mitigated': const ['challenge'],
        });
      default:
        return _response(
          request.url,
          200,
          jsonEncode({'metas': answer}),
          const {
            'content-type': ['application/json; charset=utf-8'],
          },
        );
    }
  }

  static ExtensionHttpResponse _response(
    Uri url,
    int status,
    String body,
    Map<String, List<String>> headers,
  ) {
    final bytes = Uint8List.fromList(utf8.encode(body));
    return ExtensionHttpResponse(
      statusCode: status,
      headers: headers,
      finalUrl: url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes.length > kExtensionHttpHeadBytes
          ? Uint8List.sublistView(bytes, 0, kExtensionHttpHeadBytes)
          : bytes,
    );
  }

  /// The host and the catalog [url] asks, its key left out.
  static String _nameOf(Uri url) {
    // /<key>/catalog/<type>/<id>[/<extras>].json
    final parts = url.pathSegments.skip(2).toList();
    parts.last = parts.last.replaceFirst(RegExp(r'\.json$'), '');
    return [url.host, parts.take(2).join('/'), ...parts.skip(2)].join(' ');
  }
}

/// A phone of 4 GB.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A container whose Stremio runtime is a real one over [http], or over the
/// port the test gives, with its `http` lane at 4 calls at once, as a weak
/// device's is, and whose searchable-providers view is the one the test gives
/// ([view]).
final class CatalogRig {
  /// With [addons] registered; and the view, unless the test says
  /// [viewKnown] is false, known and with nothing pending.
  CatalogRig({
    List<StremioAddon> addons = const [],
    this._port,
    bool viewKnown = true,
    List<Override> overrides = const [],
  }) : _view = viewKnown ? const SearchableProviders([]) : null,
       _overrides = overrides {
    addTearDown(container.dispose);
    if (addons.isNotEmpty) register(addons);
  }

  final http = FakeCatalogHttp();

  final ExtensionHttp? _port;
  final List<Override> _overrides;
  SearchableProviders? _view;
  StreamController<SearchableProviders>? _views;

  late final ProviderContainer container = ProviderContainer(
    // A provider that fails is not asked again a while later.
    retry: (_, _) => null,
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      extensionSchedulerProvider.overrideWith((ref) {
        final scheduler = LaneScheduler(
          limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
        );
        ref.onDispose(scheduler.close);
        return scheduler;
      }),
      stremioRuntimeProvider.overrideWith((ref) {
        final runtime = StremioRuntime(
          scheduler: ref.read(extensionSchedulerProvider),
          http: _port ?? http,
          clearance: const AppClearanceAccess(),
          ramClass: _phone.ramClass,
          // Its kept answers grow old by the test's clock (`withClock`).
          clock: Clock(() => clock.now()),
        );
        ref.onDispose(runtime.close);
        return runtime;
      }),
      searchableProvidersProvider.overrideWith((ref) {
        // As the app's own, made again over a runtime that is built again.
        ref.watch(stremioRuntimeProvider);
        final views = _views = StreamController<SearchableProviders>();
        ref.onDispose(views.close);
        if (_view case final view?) views.add(view);
        return views.stream;
      }),
      ..._overrides,
    ],
  );

  /// The runtime, as the app's provider gives it now.
  StremioRuntime get runtime => container.read(stremioRuntimeProvider);

  /// Hands the runtime [addons], as start-up's join does.
  void register(List<StremioAddon> addons) => runtime.setAddons(addons);

  /// The view from now on: known, the add-ons at [pending] still registering.
  void view({List<String> pending = const []}) {
    final view = _view = SearchableProviders([
      for (final host in pending)
        SearchableProvider(
          id: 'stremio:${addonRefAt(host)}',
          system: ExtensionSystem.stremio,
          plugin: ExtensionIds.stremio(addonAddress(host)),
          name: host,
          state: SearchableState.pending,
        ),
    ], stremioPending: pending.isNotEmpty);
    final views = _views;
    if (views != null && !views.isClosed) views.add(view);
  }

  /// Fails the view's read.
  void failView() => _views?.addError(StateError('no rows'));
}

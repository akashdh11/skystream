/// What the CloudStream integration tests share: starting the app, waiting on the screen,
/// moving between screens, screenshots, and setting CloudStream up. The player's device suites share its waits on
/// the extension runtime and its CloudStream lookups too (plan 2I, Ruling 2I-35).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds, PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, CloudStreamProvider, RegistryChanges, cloudStreamRepositoryAddress;
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:skystream/app/bootstrap/bootstrap.dart' show BootstrapDeps, bootstrap;
import 'package:skystream/app/diagnostics/diagnostics_directory.dart' show diagnosticsDirectory;
import 'package:skystream/app/diagnostics/safe_start.dart' show SafeStart;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, extensionPluginStoreProvider, preferencesProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show catalogShortcodesProvider, cloudStreamCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart' show cloudStreamRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show dohResolverProvider;
import 'package:skystream/features/player/data/registry/base_provider.dart' show SkyStreamProvider;
import 'package:skystream/features/player/data/registry/extension_manager.dart' show extensionManagerProvider;
import 'package:skystream/main.dart' as app;

import '../support/plain_app.dart' show withPlainOrigins;
import '../support/test_undo.dart';
import 'frame_watch.dart';

/// These tests reach real repositories and sites, and install extensions, so they only run when
/// asked to, with `--dart-define=CS3_E2E=true`. CI's smoke runs leave this folder out as well.
const cloudStreamTests = bool.fromEnvironment('CS3_E2E');

/// Why the tests skip when not asked for.
const String? skipReason = cloudStreamTests ? null : 'CloudStream end-to-end tests run with --dart-define=CS3_E2E=true';

/// CloudStream's official repository.
const englishRepository = 'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json';

/// Starts the app, runs [body] with its provider container, and puts back the error widget
/// SkyStream's main() installs: the test framework checks it was, failure or not.
///
/// Each start begins at a safe-start count of 0, as after a launch that finished starting: the app's own counter on
/// the folder bootstrap counts in writes it (`SafeStart.markStartupComplete` on `diagnosticsDirectory()`, whose
/// support folder is bootstrap's, `getApplicationSupportDirectory`), before this start's own counter exists. Every
/// start here is the harness's, in one process, and none of them crashed, so a row's start must not count against the
/// next (plan 2I, Ruling 2I-50). Without it a row that ends before its app's first idle, as a quick row ends before
/// the 20 s cap, counts as a failed start, and the start after two of them leaves extensions out: the exit's iOS QoE
/// found nothing registered for the smoke's local sources after the warm-up and start-hls-8M. A real crash loop still
/// shows in the app's own log.
///
/// CloudStream's catalog fetches over https alone. The origins (`host:port`) in [plain] it reaches over http
/// ([withPlainOrigins]); the set is read at each request, so [body] may add a server's once it is up.
Future<void> withApp(
  WidgetTester tester,
  Future<void> Function(ProviderContainer container) body, {
  Set<String>? plain,
}) async {
  final errorWidgetBuilder = ErrorWidget.builder;
  keepFramesComing();
  await runAsyncOrThrow(tester, () async => SafeStart(await diagnosticsDirectory()).markStartupComplete());
  try {
    if (plain == null) {
      app.main();
    } else {
      // The root is bootstrap()'s ProviderScope with one more override.
      // ignore: riverpod_lint/missing_provider_scope
      unawaited(bootstrap(BootstrapDeps(run: (root) => runApp(withPlainOrigins(root, plain)))));
    }
    await waitFor(tester, find.byType(Scaffold), timeout: const Duration(minutes: 3));
    await body(ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)));
  } finally {
    ErrorWidget.builder = errorWidgetBuilder;
  }
}

/// Keeps the app's frames coming while this test process runs, and says in the log when they stop
/// anyway (see [FrameWatch]). Every pump waits for a frame, and on a Mac frames stopped while the
/// display slept, so on macOS the display stays awake while the app runs. The iOS simulator's app
/// can't keep the Mac's display awake: run its tests under `caffeinate -di`.
void keepFramesComing() {
  if (_keepingFrames) return;
  _keepingFrames = true;
  if (Platform.isMacOS) {
    unawaited(
      Process.start(
        '/usr/bin/caffeinate',
        ['-di', '-w', '$pid'],
        mode: ProcessStartMode.detached,
      ).then((_) {}, onError: (Object e) => _say('CS3-AWAKE not kept, the display may sleep: $e')),
    );
  }
  // In the root zone: the watch outlives the test that started it.
  Zone.root.run(() => Timer.periodic(const Duration(seconds: 5), (_) => _say(_frames.check(asked: _pumping))));
}

var _keepingFrames = false;
final _frames = FrameWatch(DateTime.now);
var _pumping = false;

/// [WidgetTester.pump], watched by [keepFramesComing].
Future<void> _pump(WidgetTester tester, Duration duration) async {
  keepFramesComing();
  _pumping = true;
  try {
    await tester.pump(duration);
  } finally {
    _pumping = false;
    _say(_frames.frame());
  }
}

/// Prints [line], if there is one: the frame watch's lines belong in the test's log.
void _say(String? line) {
  // ignore: avoid_print
  if (line != null) print(line);
}

/// Pumps frames for [duration] of real time: the app does real network and engine work. Each pump
/// waits [step] for its frame: shorter, to see a change sooner.
Future<void> pumpFor(
  WidgetTester tester,
  Duration duration, {
  Duration step = const Duration(milliseconds: 200),
}) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await _pump(tester, step);
  }
}

/// [future]'s value, with frames pumped until it completes. The window must keep drawing: Linux's
/// runner shows it only after a frame, and its hidden pages take input only once it shows.
Future<T> whilePumping<T>(WidgetTester tester, Future<T> future) async {
  var done = false;
  future.whenComplete(() => done = true).ignore();
  while (!done) {
    await _pump(tester, const Duration(milliseconds: 100));
  }
  return future;
}

/// [body], while the app asks the DNS over HTTPS service at [address] for names; [body] can turn that off and on
/// again. Afterwards the app is set as it was.
Future<T> withDnsService<T>(
  WidgetTester tester,
  ProviderContainer container,
  String address,
  Future<T> Function(void Function({required bool on}) use) body,
) async {
  final resolver = container.read(dohResolverProvider);
  await whilePumping(tester, resolver.ready);
  final before = resolver.settings;
  void use({required bool on}) => resolver.apply(
    on
        ? DohSettings(enabled: true, provider: DohProvider.custom, customUrl: address)
        : const DohSettings(),
  );
  use(on: true);
  try {
    return await body(use);
  } finally {
    resolver.apply(before);
  }
}

/// Pumps until [done], or fails with what was on screen instead.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  required String what,
  Duration timeout = const Duration(minutes: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await _pump(tester, const Duration(milliseconds: 250));
    if (done()) return;
  }
  final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().take(60).join(' | ');
  throw TestFailure('Timed out waiting for $what. On screen: $texts');
}

/// Whether a Back would still reach the page that [finder]'s first widget is on, or a panel or dialog over it:
/// that page's route is still on its navigator, not popped (`Route.isActive`). A page whose route has popped stays
/// in the tree while it animates out, and a Back sent then reaches the page under it; at the shell's root, that Back
/// leaves the app (plan 2A). False when nothing is found; true for a widget that is on no route.
bool routeTakesBack(Finder finder) {
  final found = finder.evaluate();
  if (found.isEmpty) return false;
  return ModalRoute.of(found.first)?.isActive ?? true;
}

/// [finder] is described, not printed: printing a finder lists its last results, and for one kept across tests
/// those can be a previous app's unmounted elements, which throw (P1 Part 4's TV run).
Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(minutes: 2)}) =>
    pumpUntil(tester, () => finder.evaluate().isNotEmpty, what: finder.describeMatch(Plurality.many), timeout: timeout);

/// Scrolls the first scrollable until [finder] is built and visible: lists build lazily.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    if (find.byType(Scrollable).evaluate().isEmpty) break;
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await _pump(tester, const Duration(milliseconds: 200));
  }
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 200));
}

/// Goes to [location]. A snackbar still showing while routes change trips a debug-only Hero
/// assertion, so they go first.
void go(WidgetTester tester, String location) {
  for (final messenger in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    messenger.clearSnackBars();
  }
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
}

/// Types [text] into the field [finder] finds. In a profile build the simulated keyboard may not
/// reach the field, so its controller gets the text then.
Future<void> typeInto(WidgetTester tester, Finder finder, String text) async {
  await tester.enterText(finder, text);
  await tester.pump();
  final field = tester.widget<TextField>(finder);
  if (field.controller != null && field.controller!.text != text) {
    field.controller!.text = text;
    await tester.pump();
  }
}

/// The text of the snackbars on screen.
String snackBarText(WidgetTester tester) => [
  for (final bar in tester.widgetList<SnackBar>(find.byType(SnackBar)))
    if (bar.content case final Text text) text.data ?? '',
].join(' | ');

/// Renders what is on screen (or the route holding [of], such as a dialog) to a PNG in the
/// temporary directory, without screen-recording permissions, and returns its path.
Future<String> screenshot(WidgetTester tester, String name, {Finder? of}) async {
  await tester.pump();
  final candidates = of == null
      ? tester.renderObjectList<RenderRepaintBoundary>(find.byType(RepaintBoundary)).toList()
      : tester
            .renderObjectList<RenderRepaintBoundary>(find.ancestor(of: of.first, matching: find.byType(RepaintBoundary)))
            .toList()
            .reversed
            .toList();
  // The page's boundary is the first one with a layer of its own; debugLayer exists only in debug
  // builds, so in profile builds the candidates are tried in turn.
  ui.Image? image;
  Object? failure;
  for (final boundary in candidates.where((b) => b.size.width > 300)) {
    if (kDebugMode && boundary.debugLayer == null) continue;
    try {
      image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
      if (image != null) break;
    } catch (e) {
      failure = e;
    }
  }
  if (image == null) throw StateError('nothing on screen to capture: $failure');
  final bytes = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final file = File('${(await getTemporaryDirectory()).path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

/// Makes sure [internalName] from [repository] is installed, through CloudStream's catalog rather than its screen,
/// and served: it waits ([untilServed]) up to 2 minutes for the runtime to list the plugin's providers, which a fresh
/// install's first load learns. It fails at once, naming the switch, while CloudStream is switched off, or the plugin
/// is, installed or not (an uninstall keeps its switch): the runtime never serves it then. Returns what this added, for
/// [CloudStreamChanges.undo]. A failure takes back what was added before it, then throws.
Future<CloudStreamChanges> ensureInstalled(
  WidgetTester tester,
  ProviderContainer container, {
  String repository = englishRepository,
  required String internalName,
}) async {
  _expectCloudStreamOn(container);
  final changes = await CloudStreamChanges.note(tester, container);
  try {
    await runAsyncOrThrow(tester, () async {
      final catalog = container.read(cloudStreamCatalogProvider);
      final (:address, :plugin) = await _cloudStreamPluginOf(container, repository, internalName);
      final view =
          (await catalog.repositories()).where((r) => r.url == address).firstOrNull ??
          await catalog.addRepository(repository, scope: CallScope());
      final package = view.packages.where((p) => p.id == plugin).firstOrNull;
      if (package == null) throw StateError('$internalName is not in ${view.name ?? 'the repository'}');
      // CloudStream's join registers the plugins switched on alone. The switch is the plugin row's, installed or not:
      // an uninstall keeps it, so a plugin the device uninstalled while it was off would come back off (Ruling 2I-37).
      if (!package.enabled) throw StateError('$internalName is switched off, so CloudStream never serves it');
      if (package.installedVersion == null) await catalog.install(plugin, repositoryUrl: view.url, scope: CallScope());
      final runtime = container.read(cloudStreamRuntimeProvider);
      await untilServed(
        runtime,
        () => runtime.providers().where((p) => p.plugin == plugin).firstOrNull,
        what: '$internalName to be served',
        within: const Duration(minutes: 2),
      );
    });
  } on Object {
    await changes.undo(tester, container);
    rethrow;
  }
  return changes;
}

/// CloudStream's plugin [internalName] from [repository], once served ([ensureInstalled]), as the device suites ask
/// it: the runtime's first provider of it, which searches and loads, and the registry's entry under that provider's
/// id, which gives the links as the player asks for them ([registryEntryOf]). It fails at once, naming the switch,
/// while CloudStream is switched off: the registry lists none of its providers then.
Future<({CloudStreamProvider provider, SkyStreamProvider entry})> servedCloudStream(
  ProviderContainer container, {
  String repository = englishRepository,
  required String internalName,
}) async {
  _expectCloudStreamOn(container);
  final (address: _, :plugin) = await _cloudStreamPluginOf(container, repository, internalName);
  final provider = container.read(cloudStreamRuntimeProvider).providers().where((p) => p.plugin == plugin).firstOrNull;
  if (provider == null) throw StateError('$internalName serves no provider');
  return (provider: provider, entry: registryEntryOf(container, provider.id));
}

/// The provider the player's registry lists under [stamp]: the one the player asks for the links of a title that
/// carries it, a SkyStream plugin's package or `<package>::<sub-provider id>`, or a CloudStream provider's id.
SkyStreamProvider registryEntryOf(ProviderContainer container, String stamp) {
  final entry = container
      .read(extensionManagerProvider.notifier)
      .getAllProviders()
      .where((p) => p.packageName == stamp)
      .firstOrNull;
  if (entry == null) throw StateError('the registry lists no $stamp');
  return entry;
}

/// What [served] finds once [runtime] serves it: asked as soon as the wait listens, then at each change of the
/// runtime's registry, for up to [within].
///
/// It subscribes to the runtime's `registryChanged` itself, as `RegistryChanges` asks of a reader (Ruling 2J-23, B2):
/// every event is the same, so a provider of it would tell once, and Riverpod 3 pauses a stream provider that nothing
/// listens to, so a wait that polled one with a read would never move. A [served] that throws, or a runtime that
/// closes meanwhile, as one built again does, ends the wait with that failure, as its bound ends it with one that
/// names [what] it waited for.
Future<T> untilServed<T extends Object>(
  RegistryChanges runtime,
  T? Function() served, {
  required String what,
  Duration within = const Duration(seconds: 30),
}) async {
  final found = Completer<T>();
  void look() {
    if (found.isCompleted) return;
    try {
      if (served() case final T value) found.complete(value);
    } on Object catch (error, stack) {
      found.completeError(error, stack);
    }
  }

  final changes = runtime.registryChanged.listen(
    (_) => look(),
    onDone: () {
      if (!found.isCompleted) found.completeError(StateError('the runtime closed before $what'));
    },
  );
  try {
    look();
    return await found.future.timeout(
      within,
      onTimeout: () => throw TimeoutException('$what took over ${within.inSeconds} s'),
    );
  } finally {
    await changes.cancel();
  }
}

/// [body]'s value, run as real async work ([WidgetTester.runAsync]), as the device suites run such work. What [body]
/// throws is thrown here, with its stack: runAsync alone would report it and give null.
Future<T> runAsyncOrThrow<T>(WidgetTester tester, Future<T> Function() body) async {
  late final T value;
  (Object, StackTrace)? failure;
  await tester.runAsync(() async {
    try {
      value = await body();
    } on Object catch (error, stack) {
      failure = (error, stack);
    }
  });
  if (failure case (final error, final stack)) Error.throwWithStackTrace(error, stack);
  return value;
}

/// The CloudStream plugin [internalName] of the repository at [repository], named as CloudStream's catalog names it:
/// the address the catalog stores for the repository ([cloudStreamRepositoryAddress], which looks a short code up),
/// and the plugin's id under that address.
Future<({String address, ExtensionId plugin})> _cloudStreamPluginOf(
  ProviderContainer container,
  String repository,
  String internalName,
) async {
  final address = await cloudStreamRepositoryAddress(
    repository,
    container.read(catalogShortcodesProvider),
    priority: CallPriority.onScreen,
    scope: CallScope(),
  );
  return (address: address, plugin: ExtensionIds.cloudStream(address, internalName));
}

/// Fails at once, naming the switch, while CloudStream is switched off (`PrefKeys.cloudStreamEnabled`): its catalog
/// installs nothing then, and the registry lists none of its providers.
void _expectCloudStreamOn(ProviderContainer container) {
  if (container.read(preferencesProvider).peek(PrefKeys.cloudStreamEnabled)) return;
  throw StateError(
    'CloudStream is switched off: its catalog installs nothing, and the registry lists none of its providers',
  );
}

/// CloudStream's active repositories, as its catalog lists them, and its plugin rows, as its store holds them, at one
/// moment, to put a device's own setup back after a test changed it.
class CloudStreamChanges {
  CloudStreamChanges._(this._repositories, this._rows, this._installed);

  /// The device's setup, once the data layer is ready: noted before the v2 import has written its rows, the setup
  /// looks empty, and [undo] would remove what the device had.
  static Future<CloudStreamChanges> note(WidgetTester tester, ProviderContainer container) =>
      runAsyncOrThrow(tester, () async {
        await container.read(dataReadyProvider.future);
        final repositories = {
          for (final repository in await container.read(cloudStreamCatalogProvider).repositories()) repository.url,
        };
        final rows = await container.read(extensionPluginStoreProvider).list(ExtensionSystem.cloudstream);
        return CloudStreamChanges._(
          repositories,
          {for (final row in rows) row.id},
          {
            for (final row in rows)
              if (row.installed) row.id,
          },
        );
      });

  final Set<String> _repositories;

  /// The plugin rows noted, and those of them installed then.
  final Set<ExtensionId> _rows;
  final Set<ExtensionId> _installed;

  bool hadRepository(String url) => _repositories.contains(url);

  /// Takes back what was added since [note] through [takeBack] (Rulings 2K-19 and 2K-33), leaving what the device had:
  /// - each plugin row written since, an install's or the seen row a first look writes for every plugin a repository
  ///   lists: its plugin uninstalled through CloudStream's catalog when installed, its files with it, then its row and
  ///   its failure rows deleted;
  /// - each plugin installed since over a row the device had: only uninstalled, its row kept;
  /// - then each repository added since: its row deleted with its listing.
  ///
  /// Each step is taken whatever came of the others, and the first failure is then reported.
  Future<void> undo(WidgetTester tester, ProviderContainer container) => tester.runAsync(() async {
    final catalog = container.read(cloudStreamCatalogProvider);
    final now = await catalog.repositories();
    final rows = await container.read(extensionPluginStoreProvider).list(ExtensionSystem.cloudstream);
    await takeBack(
      container,
      catalog,
      plugins: [
        for (final row in rows)
          if (!_rows.contains(row.id)) row.id,
      ],
      uninstallOnly: [
        for (final row in rows)
          if (row.installed && _rows.contains(row.id) && !_installed.contains(row.id)) row.id,
      ],
      repositories: [
        for (final repository in now)
          if (!_repositories.contains(repository.url)) repository.url,
      ],
    );
  });
}

/// [value] as JSON in ASCII alone, every other character escaped (`\uXXXX`). Windows writes a test's
/// output in its console's code page, which loses emoji and accents; escaped, a report line reads the
/// same on every platform.
String asciiJson(Object? value) => jsonEncode(value)
    .replaceAllMapped(RegExp(r'[^\x00-\x7f]'), (m) => '\\u${m[0]!.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}');

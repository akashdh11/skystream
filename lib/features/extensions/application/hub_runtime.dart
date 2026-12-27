import 'dart:async' show unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        ExtensionBlocked,
        ExtensionCancelled,
        ExtensionCrashed,
        ExtensionFailed,
        ExtensionFailure,
        ExtensionHttpFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionOutOfMemory,
        ExtensionPasswordUnread,
        ExtensionTimedOut,
        ExtensionTooLarge,
        NuvioCatalog,
        NuvioLeftOut,
        NuvioTestFailed,
        NuvioTestLinks,
        NuvioTestNone,
        NuvioTestOff,
        NuvioTestResult,
        SkyStreamRegistered,
        failureWordsLength,
        shelfText;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsMissingProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/features/extensions/domain/hub_facts.dart';

part 'hub_runtime.g.dart';

/// What an extension hub asks of its system beside its shelf and what every
/// catalog does (`ExtensionCatalog`). The hub's controller asks this and never
/// which system it is; a system that has no answer to something does nothing.
abstract interface class HubRuntime {
  /// SkyStream's extensions as they run, by which the source of a site's check is
  /// read back to its extension (`hubChecksOf`). Every other system's sources
  /// name theirs.
  List<SkyStreamRegistered> get registered;

  /// Loads [id], which didn't load, once more.
  Future<void> loadAgain(ExtensionId id);

  /// What is set in [id] is another now, though nobody saved it.
  void settingsChanged(ExtensionId id);

  /// Runs [id] once, and says what that gave (`HubSystem.tests`). It ends with
  /// [scope], as `ExtensionCancelled`; nothing else is thrown.
  Future<HubTest> test(ExtensionId id, {required CallScope scope});

  /// Switches all that the repository stored at [url] lists and this device can
  /// run on or off, in one write, and says how many that switched
  /// (`HubSystem.installs`).
  Future<int> setAllEnabled(bool enabled, {required String url});
}

/// The runtime of [system], as its hub asks it.
///
/// It reads the system's own at each question: that one can be built anew while
/// the app runs, and a page that asks nothing needs none.
@Riverpod(keepAlive: true)
HubRuntime hubRuntime(Ref ref, ExtensionSystem system) => switch (system) {
  ExtensionSystem.skystream => _SkyStream(ref),
  ExtensionSystem.nuvio => _Nuvio(ref),
  ExtensionSystem.cloudstream => _CloudStream(ref),
  ExtensionSystem.stremio => const _Nothing(),
};

/// Those of [system]'s extensions that are on and aren't run beside another one,
/// and the name of that one (`HubFacts.leftOut`).
@riverpod
Map<ExtensionId, String> hubLeftOut(Ref ref, ExtensionSystem system) {
  if (system != ExtensionSystem.nuvio) return const {};
  final runtime = ref.watch(nuvioRuntimeProvider);
  final changes = runtime.registryChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(() => unawaited(changes.cancel()));
  return {
    for (final scraper in runtime.scrapers)
      if (runtime.standingOf(scraper.id) case NuvioLeftOut(:final by))
        scraper.id: shelfText(by.name, max: 80) ?? by.scraperId,
  };
}

/// Those of [system]'s extensions whose saved password can't be read any more
/// (`HubFacts.passwordsMissing`).
@riverpod
Set<ExtensionId> hubPasswordsMissing(Ref ref, ExtensionSystem system) =>
    system == ExtensionSystem.nuvio
    ? ref.watch(nuvioPasswordsMissingProvider)
    : const {};

/// A system whose hub asks its runtime nothing.
class _Nothing implements HubRuntime {
  const _Nothing();

  @override
  List<SkyStreamRegistered> get registered => const [];

  @override
  Future<void> loadAgain(ExtensionId id) async {}

  @override
  void settingsChanged(ExtensionId id) {}

  @override
  Future<HubTest> test(ExtensionId id, {required CallScope scope}) async =>
      HubTestFailed(_unexpected);

  @override
  Future<int> setAllEnabled(bool enabled, {required String url}) async => 0;
}

final class _SkyStream extends _Nothing {
  const _SkyStream(this._ref);

  final Ref _ref;

  @override
  List<SkyStreamRegistered> get registered =>
      _ref.read(skyStreamRuntimeProvider).registered;

  @override
  Future<void> loadAgain(ExtensionId id) async {
    await _ref
        .read(skyStreamRuntimeProvider)
        .loadAgain(id.id, scope: CallScope());
  }

  @override
  void settingsChanged(ExtensionId id) =>
      _ref.read(skyStreamRuntimeProvider).preferencesChanged(id.id);
}

final class _CloudStream extends _Nothing {
  const _CloudStream(this._ref);

  final Ref _ref;

  @override
  Future<void> loadAgain(ExtensionId id) async {
    await _ref.read(cloudStreamRuntimeProvider).reloadAfresh(id);
  }
}

final class _Nuvio extends _Nothing {
  const _Nuvio(this._ref);

  final Ref _ref;

  @override
  Future<HubTest> test(ExtensionId id, {required CallScope scope}) async =>
      hubTestOf(await _ref.read(nuvioRuntimeProvider).test(id, scope: scope));

  @override
  Future<int> setAllEnabled(bool enabled, {required String url}) => _ref
      .read(extensionCatalogsProvider)
      .whereType<NuvioCatalog>()
      .single
      .setAllEnabled(enabled, url: url);
}

/// What the hub says of [result].
HubTest hubTestOf(NuvioTestResult result) => switch (result) {
  NuvioTestLinks(:final count, :final bestHeight) => HubTestGave(
    count,
    height: bestHeight,
  ),
  NuvioTestNone() => const HubTestNone(),
  NuvioTestFailed(failure: ExtensionPasswordUnread(:final missing)) =>
    HubTestLocked(isLost: missing),
  NuvioTestFailed(:final failure) => _failed(failure),
  NuvioTestOff(:final beside?) => HubTestBeside(
    shelfText(beside.name, max: 80) ?? beside.scraperId,
  ),
  // The system went off, or the scraper, as it was asked for.
  NuvioTestOff() => HubTestFailed(_unexpected),
};

/// Why a test failed, in the form every reason on the page has. The extension's
/// own words are a stranger's: cut to a line, and shown as such.
HubTest _failed(ExtensionFailure failure) {
  CatalogFault fault(CatalogFaultCode code, {String? host, int? number}) =>
      CatalogFault(
        kind: CatalogErrorKind.unexpected,
        code: code,
        host: host,
        number: number,
      );
  return switch (failure) {
    ExtensionCrashed() || ExtensionCancelled() => HubTestFailed(_unexpected),
    ExtensionTimedOut() => HubTestFailed(fault(CatalogFaultCode.timeout)),
    ExtensionBlocked(:final host) => HubTestFailed(
      fault(CatalogFaultCode.refused, host: host),
    ),
    ExtensionNetworkFailed(:final failedHost) => HubTestFailed(
      fault(CatalogFaultCode.noConnection, host: failedHost),
    ),
    ExtensionNeedsPerson(:final host) => HubTestFailed(
      fault(CatalogFaultCode.needsPerson, host: host),
    ),
    ExtensionHttpFailed(:final status, :final host) => HubTestFailed(
      fault(CatalogFaultCode.unexpected, host: host, number: status),
    ),
    ExtensionOutOfMemory() ||
    ExtensionTooLarge() => HubTestFailed(fault(CatalogFaultCode.memory)),
    // A sentence of ours, for the log: no page shows it as the extension's.
    ExtensionFailed(ownWords: null) => HubTestFailed(_unexpected),
    ExtensionFailed(:final ownWords?) => HubTestFailed(
      fault(CatalogFaultCode.loadFailed),
      words: shelfText(ownWords, max: failureWordsLength),
    ),
  };
}

final CatalogFault _unexpected = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.unexpected,
);

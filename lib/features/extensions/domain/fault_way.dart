import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogErrorKind, CatalogFault, CatalogFaultCode, mayWantSignIn;

/// What a person can do about a fault beside reading it (plan 6C, §6). What an
/// extension's own page offers besides, its switch and Remove, is that page's.
enum FaultWay {
  /// Nothing here helps: the address, or its owner's file, has to change.
  none,

  /// The same again may work.
  retry,

  /// Settings' Network page, whose switch "GitHub proxy" goes round a block.
  /// The same again may work too: where there is room for both, [retry] stands
  /// beside it.
  network,

  /// The site's own check, which a person passes.
  verify,

  /// The store's page of the device's browser engine, which is too old for the
  /// site's check. No fault says that, only the check itself (`HubCheck`).
  browser,

  /// The sign-in that the Wi-Fi wants.
  signIn,
}

/// [fault] as a page says it: that the Wi-Fi [wantsSignIn], while it does and may
/// be what lies behind it ([mayWantSignIn]).
CatalogFault faultNow(CatalogFault fault, {required bool wantsSignIn}) =>
    wantsSignIn && mayWantSignIn(fault) ? signInFault : fault;

/// That the Wi-Fi wants a sign-in, as a page's fault.
final CatalogFault signInFault = CatalogFault(
  kind: CatalogErrorKind.unreachable,
  code: CatalogFaultCode.signInWanted,
);

/// The way on from [fault], met on [system]'s page; [offerGithubProxy] as in
/// [namesGithubProxy].
///
/// A site's own check opens by its host. Where that isn't known, or holds a `…`
/// in a key's place, the way on is another check first, whose error knows it.
FaultWay faultWayOf(
  CatalogFault fault, {
  required ExtensionSystem system,
  bool offerGithubProxy = false,
}) {
  if (namesGithubProxy(fault, system: system, offered: offerGithubProxy)) {
    return FaultWay.network;
  }
  return switch (fault.code) {
    CatalogFaultCode.needsPerson => switch (fault.host) {
      final host? when !host.contains('…') => FaultWay.verify,
      _ => FaultWay.retry,
    },
    CatalogFaultCode.signInWanted => FaultWay.signIn,
    CatalogFaultCode.broken ||
    CatalogFaultCode.noHost ||
    CatalogFaultCode.noConnection ||
    CatalogFaultCode.timeout ||
    CatalogFaultCode.insecure ||
    CatalogFaultCode.rateLimited ||
    CatalogFaultCode.serverError ||
    CatalogFaultCode.badDownload ||
    CatalogFaultCode.noSpace ||
    CatalogFaultCode.filesMissing ||
    CatalogFaultCode.loadFailed ||
    // The device may have been short of it at that moment alone.
    CatalogFaultCode.memory ||
    CatalogFaultCode.unexpected => FaultWay.retry,
    CatalogFaultCode.empty ||
    CatalogFaultCode.badAddress ||
    CatalogFaultCode.unknownCode ||
    CatalogFaultCode.codeServiceBusy ||
    CatalogFaultCode.webPage ||
    CatalogFaultCode.notARepository ||
    // The Add form has the way to the other system's page (plan 6C-10).
    CatalogFaultCode.otherSystem ||
    CatalogFaultCode.changedKind ||
    CatalogFaultCode.emptyList ||
    CatalogFaultCode.tooMany ||
    CatalogFaultCode.notFound ||
    CatalogFaultCode.refused ||
    CatalogFaultCode.tooLarge ||
    CatalogFaultCode.noRoom ||
    CatalogFaultCode.wrongPlugin ||
    CatalogFaultCode.incompatible ||
    CatalogFaultCode.notListed ||
    CatalogFaultCode.nameClash ||
    CatalogFaultCode.reservedName ||
    CatalogFaultCode.systemOff ||
    CatalogFaultCode.hung => FaultWay.none,
    null => _ofKind(fault.kind),
  };
}

/// Whether [fault] is one that the switch "GitHub proxy" may go round, and the
/// switch is [offered], for it is off (6C-R5). Some providers block GitHub's
/// file server, and the switch has SkyStream's lists and extensions fetched from
/// another one. For github.com itself, and for the other systems, it changes
/// nothing.
bool namesGithubProxy(
  CatalogFault fault, {
  required ExtensionSystem system,
  required bool offered,
}) =>
    offered &&
    system == ExtensionSystem.skystream &&
    fault.host == githubFileServer &&
    switch (fault.code) {
      CatalogFaultCode.noHost ||
      CatalogFaultCode.noConnection ||
      CatalogFaultCode.timeout ||
      CatalogFaultCode.insecure => true,
      _ => false,
    };

/// The server GitHub keeps its files on, where most repositories live.
const String githubFileServer = 'raw.githubusercontent.com';

/// The way on from a failure that names its class alone: a check that an older
/// version stored, or an error that needs no more words.
FaultWay _ofKind(CatalogErrorKind? kind) => switch (kind) {
  CatalogErrorKind.unreachable ||
  // Which site it is was not kept: another check finds it again.
  CatalogErrorKind.needsPerson ||
  CatalogErrorKind.badArchive ||
  CatalogErrorKind.unexpected ||
  null => FaultWay.retry,
  CatalogErrorKind.notARepository ||
  CatalogErrorKind.tooLarge ||
  CatalogErrorKind.incompatible ||
  CatalogErrorKind.alreadyAdded ||
  CatalogErrorKind.systemOff ||
  CatalogErrorKind.notListed ||
  CatalogErrorKind.nameClash => FaultWay.none,
};

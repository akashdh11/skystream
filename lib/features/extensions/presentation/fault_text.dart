import 'package:flutter/widgets.dart' show TextDirection;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:intl/intl.dart' show Bidi, NumberFormat;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        failureWordsLength,
        loadFaultOf,
        shelfText;
import 'package:skystream/common/l10n/extension_system_name.dart'
    show extensionSystemName;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/core/utils/file_size_formatter.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show namesGithubProxy;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether the switch "GitHub proxy" is on. A page that shows a fault follows
/// it: while it is off, [faultTextOf] names it.
final ProviderListenable<bool> githubProxyOn = storedPrefProvider(
  PrefKeys.githubProxyEnabled,
);

/// What a person is told of [fault], met on [system]'s page (plan 6C, §6): one
/// sentence for each code, with its number and its host where they help, and
/// for a fault without a code, as an older version stored it, the line of its
/// kind. Never the error's own English message, and never an address. What the
/// person can do is `faultWayOf`'s.
///
/// - A host may be missing, or hold a `…` where a key stood in it: the sentence
///   does without, or says what is left of it.
/// - With [offerGithubProxy], while that switch is off, the sentence of a fault
///   it may go round names it ([namesGithubProxy]). A toast, which has two
///   lines, doesn't offer it: it would cut the offer.
/// - [words] are the extension's own, for [CatalogFaultCode.loadFailed]: cut to
///   one line, and to a length a row and a detail can show.
/// - [isCollection] is for one that is followed: it has "Stop following", where a
///   repository has "Remove".
///
/// On a page that goes from right to left the sentence keeps the direction of
/// its first letter: most of them are English there yet.
String faultTextOf(
  AppLocalizations l10n,
  CatalogFault fault, {
  required ExtensionSystem system,
  bool offerGithubProxy = false,
  bool isCollection = false,
  String? words,
}) {
  final reason = _sentenceOf(
    l10n,
    fault,
    system: system,
    isCollection: isCollection,
    words: words,
  );
  final text =
      namesGithubProxy(fault, system: system, offered: offerGithubProxy)
      ? l10n.extFaultGithubProxy(reason)
      : reason;
  // On a page that goes from left to right the words in it that go the other
  // way are set apart already.
  return switch (_directionOf(l10n)) {
    TextDirection.rtl => keptInOwnDirection(text, page: TextDirection.rtl),
    TextDirection.ltr => text,
  };
}

/// The direction [l10n]'s language is written in.
TextDirection _directionOf(AppLocalizations l10n) =>
    Bidi.isRtlLanguage(l10n.localeName) ? TextDirection.rtl : TextDirection.ltr;

/// What a person is told of an extension of [system] that doesn't load, from
/// its `load` row's message, [stored]: one of an older version too, which is
/// all words.
String loadFaultTextOf(
  AppLocalizations l10n,
  String stored, {
  required ExtensionSystem system,
}) {
  final (:fault, :words) = loadFaultOf(stored);
  return faultTextOf(l10n, fault, system: system, words: words);
}

/// What a person is told, in a window of an extension's own, of what they did
/// there and its code didn't take: in the extension's [words] where it said any,
/// as [faultTextOf] cuts them, else for [fault].
String notTakenTextOf(
  AppLocalizations l10n,
  CatalogFault fault, {
  required ExtensionSystem system,
  String? words,
}) => l10n.extensionSheetError(
  _shown(l10n, words) ?? faultTextOf(l10n, fault, system: system),
);

String _sentenceOf(
  AppLocalizations l10n,
  CatalogFault fault, {
  required ExtensionSystem system,
  required bool isCollection,
  required String? words,
}) {
  final host = fault.host;
  final number = fault.number;
  final known = host == null ? 'no' : 'yes';
  final site = host ?? '';
  final what = system == ExtensionSystem.stremio ? 'addon' : 'repository';
  final byCode =
      system == ExtensionSystem.skystream ||
      system == ExtensionSystem.cloudstream;
  return switch (fault.code) {
    CatalogFaultCode.empty =>
      byCode ? l10n.extFaultEmpty : l10n.extFaultEmptyAddress,
    CatalogFaultCode.badAddress =>
      byCode ? l10n.extFaultBadAddress : l10n.extFaultNoAddress,
    CatalogFaultCode.unknownCode => l10n.extFaultUnknownCode,
    CatalogFaultCode.codeServiceBusy => l10n.extFaultCodeServiceBusy,
    CatalogFaultCode.webPage => l10n.extFaultWebPage(what),
    CatalogFaultCode.otherSystem when fault.otherSystem != null =>
      _otherSystemOf(l10n, fault.otherSystem!),
    CatalogFaultCode.notARepository ||
    CatalogFaultCode.otherSystem => l10n.extFaultNotARepository(what),
    CatalogFaultCode.broken => l10n.extFaultBroken,
    CatalogFaultCode.changedKind =>
      isCollection ? l10n.extFollowAgain : l10n.extFaultChangedKind,
    CatalogFaultCode.emptyList => l10n.extFaultEmptyList,
    CatalogFaultCode.tooMany when number != null => l10n.extFaultTooMany(
      NumberFormat.decimalPattern(l10n.localeName).format(number),
    ),
    CatalogFaultCode.tooLarge when number != null => l10n.extFaultTooLarge(
      keptInOwnDirection(_limitOf(number), page: _directionOf(l10n)),
    ),
    CatalogFaultCode.tooMany ||
    CatalogFaultCode.tooLarge => l10n.catalogErrorTooLarge,
    CatalogFaultCode.signInWanted => l10n.wifiSignInTitle,
    CatalogFaultCode.noHost => l10n.extFaultNoHost(known, site),
    CatalogFaultCode.noConnection => l10n.extFaultNoConnection(known, site),
    CatalogFaultCode.timeout => l10n.extFaultTimeout(known, site),
    CatalogFaultCode.insecure => l10n.extFaultInsecure(known, site),
    CatalogFaultCode.notFound => l10n.extFaultNotFound,
    CatalogFaultCode.refused => l10n.extFaultRefused(known, site),
    CatalogFaultCode.rateLimited => l10n.extFaultRateLimited(known, site),
    CatalogFaultCode.serverError => l10n.extFaultServerError(
      known,
      site,
      '${number ?? '5xx'}',
    ),
    CatalogFaultCode.needsPerson =>
      host == null
          ? l10n.catalogErrorNeedsPerson
          : l10n.checkLineNeedsYou(host),
    CatalogFaultCode.noRoom => l10n.extFaultNoRoom,
    CatalogFaultCode.badDownload => l10n.extFaultBadDownload,
    CatalogFaultCode.wrongPlugin => l10n.extFaultWrongPlugin,
    CatalogFaultCode.incompatible => l10n.catalogErrorIncompatible,
    CatalogFaultCode.notListed => l10n.catalogErrorNotListed,
    CatalogFaultCode.nameClash =>
      system == ExtensionSystem.nuvio
          ? l10n.catalogErrorNameClash
          : l10n.extFaultNameClash,
    CatalogFaultCode.reservedName => l10n.extFaultReservedName,
    CatalogFaultCode.systemOff => l10n.catalogErrorSystemOff,
    CatalogFaultCode.noSpace => l10n.extFaultNoSpace,
    CatalogFaultCode.filesMissing => l10n.extFilesMissing,
    CatalogFaultCode.memory => l10n.extFaultMemory,
    CatalogFaultCode.hung => l10n.extFaultHung,
    CatalogFaultCode.loadFailed => switch (_shown(l10n, words)) {
      final words? => l10n.extFaultLoadFailedWhy(words),
      null => l10n.extFaultLoadFailed,
    },
    CatalogFaultCode.unexpected when host != null && number != null =>
      l10n.extensionFailedHttp(host, '$number'),
    CatalogFaultCode.unexpected => l10n.catalogErrorUnexpected,
    null => _lineOf(l10n, fault.kind),
  };
}

/// That what was added is [other]'s, and the page to add it on, by the name
/// Settings gives that page.
String _otherSystemOf(AppLocalizations l10n, ExtensionSystem other) =>
    l10n.extFaultOtherSystem(
      other == ExtensionSystem.stremio ? 'addon' : 'repository',
      extensionSystemName(l10n, other),
      systemPageNameOf(l10n, other),
    );

/// The name Settings gives [system]'s page.
String systemPageNameOf(AppLocalizations l10n, ExtensionSystem system) =>
    switch (system) {
      ExtensionSystem.skystream => l10n.settingsSkystream,
      ExtensionSystem.cloudstream => l10n.cloudStreamExtensions,
      ExtensionSystem.nuvio => l10n.nuvioPlugins,
      ExtensionSystem.stremio => l10n.stremioAddons,
    };

/// [words] as a sentence can end with them: on one line, without what turns the
/// direction of the text round them, and in their own.
String? _shown(AppLocalizations l10n, String? words) {
  final line = shelfText(words, max: failureWordsLength);
  if (line == null) return null;
  return keptInOwnDirection(line, page: _directionOf(l10n));
}

/// [bytes], a limit, as it is meant: whole megabytes of 1,024 KB each, so that
/// one of 16 isn't said to be 17.
String _limitOf(int bytes) => bytes < _megabyte
    ? formatFileSize(bytes, fractionDigits: 0)
    : '${bytes ~/ _megabyte} MB';

const int _megabyte = 1024 * 1024;

/// The line of a failure that names its class alone: a check an older version
/// stored, or an error that needs no more words. One without a kind, as v2 left
/// it, says only that the check failed.
String _lineOf(AppLocalizations l10n, CatalogErrorKind? kind) => switch (kind) {
  CatalogErrorKind.notARepository => l10n.catalogErrorNotARepository,
  CatalogErrorKind.unreachable => l10n.catalogErrorUnreachable,
  CatalogErrorKind.needsPerson => l10n.catalogErrorNeedsPerson,
  CatalogErrorKind.tooLarge => l10n.catalogErrorTooLarge,
  CatalogErrorKind.badArchive => l10n.catalogErrorBadArchive,
  CatalogErrorKind.incompatible => l10n.catalogErrorIncompatible,
  CatalogErrorKind.alreadyAdded => l10n.catalogErrorAlreadyAdded,
  CatalogErrorKind.systemOff => l10n.catalogErrorSystemOff,
  CatalogErrorKind.notListed => l10n.catalogErrorNotListed,
  CatalogErrorKind.nameClash => l10n.catalogErrorNameClash,
  CatalogErrorKind.unexpected => l10n.catalogErrorUnexpected,
  null => l10n.catalogLastCheckFailed,
};

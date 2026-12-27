import 'package:flutter/foundation.dart' show TargetPlatform, Unicode;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/download_folder_form.dart'
    show chooseDownloadFolder;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Network: the folder that new downloads go into. Those that are there stay
/// where they are.
///
/// Null and an empty text are the usual one, and an empty text is what some v2
/// have stored for it.
final downloadFolderRow = ChoiceRow<String?>(
  id: 'network.download-folder',
  icon: NfIcons.storage,
  title: (l10n) => l10n.libraryFolder,
  shownWhen: _hasOwnEngine,
  value: const PrefValue(PrefKeys.downloadDirectory),
  options: [
    SettingsOption(
      null,
      (l10n) => l10n.libraryFolderUsual,
      covers: (folder) => _chosen(folder) == null,
    ),
    SettingsOption(
      _another,
      (l10n) => l10n.libraryFolderOther,
      line: (l10n, scope) =>
          _shown(
            scope.watch(const PrefValue(PrefKeys.downloadDirectory).shown),
          ) ??
          l10n.libraryFolderOtherHint,
      covers: (folder) => _chosen(folder) != null,
      ask: chooseDownloadFolder,
    ),
  ],
  line: (l10n, scope) =>
      _shown(scope.watch(const PrefValue(PrefKeys.downloadDirectory).shown)) ??
      l10n.libraryFolderUsual,
  note: (l10n) => l10n.libraryFolderNote,
);

/// Network: how many downloads run at the same time.
final parallelDownloadsRow = ChoiceRow<int>(
  id: 'network.parallel-downloads',
  icon: NfIcons.download,
  title: (l10n) => l10n.libraryParallel,
  shownWhen: _hasOwnEngine,
  value: const PrefValue(PrefKeys.downloadConcurrency),
  options: [
    for (var count = 1; count <= 10; count++)
      SettingsOption(count, (l10n) => l10n.libraryParallelCount(count)),
  ],
  line: (l10n, scope) => _onlyOneHere(
    l10n,
    scope,
    PrefKeys.downloadConcurrency,
    (count) => l10n.libraryParallelCount(count.clamp(1, 10)),
  ),
  // As the engine reads a number that is out of bounds.
  other: (l10n, count) => l10n.libraryParallelCount(count.clamp(1, 10)),
  onTv: OnTv.steps,
);

/// Network: over how many connections one download comes.
final downloadConnectionsRow = ChoiceRow<int>(
  id: 'network.download-connections',
  icon: NfIcons.layers,
  title: (l10n) => l10n.libraryConnections,
  shownWhen: _hasOwnEngine,
  value: const PrefValue(PrefKeys.downloadChunks),
  options: [
    for (var count = 1; count <= 8; count++)
      SettingsOption(count, (l10n) => l10n.libraryConnectionsCount(count)),
  ],
  line: (l10n, scope) => _onlyOneHere(
    l10n,
    scope,
    PrefKeys.downloadChunks,
    (count) => l10n.libraryConnectionsCount(count.clamp(1, 8)),
  ),
  other: (l10n, count) => l10n.libraryConnectionsCount(count.clamp(1, 8)),
  note: (l10n) => l10n.libraryConnectionsNote,
  onTv: OnTv.steps,
);

/// What a row says of a number of which this device uses only one (plan 5C, R8),
/// or null when it says nothing but the number. The number stays as it was
/// saved. A TV shows it at the row's end already.
String? _onlyOneHere(
  AppLocalizations l10n,
  SettingsScope scope,
  PrefKey<int> key,
  String Function(int count) words,
) {
  if (!scope.watch(deviceFactsProvider).osLowRamFlag) return null;
  final count = scope.watch(PrefValue(key).shown);
  if (count <= 1) return null;
  final only = l10n.libraryOnlyOneHere;
  return onTv(scope) ? only : '${words(count)} · $only';
}

/// iOS downloads itself, into the app's own folder and at its own pace.
bool _hasOwnEngine(SettingsScope scope) => scope.platform != TargetPlatform.iOS;

/// Stands for any folder of the person's own. It is never stored: which one it
/// is, the system's window says.
const _another = '/';

/// The folder that a person chose, or null.
String? _chosen(String? stored) {
  final folder = stored?.trim() ?? '';
  return folder.isEmpty ? null : folder;
}

/// The same for a page of any language: a path goes from left to right.
String? _shown(String? stored) => switch (_chosen(stored)) {
  final folder? => '${Unicode.LRI}$folder${Unicode.PDI}',
  null => null,
};

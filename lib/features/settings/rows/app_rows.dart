import 'package:flutter/widgets.dart' show BuildContext, Locale, Localizations;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValueExtensions, ProviderScope, WidgetRef;
import 'package:flutter_riverpod/misc.dart'
    show ProviderBase, ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastKind, NfToasts, confirmNf;
import 'package:riverpod_annotation/riverpod_annotation.dart' show AsyncValue;
import 'package:sky_data/sky_data.dart' show ImportStep;
import 'package:skystream/common/l10n/byte_size.dart';
import 'package:skystream/common/profiles/profiles.dart' show profilesProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/storage/app_cache.dart' show AppCaches;
import 'package:skystream/common/sync/sync.dart' show syncProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// App Data: what of version 2 didn't come over, for as long as something is
/// missing, and another try (plan 7A, part B).
///
/// [left] is what is missing. [ask] says so, tries it again when the person wants
/// that, and says what came of it.
ActionRow importAgainRow({
  required ProviderListenable<AsyncValue<Set<ImportStep>>> left,
  required Future<void> Function(BuildContext context, WidgetRef ref) ask,
}) => ActionRow(
  id: 'app.import-again',
  icon: NfIcons.refresh,
  title: (l10n) => l10n.importNewsTitle,
  shownWhen: (scope) => scope.watch(left).value?.isNotEmpty ?? false,
  line: (l10n, scope) {
    final steps = scope.watch(left).value ?? const {};
    return [
      for (final step in ImportStep.values)
        if (steps.contains(step)) l10n.importNewsPart(step.name),
    ].join(' · ');
  },
  opens: true,
  onPressed: ask,
);

/// App Data: empties [caches], what the app keeps on disk and can get again
/// (plan 6F, R7).
///
/// It says how much that is once [size] is counted. It never waits for that,
/// and says nothing of it where it can't be counted.
ActionRow clearCacheRow({
  required ProviderListenable<AppCaches> caches,
  required ProviderBase<AsyncValue<int>> size,
}) => ActionRow(
  id: 'app.clear-cache',
  icon: NfIcons.broom,
  title: (l10n) => l10n.clearCache,
  line: (l10n, scope) {
    final counted = scope.watch(size);
    final says = counted.isLoading
        ? l10n.calculating
        : counted.hasError
        ? null
        : l10n.byteSize(counted.requireValue);
    return says == null
        ? l10n.clearCacheSubtitle
        : '${l10n.clearCacheSubtitle} · $says';
  },
  searchText: (l10n) => l10n.clearCacheSubtitle,
  onPressed: (context, ref) => _clear(context, ref, caches, size),
);

/// App Data: clears the settings, favorites, history and searches, and starts
/// the app again (plan 6F, R10). The extensions, downloads and sign-ins stay.
///
/// [clear] does it once the person is sure. It gets the language they read: the
/// app is gone while it works, and that is said in it.
ActionRow resetDataRow({
  required Future<void> Function(WidgetRef ref, Locale locale) clear,
}) => ActionRow(
  id: 'app.reset-data',
  icon: NfIcons.reset,
  title: (l10n) => l10n.resetDataKeepExtensions,
  line: (l10n, _) => l10n.resetDataSubtitle,
  tone: SettingsTone.danger,
  onPressed: (context, ref) async {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final profiles = ref.read(profilesProvider).value?.profiles ?? const [];
    final sure = await confirmNf(
      context,
      title: l10n.resetDataDialogTitle,
      body: [
        l10n.resetDataDialogContent,
        l10n.settingsResetAlso,
        if (profiles.length > 1) l10n.profilesResetOthers,
        if (ref.read(syncProvider).others.isNotEmpty)
          l10n.settingsResetEndsSync,
      ].join('\n\n'),
      confirmLabel: l10n.settingsResetConfirm,
      danger: true,
    );
    if (!sure || !context.mounted) return;
    // First, so that nothing of the others comes in any more. When it fails, the
    // reset still clears what the sync keeps here.
    if (ref.read(syncProvider).isOn) {
      try {
        await ref.read(syncProvider.notifier).endHere();
      } on Object catch (error) {
        talker.warning('Reset: the sync did not end (${error.runtimeType})');
      }
    }
    if (context.mounted) await clear(ref, locale);
  },
);

/// App Data: deletes everything the app keeps, and ends it (plan 6F, R11 and
/// R12). Finished downloads stay.
///
/// [ask] asks, and does it after a yes.
ActionRow factoryResetRow({
  required Future<void> Function(BuildContext context, WidgetRef ref) ask,
}) => ActionRow(
  id: 'app.factory-reset',
  icon: NfIcons.trash,
  title: (l10n) => l10n.factoryReset,
  line: (l10n, _) => l10n.factoryResetSubtitle,
  tone: SettingsTone.danger,
  onPressed: ask,
);

Future<void> _clear(
  BuildContext context,
  WidgetRef ref,
  ProviderListenable<AppCaches> caches,
  ProviderBase<AsyncValue<int>> size,
) async {
  // Taken at the press: the page may be gone before the last file is.
  final container = ProviderScope.containerOf(context, listen: false);
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  final sure = await confirmNf(
    context,
    title: l10n.clearCacheDialogTitle,
    body: l10n.clearCacheDialogContent,
    confirmLabel: l10n.clearCacheNow,
    danger: true,
  );
  if (!sure) return;
  final all = await container.read(caches).clear();
  container.invalidate(size);
  toasts.show(
    all
        ? NfToast(l10n.cacheCleared, kind: NfToastKind.success)
        : NfToast(l10n.settingsCacheNotCleared, kind: NfToastKind.error),
  );
}

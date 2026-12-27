import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValueExtensions;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastKind, NfToasts;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/links/open_link.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/updates/app_update.dart'
    show appUpdateProvider, appUpdatesOfferedProvider;
import 'package:skystream/common/updates/update_check.dart' show NoUpdateAnswer;
import 'package:skystream/common/updates/update_dialog.dart'
    show updateDialogProvider;
import 'package:skystream/common/updates/update_download.dart'
    show NoUpdateFile, appFetchesUpdatesProvider, updateDownloadProvider;
import 'package:skystream/common/updates/update_words.dart';
import 'package:skystream/features/settings/domain/about_links.dart';
import 'package:skystream/features/settings/presentation/developer_card.dart';
import 'package:skystream/features/settings/presentation/licences_page.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// About: who makes the app.
final developerRow = ActionRow(
  id: 'about.developer',
  icon: NfIcons.person,
  title: (l10n) => l10n.developer,
  line: (l10n, _) => l10n.developedBy(AboutLinks.developer),
  opens: true,
  onPressed: (context, _) => showDeveloperCard(context),
);

/// About: the app's Discord server.
final discordRow = ActionRow(
  id: 'about.discord',
  icon: NfIcons.chat,
  title: (l10n) => l10n.discord,
  line: (l10n, _) => l10n.discordSubtitle,
  external: true,
  onPressed: (context, _) => openLink(context, AboutLinks.discord),
);

/// About: the app's Telegram channel.
final telegramRow = ActionRow(
  id: 'about.telegram',
  icon: NfIcons.send,
  title: (l10n) => l10n.telegram,
  line: (l10n, _) => l10n.telegramSubtitle,
  external: true,
  onPressed: (context, _) => openLink(context, AboutLinks.telegram),
);

/// About: what the app is made of, and under which licences.
final licencesRow = PageRow(
  id: 'about.licences',
  icon: NfIcons.gavel,
  title: (l10n) => l10n.openSourceLicences,
  line: (l10n, _) => l10n.openSourceLicencesSubtitle,
  page: SettingsPageSpec.body(
    id: 'licences',
    title: (l10n) => l10n.openSourceLicences,
    body: (_) => const LicencesPage(group: 'settings-about-licences'),
  ),
);

/// About: whether there is a newer version, and the way to it (plan 6F, R14).
///
/// A press opens the update dialog when there is something to say, and asks
/// GitHub first when there isn't.
final updatesRow = ActionRow(
  id: 'about.updates',
  icon: NfIcons.refresh,
  title: (l10n) => l10n.checkForUpdates,
  shownWhen: (scope) => scope.watch(appUpdatesOfferedProvider),
  line: (l10n, scope) => l10n.updateLine(
    scope.watch(appUpdateProvider),
    scope.watch(appFetchesUpdatesProvider)
        ? scope.watch(updateDownloadProvider)
        : const NoUpdateFile(),
    clock.now(),
  ),
  onPressed: (context, ref) async {
    final dialog = ref.read(updateDialogProvider);
    if (!dialog.isReady) {
      final answer = await ref.read(appUpdateProvider.notifier).check();
      if (!context.mounted) return;
      // The line goes on saying which version there is, so a toast says why the
      // press opened nothing.
      if (answer case NoUpdateAnswer(:final problem)
          when dialog.subject != null) {
        NfToasts.of(context).show(
          NfToast(
            AppLocalizations.of(context)!.updateCheckProblem(problem),
            kind: NfToastKind.error,
          ),
        );
        return;
      }
    }
    if (context.mounted) await dialog.show(context);
  },
);

/// About: the version that runs, with its build number.
final versionRow = FactRow(
  id: 'about.version',
  icon: NfIcons.info,
  title: (l10n) => l10n.version,
  value: (l10n, scope) {
    final version = scope.watch(keptAppVersionProvider);
    // One that failed is asked for again, and still has its error meanwhile.
    return switch (version.value) {
      // It has no letters: a page that goes from right to left would turn its
      // two numbers round.
      final number? => '${Unicode.LRI}$number${Unicode.PDI}',
      null => version.hasError ? l10n.unknown : l10n.loading,
    };
  },
);

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderScope, WidgetRef;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfToast, NfToastKind, NfToasts, confirmNf;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/metadata/tmdb_key.dart'
    show TmdbKeyOwner, forgetNuvioTmdbKey;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/settings/presentation/tmdb_key_form.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// Integrations: the person's own TMDB key, and whose is used without one.
final ActionRow tmdbKeyRow = ActionRow(
  id: 'integrations.tmdb',
  icon: NfIcons.key,
  title: (l10n) => l10n.accountTmdbKey,
  opens: true,
  writes: {PrefKeys.tmdbApiKey.name},
  line: (l10n, scope) => switch (TmdbKeyOwner.of(
    own: scope.watch(storedPrefProvider(PrefKeys.tmdbApiKey)),
    nuvio: scope.watch(storedPrefProvider(PrefKeys.nuvioTmdbApiKey)),
  )) {
    TmdbKeyOwner.person => l10n.accountOwnKey,
    TmdbKeyOwner.nuvio => l10n.accountTmdbNuvio,
    TmdbKeyOwner.build => l10n.accountBuiltIn,
    TmdbKeyOwner.nobody => l10n.accountTmdbMissing,
  },
  onPressed: showTmdbKeyForm,
);

/// Integrations: the TMDB key that somebody once gave Nuvio, which they can take
/// back here. There is nothing to see where there is none (Ruling 6E-R12).
final ActionRow nuvioTmdbKeyRow = ActionRow(
  id: 'integrations.nuvio-tmdb',
  icon: NfIcons.trash,
  title: (l10n) => l10n.accountNuvioTmdbKey,
  shownWhen: (scope) =>
      scope
          .watch(storedPrefProvider(PrefKeys.nuvioTmdbApiKey))
          ?.trim()
          .isNotEmpty ??
      false,
  writes: {PrefKeys.nuvioTmdbApiKey.name},
  line: (l10n, _) => l10n.accountNuvioTmdbKeyLine,
  onPressed: _forgetNuvioKey,
);

Future<void> _forgetNuvioKey(BuildContext context, WidgetRef ref) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final toasts = NfToasts.of(context);
  final l10n = AppLocalizations.of(context)!;
  final sure = await confirmNf(
    context,
    title: l10n.accountNuvioTmdbRemove,
    body: l10n.accountNuvioTmdbRemoveBody,
    confirmLabel: l10n.cloudStreamRemove,
    danger: true,
  );
  if (!sure) return;
  try {
    await forgetNuvioTmdbKey(container.read);
  } on Object catch (error) {
    talker.warning(
      'Settings: integrations.nuvio-tmdb is not saved (${error.runtimeType})',
    );
    toasts.show(
      NfToast(
        textsIn(container.read(appLocaleProvider)).settingsNotSaved,
        kind: NfToastKind.error,
      ),
    );
  }
}

/// Integrations: whether AnimeSkip says where an anime's intro and credits are.
///
/// It asks with an id of the app's own, so a build without one, which is not
/// [available], has no such row (Ruling 6E-R13).
SwitchRow animeSkipRow({required bool available}) => SwitchRow(
  id: 'integrations.anime-skip',
  icon: NfIcons.skipNext,
  title: (l10n) => l10n.settingsAnimeSkip,
  shownWhen: (_) => available,
  value: const PrefValue(PrefKeys.animeSkipIntegrationEnabled),
  line: (l10n, _) => l10n.settingsAnimeSkipLine,
);

/// Integrations: whether IntroDB says where a series' intros are.
final SwitchRow introDbRow = SwitchRow(
  id: 'integrations.introdb',
  icon: NfIcons.skipNext,
  title: (l10n) => l10n.settingsIntroDb,
  value: const PrefValue(PrefKeys.introDbIntegrationEnabled),
  line: (l10n, _) => l10n.settingsIntroDbLine,
);

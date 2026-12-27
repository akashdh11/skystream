import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/common/accounts/subtitle_service_checks.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, playerSettingsProvider;
import 'package:skystream/features/settings/presentation/service_setup.dart';
import 'package:skystream/features/settings/presentation/subtitle_service_forms.dart';

/// Who can say whether a service takes a key: the player, which a feature may
/// not ask, so `lib/app` hands it to the rows.
typedef ServiceChecks = ProviderListenable<SubtitleServiceChecks>;

/// Accounts: what the app searches OpenSubtitles with.
///
/// Its line says what the next search uses. So a name without its password, as
/// a phone has it that was set up from the old one's backup, isn't "signed in".
ActionRow openSubtitlesRow({required ServiceChecks checks}) => ActionRow(
  id: 'accounts.open-subtitles',
  icon: NfIcons.captions,
  title: (l10n) => l10n.openSubtitles,
  opens: true,
  writes: const {'player_os_user', 'player_os_key'},
  line: (l10n, scope) {
    final (:name, :ownKey) = scope.watch(
      _settings(
        (now) => (
          name: now.osPassword.isEmpty ? '' : now.osUsername,
          ownKey: now.osApiKey.isNotEmpty,
        ),
      ),
    );
    if (!ownKey && !scope.watch(checks).openSubtitlesBuiltIn) {
      return l10n.accountNotSet;
    }
    if (name.isNotEmpty) return l10n.accountSignedInAs(name);
    return ownKey ? l10n.accountOwnKey : l10n.accountBuiltIn;
  },
  onPressed: (context, ref) async {
    var now = ref.read(_settings((now) => now));
    // Of a phone set up from the old one, or of a key ring that was locked.
    if (now.osUsername.isNotEmpty && now.osPassword.isEmpty) {
      await ref
          .read(playerSettingsProvider.notifier)
          .findOpenSubtitlesPassword();
      if (!context.mounted) return;
      now = ref.read(_settings((now) => now));
    }
    await setUpService(
      context,
      rowId: 'accounts.open-subtitles',
      form: openSubtitlesForm(
        ref.read(checks),
        now: OpenSubtitlesAccount(
          key: now.osApiKey,
          username: now.osUsername,
          password: now.osPassword,
        ),
      ),
      loss: SettingLoss.undone,
      keep: (read, account) => read(playerSettingsProvider.notifier)
          .setOpenSubtitlesCredentials(
            account.username,
            account.password,
            account.key,
          ),
    );
  },
);

/// Accounts: the key for SubDL, which has nothing to offer without one.
ActionRow subDlRow({required ServiceChecks checks}) => ActionRow(
  id: 'accounts.subdl',
  icon: NfIcons.key,
  title: (l10n) => l10n.subDl,
  opens: true,
  writes: const {'player_subdl_key', 'player_subdl_email'},
  line: (l10n, scope) =>
      scope.watch(_settings((now) => now.subdlApiKey.isEmpty))
      ? l10n.accountNotSet
      : l10n.accountKeySaved,
  onPressed: (context, ref) => setUpService(
    context,
    rowId: 'accounts.subdl',
    form: subDlForm(
      ref.read(checks),
      now: ref.read(_settings((now) => now.subdlApiKey)),
    ),
    loss: SettingLoss.undone,
    keep: (read, key) =>
        read(playerSettingsProvider.notifier).setSubDlApiKey(key),
  ),
);

/// Accounts: the person's own key for SubSource, which works without.
ActionRow subSourceRow({required ServiceChecks checks}) => ActionRow(
  id: 'accounts.subsource',
  icon: NfIcons.key,
  title: (l10n) => l10n.subSource,
  opens: true,
  writes: const {'player_ss_key'},
  line: (l10n, scope) =>
      scope.watch(_settings((now) => now.subsourceApiKey.isEmpty))
      ? l10n.accountBuiltIn
      : l10n.accountOwnKey,
  onPressed: (context, ref) => setUpService(
    context,
    rowId: 'accounts.subsource',
    form: subSourceForm(
      ref.read(checks),
      now: ref.read(_settings((now) => now.subsourceApiKey)),
    ),
    loss: SettingLoss.undone,
    keep: (read, key) =>
        read(playerSettingsProvider.notifier).setSubSourceApiKey(key),
  ),
);

ProviderListenable<T> _settings<T>(T Function(PlayerSettings settings) of) =>
    playerSettingsProvider.select(
      (settings) => of(settings.value ?? const PlayerSettings()),
    );

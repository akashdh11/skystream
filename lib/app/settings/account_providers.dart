import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show AppSecrets;
import 'package:skystream/common/accounts/subtitle_service_checks.dart'
    show SubtitleServiceChecks;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/core/network/dio_client_provider.dart'
    show dioClientProvider;
import 'package:skystream/features/player/player.dart'
    show PlayerSubtitleServiceChecks;

part 'account_providers.g.dart';

/// Asks the subtitle services whether they take a key, for the rows of Settings:
/// through the client that the player searches with.
@riverpod
SubtitleServiceChecks subtitleServiceChecks(Ref ref) =>
    PlayerSubtitleServiceChecks(
      ref.watch(dioClientProvider),
      appVersion: ref.watch(keptAppVersionProvider).value,
    );

/// Whether a secret of the app lies in a plain copy, because this device's protected
/// storage refuses it (plan 6E, Ruling 6E-R5). It follows each sign-in and each
/// sign-out, whoever asked for it.
@riverpod
bool secretsUnprotected(Ref ref) {
  final secrets = ref.watch(secureStoreProvider);
  if (secrets is! AppSecrets) return false;
  ref.onDispose(secrets.listen(ref.invalidateSelf));
  return secrets.unprotected;
}

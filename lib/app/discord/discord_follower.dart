import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show appStartupProvider;
import 'package:skystream/app/bootstrap/startup_phase.dart' show StartupReady;
import 'package:skystream/app/discord/discord_app.dart' show kDiscordAppId;
import 'package:skystream/app/discord/discord_line.dart' show DiscordLine;
import 'package:skystream/app/discord/discord_places.dart';
import 'package:skystream/app/discord/discord_status.dart';
import 'package:skystream/app/discord/discord_titles.dart'
    show discordTitleCheckProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/playback/running_film.dart'
    show runningFilmProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'discord_follower.g.dart';

/// Finds Discord's app on this computer, or null, also once it is wanted no more.
typedef DiscordFinder = Future<DiscordLine?> Function(bool Function() isWanted);

@Riverpod(keepAlive: true)
DiscordFinder discordFinder(Ref ref) =>
    (isWanted) => openDiscordLine(
      kDiscordAppId,
      isWanted: isWanted,
      places: discordPlaces(
        isWindows: defaultTargetPlatform == TargetPlatform.windows,
        isMac: defaultTargetPlatform == TargetPlatform.macOS,
        environment: Platform.environment,
      ),
    );

/// Shows friends on Discord what is watched while the switch "Discord status" is on
/// ([PrefKeys.discordStatus]), on computers only. The app's root listens to it for
/// as long as it stands.
///
/// While the switch is off nothing of it is made. With the profile the whole tree of
/// providers goes, and with that what is shown.
@Riverpod(keepAlive: true)
void discordFollower(Ref ref) {
  if (kDiscordAppId == '' || !ref.watch(deviceFactsProvider).isDesktopOs) {
    return;
  }
  final started = ref.watch(
    appStartupProvider.select((phase) => phase is StartupReady),
  );
  if (!started) return;

  final films = ref.watch(runningFilmProvider);
  DiscordStatus? status;
  void follow({required bool isOn}) {
    if (isOn == (status != null)) return;
    status?.stop();
    status = isOn
        ? (DiscordStatus(
            films: films,
            mayShow: ref.read(discordTitleCheckProvider),
            open: ref.read(discordFinderProvider),
            l10n: () => textsIn(ref.read(appLocaleProvider)),
            log: talker.info,
          )..start())
        : null;
  }

  final changes = ref
      .watch(preferencesProvider)
      .watch(PrefKeys.discordStatus)
      .listen((isOn) => follow(isOn: isOn));
  ref.onDispose(() {
    unawaited(changes.cancel());
    follow(isOn: false);
  });
}

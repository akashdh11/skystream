/// What to save where a site offers a film in several sizes and languages (plan
/// 5D, R3 and R4).
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, StreamResult, parseStreamQuality, tierOfLink;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_downloads/sky_downloads.dart' show StreamWish;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/downloads/shown_pictures.dart'
    show showsAtMostOf;
import 'package:skystream/common/playback/picture_decoders.dart'
    show pictureDecodersProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'stream_choice.g.dart';

/// The person's own choice for playing, as it is now: how high a film may be on
/// the network in use, and in which language they listen. With it goes what this
/// device can show.
///
/// A row keeps it from its start on (`SavedLink.wish`). Were it asked for anew
/// each time, a download that goes on away from home would have another size
/// than the part that is there, and begin from the start.
typedef StreamChoice = Future<StreamWish> Function();

/// The app's [StreamChoice].
@Riverpod(keepAlive: true)
StreamChoice streamChoice(Ref ref) =>
    () async => streamChoiceOf(
      ref.read(preferencesProvider),
      isMetered: await isOnMobileData(),
      showsAtMost: await _showsAtMost(ref),
    );

/// How long the device may take to name its decoders. The person who has pressed
/// Download waits for it.
const _decodersWithin = Duration(seconds: 2);

/// Empty when the device doesn't say: then nothing is left out.
Future<Map<String, int>> _showsAtMost(Ref ref) async {
  try {
    final decoders = await ref
        .read(pictureDecodersProvider.future)
        .timeout(_decodersWithin);
    if (decoders == null || !ref.mounted) return const {};
    return showsAtMostOf(decoders, isTv: ref.read(deviceFactsProvider).isTv);
  } on Object catch (error) {
    talker.warning(
      'Downloads: the decoders are not known (${error.runtimeType})',
    );
    return const {};
  }
}

/// The choice that [prefs] make on a network that is paid for by the byte, or on
/// another one.
@visibleForTesting
StreamWish streamChoiceOf(
  Preferences prefs, {
  required bool isMetered,
  Map<String, int> showsAtMost = const {},
}) {
  final language = prefs.peek(PrefKeys.playerAudioLanguage)?.trim() ?? '';
  return StreamWish(
    atMost: heightOf(
      prefs.peek(
        isMetered ? PrefKeys.playerMobileQuality : PrefKeys.playerWifiQuality,
      ),
      isMetered: isMetered,
    ),
    languages: [if (language.isNotEmpty) language],
    showsAtMost: showsAtMost,
  );
}

/// The height that a quality setting names: `q720` is 720 and `any` is null.
/// One that was never set, or left to the device, has no limit but what the
/// device can show; and is 1080 where the network is paid for by the byte, since
/// one film in 4K is 10 to 20 GB.
int? heightOf(String? setting, {required bool isMetered}) => switch (setting) {
  null || 'automatic' => isMetered ? 1080 : null,
  final said => parseStreamQuality(said.replaceFirst('q', '')),
};

/// Whether the device is on mobile data. When the system doesn't say, it counts
/// as if it were, as for playing: that spends nothing that nobody agreed to. An
/// iPhone doesn't say while a VPN runs, and names only "other".
Future<bool> isOnMobileData() async {
  try {
    final kinds = await Connectivity().checkConnectivity();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return !kinds.contains(ConnectivityResult.wifi) &&
          !kinds.contains(ConnectivityResult.ethernet);
    }
    return kinds.contains(ConnectivityResult.mobile) ||
        kinds.contains(ConnectivityResult.satellite);
  } on Object {
    return true;
  }
}

/// How high [link] says that it is, or null when it says nothing or adapts
/// itself.
int? heightOfLink(StreamResult link) => switch (link.quality) {
  final height? when height > 0 => height,
  _ => switch (tierOfLink(link)) {
    StreamQualityTier.unknown => null,
    StreamQualityTier.q360 => 360,
    StreamQualityTier.q480 => 480,
    StreamQualityTier.q720 => 720,
    StreamQualityTier.q1080 => 1080,
    StreamQualityTier.q1440 => 1440,
    StreamQualityTier.q4k => 2160,
  },
};

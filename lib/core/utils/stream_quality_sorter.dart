import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart'
    show
        StreamQualityTier,
        StreamResult,
        detectStreamQualityTier,
        streamQualityTierForHeight;
import 'package:sky_extensions/sky_extensions.dart' show HeightOrder;
import 'package:skystream/common/device/screen_quality.dart'
    show deviceQualityProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/settings/presentation/player_settings_provider.dart';

extension on StreamQualityTier {
  int get rank => index; // unknown=0, q360=1 … q1440=5, q4k=6
}

extension on QualityPreference {
  /// Maps a preference to the equivalent tier rank (-1 = no preference).
  int get rank {
    switch (this) {
      case QualityPreference.any:
      case QualityPreference.automatic:
        return -1;
      case QualityPreference.q360:
        return StreamQualityTier.q360.rank;
      case QualityPreference.q480:
        return StreamQualityTier.q480.rank;
      case QualityPreference.q720:
        return StreamQualityTier.q720.rank;
      case QualityPreference.q1080:
        return StreamQualityTier.q1080.rank;
      case QualityPreference.q4k:
        return StreamQualityTier.q4k.rank;
    }
  }

  String getLabel(AppLocalizations l10n) {
    switch (this) {
      case QualityPreference.any:
        return l10n.anyNoPreference;
      case QualityPreference.q360:
        return '360p';
      case QualityPreference.q480:
        return '480p (SD)';
      case QualityPreference.q720:
        return '720p (HD)';
      case QualityPreference.q1080:
        return '1080p (FHD)';
      case QualityPreference.q4k:
        return '4K (UHD)';
      case QualityPreference.automatic:
        return l10n.playerQualityAuto;
    }
  }
}

String qualityPreferenceLabel(QualityPreference q, AppLocalizations l10n) =>
    q.getLabel(l10n);

/// What the sorter knows of [stream]'s quality: its own `quality` first,
/// then its label. An adaptive stream with neither is unknown with
/// `adaptive` set: it plays at whatever the viewer prefers, so it ranks
/// there.
({StreamQualityTier tier, bool adaptive}) _qualityOf(StreamResult stream) {
  final quality = stream.quality;
  if (quality != null && quality > 0) {
    return (tier: streamQualityTierForHeight(quality), adaptive: false);
  }
  final tier = quality == 0
      ? StreamQualityTier.unknown
      : detectStreamQualityTier(stream.source);
  return (
    tier: tier,
    adaptive: tier == StreamQualityTier.unknown && _isAdaptive(stream),
  );
}

/// Whether [stream] adapts its quality: an HLS link - its address names a
/// playlist, the link probe's own test, which a `MAGIC_PROXY` address (the
/// real one rides in its query) and a `magic_m3u8:` one (served as
/// `/<id>.m3u8`) pass too - or one that says `quality: "Auto"`.
bool _isAdaptive(StreamResult stream) =>
    stream.quality == 0 || stream.url.toLowerCase().contains('.m3u8');

/// Returns a sort key for [tier] given [prefRank].
/// - Preferred tier  → 0
/// - Lower tiers     → 1, 2, … (closer lower = smaller key)
/// - Higher tiers    → rank (always > any lower-tier key)
/// - Unknown/auto    → 100 (always last)
int _sortKey(StreamQualityTier tier, int prefRank) {
  if (tier == StreamQualityTier.unknown) return 100;
  final r = tier.rank;
  if (r == prefRank) return 0;
  if (r < prefRank) return prefRank - r; // 1 … prefRank
  return r; // r > prefRank; always > any lower-tier key
}

/// [_sortKey] for [QualityPreference.automatic]:
/// - the lowest tier that covers the screen, [covering] → 0
/// - Higher tiers    → 1, 2, … (closer higher = smaller key)
/// - Lower tiers     → 10, 11, … (closer lower = smaller key)
/// - Unknown/auto    → 100
/// - More than the [highest] that the device decodes → 200, … (closer = smaller)
int _automaticKey(
  StreamQualityTier tier,
  StreamQualityTier covering,
  StreamQualityTier? highest,
) {
  if (tier == StreamQualityTier.unknown) return 100;
  if (highest != null && tier.rank > highest.rank) return 200 + tier.rank;
  final above = tier.rank - covering.rank;
  return above >= 0 ? above : 9 - above;
}

/// Whether the link the device is on is one the viewer pays for by the byte.
///
/// Transport is the only signal connectivity_plus exposes, so this approximates
/// metered rather than reading the OS's own answer: cellular is metered, and
/// Wi-Fi, Ethernet, a VPN tunnel and no link at all are not. Asking for Wi-Fi
/// instead would put every Ethernet-connected television and desktop on the
/// mobile-data preference.
///
/// Android reports every transport the active network uses, so a VPN riding on
/// cellular still reads as metered there; Apple's path monitor reports the
/// tunnel alone, so it does not.
///
/// Falls back to metered on any error, the answer that cannot spend data the
/// viewer did not agree to.
Future<bool> isOnMeteredNetwork() async {
  try {
    final results = await Connectivity().checkConnectivity();
    return results.contains(ConnectivityResult.mobile);
  } catch (_) {
    return true;
  }
}

/// The height [preference] stands for, or null for [QualityPreference.any] and
/// [QualityPreference.automatic], which hold no stream to one.
int? qualityPreferenceHeight(QualityPreference preference) =>
    switch (preference) {
      QualityPreference.any || QualityPreference.automatic => null,
      QualityPreference.q360 => 360,
      QualityPreference.q480 => 480,
      QualityPreference.q720 => 720,
      QualityPreference.q1080 => 1080,
      QualityPreference.q4k => 2160,
    };

/// The quality preference in force now: mobile data's on a metered link,
/// Wi-Fi & Wired's otherwise - see [isOnMeteredNetwork].
Future<QualityPreference> qualityPreferenceInForce(
  PlayerSettings settings,
) async =>
    await isOnMeteredNetwork() ? settings.mobileQuality : settings.wifiQuality;

/// What another episode's links are compared with ([closestFirst]) when
/// [playing] was playing before it.
///
/// [playing] says which source the viewer is at home with, and which height.
/// But that height was right for the network it was opened on. On mobile data
/// it is never more than the setting for mobile data, whatever was playing.
/// Elsewhere the setting's own takes its place once the setting in force isn't
/// the one [playing] was opened under: somebody who comes home from 480p on
/// the train isn't kept there.
///
/// An adaptive link finds its height by itself, and one that names none says
/// nothing about it. Beside such a link none counts as too high, so on mobile
/// data it takes the setting's height; elsewhere it stays as it is.
///
/// [askedThen] is the height the setting asked for when [playing] was opened,
/// and [askedNow] what it asks for now; null for no preference. Where it leaves
/// that to the device, [covering] is the quality that covers its screen.
StreamResult playingOnThisNetwork(
  StreamResult playing, {
  required int? askedThen,
  required int? askedNow,
  required bool metered,
  StreamQualityTier? covering,
}) {
  final tier = _qualityOf(playing).tier;
  if (tier == StreamQualityTier.unknown) {
    return metered && askedNow != null
        ? playing.copyWith(quality: askedNow)
        : playing;
  }
  final asked = askedNow == null
      ? covering ?? StreamQualityTier.unknown
      : streamQualityTierForHeight(askedNow);
  final stays = metered
      ? askedNow == null || tier.rank <= asked.rank
      : askedNow == askedThen || tier == asked;
  if (stays) return playing;
  // Without its label and its release, which both stand for the old height.
  return StreamResult(
    url: playing.url,
    source: '',
    providerName: playing.providerName,
    finder: playing.finder,
    // With no preference as high as there is: then none is too high, and the
    // source's links keep their order. An unknown height would put those of
    // unknown height first.
    quality:
        askedNow ??
        switch (covering) {
          StreamQualityTier.q720 => 720,
          StreamQualityTier.q1080 => 1080,
          StreamQualityTier.q1440 => 1440,
          _ => 2160,
        },
  );
}

/// Sorts [streams] by quality preference without changing the original list.
///
/// If [preference] is [QualityPreference.any] the list is returned unchanged.
/// Within the same quality tier the original relative order is preserved
/// (stable sort).
///
/// Sort order for a given preference P (example: 1080p):
///   1080p → adaptive (HLS) → 720p → 480p → 360p → 2K → 4K → unknown
///
/// [QualityPreference.automatic] goes by the lowest quality that covers the
/// device's screen, [covering]. Of a 1080p screen:
///   1080p → adaptive (HLS) → 2K → 4K → 720p → 480p → 360p → unknown
/// Where the device says plainly that it decodes no more than [highest], what is
/// above that comes behind all of these.
List<StreamResult> sortStreamsByQuality(
  List<StreamResult> streams,
  QualityPreference preference, {
  StreamQualityTier covering = StreamQualityTier.q1080,
  StreamQualityTier? highest,
}) {
  if (preference == QualityPreference.any || streams.length <= 1) {
    return streams;
  }

  final prefRank = preference.rank;
  final indexed = streams.asMap().entries.map((e) {
    final quality = _qualityOf(e.value);
    return (
      index: e.key,
      stream: e.value,
      // An adaptive stream plays at the preference, so it ranks with the
      // links labelled with it, after them.
      key: switch (preference) {
        _ when quality.adaptive => 0,
        QualityPreference.automatic => _automaticKey(
          quality.tier,
          covering,
          highest,
        ),
        _ => _sortKey(quality.tier, prefRank),
      },
      behind: quality.adaptive ? 1 : 0,
    );
  }).toList();

  indexed.sort((a, b) {
    if (a.key != b.key) return a.key.compareTo(b.key);
    if (a.behind != b.behind) return a.behind.compareTo(b.behind);
    return a.index.compareTo(b.index); // stable: preserve original order
  });

  return indexed.map((e) => e.stream).toList();
}

/// How long the settings, the network and the screen may keep a list of links
/// waiting for its order.
const Duration _kOrderWait = Duration(seconds: 2);

/// The order of the qualities under [preference], as [sortStreamsByQuality] has
/// it for a provider's links, for whoever ranks links by more than their
/// quality. Null for [QualityPreference.any]: then the highest is the best.
///
/// On a [metered] network a quality that the person set is a limit on what a
/// film may cost them: what is higher comes behind everything else.
HeightOrder? heightOrderOf(
  QualityPreference preference, {
  StreamQualityTier covering = StreamQualityTier.q1080,
  StreamQualityTier? highest,
  bool metered = false,
}) {
  if (preference == QualityPreference.any) return null;
  final isAutomatic = preference == QualityPreference.automatic;
  int keyOf(StreamQualityTier tier) => isAutomatic
      ? _automaticKey(tier, covering, highest)
      : _sortKey(tier, preference.rank);
  final tiers = [
    for (final tier in StreamQualityTier.values)
      if (tier != StreamQualityTier.unknown) tier,
  ]..sort((a, b) => keyOf(a).compareTo(keyOf(b)));
  final most = isAutomatic
      ? highest?.rank
      : metered
      ? preference.rank
      : null;
  return HeightOrder(
    tiers,
    beyond: {
      if (most != null)
        for (final tier in tiers)
          if (tier.rank > most) tier,
    },
  );
}

/// Asks which quality suits this device on the network that it is on now: the
/// links of add-ons, scrapers and TMDB titles are ranked by it. Ask before each
/// list, and never wait for it before asking for the links. It never throws and
/// takes at most [_kOrderWait].
final heightOrderProvider = Provider<Future<HeightOrder?> Function()>(
  (ref) => () async {
    Future<HeightOrder?> read() async {
      final settings = await ref.read(playerSettingsProvider.future);
      final metered = await isOnMeteredNetwork();
      final preference = metered
          ? settings.mobileQuality
          : settings.wifiQuality;
      if (preference != QualityPreference.automatic) {
        return heightOrderOf(preference, metered: metered);
      }
      final device = await ref.read(deviceQualityProvider)();
      return heightOrderOf(
        preference,
        covering: device.covering,
        highest: device.highest,
      );
    }

    try {
      return await read().timeout(_kOrderWait);
    } on Object {
      return heightOrderOf(QualityPreference.automatic);
    }
  },
);

/// Filters [streams] to only those satisfying [mode] relative to [preference].
///
/// - [QualityFilterMode.atOrAbove]: keeps streams at or above the preferred tier.
/// - [QualityFilterMode.atOrBelow]: keeps streams at or below the preferred tier.
/// - [QualityFilterMode.any]: returns [streams] unchanged.
///
/// Under [QualityPreference.automatic] the line is at 1080p, where it was for
/// everybody who set a filter and never a quality.
///
/// If the filter would produce an empty list the original [streams] list is
/// returned unchanged and [didFallback] (if provided) is set to `true`. This
/// prevents showing an empty Sources tab when the plugin returns no source that
/// matches the preference.
List<StreamResult> filterStreamsByQuality(
  List<StreamResult> streams,
  QualityPreference preference,
  QualityFilterMode mode, {
  void Function(bool)? onFallback,
}) {
  if (mode == QualityFilterMode.any ||
      preference == QualityPreference.any ||
      streams.isEmpty) {
    onFallback?.call(false);
    return streams;
  }

  final prefRank = preference == QualityPreference.automatic
      ? StreamQualityTier.q1080.rank
      : preference.rank;

  final filtered = streams.where((s) {
    final quality = _qualityOf(s);
    // An adaptive stream plays at the preference; unknown is always kept.
    if (quality.adaptive || quality.tier == StreamQualityTier.unknown) {
      return true;
    }
    final r = quality.tier.rank;
    if (mode == QualityFilterMode.atOrAbove) return r >= prefRank;
    if (mode == QualityFilterMode.atOrBelow) return r <= prefRank;
    return true;
  }).toList();

  if (filtered.isEmpty) {
    onFallback?.call(true);
    return streams; // fallback: show all rather than empty list
  }

  onFallback?.call(false);
  return filtered;
}

/// Returns a short human-readable quality label for [stream] suitable for
/// display as a badge in the Sources tab (e.g. "1080p", "720p", "Auto").
String qualityBadgeLabel(StreamResult stream) {
  switch (_qualityOf(stream).tier) {
    case StreamQualityTier.q4k:
      return '4K';
    case StreamQualityTier.q1440:
      return '2K';
    case StreamQualityTier.q1080:
      return '1080p';
    case StreamQualityTier.q720:
      return '720p';
    case StreamQualityTier.q480:
      return '480p';
    case StreamQualityTier.q360:
      return '360p';
    case StreamQualityTier.unknown:
      return 'Auto';
  }
}

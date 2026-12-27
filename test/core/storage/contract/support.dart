/// What the groups of the storage contract share: the sample data they write,
/// the way they reach the backend under test, and the map that compares two
/// `PlayerSettings` field by field.
///
/// Every URL is on `*.example.test` and every name is neutral: no real site,
/// provider, add-on or title appears.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/history_repository.dart'
    show HistoryItem;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../../support/v2/v2_storage_service.dart';

/// The backend a group of the contract reads, as it is while a test runs.
///
/// [storage] and [container] answer for the harness that is open at that
/// moment, so a group can be declared before any backend is. `runStorageContract`
/// builds it; a group takes it and never sees the harness itself.
class ContractBackend {
  ContractBackend({
    required V2StorageService Function() storage,
    required ProviderContainer Function() container,
  }) : _storage = storage,
       _container = container;

  final V2StorageService Function() _storage;
  final ProviderContainer Function() _container;

  /// The v2 storage seam of the open backend.
  V2StorageService get storage => _storage();

  /// The container of the open backend: `storageServiceProvider` is [storage].
  ProviderContainer get container => _container();
}

/// Waits until [storage] has no plain copy of the secret [name], for 5 s at
/// most: the test looks for itself then.
///
/// A read answers from the copy. The secure store takes it afterwards, with
/// nobody waiting (plan 6E, ruling 6E-R5).
Future<void> untilNoPlainCopy(V2StorageService storage, String name) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (storage.getString(name) != null && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

/// Gives [listed] another time and place, and the row of the episode it last
/// played with it.
Future<void> touch(
  V2StorageService storage,
  HistoryItem listed,
  int timestampMs,
  int positionMs,
) => storage.updateHistoryItemTimestampAndPosition(
  listed.item.url,
  listed.lastEpisodeUrl,
  timestampMs,
  positionMs,
);

String filmUrl(String id) => 'https://films.example.test/movie/$id';
String showUrl(String id) => 'https://series.example.test/show/$id';
String episodeUrl(String showId, int number) =>
    'https://series.example.test/show/$showId/watch/$number';
String streamUrl(String id) => 'https://cdn.example.test/hls/$id/index.m3u8';
String imageUrl(String id) => 'https://img.example.test/$id.jpg';

/// [base] stretched to exactly [length] characters with a token-like query.
/// v2 keys a URL of 251 characters or more by its md5 and a URL of 250 or fewer
/// by itself.
String stretchUrl(String base, int length) {
  assert(base.length + 7 < length, 'the base leaves room for the query');
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final out = StringBuffer(base)..write('?token=');
  var i = 0;
  while (out.length < length) {
    out.write(alphabet[(i++ * 7 + base.length) % alphabet.length]);
  }
  return out.toString();
}

/// A title at [url]; a movie unless [type] says otherwise.
MultimediaItem sampleItem(
  String url, {
  String title = 'Sample title',
  MultimediaContentType type = MultimediaContentType.movie,
  String posterUrl = 'https://img.example.test/poster.jpg',
  String? bannerUrl,
  String? description,
  String? provider,
  int? tmdbId,
  String? imdbId,
  String? source,
  String? addonUrl,
  String? addonType,
}) => MultimediaItem(
  title: title,
  url: url,
  posterUrl: posterUrl,
  bannerUrl: bannerUrl,
  description: description,
  contentType: type,
  provider: provider,
  tmdbId: tmdbId,
  imdbId: imdbId,
  source: source,
  addonUrl: addonUrl,
  addonType: addonType,
);

/// Episode [number] of [season] of the title at [mainUrl].
Episode sampleEpisode(
  String mainUrl,
  int season,
  int number, {
  String? url,
  String? name,
  DubStatus dub = DubStatus.none,
}) => Episode(
  name: name ?? 'Episode $number',
  url: url ?? '$mainUrl/watch/s${season}e$number',
  season: season,
  episode: number,
  dubStatus: dub,
);

/// Every field of [settings], by name, so two `PlayerSettings` compare field
/// by field and a difference names the field.
Map<String, Object?> describePlayerSettings(PlayerSettings settings) =>
    <String, Object?>{
      'leftGesture': settings.leftGesture,
      'rightGesture': settings.rightGesture,
      'doubleTapEnabled': settings.doubleTapEnabled,
      'swipeSeekEnabled': settings.swipeSeekEnabled,
      'seekDuration': settings.seekDuration,
      'defaultResizeMode': settings.defaultResizeMode,
      'subtitleSize': settings.subtitleSize,
      'subtitleColor': settings.subtitleColor,
      'subtitleBackgroundColor': settings.subtitleBackgroundColor,
      'subtitleBackgroundOpacity': settings.subtitleBackgroundOpacity,
      'subtitleOutline': settings.subtitleOutline,
      'subtitleRaise': settings.subtitleRaise,
      'subtitleBold': settings.subtitleBold,
      'subtitleFont': settings.subtitleFont,
      'subtitleTextOpacity': settings.subtitleTextOpacity,
      'subtitleEncoding': settings.subtitleEncoding,
      'subtitleDefault': settings.subtitleDefault,
      'preferredAudioLanguage': settings.preferredAudioLanguage,
      'preferredPlayer': settings.preferredPlayer,
      'wifiQuality': settings.wifiQuality,
      'mobileQuality': settings.mobileQuality,
      'qualityFilterMode': settings.qualityFilterMode,
      'bufferOverrideMb': settings.bufferOverrideMb,
      'maxVolumePercent': settings.maxVolumePercent,
      'showRemainingTime': settings.showRemainingTime,
      'showVolume': settings.showVolume,
      'showPip': settings.showPip,
      'showResize': settings.showResize,
      'showRotate': settings.showRotate,
      'showPlaybackSpeed': settings.showPlaybackSpeed,
      'showEpisodes': settings.showEpisodes,
      'osUsername': settings.osUsername,
      'osPassword': settings.osPassword,
      'osApiKey': settings.osApiKey,
      'subdlEmail': settings.subdlEmail,
      'subdlPassword': settings.subdlPassword,
      'subdlApiKey': settings.subdlApiKey,
      'subsourceApiKey': settings.subsourceApiKey,
    };

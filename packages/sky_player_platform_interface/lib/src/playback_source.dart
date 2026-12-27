import 'package:meta/meta.dart';

import 'media_type.dart';
import 'subtitles.dart';
import 'value_type.dart';

enum DrmScheme { none, clearKey, widevine }

/// Something an engine can open.
@immutable
sealed class PlaybackSource with ValueType {
  const PlaybackSource({this.subtitles = const []});

  /// Subtitle files the source came with. They are tracks like any other.
  final List<ExternalSubtitle> subtitles;
}

/// A stream fetched over HTTP(S) by the engine itself.
final class RemoteSource extends PlaybackSource {
  const RemoteSource({
    required this.uri,
    required this.mediaType,
    this.headers = const {},
    this.clearKeys = const {},
    this.drm = DrmScheme.none,
    this.licenseUri,
    this.licenseHeaders = const {},
    super.subtitles,
    this.interceptorHandle,
    this.isLiveHint,
    this.isKnownFilm = false,
  });

  final Uri uri;
  final MediaType mediaType;

  /// Sent on every request the engine makes for this source: the manifest or
  /// file, each segment, and each key. `Cookie` is a header like any other.
  final Map<String, String> headers;

  /// ClearKey keys: lowercase hex key ID (32 characters) to lowercase hex key
  /// (32 characters). Empty when the source is not ClearKey.
  final Map<String, String> clearKeys;
  final DrmScheme drm;

  /// The licence server, for Widevine.
  final Uri? licenseUri;
  final Map<String, String> licenseHeaders;

  /// Names a request interceptor an extension supplied for this link, for
  /// example `cs3:42`. Null when there is none.
  final String? interceptorHandle;

  /// True or false when the caller already knows whether this is live.
  final bool? isLiveHint;

  /// The title is known to be a film or an episode, by its entry in a film
  /// database. Where nothing says how long it is, that it grows as fast as time
  /// passes doesn't make it live then: it is still being made. A playlist that
  /// lets go of its first parts is live all the same, for an entry can be wrong.
  final bool isKnownFilm;

  /// A copy with other values. A field left out, or null, keeps its value: to
  /// clear one, build a new source.
  RemoteSource copyWith({
    Uri? uri,
    MediaType? mediaType,
    Map<String, String>? headers,
    Map<String, String>? clearKeys,
    DrmScheme? drm,
    Uri? licenseUri,
    Map<String, String>? licenseHeaders,
    List<ExternalSubtitle>? subtitles,
    String? interceptorHandle,
    bool? isLiveHint,
    bool? isKnownFilm,
  }) => RemoteSource(
    uri: uri ?? this.uri,
    mediaType: mediaType ?? this.mediaType,
    headers: headers ?? this.headers,
    clearKeys: clearKeys ?? this.clearKeys,
    drm: drm ?? this.drm,
    licenseUri: licenseUri ?? this.licenseUri,
    licenseHeaders: licenseHeaders ?? this.licenseHeaders,
    subtitles: subtitles ?? this.subtitles,
    interceptorHandle: interceptorHandle ?? this.interceptorHandle,
    isLiveHint: isLiveHint ?? this.isLiveHint,
    isKnownFilm: isKnownFilm ?? this.isKnownFilm,
  );

  @override
  List<Object?> get fields => [
    uri,
    mediaType,
    headers,
    clearKeys,
    drm,
    licenseUri,
    licenseHeaders,
    subtitles,
    interceptorHandle,
    isLiveHint,
    isKnownFilm,
  ];
}

/// A torrent that TorrServer serves on loopback HTTP.
final class TorrentSource extends PlaybackSource {
  const TorrentSource(this.streamUri, {super.subtitles});
  final Uri streamUri;

  @override
  List<Object?> get fields => [streamUri, subtitles];
}

/// A file on this device: a `file://` or `content://` address.
final class LocalSource extends PlaybackSource {
  const LocalSource(this.uri, {super.subtitles});
  final Uri uri;

  @override
  List<Object?> get fields => [uri, subtitles];
}

import 'package:dio/dio.dart';
import 'package:skystream/common/accounts/service_check.dart'
    show ServiceRefusal;

class OnlineSubtitle {
  final String id;
  final String name;
  final String language;
  final String source; // e.g., "OpenSubtitles", "SubDL", "SubSource"
  final String downloadUrl;
  final bool isHearingImpaired;
  final Map<String, dynamic>? metadata;

  const OnlineSubtitle({
    required this.id,
    required this.name,
    required this.language,
    required this.source,
    required this.downloadUrl,
    this.isHearingImpaired = false,
    this.metadata,
  });

  factory OnlineSubtitle.fromJson(Map<String, dynamic> json) {
    return OnlineSubtitle(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      language: json['language'] as String? ?? 'English',
      source: json['source'] as String? ?? 'Unknown',
      downloadUrl: json['downloadUrl'] as String? ?? '',
      isHearingImpaired: json['isHearingImpaired'] as bool? ?? false,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'language': language,
      'source': source,
      'downloadUrl': downloadUrl,
      'isHearingImpaired': isHearingImpaired,
      'metadata': metadata,
    };
  }
}

abstract class SubtitleProvider {
  /// A source that is told the app's [appVersion], as Settings shows it
  /// (`3.0.0 +42`), where its requests carry [commonHeaders].
  SubtitleProvider({String? appVersion})
    : commonHeaders = {
        'User-Agent': [
          'SkyStream',
          if (appVersion != null) 'v${appVersion.split(' ').first}',
        ].join(' '),
        'Accept': 'application/json',
      };

  String get name;
  String get idPrefix;

  /// What the app says of itself to a service made for apps: its name and its
  /// version, `SkyStream v3.0.0`, as OpenSubtitles wants them. The name alone
  /// as long as the version isn't read.
  final Map<String, String> commonHeaders;

  /// The subtitles of a title. [isFilm] says whether it is a film, and is null
  /// where nobody knows.
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  });

  Future<String?> getDownloadUrl(OnlineSubtitle subtitle);

  /// Returns provider-specific headers needed when downloading
  /// the actual subtitle file from the resolved URL.
  Map<String, String> getDownloadHeaders(OnlineSubtitle subtitle) {
    return commonHeaders;
  }

  /// What a no to the file itself, with the status [status], says of what a
  /// person typed in for this source. Nothing, unless a key goes with it.
  ServiceRefusal? fileRefusal(int status) => null;
}

/// The `file_path` of the logo to show in [language], from [logos], a details
/// answer's `images.logos`, or null when none can be shown (plan 3A, Ruling
/// 3A-17; v2's `pickBestLogo`, `lib/core/services/tmdb_service.dart:718-795`
/// at `a59437fb`).
///
/// [language] is a tag such as `kn-IN` or a code such as `kn`: its ISO 639-1
/// code is the part before any `-`. The pick is v2's order, each step taking
/// the first logo that fits:
/// 1. the language's PNG, then its SVG;
/// 2. English's PNG, then its SVG;
/// 3. a textless logo's PNG, then its SVG: one whose `iso_639_1` is null;
/// 4. any wide logo, whose `aspect_ratio` is above 1;
/// 5. the first logo.
///
/// Read forgivingly (Ruling 3A-18). An entry that is no object, or whose
/// `file_path` is no text or empty, is passed over at every step: it has no
/// logo to give. Any other field of the wrong type is absent: an `iso_639_1`
/// that is no text makes a logo textless, and an `aspect_ratio` that is no
/// number makes it no wide one.
///
/// A details request asks for the images [tmdbImageLanguages] names, so that
/// each step has the logos it looks for.
String? bestTmdbLogo(List<Object?> logos, String language) {
  final code = _codeOf(language);
  final usable = [
    for (final logo in logos)
      if (logo is Map<String, Object?>)
        if (logo['file_path'] case final String path when path.isNotEmpty)
          (
            path: path,
            language: switch (logo['iso_639_1']) {
              final String language => language,
              _ => null,
            },
            wide: switch (logo['aspect_ratio']) {
              final num ratio => ratio > 1,
              _ => false,
            },
          ),
  ];
  String? firstThat(bool Function(_Logo logo) fits) {
    for (final logo in usable) {
      if (fits(logo)) return logo.path;
    }
    return null;
  }

  bool png(_Logo logo) => logo.path.endsWith('.png');
  bool svg(_Logo logo) => logo.path.endsWith('.svg');
  return firstThat((logo) => logo.language == code && png(logo)) ??
      firstThat((logo) => logo.language == code && svg(logo)) ??
      firstThat((logo) => logo.language == 'en' && png(logo)) ??
      firstThat((logo) => logo.language == 'en' && svg(logo)) ??
      firstThat((logo) => logo.language == null && png(logo)) ??
      firstThat((logo) => logo.language == null && svg(logo)) ??
      firstThat((logo) => logo.wide) ??
      usable.firstOrNull?.path;
}

/// The `include_image_language` of a details request whose logo is to be in
/// [language]: its ISO 639-1 code and `null`, which names the textless images,
/// then `en` unless the code is English's (Ruling 3A-17). So [bestTmdbLogo]
/// is given every logo its first three steps look for.
///
/// It stays inside the package: the client's alone.
String tmdbImageLanguages(String language) {
  final code = _codeOf(language);
  return code == 'en' ? 'en,null' : '$code,null,en';
}

/// The `include_video_language` of a page whose words are in [language]: its
/// ISO 639-1 code, then `en` unless the code is English's, so that a title
/// with no trailer in that language still brings its English ones.
///
/// It stays inside the package: the client's alone.
String tmdbVideoLanguages(String language) {
  final code = _codeOf(language);
  return code == 'en' ? 'en' : '$code,en';
}

/// A logo [bestTmdbLogo] may pick: its path, its language (null when it is
/// textless), and whether it is wider than it is tall.
typedef _Logo = ({String path, String? language, bool wide});

/// The ISO 639-1 code of [language], a tag such as `kn-IN` or a code: the part
/// before any `-`, as v2 read it.
String _codeOf(String language) => language.split('-').first;

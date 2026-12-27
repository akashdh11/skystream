/// What the name of a release says of it, for the torrent of an episode that a
/// download may take in the place of a link (plan 5D, 5D-9).
library;

import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/common/downloads/download_link.dart' show LinkPattern;

/// The name that [magnet] gives its file or its torrent, or null.
String? nameInMagnet(String magnet) {
  final name = _name.firstMatch(magnet)?[1];
  if (name == null) return null;
  try {
    final said = Uri.decodeQueryComponent(name).trim();
    return said.isEmpty ? null : said;
  } on ArgumentError {
    return null;
  } on FormatException {
    // Letters that aren't UTF-8.
    return null;
  }
}

final _name = RegExp('[?&]dn=([^&]+)');

/// The languages that the release behind [link] names, in small letters and in
/// one spelling each. Empty for one that says none, as many an English one does.
Set<String> languagesOf(StreamResult link) {
  final (:magnet, :filename) =
      link.madeFrom ?? (magnet: link.url, filename: null);
  final names = [
    link.source,
    link.providerName,
    ?filename,
    if (magnet.toLowerCase().startsWith('magnet:')) ?nameInMagnet(magnet),
  ].join(' ').toLowerCase();
  return {for (final word in _word.allMatches(names)) ?_languages[word[0]]};
}

/// Whether [link] may stand in for one that is [like]: it names every language
/// that one named, for nobody knows which of them the person hears, or says that
/// it has several. Where the first named none any will do.
bool speaksAlike(StreamResult link, LinkPattern like) {
  if (like.languages.isEmpty) return true;
  final said = languagesOf(link);
  if (said.contains(_several)) return true;
  final named = like.languages.difference(const {_several});
  // One that is only called "Dual" doesn't say which two.
  return named.isEmpty ? said.length > 1 : said.containsAll(named);
}

/// Whether a film that plays from [now] keeps its language in [link], as far as
/// their names say. Nobody is asked, so one that names a language is taken only
/// where [now] names it too, or where it says that it has several. One that names
/// none may have any.
bool keepsLanguage(StreamResult link, {required StreamResult now}) {
  final said = languagesOf(link);
  if (said.isEmpty || said.contains(_several)) return true;
  final playing = languagesOf(now);
  if (playing.isEmpty) return false;
  final named = playing.difference(const {_several});
  return named.isEmpty ? said.length > 1 : said.containsAll(named);
}

const _several = 'several';

final _word = RegExp(r'[\p{L}]+', unicode: true);

/// Words of release names. Two letters alone say too little: "it", "de" and "es"
/// are words, and "hi" stands in English names.
const _languages = {
  'multi': _several,
  'dual': _several,
  'english': 'english',
  'eng': 'english',
  'hindi': 'hindi',
  'hin': 'hindi',
  'kannada': 'kannada',
  'kan': 'kannada',
  'tamil': 'tamil',
  'tam': 'tamil',
  'telugu': 'telugu',
  'tel': 'telugu',
  'malayalam': 'malayalam',
  'bengali': 'bengali',
  'marathi': 'marathi',
  'punjabi': 'punjabi',
  'gujarati': 'gujarati',
  'urdu': 'urdu',
  'french': 'french',
  'truefrench': 'french',
  // French under the pictures, and the film's own sound.
  'vostfr': 'vostfr',
  'vff': 'french',
  'vfq': 'french',
  'german': 'german',
  'deutsch': 'german',
  'spanish': 'spanish',
  'castellano': 'spanish',
  'latino': 'spanish',
  'italian': 'italian',
  'ita': 'italian',
  'portuguese': 'portuguese',
  'dublado': 'portuguese',
  'russian': 'russian',
  'rus': 'russian',
  'ukrainian': 'ukrainian',
  'polish': 'polish',
  'turkish': 'turkish',
  'arabic': 'arabic',
  'japanese': 'japanese',
  'jpn': 'japanese',
  'korean': 'korean',
  'kor': 'korean',
  'chinese': 'chinese',
  'mandarin': 'chinese',
};

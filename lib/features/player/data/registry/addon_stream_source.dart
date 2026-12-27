/// v2's add-on stream and subtitle (plan 2I, Task 2I-5; Rulings 2I-3 and
/// 2I-8): the runtime's `StremioStream` and `StremioSubtitle`, under v2's
/// names, and a subtitle's label in the player's language table.
library;

import 'package:sky_extensions/sky_extensions.dart'
    show StremioStream, StremioSubtitle, stremioSubtitleLabel;

import '../../domain/track_language.dart' show languageNameOf;

/// One link an add-on offers for a title: the runtime's [StremioStream].
typedef AddonStreamSource = StremioStream;

/// One subtitle an add-on offers: the runtime's [StremioSubtitle].
typedef AddonSubtitleTrack = StremioSubtitle;

/// v2's label of a subtitle (Ruling 2I-8).
extension AddonSubtitleTrackLabel on StremioSubtitle {
  /// The language [StremioSubtitle.lang] names, as the player names
  /// languages ([languageNameOf]), with the variants the OpenSubtitles add-on
  /// files apart: [stremioSubtitleLabel]. A blank one is `Unknown`, and one
  /// the table doesn't know is its code, capitalised.
  String get label => stremioSubtitleLabel(lang, languageName: languageNameOf);
}

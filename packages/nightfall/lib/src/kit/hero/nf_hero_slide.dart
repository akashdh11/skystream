import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/widgets.dart' show IconData;

/// One slide of an `NfHero`: what it shows and what a screen reader calls it
/// (Ruling 3C-8).
///
/// The kit holds no strings, so every text is the caller's, as it is to be
/// read: [type] is an `NfCardBadge`, which puts it in capitals. The title keeps
/// its own case (R3-14), and so does [provider], in a badge as well: it is a
/// name.
///
/// [provider], [type], [genres], [year] and [rating] make the slide's meta row,
/// in that order (plan 3S, H5). A slide gives those it has: one that is null or
/// empty takes no room, and a slide with none has no row.
@immutable
class NfHeroSlide {
  /// A slide titled [title], known by [key].
  const NfHeroSlide({
    required this.key,
    required this.title,
    this.backdropUrl,
    this.backdropHeaders,
    this.posterUrl,
    this.posterHeaders,
    this.logoUrl,
    this.logoHeaders,
    this.provider,
    this.type,
    this.genres,
    this.year,
    this.rating,
    this.semanticLabel,
  });

  /// What the slide is, the same across new lists of slides: a title's own
  /// id. A hero given new slides keeps the one that shows by it (Ruling 3C-11).
  final String key;

  /// The title, drawn in its own case where the slide has no logo, and the
  /// art's name for a screen reader where it has no [semanticLabel].
  final String title;

  /// The backdrop's URL, or null for none: the art then shows the poster
  /// ([posterUrl]).
  final String? backdropUrl;

  /// Request headers for the backdrop's download, such as the `Referer` that a
  /// CloudStream plugin's site wants.
  final Map<String, String>? backdropHeaders;

  /// The poster's URL, which stands in for a backdrop that the slide doesn't
  /// have, as most of what a CloudStream or a SkyStream provider lists, or null for
  /// none: with neither, the art shows the kit's surface. It is never drawn
  /// stretched wide (`NfHero`).
  final String? posterUrl;

  /// Request headers for the poster's download.
  final Map<String, String>? posterHeaders;

  /// The logo's URL, drawn in the title's place where it is given, or null to
  /// draw the title.
  final String? logoUrl;

  /// Request headers for the logo's download.
  final Map<String, String>? logoHeaders;

  /// Where the title comes from, "Nimbus": a filled badge, in the name's own
  /// letters.
  final String? provider;

  /// What it is, "Movie": an outlined badge.
  final String? type;

  /// Its genres, one string as it is to be read, "Sci-Fi · Drama": plain text,
  /// which ends in an ellipsis before any other part of a narrow row gives way.
  /// In large text the last ones go instead, each apart from the next by " · ".
  final String? genres;

  /// The year it came out, "2024", behind a calendar.
  final String? year;

  /// The rating, "7.9", behind a star.
  final String? rating;

  /// What a screen reader calls the slide, in place of its [title], or null
  /// for the title: a screen says what the slide shows from its own strings.
  /// The title and the meta row are drawn for the eye, and a screen that wants
  /// them heard says them here.
  final String? semanticLabel;
}

/// What an [NfHeroAction] is drawn as (Ruling 3C-8).
enum NfHeroActionKind {
  /// The slide's main action, Play: a filled `NfButton`, large.
  primary,

  /// Another action, More info: a tonal `NfButton`, large. It is the default.
  secondary,

  /// An action of a glyph alone, Bookmark: a tonal `NfIconButton`, large,
  /// named by its label, and a toggle when it has a selected glyph.
  icon,
}

/// One action of an `NfHero`'s slide, in its row under the words (Ruling
/// 3C-8). A TV's hero draws none.
@immutable
class NfHeroAction {
  /// An action [id] that says [label] and calls [onPressed].
  const NfHeroAction({
    required this.id,
    required this.label,
    this.name,
    required this.onPressed,
    this.kind = NfHeroActionKind.secondary,
    this.icon,
    this.selected = false,
    this.selectedIcon,
    this.busy = false,
  }) : assert(
         kind != NfHeroActionKind.icon || icon != null,
         'an icon action draws its icon',
       ),
       assert(
         kind != NfHeroActionKind.icon || !busy,
         'an icon button has no spinner: an icon action is never busy',
       );

  /// The action's name among the slide's: its stop is `'<hero id>.<id>'`, and
  /// it keeps its element and its focus while another slide has it too.
  final String id;

  /// What the action says: a button's label, and an icon button's tooltip and
  /// name. It is a parameter because the kit holds no strings.
  final String label;

  /// What a screen reader calls the action in place of its [label], for one
  /// whose [label] changes with its toggle (`NfIconButton.name`), or null for
  /// the label. Whether a toggle is on is heard besides: an action with a
  /// [selectedIcon] is one.
  final String? name;

  /// Called when the action is pressed. Null disables it.
  final VoidCallback? onPressed;

  /// What the action is drawn as.
  final NfHeroActionKind kind;

  /// The glyph: ahead of a button's label, or an icon button's own. An icon
  /// action has one.
  final IconData? icon;

  /// Whether an icon action's toggle is on, which shows [selectedIcon].
  final bool selected;

  /// The glyph of an icon action that is on, such as a bookmark's filled one.
  /// Giving one makes the icon button a toggle.
  final IconData? selectedIcon;

  /// Whether a button's work is under way: a spinner takes its icon's place,
  /// and a tap does nothing while focus stays (`NfButton.busy`). An icon
  /// action has no spinner, and asserts that it is not busy (plan 3C, Ruling
  /// 3C-56).
  final bool busy;
}

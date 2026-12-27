import 'package:flutter/widgets.dart' show ChangeNotifier, PageStorageBucket;
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;

/// What the app leaves for Settings when it opens it from somewhere else.
///
/// - **For a page,** as Home's "Manage extensions" opens (plan 6A, R5): the focus
///   is to go into that page, and not to where it was when Settings was left.
/// - **For a section of the list in one pane,** as "Go to Extensions" asks for
///   (contract 3): the list is to show it, and not what it showed when it was
///   left.
/// - **For a row,** as the search over Settings finds one (plan 6F, 6F-R20): the
///   page is to stand on it.
///
/// The router alone can't say so. A tab that is chosen comes back at its last
/// location too, and there everything is where it was.
///
/// It also has **where the pages are scrolled to** ([scrollOf]). With one pane an
/// open page is a route of its own, with two it is a part of the tab's, and
/// neither would find what the other has kept as the device is turned.
class SettingsNote extends ChangeNotifier {
  SettingsPlace? _place;
  String? _section;
  (SettingsPlace, String)? _row;

  /// What the page at each place has kept of itself.
  final Map<SettingsPlace, PageStorageBucket> _scrolls = {};

  /// Asks for the focus to go into the page at [place]. Null, the list, asks for
  /// nothing, unless it is to have [section] in sight. With [row], the id of a
  /// row on that page, the page is to stand on it. It takes the place of a note
  /// that is still there.
  void leave(SettingsPlace? place, {String? section, String? row}) {
    _place = place;
    _section = section;
    _row = place == null || row == null ? null : (place, row);
    if (place != null || section != null) notifyListeners();
  }

  /// Whether a note that is still there asks for the page at [place].
  bool isFor(SettingsPlace? place) => _place != null && _place == place;

  /// Whether a note asks for the page at [place], where Settings is now. It is
  /// asked once: the note is gone with it, also when it is for another page.
  bool takeFor(SettingsPlace? place) {
    final asked = isFor(place);
    _place = null;
    return asked;
  }

  /// The section that the list is to have in sight, or null for none. It is
  /// asked once: the note is gone with it.
  String? takeSection() {
    final section = _section;
    _section = null;
    return section;
  }

  /// The row that the page at [place] is to stand on, or null for none. It is
  /// asked once: the note is gone with it. One for another page stays, until
  /// that page is there.
  String? takeRow(SettingsPlace place) {
    if (_row case (final at, final row) when at == place) {
      _row = null;
      return row;
    }
    return null;
  }

  /// Says that the page at [open] is the open one, or none. That page and those
  /// it was opened from keep where they are scrolled to; one that is closed
  /// starts at its top when it is opened again. With [twoPanes] a section's own
  /// page is never closed: another one shows beside the list, or it shows before
  /// it is the place.
  void openAt(SettingsPlace? open, {required bool twoPanes}) {
    final way = {for (var at = open; at != null; at = at.parent) at};
    _scrolls.removeWhere(
      (place, _) => !way.contains(place) && !(twoPanes && place.parent == null),
    );
  }

  /// Where the page at [place] and what is on it are scrolled to, and where they
  /// write it.
  PageStorageBucket scrollOf(SettingsPlace place) =>
      _scrolls[place] ??= PageStorageBucket();

  /// Has the page at [place] go on where it is by [other], the note of another
  /// page that shows it too.
  void continueFrom(SettingsNote other, SettingsPlace place) =>
      _scrolls[place] = other.scrollOf(place);
}

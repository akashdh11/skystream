import 'dart:math' as math;

import 'package:skystream/common/settings/settings.dart' show SettingsPlace;

/// Where Settings sits, the root of its tab.
///
/// A place in Settings has one meaning and two spellings (plan 6A, R1):
/// - **one pane:** the place is the path, `/settings/app/developer`, one page a
///   level, so links and Back work as everywhere;
/// - **two panes,** the list and a page side by side: the tab's own path with
///   the place in its query, `/settings?at=app/developer`. That is one page, and
///   the shell shows its navigation at a tab's own path alone.
///
/// [settingsLocation] turns one into the other.
const String kSettingsPath = '/settings';

/// Where a page of Settings over a title page sits, a root route beside the
/// shell. Its place is in the query in every window
/// ([settingsOverTitleLocationOf]): the page stands alone there.
const String kSettingsOverTitlePath = '/title-settings';

/// The part of the query that names the open page where there are two panes.
const String _at = 'at';

/// Where the pages went that had an address of their own under Settings before
/// they had a place in its tree, each by what comes after [kSettingsPath] in the
/// old address: the developer page and the extension pages (plan 6A, R2).
///
/// `/settings/extensions` was a list of the four systems. They are sections now,
/// and it opens the first of them. No section may have the name of an old
/// address.
const Map<String, String> _moved = {
  'dev-play': 'app/developer',
  'extensions': 'skystream',
  'extensions/skystream': 'skystream',
  'extensions/cloudstream': 'cloudstream',
  'extensions/nuvio': 'nuvio',
  'extensions/stremio': 'stremio',
};

/// How many parts a place has at the most.
const int _deepest = 3;

/// The location of the page at [place], or of the list of the sections when it
/// is null, spelled for one pane or for two.
///
/// Whoever goes there needn't know the layout: the router respells it.
String settingsLocationOf(SettingsPlace? place, {bool twoPanes = false}) =>
    switch (place) {
      null => kSettingsPath,
      _ when twoPanes => '$kSettingsPath?$_at=$place',
      _ => '$kSettingsPath/$place',
    };

/// What [uri] names under Settings, as it is written there: what its path has
/// after [kSettingsPath], or at that path itself what its query has as `at`.
/// Null when it names nothing, and for a location elsewhere.
///
/// A path is not decoded, since an address can hold an escape that is no text.
/// A query that can't be decoded names nothing.
String? _namedIn(Uri uri) {
  final path = uri.path;
  if (path.startsWith('$kSettingsPath/')) {
    return path.substring(kSettingsPath.length + 1);
  }
  return path == kSettingsPath ? _askedIn(uri) : null;
}

/// What [uri]'s query has as `at`, or null for nothing.
String? _askedIn(Uri uri) {
  if (!uri.hasQuery) return null;
  try {
    return uri.queryParameters[_at];
  } on FormatException {
    return null;
  }
}

/// The place that [uri] names under Settings, in either spelling. Null for the
/// list, for an address no place can have, and for a location elsewhere.
///
/// Whether there is something at the place is not asked.
SettingsPlace? settingsPlaceIn(Uri uri) => switch (_namedIn(uri)) {
  final named? => SettingsPlace.tryParse(named),
  null => null,
};

/// The place that [named] asks for: the page's place now when it begins with an
/// old address ([_moved]), whatever follows it there, else the parts of it up to
/// the first that no place can have. Null when there is none.
SettingsPlace? _askedFor(String named) {
  final parts = named.split('/');
  String? moved;
  SettingsPlace? place;
  for (var count = math.min(parts.length, _deepest); count > 0; count--) {
    final start = parts.take(count).join('/');
    moved ??= _moved[start];
    place ??= SettingsPlace.tryParse(start);
  }
  return moved == null ? place : SettingsPlace.tryParse(moved);
}

/// Where the router sends [uri], a location of Settings, when it leads to
/// nothing or is spelled for another layout than the one there is, which has
/// [twoPanes] or one. Null, for no redirect, when it is right as it is, and for
/// every location that isn't Settings'.
///
/// - **What leads to nothing** goes to the nearest place that does lead
///   somewhere on this device (plan 6A, R2): `/settings/app/nothing` to
///   `/settings/app`, and `/settings/nothing` to the list. A part that no place
///   can have, such as one with a capital or an escape, ends the address there,
///   and so does a fourth part: what is before it counts. An old address goes to
///   the page's place now.
/// - **The spelling** is [kSettingsPath]'s (R1). Places are compared and not
///   strings: how the query is escaped, and what else is in it, doesn't matter.
///
/// It leaves its own answer as it is, or the router would go round in circles.
///
/// [nearest] is `SettingsTree.nearest`. It is asked for a well-formed place
/// alone, and never for a location elsewhere: the router asks here for every
/// location, the app's first one included, and the tree is not to be made
/// before Settings opens.
String? settingsLocation(
  Uri uri, {
  required bool twoPanes,
  required SettingsPlace? Function(SettingsPlace place) nearest,
}) {
  final path = uri.path;
  if (path != kSettingsPath && !path.startsWith('$kSettingsPath/')) return null;
  final named = _namedIn(uri);
  final asked = named == null ? null : _askedFor(named);
  final place = asked == null ? null : nearest(asked);
  final itsPath = twoPanes ? kSettingsPath : settingsLocationOf(place);
  return path == itsPath && settingsPlaceIn(uri) == place
      ? null
      : settingsLocationOf(place, twoPanes: twoPanes);
}

/// The location of the page at [place] over a title page, or of the list of the
/// sections when it is null.
String settingsOverTitleLocationOf(SettingsPlace? place) => place == null
    ? kSettingsOverTitlePath
    : '$kSettingsOverTitlePath?$_at=$place';

/// The place that [uri], a location over a title page, names. Null for the list
/// and for an address no place can have.
///
/// Whether there is something at the place is not asked.
SettingsPlace? settingsPlaceOverTitle(Uri uri) => switch (_askedIn(uri)) {
  final asked? => SettingsPlace.tryParse(asked),
  null => null,
};

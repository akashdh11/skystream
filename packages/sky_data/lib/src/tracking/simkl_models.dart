import 'package:meta/meta.dart';

/// Where Simkl's client asks: Simkl's own addresses by default, a stand-in's in a
/// test or a device suite.
@immutable
final class SimklEndpoints {
  const SimklEndpoints({
    this.api = 'https://api.simkl.com',
    this.site = 'simkl.com',
  });

  /// The API's root, with no trailing slash: a request is `'$api<path>'`.
  final String api;

  /// The host whose pages a code may be typed at, and those under it.
  final String site;

  @override
  bool operator ==(Object other) =>
      other is SimklEndpoints && other.api == api && other.site == site;

  @override
  int get hashCode => Object.hash(api, site);
}

/// What signs a call for somebody: their token, and which of SkyStream's two
/// apps at Simkl it belongs to, for a call has to name that one.
///
/// Simkl ends its first way of signing in, by PIN, about April 2027. A session
/// that was made with it goes on in the [old] app's name until Simkl refuses it;
/// its token is never renewed. New ones are the new app's (Ruling 6E-R18).
@immutable
final class SimklAccess {
  const SimklAccess(this.token, {this.old = false});

  final String token;
  final bool old;

  /// Never the token.
  @override
  String toString() => 'SimklAccess(${old ? 'old' : 'new'} app)';
}

/// Whose the season and the number of an episode are, as Simkl is told them.
///
/// Simkl keeps an anime by AniDB, often each season as a title of its own, while
/// the lists of a series elsewhere have it as one title with seasons. Told whose
/// numbers it gets, Simkl finds the episode by itself
/// (`api.simkl.org/api-reference/simkl/add-to-history`, read on 2026-12-24).
enum SimklNumbers {
  /// Simkl's own: they are the episode's in the very title that is named.
  own(null),

  /// TheTVDB's, which lists by IMDb id have too. The series is named by its id
  /// there.
  tvdb('use_tvdb_anime_seasons'),

  /// TMDB's, of the series with that TMDB id.
  tmdb('use_tmdb_seasons');

  const SimklNumbers(this.flag);

  /// What says so in a request.
  final String? flag;
}

/// One title's ids at Simkl and at the services it knows it from, as it writes
/// them.
@immutable
final class SimklIds {
  const SimklIds({required this.simkl, this.mal, this.anilist});

  final String simkl;
  final String? mal;
  final String? anilist;

  @override
  bool operator ==(Object other) =>
      other is SimklIds &&
      other.simkl == simkl &&
      other.mal == mal &&
      other.anilist == anilist;

  @override
  int get hashCode => Object.hash(simkl, mal, anilist);

  /// Which there are, and none of them.
  @override
  String toString() =>
      'SimklIds(${['simkl', if (mal != null) 'mal', if (anilist != null) 'anilist'].join(', ')})';
}

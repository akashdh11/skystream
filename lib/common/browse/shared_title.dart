import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        DubStatus,
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;

/// A title as one device tells it to another, a watch party's to each other and a
/// phone to the TV it steers: enough for each to find it in its own viewer's
/// extensions.
///
/// It holds no address at all, neither a link nor an add-on's nor the one a
/// provider lists the title at: any of them can hold a person's own key or
/// account. So nobody's extension is sent to an address either that another device
/// names.
@immutable
final class SharedTitle {
  const SharedTitle({
    required this.name,
    required this.isFilm,
    this.plugin,
    this.provider,
    this.mark,
    this.stremio,
    this.originalName,
    this.year,
    this.tmdbId,
    this.imdbId,
    this.aniListId,
    this.season,
    this.episode,
    this.episodeName,
    this.dub = DubStatus.none,
  });

  /// [item], opened as [target], played as [episode], or as a film for null. Without
  /// a target, a file's say, it is known by its name and ids alone.
  factory SharedTitle.of(
    TitleTarget? target,
    MultimediaItem item, {
    Episode? episode,
    String? originalName,
  }) => SharedTitle(
    name: _wordsOf(item.title) ?? _wordsOf(target?.name) ?? '?',
    isFilm: episode == null,
    plugin: target is ProviderTitle ? target.plugin : null,
    provider: target is ProviderTitle ? target.provider : null,
    mark: target is ProviderTitle ? markOf(target.address) : null,
    stremio: switch (target) {
      StremioTitle(:final type, :final id)
          when _plainId.hasMatch(type) && _plainId.hasMatch(id) =>
        (type: type, id: id),
      _ => null,
    },
    originalName: _wordsOf(originalName),
    year: item.year,
    tmdbId: target is TmdbTitle ? target.id : item.tmdbId,
    imdbId: _imdbOf(item.imdbId),
    aniListId: target is AniListTitle
        ? target.id
        : int.tryParse(item.syncData?['anilist'] ?? ''),
    // A place in a list is no number that another extension would know.
    // A provider's season 0 is one it gave no number, and no Specials.
    season: episode == null || !episode.hasNumber
        ? null
        : target is ProviderTitle && episode.season <= 0
        ? 1
        : episode.season,
    episode: episode != null && episode.hasNumber ? episode.episode : null,
    episodeName: _wordsOf(episode?.name),
    dub: episode?.dubStatus ?? DubStatus.none,
  );

  /// The extension it was started from, and the [provider] within it: whoever has
  /// it looks there first.
  final ExtensionId? plugin;
  final String? provider;

  /// What tells the title among others of its name there: [markOf] its address.
  final String? mark;

  /// What Stremio's add-ons know it by.
  final ({String type, String id})? stremio;

  final String name;
  final bool isFilm;
  final String? originalName;
  final int? year;
  final int? tmdbId;
  final String? imdbId;
  final int? aniListId;

  /// The episode's own numbers, or null for a film and for an episode that has
  /// none: that one is found by its name alone.
  final int? season, episode;
  final String? episodeName;

  /// Whether the episode is dubbed or subbed. Somebody who has only the other kind
  /// gets that.
  final DubStatus dub;

  /// The same show at [next], another of its episodes. [season] is the number that
  /// the others know its season by, where this device's extension counts otherwise;
  /// null for the episode's own.
  SharedTitle withEpisode(Episode next, {int? season}) => SharedTitle(
    name: name,
    isFilm: false,
    plugin: plugin,
    provider: provider,
    mark: mark,
    stremio: stremio,
    originalName: originalName,
    year: year,
    tmdbId: tmdbId,
    imdbId: imdbId,
    aniListId: aniListId,
    season: next.hasNumber
        ? season ?? (plugin != null && next.season <= 0 ? 1 : next.season)
        : null,
    episode: next.hasNumber ? next.episode : null,
    episodeName: _wordsOf(next.name),
    dub: next.dubStatus,
  );

  /// Whether [other] is the same show or film, whatever the episode.
  bool isSameTitle(SharedTitle other) =>
      other.isFilm == isFilm &&
      other.name == name &&
      other.plugin == plugin &&
      other.provider == provider &&
      other.mark == mark &&
      other.stremio == stremio &&
      other.year == year &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId;

  /// Its page on TMDB, where any extension's sources are looked for, or null
  /// without an id.
  TmdbTitle? get onTmdb => switch (tmdbId) {
    final id? => TmdbTitle(
      isFilm ? TmdbKind.movie : TmdbKind.tv,
      id,
      name: name,
    ),
    _ => null,
  };

  /// A mark of [address], enough to find it again in one list. It is short on
  /// purpose: too many addresses share it for a guess at one to be proved by it.
  static String markOf(String address) =>
      '${sha256.convert(utf8.encode(address))}'.substring(0, 8);

  Map<String, Object?> toJson() => {
    if (plugin case final plugin?)
      'plugin': {
        'system': plugin.system.name,
        'id': plugin.id,
        'provider': ?provider,
        'mark': ?mark,
      },
    if (stremio case (:final type, :final id)?)
      'stremio': {'type': type, 'id': id},
    'name': name,
    'film': isFilm,
    'original': ?originalName,
    'year': ?year,
    'tmdb': ?tmdbId,
    'imdb': ?imdbId,
    'anilist': ?aniListId,
    'season': ?season,
    'episode': ?episode,
    'episodeName': ?episodeName,
    if (dub != DubStatus.none) 'dub': dub.name,
  };

  /// What another device sent, or null where it can't be read. It comes from
  /// somebody who was let in; but that can be a later version of the app, or a
  /// person who tries things, so nothing in it is taken as it stands.
  static SharedTitle? fromJson(Object? json) {
    if (json case {'name': final String name, 'film': final bool isFilm}) {
      final called = _wordsOf(name);
      if (called == null) return null;
      final (plugin, provider, mark) = switch (json['plugin']) {
        {'system': final String system, 'id': final String id} && final from
            when _systems.containsKey(system) && _wordsOf(id) == id =>
          (
            ExtensionId(_systems[system]!, id),
            _wordsOf(from['provider']),
            _wordsOf(from['mark']),
          ),
        _ => (null, null, null),
      };
      return SharedTitle(
        name: called,
        isFilm: isFilm,
        plugin: plugin,
        provider: provider,
        mark: mark,
        stremio: switch (json['stremio']) {
          {'type': final String type, 'id': final String id}
              when _plainId.hasMatch(type) && _plainId.hasMatch(id) =>
            (type: type, id: id),
          _ => null,
        },
        originalName: _wordsOf(json['original']),
        year: _numberOf(json['year'], from: 1, to: 9999),
        tmdbId: _numberOf(json['tmdb'], from: 1),
        imdbId: _imdbOf(json['imdb']),
        aniListId: _numberOf(json['anilist'], from: 1),
        season: _numberOf(json['season'], from: 0),
        episode: _numberOf(json['episode'], from: 1),
        episodeName: _wordsOf(json['episodeName']),
        dub: DubStatus.values.asNameMap()[json['dub']] ?? DubStatus.none,
      );
    }
    return null;
  }

  static final _imdbId = RegExp(r'^tt\d{1,12}$');

  /// An id as Stremio's add-ons share them, as `tt0111161` and `kitsu:1`. One of an
  /// add-on's own making can be an address, and stays here.
  static final _plainId = RegExp(r'^[\w.:-]{1,80}$');

  /// The systems whose extensions list titles of their own.
  static final _systems = {
    for (final system in const [
      ExtensionSystem.skystream,
      ExtensionSystem.cloudstream,
    ])
      system.name: system,
  };

  static int? _numberOf(Object? it, {required int from, int to = 999999999}) =>
      it is int && it >= from && it <= to ? it : null;

  /// Checked on the way out as well: an extension can have put anything there.
  static String? _imdbOf(Object? it) =>
      it is String && _imdbId.hasMatch(it) ? it : null;

  /// One line that can stand in a list, or null for nothing to read.
  static String? _wordsOf(Object? it) {
    if (it is! String) return null;
    final line = lineFromOutside(it, most: 300);
    return line.isEmpty ? null : line;
  }

  @override
  bool operator ==(Object other) =>
      other is SharedTitle &&
      other.plugin == plugin &&
      other.provider == provider &&
      other.mark == mark &&
      other.stremio == stremio &&
      other.name == name &&
      other.isFilm == isFilm &&
      other.originalName == originalName &&
      other.year == year &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.aniListId == aniListId &&
      other.season == season &&
      other.episode == episode &&
      other.episodeName == episodeName &&
      other.dub == dub;

  @override
  int get hashCode => Object.hash(
    plugin,
    provider,
    mark,
    stremio,
    name,
    isFilm,
    originalName,
    year,
    tmdbId,
    imdbId,
    aniListId,
    season,
    episode,
    episodeName,
    dub,
  );

  /// Not what it is: a log is no place for what people watch.
  @override
  String toString() => 'SharedTitle(${isFilm ? 'film' : 'S$season E$episode'})';
}

/// [text] as one line that a stranger's device may put on this screen: without line
/// breaks and control signs, without the signs that turn the direction of what
/// stands beside it, without a heap of marks on one letter, and [most] letters long.
String lineFromOutside(String text, {required int most}) {
  final line = text
      .replaceAll(_unseen, ' ')
      .replaceAll(_nothing, '')
      .replaceAllMapped(_joined, (match) => match[1]!)
      .replaceAllMapped(_heap, (match) => match[1]!)
      .replaceAll(_spaces, ' ')
      .replaceAll(_loose, '')
      .trim();
  if (line.length <= most) return line;
  // Not through the middle of a letter that takes two units.
  final cut = line.substring(0, most);
  final last = cut.codeUnitAt(most - 1);
  return ((last & 0xFC00) == 0xD800 ? cut.substring(0, most - 1) : cut)
      .trimRight();
}

final _unseen = RegExp(
  r'[\p{Cc}\u200E\u200F\u202A-\u202E\u2066-\u2069\u2028\u2029]',
  unicode: true,
);

/// Letters that nobody sees, but for those that make one sign of several: the two
/// joiners, which Hindi, Persian and the emoji need, how a sign is shown, and flags.
final _nothing = RegExp(
  r'(?![\u200C\u200D\uFE0E\uFE0F\u{E0020}-\u{E007F}])'
  r'\p{Default_Ignorable_Code_Point}',
  unicode: true,
);
final _joined = RegExp(r'([\u200C\u200D])[\u200C\u200D]+');
final _heap = RegExp(
  r'((?:\p{M}[\u200C\u200D]?){3})\p{M}[\p{M}\u200C\u200D]*',
  unicode: true,
);

/// The empty sign of Braille's letters is a space to look at.
final _spaces = RegExp(r'[\s\u2800]+');

/// Marks and joiners with no letter before them.
final _loose = RegExp(r'(?<![^ ])[\p{M}\u200C\u200D]+', unicode: true);

import 'dart:collection';

import 'package:collection/collection.dart' show IterableExtension;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/search/title_closeness.dart'
    show TitleNames, nameIn;

import 'skip_service.dart';
import '../../../../core/network/dio_client_provider.dart';

part 'anime_skip_service.g.dart';

class AnimeSkipService implements SkipService {
  final Dio _dio;

  static const String _clientId = String.fromEnvironment('ANIMESKIP_CLIENT_ID');

  // Cache the three-step GraphQL chain (show → episodes → timestamps)
  // for an hour, keyed by anilistId+episode, or by anilistId+film. Without this,
  // fast-skipping through anime episodes fires 3 GraphQL queries per seek.
  static const int _cacheMax = 500;
  static const Duration _cacheTtl = Duration(hours: 1);
  static final LinkedHashMap<String, _CachedSegments> _cache =
      LinkedHashMap<String, _CachedSegments>();

  List<SkipSegment>? _lookupCached(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    if (DateTime.now().isAfter(entry.expiresAt)) {
      _cache.remove(key);
      return null;
    }
    _cache.remove(key);
    _cache[key] = entry;
    return entry.segments;
  }

  void _store(String key, List<SkipSegment> segments) {
    _cache.remove(key);
    _cache[key] = _CachedSegments(segments, DateTime.now().add(_cacheTtl));
    while (_cache.length > _cacheMax) {
      _cache.remove(_cache.keys.first);
    }
  }

  AnimeSkipService(this._dio);

  @override
  String get name => 'AnimeSkip';

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    String? title,
    required int season,
    required int episode,
    int? duration,
  }) async {
    if (anilistId == null) return [];
    return _kept('$anilistId:$episode', () async {
      final shows = await _showsOf(anilistId);
      final show = _named(shows, title, isFilm: false) ?? shows.firstOrNull;
      if (show == null) return const [];
      final entry = (await _entriesOf(show.id))
          .firstWhereOrNull((entry) => entry.number == '$episode');
      return entry == null
          ? const []
          : _segmentsOf(await _marksOf(entry.id), duration: duration);
    });
  }

  /// The parts to skip in the film [title] with this AniList id.
  ///
  /// A film stands there as an entry without a number, as a show's one episode, or
  /// as both, and the marks are at one of them. Several numbers are the film cut
  /// into episodes, whose times are others.
  ///
  /// Films have been entered under a wrong id, so one that several shows share is
  /// this film's only for the show of its name. And an entry whose length is
  /// another than the film's [duration], in seconds, where both are known, is a part
  /// of it, or something else.
  Future<List<SkipSegment>> getFilmSkipSegments({
    required int anilistId,
    required String title,
    int? duration,
  }) => _kept('$anilistId:film', () async {
    final shows = await _showsOf(anilistId);
    final show = shows.length == 1
        ? shows.single
        : _named(shows, title, isFilm: true);
    if (show == null) return const [];
    final entries = await _entriesOf(show.id);
    final numbered = entries.where((entry) => entry.number != null).toList();
    for (final entry in [
      ...entries.where((entry) => entry.number == null),
      if (numbered.length == 1) numbered.single,
    ]) {
      if ((duration, entry.length) case (final film?, final entered?)
          when (film - entered).abs() > film / 10) {
        continue;
      }
      final marks = await _marksOf(entry.id);
      if (marks.isNotEmpty) return _filmSegmentsOf(marks, entry.length);
    }
    return const [];
  });

  /// What [ask] finds, kept under [key]. A failure is kept as "none": otherwise
  /// each episode that is opened again asks the whole chain again.
  Future<List<SkipSegment>> _kept(
    String key,
    Future<List<SkipSegment>> Function() ask,
  ) async {
    final cached = _lookupCached(key);
    if (cached != null) return cached;
    var segments = const <SkipSegment>[];
    try {
      segments = await ask();
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          e is DioException && e.response != null
              ? 'AnimeSkip Caught Error: ${e.response?.statusCode} - ${e.response?.data}'
              : 'AnimeSkip Caught Error: $e',
        );
      }
    }
    _store(key, segments);
    return segments;
  }

  /// The list that [query] gives under [name], empty where there is none.
  Future<List<Object?>> _ask(String name, String query) async {
    final response = await _dio.post<Map<String, dynamic>>(
      'https://api.anime-skip.com/graphql',
      options: Options(headers: {'X-Client-ID': _clientId}),
      data: {'query': 'query { $query }'},
    );
    return switch (response.data?['data']) {
      final Map<String, Object?> data when data[name] is List =>
        data[name]! as List<Object?>,
      _ => const [],
    };
  }

  /// The shows with this very id. AnimeSkip also gives those with an id that has
  /// [anilistId] in it: for One Piece's 21 a series with 21700 comes first.
  Future<List<_Show>> _showsOf(int anilistId) async => [
    for (final show in await _ask(
      'findShowsByExternalId',
      'findShowsByExternalId(service: ANILIST, serviceId: "$anilistId") '
          '{ id name externalLinks { service serviceId } }',
    ))
      if (show
          case {
            'id': final String id,
            'externalLinks': final List<Object?> links,
          }
          when links.any((link) => _isIts(link, anilistId)))
        (
          id: id,
          name: switch (show['name']) {
            final String name => name,
            _ => '',
          },
        ),
  ];

  static bool _isIts(Object? link, int anilistId) => switch (link) {
    {'service': final String service, 'serviceId': final String id} =>
      service.toLowerCase().contains('anilist') && id == '$anilistId',
    _ => false,
  };

  /// The one of [shows] that has the name [title], or null where none or several
  /// have it.
  static _Show? _named(
    List<_Show> shows,
    String? title, {
    required bool isFilm,
  }) {
    if (title == null) return null;
    final names = TitleNames(title, isFilm: isFilm);
    final named = shows.where((show) => nameIn(show.name, names) != null);
    return named.length == 1 ? named.single : null;
  }

  Future<List<_Entry>> _entriesOf(String showId) async => [
    for (final entry in await _ask(
      'findEpisodesByShowId',
      'findEpisodesByShowId(showId: "$showId") { id number baseDuration }',
    ))
      if (entry case {'id': final String id})
        (
          id: id,
          number: switch (entry['number']?.toString().trim()) {
            null || '' => null,
            final number => number,
          },
          // In whole seconds, and never past the film's end.
          length: switch (entry['baseDuration']) {
            final num seconds when seconds >= 1 => seconds.floor(),
            _ => null,
          },
        ),
  ];

  /// Where something begins in an entry, the earliest first.
  Future<List<_Mark>> _marksOf(String entryId) async => [
    for (final mark in await _ask(
      'findTimestampsByEpisodeId',
      'findTimestampsByEpisodeId(episodeId: "$entryId") { at type { name } }',
    ))
      if (mark case {'at': final num at})
        (
          at: at.toDouble(),
          type: switch (mark['type']) {
            {'name': final String name} => name.toLowerCase(),
            _ => '',
          },
        ),
  ]..sort((a, b) => a.at.compareTo(b.at));

  static const _skippable = {
    'intro',
    'new intro',
    'credits',
    'ending',
    'new credits',
    'mixed intro',
    'mixed credits',
    'preview',
    'recap',
    'transition',
  };

  static SkipType _typeOf(String type) => switch (type) {
    _ when type.contains('credits') || type.contains('ending') =>
      SkipType.outro,
    'preview' || 'recap' => SkipType.recap,
    'transition' => SkipType.unknown,
    _ => SkipType.intro,
  };

  /// The parts of an episode's [marks] that can be skipped: each ends where the
  /// next mark stands, and the last at [duration], or after 85 seconds where that
  /// isn't known. The data is typed in by people and often has empty parts, or such
  /// that end before they begin.
  static List<SkipSegment> _segmentsOf(
    List<_Mark> marks, {
    required int? duration,
  }) => SkipSegment.sanitize([
    for (final (index, (:at, :type)) in marks.indexed)
      if (_skippable.contains(type))
        SkipSegment(
          startTime: at,
          endTime: index + 1 < marks.length
              ? marks[index + 1].at
              : duration?.toDouble() ?? at + 85,
          type: _typeOf(type),
        ),
  ], durationSec: duration?.toDouble());

  /// The parts of a film's [marks] that can be skipped, in an entry of [length].
  ///
  /// Most films have one mark, where the opening begins, and nobody has said where
  /// it ends. So only the credits, and what comes behind them, go on to the film's
  /// end, and a part that is longer than its kind ever is ends where nobody has
  /// marked it. A press on Skip must not take the film away.
  static List<SkipSegment> _filmSegmentsOf(List<_Mark> marks, int? length) {
    final credits = marks.indexWhere(
      (mark) =>
          _skippable.contains(mark.type) &&
          _typeOf(mark.type) == SkipType.outro,
    );
    return SkipSegment.sanitize([
      for (final (index, (:at, :type)) in marks.indexed)
        if (_skippable.contains(type))
          if (marks.elementAtOrNull(index + 1)?.at ??
                  (credits < 0 || index < credits
                      ? null
                      : length?.toDouble() ?? at + 85)
              case final end?
              when end - at <=
                  (_typeOf(type) == SkipType.outro ? 20 * 60 : 5 * 60))
            SkipSegment(startTime: at, endTime: end, type: _typeOf(type)),
    ], durationSec: length?.toDouble());
  }
}

/// A show at AnimeSkip.
typedef _Show = ({String id, String name});

/// An episode at AnimeSkip, or a film: its number, which a film may lack, and its
/// length in seconds.
typedef _Entry = ({String id, String? number, int? length});

/// Something begins [at], in seconds.
typedef _Mark = ({double at, String type});

class _CachedSegments {
  _CachedSegments(this.segments, this.expiresAt);
  final List<SkipSegment> segments;
  final DateTime expiresAt;
}

@riverpod
AnimeSkipService animeSkipService(Ref ref) {
  return AnimeSkipService(ref.watch(dioClientProvider));
}

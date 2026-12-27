import 'dart:convert';

import 'package:meta/meta.dart';

/// What an episode of an anime is that isn't part of its story.
enum EpisodeKind {
  /// Made for the show alone. One that is story in part is none.
  filler,

  /// It tells again what happened before.
  recap,
}

/// What a list on the web says of one anime's episodes, which it numbers from 1
/// straight through (batch 2, part D).
@immutable
final class FillerList {
  /// Throws a [FormatException] where [count] episodes can't be what [kinds] and
  /// [airDays] are of: then nobody can tell which episode is meant.
  FillerList({
    required this.count,
    Map<int, EpisodeKind> kinds = const {},
    Map<int, int> airDays = const {},
  }) : kinds = Map.unmodifiable(kinds),
       airDays = Map.unmodifiable(airDays) {
    bool isOne(int number) => number >= 1 && number <= count;
    if (count < 1 || !kinds.keys.every(isOne) || !airDays.keys.every(isOne)) {
      throw const FormatException('The numbers are not those of one list.');
    }
  }

  /// How many episodes it has.
  final int count;

  /// Those that aren't part of the story, by number.
  final Map<int, EpisodeKind> kinds;

  /// The day each first aired, by number, where it is known: [dayOf] of it.
  final Map<int, int> airDays;

  /// The day that [date] is, counted from 1970, whatever the hour.
  static int dayOf(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// The day of the last episode that has one, or null.
  int? get lastAirDay => airDays.isEmpty
      ? null
      : airDays.values.reduce((last, day) => day > last ? day : last);

  /// Whether new episodes still came at [now]: the last one is of the weeks before it,
  /// or nobody says of when.
  bool runsAt(DateTime now) => switch (lastAirDay) {
    final day? => dayOf(now) - day < 45,
    null => true,
  };

  /// For the store, as [FillerList.read] reads it.
  List<int> toBytes() => utf8.encode(
    jsonEncode({
      'count': count,
      for (final kind in EpisodeKind.values)
        kind.name: [
          for (final MapEntry(:key, :value) in kinds.entries)
            if (value == kind) key,
        ],
      'days': [for (var n = 1; n <= count; n++) airDays[n]],
    }),
  );

  /// What [toBytes] wrote. Anything else is a [FormatException].
  factory FillerList.read(List<int> bytes) {
    if (json.decode(utf8.decode(bytes)) case {
      'count': final int count,
      'days': final List<Object?> days,
      'filler': final List<Object?> fillers,
      'recap': final List<Object?> recaps,
    }) {
      return FillerList(
        count: count,
        kinds: {
          for (final number in fillers.whereType<int>())
            number: EpisodeKind.filler,
          for (final number in recaps.whereType<int>())
            number: EpisodeKind.recap,
        },
        airDays: {
          for (final (at, day) in days.indexed)
            if (day is int) at + 1: day,
        },
      );
    }
    throw const FormatException('It is no list of episodes.');
  }

  @override
  String toString() => 'FillerList($count episodes, ${kinds.length} marked)';
}

/// One page of the episodes that Jikan has of an anime, MyAnimeList's:
/// `GET /anime/<id>/episodes`. `mal_id` is an episode's number there.
({Map<int, ({EpisodeKind? kind, int? airDay})> episodes, bool hasMore})
readJikanEpisodes(Object? body) {
  if (body is! Map<String, Object?>) {
    throw const FormatException('The answer is no object.');
  }
  final data = body['data'];
  if (data is! List<Object?>) {
    throw const FormatException('The episodes are in no list.');
  }
  return (
    episodes: {
      for (final entry in data.whereType<Map<String, Object?>>())
        if (entry['mal_id'] case final int number)
          number: (
            kind: switch (entry) {
              {'recap': true} => EpisodeKind.recap,
              {'filler': true} => EpisodeKind.filler,
              _ => null,
            },
            airDay: _dayIn(entry['aired']),
          ),
    },
    hasMore: switch (body['pagination']) {
      {'has_next_page': true} => true,
      _ => false,
    },
  );
}

/// The list on a show's page at animefillerlist.com, whose rows are
/// `<tr class="filler odd" id="eps-26">…<td class="Date">2007-08-09</td></tr>`. A
/// row that is `mixed_canon/filler` is story in part. The site has no word for a
/// recap.
FillerList readFillerPage(String html) {
  var count = 0;
  final kinds = <int, EpisodeKind>{};
  final days = <int, int>{};
  for (final row in _row.allMatches(html)) {
    final number = int.parse(row[2]!);
    if (number != ++count) {
      throw const FormatException('The rows are not numbered through.');
    }
    final says = '${row[1]} ${row[3]}';
    if (_class.firstMatch(says)?[1]?.split(' ').contains('filler') ?? false) {
      kinds[number] = EpisodeKind.filler;
    }
    if (_dayIn(_date.firstMatch(row[4]!)?[1]) case final day?) {
      days[number] = day;
    }
  }
  return FillerList(count: count, kinds: kinds, airDays: days);
}

final _row = RegExp(
  r'<tr\b([^>]*)\bid="eps-(\d{1,5})"([^>]*)>(.*?)</tr>',
  dotAll: true,
);
final _class = RegExp(r'\bclass="([^"]*)"');
final _date = RegExp(r'<td class="Date">\s*(\d{4}-\d\d-\d\d)');

/// The day at the start of [text], such as "2007-02-15T00:00:00+00:00", or null.
int? _dayIn(Object? text) => switch (text) {
  final String said when said.length >= 10 => switch (DateTime.tryParse(
    said.substring(0, 10),
  )) {
    final date? => FillerList.dayOf(date),
    null => null,
  },
  _ => null,
};

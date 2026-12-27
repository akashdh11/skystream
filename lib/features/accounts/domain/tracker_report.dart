/// One thing the trackers are owed, as it waits on the disk (plan 6E, Rulings
/// 6E-R15 and 6E-R16).
library;

import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/features/accounts/domain/sync_ids.dart'
    show EpisodeNumbering, numberingOf;

/// What becomes of a play, as the services are told of it.
///
/// Only [stopped] and [watched] may wait. The other two say where somebody is
/// right now: "paused at 12 %", two hours late, would take the place of a newer
/// one, and losing it costs nothing.
enum WatchEvent {
  started,
  paused,
  stopped('scrobbleStop'),
  watched('markWatched');

  const WatchEvent([this.storedName]);

  /// Its name in a report, as v2 wrote it; null for one that never waits.
  final String? storedName;
}

/// How often one service said no to one report, and when it is asked again.
typedef ReportRefusals = ({int count, DateTime next});

/// A report that waits until each service it is [owed] to has it.
///
/// Its form on the disk is v2's and 3F's, with three names more: `owed`, and
/// `refusals` and `owners`, by service. Their `attempts` and `next` aren't read:
/// they counted each look, the ones without a network too.
final class TrackerReport {
  /// A report of [event] for [item] and its [episode], made [at] a moment.
  ///
  /// It keeps of the title what a service can be told by. A whole one brings
  /// its episode list, its cast and more, up to megabytes.
  TrackerReport({
    required this.key,
    required this.event,
    required MultimediaItem item,
    required Episode? episode,
    required this.progress,
    required this.numbering,
    required this.at,
    required Set<Tracker> owed,
    Map<Tracker, String> owners = const {},
    Set<Tracker> delivered = const {},
    Map<Tracker, ReportRefusals> refusals = const {},
  }) : assert(event.storedName != null, 'only an end of a play may wait'),
       item = MultimediaItem(
         title: item.title,
         url: item.url,
         posterUrl: '',
         contentType: item.contentType,
         tmdbId: item.tmdbId,
         imdbId: item.imdbId,
         syncData: item.syncData,
       ),
       episode = episode == null
           ? null
           : Episode(
               name: episode.name,
               url: episode.url,
               season: episode.season,
               episode: episode.episode,
             ),
       owed = {...owed},
       owners = {...owners},
       delivered = {...delivered},
       refusals = {...refusals};

  /// What tells it from every other: [keyOf].
  final String key;
  final WatchEvent event;
  final MultimediaItem item;
  final Episode? episode;

  /// How far the play was, from 0 to 1.
  final double progress;

  /// What [numberingOf] said of the whole title when the report was made: this
  /// one has neither its list nor its source to judge by.
  final EpisodeNumbering numbering;

  /// When it was made. The queue sets it right for a device whose clock wasn't.
  DateTime at;

  /// The services it still has to go to.
  final Set<Tracker> owed;

  /// Whose it is at each service, the owner of the sign-in it was made under. It
  /// goes to nobody else there. None where nobody knew, which counts as the one
  /// who is signed in when it can be sent: then it is theirs for good.
  final Map<Tracker, String> owners;

  /// The services that have it. None is ever told twice: Trakt would count a
  /// second play.
  final Set<Tracker> delivered;

  final Map<Tracker, ReportRefusals> refusals;

  /// The key of a report of one viewing, [session]: an [event] that comes twice
  /// in it is one report, and a second viewing makes its own.
  ///
  /// The episode's address stands beside its numbers, which are 0 where the
  /// source gives none: a list without numbers would be one episode.
  static String keyOf(
    WatchEvent event,
    MultimediaItem item,
    Episode? episode,
    String session,
  ) =>
      '${event.storedName}|${item.url}|${episode?.season ?? -1}x'
      '${episode?.episode ?? -1}|${episode?.url ?? ''}|$session';

  /// The film or the episode it is about, in whichever viewing, and from
  /// whichever source where the title brings an id.
  String get subject => subjectOf(item, episode);

  /// The [subject] of a report of [item] and [episode].
  static String subjectOf(MultimediaItem item, Episode? episode) {
    final title = '${item.imdbId ?? item.tmdbId ?? item.url}';
    return switch (episode) {
      null => title,
      final it when it.episode > 0 => '$title|${it.season}x${it.episode}',
      final it => '$title|${it.url}',
    };
  }

  Map<String, Object?> toJson() => {
    'key': key,
    'op': event.storedName,
    'progress': progress,
    'lookedUpFit': numbering.lookedUpFit,
    'overall': ?numbering.overall,
    if (numbering.byTmdb) 'byTmdb': true,
    'at': at.millisecondsSinceEpoch,
    'owed': [for (final tracker in owed) tracker.storedName],
    if (owed.any(owners.containsKey))
      'owners': {
        for (final tracker in owed) tracker.storedName: ?owners[tracker],
      },
    'delivered': [for (final tracker in delivered) tracker.storedName],
    if (refusals.isNotEmpty)
      'refusals': {
        for (final MapEntry(key: tracker, value: refusal) in refusals.entries)
          tracker.storedName: [
            refusal.count,
            refusal.next.millisecondsSinceEpoch,
          ],
      },
    'item': {
      'title': item.title,
      'url': item.url,
      'type': item.contentType.name,
      'tmdbId': item.tmdbId,
      'imdbId': item.imdbId,
      'syncData': item.syncData,
    },
    if (episode case final episode?)
      'episode': {
        'name': episode.name,
        'url': episode.url,
        'season': episode.season,
        'number': episode.episode,
      },
  };

  /// The report that [json] holds. One that can't be read throws, and so does one
  /// whose owner can't: it would go to whoever is signed in.
  ///
  /// v2's and 3F's name no services. They get the ones that [owedFor] gives for
  /// the report, without those that have it.
  static TrackerReport fromJson(
    Map<String, Object?> json, {
    required Set<Tracker> Function(TrackerReport report) owedFor,
  }) {
    final item = json['item']! as Map<String, Object?>;
    final episode = json['episode'] as Map<String, Object?>?;
    final kept = MultimediaItem(
      title: item['title'] as String? ?? '',
      url: item['url'] as String? ?? '',
      posterUrl: '',
      contentType: MultimediaItem.parseContentType(item['type'] as String?),
      tmdbId: (item['tmdbId'] as num?)?.toInt(),
      imdbId: item['imdbId'] as String?,
      syncData: (item['syncData'] as Map<String, Object?>?)
          ?.cast<String, String>(),
    );
    final keptEpisode = episode == null
        ? null
        : Episode(
            name: episode['name'] as String? ?? '',
            url: episode['url'] as String? ?? '',
            season: (episode['season'] as num?)?.toInt() ?? 0,
            episode: (episode['number'] as num?)?.toInt() ?? 0,
          );
    final names = json['owed'] as List<Object?>?;
    final owed = _named(names);
    final owners = json['owners'] as Map<String, Object?>? ?? const {};
    final report = TrackerReport(
      key: json['key']! as String,
      event: WatchEvent.values.singleWhere(
        (event) => event.storedName != null && event.storedName == json['op'],
      ),
      item: kept,
      episode: keptEpisode,
      progress: (json['progress'] as num?)?.toDouble() ?? 1.0,
      numbering: _numberingIn(json, kept, keptEpisode),
      at: _timeOf(json['at']),
      owed: owed,
      owners: {
        for (final tracker in owed)
          if (owners.containsKey(tracker.storedName))
            tracker: _ownerIn(owners[tracker.storedName]),
      },
      delivered: _named(json['delivered'] as List<Object?>?),
      refusals: {
        if (json['refusals'] case final Map<String, Object?> counts)
          for (final tracker in Tracker.values)
            if (counts[tracker.storedName] case [
              final int count,
              final int next,
            ])
              tracker: (count: count, next: _timeOf(next)),
      },
    );
    if (names == null) report.owed.addAll(owedFor(report));
    report.owed.removeAll(report.delivered);
    return report;
  }

  /// v2's have none of it, and an update finds them here: what is left of the
  /// title has to say it.
  static EpisodeNumbering _numberingIn(
    Map<String, Object?> json,
    MultimediaItem item,
    Episode? episode,
  ) => switch (json['lookedUpFit']) {
    final bool lookedUpFit => (
      lookedUpFit: lookedUpFit,
      overall: (json['overall'] as num?)?.toInt(),
      byTmdb: json['byTmdb'] == true,
    ),
    _ => numberingOf(item, episode),
  };

  /// Never says what [id] was: the text would be on its way to the log.
  static String _ownerIn(Object? id) => id is String && id.isNotEmpty
      ? id
      : throw const FormatException('an owner that is none');

  static DateTime _timeOf(Object? ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms is num ? ms.toInt() : 0);

  /// The services among [names]. One the app doesn't know is left out.
  static Set<Tracker> _named(List<Object?>? names) => {
    for (final tracker in Tracker.values)
      if (names?.contains(tracker.storedName) ?? false) tracker,
  };
}

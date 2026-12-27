// Made-up downloads for Library's tests (plan 5A, task 5A-9).
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, DubStatus, MultimediaContentType;
import 'package:sky_data/sky_data.dart'
    show DownloadEpisode, DownloadFile, DownloadKey, DownloadRow;

/// A download as the store lists it: a film, unless it is given an [episode] or
/// a [type]. It is finished unless it has another [phase], and its file is its
/// own, [task]`.mp4`, unless it has another. It has no [poster] unless it is
/// given one, since `pumpRouterApp` has nothing to fetch one with.
DownloadRow rowOf(
  String task, {
  String title = 'Sample Film',
  String poster = '',
  String? url,
  MultimediaContentType? type,
  DownloadEpisode? episode,
  DownloadKey? key,
  int? tmdbId,
  String? source,
  String? provider,
  DownloadPhase? phase = DownloadPhase.done,
  DownloadProblem? problem,
  String? file,
  int? total,
  int? received,
  int created = 0,
  int? finished,
}) {
  final address = url ?? 'https://made.test/$title';
  final kind =
      type ??
      (episode == null
          ? MultimediaContentType.movie
          : MultimediaContentType.series);
  return DownloadRow(
    taskId: task,
    key: phase == null
        ? null
        : key ??
              (
                title: address,
                episode: episode == null || kind == MultimediaContentType.movie
                    ? null
                    : '${episode.season}:${episode.episode}:'
                          '${episode.dubStatus.name}:${episode.name}',
              ),
    titleUrl: address,
    title: title,
    posterUrl: poster,
    contentType: kind,
    tmdbId: tmdbId,
    source: source,
    provider: provider,
    episode: episode,
    phase: phase,
    problem: problem,
    file: phase == null ? null : DownloadFile('/saved/${file ?? '$task.mp4'}'),
    totalBytes: total,
    receivedBytes: received,
    createdAtMs: created,
    finishedAtMs: phase == DownloadPhase.done ? finished ?? created : null,
  );
}

/// The entry [number] of [season], called [name].
DownloadEpisode episodeOf(
  int season,
  int number, {
  String name = '',
  DubStatus dub = DubStatus.none,
  bool isPlace = false,
}) => DownloadEpisode(
  name: name,
  url: 'https://made.test/e/$season/$number',
  season: season,
  episode: number,
  numberIsPlace: isPlace,
  dubStatus: dub,
);

/// Every state there is that is on its way, with what it waits for.
const onTheirWay = <(DownloadPhase, DownloadProblem?)>[
  (DownloadPhase.queued, null),
  (DownloadPhase.starting, null),
  (DownloadPhase.running, null),
  (DownloadPhase.paused, null),
  (DownloadPhase.waiting, null),
  (DownloadPhase.waiting, DownloadProblem.noNetwork),
  (DownloadPhase.waiting, DownloadProblem.siteBusy),
  (DownloadPhase.waiting, DownloadProblem.linkExpired),
];

/// A download in every state there is: films, or with [episodes] those of one show.
/// `diskOfEveryState` is the disk they lie on.
List<DownloadRow> everyState({bool episodes = false}) {
  var number = 0;
  DownloadRow row(
    String id, {
    DownloadPhase phase = DownloadPhase.done,
    DownloadProblem? problem,
  }) {
    number++;
    return rowOf(
      id,
      title: episodes ? 'Show' : 'Film',
      type: episodes ? MultimediaContentType.series : null,
      episode: episodes ? episodeOf(1, number, name: 'Rainline') : null,
      phase: phase,
      problem: problem,
      total: 6400000000,
      received: phase == DownloadPhase.done ? null : 800000000,
      finished: phase == DownloadPhase.done ? number : null,
      created: number,
    );
  }

  return [
    for (final (i, (phase, problem)) in onTheirWay.indexed)
      row('way$i', phase: phase, problem: problem),
    row(
      'debrid',
      phase: DownloadPhase.waiting,
      problem: DownloadProblem.debridFetches,
    ),
    for (final problem in DownloadProblem.values)
      row(problem.name, phase: DownloadPhase.failed, problem: problem),
    row('done'),
    row('gone'),
    row('away'),
  ];
}

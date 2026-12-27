// Plan 5A, task 5A-9 (5A-R7, 5A-R8 and 5A-R13): what stands where under
// Library's Downloads.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, DubStatus, MultimediaContentType;
import 'package:sky_data/sky_data.dart' show DownloadEpisode, DownloadRow;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/features/library/application/downloads_list.dart';

import 'support/downloads.dart';

DownloadsList _listOf(
  List<DownloadRow> rows, {
  Map<String, FileLook> looks = const {},
  Set<String> open = const {},
}) => downloadsListOf(ListedDownloads(rows), looks: looks, open: open);

/// The lines of the list as a person tells them apart, from the top.
List<String> _keys(List<DownloadRow> rows, {Set<String> open = const {}}) => [
  for (final entry in _listOf(rows, open: open).entries) entry.key,
];

FileThere _there(int bytes, {int changed = 0}) =>
    FileThere(path: '/x', bytes: bytes, changedAtMs: changed);

/// The one card of [list].
ShowEntry _cardOf(DownloadsList list) =>
    list.entries.whereType<ShowEntry>().single;

/// An episode of the show "Show", whose key is [_show].
DownloadRow _part(
  String task,
  int number, {
  int season = 1,
  String name = '',
  DubStatus dub = DubStatus.none,
  bool isPlace = false,
  DownloadPhase? phase = DownloadPhase.done,
  String? file,
  int? total,
  int created = 0,
  int? finished,
}) => rowOf(
  task,
  title: 'Show',
  episode: episodeOf(season, number, name: name, dub: dub, isPlace: isPlace),
  phase: phase,
  file: file,
  total: total,
  created: created,
  finished: finished,
);

const _show = 'https://made.test/Show';

/// The order of the episodes [entries] in their card.
List<String> _orderOf(List<DownloadEpisode> entries) => _listOf([
  for (final (index, entry) in entries.indexed)
    rowOf('$index', title: 'Show', episode: entry, created: index),
]).episodesOf(_show).toList();

void main() {
  group('the sections', () {
    test('there is nothing without a download, and no head without a row', () {
      expect(_listOf([]).entries, isEmpty);
      expect(_listOf([]).first, isNull);
      expect(_keys([rowOf('a')]), ['head:downloaded', 'task:a']);
      expect(_keys([rowOf('a', phase: DownloadPhase.queued)]), [
        'head:inProgress',
        'task:a',
      ]);
    });

    test('every phase but done is in progress, the oldest first; what is '
        'finished follows, the newest finish first', () {
      final unfinished = [
        for (final phase in DownloadPhase.values)
          if (phase != DownloadPhase.done) phase,
      ];
      expect(
        _keys([
          rowOf('old', created: 90, finished: 100),
          for (final (index, phase) in unfinished.indexed)
            rowOf(phase.name, phase: phase, created: 50 - index),
          rowOf('new', created: 1, finished: 200),
        ]),
        [
          'head:inProgress',
          for (final phase in unfinished.reversed) 'task:${phase.name}',
          'head:downloaded',
          'task:new',
          'task:old',
        ],
      );
    });

    test('rows of one moment keep one order, however the store lists them', () {
      final rows = [
        for (final phase in [DownloadPhase.paused, DownloadPhase.done])
          for (final id in ['a', 'b', 'c'])
            rowOf('$id-${phase.name}', phase: phase, created: 7),
      ];
      expect(_keys(rows), _keys(rows.reversed.toList()));
    });

    test('the summary counts each episode, one that starts as '
        'downloading', () {
      final list = _listOf([
        for (final (index, phase) in [
          DownloadPhase.running,
          DownloadPhase.starting,
          DownloadPhase.queued,
          DownloadPhase.waiting,
          DownloadPhase.paused,
          DownloadPhase.paused,
          DownloadPhase.failed,
          DownloadPhase.done,
        ].indexed)
          _part('$index', index + 1, phase: phase),
        rowOf('film', phase: DownloadPhase.queued, created: 1),
      ]);
      expect(
        list['head:inProgress'],
        const InProgressHead((
          downloading: 2,
          queued: 2,
          waiting: 1,
          paused: 2,
          failed: 1,
        )),
      );
      expect(list['head:downloaded'], isNull);
    });

    test('the sum is of what is on the disk, and a file that a dub and a sub '
        'share counts once', () {
      final rows = [
        rowOf('film', total: 100),
        rowOf('stored', title: 'Another', total: 1000),
        rowOf('gone', title: 'Third', total: 5),
        rowOf('out', title: 'Fourth', total: 5),
        _part('dub', 1, dub: DubStatus.dubbed, file: 'one.mp4', total: 30),
        _part('sub', 1, dub: DubStatus.subbed, file: 'one.mp4', total: 30),
        _part('other', 2, total: 4),
      ];
      final list = _listOf(
        rows,
        looks: {
          'film': _there(200),
          'gone': const FileGone(),
          'out': const FileOutOfReach(),
          'dub': _there(40),
          'sub': _there(40),
        },
      );
      expect(_cardOf(list).bytes, 44);
      expect(list['head:downloaded'], const DownloadedHead(bytes: 1244));
    });

    test('there is no sum where nobody knows a size, and none is on the '
        'disk', () {
      expect(_listOf([rowOf('a')])['head:downloaded'], const DownloadedHead());
      expect(
        _listOf(
          [rowOf('a', total: 5)],
          looks: const {'a': FileGone()},
        )['head:downloaded'],
        const DownloadedHead(),
      );
    });
  });

  group('the button over the list', () {
    QueueAction? of(List<DownloadRow> rows) => _listOf(rows).queueAction;

    test(
      'pauses while anything is to go on, and else goes on with what can',
      () {
        for (final phase in [
          DownloadPhase.queued,
          DownloadPhase.starting,
          DownloadPhase.running,
          DownloadPhase.waiting,
        ]) {
          expect(
            of([
              rowOf('p', phase: DownloadPhase.paused),
              rowOf('a', phase: phase),
            ]),
            QueueAction.pause,
            reason: phase.name,
          );
        }
        expect(
          of([rowOf('p', phase: DownloadPhase.paused)]),
          QueueAction.resume,
        );
        for (final problem in [...DownloadProblem.values, null]) {
          final goesOn = switch (problem) {
            DownloadProblem.noSpace ||
            DownloadProblem.noPermission ||
            DownloadProblem.noNetwork ||
            DownloadProblem.siteBusy ||
            // Its search starts anew when its turn is near.
            DownloadProblem.noLink ||
            // Debrid is asked once more.
            DownloadProblem.debridSignIn ||
            DownloadProblem.debridFetches ||
            DownloadProblem.debridAccount => true,
            _ => false,
          };
          expect(
            of([rowOf('f', phase: DownloadPhase.failed, problem: problem)]),
            goesOn ? QueueAction.resume : null,
            reason: '$problem',
          );
        }
        expect(of([rowOf('done'), rowOf('old', phase: null)]), isNull);
      },
    );

    test('is part of what makes a list another, also for an episode in a '
        'closed card', () {
      List<DownloadRow> rows(DownloadProblem problem) => [
        _part('a', 1, phase: DownloadPhase.failed),
        rowOf(
          'b',
          title: 'Show',
          url: _show,
          episode: episodeOf(1, 2),
          phase: DownloadPhase.failed,
          problem: problem,
        ),
      ];
      final dead = _listOf(rows(DownloadProblem.linkExpired));
      final busy = _listOf(rows(DownloadProblem.siteBusy));
      expect(dead.entries, busy.entries);
      expect(dead, isNot(busy));
    });
  });

  group('the first button of a row', () {
    RowAction? of(DownloadRow row, {FileLook? look, bool opens = true}) =>
        (_listOf([row], looks: {row.taskId: ?look}).entries.last
                as DownloadEntry)
            .action(opens: opens);

    test('is what can be done about how it stands', () {
      expect(of(rowOf('a')), RowAction.play);
      expect(of(rowOf('a'), look: const FileGone()), RowAction.again);
      expect(
        of(rowOf('a'), look: const FileGone(), opens: false),
        RowAction.play,
      );
      expect(of(rowOf('a'), look: const FileOutOfReach()), isNull);
      expect(of(rowOf('a', phase: DownloadPhase.waiting)), RowAction.pause);
      expect(of(rowOf('a', phase: DownloadPhase.paused)), RowAction.resume);
      expect(of(rowOf('a', phase: DownloadPhase.failed)), RowAction.retry);
      for (final problem in DownloadProblem.values) {
        final row = rowOf('a', phase: DownloadPhase.failed, problem: problem);
        // A dead link or a missing one is looked for again.
        final isAnother = problem == DownloadProblem.unsupported;
        expect(
          of(row),
          isAnother ? RowAction.again : RowAction.retry,
          reason: '$problem',
        );
        expect(of(row, opens: false), isAnother ? isNull : RowAction.retry);
      }
    });
  });

  group('the place of one that is done', () {
    DownloadsList list(Set<String> done, {Set<String> open = const {}}) =>
        _listOf([
          for (final (index, task) in ['a', 'b', 'c'].indexed)
            rowOf(
              task,
              title: task,
              phase: done.contains(task) ? null : DownloadPhase.running,
              created: index,
              finished: 99,
            ),
          _part('e1', 1, phase: DownloadPhase.running, created: 10),
          _part(
            'e2',
            2,
            phase: done.contains('e2')
                ? DownloadPhase.done
                : DownloadPhase.running,
            created: 11,
          ),
          rowOf('z', title: 'z', phase: DownloadPhase.paused, created: 12),
        ], open: open);

    test('is taken by the next one in progress, past those that are done with '
        'it', () {
      final before = list({});
      String? after(String key, Set<String> done) =>
          list(done).successorOf(key, before: before);
      expect(after('task:a', {'a'}), 'task:b');
      expect(after('task:a', {'a', 'b'}), 'task:c');
      expect(after('task:c', {'c'}), 'show:$_show');
      expect(after('task:a', {'b'}), isNull, reason: 'it is where it was');
      expect(after('task:gone', {'a'}), isNull);
    });

    test('stays with an episode in an open card', () {
      final before = list({}, open: {_show});
      expect(
        list({'e2'}, open: {_show}).successorOf('task:e2', before: before),
        isNull,
      );
    });

    test('is nobody else\'s after the last one', () {
      final before = _listOf([
        rowOf('a', phase: DownloadPhase.running),
        rowOf('f', finished: 3),
      ]);
      final now = _listOf([rowOf('a', finished: 9), rowOf('f', finished: 3)]);
      expect(now.successorOf('task:a', before: before), isNull);
    });
  });

  group('a show', () {
    test('has a card from its second download on, closed at first, and its '
        'episodes under it when it is open', () {
      expect(_keys([_part('a', 1)]), ['head:downloaded', 'task:a']);
      final two = [_part('b', 2), _part('a', 1)];
      expect(_keys(two), ['head:downloaded', 'show:$_show']);
      expect(_keys(two, open: {_show, 'another'}), [
        'head:downloaded',
        'show:$_show',
        'task:a',
        'task:b',
      ]);
      expect(
        _cardOf(_listOf(two)),
        const ShowEntry(
          show: _show,
          title: 'Show',
          posterUrl: '',
          episodes: 2,
          done: 2,
          failed: 0,
          isOpen: false,
        ),
      );
    });

    test('is in progress until all its episodes are done, at the place of its '
        'oldest unfinished one, and says how many are done and failed', () {
      final rows = [
        rowOf('first', phase: DownloadPhase.paused, created: 10),
        _part('done', 1, created: 1, finished: 99, total: 7),
        _part('late', 3, phase: DownloadPhase.running, created: 40, total: 9),
        _part('failed', 2, phase: DownloadPhase.failed, created: 20),
        rowOf('last', title: 'B', phase: DownloadPhase.queued, created: 30),
        rowOf('film', title: 'C'),
      ];
      expect(_keys(rows), [
        'head:inProgress',
        'task:first',
        'show:$_show',
        'task:last',
        'head:downloaded',
        'task:film',
      ]);
      final card = _cardOf(_listOf(rows));
      expect(
        (card.episodes, card.done, card.failed, card.bytes),
        (3, 1, 1, 7),
        reason: 'of an unfinished one nothing is on the disk yet',
      );
    });

    test('that is all done is at the place of its newest finish', () {
      expect(
        _keys([
          rowOf('before', finished: 60),
          rowOf('after', title: 'B', finished: 40),
          _part('a', 1, finished: 10),
          _part('b', 2, finished: 50),
        ]),
        ['head:downloaded', 'task:before', 'show:$_show', 'task:after'],
      );
    });

    test('is one by its TMDB number and kind, wherever it was saved from; '
        'films never are, nor a film and a show of one number', () {
      DownloadRow of(
        String task,
        MultimediaContentType type, {
        String? source,
        int number = 1,
      }) => rowOf(
        task,
        title: 'By $task',
        type: type,
        tmdbId: 5,
        source: source,
        episode: episodeOf(1, number),
      );
      const series = MultimediaContentType.series;
      const movie = MultimediaContentType.movie;
      final list = _listOf([
        of('a', series),
        of('b', MultimediaContentType.anime, number: 2),
        of('film', movie),
        of('copy', movie),
        of('ani', series, source: 'anilist'),
        of('list', series, source: 'anilist', number: 2),
      ]);
      expect(list.episodesOf('tmdb:tv:5'), ['a', 'b']);
      expect(
        {for (final entry in list.entries) entry.key},
        {
          'head:downloaded',
          'show:tmdb:tv:5',
          'task:film',
          'task:copy',
          'task:ani',
          'task:list',
        },
        reason: "a number from one of v2's AniList pages says nothing",
      );
    });

    test('has one card when only some of its rows know its number, as long as '
        'they know one', () {
      DownloadRow of(String task, int number, {int? tmdbId}) => rowOf(
        task,
        url: 'https://made.test/show',
        episode: episodeOf(1, number),
        tmdbId: tmdbId,
      );
      final late = [of('a', 1), of('b', 2, tmdbId: 5), of('c', 3)];
      for (final rows in [
        late,
        [...late.reversed],
      ]) {
        final list = _listOf(rows);
        expect(_cardOf(list).show, 'tmdb:tv:5');
        expect(list.episodesOf('tmdb:tv:5'), ['a', 'b', 'c']);
      }
      final two = _listOf([...late, of('d', 4, tmdbId: 6)]);
      expect(two.episodesOf('https://made.test/show'), ['a', 'c']);
      expect(
        [two.rowOf('b'), two.rowOf('d')],
        ['task:b', 'task:d'],
        reason: 'nobody knows which of the two numbers the others have',
      );
    });

    test('typed as a film whose entries have keys of their own is a show', () {
      final rows = [
        for (final number in [1, 2])
          rowOf(
            '$number',
            title: 'Show',
            type: MultimediaContentType.movie,
            episode: episodeOf(1, number),
            key: (title: _show, episode: '1:$number:none'),
          ),
      ];
      expect(_keys(rows), ['head:downloaded', 'show:$_show']);
    });

    test('has two files of one episode as two episodes', () {
      final list = _listOf([_part('x', 1), _part('y', 1, file: 'y.mkv')]);
      expect(_cardOf(list).episodes, 2);
      expect(list.episodesOf(_show), ['x', 'y']);
    });

    test('takes its name and poster from its newest download', () {
      DownloadRow of(String title, int created) => rowOf(
        title,
        title: title,
        poster: 'https://made.test/$title.jpg',
        episode: episodeOf(1, created),
        tmdbId: 5,
        created: created,
      );
      for (final rows in [
        [of('Old', 1), of('New', 2)],
        [of('New', 2), of('Old', 1)],
      ]) {
        final card = _cardOf(_listOf(rows));
        expect(
          (card.title, card.posterUrl),
          ('New', 'https://made.test/New.jpg'),
        );
      }
    });
  });

  group("a show's episodes are in the order they are watched in:", () {
    test('season, number, dub before sub, name, and season 0 last', () {
      expect(
        _orderOf([
          episodeOf(0, 1),
          episodeOf(2, 1),
          episodeOf(1, 10),
          episodeOf(1, 2, name: 'B'),
          episodeOf(1, 2, name: 'A'),
          episodeOf(1, 1, dub: DubStatus.subbed),
          episodeOf(1, 1, dub: DubStatus.dubbed),
        ]),
        ['6', '5', '4', '3', '2', '1', '0'],
      );
    });

    test('by name without a number, a number in it as a number', () {
      expect(
        _orderOf([
          episodeOf(0, 0, name: 'Episode 10'),
          episodeOf(0, 1, name: 'episode 2', isPlace: true),
          episodeOf(0, 0, name: 'Episode 2 Part 11'),
          episodeOf(0, 9, name: 'Episode 02 Part 3', isPlace: true),
          episodeOf(0, 0, name: 'Bonus'),
          episodeOf(1, 3),
        ]),
        ['5', '4', '1', '3', '2', '0'],
      );
    });

    test('by its place where it has neither', () {
      expect(
        _orderOf([
          episodeOf(1, 11, isPlace: true),
          episodeOf(1, 2, isPlace: true),
        ]),
        ['1', '0'],
      );
    });
  });

  group('an episode is called', () {
    EpisodeLabel? labelOf(DownloadEpisode? episode) =>
        (_listOf([
                  rowOf(
                    'a',
                    type: MultimediaContentType.series,
                    episode: episode,
                    key: (title: 'x', episode: 'y'),
                  ),
                ])['task:a']!
                as DownloadEntry)
            .episode;

    test('by its season, its number and its name, as far as it has them', () {
      expect(labelOf(episodeOf(2, 5, name: ' The Ash Road ')), (
        season: 2,
        number: 5,
        name: 'The Ash Road',
        voice: DubStatus.none,
      ));
      expect(labelOf(episodeOf(0, 12, name: 'Rainline')), (
        season: null,
        number: 12,
        name: 'Rainline',
        voice: DubStatus.none,
      ));
      expect(labelOf(episodeOf(2, 5)), (
        season: 2,
        number: 5,
        name: null,
        voice: DubStatus.none,
      ));
      expect(labelOf(null), isNull);
      expect(labelOf(episodeOf(0, 0)), isNull);
    });

    test('by its voice too, where the provider tells a dub from a sub', () {
      for (final voice in [DubStatus.dubbed, DubStatus.subbed]) {
        expect(labelOf(episodeOf(2, 5, dub: voice)), (
          season: 2,
          number: 5,
          name: null,
          voice: voice,
        ));
        expect(
          labelOf(episodeOf(1, 5, name: 'OVA', isPlace: true, dub: voice)),
          (season: null, number: null, name: 'OVA', voice: voice),
        );
        expect(labelOf(episodeOf(0, 0, dub: voice)), (
          season: null,
          number: null,
          name: null,
          voice: voice,
        ));
      }
    });

    test('by its name alone without a number of its own, and by its place '
        'without either', () {
      expect(labelOf(episodeOf(1, 5, name: 'Finale', isPlace: true)), (
        season: null,
        number: null,
        name: 'Finale',
        voice: DubStatus.none,
      ));
      expect(labelOf(episodeOf(1, 5, isPlace: true)), (
        season: 1,
        number: 5,
        name: null,
        voice: DubStatus.none,
      ));
    });

    test('without a name that only says the number again', () {
      for (final name in [
        'Episode 5',
        'EPISODE 05',
        'Ep. 5',
        'E5',
        '5',
        '#5',
        'S2 E5',
        'S02E05',
        'Season 2 Episode 5',
        'एपिसोड 5',
        'ಸಂಚಿಕೆ 5',
      ]) {
        expect(
          labelOf(episodeOf(2, 5, name: name))?.name,
          isNull,
          reason: name,
        );
      }
      for (final name in [
        'Episode 17',
        'Room 5',
        'Episode 5: Home',
        'Episode 5.5',
        'S1 E5',
        '15',
      ]) {
        expect(labelOf(episodeOf(2, 5, name: name))?.name, name);
      }
    });

    test('not at all for a film, though v2 kept its entry', () {
      final list = _listOf([
        rowOf(
          'a',
          type: MultimediaContentType.movie,
          episode: episodeOf(1, 1, name: 'Full movie'),
        ),
      ]);
      expect((list['task:a']! as DownloadEntry).episode, isNull);
    });
  });

  group('a row says', () {
    DownloadEntry entryOf(DownloadRow row, [FileLook? look]) =>
        _listOf([row], looks: {row.taskId: ?look})['task:${row.taskId}']!
            as DownloadEntry;

    test('how it stands, and of a finished one what the disk says', () {
      for (final (phase, stand) in [
        (DownloadPhase.queued, DownloadStand.queued),
        (DownloadPhase.starting, DownloadStand.starting),
        (DownloadPhase.running, DownloadStand.downloading),
        (DownloadPhase.waiting, DownloadStand.waiting),
        (DownloadPhase.paused, DownloadStand.paused),
        (DownloadPhase.failed, DownloadStand.failed),
      ]) {
        final entry = entryOf(
          rowOf('a', phase: phase, total: 9, received: 3),
          _there(9),
        );
        expect((entry.stand, entry.bytes), (stand, null));
      }
      final row = rowOf('a', total: 9);
      for (final (look, stand, bytes) in [
        (null, DownloadStand.completed, 9),
        (_there(12), DownloadStand.completed, 12),
        (const FileGone(), DownloadStand.gone, null),
        (const FileOutOfReach(), DownloadStand.outOfReach, null),
      ]) {
        final entry = entryOf(row, look);
        expect((entry.stand, entry.bytes), (stand, bytes));
      }
    });

    test('why it failed or waits', () {
      expect(
        entryOf(
          rowOf(
            'a',
            phase: DownloadPhase.failed,
            problem: DownloadProblem.noSpace,
          ),
        ).problem,
        DownloadProblem.noSpace,
      );
    });

    test('that it is finished when it is from before schema 4, and two '
        'episodes of then are a show', () {
      final old = rowOf('a', phase: null, created: 5);
      expect(entryOf(old).stand, DownloadStand.completed);
      expect(
        entryOf(old, const FileOutOfReach()).stand,
        DownloadStand.outOfReach,
      );
      expect(
        _keys([
          rowOf('film', phase: null, created: 5),
          rowOf('copy', phase: null, created: 6),
          _part('x', 1, phase: null, created: 7),
          _part('y', 2, created: 1, finished: 1),
        ]),
        ['head:downloaded', 'show:$_show', 'task:copy', 'task:film'],
      );
    });
  });

  group('equal are', () {
    test('two entries only when everything that is drawn is', () {
      EpisodeLabel label({
        int season = 1,
        int number = 2,
        String name = 'A',
        DubStatus voice = DubStatus.none,
      }) => (season: season, number: number, name: name, voice: voice);
      DownloadEntry entry({
        String taskId = 'a',
        String title = 'T',
        String posterUrl = 'p',
        bool isEpisode = true,
        EpisodeLabel? episode,
        String? show = 's',
        DownloadStand stand = DownloadStand.failed,
        DownloadProblem? problem = DownloadProblem.noSpace,
        int? bytes = 1,
      }) => DownloadEntry(
        taskId: taskId,
        title: title,
        posterUrl: posterUrl,
        episode: isEpisode ? episode ?? label() : null,
        show: show,
        stand: stand,
        problem: problem,
        bytes: bytes,
      );
      ShowEntry card({
        String show = 's',
        String title = 'T',
        String posterUrl = 'p',
        int episodes = 3,
        int done = 1,
        int failed = 1,
        int? bytes = 1,
        bool isOpen = false,
      }) => ShowEntry(
        show: show,
        title: title,
        posterUrl: posterUrl,
        episodes: episodes,
        done: done,
        failed: failed,
        bytes: bytes,
        isOpen: isOpen,
      );
      final different = <DownloadsEntry>[
        entry(),
        entry(taskId: 'b'),
        entry(title: 'U'),
        entry(posterUrl: 'q'),
        entry(episode: label(season: 2)),
        entry(episode: label(number: 3)),
        entry(episode: label(name: 'B')),
        entry(episode: label(voice: DubStatus.dubbed)),
        entry(isEpisode: false),
        entry(show: null),
        entry(stand: DownloadStand.waiting),
        entry(problem: null),
        entry(bytes: 2),
        card(),
        card(show: 't'),
        card(title: 'U'),
        card(posterUrl: 'q'),
        card(episodes: 4),
        card(done: 2),
        card(failed: 0),
        card(bytes: null),
        card(isOpen: true),
        const DownloadedHead(),
        const DownloadedHead(bytes: 1),
        for (var i = 0; i < 6; i++)
          InProgressHead((
            downloading: i == 1 ? 1 : 0,
            queued: i == 2 ? 1 : 0,
            waiting: i == 3 ? 1 : 0,
            paused: i == 4 ? 1 : 0,
            failed: i == 5 ? 1 : 0,
          )),
      ];
      expect(different.toSet(), hasLength(different.length));
      expect(entry(), entry());
      expect(card(), card());
    });

    test('two states of the store that differ in what an unfinished one has '
        'received, and in nothing else', () {
      ListedDownloads of({
        int received = 1,
        int total = 9,
        DownloadPhase phase = DownloadPhase.running,
      }) => ListedDownloads([
        rowOf('a', phase: phase, received: received, total: total),
      ]);
      expect(of(), of(received: 2));
      expect(of(), of(total: 10));
      expect(of(), isNot(of(phase: DownloadPhase.paused)));
      const done = DownloadPhase.done;
      expect(of(phase: done), isNot(of(phase: done, total: 10)));
    });

    test('two lists only when their closed cards hold the same episodes', () {
      final one = _listOf([_part('a', 1), _part('b', 2)]);
      expect(one, _listOf([_part('b', 2), _part('a', 1)]));
      expect(one, isNot(_listOf([_part('a', 1), _part('c', 2)])));
    });
  });

  group('focus on a row that goes finds', () {
    final film = rowOf('film', finished: 90);
    final other = rowOf('other', title: 'B', finished: 1);
    final one = _part('a', 1, finished: 50);
    final two = _part('b', 2, finished: 50);
    const open = {_show};

    String? after(
      String key,
      List<DownloadRow> before,
      List<DownloadRow> now, {
      Set<String> openBefore = const {},
      Set<String> openNow = const {},
    }) => _listOf(
      now,
      open: openNow,
    ).standInFor(key, before: _listOf(before, open: openBefore));

    test('itself while it is there, wherever', () {
      expect(after('task:film', [film], [film, other]), 'task:film');
    });

    test('the card it went into, when its show gets a second episode or is '
        'closed', () {
      expect(after('task:a', [film, one], [film, one, two]), 'show:$_show');
      expect(
        after('task:b', [one, two, other], [one, two, other], openBefore: open),
        'show:$_show',
      );
    });

    test('the one episode left of its card', () {
      expect(after('show:$_show', [film, one, two], [film, two]), 'task:b');
      expect(
        after(
          'task:a',
          [film, one, two],
          [film, two],
          openBefore: open,
          openNow: open,
        ),
        'task:b',
      );
    });

    test('the next row, else the one before, and no head', () {
      expect(after('task:film', [film, other], [other]), 'task:other');
      expect(after('task:other', [film, other], [film]), 'task:film');
      expect(
        after('show:$_show', [film, one, two, other], [film, other]),
        'task:other',
      );
      expect(after('task:film', [film], []), isNull);
      expect(after('task:who', [film], [film]), isNull);
    });
  });

  group('focus on a row that the person deletes goes to', () {
    final film = rowOf('film', finished: 90);
    final other = rowOf('other', title: 'B', finished: 1);
    final parts = [_part('a', 1), _part('b', 2), _part('c', 3)];

    String? heir(
      String key,
      List<DownloadRow> before,
      Set<String> going, {
      bool isOpen = true,
    }) {
      final open = isOpen ? {_show} : const <String>{};
      final was = _listOf(before, open: open);
      return _listOf([
        for (final row in before)
          if (!going.contains(row.taskId)) row,
      ], open: open).heirOf(key, before: was);
    }

    test('the next row, else the one before, else nowhere', () {
      expect(heir('task:film', [film, other], {'film'}), 'task:other');
      expect(heir('task:other', [film, other], {'other'}), 'task:film');
      expect(heir('task:film', [film], {'film'}), isNull);
      expect(heir('task:film', [film, other], {'film', 'other'}), isNull);
    });

    test('the next episode, and after the last one the one before', () {
      final rows = [film, ...parts, other];
      expect(heir('task:a', rows, {'a'}), 'task:b');
      expect(heir('task:a', rows, {'a', 'b'}), 'task:c');
      expect(heir('task:c', rows, {'c'}), 'task:b');
      // One is left, which is a row of its own.
      expect(heir('task:c', rows, {'b', 'c'}), 'task:a');
      expect(heir('task:b', rows, {'b', 'c'}), 'task:a');
    });

    test('what follows its show, when all of it goes', () {
      final rows = [film, ...parts, other];
      for (final isOpen in [true, false]) {
        for (final key in ['show:$_show', if (isOpen) 'task:b']) {
          expect(
            heir(key, rows, {'a', 'b', 'c'}, isOpen: isOpen),
            'task:other',
          );
        }
      }
    });

    test('itself, when it had to stay', () {
      expect(heir('task:film', [film, other], {'other'}), 'task:film');
    });
  });

  test('an entry is found by its key, at its place', () {
    final list = _listOf([_part('a', 1), _part('b', 2)], open: {_show});
    for (final (place, entry) in list.entries.indexed) {
      expect(list[entry.key], same(entry));
      expect(list.placeOf(entry.key), place);
    }
    expect(list.first, 'show:$_show');
    expect((list['task:a']! as DownloadEntry).show, _show);
  });
}

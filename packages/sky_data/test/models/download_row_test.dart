// The light row of a download, and downloadRowFor: which row belongs to an
// entry of a title's list. A row keeps the id it was saved with, and lists
// change. Every name and address here is made up.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

const _address = 'https://series.example/show/7';

Episode _entry(
  String name, {
  int season = 1,
  int number = 1,
  DubStatus dub = DubStatus.none,
  String? url,
  bool numberIsPlace = false,
}) => Episode(
  name: name,
  url: url ?? 'https://series.example/watch/$name',
  season: season,
  episode: number,
  numberIsPlace: numberIsPlace,
  dubStatus: dub,
);

MultimediaItem _show(List<Episode> entries, {String url = _address}) =>
    MultimediaItem(
      title: 'Sample Show',
      url: url,
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: entries,
    );

final MultimediaItem _film = MultimediaItem(
  title: 'Sample Film',
  url: 'https://films.example/film/42',
  posterUrl: '',
);

/// The row of [episode], saved while its title was [item].
DownloadRow _saved(
  MultimediaItem item,
  Episode? episode, {
  String id = 'task',
  DownloadKey? key,
  DownloadPhase? phase = DownloadPhase.done,
  int at = 1000,
}) => DownloadRow(
  taskId: id,
  key: key ?? downloadKeyOf(item, episode),
  titleUrl: item.url,
  title: item.title,
  posterUrl: item.posterUrl,
  contentType: item.contentType,
  episode: episode == null ? null : DownloadEpisode.fromEpisode(episode),
  phase: phase,
  createdAtMs: at,
);

/// The task id of the row of [rows] that is [episode] of [item] today. The index
/// has to say the same.
String? _found(
  List<DownloadRow> rows,
  MultimediaItem item, [
  Episode? episode,
]) {
  final key = downloadKeyOf(item, episode);
  final row = downloadRowFor(rows, key, episode);
  expect(DownloadRowIndex(rows).rowFor(key, episode), same(row));
  return row?.taskId;
}

void main() {
  group('downloadRowFor', () {
    final hindi = _entry('Episode 1 Hindi');
    final english = _entry('Episode 1 English');
    final second = _entry('Episode 2', number: 2);

    test('finds an entry by its id, though its name or address changed', () {
      final rows = [
        _saved(_show([hindi, second]), hindi),
      ];
      final renamed = _entry('Pilot', url: 'https://series.example/moved');
      expect(_found(rows, _show([hindi, second]), hindi), 'task');
      expect(_found(rows, _show([renamed, second]), renamed), 'task');
      expect(_found(rows, _show([hindi, second]), second), isNull);
    });

    test('finds it when a second dub of the same number turned up later', () {
      final rows = [
        _saved(_show([hindi, second]), hindi),
      ];
      final now = _show([hindi, english, second]);
      expect(
        downloadKeyOf(now, hindi),
        isNot(rows.single.key),
        reason: 'the page asks by another id now',
      );
      expect(_found(rows, now, hindi), 'task');
      expect(_found(rows, now, english), isNull);

      // And the other way: the second one went.
      final both = [_saved(now, hindi)];
      expect(_found(both, _show([hindi, second]), hindi), 'task');
    });

    test('of two entries that differ only in their name, finds the one that '
        'is saved', () {
      final show = _show([hindi, english]);
      final rows = [_saved(show, hindi)];
      expect(_found(rows, show, hindi), 'task');
      expect(_found(rows, show, english), isNull);
    });

    test('does not find an entry whose name changed, when its id did too', () {
      final rows = [
        _saved(_show([hindi, english]), hindi),
      ];
      final renamed = _entry('Episode 1 (Hindi)');
      expect(_found(rows, _show([renamed, english]), renamed), isNull);
    });

    test('does not take a dub for a sub, or another season or number', () {
      final dub = _entry('Special', dub: DubStatus.dubbed);
      final sub = _entry('Special', dub: DubStatus.subbed);
      final later = _entry('Special', season: 2, dub: DubStatus.dubbed);
      final next = _entry('Special', number: 2, dub: DubStatus.dubbed);
      final show = _show([dub, sub, later, next]);
      final rows = [_saved(show, dub)];
      expect(_found(rows, show, dub), 'task');
      for (final other in [sub, later, next]) {
        expect(_found(rows, show, other), isNull);
      }
    });

    test('an entry without a number goes by its address', () {
      final one = _entry('Special', number: 0, url: 'https://x.example/1');
      final two = _entry('Special', number: 0, url: 'https://x.example/2');
      final show = _show([one, two]);
      final rows = [_saved(show, one)];
      expect(_found(rows, show, one), 'task');
      expect(_found(rows, show, two), isNull);
    });

    group("v2's download of an entry that v2 counted, and didn't say so,", () {
      final counted = _entry('Making of', number: 13, url: 'cs3data:c2FtcGxl');
      final rows = [
        _saved(
          _show([counted]),
          counted,
          key: (title: _address, episode: '1:13:none:Making of'),
        ),
      ];

      test('is found by its address, its name and its dub', () {
        Episode today({
          String name = 'Making of',
          String url = 'cs3data:c2FtcGxl',
          DubStatus dub = DubStatus.none,
        }) => _entry(name, number: 2, url: url, dub: dub, numberIsPlace: true);
        String? found(Episode entry) => _found(rows, _show([entry]), entry);

        expect(found(today()), 'task');
        expect(found(today(name: 'Trailer')), isNull);
        expect(found(today(url: 'cs3data:b3RoZXI=')), isNull);
        expect(found(today(dub: DubStatus.dubbed)), isNull);
      });

      test('is not the real one of that number, which has its own', () {
        final real = _entry('Episode 13', number: 13, url: 'cs3data:cmVhbA==');
        final now = _show([real, counted]);
        expect(_found(rows, _show([real]), real), isNull);
        expect(_found(rows, now, real), isNull);
        final own = _saved(
          now,
          real,
          id: 'own',
          key: (title: _address, episode: '1:13:none:Episode 13'),
        );
        expect(_found([...rows, own], _show([real]), real), 'own');
      });
    });

    group("in a list without numbers, whose newest is always the first,", () {
      /// The match of [day], at [place] in the list, where it is counted.
      Episode match(String day, int place, {bool numberIsPlace = true}) =>
          _entry(
            'Full match',
            number: place,
            url: 'https://series.example/watch/$day',
            numberIsPlace: numberIsPlace,
          );

      test("Monday's doesn't get the file of Sunday's, which is found where it "
          'is now', () {
        final sunday = match('sunday', 1);
        final rows = [
          _saved(_show([sunday]), sunday),
        ];
        final [monday, before] = [match('monday', 1), match('sunday', 2)];
        final now = _show([monday, before]);
        expect(_found(rows, now, monday), isNull);
        expect(_found(rows, now, before), 'task');
      });

      test("not when the row doesn't say that Sunday's was only counted, as "
          "v2's don't", () {
        final sunday = match('sunday', 1, numberIsPlace: false);
        final rows = [
          _saved(_show([sunday]), sunday),
        ];
        final monday = match('monday', 1);
        expect(
          _found(rows, _show([monday, match('sunday', 2)]), monday),
          isNull,
        );
      });

      test("and not when the provider has begun to number it, and Monday's is "
          'its number 1', () {
        final sunday = match('sunday', 1);
        final rows = [
          _saved(_show([sunday]), sunday),
        ];
        final monday = match('monday', 1, numberIsPlace: false);
        expect(_found(rows, _show([monday]), monday), isNull);
      });
    });

    test('a film goes by its id, whatever its one entry is called', () {
      final entry = _entry('Sample Film');
      MultimediaItem listing(Episode entry) =>
          _film.copyWith(episodes: [entry]);
      final rows = [_saved(listing(entry), entry)];
      expect(_found(rows, listing(entry), entry), 'task');
      expect(_found(rows, _film), 'task');
      final other = _entry('Watch now', url: 'https://films.example/other');
      expect(_found(rows, listing(other), other), 'task');
      expect(
        _found(rows, _film.copyWith(url: 'https://films.example/film/43')),
        isNull,
      );
      // Saved while its page listed two, so it is one of them, and nobody can
      // say that it is the film.
      final two = _film.copyWith(episodes: [entry, second]);
      expect(_found([_saved(two, entry)], _film), isNull);
      expect(_found([_saved(two, entry)], listing(entry), entry), isNull);
    });

    test('finds an entry that was saved while it was the only one of a title '
        'typed as a film', () {
      final part = _entry('Part 1');
      final next = _entry('Part 2', number: 2);
      final rows = [
        _saved(_film.copyWith(episodes: [part]), part),
      ];
      final now = _film.copyWith(episodes: [part, next]);
      expect(_found(rows, now, part), 'task');
      expect(_found(rows, now, next), isNull);
    });

    test("finds no other title's row, and none that has no id yet", () {
      final show = _show([hindi, second]);
      final other = _show([
        hindi,
        second,
      ], url: 'https://series.example/show/8');
      expect(_found([_saved(other, hindi)], show, hindi), isNull);
      final old = DownloadRow(
        taskId: 'old',
        titleUrl: _address,
        title: 'Sample Show',
        posterUrl: '',
        contentType: MultimediaContentType.series,
        episode: DownloadEpisode.fromEpisode(hindi),
        createdAtMs: 1,
      );
      expect(_found([old], show, hindi), isNull);
      expect(_found(const [], show, hindi), isNull);
    });

    test(
      'of several, the same id wins, then a finished one, then the newest',
      () {
        final before = _show([hindi, second]);
        final now = _show([hindi, english, second]);
        const done = DownloadPhase.done;
        const failed = DownloadPhase.failed;

        // Saved again since the English one is there: that id is today's.
        final sameId = _saved(now, hindi, id: 'same id', phase: failed, at: 1);
        final finished = _saved(before, hindi, id: 'finished', at: 2);
        expect(_found([finished, sameId], now, hindi), 'same id');
        expect(_found([sameId, finished], now, hindi), 'same id');

        final rows = [
          _saved(before, hindi, id: 'newest', phase: failed, at: 9),
          _saved(before, hindi, id: 'older', phase: done, at: 3),
          _saved(before, hindi, id: 'newer', phase: done, at: 4),
        ];
        for (final order in [rows, rows.reversed.toList()]) {
          expect(_found(order, before, hindi), 'newer');
          expect(_found(order, now, hindi), 'newer');
        }
        expect(_found([rows.first], before, hindi), 'newest');
      },
    );
  });

  test('the index says the same as a look at every row, whatever is saved and '
      'whatever the list has become', () {
    final random = Random(11);
    Episode any() => _entry(
      'Name ${random.nextInt(3)}',
      season: random.nextInt(2),
      number: random.nextInt(3),
      dub: DubStatus.values[random.nextInt(2)],
      url: const [
        '',
        'https://a.example/1',
        'https://a.example/2',
      ][random.nextInt(3)],
      numberIsPlace: random.nextInt(4) == 0,
    );
    var hits = 0;
    for (var round = 0; round < 300; round++) {
      final before = _show([for (var at = 0; at < 5; at++) any()]);
      final now = _show([
        for (final entry in before.episodes!)
          if (random.nextInt(3) > 0) entry,
        for (var at = 0; at < 3; at++) any(),
      ]);
      final rows = [
        for (final (at, entry) in before.episodes!.indexed)
          _saved(
            before,
            random.nextInt(6) == 0 ? null : entry,
            key: random.nextInt(6) == 0
                ? (title: _address, episode: '-')
                : null,
            id: 'task $at',
            phase: random.nextBool()
                ? DownloadPhase.done
                : DownloadPhase.paused,
            at: random.nextInt(3),
          ),
      ];
      for (final entry in now.episodes!) {
        if (_found(rows, now, entry) != null) hits++;
      }
      _found(rows, now);
    }
    expect(hits, greaterThan(300));
  });

  test("a row's text has no address in it", () {
    const row = DownloadRow(
      taskId: 'task',
      key: (
        title: 'https://series.example/part-of-an-address',
        episode: 'cs3data:part-of-an-address:Pilot:none',
      ),
      titleUrl: 'https://series.example/part-of-an-address',
      title: 'Sample Show',
      posterUrl: 'https://img.example/part-of-an-address.jpg',
      contentType: MultimediaContentType.series,
      source: 'addon',
      addonUrl: 'https://addon.example/part-of-an-address/manifest.json',
      addonType: 'series',
      episode: DownloadEpisode(
        name: 'Pilot',
        url: 'https://series.example/part-of-an-address/1',
      ),
      createdAtMs: 1,
    );
    expect('$row', contains('Sample Show'));
    expect('$row', contains('Pilot'));
    expect('$row', isNot(contains('part-of-an-address')));
  });
}

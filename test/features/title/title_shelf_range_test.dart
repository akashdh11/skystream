// Which episodes of its season a title page shows (plan 4C, Task 4C-1; 4C-R1 to
// R4 and R8): the range, the order, and Sub or Dub. It opens at the right twenty
// and shows no others before them; after that only the person moves it. What a
// range is, is episode_shelf_test.dart's to test.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show EpisodeMark, PrefKeys, Preferences, episodeMarkKey;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import '../../app/support/test_preferences.dart';
import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _sub = DubStatus.subbed;
const _dub = DubStatus.dubbed;

List<Episode> _season(
  int count, {
  int season = 1,
  DubStatus dub = DubStatus.none,
}) => [
  for (var n = 1; n <= count; n++)
    Episode(
      name: 'Name $n',
      url: 'https://site.test/$season/$n/${dub.name}',
      season: season,
      episode: n,
      dubStatus: dub,
    ),
];

LoadedTitle _title(List<Episode> episodes) => loadedTitle(episodes: episodes);

/// The episode numbers [page] shows, in their order.
List<int> _shows(HeldPage page) => [
  for (final episode in page.shelf!.episodes) episode.episode,
];

List<int> _from(int first, int last) => [for (var n = first; n <= last; n++) n];

/// A store whose writes fail.
final class _FullDisk extends InMemorySharedPreferencesAsync {
  _FullDisk() : super.empty();

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) => Future.error(const FormatException('the disk is full'));
}

void main() {
  Future<HeldPage> open(
    LoadedTitle loaded, {
    FakeHistory? history,
    FakeMarks? marks,
    List<Override> more = const [],
  }) => openTmdb(
    FakeTitleService(),
    loaded,
    history: history,
    marks: marks,
    more: more,
  );

  /// The mark of each of [episodes] of [loaded], as watched at [time].
  Map<String, EpisodeMark> watched(
    LoadedTitle loaded,
    Iterable<Episode> episodes, {
    int time = 1000,
  }) => {
    for (final episode in episodes)
      episodeMarkKey(loaded.item.url, episode): (watched: true, atMs: time),
  };

  group('it opens, and shows no other range before,', () {
    Future<void> opensAt(
      LoadedTitle loaded,
      List<int> numbers, {
      FakeHistory? history,
      FakeMarks? marks,
      int season = 1,
      DubStatus? kind,
    }) async {
      final page = await open(loaded, history: history, marks: marks);
      expect(_shows(page), numbers);
      expect(page.shelf!.season, season);
      expect(page.shelf!.shown.kind, kind);
      expect(page.shelfStates, [null, page.shelf]);
    }

    test('at the first twenty when nothing was seen', () async {
      await opensAt(_title(_season(60)), _from(1, 20));
    });

    test('at the twenty with the episode that is under way', () async {
      final loaded = _title(_season(60));
      final at = loaded.item.episodes![44];
      await opensAt(
        loaded,
        _from(41, 60),
        history: FakeHistory(row: rowOf(loaded.item.url, at)),
      );
    });

    test('at the end when all of it was seen: a new one will show '
        'there', () async {
      final loaded = _title(_season(24));
      await opensAt(
        loaded,
        _from(21, 24),
        marks: FakeMarks(watched(loaded, loaded.item.episodes!)),
      );
    });

    test('where the person is the second time through', () async {
      final loaded = _title(_season(60));
      final all = loaded.item.episodes!;
      final url = loaded.item.url;
      await opensAt(
        loaded,
        _from(21, 40),
        history: FakeHistory(
          row: rowOf(url, all[21], at: 1, time: 5000),
          places: [
            leftIn(url, all[20], time: 4000),
            leftIn(url, all[21], time: 5000),
          ],
        ),
        marks: FakeMarks(watched(loaded, all)),
      );
    });

    test('in Dub when that is what was begun', () async {
      final loaded = _title([
        ..._season(3),
        ..._season(30, season: 3, dub: _sub),
        ..._season(30, season: 3, dub: _dub),
      ]);
      final at = loaded.item.episodes!.singleWhere(
        (e) => e.dubStatus == _dub && e.episode == 25,
      );
      await opensAt(
        loaded,
        _from(21, 30),
        season: 3,
        kind: _dub,
        history: FakeHistory(row: rowOf(loaded.item.url, at)),
      );
    });

    test('in Dub when the last one played was, and the next doesn\'t '
        'say', () async {
      final dubs = _season(2, dub: _dub);
      final loaded = _title([
        ..._season(2, dub: _sub),
        ...dubs,
        Episode(
          name: 'Special',
          url: 'https://site.test/1/3',
          season: 1,
          episode: 3,
        ),
      ]);
      final last = loaded.item.episodes!.singleWhere(
        (e) => e.url == dubs.last.url,
      );
      await opensAt(
        loaded,
        [1, 2, 3],
        kind: _dub,
        history: FakeHistory(row: rowOf(loaded.item.url, last, at: 1)),
      );
    });

    test('in a TMDB season that comes last, and whose marks come after '
        'it', () async {
      final service = FakeTitleService();
      final series = tmdbSeries();
      final second = [
        for (var n = 1; n <= 45; n++)
          Episode(
            name: 'Name $n',
            url: 'tmdb:tv:1001:2:$n',
            season: 2,
            episode: n,
          ),
      ];
      final marks = FakeMarks();
      final page = await openTmdb(
        service,
        series,
        history: FakeHistory(row: rowOf(series.item.url, second[40])),
        marks: marks,
      );
      marks.said.hold();
      expect(service.episodeLoads.single.season, 2);
      service.episodeLoads.single.answer(second);
      await pumpEventQueue();
      final loading = page.shelf!;
      expect(loading.loading, isTrue);
      expect(loading.episodes, isEmpty);
      marks.said.letGo();
      await pumpEventQueue();
      expect(_shows(page), _from(41, 45));
      expect(page.shelfStates, [null, loading, page.shelf]);
    });
  });

  test('a season that failed, and that Play goes on in, shows its twenty only '
      'once its marks are known', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final second = _season(45, season: 2);
    final marks = FakeMarks();
    final page = await openTmdb(
      service,
      series,
      history: FakeHistory(row: rowOf(series.item.url, second[40])),
      marks: marks,
    );
    service.episodeLoads.single.fail(StateError('no'));
    await pumpEventQueue();
    marks.said.hold();
    page.seasons.retrySeason();
    service.episodeLoads.last.answer(second);
    await pumpEventQueue();
    expect(page.shelf!.loading, isTrue);
    expect(page.shelf!.episodes, isEmpty);
    marks.said.letGo();
    await pumpEventQueue();
    expect(page.shelf!.loading, isFalse);
    expect(_shows(page), _from(41, 45));
  });

  test('once open, only the person moves it: no new plan, no mark, and not '
      'the player\'s return', () async {
    final loaded = _title(_season(60));
    final all = loaded.item.episodes!;
    final url = loaded.item.url;
    final history = FakeHistory(row: rowOf(url, all[19]));
    final marks = FakeMarks();
    final page = await open(loaded, history: history, marks: marks);
    final shown = page.shelf;
    page.cover();
    history.row.say(rowOf(url, all[20], at: 0, movedOn: true, time: 2000));
    marks.said.say(watched(loaded, all.take(20), time: 2000));
    page.uncover();
    await pumpEventQueue();
    expect((page.plan! as PlayThis).episode, all[20]);
    expect(page.shelfStates, [null, shown]);
    expect(_shows(page), _from(1, 20));
  });

  test('another season opens at the twenty with Play\'s episode, or at its '
      'first', () async {
    final loaded = _title([..._season(45), ..._season(45, season: 2)]);
    final at = loaded.item.episodes![30];
    final page = await open(
      loaded,
      history: FakeHistory(row: rowOf(loaded.item.url, at)),
    );
    expect(_shows(page), _from(21, 40));
    page.seasons.openRange(2);
    expect(_shows(page), _from(41, 45));
    page.seasons.selectSeason(2);
    expect(_shows(page), _from(1, 20));
    page.seasons.selectSeason(1);
    expect(_shows(page), _from(21, 40));
    // The one that is open is not opened again.
    page.seasons
      ..openRange(0)
      ..selectSeason(1);
    expect(_shows(page), _from(1, 20));
  });

  test('a title loaded anew, with fewer episodes, starts over', () async {
    final service = FakeTitleService();
    final page = await openTmdb(service, _title(_season(60)));
    page.seasons.openRange(2);
    page.container.invalidate(page.key.load);
    await pumpEventQueue();
    service.loads.last.answer(_title(_season(5)));
    await pumpEventQueue();
    expect(_shows(page), _from(1, 5));
  });

  group('the way on', () {
    test('opens the range after the one that is open, to the last', () async {
      final page = await open(_title(_season(45)));
      page.seasons.openNext();
      expect(_shows(page), _from(21, 40));
      page.seasons.openNext();
      expect(_shows(page), _from(41, 45));
      final states = page.shelfStates.length;
      page.seasons.openNext();
      expect(page.shelfStates, hasLength(states));
    });

    test('goes to the range before when the order is turned', () async {
      final page = await open(_title(_season(45)));
      page.seasons
        ..openRange(1)
        ..turn()
        ..openNext();
      expect(_shows(page), _from(1, 20).reversed);
      expect(page.shelf!.shown.next, isNull);
    });

    test('a range that isn\'t there, or is open, does nothing', () async {
      final page = await open(_title(_season(45)));
      for (final index in [-1, 0, 3]) {
        page.seasons.openRange(index);
      }
      expect(page.shelfStates, hasLength(2));
    });

    test('a channel\'s copies are all there, in no range, and keep their '
        'order', () async {
      final page = await open(
        skyLoaded(
          type: MultimediaContentType.livestream,
          episodes: [
            for (var n = 1; n <= 24; n++)
              Episode(name: 'Copy $n', url: 'https://site.test/$n'),
          ],
        ),
      );
      page.seasons.turn();
      expect(
        [for (final copy in page.shelf!.episodes) copy.name],
        [for (var n = 1; n <= 24; n++) 'Copy $n'],
      );
      expect(page.shelf!.shown.ranges, isEmpty);
    });
  });

  group('Sub and Dub', () {
    final both = _title([
      ..._season(45, dub: _sub),
      ..._season(45, dub: _dub),
      ..._season(3, season: 2),
    ]);

    test('the other one shows the same twenty', () async {
      final page = await open(both);
      expect(page.shelf!.shown.kind, _sub);
      page.seasons
        ..openRange(2)
        ..selectKind(_dub);
      expect(page.shelf!.shown.kind, _dub);
      expect(_shows(page), _from(41, 45));
      expect(page.shelf!.episodes.map((e) => e.dubStatus), everyElement(_dub));
    });

    test('one that has fewer shows its last, and the way back is to where '
        'the person was', () async {
      final page = await open(
        _title([..._season(45, dub: _sub), ..._season(12, dub: _dub)]),
      );
      page.seasons
        ..openRange(2)
        ..selectKind(_dub);
      expect(_shows(page), _from(1, 12));
      page.seasons.selectKind(_sub);
      expect(_shows(page), _from(41, 45));
    });

    test('Play follows it with nothing seen, and not once the history names '
        'an episode', () async {
      final history = FakeHistory();
      final page = await open(both, history: history);
      DubStatus plays() => (page.plan! as PlayThis).episode!.dubStatus;
      expect(plays(), _sub);
      page.seasons.selectKind(_dub);
      await pumpEventQueue();
      expect(plays(), _dub);
      final at = both.item.episodes!.firstWhere((e) => e.dubStatus == _sub);
      history.row.say(rowOf(both.item.url, at));
      await pumpEventQueue();
      expect(plays(), _sub);
      expect(page.shelf!.shown.kind, _dub, reason: 'the person chose it');
    });

    test('stays through a season that has nothing to switch', () async {
      final page = await open(both);
      page.seasons
        ..selectKind(_dub)
        ..selectSeason(2);
      expect(page.shelf!.shown.kind, isNull);
      page.seasons.selectKind(_sub);
      page.seasons.selectSeason(1);
      expect(page.shelf!.shown.kind, _dub);
    });
  });

  group('the order', () {
    test('turns the open twenty, is kept, and is there from the first frame '
        'of the next page', () async {
      final prefs = await testPreferences();
      final more = [preferencesProvider.overrideWithValue(prefs)];
      final page = await open(_title(_season(45)), more: more);
      page.seasons
        ..openRange(1)
        ..turn();
      expect(_shows(page), _from(21, 40).reversed);
      await pumpEventQueue();
      expect(prefs.peek(PrefKeys.episodeSortAscending), isFalse);
      expect(page.shelfStates, hasLength(4), reason: 'told once a change');

      final other = await open(_title(_season(5)), more: more);
      expect(_shows(other), _from(1, 5).reversed);
      expect(other.shelfStates, hasLength(2));
      other.seasons.turn();
      expect(_shows(other), _from(1, 5));
      await pumpEventQueue();
      expect(prefs.peek(PrefKeys.episodeSortAscending), isTrue);
    });

    test('two pages both follow it', () async {
      final prefs = await testPreferences();
      final service = FakeTitleService();
      final loaded = _title(_season(5));
      final page = await openTmdb(
        service,
        loaded,
        more: [preferencesProvider.overrideWithValue(prefs)],
      );
      final over = HeldPage(
        page.container,
        TitlePageKey(page.key.target, 'route 2'),
      );
      await pumpEventQueue();
      service.loads.last.answer(loaded);
      await pumpEventQueue();
      over.seasons.turn();
      await pumpEventQueue();
      expect(_shows(over), _from(1, 5).reversed);
      expect(_shows(page), _from(1, 5).reversed);
      page.seasons.turn();
      await pumpEventQueue();
      expect(_shows(over), _from(1, 5));
      expect(_shows(page), _from(1, 5));
    });

    test('is the episodes\' own when the store can\'t be read, and still '
        'turns on this page when it can\'t be read or written', () async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final unwritable = await Preferences.open();
      for (final more in [
        <Override>[],
        [preferencesProvider.overrideWithValue(unwritable)],
      ]) {
        final page = await open(_title(_season(5)), more: more);
        expect(_shows(page), _from(1, 5));
        page.seasons.turn();
        await pumpEventQueue();
        expect(_shows(page), _from(1, 5).reversed);
        page.seasons.turn();
        await pumpEventQueue();
        expect(_shows(page), _from(1, 5));
      }
    });
  });
}

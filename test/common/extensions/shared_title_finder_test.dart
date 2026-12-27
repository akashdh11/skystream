// Where a title that another device named is on this one (batch 1): what a watch
// party plays for each viewer, and what a phone hands to the TV.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/shared_title_finder.dart';
import 'package:skystream/common/extensions/title_service.dart';

import '../../features/title/support/sources_fakes.dart'
    show cinema, stremioLoaded;
import '../../features/title/support/title_fakes.dart' show FakeTitleService;
import '../../support/search_fakes.dart';

final _alpha = skyEntry('alpha'), _beta = skyEntry('beta');
final _gamma = csEntry('gamma', provider: 'Gamma');

const _film = SharedTitle(name: 'Glass Harbor', isFilm: true, year: 2021);

SharedTitle _episode(
  int? season,
  int? number, {
  String name = 'Hollow Peak',
  String? called,
  DubStatus dub = DubStatus.none,
}) => SharedTitle(
  name: name,
  isFilm: false,
  season: season,
  episode: number,
  episodeName: called,
  dub: dub,
);

Episode _at(int season, int number, {DubStatus dub = DubStatus.none}) =>
    Episode(
      name: 'Part $number',
      url: 'https://site.test/$season/$number/${dub.name}',
      season: season,
      episode: number,
      dubStatus: dub,
    );

/// What a provider gives for [title].
LoadedTitle _loaded(
  String title, {
  List<Episode> episodes = const [],
  MultimediaContentType type = MultimediaContentType.movie,
  int? year = 2021,
  int? tmdbId,
  bool isAdult = false,
}) => LoadedTitle(
  MultimediaItem(
    title: title,
    url: 'https://site.test/x',
    posterUrl: '',
    year: year,
    contentType: type,
    episodes: episodes,
    tmdbId: tmdbId,
    isAdult: isAdult,
  ),
  ProviderOrigin(plugin: _alpha.plugin),
);

LoadedTitle _show(String title, List<Episode> episodes) =>
    _loaded(title, episodes: episodes, type: MultimediaContentType.series);

final class _Device {
  _Device(this.time, List<SearchableProvider> entries) {
    views.add(viewOf(entries));
    addTearDown(() {
      container.dispose();
      unawaited(views.close());
    });
  }

  final FakeAsync time;
  final service = FakeTitleService();
  final sources = FakeSearchSources();
  final views = StreamController<SearchableProviders>.broadcast(sync: true);
  late final container = ProviderContainer(
    overrides: [
      titleServiceProvider.overrideWithValue(service),
      searchSourcesProvider.overrideWithValue(sources),
      adultCheckProvider.overrideWithValue((plugin) async => saysAdult(plugin)),
      searchableProvidersProvider.overrideWith((ref) => _said()),
      extensionSchedulerProvider.overrideWith((ref) {
        final scheduler = LaneScheduler(
          limits: const LaneLimits(js: 8, cloudstream: 8, http: 8),
        );
        ref.onDispose(scheduler.close);
        return scheduler;
      }),
    ],
  );
  SearchableProviders? _view;

  /// What is stored of an extension: whether it is for adults, null for nothing.
  bool? Function(ExtensionId plugin) saysAdult = (_) => false;

  Stream<SearchableProviders> _said() async* {
    if (_view case final view?) yield view;
    yield* views.stream;
  }

  void list(List<SearchableProvider> entries) {
    _view = viewOf(entries);
    views.add(_view!);
    settle();
  }

  FoundTitle? found;
  bool isOver = false;
  final scope = CallScope();

  void find(SharedTitle what) {
    unawaited(
      container.read(sharedTitleFinderProvider).find(what, under: scope).then((
        it,
      ) {
        found = it;
        isOver = true;
      }),
    );
    settle();
  }

  void settle([Duration by = Duration.zero]) {
    time
      ..elapse(by)
      ..flushMicrotasks()
      ..elapse(Duration.zero);
  }

  void finds(
    SearchableProvider provider,
    List<String> titles, {
    Map<String, int> years = const {},
    Map<String, MultimediaContentType> types = const {},
  }) {
    sources.searchOf(provider).answer(titles, years: years, types: types);
    settle();
  }

  /// The [index]th title of those that were looked into is [title].
  void loads(int index, LoadedTitle? title) {
    service.loads[index].answer(title);
    settle();
  }

  List<String?> get looked => [
    for (final load in service.loads) load.target.name,
  ];
}

void _on(
  String what,
  List<SearchableProvider> entries,
  void Function(_Device device) body,
) => test(
  what,
  () => fakeAsync((time) => body(_Device(time, const [])..list(entries))),
);

void main() {
  _on(
    'where it was started from comes first, by its very address',
    [_alpha, _beta],
    (device) {
      device
        ..find(
          SharedTitle(
            name: 'Glass Harbor',
            isFilm: true,
            plugin: _alpha.plugin,
            mark: SharedTitle.markOf('https://site.test/alpha/1'),
          ),
        )
        ..finds(_alpha, ['Glass Harbor', 'Glass Harbor (HD)']);
      expect(device.sources.asked, [_alpha.id]);
      expect(device.looked, ['Glass Harbor (HD)']);
      device.loads(0, _loaded('Glass Harbor (HD)'));
      expect(device.found!.target, device.service.loads.single.target);
      expect(device.found!.request.episode, isNull);
      final seed = device.found!.seed;
      expect((seed.isAsked, seed.episode), (true, null));
      expect(seed.item.target, device.found!.target);
    },
  );

  _on(
    'the others are asked once that one has not got it, or takes long',
    [_alpha, _beta, _gamma],
    (device) {
      final what = SharedTitle(
        name: 'Glass Harbor',
        isFilm: true,
        plugin: _alpha.plugin,
      );
      device
        ..find(what)
        ..settle(SharedTitleFinder.headStart);
      expect(device.sources.asked, [_alpha.id, _beta.id, _gamma.id]);
      device
        ..finds(_beta, ['Harbor of Glass', 'Another'])
        ..finds(_gamma, ['Glass Harbor'])
        ..loads(0, _loaded('Glass Harbor'));
      expect((device.found!.target as ProviderTitle).plugin, _gamma.plugin);
      // Nobody is asked any longer.
      expect(
        device.sources.searches.every((search) => search.scope.isCancelled),
        isTrue,
      );
    },
  );

  _on(
    'one that is still starting is waited for',
    [skyEntry('alpha', state: SearchableState.pending)],
    (device) {
      device.find(_film);
      expect(device.sources.asked, isEmpty);
      device
        ..list([_alpha])
        ..finds(_alpha, ['Glass Harbor'])
        ..loads(0, _loaded('Glass Harbor'));
      expect(device.found, isNotNull);
    },
  );

  _on(
    'what is on now is asked, whatever was on while nobody looked',
    const [],
    (device) {
      device.find(_film);
      expect((device.isOver, device.found), (true, null));
      // Nobody listens to the list now.
      device
        ..list([_alpha])
        ..isOver = false
        ..find(_film)
        ..finds(_alpha, ['Glass Harbor'])
        ..loads(0, _loaded('Glass Harbor'));
      expect(device.found, isNotNull);
    },
  );

  group('for adults it says that nothing may play by itself:', () {
    for (final (what, says, opens) in <(String, bool? Function(), bool)>[
      ('an extension that says no', () => false, true),
      ('one that says yes', () => true, false),
      ('one that has said nothing', () => null, false),
      ('one that can’t be asked', () => throw StateError('gone'), false),
    ]) {
      _on(what, [_alpha], (device) {
        device
          ..saysAdult = ((_) => says())
          ..find(_film)
          ..finds(_alpha, ['Glass Harbor'])
          ..loads(0, _loaded('Glass Harbor'));
        expect(device.found!.opensByItself, opens);
      });
    }

    _on('a title that its provider marks', [_alpha], (device) {
      device
        ..find(_film)
        ..finds(_alpha, ['Glass Harbor'])
        ..loads(0, _loaded('Glass Harbor', isAdult: true));
      expect(device.found!.opensByItself, isFalse);
    });

    _on('a title of an add-on that says so', const [], (device) {
      for (final (isAdult, opens) in [(false, true), (true, false)]) {
        final loads = device.service.loads.length;
        device
          ..find(
            const SharedTitle(
              name: 'Glass Harbor',
              isFilm: true,
              stremio: (type: 'movie', id: 'tt0816692'),
            ),
          )
          ..loads(
            loads,
            stremioLoaded(
              addon: StremioAddon(
                id: cinema.id,
                manifestUrl: cinema.manifestUrl,
                manifest: StremioManifest(
                  behaviorHints: StremioBehaviorHints(adult: isAdult),
                ),
              ),
            ),
          );
        expect(device.found!.opensByItself, opens);
      }
    });
  });

  group('never a namesake:', () {
    _on(
      'a film of another year, a series, or one with other ids',
      [_alpha, _beta],
      (device) {
        device
          ..find(
            const SharedTitle(
              name: 'Glass Harbor',
              isFilm: true,
              year: 2021,
              tmdbId: 7,
            ),
          )
          ..finds(_alpha, ['Glass Harbor'], years: {'Glass Harbor': 2004})
          ..finds(
            _beta,
            ['Glass Harbor', 'Glass Harbor (2021)'],
            types: {'Glass Harbor': MultimediaContentType.series},
          );
        expect(device.looked, ['Glass Harbor (2021)']);
        device.loads(0, _loaded('Glass Harbor (2021)', tmdbId: 8));
        expect((device.isOver, device.found), (true, null));
      },
    );

    _on(
      'a film that turns out to be a series, or to be of another year',
      [_alpha, _beta],
      (device) {
        device
          ..find(_film)
          ..finds(_alpha, ['Glass Harbor'])
          ..finds(_beta, ['Glass Harbor'])
          ..loads(0, _show('Glass Harbor', [_at(1, 1), _at(1, 2)]))
          ..loads(1, _loaded('Glass Harbor', year: 1998));
        expect((device.isOver, device.found), (true, null));
      },
    );
  });

  group('an episode', () {
    _on(
      'is the one of its numbers, and none where that is missing',
      [_alpha, _beta],
      (device) {
        device
          ..find(_episode(2, 1))
          ..finds(_alpha, ['Hollow Peak'])
          ..finds(_beta, ['Hollow Peak'])
          ..loads(0, _show('Hollow Peak', [_at(1, 1), _at(1, 2)]));
        expect(device.isOver, isFalse);
        device.loads(1, _show('Hollow Peak', [_at(1, 1), _at(2, 1)]));
        expect(device.found!.request.episode, _at(2, 1));
        expect(device.found!.seed.episode, (season: 2, episode: 1));
      },
    );

    _on('is found where each season is a title of its own', [_alpha], (device) {
      device
        ..find(_episode(3, 2))
        ..finds(_alpha, [
          'Hollow Peak Season 1',
          'Hollow Peak Season 3 Part 2',
          'Hollow Peak Season 3',
        ]);
      expect(device.looked, ['Hollow Peak Season 3']);
      device.loads(0, _show('Hollow Peak Season 3', [_at(1, 1), _at(1, 2)]));
      // By the numbers it has here.
      expect(device.found!.seed.episode, (season: 1, episode: 2));
    });

    _on(
      'of a title that is one season is looked for by the whole show',
      [_alpha],
      (device) {
        device
          ..find(_episode(1, 2, name: 'Hollow Peak Season 3'))
          ..finds(_alpha, ['Hollow Peak']);
        expect(device.sources.searches.single.query, 'hollow peak');
        device.loads(
          0,
          _show('Hollow Peak', [for (var s = 1; s < 4; s++) _at(s, 2)]),
        );
        expect(device.found!.seed.episode, (season: 3, episode: 2));
      },
    );

    _on('is dubbed where the other one is, else what there is', [_alpha], (
      device,
    ) {
      final both = [
        _at(1, 1, dub: DubStatus.subbed),
        _at(1, 2, dub: DubStatus.subbed),
        _at(1, 1, dub: DubStatus.dubbed),
      ];
      device
        ..find(_episode(1, 1, dub: DubStatus.dubbed))
        ..finds(_alpha, ['Hollow Peak'])
        ..loads(0, _show('Hollow Peak', both));
      expect(device.found!.request.episode, both[2]);
      device
        ..find(_episode(1, 2, dub: DubStatus.dubbed))
        ..finds(_alpha, ['Hollow Peak'])
        ..loads(1, _show('Hollow Peak', both));
      expect(device.found!.request.episode, both[1]);
    });

    _on('without a number is found by its name, if one has it', [_alpha], (
      device,
    ) {
      final parts = [_at(0, 0), _at(0, 0), _at(1, 5)];
      device
        ..find(_episode(null, null, called: 'PART 5'))
        ..finds(_alpha, ['Hollow Peak'])
        ..loads(0, _show('Hollow Peak', parts));
      expect(device.found!.request.episode, parts[2]);
      device
        ..find(_episode(null, null, called: 'Part 0'))
        ..finds(_alpha, ['Hollow Peak'])
        ..loads(1, _show('Hollow Peak', parts));
      expect(device.found, isNull);
    });
  });

  _on('its original name comes after the other one', [_alpha], (device) {
    device
      ..find(
        const SharedTitle(
          name: 'Paper House',
          originalName: 'La casa de papel',
          isFilm: true,
        ),
      )
      ..finds(_alpha, const []);
    expect(
      [for (final search in device.sources.searches) search.query],
      ['Paper House', 'La casa de papel'],
    );
    device
      ..finds(_alpha, ['La casa de papel'])
      ..loads(0, _loaded('La casa de papel'));
    expect(device.found, isNotNull);
  });

  _on("a title of Stremio's add-ons is asked by its id", [_alpha], (device) {
    device.find(
      const SharedTitle(
        name: 'Glass Harbor',
        isFilm: true,
        stremio: (type: 'movie', id: 'tt0816692'),
      ),
    );
    expect(device.sources.asked, isEmpty);
    device.loads(0, stremioLoaded());
    expect(
      device.found!.target,
      const StremioTitle('movie', 'tt0816692', name: 'Glass Harbor'),
    );
  });

  _on(
    'it ends where nobody is on, after its time, and when it is not wanted '
    'any more',
    const [],
    (device) {
      device.find(_film);
      expect((device.isOver, device.found), (true, null));
      device
        ..list([_alpha])
        ..isOver = false
        ..find(_film)
        ..settle(const Duration(seconds: 31));
      expect((device.isOver, device.found), (true, null));
      expect(device.sources.searches.last.scope.isCancelled, isTrue);
      device
        ..isOver = false
        ..find(_film)
        ..scope.cancel()
        ..settle();
      expect((device.isOver, device.found), (true, null));
    },
  );
}

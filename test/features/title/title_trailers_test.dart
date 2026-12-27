// Plan 4D (4D-R2; Task 4D-2a): the videos a title page has to show. The load's
// own come with the title; the English ones, where the app's language has none,
// later and once.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_trailers.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

import 'support/title_fakes.dart';

const _target = TmdbTitle(TmdbKind.movie, 1);
const _own = [TitleTrailer('own', kind: TrailerKind.teaser)];
const _english = [TitleTrailer('english'), ..._own];

LoadedTitle _film({TitleFacts? facts}) => LoadedTitle(
  loadedTitle().item,
  const TmdbOrigin(kind: TmdbKind.movie, id: 1),
  facts: facts,
);

void main() {
  final page = Object();
  final trailers = titleTrailersProvider(_target, page);
  late FakeTitleService service;
  late ProviderContainer container;
  late List<List<TitleTrailer>> shown;

  setUp(() {
    service = FakeTitleService();
    container = ProviderContainer(
      overrides: titleOverrides(
        service: service,
        views: Stream.value(viewOf(const [])),
      ),
    );
    addTearDown(container.dispose);
    shown = [];
    container.listen(
      trailers,
      (_, next) => shown.add(next),
      fireImmediately: true,
    );
  });

  Future<void> land(LoadedTitle title) async {
    await pumpEventQueue();
    service.loads.single.answer(title);
    await pumpEventQueue();
  }

  const withOwn = TitleFacts(source: TmdbSource(), trailers: _own);

  test("the load's come with the title, and what is asked for after it takes "
      'their place', () async {
    expect(shown, [isEmpty]);
    await land(_film(facts: withOwn));
    expect(shown.last, _own);
    service.trailerLoads.single.complete(_english);
    await pumpEventQueue();
    expect(shown.last, _english);
    final load = container.read(titleLoadProvider(_target, page));
    expect((load as TitleLoaded).title.facts!.trailers, _own);
    expect(service.trailerLoads, hasLength(1));
  });

  test('a failure says nothing, and nothing is asked again', () async {
    await land(_film(facts: withOwn));
    service.trailerLoads.single.completeError(const TmdbOffline());
    // Longer than Riverpod waits before it tries a failed provider again.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(container.read(trailers), _own);
    expect(service.trailerLoads, hasLength(1));
  });

  test('what comes after the page has gone lands nowhere', () async {
    await land(_film(facts: withOwn));
    container.dispose();
    service.trailerLoads.single.complete(_english);
    await pumpEventQueue();
    expect(shown.last, _own);
  });

  test('what was asked for a title that has loaded again since lands '
      'nowhere', () async {
    await land(_film(facts: withOwn));
    container.invalidate(titleLoadProvider(_target, page));
    await pumpEventQueue();
    service.loads.last.answer(_film(facts: withOwn));
    await pumpEventQueue();
    expect(service.trailerLoads, hasLength(2));
    service.trailerLoads.first.complete(const [TitleTrailer('late')]);
    await pumpEventQueue();
    expect(container.read(trailers), _own);
    service.trailerLoads.last.complete(_english);
    await pumpEventQueue();
    expect(container.read(trailers), _english);
  });

  test('a title that came without a name takes the page\'s, and keeps what is '
      'known of it', () async {
    const named = TmdbTitle(TmdbKind.movie, 2, name: 'A Name');
    final load = titleLoadProvider(named, page);
    container.listen(load, (_, _) {});
    await pumpEventQueue();
    final film = _film(facts: withOwn);
    service.loads.last.answer(
      LoadedTitle(
        film.item.copyWith(title: ' '),
        film.origin,
        facts: film.facts,
      ),
    );
    await pumpEventQueue();
    final title = (container.read(load) as TitleLoaded).title;
    expect(title.item.title, 'A Name');
    expect(title.facts, withOwn);
  });

  test("a provider's title has none", () async {
    await land(_film());
    expect(container.read(trailers), isEmpty);
  });
}

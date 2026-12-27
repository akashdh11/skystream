// The suites that walk or hold through Search's results get the same rows on
// every run (integration_test/perf/support/packages_first.dart; plan 3I,
// decision 6): TMDB's and Stremio's searches go out once every package's search
// of the query has ended, whatever it came to.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';

import '../../integration_test/perf/support/packages_first.dart';
import '../support/search_fakes.dart';

void main() {
  test('TMDB and the add-on are asked once the packages have ended, one of '
      'them in failure, and again so for the next query', () async {
    final fake = FakeSearchSources();
    final sources = PackagesFirstSources(fake, packages: 2);
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final s = addonEntry('one.test');
    final scheduler = LaneScheduler(
      limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
    );
    addTearDown(scheduler.close);

    for (final (round, query) in ['dune', 'arrival'].indexed) {
      final fanOut = SearchFanOut(
        query: query,
        providers: viewOf([a, b, s, nuvioEntry]),
        sources: sources,
        scheduler: scheduler,
        onChange: (_) {},
      );
      addTearDown(fanOut.cancel);
      await pumpEventQueue();
      expect(fake.asked.skip(round * 2), [a.id, b.id]);
      expect([fake.stremio.length, fake.tmdb.length], [round, round]);

      fake.searchOf(b).answer(['b1']);
      await pumpEventQueue();
      expect([fake.stremio.length, fake.tmdb.length], [round, round]);
      fake
          .searchOf(a)
          .fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 9)));
      await pumpEventQueue();
      expect([fake.stremio.length, fake.tmdb.length], [round + 1, round + 1]);
      fake.tmdb.last.answer(['Dune']);
      await pumpEventQueue();
      expect(
        [
          for (final section in fanOut.sections)
            if (section.landed != null) section.provider.id,
        ],
        [b.id, nuvioEntry.id],
      );
    }
  });

  test('a search of one package alone, as the steps warm them, waits for '
      'nothing', () async {
    final fake = FakeSearchSources();
    final sources = PackagesFirstSources(fake, packages: 2);
    final a = skyEntry('com.a');
    final scope = CallScope();
    addTearDown(scope.cancel);
    final answer = sources.search(a, 'dune', scope: scope);
    fake.searchOf(a).answer(['a1']);
    expect((await answer).titles, ['a1']);
    expect(sources.canSearchTmdb, isTrue);
  });
}

// PerfGridSource on the host (plan 3B, Ruling 3B-25): the grid source the
// trim's proof puts at the app's root through gridSourceProvider, so that
// Home has a tab with art of the test's PosterServer (F§5.5). Its layout is
// known before any data, as every source's is, and it serves one page.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';

import '../../integration_test/perf/support/perf_grid_source.dart';

void main() {
  test('PerfGridSource serves one page of count posters at '
      '<base>/poster/<i>.png, titled Poster <i>, each a ProviderTitle of the '
      'perf plugin, with more false, the title Posters, one caption line and '
      'no filter', () async {
    const base = 'http://127.0.0.1:43210';
    const perf = ExtensionId(ExtensionSystem.skystream, 'perf');
    GridRequest request(int page, int loaded) => GridRequest(
      page: page,
      loaded: loaded,
      filter: null,
      scope: CallScope(),
    );

    // 40 by default, numbered from 0, each with a poster and nothing else of
    // art, no type and no year: what one caption line shows.
    final source = PerfGridSource(base);
    expect(source.title, 'Posters');
    expect(source.subtitle, isNull);
    expect(source.filters, isEmpty);
    expect(source.initialFilter, isNull);
    expect(source.captionLines, 1);
    final first = await source.fetch(request(0, 0));
    expect(first.more, isFalse);
    expect(first.items, hasLength(40));
    expect(
      first.items.first,
      const BrowseItem(
        title: 'Poster 0',
        target: ProviderTitle(perf, 'item-0'),
        posterUrl: '$base/poster/0.png',
      ),
    );
    expect(
      first.items.last,
      const BrowseItem(
        title: 'Poster 39',
        target: ProviderTitle(perf, 'item-39'),
        posterUrl: '$base/poster/39.png',
      ),
    );

    // As many as count asks for.
    final three = await PerfGridSource(base, count: 3).fetch(request(0, 0));
    expect(three.more, isFalse);
    expect(three.items, const [
      BrowseItem(
        title: 'Poster 0',
        target: ProviderTitle(perf, 'item-0'),
        posterUrl: '$base/poster/0.png',
      ),
      BrowseItem(
        title: 'Poster 1',
        target: ProviderTitle(perf, 'item-1'),
        posterUrl: '$base/poster/1.png',
      ),
      BrowseItem(
        title: 'Poster 2',
        target: ProviderTitle(perf, 'item-2'),
        posterUrl: '$base/poster/2.png',
      ),
    ]);

    // One page: a later one, which a grid never asks for after more false,
    // has nothing.
    final later = await source.fetch(request(1, 40));
    expect(later.items, isEmpty);
    expect(later.more, isFalse);
  });
}

/// The grid source of the trim's proof (plan 3B, Ruling 3B-25): posters of a
/// test's `PosterServer`, which memory_trim_test gives every grid through a
/// root override of `gridSourceProvider`, so that Home has a tab with art
/// (F§5.5). It needs no device:
/// `test/integration_support/perf_grid_source_test.dart` reads it on the host.
library;

import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';

/// One page of [count] posters at `<posterBaseUrl>/poster/<i>.png`, `i` from
/// 0, each titled `Poster <i>` and opening item `item-<i>` of the `perf`
/// plugin, with no page after it.
///
/// Its layout is a plain grid: the title `Posters`, no subtitle, one caption
/// line, since an item has no year, and no filter. A later page, which a grid
/// never asks for once a page says no more, has nothing.
final class PerfGridSource implements GridSource {
  PerfGridSource(this.posterBaseUrl, {this.count = 40});

  /// Where the posters are served (`PosterServer.baseUrl`), with no slash at
  /// the end.
  final String posterBaseUrl;

  /// How many posters the page has.
  final int count;

  /// The plugin every item's title is of.
  static const _plugin = ExtensionId(ExtensionSystem.skystream, 'perf');

  /// The page, made once.
  late final List<BrowseItem> _items = List.unmodifiable([
    for (var i = 0; i < count; i++)
      BrowseItem(
        title: 'Poster $i',
        target: ProviderTitle(_plugin, 'item-$i'),
        posterUrl: '$posterBaseUrl/poster/$i.png',
      ),
  ]);

  @override
  String? get title => 'Posters';

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 1;

  @override
  Future<GridBatch> fetch(GridRequest request) async =>
      GridBatch(items: request.page == 0 ? _items : const [], more: false);
}

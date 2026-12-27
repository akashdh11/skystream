// The shape of a provider row's cards (plan 3I, decision 24): which picture
// tells it, and what it tells.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, ProviderTitle;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';

BrowseItem _title(int n, {String? poster}) => BrowseItem(
  title: 'Title $n',
  target: ProviderTitle(
    const ExtensionId(ExtensionSystem.skystream, 'dev.skystream.shape'),
    'https://p.test/$n',
  ),
  posterUrl: poster,
);

void main() {
  test('a picture wider than it is tall is a wide row, any other posters', () {
    expect(RowShape.of(16 / 9), RowShape.wide);
    expect(RowShape.of(1.01), RowShape.wide);
    expect(RowShape.of(1), RowShape.posters);
    expect(RowShape.of(2 / 3), RowShape.posters);
  });

  test('the first poster among a row\'s first five titles tells it', () {
    final first = _title(1, poster: 'https://img.test/1.jpg');
    final fifth = _title(5, poster: 'https://img.test/5.jpg');
    final sixth = _title(6, poster: 'https://img.test/6.jpg');

    expect(shapeTitleOf([first, fifth]), first);
    expect(shapeTitleOf([_title(1), _title(2, poster: ' '), fifth]), fifth);
    expect(
      shapeTitleOf([for (var n = 1; n < 5; n++) _title(n), fifth, sixth]),
      fifth,
    );
    expect(
      shapeTitleOf([for (var n = 1; n < 6; n++) _title(n), sixth]),
      isNull,
    );
    expect(shapeTitleOf(const []), isNull);
  });
}

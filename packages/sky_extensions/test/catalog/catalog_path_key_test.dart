// The catalogs' one key for two spellings of a path (Ruling 2H-84), pinned
// with Windows' spellings on every platform: `Directory.list` joins a path
// there with `\`, where a catalog builds one with `/`.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/catalog/catalog_path_key.dart';

void main() {
  test("a folder Windows lists with `\\` has the key of the catalog's "
      '`/` spelling', () {
    const built = r'C:\Users\a\AppData\extensions\plugin/.tmp-install-x-1';
    const listed = r'C:\Users\a\AppData\extensions\plugin\.tmp-install-x-1';
    expect(catalogPathKey(listed), catalogPathKey(built));
    expect(
      catalogPathKey(listed),
      'C:/Users/a/AppData/extensions/plugin/.tmp-install-x-1',
    );
  });

  test('a root given ending in a separator has the key of one without', () {
    expect(
      catalogPathKey(r'C:\a\plugin\/.tmp-install-x-1'),
      catalogPathKey(r'C:\a\plugin\.tmp-install-x-1'),
    );
    expect(
      catalogPathKey('/a/plugin//.tmp-install-x-1'),
      catalogPathKey('/a/plugin/.tmp-install-x-1'),
    );
  });

  test('two folders keep two keys', () {
    expect(
      catalogPathKey(r'C:\a\plugin\.tmp-install-x-1'),
      isNot(catalogPathKey(r'C:\a\plugin\.tmp-install-x-2')),
    );
    expect(
      catalogPathKey('/a/plugin/.tmp-install-x-1'),
      isNot(catalogPathKey('/b/plugin/.tmp-install-x-1')),
    );
  });
}

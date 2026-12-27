// v2's read/delete rule for a SkyStream plugin's folder (plan 2H-5, Ruling
// 2H-37): `resolvePluginPathWithin`, which readAll and the catalog's deletes
// share. The first eight tests are v2's own
// (test/core/extensions/plugin_storage_service_test.dart, which went with v2's
// engine in plan 2I), ported as they are; the rest are the cases Ruling 2H-37
// names.
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_extensions/src/skystream/skystream_plugin_path.dart';

void main() {
  const root = '/data/app/extensions/plugin';

  group("v2's resolvePluginPathWithin", () {
    test('resolves an ordinary name under the root', () {
      expect(
        resolvePluginPathWithin(root, 'com.author.plugin'),
        p.join(root, 'com.author.plugin'),
      );
    });

    test('resolves a nested archive entry under the root', () {
      expect(
        resolvePluginPathWithin(root, 'assets/icon.png'),
        p.join(root, 'assets', 'icon.png'),
      );
    });

    test('rejects an absolute segment — the escape the old guard missed', () {
      // p.join(root, '/Users/x/.zshrc') == '/Users/x/.zshrc': the root is
      // discarded entirely, and there is no '..' for a substring test to find.
      expect(resolvePluginPathWithin(root, '/Users/x/.zshrc'), isNull);
      expect(resolvePluginPathWithin(root, '/etc/passwd'), isNull);
      expect(
        resolvePluginPathWithin(root, '/Users/x/Library/LaunchAgents/a.plist'),
        isNull,
      );
    });

    test('rejects dot-dot traversal', () {
      expect(resolvePluginPathWithin(root, '../../evil.sh'), isNull);
      expect(resolvePluginPathWithin(root, 'a/../../../evil'), isNull);
      expect(resolvePluginPathWithin(root, '..'), isNull);
    });

    test('rejects backslash separators from Windows-authored archives', () {
      expect(resolvePluginPathWithin(root, r'..\..\evil.sh'), isNull);
      expect(resolvePluginPathWithin(root, r'..\evil'), isNull);
    });

    test('rejects a segment resolving to the root itself', () {
      expect(resolvePluginPathWithin(root, '.'), isNull);
      expect(resolvePluginPathWithin(root, ''), isNull);
      expect(resolvePluginPathWithin(root, 'a/..'), isNull);
    });

    test('a traversal that lands back inside the root is still allowed', () {
      // Not an escape: normalizes to <root>/b, which is contained.
      expect(resolvePluginPathWithin(root, 'a/../b'), p.join(root, 'b'));
    });

    test('a sibling directory sharing a name prefix is not "within"', () {
      // Guards against a prefix-comparison implementation: `<root>-evil`
      // starts with `<root>` as a string but is not inside it.
      expect(resolvePluginPathWithin(root, '../plugin-evil'), isNull);
    });
  });

  group('Ruling 2H-37', () {
    test('refuses ../x, .., ., empty, /abs, a\\..\\..\\x and C:\\x', () {
      for (final name in [
        '../x',
        '..',
        '.',
        '',
        '/abs',
        r'a\..\..\x',
        r'C:\x',
      ]) {
        expect(resolvePluginPathWithin(root, name), isNull, reason: name);
      }
    });

    test('refuses an absolute path even inside the root: a name is never '
        'one', () {
      expect(resolvePluginPathWithin(root, '$root/inside'), isNull);
      expect(resolvePluginPathWithin(root, r'C:\data\app\x'), isNull);
    });

    test('reads a contained name whatever it looks like, as v2 read it: a '
        'space, a nested folder', () {
      expect(
        resolvePluginPathWithin(root, 'my plugin'),
        p.join(root, 'my plugin'),
      );
      expect(resolvePluginPathWithin(root, 'a/b'), p.join(root, 'a', 'b'));
    });

    test('takes a root as v2 did: normalised first', () {
      expect(
        resolvePluginPathWithin('$root/', 'com.author.plugin'),
        p.join(root, 'com.author.plugin'),
      );
      expect(
        resolvePluginPathWithin('$root/../plugin', 'com.author.plugin'),
        p.join(root, 'com.author.plugin'),
      );
    });
  });
}

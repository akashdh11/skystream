// v2's models of what a SkyStream plugin declares (plan 2D-12): its
// sub-providers and its settings
// (`lib/core/extensions/models/extension_plugin.dart`), with their fields and
// defaults, and the one parse of a sub-provider list.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/skystream/skystream_models.dart';

void main() {
  test("a sub-provider list is read as v2 read one: objects only, without an "
      "empty id; a field of the wrong type throws", () {
    expect(
      parseSkyStreamSubProviders([
        {'id': 'a', 'name': 'A'},
        {'name': 'no id'},
        {'id': ''},
        'text',
        7,
        {'id': 'b', 'baseUrl': 'https://b.test'},
      ]).map((p) => (p.id, p.name, p.baseUrl)),
      [('a', 'A', null), ('b', 'b', 'https://b.test')],
    );
    expect(
      () => parseSkyStreamSubProviders([
        {'id': 'a', 'baseUrl': 3},
      ]),
      throwsA(isA<TypeError>()),
    );
  });

  test('nobody looks past the first $kSkyStreamMaxProviders of a list', () {
    final many = [
      for (var i = 0; i < 10000; i++) {'id': 'p$i'},
    ];
    expect(parseSkyStreamSubProviders(many), hasLength(kSkyStreamMaxProviders));
    expect(parseSkyStreamSubProviders(many).last.id, 'p499');
  });

  group('SkyStreamSubProvider (v2 PluginSubProvider.fromJson)', () {
    test('its fields and defaults', () {
      SkyStreamSubProvider of(Map<String, dynamic> json) =>
          SkyStreamSubProvider.fromJson(json);
      final full = of({'id': 'a', 'name': 'A', 'baseUrl': 'https://a.test'});
      expect((full.id, full.name, full.baseUrl), ('a', 'A', 'https://a.test'));
      final bare = of({'id': 'b', 'baseUrl': ''});
      expect((bare.id, bare.name, bare.baseUrl), ('b', 'b', null));
      final none = of({});
      expect((none.id, none.name, none.baseUrl), ('', '', null));
      expect(() => of({'id': 1}), throwsA(isA<TypeError>()));
      expect(
        SkyStreamSubProvider.fromJson(full.toJson()),
        full,
        reason: 'it round-trips',
      );
    });
  });

  group('SkyStreamField (v2 PluginSettingDefinition.fromJson)', () {
    test('its key, title, type and defaults', () {
      final bare = SkyStreamField.fromJson(const {'id': ' quality '});
      expect(bare.key, 'quality');
      expect(bare.title, 'quality');
      expect(bare.type, SkyStreamSettingType.text);
      expect(bare.defaultValue, '');
      expect(bare.description, isNull);
      expect(bare.options, isEmpty);
      expect(bare.reloadOnChange, isTrue);
      expect(bare.isBaseUrl, isFalse);
      for (final (raw, type) in [
        ('bool', SkyStreamSettingType.toggle),
        ('Boolean', SkyStreamSettingType.toggle),
        ('switch', SkyStreamSettingType.toggle),
        ('toggle', SkyStreamSettingType.toggle),
        ('select', SkyStreamSettingType.select),
        ('dropdown', SkyStreamSettingType.select),
        ('list', SkyStreamSettingType.select),
        ('toggle_group', SkyStreamSettingType.toggleGroup),
        ('togglegroup', SkyStreamSettingType.toggleGroup),
        ('multi_toggle', SkyStreamSettingType.toggleGroup),
        ('multitoggle', SkyStreamSettingType.toggleGroup),
        ('switch_group', SkyStreamSettingType.toggleGroup),
        ('url', SkyStreamSettingType.url),
        ('domain', SkyStreamSettingType.url),
        ('number', SkyStreamSettingType.text),
      ]) {
        expect(
          SkyStreamField.fromJson({'key': 'k', 'type': raw}).type,
          type,
          reason: raw,
        );
      }
    });

    test('its default value, description, options, reload and base-URL '
        'flag', () {
      expect(
        SkyStreamField.fromJson(const {'key': 'k', 'default': true})
            .defaultValue,
        'true',
      );
      expect(
        SkyStreamField.fromJson(const {
          'key': 'k',
          'value': ['a', 1],
        }).defaultValue,
        '["a",1]',
      );
      expect(
        SkyStreamField.fromJson(const {'key': 'k', 'defaultValue': 3})
            .defaultValue,
        '3',
      );
      final full = SkyStreamField.fromJson(const {
        'key': 'base_url',
        'name': 'Mirror',
        'description': '  ',
        'reloadOnChange': false,
        'options': [
          'x',
          {'id': 'y', 'name': 'Why', 'enabled': true, 'icon': 'i'},
          {'label': 'no value'},
        ],
      });
      expect(full.title, 'Mirror');
      expect(full.description, isNull);
      expect(full.reloadOnChange, isFalse);
      expect(full.isBaseUrl, isTrue);
      expect(full.options.map((o) => (o.value, o.label, o.defaultValue)), [
        ('x', 'x', 'false'),
        ('y', 'Why', 'true'),
      ]);
      expect(full.options.last.icon, 'i');
      expect(full.options.last.defaultBool, isTrue);
      expect(
        SkyStreamField.fromJson(const {'key': 'k', 'isBaseUrl': true})
            .isBaseUrl,
        isTrue,
      );
      expect(
        SkyStreamField.fromJson(const {'key': 'k', 'default': 'on'})
            .defaultBool,
        isTrue,
      );
      expect(
        SkyStreamField.fromJson({
          'key': 'k',
          'options': [for (var i = 0; i < 150; i++) 'o$i'],
        }).options,
        hasLength(100),
      );
      expect(
        SkyStreamField.fromJson(const {'key': 'k', 'options': 'x'}).options,
        isEmpty,
        reason: 'v2 threw, and lost every setting for one (6D-R2)',
      );
    });
  });
}

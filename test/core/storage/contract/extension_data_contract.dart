/// The extension-data group of the storage contract: the strings plugins keep
/// through the JS bridge and the plugin settings dialog, under keys of their
/// own and apart from the settings.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

void extensionDataContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;

  group('extension data', () {
    test('a value is set, read, replaced and deleted with null', () async {
      final s = storage();
      expect(s.getExtensionData('com_example_alpha::cursor'), isNull);

      await s.setExtensionData('com_example_alpha::cursor', '42');
      expect(s.getExtensionData('com_example_alpha::cursor'), '42');

      await s.setExtensionData('com_example_alpha::cursor', '43');
      expect(s.getExtensionData('com_example_alpha::cursor'), '43');

      await s.setExtensionData('com_example_alpha::cursor', null);
      expect(s.getExtensionData('com_example_alpha::cursor'), isNull);
      await s.setExtensionData('com_example_alpha::cursor', null); // gone
    });

    test('the key forms the bridge writes are kept apart', () async {
      final s = storage();
      final entries = <String, String>{
        'com_example_alpha::watch_cursor': '42',
        'com.example.alpha:preferred_server': 'server-2',
        'com.example.alpha:_provider_enabled_main': 'true',
        'com.example.alpha:_provider_enabled_extra': 'false',
        'com_example_beta::session': 'abc123',
        'legacy_flat_key': 'before-attribution',
      };
      for (final MapEntry(:key, :value) in entries.entries) {
        await s.setExtensionData(key, value);
      }
      for (final MapEntry(:key, :value) in entries.entries) {
        expect(s.getExtensionData(key), value, reason: key);
      }
      await s.setExtensionData(
        'com.example.alpha:_provider_enabled_main',
        null,
      );
      expect(
        s.getExtensionData('com.example.alpha:_provider_enabled_extra'),
        'false',
      );
      expect(
        s.getExtensionData('com.example.alpha:preferred_server'),
        'server-2',
      );
    });

    test(
      'an empty string is a value, and so are unicode and a large one',
      () async {
        final s = storage();
        await s.setExtensionData('com_example_alpha::empty', '');
        expect(s.getExtensionData('com_example_alpha::empty'), '');

        await s.setExtensionData('com.example.beta:display_name', 'Beta · 日本語');
        expect(
          s.getExtensionData('com.example.beta:display_name'),
          'Beta · 日本語',
        );

        final catalog = jsonEncode([
          for (var i = 0; i < 400; i++)
            {
              'id': 'item-$i',
              'title': 'Catalog $i',
              'url': 'https://films.example.test/catalog/$i',
              'tags': ['sample', 'cached'],
            },
        ]);
        expect(catalog.length, greaterThan(30000));
        await s.setExtensionData('com_example_alpha::catalog_cache', catalog);
        expect(s.getExtensionData('com_example_alpha::catalog_cache'), catalog);
      },
    );

    test('extension data and settings do not share keys', () async {
      final s = storage();
      await s.setExtensionData('theme_mode', 'from an extension');
      await s.saveThemeMode('dark');
      expect(s.getExtensionData('theme_mode'), 'from an extension');
      expect(s.getThemeMode(), 'dark');

      await s.setString('shared_probe', 'a setting');
      expect(s.getExtensionData('shared_probe'), isNull);
    });
  });
}

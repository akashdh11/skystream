/// The tracker-outbox group of the storage contract: the one string v2 kept for
/// its queue of tracking writes, which the import takes over and v3's settings
/// no longer fill.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

void outboxContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;
  const name = 'tracking_sync_outbox_v1';

  group('tracker outbox', () {
    test('the queue is read as it was written, and null clears it', () async {
      expect(storage().getString(name), isNull);

      final queue = jsonEncode([
        for (var i = 0; i < 100; i++)
          {
            'key': 'markWatched|${showUrl('$i')}|1x$i||session-$i',
            'op': 'markWatched',
            'progress': 1.0,
            'at': 1700000000000 + i,
            'attempts': 0,
            'next': 0,
            'delivered': const <String>[],
            'item': {'title': 'Show $i · 日本', 'url': showUrl('$i')},
          },
      ]);
      await storage().setString(name, queue);
      expect(storage().getString(name), queue);

      await storage().setString(name, '[]');
      expect(storage().getString(name), '[]');

      await storage().setString(name, null);
      expect(storage().getString(name), isNull);
    });
  });
}

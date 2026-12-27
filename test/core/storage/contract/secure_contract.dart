/// The secure-token group of the storage contract: `SecureTokenStorage` over
/// `getString`/`setString`/`remove`, which is where a plaintext token waits to
/// be moved into the secure store, or stays when the secure store fails.
library;

import 'dart:collection';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/storage/secure_token_storage.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

/// A secure store whose every call fails, as one does on a Linux box with no
/// libsecret. The mock platform keeps its values in the map it is given, so a
/// map that fails is a store that fails.
class _BrokenSecureStore extends MapBase<String, String> {
  Never _fail() => throw StateError('the secure store is not available');

  @override
  String? operator [](Object? key) => _fail();

  @override
  void operator []=(String key, String value) => _fail();

  @override
  void clear() => _fail();

  @override
  Iterable<String> get keys => _fail();

  @override
  String? remove(Object? key) => _fail();
}

/// The secure store refuses every call for the rest of the test.
void _breakSecureStore() {
  FlutterSecureStorage.setMockInitialValues(_BrokenSecureStore());
  // The suite owns the secure store: an empty one goes back before the
  // backend is closed, which may touch it. Tear-downs added by a test run
  // before the group's.
  addTearDown(
    () => FlutterSecureStorage.setMockInitialValues(<String, String>{}),
  );
}

void secureTokensContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;
  SecureTokenStorage tokens() =>
      backend.container.read(secureTokenStorageProvider);

  group('secure tokens', () {
    test(
      'a token is written to the secure store and no plaintext copy',
      () async {
        await tokens().write('trakt_access_token', 'access-0001');
        expect(await tokens().read('trakt_access_token'), 'access-0001');
        expect(storage().getString('trakt_access_token'), isNull);
      },
    );

    test('a write replaces a stale plaintext copy', () async {
      await storage().setString('trakt_access_token', 'stale-plaintext');
      await tokens().write('trakt_access_token', 'access-0002');
      expect(storage().getString('trakt_access_token'), isNull);
      expect(await tokens().read('trakt_access_token'), 'access-0002');
    });

    test(
      'a plaintext token moves into the secure store on its first read',
      () async {
        await storage().setString('simkl_access_token', 'legacy-0003');

        expect(await tokens().read('simkl_access_token'), 'legacy-0003');
        await untilNoPlainCopy(storage(), 'simkl_access_token');
        expect(
          storage().getString('simkl_access_token'),
          isNull,
          reason: 'the plaintext copy is deleted as it moves',
        );
        expect(
          await tokens().read('simkl_access_token'),
          'legacy-0003',
          reason: 'and it is in the secure store now',
        );
      },
    );

    // It says the opposite of what it said before plan 6E (ruling 6E-R5). A
    // plaintext value was then one that v2 had left behind. Now there is one only
    // when the secure store refused it, so it is the newer of the two.
    test(
      'a plaintext value wins over the secure one, which is older',
      () async {
        await tokens().write('mal_access_token', 'secure-0004');
        await storage().setString('mal_access_token', 'plaintext-0004');
        expect(await tokens().read('mal_access_token'), 'plaintext-0004');
      },
    );

    test('a token that was never stored reads null', () async {
      expect(await tokens().read('anilist_access_token'), isNull);
    });

    // The trackers and the player's settings read with nobody to catch an error.
    test('a read that a broken secure store refuses is null, too', () async {
      _breakSecureStore();
      expect(await tokens().read('anilist_access_token'), isNull);
    });

    test('with a secure store that fails, the token is kept in plaintext and '
        'still read', () async {
      _breakSecureStore();

      await tokens().write('trakt_access_token', 'access-0006');
      expect(
        storage().getString('trakt_access_token'),
        'access-0006',
        reason: 'the session is kept where it can be',
      );
      expect(await tokens().read('trakt_access_token'), 'access-0006');
      expect(
        storage().getString('trakt_access_token'),
        'access-0006',
        reason: 'a read that cannot move it leaves it',
      );

      await tokens().delete('trakt_access_token');
      expect(
        storage().getString('trakt_access_token'),
        isEmpty,
        reason: 'the secure store still owes the deletion (ruling 6E-R5)',
      );
      expect(await tokens().read('trakt_access_token'), isNull);
    });

    test('delete removes the token from both places', () async {
      await tokens().write('debrid_api_key', 'key-0005');
      await storage().setString('debrid_api_key', 'plaintext-0005');
      await tokens().delete('debrid_api_key');
      expect(await tokens().read('debrid_api_key'), isNull);
      expect(storage().getString('debrid_api_key'), isNull);
    });
  });
}

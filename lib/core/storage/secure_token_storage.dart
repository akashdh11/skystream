import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show SecureStore, SecureStorePress;

import '../../common/data/data_providers.dart' show secureStoreProvider;

part 'secure_token_storage.g.dart';

/// Secrets for v2's own code: the four trackers' tokens and the subtitle
/// accounts' passwords.
///
/// It hands its calls to the app's one place for secrets
/// ([secureStoreProvider]), whose rules hold here too: a value that the
/// platform's store refuses goes into a plain copy, so a write never loses
/// one, and a copy that v2 or the import left is read, and moves into the
/// store once that takes it.
class SecureTokenStorage {
  SecureTokenStorage(this._secrets);

  final SecureStore _secrets;

  /// The value of [key], or null when there is none, or when the store won't
  /// say: the trackers and the player's settings read theirs with nobody to
  /// catch an error. The store has logged it.
  Future<String?> read(String key) async {
    try {
      return await _secrets.read(key);
    } on Object {
      return null;
    }
  }

  Future<void> write(String key, String value) => _secrets.write(key, value);

  Future<void> delete(String key) => _secrets.delete(key);

  /// The person has pressed what needs one of them ([SecureStorePress]).
  void askAgain() => _secrets.askAgain();
}

@Riverpod(keepAlive: true)
SecureTokenStorage secureTokenStorage(Ref ref) =>
    SecureTokenStorage(ref.watch(secureStoreProvider));

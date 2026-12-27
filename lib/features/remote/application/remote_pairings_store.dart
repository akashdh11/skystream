import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show SecureKeys;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/remote/domain/remote_pairings.dart';

part 'remote_pairings_store.g.dart';

/// What this installation keeps of the phone remote, in the secure store: who is
/// paired, each with the key of the pairing.
///
/// The store is asked as somebody first needs it: on a phone some seconds after
/// the app's first page (`FilmThere`), and on a TV or a computer never at the
/// app's start unless the remote is switched on. Where the system's own takes nothing, the
/// app keeps these keys as it keeps a sign-in then (`AppSecrets`). One that
/// doesn't answer counts as empty until the app closes, and nothing is written
/// over what it may hold.
@Riverpod(keepAlive: true, retry: neverRetry)
class PairingsStore extends _$PairingsStore {
  /// Whether the store has said what it holds.
  bool _isRead = false;

  @override
  Future<RemotePairings> build() async {
    final store = ref.watch(secureStoreProvider);
    _isRead = false;
    try {
      final kept = await store.read(SecureKeys.remotePairings);
      _isRead = true;
      return RemotePairings.decode(kept) ?? RemotePairings.fresh();
    } on Object catch (error) {
      talker.warning(
        'Remote: the pairings are not read (${error.runtimeType})',
      );
      return RemotePairings.fresh();
    }
  }

  /// Makes of what is kept what [how] says, and keeps that.
  Future<void> change(RemotePairings Function(RemotePairings now) how) async {
    final read = await future;
    if (!ref.mounted) return;
    // Another change may have come in while this one waited.
    final next = how(state.value ?? read);
    state = AsyncData(next);
    if (!_isRead) return;
    try {
      await ref
          .read(secureStoreProvider)
          .write(SecureKeys.remotePairings, next.encode());
    } on Object catch (error) {
      talker.warning('Remote: a pairing is not kept (${error.runtimeType})');
    }
  }
}

import '../stores/history_store.dart';
import 'profile_data.dart';

/// The histories of all the profiles, for an add-on's address: the add-ons are
/// everybody's, and what each has watched from one is in a file of their own.
final class EveryHistory implements WatchedAddresses {
  /// Over [files] of the profiles that [ids] names.
  EveryHistory(this._files, {required this._ids});

  final ProfileFiles _files;
  final Future<Iterable<String>> Function() _ids;

  /// Those with something to look through. The one that is open is always there:
  /// its store tells its pages what became of an address.
  Future<List<String>> _there() async => [
    ...{...await _ids(), _files.openId}.where(_files.has),
  ];

  @override
  Future<ReaddressedHistory> readdress(String from, String? to) async {
    final done = <String, ReaddressedHistory>{};
    try {
      for (final id in await _there()) {
        done[id] = await _files.on(
          id,
          (data) => data.history.readdress(from, to),
        );
      }
    } on Object {
      // Whoever asked has no answer to give back, so it is done here.
      for (final MapEntry(key: id, value: rows) in done.entries) {
        await _giveBack(id, rows, from).catchError((Object _) {});
      }
      rethrow;
    }
    return ReaddressedHistory.each(done);
  }

  @override
  Future<void> restore(ReaddressedHistory rows, String address) async {
    for (final id in await _there()) {
      final its = rows.of(id);
      if (its.count == 0 && id != _files.openId) continue;
      await _giveBack(id, its, address);
    }
  }

  Future<void> _giveBack(String id, ReaddressedHistory rows, String address) =>
      _files.on(id, (data) => data.history.restore(rows, address));
}

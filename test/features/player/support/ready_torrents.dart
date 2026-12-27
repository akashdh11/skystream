/// A torrent server for the player's tests.
library;

import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/services/torrent_service.dart';

/// A torrent server that is ready at once.
class ReadyTorrents implements TorrentService {
  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async => 'http://127.0.0.1:9/pack/0';
  @override
  Future<String?> getStreamUrlForFileIndex(int index) async =>
      'http://127.0.0.1:9/pack/$index';
  @override
  Future<TorrentStatus?> getCurrentStatus() async => null;
  @override
  TorrentSettings? takeStartSettings() => null;
  @override
  String? get serverUrl => null;
  @override
  void bufferForNextStart({
    required int cacheMb,
    required int readAheadPercent,
  }) {}
  @override
  Future<TorrentHold> hold(String holder) async =>
      TorrentHold.forTesting(holder);
  @override
  Future<void> release(TorrentHold claim) async {}
  @override
  Future<void> releaseExternal() async {}
  @override
  Future<bool> holdExternal() async => true;
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

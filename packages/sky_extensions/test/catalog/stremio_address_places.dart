import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

/// Where a test's Stremio catalog keeps an add-on's address besides its row: the
/// two stores over [db], one of each as the app has them, unless a test gives its
/// own, and [siteCheck], which takes the addresses it is told to forget.
StremioAddressPlaces addressPlaces(
  AppDatabase db, {
  HistoryStore? history,
  DownloadRecordStore? downloads,
  void Function(String address)? siteCheck,
}) {
  final titles = history ?? HistoryStore(db);
  final records = downloads ?? DownloadRecordStore(db);
  return StremioAddressPlaces(
    history: () => titles,
    downloads: () => records,
    siteCheck: (address) async => siteCheck?.call(address),
    dropReplaced: ExtensionDataStore(db).dropReplaced,
  );
}

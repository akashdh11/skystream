// The sync's look as somebody opens a place that shows what their other devices
// have told: Home and Library by the bar, and Library's Bookmarks and History. How
// often that asks is sync_pace_test.dart's.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:skystream/common/sync/sync.dart';
import 'package:skystream/features/home/presentation/home_screen.dart';

import '../../support/library_page.dart' show tapLibraryTab;
import 'support/library_harness.dart';

/// A sync that says when it hears of a place.
final class _Heard extends Sync {
  _Heard(this._hears);

  final void Function() _hears;

  @override
  SyncState build() => const SyncState();

  @override
  void opened() => _hears();
}

void main() {
  testWidgets('Home and Library’s Bookmarks and History ask for what the other '
      'devices told, as they are opened', (tester) async {
    var heard = 0;
    final library = await pumpLibrary(
      tester,
      counts: countsOf(downloads: 1, bookmarks: 1, history: true),
      more: [syncProvider.overrideWith(() => _Heard(() => heard++))],
    );
    // As the app's start does, once its data is ready.
    library.container.read(syncProvider);
    expect(library.shown, LibraryTab.downloads);
    await tester.pumpAndSettle();
    expect(heard, 0);

    for (final (tab, times) in [
      (LibraryTab.bookmarks, 1),
      (LibraryTab.history, 2),
      // They are this device's own.
      (LibraryTab.downloads, 2),
      (LibraryTab.bookmarks, 3),
    ]) {
      await tapLibraryTab(tester, tab);
      await tester.pumpAndSettle();
      expect(heard, times, reason: tab.name);
    }

    await library.goTab(AppDestination.home);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(heard, 4);
    await library.goTab(AppDestination.library);
    expect(library.shown, LibraryTab.bookmarks);
    expect(heard, 5);
    await library.goTab(AppDestination.settings);
    expect(heard, 5);
  });

  testWidgets('they make no sync where none has begun', (tester) async {
    final library = await pumpLibrary(tester);
    await tapLibraryTab(tester, LibraryTab.bookmarks);
    await library.goTab(AppDestination.home);
    expect(library.container.read(syncProvider.exists), isFalse);
  });
}

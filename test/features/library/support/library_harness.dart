// Library over the app's own router, with made-up tabs and numbers (plan 5A,
// task 5A-5).

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show StreamController, unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfIcons,
        NfTabs,
        NfToolbar,
        NfToolbarAction;
import 'package:sky_core/sky_core.dart'
    show AppDestination, LibraryTab, StremioTitle;
import 'package:sky_data/sky_data.dart'
    show DownloadRow, ListedBookmark, PrefKeys, WatchedTitle;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, findStop;
import 'package:skystream/common/data/data_providers.dart'
    show
        bookmarkStoreProvider,
        collectionStoreProvider,
        dataReadyProvider,
        historyStoreProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/setting_value.dart'
    show storedPrefProvider;
import 'package:skystream/features/library/application/library_bookmarks.dart';
import 'package:skystream/features/library/application/library_collections.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_history.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';

import '../../../support/library_page.dart';
import '../../../support/pump_router_app.dart';
import 'downloads.dart';
import 'shelf.dart';

/// How high a made-up row is, in dp.
const double kRowHeight = 100;

/// The number of downloads, of bookmarks, and whether anything was watched, as
/// their stores have said. One that isn't given is still to come.
LibraryCounts countsOf({
  int? downloads,
  int? bookmarks,
  bool? history,
}) => LibraryCounts(
  downloads: downloads == null ? const AsyncLoading() : AsyncData(downloads),
  bookmarks: bookmarks == null ? const AsyncLoading() : AsyncData(bookmarks),
  history: history == null ? const AsyncLoading() : AsyncData(history),
);

/// [tab] with [count] made-up rows, each [kRowHeight] high and a focus stop,
/// `library-<tab>.<index>`, and a toolbar of the kit's when [toolbar]. The
/// index of each row that is built is added to [built].
LibraryFrame rowsOf(
  LibraryTab tab, {
  int count = 40,
  bool toolbar = false,
  List<int>? built,
}) => LibraryFrame(
  tab: tab,
  toolbar: toolbar
      ? NfToolbar(
          id: 'library-toolbar',
          icon: NfIcons.download,
          title: 'Made up',
          actions: [
            for (final (id, icon) in [
              ('one', NfIcons.refresh),
              ('two', NfIcons.alert),
            ])
              NfToolbarAction(id: id, icon: icon, label: id, onPressed: () {}),
          ],
        )
      : null,
  entryStop: rowStop(tab, 0),
  slivers: [
    FocusGroup(
      id: 'library-${tab.name}',
      kind: FocusGroupKind.list,
      child: SliverFixedExtentList(
        itemExtent: kRowHeight,
        delegate: SliverChildBuilderDelegate((context, index) {
          built?.add(index);
          return TestStop(rowStop(tab, index), order: index);
        }, childCount: count),
      ),
    ),
  ],
);

/// The stop of [tab]'s made-up row [index].
String rowStop(LibraryTab tab, int index) => 'library-${tab.name}.$index';

/// The stop of [tab] on the tabs.
String tabStop(LibraryTab tab) => 'library-tabs.${tab.name}';

/// What a case has put in the tabs, and what it says is in them.
final class _MadeUp<T> extends Notifier<T> {
  _MadeUp(this._first);

  final T _first;

  @override
  T build() => _first;

  void put(T value) => state = value;
}

final _frames =
    NotifierProvider<
      _MadeUp<Map<LibraryTab, LibraryFrame>>,
      Map<LibraryTab, LibraryFrame>
    >(() => _MadeUp({for (final tab in LibraryTab.values) tab: rowsOf(tab)}));

final _counts = NotifierProvider<_MadeUp<LibraryCounts>, LibraryCounts>(
  () => _MadeUp(countsOf()),
);

/// Whether the person has the watch history on.
final _records = NotifierProvider<_MadeUp<bool>, bool>(() => _MadeUp(true));

/// What [state] says, as the provider of a list gives it.
Stream<List<T>> _listOf<T>(AsyncValue<List<T>> state) => switch (state) {
  AsyncData(:final value) => Stream.value(value),
  AsyncError(:final error) => Stream.error(error),
  _ => StreamController<List<T>>().stream,
};

/// Pumps the app at [location], which is Library unless given, on [preset].
///
/// Its counts are [counts], which [LibraryHarness.count] changes. Its tabs are
/// [frames], each forty rows unless given, which [LibraryHarness.show]
/// changes; with [real] they are the app's own instead, with as many made-up
/// bookmarks as the counts say, and a watched film when they say that
/// something was watched. With a [shelf] they are the app's own too, and
/// Bookmarks and History have their rows and their number from there.
///
/// What is installed is nothing, or what [providers] says. It speaks English,
/// or Arabic from right to left, or [language].
///
/// The watch history is on, until [LibraryHarness.record] switches it. [more] comes
/// behind the harness's own overrides.
Future<LibraryHarness> pumpLibrary(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
  LibraryCounts? counts,
  List<LibraryFrame> frames = const [],
  bool real = false,
  Shelf? shelf,
  Stream<SearchableProviders>? providers,
  String location = '/library',
  ValueNotifier<Locale>? language,
  List<Override> more = const [],
}) async {
  final asked = <LibraryTab>[];
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    reduceMotion: reduceMotion,
    location: location,
    locale: language,
    overrides: [
      if (providers != null)
        searchableProvidersProvider.overrideWith((ref) => providers),
      _counts.overrideWith(
        () => _MadeUp(
          counts ?? countsOf(downloads: 1, bookmarks: 1, history: true),
        ),
      ),
      storedPrefProvider(PrefKeys.watchHistoryEnabled)
          .overrideWithBuild((ref, _) => ref.watch(_records)),
      libraryCountsProvider.overrideWith((ref) {
        final counts = ref.watch(_counts);
        return shelf == null
            ? counts
            : LibraryCounts(
                downloads: counts.downloads,
                bookmarks: ref.watch(libraryBookmarkCountProvider),
                history: ref.watch(libraryHasHistoryProvider),
              );
      }),
      if (shelf != null) ...[
        dataReadyProvider.overrideWith((ref) => Future<void>.value()),
        bookmarkStoreProvider.overrideWithValue(shelf.bookmarks),
        historyStoreProvider.overrideWithValue(shelf.history),
        collectionStoreProvider.overrideWithValue(shelf.collections),
        libraryBookmarksProvider.overrideWith(libraryBookmarks),
        libraryCollectionsProvider.overrideWith(libraryCollections),
        libraryHistoryProvider.overrideWith(libraryHistory),
      ],
      // As many downloads as the counts say.
      if (real || shelf != null)
        libraryDownloadsProvider.overrideWith(
          (ref) => _listOf<DownloadRow>(
            ref
                .watch(_counts)
                .downloads
                .whenData(
                  (count) => [
                    for (var place = 0; place < count; place++)
                      rowOf('$place', title: 'Film $place'),
                  ],
                ),
          ),
        ),
      if (shelf == null && real) ...[
        libraryBookmarksProvider.overrideWith(
          (ref) => _listOf<ListedBookmark>(
            ref
                .watch(_counts)
                .bookmarks
                .whenData(
                  (count) => [
                    for (var place = 0; place < count; place++)
                      (bookmark: filmAt(place), progress: null),
                  ],
                ),
          ),
        ),
        libraryHistoryProvider.overrideWith(
          (ref) => _listOf<WatchedTitle>(
            ref
                .watch(_counts)
                .history
                .whenData(
                  (some) => [
                    if (some) (entry: watchedAt(0), isFinished: false),
                  ],
                ),
          ),
        ),
      ],
      if (shelf == null && !real) ...[
        _frames.overrideWith(
          () => _MadeUp({
            for (final tab in LibraryTab.values) tab: rowsOf(tab),
            for (final frame in frames) frame.tab: frame,
          }),
        ),
        libraryPage(
          LibraryScreen.withFrames((tab, context, ref) {
            asked.add(tab);
            return ref.watch(_frames.select((frames) => frames[tab]!));
          }),
        ),
      ],
      ...more,
    ],
  );
  return LibraryHarness._(tester, app, asked);
}

/// Library in the app, as a case drives it.
final class LibraryHarness {
  LibraryHarness._(this.tester, this.app, this.asked);

  final WidgetTester tester;
  final RouterHarness app;

  /// The tab of each made-up frame the screen has asked for, in turn. A tab of
  /// the app's own builds its rows anew whenever it is asked.
  final List<LibraryTab> asked;

  ProviderContainer get container => app.container;

  /// The tab chosen in this run, or null.
  LibraryTab? get chosen => container.read(libraryTabProvider);

  /// The tab on show: the one selected on the tabs, which may have scrolled
  /// away, and the only one whose made-up rows are there. Null while none is
  /// selected.
  LibraryTab? get shown {
    final selected = tester
        .widget<NfTabs>(find.byType(NfTabs, skipOffstage: false))
        .selected;
    for (final row in tester.widgetList<TestStop>(
      find.byType(TestStop, skipOffstage: false),
    )) {
      expect(row.id, startsWith('library-$selected.'));
    }
    return LibraryTab.values.asNameMap()[selected];
  }

  /// Gives the tab [frame] is of another frame. It is drawn in the next one.
  void show(LibraryFrame frame) => container.read(_frames.notifier).put({
    ...container.read(_frames),
    frame.tab: frame,
  });

  /// Has the stores say [counts]. They are drawn in the next frame.
  void count(LibraryCounts counts) =>
      container.read(_counts.notifier).put(counts);

  /// Switches the watch history on or off, as Settings does. It is drawn in
  /// the next frame.
  void record({required bool on}) => container.read(_records.notifier).put(on);

  /// Has [tab] chosen, as from outside Library.
  Future<void> choose(LibraryTab tab) async {
    container.read(libraryTabProvider.notifier).choose(tab);
    await tester.pumpAndSettle();
  }

  /// The box of [tab] on the tabs, which may lie outside the window.
  Rect tabBox(LibraryTab tab) => tester.getRect(findStop(tabStop(tab)));

  /// Goes to another tab of the app, as its navigator does.
  Future<void> goTab(AppDestination tab) async {
    container.read(appNavigatorProvider).goTab(tab);
    await tester.pumpAndSettle();
  }

  /// Opens a made-up title page over the tabs.
  Future<void> openTitle() async {
    unawaited(
      container
          .read(appNavigatorProvider)
          .openTitle(const StremioTitle('movie', 'tt1')),
    );
    await tester.pumpAndSettle();
  }

  /// Back, as the system's is.
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// The position of Library's scroll view.
  ScrollPosition get scroll => tester
      .state<ScrollableState>(
        find.descendant(of: page, matching: find.byType(Scrollable)).first,
      )
      .position;

  /// Library's scroll view.
  Finder get page => find.descendant(
    of: find.byType(LibraryScreen),
    matching: find.byType(CustomScrollView),
  );

  /// Scrolls to [offset] at once.
  Future<void> scrollTo(double offset) async {
    scroll.jumpTo(offset);
    await tester.pumpAndSettle();
  }
}

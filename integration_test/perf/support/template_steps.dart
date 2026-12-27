/// The perf suites' steps over 2J's plain screens (plan 2J, Task 2J-11;
/// Ruling 2J-14): SkyStream's own template, installed through its catalog from
/// a test server in the suite's own process (Ruling 2J-21), as Task 2J-10's
/// device test serves it, then a search that its section answers and its first
/// title's page. The memory tour samples each, beside the extensions page, and
/// a play of that title's first episode (plan 2I, Task 2I-1; Ruling 2I-12),
/// whose links the player asks the template for (plan 4A, Task 4A-4); the
/// UI-isolate suite measures each one's largest gap but the play's. No budget
/// judges any of them: their figures are a rehearsal for a phase's perf-log
/// entry, and they never gate a budgeted measurement (Ruling 2J-57,
/// [carryOn]).
///
/// It waits in real time (`perf_report.dart`). Only the Backs of
/// [TemplateSteps.leaveTitle] and [TemplateSteps.leavePlayer] pump, through
/// sky_test's `press`, as the memory tour's Backs to close its own player
/// do; nothing else here pumps, unlike `ExploreSteps.landRows` and Search's
/// focus landing (`SearchSteps._untilFocused`).
// What could not be taken off the app is printed, as are steps a suite carried
// on past: neither is a suite's measure.
// ignore_for_file: avoid_print
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCatalog;
import 'package:sky_test/sky_test.dart' show TestHttpServer, press;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableState, searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/provider_links.dart'
    show PickedLink;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;

import '../../support/template_repository.dart';
import '../../support/test_undo.dart';
import 'perf_report.dart';

/// SkyStream's template on the app, for the steps over 2J's screens.
///
/// - [serve] puts it on a new [TestHttpServer], and [install] installs it as
///   the extension page does: its repository added, then its one plugin
///   installed from it, through SkyStream's catalog, which the page reads
///   from `extensionCatalogsProvider` (it is `skyStreamCatalogProvider`'s);
/// - [search] searches [query] on the Search tab, and [openFirstTitle] opens
///   the first title of the template's section on its page, which
///   [leaveTitle] closes;
/// - [play] plays that title's first episode, or its film, as its page does,
///   and [leavePlayer] closes the player;
/// - [remove] takes it off the app again, leaving no row. A suite calls it in
///   a `finally` once it is done with it, so that the suites and the runs
///   after it start without it, as they would have: `run_android.sh` drives
///   its suites one after another on the preview app's own data.
final class TemplateSteps {
  TemplateSteps._(this._container, this._server, this.template);

  /// Serves the template on a new [TestHttpServer] for the app of
  /// [container], its streams at [media]: by default a path of the server's
  /// own, which answers 404, for a suite that plays nothing.
  static Future<TemplateSteps> serve(
    ProviderContainer container, {
    Uri? media,
  }) async {
    final server = await TestHttpServer.start();
    try {
      final template = await TemplateRepository.start(
        server,
        media: media ?? server.base.resolve('media/silence.wav'),
      );
      return TemplateSteps._(container, server, template);
    } on Object {
      await server.close();
      rethrow;
    }
  }

  /// What the steps search: both of the template's results hold the word, so
  /// its section keeps both through the search's title words.
  static const String query = 'example';

  final ProviderContainer _container;
  final TestHttpServer _server;

  /// The template as the server serves it.
  final TemplateRepository template;

  /// SkyStream's catalog, read as the extension page reads it, at each use.
  ExtensionCatalog get _catalog => _container
      .read(extensionCatalogsProvider)
      .firstWhere((catalog) => catalog.system == ExtensionSystem.skystream);

  /// The finder of title pages, offstage ones too (Ruling 2J-24 (4)).
  static final Finder _titlePages = find.byType(
    TitleScreen,
    skipOffstage: false,
  );

  /// The page [openFirstTitle] opened, as it names itself, which is what its
  /// state is read by. Null until the page has loaded, and once [leaveTitle]
  /// has closed it.
  TitlePageKey? _page;

  /// Installs the template as the extension page does, under a scope of its
  /// own: its repository added, then its plugin installed from it, each
  /// within 15 s. Then it waits up to 30 s for its provider to be ready in
  /// the searchable-providers view: its plugin registered and serving.
  ///
  /// The view is listened to while it waits. Riverpod pauses a provider that
  /// nothing listens to, its stream included, and a `read` alone listens and
  /// stops in one go, so a view whose screens are all gone, as the Search
  /// tab is once another tab shows, would never move.
  ///
  /// It fails at once when this launch leaves extensions out (safe start),
  /// since the provider would never be ready.
  Future<void> install() async {
    expect(
      _container.read(safeStartDecisionProvider).skipExtensions,
      isFalse,
      reason:
          'two earlier launches ended before first idle, so this one leaves '
          'extensions out (safe start), and the template would never be ready',
    );
    final catalog = _catalog;
    final scope = CallScope();
    await _within(
      catalog.addRepository(template.repositoryUrl, scope: scope),
      scope,
      "the template's repository to be added",
    );
    await _within(
      catalog.install(
        template.plugin,
        repositoryUrl: template.repositoryUrl,
        scope: scope,
      ),
      scope,
      'the template to install',
    );
    final view = _container.listen(searchableProvidersProvider, (_, _) {});
    SearchableProvider? entry() => view.read().value?.entryFor(template.plugin);
    try {
      await pollUntil(
        () => entry()?.state == SearchableState.ready,
        within: const Duration(seconds: 30),
        what: "the template's provider to be ready",
      );
    } on TestFailure catch (failure) {
      throw TestFailure('${failure.message} Its entry: ${entry() ?? 'none'}.');
    } finally {
      view.close();
    }
  }

  /// The template's section of the Search tab's query, keyed by its plugin:
  /// its base provider's (Ruling 2J-6).
  SearchSection? get _section => _container
      .read(searchScreenControllerProvider)
      .sectionOf(template.plugin.key);

  /// Searches [query] through the Search tab's controller, whose `submit` the
  /// tab's field ends in, and waits up to 30 s for the template's section to
  /// answer with results.
  ///
  /// The Search tab must show, its screen holding the controller: a
  /// controller read without it would go as soon as it was made, and its
  /// search with it.
  Future<void> search() async {
    expect(
      _container.read(searchScreenControllerProvider.exists),
      isTrue,
      reason: 'the Search tab shows, and its screen holds its controller',
    );
    _container.read(searchScreenControllerProvider.notifier).submit(query);
    await pollUntil(
      () => _section?.status == SearchSectionStatus.results,
      within: const Duration(seconds: 30),
      what: 'the template\'s section to answer "$query" with results',
    );
  }

  /// Opens the first title of the template's section on its page, as its
  /// card does (`AppNavigator.openTitle`), and waits up to 30 s for the page
  /// to show it loaded. The page's own load is read, once the page is there
  /// and holds it ([untilFoundAndLoaded]), and the page is kept for [play].
  Future<void> openFirstTitle() async {
    final hit = _section!.hits.first;
    _page = null;
    unawaited(_container.read(appNavigatorProvider).openTitle(hit.target));
    _page = await untilFoundAndLoaded<TitlePageKey>(
      find: () {
        final pages = _titlePages.evaluate();
        return pages.isEmpty ? null : titlePageOf(pages.first);
      },
      loaded: (page) => _container.read(page.load) is TitleLoaded,
      within: const Duration(seconds: 30),
      what: 'the page of "${hit.title}" to load',
    );
  }

  /// Presses Back on the title page, and waits up to 10 s for it to go. One
  /// press only: a second, after a first that was slow to pop, would reach
  /// the tab under the page.
  Future<void> leaveTitle(WidgetTester tester) async {
    await press(tester, 'B');
    await pollUntil(
      () => _titlePages.evaluate().isEmpty,
      within: const Duration(seconds: 10),
      what: 'the title page to close on Back',
    );
    _page = null;
  }

  /// Plays the open title's first episode, or its film, as its page does
  /// (`title_screen.dart`; plan 4A, R1): through TitleLaunch.playProvider,
  /// unawaited, since it completes only when the player closes. It waits for
  /// playerUpProvider to say the player is up
  /// (10 s), then for mediaRequests to pass the count taken before the start
  /// (40 s): the player asks the template for its links first.
  Future<void> play({required int Function() mediaRequests}) async {
    final page = _page;
    final load = page == null ? null : _container.read(page.load);
    if (page == null || load is! TitleLoaded) {
      throw TestFailure(
        'No title page that openFirstTitle opened is loaded to play from: '
        '${load ?? 'none'}.',
      );
    }
    final shelf = _container.read(page.shelf)!;
    final up = _container.read(playerUpProvider);
    final asked = mediaRequests();
    unawaited(
      _container
          .read(page.launch.notifier)
          .playProvider(
            SourcesRequest(
              title: load.title,
              episode: shelf.kind == TitleKind.series
                  ? shelf.episodes.first
                  : null,
            ),
            prompts: const _OurPlayer(),
          ),
    );
    await pollUntil(
      () => up.value,
      within: const Duration(seconds: 10),
      what: 'the player to come up',
    );
    await pollUntil(
      () => mediaRequests() > asked,
      within: const Duration(seconds: 40),
      what: "the player to ask for one of the template's sources",
    );
  }

  /// Up to three Backs, 2 s apart, while the player is on top, then its close
  /// within 10 s, its exit included, as the tour's player step leaves it.
  Future<void> leavePlayer(WidgetTester tester) async {
    final onTop = _container.read(playerOnTopProvider);
    final up = _container.read(playerUpProvider);
    await pressWhile(() => onTop.value, () => press(tester, 'B'));
    await pollUntil(
      () => !up.value,
      within: const Duration(seconds: 10),
      what: 'the player to close on Back',
    );
  }

  /// Takes the template off the app, leaving no row ([takeBack], Ruling
  /// 2K-19): uninstalled through its catalog when it is installed, as a
  /// person's uninstall takes its files, then its plugin's row, its failure
  /// rows and its repository's row deleted, each step within 10 s and
  /// whatever came of the others. Then it stops the server, which drops its
  /// connections and so cannot hang.
  ///
  /// It never throws, since a suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: what could not be taken back is
  /// printed as a `PERF_TEMPLATE` line, with the first failure.
  Future<void> remove() async {
    try {
      await takeBack(
        _container,
        _catalog,
        plugins: [template.plugin],
        repositories: [template.repositoryUrl],
      );
    } on Object catch (error) {
      print('PERF_TEMPLATE could not take the template back: $error');
    }
    try {
      await _server.close();
    } on Object catch (error) {
      print('PERF_TEMPLATE could not stop its server: $error');
    }
  }
}

/// What steps threw that a suite carried on past ([carryOn]), kept for the
/// suite to throw once it is done.
final class KeptFailure {
  KeptFailure._(this.error, this.stackTrace);

  /// What the steps threw.
  final Object error;

  /// Where they threw it.
  final StackTrace stackTrace;

  /// Throws [error] again, with its own [stackTrace].
  Never throwAgain() => Error.throwWithStackTrace(error, stackTrace);
}

/// Runs [steps], and gives what they threw, or null when they passed
/// (Ruling 2J-57: off-budget steps never gate budgeted measurements).
///
/// What they threw is kept, never thrown, and printed as a `PERF_FAILED` line
/// that names them by [what]. So a suite carries on past steps no budget
/// judges to the measurements a budget needs, and fails with them once those
/// are taken ([KeptFailure.throwAgain]). The line keeps clear of the memory
/// tour's `PERF_TOUR ` lines, which memory_tour.sh reads.
Future<KeptFailure?> carryOn(String what, Future<void> Function() steps) async {
  try {
    await steps();
    return null;
  } on Object catch (error, stackTrace) {
    print('PERF_FAILED $what, carried on past: $error');
    return KeptFailure._(error, stackTrace);
  }
}

/// Waits up to [within] for a page to show what [loaded] looks for, and gives
/// the page's key: [find] looks for the page, and gives its key once it is
/// there. From then on only [loaded] is asked, of that key, every 16 ms
/// (Ruling 2J-57, M2).
///
/// [find] walks the widget tree, and [loaded] reads a provider: the wait walks
/// the tree only until the page is there, so a probe around it measures the
/// page, not the harness.
Future<K> untilFoundAndLoaded<K extends Object>({
  required K? Function() find,
  required bool Function(K key) loaded,
  required Duration within,
  required String what,
}) async {
  K? key;
  await pollUntil(
    () {
      final found = key ??= find();
      return found != null && loaded(found);
    },
    within: within,
    what: what,
  );
  return key!;
}

/// [call], or a [TestFailure] that names [what] once [within] has passed, with
/// [scope] cancelled, so nothing it started runs on.
Future<T> _within<T>(
  Future<T> call,
  CallScope scope,
  String what, {
  Duration within = const Duration(seconds: 15),
}) => call.timeout(
  within,
  onTimeout: () {
    scope.cancel();
    throw TestFailure(
      'Timed out after ${within.inSeconds} s waiting for $what.',
    );
  },
);

/// The page of a play in the app's own player: a round never sets another.
final class _OurPlayer implements OtherPlayerPage {
  const _OurPlayer();

  @override
  Future<PickedLink?> pickLink(SourcesRequest request, OtherPlayer player) =>
      throw TestFailure('${player.name} is set: this round plays in ours.');

  @override
  Future<T?> whilePreparing<T extends Object>(
    Future<T> Function(CallScope scope) work,
  ) => throw TestFailure('a torrent is prepared: this round plays in ours.');

  @override
  void tell(OtherPlayerNote note, OtherPlayer player) =>
      throw TestFailure('${player.name} is set: this round plays in ours.');
}

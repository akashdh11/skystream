import 'dart:async';
import 'dart:math' show max;
import 'dart:ui' show Locale;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, HeightOrder, NuvioStreamRequest;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem, titleDownloadsProvider;
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridSettingsProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblem;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/nuvio_passwords.dart'
    show nuvioPasswordsMissingProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesPurpose, SourcesRequest;
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/sources/link_tester.dart';
import 'package:skystream/common/sources/source_filter_strip.dart'
    show SourceFilter;
import 'package:skystream/common/sources/source_link.dart' show SourceLink;
import 'package:skystream/common/sources/source_row.dart' show SourceDownload;
import 'package:skystream/core/network/link_probe_service.dart'
    show linkProbeServiceProvider;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;
import 'package:skystream/features/title/application/sources_checks.dart';
import 'package:skystream/features/title/application/sources_debrid.dart';
import 'package:skystream/features/title/application/sources_save.dart';
import 'package:skystream/features/title/application/sources_view.dart';
import 'package:skystream/features/title/application/title_finders.dart'
    show LinkFinders, providersOnIn;

part 'sources_view_controller.g.dart';

/// How long whoever was switched on waits to be asked, for others that come with
/// it: Install all switches one on after the other.
const _aMoment = Duration(milliseconds: 500);

/// One open sources panel (phase 4, 4A-6): it gathers the links to its
/// request's title, has them tested, and says everything the panel shows
/// ([SourcesView]).
///
/// A request is equal only to itself, so each panel that opens has a
/// controller, and with it a gather and tests, of its own. They run under one
/// scope, which ends when the panel goes: every call and every test with it.
///
/// **When it makes a view** (4A-R3). The first one is there at once, for the
/// frame the panel opens in, and nobody is asked before that one is drawn.
/// After that whoever has news, the gatherer, the tester or the person, asks
/// for one, and it is made at the start of the next frame, before that frame
/// is built: ten answers in one frame are one view. None is made while a
/// finger is down ([hold]), so that no row moves under it. Without news no
/// frame is asked for.
@riverpod
class SourcesViewController extends _$SourcesViewController {
  /// The panel's scope: everything it asks and tests runs under it.
  late CallScope _scope;
  late SourcesViewMaker _maker;
  late LinkGatherer _gatherer;
  late LinkTester _tester;

  /// The site checks that whom it asks have met; null until it asks.
  SourcesChecks? _checks;

  /// Which height is best on this device now. No link is shown before that is
  /// known: the list would be sorted anew under the person's eyes.
  HeightOrder? _heights;
  var _knowsHeights = false;

  // What the person made of the panel.
  var _filters = const SourcesFilters();
  bool? _isUnavailableOpen;
  int? _held;

  /// The title Nuvio's scrapers are asked for instead of the request's own.
  NuvioAim? _aim;

  /// How many fingers are down on it.
  var _fingers = 0;

  /// Whether something lies over the panel.
  var _isCovered = false;

  /// What asks those who were switched on, while nothing lies over it.
  Timer? _newcomersSoon;

  /// Whether there is news that no view shows yet, and the frame asked for it.
  var _hasNews = false;
  int? _frame;

  /// Whether a view is being made, which has what comes meanwhile.
  var _isMaking = false;

  /// How many views were made.
  @visibleForTesting
  int debugViews = 0;

  @override
  SourcesView build(SourcesRequest request) {
    final scope = _scope = CallScope();
    ref
      ..onDispose(end)
      // Listened to, not watched: a build would be another gather.
      ..listen(appLocaleProvider, (_, locale) {
        _maker = _makerIn(locale);
        _tell();
      })
      ..listen(sourcesSaveProvider(request), (_, _) => _tell())
      ..listen(_onItsWay, (_, _) => _tell());
    _maker = _makerIn(ref.read(appLocaleProvider));
    if (canHaveTorrents(request)) {
      // Weak: the panel has them read once. Whoever listened would keep a store
      // that didn't say from being asked again, by a play too.
      ref.listen(debridSettingsProvider, weak: true, (_, now) {
        _maker.hasDebrid = now.value?.isConfigured ?? false;
        _tell();
      });
    }
    scheduleMicrotask(() {
      if (scope.isCancelled) return;
      _start();
      unawaited(_learnHeights(scope));
    });
    const nobodyYet = GatheredLinks(links: [], finders: [], isGathering: true);
    _maker.rank(nobodyYet, const {}, _filters);
    return _maker.make(
      const {},
      canSearchByHand: ref.read(sourcesCallsProvider).nuvioActive,
    );
  }

  Future<void> _learnHeights(CallScope scope) async {
    final heights = await ref.read(heightOrderProvider)();
    if (scope.isCancelled) return;
    _heights = _maker.heights = heights;
    _knowsHeights = true;
    if (_hasNews) _tell();
  }

  /// The torrent whose file debrid is asked for, to save it.
  late final _onItsWay = sourcesDebridProvider(request)
      .select((wait) => wait != null && wait.isToSave ? wait.link : null);

  /// How the link that is saved is doing, null for none. While debrid is asked
  /// for it, that is a check too.
  LinkSave? get _saving {
    final link = ref.read(_onItsWay);
    return link == null
        ? ref.read(sourcesSaveProvider(request))
        : (link: link, shows: SourceDownload.checking);
  }

  SourcesViewMaker _makerIn(Locale locale) =>
      SourcesViewMaker(
          title: request.title,
          episode: request.episode,
          l10n: textsIn(locale),
          canSave: ref.read(titleDownloadsProvider) != null,
          onlySaves: request.purpose == SourcesPurpose.download,
        )
        ..heights = _heights
        ..hasDebrid =
            canHaveTorrents(request) &&
            (ref.read(debridSettingsProvider).value?.isConfigured ?? false);

  void _start() {
    final SourcesRequest(:title, :episode) = request;
    final calls = ref.read(sourcesCallsProvider);
    final changes = calls.registriesChanged.listen((_) => _registryChanged());
    unawaited(_scope.whenCancelled.then((_) => changes.cancel()));
    // Before the first request, which may meet a site's check at once.
    final askedAt = clock.now();
    _gatherer = LinkGatherer(
      calls: calls,
      stremio: stremioRequestOf(title, episode),
      nuvio: _ownOfNuvio(),
      nuvioGap: nuvioGapOf(title.item, episode),
      scope: _scope,
      onChange: _tell,
    );
    _tester = LinkTester(
      probe: ref.read(linkProbeServiceProvider),
      scope: _scope,
      onChange: _tell,
    );
    _checks = SourcesChecks(
      checks: ref.read(hostChecksProvider),
      gatherer: _gatherer,
      keyOf: (finder) => _maker.lineIdOf(finder),
      onChange: _tell,
      since: askedAt,
    );
    _tell();
  }

  /// What Nuvio's scrapers are asked for the request's own title.
  NuvioStreamRequest? _ownOfNuvio() => nuvioRequestOf(
    request.title.item,
    request.episode,
    hasTmdbKey: ref.read(sourcesCallsProvider).hasTmdbKey,
  );

  /// The panel leaves: every call and test ends, and what still comes is
  /// neither ranked nor shown. It goes with the controller too.
  void end() {
    _scope.cancel();
    _newcomersSoon?.cancel();
    _checks?.end();
    if (_frame case final frame?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
      _frame = null;
    }
  }

  // -- The views --------------------------------------------------------------

  /// There is news: a view is made of it in the next frame, or once the last
  /// finger is up and the order of the heights is known. A finger can outlast
  /// the panel, and that is no news.
  void _tell() {
    if (_isMaking) return;
    _hasNews = true;
    if (_fingers > 0 || !_knowsHeights || _scope.isCancelled) return;
    _frame ??= SchedulerBinding.instance.scheduleFrameCallback(_show);
  }

  void _show(Duration _) {
    _frame = null;
    if (_fingers > 0) return;
    _hasNews = false;
    debugViews++;
    final checks = _checks!;
    // Whom this asks again, since a site has cleared, are in this very view.
    _isMaking = true;
    checks.listChanged();
    _isMaking = false;
    // In this order: the tests are given the list as it will be shown, the
    // whole of it, and the view shows those that this starts.
    _tester.test(_maker.rank(_gatherer.snapshot, _tester.tests, _filters));
    state = _maker.make(
      _tester.tests,
      held: _held,
      unavailableOpen: _isUnavailableOpen,
      checks: checks.rows,
      areChecksOpen: checks.isOpen,
      canSearchByHand: ref.read(sourcesCallsProvider).nuvioActive,
      areAllOff: _areAllOff,
      aim: _aim,
      saving: _saving,
    );
    _filters = _maker.settled();
  }

  /// Whether nobody is on because the person has switched all of them off, as the
  /// title's page has it.
  bool _areAllOff() {
    final calls = ref.read(sourcesCallsProvider);
    final providersOn = providersOnIn(ref.read(searchableProvidersProvider));
    return providersOn != null &&
        LinkFinders(
          addonsOn: calls.findersOn(ExtensionSystem.stremio),
          scrapersOn: calls.findersOn(ExtensionSystem.nuvio),
          providersOn: providersOn,
        ).areOff;
  }

  /// Asks whoever was switched on, and says anew why nobody is asked where nobody
  /// was: the last one can be gone by now, or another be there.
  void _askNewcomers() {
    _gatherer.askNewcomers();
    if (state.empty?.cause == SourcesEmptyCause.noneOn) _tell();
  }

  /// A finger is down on the panel ([isDown]), or up again: once for each
  /// pointer that goes down, and once for each that is up or cancelled.
  void hold(bool isDown) {
    _fingers = max(0, _fingers + (isDown ? 1 : -1));
    if (_hasNews) _tell();
  }

  /// The focus is on [row] once the person has moved, or on none
  /// (`SourceList.onHeld`): that link stays in its section until it goes on.
  void held(int? row) {
    _held = row;
    if (_maker.keepsBack) _tell();
  }

  /// Something lies over the panel now ([isCovered]), or has gone from it, as
  /// Settings does. Then those are asked who were switched on meanwhile, the
  /// scrapers whose password was entered, and all of them where they had nothing
  /// to be asked by before there was a TMDB key; nobody else is.
  void cover(bool isCovered) {
    _isCovered = isCovered;
    _newcomersSoon?.cancel();
    _newcomersSoon = null;
    // The panel is being built.
    if (!isCovered) scheduleMicrotask(_catchUp);
  }

  void _catchUp() {
    if (_scope.isCancelled) return;
    if (!_gatherer.canAskNuvio) {
      if (_ownOfNuvio() case final own?) _gatherer.repoint(own);
    }
    _askNewcomers();
    final missing = ref.read(nuvioPasswordsMissingProvider);
    final entered = {
      for (final finder in _gatherer.snapshot.finders)
        if (finder.problem == ExtensionProblem.passwordLost &&
            !missing.contains(finder.id))
          finder.id,
    };
    if (entered.isNotEmpty) _gatherer.retry(entered);
  }

  /// Something was installed, removed or switched. An install goes on without its
  /// page, so it can end while the panel is open: whom it brings is asked a
  /// moment later, with those that come in that moment. Whoever comes while
  /// something lies over the panel is asked on the return.
  ///
  /// The registries say it as they are first listened to, too. Nobody is new
  /// then.
  void _registryChanged() {
    if (_isCovered || _scope.isCancelled) return;
    _newcomersSoon ??= Timer(_aMoment, () {
      _newcomersSoon = null;
      _askNewcomers();
    });
  }

  // -- The person -------------------------------------------------------------

  /// A press of [chip].
  void toggle(SourceFilter chip) {
    _filters = _filters.toggle(chip);
    _tell();
  }

  /// Takes every chip off and empties the search.
  void clearFilters() {
    _filters = _filters.cleared;
    _tell();
  }

  /// Leaves the links that have [text] in them; an empty one leaves them all,
  /// and null closes the search.
  void search(String? text) {
    _filters = _filters.searching(text);
    _tell();
  }

  /// Opens or closes the section of those that are unavailable.
  void openUnavailable(bool isOpen) {
    _isUnavailableOpen = isOpen;
    _tell();
  }

  /// Refresh: a new list, with everyone asked anew. The filters stay.
  void refresh() {
    _isUnavailableOpen = null;
    final askedAt = clock.now();
    _gatherer.refresh();
    _checks?.restart(askedAt);
  }

  /// Asks Nuvio's scrapers for [aim] from now on, in place of the request's own
  /// title, or for that one again with null (plan 4D, 4D-R14). Their links go
  /// and come; those of Stremio's add-ons stay. It lasts as long as the panel,
  /// and what is played is still the request's own title.
  void searchByHand(NuvioAim? aim) {
    final own = _ownOfNuvio();
    final named = aim?.requestFor(
      scrapedEpisodeOf(request.title.item, request.episode),
    );
    final isOwn =
        named?.normalizedId == own?.normalizedId && named?.type == own?.type;
    _aim = isOwn ? null : aim;
    _gatherer.repoint(_aim == null ? own : named);
  }

  /// Retry: asks whom [line] is about again; without one, or for the line of a
  /// whole system, everyone that failed.
  void retry([SourcesFinder? line]) {
    final finder = line == null ? null : _maker.finderOf(line);
    _gatherer.retry(finder == null ? null : {finder});
  }

  /// Opens or closes the rows of the site checks.
  void openChecks(bool isOpen) => _checks?.isOpen = isOpen;

  /// Shows [host]'s check to the person.
  void verify(String host) => unawaited(_checks?.verify(host));

  /// Shows each check that needs the person, one after the other, for as long
  /// as the panel still [stands] there.
  void verifyAll({required Future<bool> Function() stands}) =>
      unawaited(_checks?.verifyAll(stands: stands));

  /// The person wants [host]'s check to open by itself again.
  void unsilence(String host) => _checks?.unsilence(host);

  /// [link] won't do for saving, because of [problem]: its row says so.
  void refuse(SourceLink link, DownloadProblem problem) {
    _maker.refuse(link, problem);
    _tell();
  }

  /// Whether a link other than [link] is worth a try for saving.
  bool hasAnotherToSave(SourceLink link) => _maker.hasAnotherToSave(link);

  /// A press of [row]: the link and what the player gets with it, by the view
  /// the person sees; null when that doesn't show it.
  SourcesPick? pick(int row) => _maker.pick(row);
}

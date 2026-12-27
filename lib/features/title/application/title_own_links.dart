import 'dart:async' show Timer, scheduleMicrotask, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, ExtensionSystem, StremioTitle, TitleTarget;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, StremioAddon, StremioStream;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/debrid_service.dart'
    show debridSettingsProvider;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show stremioRequestOf;
import 'package:skystream/common/extensions/own_links.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, StremioOrigin;
import 'package:skystream/common/sources/source_debrid.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_download.dart'
    show titleSavesProvider;
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_own_links.g.dart';

/// Whether a Stremio title has a Play of its own; whether it had one, which went
/// while the page was looked at; and the episode that was pressed and whose links
/// are looked for, if there is one.
typedef OwnPlay = ({bool isThere, bool isGone, Episode? opening});

/// The links that a Stremio title's own add-on has for it (plan 4D, 4D-R9; Task
/// 4D-7): the one that described the title, when it serves its streams too.
///
/// **Whether there is a Play** is known without asking anyone: from the first
/// frame when the title says which add-on listed it, and it stands while that one
/// is still starting. It doesn't come later, but on a page that is come back to.
/// It goes when the add-on turns out to have nothing for what Play plays, until
/// Play moves on to another episode, and when it is switched off. An add-on that
/// fails has not said that it has nothing.
///
/// **In the background** the add-on is asked for that one thing, once the title
/// has loaded and it is known what Play plays; and for the next, as Play moves
/// on; not for what is saved. Nothing comes up over the page for it. While the page is covered nobody
/// is asked, and what was under way is asked again on return.
///
/// **A press** ([press]) asks for itself, so that a site's check may open, and
/// takes what came in the background within [keptFor]. One walk at a time goes to
/// the add-on: whatever runs ends first. A press that waits has [longestPress],
/// a torrent's way through debrid with it, and that anew once a site's check has
/// gone.
@riverpod
class TitleOwnLinks extends _$TitleOwnLinks {
  /// How long the links from the background are good for a press.
  static const Duration keptFor = Duration(minutes: 5);

  /// How long a press waits at most.
  static const Duration longestPress = Duration(seconds: 10);

  /// Whether an add-on of its own stands behind the title, and whether one that
  /// doesn't may still come.
  bool _stands = false;
  bool _mayCome = true;

  /// What the add-on has nothing for, and whether what Play plays is among it.
  /// That stays while it isn't known what Play plays.
  final _none = <Episode?>{};
  bool _playHasNone = false;

  /// Whether nobody is to be asked: the page is covered, or [hold]s.
  bool _isResting = false;
  bool _isHeld = false;

  /// What isn't asked for again in the background: it took longer than a press
  /// waits, or the add-on failed.
  final _notAgain = <Episode?>{};

  /// What the page itself asks for, and what it got.
  _Ask? _ahead;
  ({Episode? episode, List<StremioStream> links, DateTime at})? _kept;

  _Press? _press;

  @override
  OwnPlay build(TitleTarget target, Object routeKey) {
    ref.onDispose(_end);
    if (target is! StremioTitle ||
        ref.read(safeStartDecisionProvider).skipExtensions) {
      return (isThere: false, isGone: false, opening: null);
    }
    final changes = ref
        .read(sourcesCallsProvider)
        .registriesChanged
        .listen((_) => _look());
    ref
      ..onDispose(() => unawaited(changes.cancel()))
      ..listen(titleLoadProvider(target, routeKey), (_, _) => _look())
      ..listen(titlePlanProvider(target, routeKey), (_, _) => _look())
      ..listen(titleSavesProvider(target, routeKey), (_, _) => _look())
      // The state may not change in either of these.
      ..onCancel(() {
        _isResting = true;
        _end();
      })
      ..onResume(() {
        _isResting = false;
        _mayCome = true;
        scheduleMicrotask(_look);
      });
    scheduleMicrotask(_look);
    return (isThere: _isThere(target), isGone: false, opening: null);
  }

  /// Ends whatever is asked.
  void _end() {
    _ahead?.scope.cancel();
    _ahead = null;
    _press?.end();
    _press = null;
  }

  /// The add-on that has this title's links itself, once the title has loaded.
  StremioAddon? _addonOf(StremioTitle title, LoadedTitle loaded) =>
      switch (loaded.origin) {
        StremioOrigin(:final addon) =>
          ref
              .read(ownLinksProvider)
              .addonOf(title, describedBy: addon, type: loaded.item.addonType),
        _ => null,
      };

  bool _isThere(StremioTitle title) {
    _stands = (_stands || _mayCome) && _isKnownOf(title);
    _mayCome = false;
    if (_plan case final plan?) _playHasNone = _none.contains(plan.episode);
    return _stands && !_playHasNone;
  }

  /// Whether a press on [episode], or on the film for null, may find links of the
  /// title's own add-on.
  bool mayHave(Episode? episode) =>
      _stands && !_isSavedPage && !_none.contains(episode);

  /// Whether the page shows the title as it was saved: nobody is asked for it then,
  /// and which add-on it has is known as little as while it loads.
  bool get _isSavedPage =>
      switch (ref.read(titleLoadProvider(target, routeKey))) {
        TitleLoaded(instead: _?) => true,
        _ => false,
      };

  bool _isKnownOf(StremioTitle title) {
    if (ref.read(titleLoadProvider(target, routeKey)) case TitleLoaded(
      title: final loaded,
      instead: null,
    )) {
      return _addonOf(title, loaded) != null;
    }
    if (title.addonRef == null) return false;
    return ref.read(sourcesCallsProvider).untilReady(ExtensionSystem.stremio) !=
            null ||
        ref.read(ownLinksProvider).addonOf(title) != null;
  }

  void _look() {
    final title = target;
    if (!ref.mounted || _isResting || title is! StremioTitle) return;
    final isThere = _isThere(title);
    final now = (
      isThere: isThere,
      isGone: !isThere && (state.isThere || state.isGone),
      opening: _press == null ? null : state.opening,
    );
    if (state != now) state = now;
    if (_stands && !_isHeld) return _askAhead(title);
    _ahead?.scope.cancel();
    _ahead = null;
  }

  /// What Play plays, once that is known.
  PlayThis? get _plan =>
      switch (ref.read(titlePlanProvider(target, routeKey))) {
        final PlayThis plan => plan,
        _ => null,
      };

  /// The links kept for [episode], as long as they are good.
  List<StremioStream>? _keptOf(Episode? episode) {
    final kept = _kept;
    return kept != null &&
            kept.episode == episode &&
            clock.now().difference(kept.at) < keptFor
        ? kept.links
        : null;
  }

  void _askAhead(StremioTitle title) {
    final load = ref.read(titleLoadProvider(target, routeKey));
    final plan = _plan;
    if (load is! TitleLoaded || plan == null || _press != null) return;
    if (_isSavedPage) return;
    final episode = plan.episode;
    final runs = _ahead;
    // What is saved plays without a link (4E-R11).
    if (ref.read(titleSavesProvider(target, routeKey))?.savedOf(episode) !=
        null) {
      runs?.scope.cancel();
      _ahead = null;
      return;
    }
    if (_kept != null && _kept!.episode == episode ||
        runs != null && runs.episode == episode ||
        _none.contains(episode) ||
        _notAgain.contains(episode)) {
      return;
    }
    runs?.scope.cancel();
    final ask = _ahead = _Ask(episode);
    unawaited(() async {
      final links = await _find(
        title,
        SourcesRequest(title: load.title, episode: episode),
        scope: ask.scope,
        priority: CallPriority.background,
      );
      if (ask.scope.isCancelled || !ref.mounted) return;
      _ahead = null;
      _keep(episode, links);
    }());
  }

  /// Keeps what the add-on has for [episode]: its links when Play plays that, and
  /// that it has none. With nothing for it Play goes. Null: it has failed.
  void _keep(Episode? episode, List<StremioStream>? links) {
    if (links == null) {
      _notAgain.add(episode);
    } else if (links.isEmpty) {
      _none.add(episode);
      _look();
    } else if (_plan?.episode == episode) {
      _kept = (episode: episode, links: links, at: clock.now());
    }
  }

  Future<List<StremioStream>?> _find(
    StremioTitle title,
    SourcesRequest request, {
    required CallScope scope,
    required CallPriority priority,
  }) async {
    final addon = _addonOf(title, request.title);
    final asks = stremioRequestOf(request.title, request.episode);
    if (addon == null || asks == null) return const [];
    return await ref
        .read(ownLinksProvider)
        .find(addon, asks, scope: scope, priority: priority);
  }

  /// Finds what plays [request], pressed as an episode when [isOnCard], and gives
  /// it to [then]: at once when it is here, null when the add-on has nothing or
  /// fails, and when [longestPress] is over. That begins anew once something the
  /// press has brought up, a site's check, lies over the page no more
  /// ([isOnTop]).
  ///
  /// It takes the place of the press before it. The same one again goes on.
  /// [then] is never called after [drop], nor once the page is covered or gone.
  void press(
    SourcesRequest request, {
    bool isOnCard = false,
    required bool Function() isOnTop,
    required void Function(SourcesPick? pick) then,
  }) {
    final title = target;
    if (title is! StremioTitle) return then(null);
    if (_press case final waits? when waits.episode == request.episode) {
      waits.then = then;
      return;
    }
    _press?.end();
    _ahead?.scope.cancel();
    _ahead = null;
    final press = _press = _Press(request.episode, then);
    if (_keptOf(request.episode) case final links?
        when !links.first.isTorrent) {
      return _finish(press, _pickOf(links));
    }
    state = (
      isThere: state.isThere,
      isGone: state.isGone,
      opening: isOnCard ? request.episode : null,
    );
    _limit(press, isOnTop, longestPress);
    unawaited(_seek(title, request, press));
  }

  /// Ends [press] once [left] of its time is over.
  void _limit(_Press press, bool Function() isOnTop, Duration left) {
    if (left <= Duration.zero) {
      _notAgain.add(press.episode);
      return _finish(press, null);
    }
    const step = Duration(seconds: 1);
    press.limit = Timer(
      step,
      () => _limit(press, isOnTop, isOnTop() ? left - step : longestPress),
    );
  }

  Future<void> _seek(
    StremioTitle title,
    SourcesRequest request,
    _Press press,
  ) async {
    var links = _keptOf(request.episode);
    if (links == null) {
      links = await _find(
        title,
        request,
        scope: press.scope,
        priority: CallPriority.sources,
      );
      if (press.scope.isCancelled || !ref.mounted) return;
      _keep(request.episode, links);
    }
    if (links == null || links.isEmpty) return _finish(press, null);
    final pick = await _throughDebrid(_pickOf(links), request, press.scope);
    if (press.scope.isCancelled || !ref.mounted) return;
    _finish(press, pick);
  }

  static SourcesPick _pickOf(List<StremioStream> streams) {
    final links = [
      for (final (index, stream) in streams.indexed)
        SourceLink.stremio(index + 1, stream),
    ];
    return SourcesPick(links.first, links, isPressed: false);
  }

  /// [pick] with debrid's link for its torrent, when that is set up and has one.
  Future<SourcesPick> _throughDebrid(
    SourcesPick pick,
    SourcesRequest request,
    CallScope scope,
  ) async {
    if (!pick.picked.isTorrent) return pick;
    final settings = await ref.read(debridSettingsProvider.future);
    if (!settings.isConfigured || scope.isCancelled || !ref.mounted) {
      return pick;
    }
    return pick.through(
      await debridLinkOf(
        ref.read,
        pick.picked,
        isEpisode: request.playedEpisode != null,
        scope: scope,
        languageName: ref.read(subtitleLanguageNameProvider),
      ),
    );
  }

  void _finish(_Press press, SourcesPick? pick) {
    if (!identical(press, _press)) return;
    press.end();
    _press = null;
    press.then(pick);
    _look();
  }

  /// Forgets a press that waits.
  void drop() {
    if (_press == null) return;
    _press!.end();
    _press = null;
    _look();
  }

  /// Asks nobody in the background while it [isHeld]: the links panel is open, or
  /// the player opens, and they ask for themselves.
  void hold({required bool isHeld}) {
    _isHeld = isHeld;
    _look();
  }
}

/// What the page asks for by itself, for [episode] or the film.
final class _Ask {
  _Ask(this.episode);

  final Episode? episode;
  final scope = CallScope();
}

/// A press that waits for its links.
final class _Press extends _Ask {
  _Press(super.episode, this.then);

  void Function(SourcesPick? pick) then;
  Timer? limit;

  void end() {
    limit?.cancel();
    scope.cancel();
  }
}

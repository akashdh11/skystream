import 'dart:async' show Future, scheduleMicrotask;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, StremioTitle, TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show SavedOrigin;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_own_links.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/application/title_watch.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_press.g.dart';

/// How a press plays the links of the title's own add-on: with what it has, or
/// null when it has nothing in time. [isOnTop]: `TitleOwnLinks.press`. What
/// [isSaved] needs no link.
typedef OwnPress = ({
  bool Function() isOnTop,
  bool Function(PlayThis plan) isSaved,
  void Function(PlayThis plan, SourcesPick? pick) play,
});

/// What a press waits for, which says so meanwhile: Play, or [onCard], the
/// episode that was pressed.
typedef TitleOpening = ({Episode? onCard});

/// A press on one page's Play, which means "as soon as you can" (plan 4B,
/// 4B-R7): not null while it waits for what Play plays.
///
/// It waits while the title loads, and while what it plays is in a season that
/// isn't here ([PlayNeedsSeason]), which it asks for, again when it has failed
/// before. It plays once, however often it was pressed. It is dropped when the
/// load ends without the title; when the season can't be had, and the page then
/// opens that season, which says why; when there is nothing to play;
/// by [drop], as anything else is played; and when the page is covered or goes:
/// nothing starts by itself on a page the person comes back to.
///
/// **Pressed before anybody saw what it plays,** it plays no other episode than the
/// one that the title goes on with. A title that stands in as it was saved has only
/// some of its episodes, and its Play then goes on elsewhere: that is for the person
/// to see first ([_isMeant]).
///
/// Where a Stremio title has a Play of its own, it waits for its links too
/// (`TitleOwnLinks`). And whatever is pressed, it waits for the look at a saved
/// file ([waitFor]).
@riverpod
class TitlePress extends _$TitlePress {
  void Function(PlayThis plan)? _play;
  OwnPress? _own;
  void Function()? _orNothing;

  /// Whether nobody had seen what Play plays when it was pressed.
  bool _isBlind = false;

  /// What runs under it ends when the press does, that waits for it.
  CallScope? _waited;

  @override
  TitleOpening? build(TitleTarget target, Object routeKey) {
    ref
      ..listen(titlePlanProvider(target, routeKey), (_, _) => _goOn())
      ..listen(titleSeasonsProvider(target, routeKey), (_, _) => _goOn())
      ..listen(titleLoadProvider(target, routeKey), (_, load) {
        if (load is! TitleLoading &&
            load is! TitleWaiting &&
            load is! TitleLoaded) {
          drop();
        }
      })
      // Its last listener rests or has gone. The state may not change in here.
      ..onCancel(_forget)
      ..onResume(
        () => scheduleMicrotask(() {
          if (ref.mounted && _play == null && _waited == null) state = null;
        }),
      );
    return null;
  }

  void _forget() {
    _play = null;
    _own = null;
    _orNothing = null;
    _waited?.cancel();
    _waited = null;
  }

  /// Waits for [what], which can take a while, on behalf of what was pressed:
  /// Play, or the episode [onCard]. That says meanwhile that it opens, and
  /// whatever drops a press ends the wait, another one too. It completes with
  /// null then, whatever comes of [what].
  Future<T?> waitFor<T extends Object>(
    Future<T> what, {
    Episode? onCard,
  }) async {
    drop();
    final scope = _waited = CallScope();
    state = (onCard: onCard);
    final came = await Future.any<T?>([
      what,
      scope.whenCancelled.then((_) => null),
    ]);
    if (scope.isCancelled || !ref.mounted) return null;
    drop();
    return came;
  }

  /// Play was pressed: [play] is called with what it plays, at once when that is
  /// known. With [own] the links of the title's own add-on are found first, where
  /// it has some and nothing is saved, and that is called in place of it.
  /// [orNothing] is called when
  /// there turns out to be nothing to play, which else only ends the press. The page
  /// may have pressed it [byItself].
  void press(
    void Function(PlayThis plan) play, {
    OwnPress? own,
    void Function()? orNothing,
    bool byItself = false,
  }) {
    if (own == null) _links?.drop();
    _forget();
    _play = play;
    _own = own;
    _orNothing = orNothing;
    final plan = ref.read(titlePlanProvider(target, routeKey));
    _isBlind = byItself || plan == null;
    if (plan case PlayNeedsSeason(:final number)) {
      ref.read(titleSeasonsProvider(target, routeKey).notifier).bring(number);
    }
    _goOn();
  }

  /// Forgets a press that waits.
  void drop() {
    _forget();
    _links?.drop();
    state = null;
  }

  TitleOwnLinks? get _links => target is StremioTitle
      ? ref.read(titleOwnLinksProvider(target, routeKey).notifier)
      : null;

  /// Whether [plan] is what a press meant that saw no Play. Of a series that stands in
  /// as it was saved, that is the episode the history names, and no other: the list
  /// that was saved with it says which one that is, whether it is saved or not.
  bool _isMeant(PlayThis plan) {
    final title = ref.read(titleSeasonsProvider(target, routeKey))?.title;
    if (!_isBlind || title == null || title.origin is! SavedOrigin) return true;
    if (titleKindOf(title) != TitleKind.series) return true;
    // Whoever asked for one episode gets that one or none (`isWhatWasAsked`).
    if (ref.read(titleAskedProvider(target, routeKey)) != null) return true;
    final last = ref.read(titleWatchProvider(target, routeKey))?.last;
    final episode = plan.episode;
    if (last == null || episode == null) return false;
    // A Sub and a Dub of one address are the same here: the history can't tell.
    return episodeNamedBy(last, savedListOf(title)) == episode;
  }

  void _goOn() {
    final play = _play;
    if (play == null) return;
    switch (ref.read(titlePlanProvider(target, routeKey))) {
      case final PlayThis plan:
        if (!_isMeant(plan)) return drop();
        final own = _own;
        final links = _links;
        final load = ref.read(titleLoadProvider(target, routeKey));
        if (own == null ||
            links == null ||
            load is! TitleLoaded ||
            own.isSaved(plan) ||
            !links.mayHave(plan.episode)) {
          drop();
          return play(plan);
        }
        state = (onCard: null);
        links.press(
          SourcesRequest(title: load.title, episode: plan.episode),
          isOnTop: own.isOnTop,
          then: (pick) {
            drop();
            own.play(plan, pick);
          },
        );
      case PlayNothing():
        final orNothing = _orNothing;
        drop();
        orNothing?.call();
      case PlayNeedsSeason(:final number)
          when ref
                  .read(titleSeasonsProvider(target, routeKey))
                  ?.failed
                  .containsKey(number) ??
              false:
        drop();
        ref.read(titleShelfProvider(target, routeKey).notifier).show(number);
      case PlayNeedsSeason() || null:
        state = (onCard: null);
    }
  }
}

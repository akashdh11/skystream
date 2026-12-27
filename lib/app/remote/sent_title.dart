import 'dart:async' show Completer, unawaited;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/browse/title_seeds.dart'
    show titleSeedsProvider;
import 'package:skystream/common/extensions/shared_title_finder.dart'
    show sharedTitleFinderProvider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/playback/running_film.dart'
    show RunningFilms, runningFilmProvider;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// Opens what a phone sent with "Play on …", from this device's own extensions.
///
/// The search can take half a minute, so a toast says what is looked for, and one
/// more where nobody has it. What a phone sends next takes the place of it, and
/// nothing opens once the app has left the screen.
final class SentTitle {
  SentTitle(this._ref);

  final Ref _ref;

  CallScope? _search;

  /// How long the player has to close before the title's page opens.
  static const _leaving = Duration(seconds: 3);

  /// It begins where the phone [left] it, unless it was watched here since.
  Future<void> open(SharedTitle title, {LeftPlace? left}) async {
    _search?.cancel();
    final search = _search = CallScope();
    final films = _ref.read(runningFilmProvider);
    final before = films.value;
    final looking = _toast(title, (l10n) => l10n.remoteTitleLooking);
    // Over a film no toast shows: it would come up afterwards, and say what is
    // over by then.
    if (before == null) _show(looking);

    final found = await _ref
        .read(sharedTitleFinderProvider)
        .find(title, under: search);
    bool isWanted() =>
        !search.isCancelled &&
        _ref.read(appLifecycleControllerProvider).foreground.value;
    if (!isWanted()) return;
    // Somebody has started another film here meanwhile.
    if (films.value != null && films.value != before) return;

    // Its page on TMDB says itself where nobody has a source.
    final page = found?.target ?? title.onTmdb;
    if (page == null) {
      return _show(
        _toast(
          title,
          (l10n) => l10n.remoteTitleMissing,
          kind: NfToastKind.error,
        ),
        instead: looking,
      );
    }
    await _leavePlayer(films);
    if (!isWanted()) return;
    if (found != null) {
      _ref.read(titleSeedsProvider).put(found.seed.leftAt(left));
    }
    unawaited(
      _ref
          .read(appNavigatorProvider)
          .openTitle(page, autoPlay: found?.opensByItself ?? false),
    );
  }

  /// Closes the film that plays, and waits for its page to go: it would close
  /// what opens over it.
  Future<void> _leavePlayer(RunningFilms films) async {
    if (films.value == null) return;
    final gone = Completer<void>();
    void look() {
      if (films.value == null && !gone.isCompleted) gone.complete();
    }

    films.addListener(look);
    films.value?.leave();
    await gone.future.timeout(_leaving, onTimeout: () {});
    films.removeListener(look);
  }

  BuildContext? get _context =>
      _ref.read(appRouterProvider).routerDelegate.navigatorKey.currentContext;

  NfToast? _toast(
    SharedTitle title,
    String Function(String name) Function(AppLocalizations l10n) words, {
    NfToastKind kind = NfToastKind.info,
  }) => switch (_context) {
    final context? => NfToast(
      words(AppLocalizations.of(context)!)(inOwnDirection(context, title.name)),
      kind: kind,
      duration: const Duration(seconds: 6),
    ),
    _ => null,
  };

  void _show(NfToast? toast, {NfToast? instead}) {
    if ((toast, _context) case (final toast?, final context?)) {
      NfToasts.of(context).show(toast, instead: instead);
    }
  }
}

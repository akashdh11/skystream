import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:nightfall/nightfall.dart'
    show
        NfButtonSize,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfMenuAction,
        NfToast,
        NfToastAction,
        NfToastKind,
        NfToasts,
        showNfMenu;
import 'package:sky_data/sky_data.dart' show TmdbRef, TmdbTitleState;
import 'package:skystream/common/browse/collection_sheet.dart'
    show showAddToCollection;
import 'package:skystream/common/extensions/title_kind.dart' show TitleKind;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/playback/title_party.dart'
    show titlePartyProvider;
import 'package:skystream/common/remote/play_on.dart';
import 'package:skystream/common/remote/remote_icons.dart';
import 'package:skystream/common/tmdb_account/tmdb_account.dart';
import 'package:skystream/common/tmdb_account/tmdb_words.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shared.dart';
import 'package:skystream/features/title/application/title_tmdb.dart';
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/tmdb_rating_sheet.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop of the button for the rest.
const String titleMenuStop = 'title-menu';

ProviderListenable<bool> _isLive(TitlePageKey page) =>
    page.shelf.select((shelf) => shelf?.kind == TitleKind.live);

/// How much of a line it takes.
double titleMenuWidthOf(BuildContext context) =>
    math.max(context.nf.sizes.buttonL, context.nf.sizes.touchTarget);

/// "…" beside Bookmark: what is done with a title now and then. It plays on a TV that
/// this device steers, whose remote is opened here too, is watched together, or goes
/// into a collection. A channel does only the last. For somebody who is signed in at
/// TMDB, a title of TMDB's also goes on their watchlist there, and gets their rating.
///
/// It stands beside Bookmark, and not at the end: Download and Trailer come later than
/// it, and it would move from under a finger. Its room is there from the first frame.
class TitleMenuButton extends ConsumerWidget {
  const TitleMenuButton({super.key, required this.page});

  final TitlePageKey page;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final toasts = NfToasts.of(context);
    final party = ref.read(titlePartyProvider);
    final playOn = ref.read(playOnProvider);
    final isLive = ref.read(_isLive(page));
    final isKnown = titleToShare(ref, page) != null;
    final canKeep = ref.read(page.bookmark.notifier).toKeep() != null;
    final its = titleTmdbProvider(page.target, page.routeKey);
    final tmdb = ref.read(its).value;
    final said = tmdb == null ? null : tmdbStateOfTitleProvider(tmdb);
    final atTmdb = said == null ? null : ref.read(said).value;
    // It couldn't be asked: the next menu may know.
    if (ref.read(its).hasError) ref.invalidate(its);
    if (said != null && ref.read(said).hasError) ref.invalidate(said);
    final picked = await showNfMenu<_Rest>(
      context,
      title: l10n.moreOptions,
      actions: [
        if (playOn != null && !isLive) ...[
          NfMenuAction(
            label: l10n.playOnDevice(
              inOwnDirection(context, playOn.deviceName),
            ),
            icon: NfIcons.monitor,
            value: _Rest.playOn,
            enabled: isKnown,
          ),
          NfMenuAction(
            label: l10n.phoneRemote,
            icon: RemoteIcons.phone,
            value: _Rest.remote,
          ),
        ],
        if (party != null && (party.isOn || !isLive))
          NfMenuAction(
            label: party.isOn ? l10n.watchParty : l10n.partyStart,
            icon: NfIcons.chat,
            value: _Rest.party,
            enabled: party.isOn || isKnown,
          ),
        NfMenuAction(
          label: l10n.collectionAdd,
          icon: NfIcons.library,
          value: _Rest.collection,
          enabled: canKeep,
        ),
        if (atTmdb != null) ...[
          NfMenuAction(
            label: atTmdb.isListed
                ? l10n.tmdbWatchlistRemove
                : l10n.tmdbWatchlistAdd,
            icon: atTmdb.isListed ? NfIcons.bookmarked : NfIcons.bookmark,
            value: _Rest.tmdbWatchlist,
          ),
          NfMenuAction(
            label: l10n.tmdbRate,
            icon: NfIcons.star,
            value: _Rest.tmdbRating,
          ),
        ],
      ],
    );
    if (picked == null || !context.mounted) return;
    final it = titleToShare(ref, page);
    switch (picked) {
      case _Rest.playOn:
        if (it == null) return;
        final name = inOwnDirection(context, playOn!.deviceName);
        final answer = playOn.play(it.title, left: it.left);
        // A TV that is on answers at once. One that is off takes ten seconds, and the
        // press looks lost unless something says that it wasn't. The answer comes in
        // its place, wherever the viewer is by then.
        NfToast? asking;
        final result = await answer.timeout(
          _atOnce,
          onTimeout: () {
            asking = NfToast(l10n.remoteConnecting(name), duration: _longest);
            toasts.show(asking!);
            return answer;
          },
        );
        toasts.show(
          _answerOf(result, l10n, name, playOn.openRemote),
          instead: asking,
        );
      case _Rest.remote:
        playOn!.openRemote();
      case _Rest.party:
        unawaited(party!.open(context, title: it?.title, launch: it?.launch));
      case _Rest.collection:
        // As it is now: the title may have loaded behind the menu.
        final kept = ref.read(page.bookmark.notifier).toKeep();
        if (kept != null) unawaited(showAddToCollection(context, kept));
      case _Rest.tmdbWatchlist:
        await _setListed(ref, toasts, l10n, tmdb!, isListed: !atTmdb!.isListed);
      case _Rest.tmdbRating:
        await _rate(context, ref, toasts, l10n, tmdb!, atTmdb!);
    }
  }

  static Future<void> _setListed(
    WidgetRef ref,
    NfToasts toasts,
    AppLocalizations l10n,
    TmdbRef title, {
    required bool isListed,
  }) async {
    final account = ref.read(signedInTmdbAccountProvider);
    if (account == null) return;
    final isDone = await tryTmdbChange(
      toasts,
      l10n,
      () => account.setListed(title, isListed: isListed),
    );
    if (!isDone) return;
    toasts.show(
      NfToast(
        isListed
            ? l10n.collectionAdded(l10n.tmdbWatchlist)
            : l10n.collectionTakenOut(l10n.tmdbWatchlist),
        kind: NfToastKind.success,
      ),
    );
  }

  Future<void> _rate(
    BuildContext context,
    WidgetRef ref,
    NfToasts toasts,
    AppLocalizations l10n,
    TmdbRef title,
    TmdbTitleState now,
  ) async {
    final account = ref.read(signedInTmdbAccountProvider);
    final load = ref.read(page.load);
    if (account == null || load is! TitleLoaded) return;
    final picked = await showTmdbRating(
      context,
      name: load.title.item.title,
      rating: now.rating,
    );
    if (picked == null) return;
    final isDone = await tryTmdbChange(
      toasts,
      l10n,
      () => switch (picked) {
        TmdbStarsPicked(:final stars) => account.rate(title, stars),
        TmdbRatingTakenBack() => account.removeRating(title),
      },
    );
    if (!isDone) return;
    toasts.show(
      NfToast(switch (picked) {
        TmdbStarsPicked(:final stars) => l10n.titleSpokenRating('$stars'),
        TmdbRatingTakenBack() => l10n.tmdbRatingRemoved,
      }, kind: NfToastKind.success),
    );
  }

  /// An answer within this needs no word before it.
  static const _atOnce = Duration(milliseconds: 400);

  /// Longer than any answer takes, so that the message stands until it comes.
  static const _longest = Duration(seconds: 30);

  static NfToast _answerOf(
    PlayOnResult result,
    AppLocalizations l10n,
    String name,
    VoidCallback openRemote,
  ) => switch (result) {
    PlayOnResult.sent => NfToast(
      l10n.playOnSent(name),
      kind: NfToastKind.success,
      action: NfToastAction(label: l10n.phoneRemote, onPressed: openRemote),
    ),
    PlayOnResult.notReached => NfToast(
      l10n.playOnNotReached(name),
      kind: NfToastKind.error,
    ),
    PlayOnResult.refused => NfToast(
      l10n.playOnRefused(name),
      kind: NfToastKind.error,
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isThere = ref.watch(page.bookmark.select((mark) => mark != null));
    // Asked while the page is there, so that the menu knows.
    final tmdb = ref.watch(titleTmdbProvider(page.target, page.routeKey)).value;
    if (tmdb != null) {
      ref.watch(tmdbStateOfTitleProvider(tmdb).select((_) => null));
    }
    if (!isThere) return SizedBox(width: titleMenuWidthOf(context));
    return NfIconButton(
      icon: NfIcons.more,
      tooltip: AppLocalizations.of(context)!.moreOptions,
      style: NfIconButtonStyle.tonal,
      size: NfButtonSize.l,
      onPressed: ref
          .watch(titleSecondPressProvider(page))
          .guard(() => unawaited(_open(context, ref))),
      stopId: titleMenuStop,
      order: 3,
    );
  }
}

/// What the menu holds.
enum _Rest { playOn, remote, party, collection, tmdbWatchlist, tmdbRating }

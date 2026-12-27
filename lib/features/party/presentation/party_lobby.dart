import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfForm,
        NfIcons,
        NfOwnWay,
        NfRow,
        NfRowPlace;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/party/application/party_course.dart';
import 'package:skystream/features/party/application/party_session.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/presentation/party_people.dart';
import 'package:skystream/features/party/presentation/party_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The party before its film, and whenever that is closed: its code, who is there
/// and how far they are, and what this device can do next.
///
/// On a TV the main button stands above the people, so that a remote sees all of
/// them on its way down.
class PartyLobby extends ConsumerWidget {
  const PartyLobby({super.key, required this.going, this.other});

  final PartyGoing going;

  /// What the page shows that this was opened on. Whoever may choose can have the
  /// party watch that instead.
  final OwnFilm? other;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    if (going.state.isOver) return _Over(going: going);
    final isTv = tokens.device == DeviceClass.tv;
    final title = switch (going.state.title ?? other?.title) {
      null => null,
      final it => inOwnDirection(context, partyTitleOf(l10n, it)),
    };
    final way = NfOwnWay.of(context, title ?? '');
    final foot = _Next(going: going);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: spacing.s16,
      children: [
        if (title != null)
          Text(
            title,
            textDirection: way.textDirection,
            textAlign: way.textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(color: tokens.colors.text2),
          ),
        PartyInvite(going: going),
        if (isTv) foot,
        if (going.room != null) PartyPeople(now: going.now),
        if (!isTv) foot,
        PartyRights(
          going: going,
          other: other,
          onLeave: () => NfForm.close(context, true),
        ),
      ],
    );
  }
}

/// It has ended by itself.
class _Over extends StatelessWidget {
  const _Over({required this.going});

  final PartyGoing going;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.spacing.s24,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            partyEndOf(l10n, going.now.end!, wasIn: going.room != null),
            style: tokens.typography.body,
          ),
        ),
        NfButton(
          label: l10n.close,
          size: NfButtonSize.l,
          autofocus: tokens.device == DeviceClass.tv,
          stopId: 'party-close',
          onPressed: () => NfForm.close(context),
        ),
      ],
    );
  }
}

/// What this device can do next, with what it waits for.
class _Next extends ConsumerWidget {
  const _Next({required this.going});

  final PartyGoing going;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isTv = tokens.device == DeviceClass.tv;
    final state = going.state;
    final room = going.room;
    final session = ref.read(partySessionProvider.notifier);
    final isLost = state.now.link != PartyLink.there;
    final mayStart = room == null
        ? going.isMine
        : room.mayLead && !room.plays && room.media > 0;
    final byHand = switch ((state.own, state.film)) {
      (PartyOwn.byHand, FoundFilm(:final found)) => (
        label: l10n.playerStartupHeld,
        seed: found.seed,
      ),
      (PartyOwn.missing, final film?) when film.title.onTmdb != null => (
        label: l10n.titleFindStreams,
        seed: TitleSeed(
          BrowseItem(title: film.title.name, target: film.title.onTmdb!),
          episode: switch (film.title) {
            SharedTitle(:final season?, :final episode?) => (
              season: season,
              episode: episode,
            ),
            _ => null,
          },
          isAsked: true,
        ),
      ),
      _ => null,
    };
    final comesBack =
        room != null &&
        !state.isUp &&
        room.plays &&
        (state.own == PartyOwn.found ||
            state.own == PartyOwn.byHand && byHand == null);
    final word = isLost && room != null
        ? l10n.partyAgain
        : switch (state.own) {
            PartyOwn.missing => l10n.partyMissing,
            PartyOwn.byHand when byHand != null => l10n.partyByHand,
            _ when room != null && !room.mayLead && !room.plays =>
              l10n.partyHostStarts,
            _ => null,
          };
    Widget button(
      String label, {
      required String id,
      required bool isMain,
      required VoidCallback? onPressed,
      bool isBusy = false,
      IconData? icon,
    }) => NfButton(
      key: ValueKey(id),
      label: label,
      icon: icon,
      style: isMain && !isTv ? NfButtonStyle.filled : NfButtonStyle.tonal,
      size: NfButtonSize.l,
      busy: isBusy,
      autofocus: isTv && isMain,
      stopId: 'party-$id',
      onPressed: onPressed,
    );
    final buttons = [
      if (byHand case (:final label, :final seed)?)
        button(
          label,
          id: 'find',
          isMain: true,
          onPressed: () {
            final navigator = ref.read(appNavigatorProvider);
            ref.read(titleSeedsProvider).put(seed);
            NfForm.close(context, true);
            unawaited(navigator.openTitle(seed.item.target));
          },
        ),
      if (mayStart)
        button(
          room == null ? l10n.partyConnecting : l10n.partyTogether,
          id: 'start',
          isMain: byHand == null,
          icon: NfIcons.play,
          isBusy: room == null || isLost,
          onPressed: () => session.playTogether(),
        ),
      if (comesBack)
        button(
          l10n.partyComeBack,
          id: 'back',
          isMain: true,
          icon: NfIcons.play,
          onPressed: () => session.comeBack(),
        ),
    ];
    if (word == null && buttons.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.spacing.s12,
      children: [
        if (word != null)
          Semantics(
            liveRegion: true,
            child: Text(
              word,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
          ),
        ...buttons,
      ],
    );
  }
}

/// What the host lets the others do, and the way out.
class PartyRights extends ConsumerWidget {
  const PartyRights({
    super.key,
    required this.going,
    required this.onLeave,
    this.other,
  });

  final PartyGoing going;
  final OwnFilm? other;

  /// Closes what this stands in, before the party ends for this device.
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.read(partySessionProvider.notifier);
    final room = going.room;
    final other = this.other;
    final hasOther =
        other != null &&
        room != null &&
        room.mayLead &&
        going.state.title != null &&
        going.state.title != other.title;
    final rows = <Widget Function(NfRowPlace place)>[
      if (hasOther)
        (place) => NfRow(
          title: l10n.partySwitch(
            inOwnDirection(context, partyTitleOf(l10n, other.title)),
          ),
          icon: NfIcons.film,
          place: place,
          stopId: 'party-switch',
          onTap: () => session.pick(other),
        ),
      if (room != null && room.isHost)
        (place) => NfRow.toggle(
          title: l10n.partyEveryone,
          icon: NfIcons.pause,
          value: room.everyone,
          place: place,
          stopId: 'party-everyone',
          onChanged: (on) => session.letEveryone(pause: on),
        ),
      (place) => NfRow(
        title: l10n.partyLeave,
        icon: NfIcons.close,
        danger: true,
        place: place,
        stopId: 'party-leave',
        onTap: () {
          onLeave();
          session.leave();
        },
      ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed)
          row(switch ((i == 0, i == rows.length - 1)) {
            (true, true) => NfRowPlace.only,
            (true, false) => NfRowPlace.first,
            (false, true) => NfRowPlace.last,
            (false, false) => NfRowPlace.middle,
          }),
      ],
    );
  }
}

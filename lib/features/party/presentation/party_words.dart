import 'dart:ui' show TextDirection;

import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart' show NfFaceLook;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/features/party/application/party_driver.dart'
    show PartyRefusal;
import 'package:skystream/features/party/application/party_glance.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the one with [id] is called. Somebody can be there before their name is.
String partyNameOf(AppLocalizations l10n, PartyNow now, String id) =>
    switch (now.people[id]?.name) {
      final String name when name.isNotEmpty => name,
      _ => l10n.partyGuest,
    };

/// The drawn face of the one with [id]: their own, or else one by that, the same on
/// every device.
NfFaceLook partyFaceOf(PartyNow now, String id) {
  const all = NfFaceLook.values;
  return all.asNameMap()[now.people[id]?.face] ??
      all[id.codeUnits.fold(0, (sum, unit) => sum + unit) % all.length];
}

/// What stands under the name of [member]: what the others wait for comes before
/// who they are.
String partyStateOf(AppLocalizations l10n, PartyRoom room, PartyMember member) {
  final isHost = member.id == room.host;
  if (member.isAway) return l10n.partyAway;
  if (room.media == 0) return isHost ? l10n.partyHost : l10n.partyReady;
  if (member.hasNone) return l10n.partyNoSource;
  if (!member.isReady && !member.hasFound) return l10n.partyLooking;
  return isHost ? l10n.partyHost : l10n.partyReady;
}

String partyEndOf(AppLocalizations l10n, PartyEnd end, {required bool wasIn}) =>
    switch (end) {
      PartyEnd.left || PartyEnd.elsewhere => l10n.partyOver,
      PartyEnd.notThere => wasIn ? l10n.partyOver : l10n.partyNotThere,
      PartyEnd.full => l10n.partyFull,
      PartyEnd.tooMany => l10n.partyTooMany,
      PartyEnd.taken || PartyEnd.closed => l10n.partyClosed,
      PartyEnd.offline => l10n.partyOffline,
    };

String partyRefusalOf(AppLocalizations l10n, PartyRefusal why) => switch (why) {
  PartyRefusal.pause => l10n.partyOnlyHostPauses,
  PartyRefusal.jump => l10n.partyOnlyHostJumps,
  PartyRefusal.episode => l10n.partyOnlyHostPicks,
  PartyRefusal.film => l10n.partyNoSwitch,
};

/// What people know a [server] by, to stand in a sentence.
String partyServerName(AppLocalizations l10n, ServerAddress server) =>
    keptInOwnDirection(
      server.name,
      page: Bidi.isRtlLanguage(l10n.localeName)
          ? TextDirection.rtl
          : TextDirection.ltr,
    );

/// A film's name, or a show's with the episode.
String partyTitleOf(AppLocalizations l10n, SharedTitle title) =>
    switch (title) {
      SharedTitle(:final name, :final season?, :final episode?) =>
        '$name · ${l10n.playerSeasonEpisode(season, episode)}',
      SharedTitle(:final name, :final episodeName?) => '$name · $episodeName',
      SharedTitle(:final name) => name,
    };

/// Who paused, among the messages.
String partyPauseOf(
  AppLocalizations l10n,
  String name, {
  required bool isMine,
}) => isMine ? l10n.partyYouPaused : l10n.partyPaused(name);

/// What stands at the top of the film. [own] writes a name in its own direction.
String partySignOf(
  AppLocalizations l10n,
  PartyNow now,
  PartySign sign, {
  String Function(String name)? own,
}) => switch (sign) {
  SignEnd(:final why) => partyEndOf(l10n, why, wasIn: true),
  SignLost() => l10n.partyAgain,
  SignNo(:final why) => partyRefusalOf(l10n, why),
  SignWaits(:final first, count: 1) => l10n.partyWaitingFor(
    own?.call(partyNameOf(l10n, now, first)) ?? partyNameOf(l10n, now, first),
  ),
  SignWaits(:final count) => l10n.partyWaitingForMany(count),
};

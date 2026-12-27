import 'dart:ui' show TextDirection;

import 'package:intl/intl.dart' show Bidi;
import 'package:sky_data/sync.dart' show SyncDeviceKind, SyncTrouble;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:skystream/common/l10n/names_in_a_row.dart' show namesInARow;
import 'package:skystream/common/l10n/own_direction.dart'
    show keptInOwnDirection;
import 'package:skystream/common/sync/sync.dart' show SyncNotice;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why there is no code, or why one didn't let this device in, and what to do.
String syncTroubleText(AppLocalizations l10n, SyncTrouble trouble) =>
    switch (trouble) {
      SyncTrouble.wrongCode => l10n.syncCodeWrong,
      SyncTrouble.tooMany => l10n.syncTooMany,
      SyncTrouble.full => l10n.syncFull,
      SyncTrouble.gone => l10n.syncGone,
      SyncTrouble.tooManyToday => l10n.syncTooManyToday,
      SyncTrouble.unreachable => l10n.syncUnreachable,
      SyncTrouble.stuck => l10n.syncNotKept,
    };

/// How the sync stands, for the line under its switch.
String syncNoticeText(AppLocalizations l10n, SyncNotice notice) =>
    switch (notice) {
      SyncNotice.later => l10n.syncLater,
      SyncNotice.waiting => l10n.syncWaiting,
      SyncNotice.gone => l10n.syncGone,
      SyncNotice.tooOld => l10n.syncTooOld,
      SyncNotice.stuck => l10n.syncStuck,
    };

/// How long before [now] it was, "2 h ago". The two may be by two clocks: a time
/// to come is just now.
String syncAgo(AppLocalizations l10n, DateTime at, DateTime now) {
  final past = now.difference(at);
  if (past.inMinutes < 1) return l10n.extAgoNow;
  if (past.inHours < 1) return l10n.extAgoMinutes(past.inMinutes);
  if (past.inDays < 1) return l10n.extAgoHours(past.inHours);
  return l10n.extAgoDays(past.inDays);
}

/// What a device is called: its [name], or what it is where it has none.
String syncDeviceName(
  AppLocalizations l10n,
  String name,
  SyncDeviceKind kind,
) => name.isNotEmpty
    ? _own(l10n, name)
    : switch (kind) {
        SyncDeviceKind.phone => l10n.syncPhone,
        SyncDeviceKind.tablet => l10n.syncTablet,
        SyncDeviceKind.tv => l10n.syncTv,
        SyncDeviceKind.computer => l10n.syncComputer,
      };

/// What the sync and the watch parties go over: the [server] in use, null for none,
/// where SkyStream's is [ours].
String serverLine(
  AppLocalizations l10n,
  ServerAddress? server, {
  required ServerAddress? ours,
}) => switch (server) {
  null => l10n.serverLineNone,
  final it when it == ours => l10n.serverLineOurs,
  final it => l10n.serverLineOwn(serverName(l10n, it)),
};

/// What a person knows a [server] by, to stand in a sentence. It is what they can
/// type on another device, so `https` stands there where that has to be typed too.
String serverName(AppLocalizations l10n, ServerAddress server) => _own(
  l10n,
  ServerAddress.of(server.name) == server ? server.name : server.text,
);

/// The [names] of add-ons and repositories, one after the other.
String syncNames(AppLocalizations l10n, Iterable<String> names) =>
    namesInARow(l10n, names.map((name) => _own(l10n, name)));

/// A [name] that somebody gave, in its own direction: a row's title and a toast
/// take it from here, and have no page to ask.
String _own(AppLocalizations l10n, String name) => keptInOwnDirection(
  name,
  page: Bidi.isRtlLanguage(l10n.localeName)
      ? TextDirection.rtl
      : TextDirection.ltr,
);

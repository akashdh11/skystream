/// What the detail of an add-on on Stremio's page offers (plan 6G, §4), and so
/// does its menu. Values alone, which name the add-on by its token (R8).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfItem, StremioBuiltIns, StremioCommunityAddon;
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubWork, HubWorkFailed, HubWorkRuns;
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

/// One thing a person can do with an add-on.
enum StremioActKind {
  /// Adds one again that was removed in this visit.
  addAgain,

  /// Adds one of Discover's.
  install,

  /// Opens the website it has to be set up on (6G-R10).
  setUp,

  /// Its site's check, which a person passes.
  verify,

  /// Opens the store's page of the device's browser engine, which is too old for
  /// that check.
  browser,

  /// Opens the sign-in that the Wi-Fi wants.
  signIn,

  /// Asked one place earlier, or later (6G-R11).
  moveUp,
  moveDown,

  /// Asks it alone how it is (6G-R12).
  check,

  /// Opens the website it can be set up on in another way.
  configure,

  remove,
}

/// [kind], and how it stands with it.
@immutable
final class StremioAct {
  const StremioAct(
    this.kind, {
    this.isBusy = false,
    this.isOff = false,
    this.isRetry = false,
  });

  final StremioActKind kind;

  /// Whether it is being done.
  final bool isBusy;

  /// Whether it can't be done now: it is dimmed and keeps its place.
  final bool isOff;

  /// Whether a [StremioActKind.check] is what the state asks for: "Retry".
  final bool isRetry;

  /// Its stop in the detail.
  String get id => kind.name;

  @override
  bool operator ==(Object other) =>
      other is StremioAct &&
      other.kind == kind &&
      other.isBusy == isBusy &&
      other.isOff == isOff &&
      other.isRetry == isRetry;

  @override
  int get hashCode => Object.hash(kind, isBusy, isOff, isRetry);

  @override
  String toString() =>
      'StremioAct(${kind.name}${isBusy ? ', busy' : ''}${isOff ? ', off' : ''})';
}

/// One add-on whole: one of the person's ([row]), or one of Discover's
/// ([entry]), which turns into the former as it is added.
@immutable
final class StremioDetail {
  const StremioDetail({
    required this.token,
    this.row,
    this.entry,
    this.failed,
    this.place,
    this.own = const [],
    this.others = const [],
  });

  final String token;
  final StremioAddonRow? row;
  final StremioCommunityAddon? entry;

  /// Why [entry] couldn't be added.
  final HubWorkFailed? failed;

  /// Its place in the order; null while there is nothing to move.
  final ({int place, int of})? place;

  /// What its state asks for, first.
  final List<StremioAct> own;

  /// The rest, under its switch.
  final List<StremioAct> others;

  ShelfItem? get item => row?.item ?? entry?.item;

  /// Whether it has a switch, and how that stands.
  bool? get isOn => switch (row) {
    final row? when !row.isGone => row.isOn,
    _ => null,
  };

  /// Whether it is Cinemeta, which can help the others (6G-R7).
  bool get canHelp => item?.builtIn == StremioBuiltIns.cinemeta.id;

  /// Whether its website has a page to set it up on.
  bool get isConfigurable =>
      row?.isConfigurable ??
      switch (entry?.item) {
        final item? => item.needsSetup || item.configurable,
        null => false,
      };

  static const String closeStop = 'close',
      switchStop = 'enabled',
      helpsStop = 'helps';

  /// The stops from the top down that the focus can be on, but for a TV's About.
  List<String> get stops => [
    closeStop,
    for (final act in own)
      if (!act.isOff) act.id,
    if (isOn != null) switchStop,
    for (final act in others)
      if (!act.isOff) act.id,
    if (canHelp) helpsStop,
  ];

  /// The stop that takes the focus when [id], one of [before]'s, can't have it
  /// any more: at either end of the order the other way, for a removal what
  /// undoes it, for an add the switch; else what stands after it, else before.
  String stopAfter(String id, StremioDetail before) {
    final now = stops;
    final named = switch (id) {
      _ when id == StremioActKind.moveUp.name => StremioActKind.moveDown.name,
      _ when id == StremioActKind.moveDown.name => StremioActKind.moveUp.name,
      _ when id == StremioActKind.remove.name || id == switchStop =>
        StremioActKind.addAgain.name,
      _
          when id == StremioActKind.addAgain.name ||
              id == StremioActKind.install.name =>
        own.firstOrNull?.id ?? switchStop,
      _ => null,
    };
    if (named != null && now.contains(named)) return named;
    final was = before.stops;
    final at = was.indexOf(id);
    for (final next in was.skip(at + 1)) {
      if (now.contains(next)) return next;
    }
    for (final next in was.take(at < 0 ? 0 : at).toList().reversed) {
      if (now.contains(next)) return next;
    }
    return closeStop;
  }

  @override
  bool operator ==(Object other) =>
      other is StremioDetail &&
      other.token == token &&
      other.row == row &&
      identical(other.entry, entry) &&
      other.failed == failed &&
      other.place == place &&
      listEquals(other.own, own) &&
      listEquals(other.others, others);

  @override
  int get hashCode => Object.hash(token, row, failed, place, own.length);

  @override
  String toString() => 'StremioDetail($token)';
}

/// The add-on with the token [token] as [rows] have it, and [works] of what is
/// being added; null when it isn't there.
///
/// [token] may be the person's own or an entry of Discover's. **An entry that is
/// there already is the person's add-on**, also when they set it up in another
/// way: to install it once more would put the plain setup in the place of theirs
/// (6G-R9), and forget their address.
///
/// [opensSites] is false on a TV, which has no browser: there a sentence says
/// where to go. In a safe start ([isSafeStart]) nothing is added and nothing
/// asked.
StremioDetail? stremioDetailOf(
  StremioRows rows,
  Map<String, HubWork> works,
  String token, {
  required bool opensSites,
  required bool isSafeStart,
}) {
  if (rows.addon(token) ?? rows.addonOfEntry(token) case final row?) {
    return _ofAddon(
      rows,
      row,
      opensSites: opensSites,
      isSafeStart: isSafeStart,
    );
  }
  for (final entry in rows.entries) {
    if (entry.item.token != token) continue;
    final needsSetup = entry.item.needsSetup;
    // It is there, and its row comes in a moment.
    if (rows.added.containsKey(token)) {
      return StremioDetail(
        token: token,
        entry: entry,
        own: const [StremioAct(StremioActKind.install, isBusy: true)],
      );
    }
    final work = works[token];
    return StremioDetail(
      token: token,
      entry: entry,
      failed: work is HubWorkFailed ? work : null,
      own: [
        if (!needsSetup)
          StremioAct(
            StremioActKind.install,
            isBusy: work is HubWorkRuns,
            isOff: isSafeStart,
          )
        else if (opensSites)
          const StremioAct(StremioActKind.setUp),
      ],
      others: [
        if (opensSites && !needsSetup && entry.item.configurable)
          const StremioAct(StremioActKind.configure),
      ],
    );
  }
  return null;
}

StremioDetail _ofAddon(
  StremioRows rows,
  StremioAddonRow row, {
  required bool opensSites,
  required bool isSafeStart,
}) {
  if (row.isGone) {
    return StremioDetail(
      token: row.token,
      row: row,
      own: [
        StremioAct(
          StremioActKind.addAgain,
          isBusy: row.isBusy,
          isOff: isSafeStart,
        ),
      ],
    );
  }
  final own = stremioOwnActOf(
    row,
    opensSites: opensSites,
    isSafeStart: isSafeStart,
  );
  final isAsked = row.note is StremioAsked;
  // What it stands among isn't what a search shows.
  final at = rows.finds == null ? rows.placeOf(row.token) : null;
  final (:place, :of) = at ?? (place: 1, of: 1);
  return StremioDetail(
    token: row.token,
    row: row,
    place: of > 1 ? (place: place, of: of) : null,
    own: [?own],
    others: [
      if (of > 1) ...[
        StremioAct(StremioActKind.moveUp, isOff: place == 1),
        StremioAct(StremioActKind.moveDown, isOff: place == of),
      ],
      // Also one that is off: whoever switched it off since it failed can try it.
      if (own?.kind != StremioActKind.check)
        StremioAct(StremioActKind.check, isBusy: isAsked, isOff: isSafeStart),
      if (opensSites && row.isConfigurable && !row.needsSetup)
        const StremioAct(StremioActKind.configure),
      StremioAct(StremioActKind.remove, isBusy: row.isBusy && !isAsked),
    ],
  );
}

/// What the state of [row], one that is there, asks for; null for nothing.
StremioAct? stremioOwnActOf(
  StremioAddonRow row, {
  required bool opensSites,
  required bool isSafeStart,
}) => switch (row.note) {
  StremioNeedsSetup() =>
    opensSites ? const StremioAct(StremioActKind.setUp) : null,
  StremioAtSite(:final at) when at.canUpdate => const StremioAct(
    StremioActKind.browser,
  ),
  StremioAtSite(:final at)
      // A host with a `…` in a key's place can't be opened.
      when (at.state.wantsPerson || at.state.pending) &&
          !at.host.contains('…') =>
    StremioAct(StremioActKind.verify, isBusy: at.state.pending),
  // Nobody can pass it now: asked again, the site is met anew.
  StremioAtSite() => StremioAct(
    StremioActKind.check,
    isRetry: true,
    isOff: isSafeStart,
  ),
  StremioNoAnswer(:final fault) => switch (faultWayOf(
    fault,
    system: ExtensionSystem.stremio,
  )) {
    FaultWay.none => null,
    FaultWay.signIn => const StremioAct(StremioActKind.signIn),
    _ => StremioAct(StremioActKind.check, isRetry: true, isOff: isSafeStart),
  },
  _ => null,
};

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show UnplayableReason;

import '../../../../common/l10n/names_in_a_row.dart';
import '../../../../common/sources/source_row.dart';
import '../../../../core/utils/file_size_formatter.dart' show formatFileSize;
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_notice.dart';
import '../../domain/source_row_status.dart';
import '../../domain/stream_resolver.dart' show StreamResolutionFailure;
import '../../domain/torrent_files.dart' show TorrentFile;
import 'player_messages.dart';

/// A link in the player's list: what its check found, and how playing it went.
/// These are two facts, and neither takes the other's place.
@immutable
final class StartupRow {
  const StartupRow({
    required this.label,
    required this.reachability,
    this.provider,
    this.detail,
    this.height,
    this.bytes,
    this.seeders,
    this.playState = SourcePlayState.untried,
    this.wrong,
  });

  final String label;

  /// Who found it, where that is known.
  final String? provider;

  /// What else its finder says of it.
  final String? detail;

  /// What people choose by, each where it is known: how many lines the picture
  /// has, how large the file is, and how many people share it.
  final int? height;
  final int? bytes;
  final int? seeders;
  final SourceReachability reachability;
  final SourcePlayState playState;

  /// What went wrong when it was played, in words, where that is known.
  final String? wrong;

  @override
  bool operator ==(Object other) =>
      other is StartupRow &&
      other.label == label &&
      other.provider == provider &&
      other.detail == detail &&
      other.height == height &&
      other.bytes == bytes &&
      other.seeders == seeders &&
      other.reachability == reachability &&
      other.playState == playState &&
      other.wrong == wrong;

  @override
  int get hashCode => Object.hash(
    label,
    provider,
    detail,
    height,
    bytes,
    seeders,
    reachability,
    playState,
    wrong,
  );
}

/// The check of a site that the links wait for.
@immutable
final class StartupCheck {
  const StartupCheck(
    this.said, {
    this.needsPerson = false,
    this.counts = false,
  });

  /// How it stands: "nimbus.example needs a quick check".
  final String said;

  /// Whether it can't go on without somebody. It stays true for as long as that
  /// is so, also after they have closed the site's page.
  final bool needsPerson;

  /// Whether [said] holds seconds that run.
  final bool counts;

  @override
  bool operator ==(Object other) =>
      other is StartupCheck &&
      other.said == said &&
      other.needsPerson == needsPerson &&
      other.counts == counts;

  @override
  int get hashCode => Object.hash(said, needsPerson, counts);
}

/// Another maker's player that the link of [StartupFacts.failure] can be given
/// to.
@immutable
final class StartupPlayer {
  const StartupPlayer({
    required this.id,
    required this.name,
    this.preferred = false,
    this.goesOn = true,
    this.lostHeaders = const [],
    this.refused,
  });

  final String id;
  final String name;

  /// Whether the viewer has chosen it in Settings.
  final bool preferred;

  /// Whether the film goes on there where it was left. True also when there is
  /// no such place yet.
  final bool goesOn;

  /// The names of the link's headers that it can't send.
  final List<String> lostHeaders;

  /// Why it didn't open when it was asked to, if it was. One that isn't
  /// installed is no longer offered.
  final StartupRefusal? refused;
}

enum StartupRefusal { notInstalled, failed }

/// The player that was asked last and didn't open, by its name.
typedef StartupRefused = ({String name, StartupRefusal why});

/// What the player knows while it has no picture. All of it is plain, so that
/// whatever plays, whoever finds the links and whatever draws can be another.
@immutable
final class StartupFacts {
  const StartupFacts({
    this.sourceName,
    this.status,
    this.notice,
    this.detail,
    this.reason,
    this.attempt,
    this.rows = const [],
    this.currentIndex,
    this.failed = false,
    this.failure,
    this.canRetry = false,
    this.players = const [],
    this.refused,
    this.check,
    this.signInWanted = false,
    this.files = const [],
    this.held = false,
    this.overPicture = false,
  });

  /// The link that is being opened, by its name.
  final String? sourceName;

  /// What there is to say in words: who is asked for links, what is unusual
  /// about this open, or, with [failed], why nothing plays.
  final String? status;

  /// What is unusual about this open, where that isn't in [status] yet.
  final PlayerNotice? notice;

  /// A torrent's peers and its speed while it is being prepared.
  final String? detail;

  /// Why the link before this one was given up on.
  final String? reason;

  /// Which link of how many is being opened, counted from 1.
  final ({int index, int total})? attempt;

  /// The links, once there are any, and the place of the one being opened.
  final List<StartupRow> rows;
  final int? currentIndex;

  /// Whether nothing is being tried any more, why, and whether all of it can be
  /// begun again.
  final bool failed;
  final PlayerFailure? failure;
  final bool canRetry;

  /// The other players that take a link that failed, the one that the viewer
  /// prefers first. Only of a link that another one may play:
  /// [StartupModel.othersMayPlay].
  final List<StartupPlayer> players;

  /// What came of the last press on one of [players], unless it opened.
  final StartupRefused? refused;

  final StartupCheck? check;

  /// Whether the Wi-Fi first wants a sign-in, so that nothing loads.
  final bool signInWanted;

  /// The videos of a torrent out of which somebody has to choose one.
  final List<TorrentFile> files;

  /// Whether the viewer is choosing, so that nothing else is tried meanwhile.
  final bool held;

  /// Whether the last picture of another video still stands there.
  final bool overPicture;
}

enum StartupPhase {
  /// There are no links yet.
  waiting,

  /// A site wants to see a person before it gives any links, or the Wi-Fi wants
  /// a sign-in.
  needsYou,

  /// The links are checked, and opened one after the other.
  trying,

  /// Somebody has to say which video of a torrent it is.
  choosing,

  /// Nothing plays.
  failed,
}

enum StartupAction { signIn, verify, extensions, tryAgain, elsewhere }

/// A button, and what it says.
typedef StartupButton = ({StartupAction action, String label});

/// Another player to choose, and what there is to know before it opens.
typedef StartupChoice = ({String id, String name, String? line});

/// What the player shows until there is a picture.
@immutable
final class StartupModel {
  const StartupModel._({
    required this.device,
    required this.phase,
    required this.line,
    required this.counts,
    required this.tried,
    required this.before,
    required this.buttons,
    required this.players,
    required this.asksWhich,
    required this.note,
    required this.heading,
    required this.count,
    required this.rows,
    required this.current,
    required this.held,
    required this.full,
  });

  factory StartupModel.of(
    StartupFacts facts,
    AppLocalizations l10n, {
    required DeviceClass device,
  }) {
    final StartupFacts(:rows, :files, :failed, :check, :currentIndex) = facts;
    // Before all else, for nothing else can come right.
    final signsIn = facts.signInWanted;
    // Where another site has given links, these go on: nobody has to do anything.
    final needsYou =
        !signsIn && (check?.needsPerson ?? false) && (rows.isEmpty || failed);
    final phase = failed
        ? StartupPhase.failed
        : needsYou || signsIn
        ? StartupPhase.needsYou
        : files.isNotEmpty
        ? StartupPhase.choosing
        : rows.isEmpty
        ? StartupPhase.waiting
        : StartupPhase.trying;
    final asksForFile = phase == StartupPhase.choosing;
    final (:line, :counts) = _lineOf(facts, phase, l10n);
    final tried = phase == StartupPhase.trying ? _triedOf(facts, l10n) : null;
    final shown = asksForFile
        ? _filesOf(files)
        // Why the only link failed is said by the line.
        : _linksOf(rows, l10n, over: failed && rows.length == 1 ? line : null);
    final offered = failed && !signsIn
        ? facts.players
        : const <StartupPlayer>[];
    final others = [
      for (final player in offered)
        if (player.refused != StartupRefusal.notInstalled) player,
    ];
    // The viewer has chosen already, or there is no choice. A player that didn't
    // open isn't pressed upon anybody again.
    final one = switch (others) {
      [final only] => only,
      [final first, ...] when first.preferred && first.refused == null => first,
      _ => null,
    };
    return StartupModel._(
      device: device,
      phase: phase,
      line: line,
      counts: counts,
      tried: tried,
      // A link that says itself what was wrong with it needs no line for that.
      before:
          phase == StartupPhase.trying && rows.every((row) => row.wrong == null)
          ? facts.reason
          : null,
      buttons: [
        if (signsIn) (action: StartupAction.signIn, label: l10n.wifiSignInOpen),
        if (needsYou)
          (action: StartupAction.verify, label: l10n.clearanceVerify),
        if (failed && _lacksExtension(facts.failure))
          (action: StartupAction.extensions, label: l10n.goToExtensions),
        // Before the one that can only fail again.
        if (others.isNotEmpty)
          (
            action: StartupAction.elsewhere,
            label: one == null
                ? l10n.playerStartupElsewhere
                : l10n.playerStartupElsewhereIn(one.name),
          ),
        if (failed && facts.canRetry)
          (action: StartupAction.tryAgain, label: l10n.playerStartupTryAgain),
      ],
      players: [
        for (final player in one == null ? others : [one])
          (id: player.id, name: player.name, line: _beforehand(player, l10n)),
      ],
      asksWhich: one == null && others.isNotEmpty,
      note: _joined([
        if (signsIn) l10n.wifiSignInBody,
        // Else it is the line itself.
        if (failed && needsYou && rows.isNotEmpty) check?.said,
        switch (failed && !signsIn ? facts.refused : null) {
          (:final name, why: StartupRefusal.notInstalled) =>
            l10n.playerStartupElsewhereMissing(name),
          (:final name, why: StartupRefusal.failed) =>
            l10n.playerStartupElsewhereFailed(name),
          null => null,
        },
        if (one != null) _beforehand(one, l10n),
      ]),
      heading: asksForFile ? l10n.playerFiles : l10n.sources,
      count: asksForFile
          ? l10n.playerStartupFiles(files.length)
          : rows.length < 2
          ? null
          : switch (facts.attempt) {
              (:final index, :final total) when !failed =>
                l10n.homeSlidePosition(index, total),
              _ => l10n.sourcesCount(rows.length),
            },
      rows: shown,
      current: asksForFile || failed || currentIndex == null
          ? null
          : shown.elementAtOrNull(currentIndex)?.id,
      held: facts.held && phase == StartupPhase.trying,
      full:
          !facts.overPicture ||
          switch (phase) {
            StartupPhase.waiting || StartupPhase.trying => false,
            StartupPhase.needsYou ||
            StartupPhase.choosing ||
            StartupPhase.failed => true,
          },
    );
  }

  /// Whether [failure] is this device's engine that can't play the link, so that
  /// another one may: the link itself isn't dead. A protected film plays nowhere
  /// else either, as its keys don't go along.
  static bool othersMayPlay(PlayerFailure? failure) => switch (failure) {
    NoSourcesPlayableFailure(:final reason) => othersMayPlay(reason),
    UnsupportedByEngineFailure(:final reason) => switch (reason) {
      UnplayableReason.clearKey ||
      UnplayableReason.clearKeyMultiKey ||
      UnplayableReason.widevine => false,
      UnplayableReason.hls ||
      UnplayableReason.dash ||
      UnplayableReason.dashLive ||
      UnplayableReason.proxy => true,
    },
    UnsupportedSourceFailure() => true,
    _ => false,
  };

  /// Whether the title's extension isn't there, or is off: that is put right in
  /// Settings and nowhere else.
  static bool _lacksExtension(PlayerFailure? failure) => switch (failure) {
    ResolutionFailure(:final error) =>
      error.failure == StreamResolutionFailure.noProvider,
    _ => false,
  };

  /// What gets lost in [player], or null for nothing.
  static String? _beforehand(StartupPlayer player, AppLocalizations l10n) =>
      _joined([
        if (player.lostHeaders.isNotEmpty)
          l10n.playerStartupElsewhereLost(
            player.name,
            namesInARow(l10n, player.lostHeaders),
          ),
        if (!player.goesOn) l10n.playerStartupElsewhereOver(player.name),
      ]);

  static String? _joined(List<String?> sentences) {
    final said = sentences.nonNulls.join(' ');
    return said.isEmpty ? null : said;
  }

  /// What goes on now, on one line, and whether that holds numbers that run.
  static ({String line, bool counts}) _lineOf(
    StartupFacts facts,
    StartupPhase phase,
    AppLocalizations l10n,
  ) {
    final StartupFacts(:check, :detail, :notice, :rows, :failure) = facts;
    final status = _known(facts.status);
    String? noticed() =>
        notice == null ? status : describePlayerNotice(l10n, notice);
    ({String line, bool counts}) still(String line) =>
        (line: line, counts: false);
    if (facts.signInWanted) return still(l10n.wifiSignInTitle);
    switch (phase) {
      case StartupPhase.failed:
        // Why there are no links, and what Verify is for where there is one.
        if (check != null && rows.isEmpty) return still(check.said);
        return still(
          status ??
              (failure != null
                  // Some are written to stand behind a dash.
                  ? toBeginningOfSentenceCase(
                      describePlayerFailure(l10n, failure),
                      l10n.localeName,
                    )
                  : rows.isEmpty
                  ? l10n.playerNothingToPlay
                  : l10n.playerNoSourcesPlayable(rows.length)),
        );
      case StartupPhase.needsYou:
        return still(check!.said);
      case StartupPhase.choosing:
        return still(l10n.playerStartupChooseFile);
      case StartupPhase.waiting:
        if (check != null) return (line: check.said, counts: check.counts);
        return still(noticed() ?? l10n.loading);
      case StartupPhase.trying:
        // Without a network a torrent has no peers either, and saying so
        // wouldn't tell why.
        if (_known(detail) case final peers?
            when notice is! WaitingForNetworkNotice) {
          return (line: peers, counts: true);
        }
        return still(noticed() ?? _triedOf(facts, l10n));
    }
  }

  static String _triedOf(StartupFacts facts, AppLocalizations l10n) =>
      switch (_known(facts.sourceName)) {
        final name? => l10n.playerStartupTrying(name),
        null when facts.held => l10n.playerStartupHeld,
        null => l10n.playerStartupChecking,
      };

  static String? _known(String? text) =>
      text == null || text.trim().isEmpty ? null : text;

  /// The rows of [rows]. What went wrong with one isn't said again where the
  /// line [over] them says it.
  static List<SourceRow> _linksOf(
    List<StartupRow> rows,
    AppLocalizations l10n, {
    String? over,
  }) {
    final taken = <int>{};
    final said = over?.toLowerCase() ?? '';
    String? unsaid(String? wrong) =>
        wrong == null || said.contains(wrong.toLowerCase()) ? null : wrong;
    return [
      for (final StartupRow(
            :label,
            :provider,
            :detail,
            :height,
            :bytes,
            :seeders,
            :reachability,
            :playState,
            :wrong,
          )
          in rows)
        SourceRow(
          id: _idOf([label, provider, detail, bytes].join('\n'), taken),
          title: label,
          provider: provider,
          detail: detail,
          height: height,
          bytes: bytes,
          seeders: seeders,
          reach: switch (reachability) {
            SourceReachability.notChecked => SourceReach.notChecked,
            SourceReachability.checking => SourceReach.checking,
            SourceReachability.reachable => SourceReach.reachable,
            SourceReachability.unseekable => SourceReach.unseekable,
            SourceReachability.unreachable ||
            SourceReachability.gone => SourceReach.unreachable,
            SourceReachability.notVideo => SourceReach.notVideo,
          },
          note: playState == SourcePlayState.opening
              ? l10n.playerSourceOpening
              : null,
          playing: playState == SourcePlayState.playing,
          unplayable: playState == SourcePlayState.failed,
          reason: switch ((playState, reachability)) {
            // Some are written to stand behind a dash.
            (SourcePlayState.failed, _) when wrong != null => unsaid(
              toBeginningOfSentenceCase(wrong, l10n.localeName),
            ),
            // Picked all the same: what the check found counts no more.
            (SourcePlayState.opening, _) => null,
            (_, SourceReachability.gone) => l10n.libraryReasonLink,
            _ => null,
          },
        ),
    ];
  }

  /// What a link is known by while others come and go: its [name], since its place
  /// is another one then. Of several with one name each gets a number of its
  /// own, in their order.
  static int _idOf(String name, Set<int> taken) {
    var id = name.hashCode;
    while (!taken.add(id)) {
      id++;
    }
    return id;
  }

  /// Their sizes are counted as the options panel and the torrent's numbers
  /// count them. [SourceRow.bytes] is counted as the names of links do it.
  static List<SourceRow> _filesOf(List<TorrentFile> files) => [
    for (final TorrentFile(:index, :name, :sizeBytes) in files)
      SourceRow(
        id: index,
        title: name,
        detail: sizeBytes == null || sizeBytes <= 0
            ? null
            : formatFileSize(sizeBytes, fractionDigits: 1),
      ),
  ];

  /// How long a press counts for nothing after the focus has moved by itself:
  /// it was on its way to what had the focus before. The second of two OKs on a
  /// title's Play button is one.
  static const settles = Duration(milliseconds: 500);

  final DeviceClass device;
  final StartupPhase phase;

  /// What goes on now: "Trying 2160p · Nimbus". One line, whatever goes on.
  final String line;

  /// Whether [line] holds numbers that run, which nobody wants read out again
  /// and again.
  final bool counts;

  /// Which source is tried, or that none is yet. Null in any other phase. The [line]
  /// is the same unless there is more to say.
  final String? tried;

  /// What became of the link before, in small type.
  final String? before;

  /// The buttons, the first one first.
  final List<StartupButton> buttons;

  /// The players that [StartupAction.elsewhere] may open, and whether it asks
  /// which. It opens the only one here at once.
  final List<StartupChoice> players;
  final bool asksWhich;

  /// Under the buttons: what gets lost in that one player, why the one that was
  /// asked didn't open, or what there is to verify.
  final String? note;

  /// What is over the list: its name, and how many there are, if it is more than
  /// one.
  final String heading;
  final String? count;

  /// The links, or the videos of a torrent.
  final List<SourceRow> rows;

  /// The [SourceRow.id] of the link that is being opened.
  final int? current;

  /// Whether the viewer is choosing, and nothing else is tried meanwhile.
  final bool held;

  /// Whether the whole view is there. Without it the picture stays that was
  /// there before, with [line] over it.
  final bool full;

  bool get waits =>
      phase != StartupPhase.failed && phase != StartupPhase.choosing;

  /// Whether an arrow of the remote now says that somebody is choosing.
  bool get arrowHolds =>
      device == DeviceClass.tv && phase == StartupPhase.trying && !held;

  /// What has the focus on a TV as long as nobody has moved it: a button, a row,
  /// or neither. Then an OK does nothing, nor does an arrow.
  ({StartupAction? action, int? row}) get entry => buttons.isNotEmpty
      ? (action: buttons.first.action, row: null)
      : (action: null, row: current ?? rows.firstOrNull?.id);

  /// The place of the row with [id] in the list that it was made from, which is
  /// how a pick is told.
  int? placeOf(int id) {
    final place = rows.indexWhere((row) => row.id == id);
    return place < 0 ? null : place;
  }

  List<Object?> get _fields => [
    device,
    phase,
    line,
    counts,
    tried,
    before,
    heading,
    count,
    current,
    held,
    full,
    asksWhich,
    note,
  ];

  @override
  bool operator ==(Object other) =>
      other is StartupModel &&
      listEquals(other._fields, _fields) &&
      listEquals(other.buttons, buttons) &&
      listEquals(other.players, players) &&
      listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(_fields),
    Object.hashAll(buttons),
    Object.hashAll(players),
    Object.hashAll(rows),
  );

  @override
  String toString() => 'StartupModel(${phase.name}, $line, ${rows.length})';
}

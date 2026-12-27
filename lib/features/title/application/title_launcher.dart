import 'dart:async' show FutureOr, TimeoutException, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show LaunchLogo, LaunchPicture, LaunchStart, PlayerLaunch, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/link_problem.dart'
    show isTorrentLink;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridDirect, debridServiceProvider, debridSettingsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/metadata/title_ids.dart' show TitleIds;
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider;
import 'package:skystream/common/playback/external_call.dart'
    show ExternalVideo;
import 'package:skystream/common/playback/external_torrent.dart';
import 'package:skystream/common/playback/other_player.dart'
    show OtherPlayerTold, otherPlayerStartProvider;
import 'package:skystream/common/playback/player_gate.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/other_player.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_handover.dart'
    show HandedEpisodes;
import 'package:skystream/features/title/application/title_play.dart';

part 'title_launcher.g.dart';

/// What a look for the saved copy of something came to
/// ([TitleLauncher.lookForSaved]).
sealed class SavedFound {
  const SavedFound();
}

/// The [copy] of [request], which plays before any link.
final class SavedFile extends SavedFound {
  const SavedFile(this.request, this.copy);

  final SourcesRequest request;
  final DownloadedCopy copy;
}

/// Nothing is saved after all, or the file is slow to come. The links are to
/// play, with no word.
final class NothingSaved extends SavedFound {
  const NothingSaved();
}

/// A download is there and its file can't be had, as when its card is out. The
/// links are to play, where the device [hasNetwork].
final class SavedOutOfReach extends SavedFound {
  const SavedOutOfReach({required this.hasNetwork});

  final bool hasNetwork;
}

/// What a title's page shows of its title as a player opens from it.
typedef LaunchLook = ({LaunchPicture? picture, LaunchLogo? logo});

/// The app's one [TitleLauncher].
@Riverpod(keepAlive: true)
TitleLauncher titleLauncher(Ref ref) => TitleLauncher(ref);

/// Opens the player for every play in the title feature (plan 4A, Task 4A-4;
/// R6 and 4A-R9): a provider's title ([playProvider]), and a source picked in
/// the sources panel ([playPick]).
///
/// Each goes to the app's one [PlayerGate], under its page's scope: it opens
/// nothing while a player is up or opens, whatever page asked for that one,
/// and nothing for a page that has gone. A refusal is said in the log.
///
/// **With another player chosen in the settings** (plan 4E, 4E-R12) the play
/// goes there, under the same rules, and none of ours opens. Ours plays what
/// that one can't have ([videoForOther]), and what it couldn't be started for:
/// the same links, and nobody is asked again. Why it couldn't is told once ours
/// has closed: the app draws no toast over it. The history gets nothing of a
/// play elsewhere, since nobody here sees how far it goes.
///
/// **A torrent** goes there as debrid's link, where the person has debrid. Else
/// our own server gets it ready and hands it out for as long as the app runs
/// ([ExternalTorrent]), and where the system doesn't let it, ours plays. While it
/// is prepared the person can give up, and nothing opens then.
final class TitleLauncher {
  TitleLauncher(this._ref);

  /// Read at each call, and also after a wait, when the page may have gone: the
  /// launcher lives as long as the app.
  final Ref _ref;

  PlayerGate get _gate => _ref.read(playerGateProvider);

  static const PlayName _request = (by: 'Title page', what: 'a play request');
  static const PlayName _pick = (by: 'Title page', what: 'a pick');
  static const PlayName _saved = (by: 'Title page', what: 'a saved copy');

  /// Whether Play, or an episode, may open the title's sources panel now: not
  /// while the player is up, or opens. A panel opened then would gather under
  /// the player.
  bool mayOpenSources() => _gate.mayOpen(_request);

  /// Plays [request], a provider's title's, at once: the player is handed no
  /// links, and asks the title's provider itself ([providerLaunchOf]).
  ///
  /// Another player can't ask, so for that one [prompts] asks the provider, and
  /// the person picks a link where there are several. It goes on [at] a place,
  /// if it takes one; ours finds the place itself.
  ///
  /// With it go the [ids] found for a title that came without.
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> playProvider(
    SourcesRequest request, {
    TitleIds? ids,
    required CallScope page,
    required LaunchLook Function() look,
    LaunchStart? start,
    required OtherPlayerPage prompts,
    Duration? at,
  }) => _telling(
    prompts,
    (told) => _open(
      _request,
      page: page,
      look: look,
      start: start,
      prepare: (mayGoOn) => _withOther(
        ours: () => providerLaunchOf(request, ids: ids),
        elsewhere: (other) async {
          final picked = await prompts.pickLink(request, other);
          if (picked == null || !mayGoOn()) return null;
          return await _staysHere(
                (
                  request: request,
                  link: picked.link,
                  // Nobody has asked debrid for it yet.
                  triesDebrid: true,
                  at: at,
                ),
                other,
                prompts,
                told,
                mayGoOn,
              )
              ? linksLaunchOf(request, picked, ids: ids)
              : null;
        },
      ),
    ),
  );

  /// Plays [pick], picked in [request]'s sources panel: the picked source
  /// first, then the others the panel showed ([launchOf]). A pick with nothing
  /// to play opens nothing: the panel doesn't close with one.
  ///
  /// It opens at once. A torrent's debrid link ([SourcesPick.direct]), which the
  /// panel has asked for by then, plays first, and the torrent right after it, to
  /// fall back on.
  ///
  /// With a series' episode go the ones around it, [handed], where the player can
  /// find their links.
  ///
  /// Another player gets the link that ours would open first, and goes on [at] a
  /// place, if it takes one.
  ///
  /// With it go the [ids] found for a title that came without.
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> playPick(
    SourcesRequest request,
    SourcesPick pick, {
    HandedEpisodes? handed,
    TitleIds? ids,
    required CallScope page,
    required LaunchLook Function() look,
    LaunchStart? start,
    required OtherPlayerPage prompts,
    Duration? at,
  }) => _telling(
    prompts,
    (told) => _open(
      _pick,
      page: page,
      look: look,
      start: start,
      prepare: (mayGoOn) {
        final launch = launchOf(
          request,
          pick,
          handed: handed,
          ids: ids,
          languageName: _ref.read(subtitleLanguageNameProvider),
        );
        return _withOther(
          ours: () => launch,
          elsewhere: (other) async {
            final link = launch.preloadedStreams?.first;
            if (link == null) return null;
            // A torrent comes first only where the panel had no debrid link.
            return await _staysHere(
                  (request: request, link: link, triesDebrid: false, at: at),
                  other,
                  prompts,
                  told,
                  mayGoOn,
                )
                ? launch
                : null;
          },
        );
      },
    ),
  );

  /// Plays [copy], what is saved of [request], which the player calls
  /// [sourceName] (plan 4E, 4E-R10). Nobody is asked for a link, so it plays
  /// without a network too.
  ///
  /// Another player gets the file, to go on [at] a place, if it takes one.
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> playCopy(
    SourcesRequest request,
    DownloadedCopy copy, {
    required String sourceName,
    HandedEpisodes? handed,
    TitleIds? ids,
    required CallScope page,
    required LaunchLook Function() look,
    LaunchStart? start,
    required OtherPlayerPage prompts,
    Duration? at,
  }) => _telling(
    prompts,
    (told) => _open(
      _saved,
      page: page,
      look: look,
      start: start,
      prepare: (_) => _launchOfCopy(
        request,
        copy,
        sourceName: sourceName,
        handed: handed,
        ids: ids,
        told: told,
        at: at,
      ),
    ),
  );

  /// Opens ours by the app's gate, on the launch that [prepare] gives. That goes
  /// on with the [look] of the title's page, asked for as late as this: a panel may
  /// have been over it, or the page been turned. It begins at [start], or where the
  /// player finds that the viewer had left it.
  Future<void> _open(
    PlayName play, {
    required CallScope page,
    required LaunchLook Function() look,
    required LaunchStart? start,
    required FutureOr<PlayerLaunch?> Function(bool Function() mayGoOn) prepare,
  }) => _gate.open(
    play,
    page: page,
    prepare: (mayGoOn) {
      PlayerLaunch? from(PlayerLaunch? launch) {
        if (launch == null) return null;
        final (:picture, :logo) = look();
        return launch.from(picture, logo: logo, start: start);
      }

      final prepared = prepare(mayGoOn);
      return prepared is Future<PlayerLaunch?>
          ? prepared.then(from)
          : from(prepared);
    },
  );

  /// The launch of [copy], or null when another player has it.
  FutureOr<PlayerLaunch?> _launchOfCopy(
    SourcesRequest request,
    DownloadedCopy copy, {
    required String sourceName,
    required HandedEpisodes? handed,
    required TitleIds? ids,
    required OtherPlayerTold told,
    required Duration? at,
  }) {
    final launch = copyLaunchOf(
      request,
      copy,
      sourceName: sourceName,
      handed: handed,
      ids: ids,
    );
    return _withOther(
      ours: () => launch,
      elsewhere: (other) async =>
          await _isWith(other, fileForOther(request, copy.path, at: at), told)
          ? null
          : launch,
    );
  }

  /// Whether another player is chosen in the settings.
  bool get playsElsewhere => _ref.read(otherPlayerProvider) != null;

  /// How long the links wait for a file that is said to be saved: a card or a
  /// drive that sleeps takes its time to say what is on it.
  static const Duration longestLook = Duration(seconds: 1);

  /// The same without a network, where nothing else can play.
  static const Duration longestLookOffline = Duration(seconds: 10);

  /// What comes of [saved], which looks for a file and gives null where nothing
  /// is saved (plan 4E, 4E-R11), for as long as a play can wait for it. It never
  /// fails. Nothing opens by it: the page can still be left meanwhile.
  Future<SavedFound> lookForSaved(Future<SavedLook?> Function() saved) async {
    Future<SavedFound> look() async {
      final SavedLook? found;
      try {
        found = await saved();
      } on Object catch (error) {
        talker.warning(
          'Title page: no look at what is saved (${error.runtimeType})',
        );
        return const NothingSaved();
      }
      return switch (found) {
        null => const NothingSaved(),
        (:final request, copy: final copy?) => SavedFile(request, copy),
        _ => SavedOutOfReach(hasNetwork: await _isUp()),
      };
    }

    final looking = look();
    try {
      return await looking.timeout(longestLook);
    } on TimeoutException {
      if (await _isUp()) {
        talker.info('Title page: the saved file is slow, so the links play');
        return const NothingSaved();
      }
      return looking.timeout(
        longestLookOffline,
        onTimeout: () => const SavedOutOfReach(hasNetwork: false),
      );
    }
  }

  Future<bool> _isUp() => _ref.read(deviceNetworkProvider).isUp();

  /// Waits for [play], and tells [prompts] then what it noted: while the app's
  /// own player is up, nobody would see it.
  Future<void> _telling(
    OtherPlayerPage prompts,
    Future<void> Function(OtherPlayerTold told) play,
  ) async {
    void Function()? tell;
    await play((note, player) => tell = () => prompts.tell(note, player));
    tell?.call();
  }

  /// The launch of [ours], or what [elsewhere] leaves to the app's own player
  /// when another one is chosen.
  FutureOr<PlayerLaunch?> _withOther({
    required FutureOr<PlayerLaunch?> Function() ours,
    required Future<PlayerLaunch?> Function(OtherPlayer other) elsewhere,
  }) {
    final other = _ref.read(otherPlayerProvider);
    return other == null ? ours() : elsewhere(other);
  }

  /// Whether [play]'s link is for the app's own player after all. Else it is with
  /// [other] now, or the person has given up. [told] has heard why it stays, but
  /// where the link does by its kind.
  Future<bool> _staysHere(
    _Play play,
    OtherPlayer other,
    OtherPlayerPage prompts,
    OtherPlayerTold told,
    bool Function() mayGoOn,
  ) async {
    final torrents = _ref.read(externalTorrentProvider);
    final (:request, :link, triesDebrid: _, :at) = play;
    final ExternalVideo? video;
    var isServed = false;
    if (isTorrentLink(link)) {
      final ready = await _prepared(play, other, prompts, mayGoOn);
      if (ready == null) return false;
      isServed = ready.isServed;
      video = ready.video;
      if (video == null) {
        if (torrents.canServe) {
          if (ready.why case final why?) told(why, other);
        } else if (!_saidTorrentsStay) {
          _saidTorrentsStay = true;
          told(OtherPlayerNote.torrentStays, other);
        }
      }
    } else {
      video = videoForOther(other.start, request, link, at: at);
    }
    if (video == null) {
      talker.info('Other player: ${other.name} can not have this link');
      return true;
    }
    if (await _isWith(other, video, told, isServed: isServed)) return false;
    if (isServed) unawaited(torrents.release());
    return true;
  }

  /// Whether [other] has started with [video] ([OtherPlayerStart]).
  Future<bool> _isWith(
    OtherPlayer other,
    ExternalVideo video,
    OtherPlayerTold told, {
    bool isServed = false,
  }) => _ref.read(otherPlayerStartProvider)(
    other,
    video,
    told,
    isServed: isServed,
  );

  /// Whether the person knows by now that torrents play in ours on this device:
  /// it is so for every one of them, and is said once a run.
  bool _saidTorrentsStay = false;

  /// What [other] gets for [play]'s torrent: debrid's link, else our own server's
  /// address, which is held then. No video where it is to play in ours, and null
  /// when nothing is to play any more.
  Future<_Ready?> _prepared(
    _Play play,
    OtherPlayer other,
    OtherPlayerPage prompts,
    bool Function() mayGoOn,
  ) async {
    final torrents = _ref.read(externalTorrentProvider);
    final (:request, :link, :triesDebrid, :at) = play;
    final asksDebrid =
        triesDebrid &&
        link.url.trimLeft().toLowerCase().startsWith('magnet:') &&
        await _hasDebrid();
    if (!mayGoOn()) return null;
    if (!asksDebrid && !torrents.canServe) return _notReady;
    var hasAskedOurs = false;
    final ready = await prompts.whilePreparing<_Ready>((scope) async {
      if (asksDebrid) {
        final answer = await _ref
            .read(debridServiceProvider)
            .unrestrict(
              link.url,
              isEpisode: request.playedEpisode != null,
              scope: scope,
            );
        final video = answer is DebridDirect
            ? videoForOther(
                other.start,
                request,
                StreamResult(url: answer.link.url, source: link.source),
                at: at,
              )
            : null;
        if (video != null || scope.isCancelled) {
          return (video: video, isServed: false, why: null);
        }
      }
      if (!torrents.canServe) return _notReady;
      hasAskedOurs = true;
      final answer = await torrents.serve(link, episode: request.playedEpisode);
      return switch (answer) {
        TorrentServed(:final address) => (
          video: scope.isCancelled
              ? null
              : torrentForOther(request, address, at: at),
          isServed: true,
          why: null,
        ),
        TorrentNotServed() => (
          video: null,
          isServed: false,
          why: switch (answer) {
            TorrentNotServed.refused => OtherPlayerNote.torrentRefused,
            TorrentNotServed.unclear => OtherPlayerNote.torrentUnclear,
            // Ours says itself what is wrong with it.
            TorrentNotServed.failed => null,
          },
        ),
      };
    });
    if (ready != null && mayGoOn()) return ready;
    // The person has given up, or the page has gone. What is still prepared is
    // dropped as it comes. One that an earlier play is watching stays.
    if (hasAskedOurs) unawaited(torrents.release());
    return null;
  }

  /// Whether the person has a debrid service, as soon as their settings are read.
  Future<bool> _hasDebrid() async {
    try {
      final config = await _ref.read(debridSettingsProvider.future);
      return config.isConfigured;
    } on Object {
      return false;
    }
  }
}

/// A link that is to play in another player: [link] of [request], on from [at],
/// if that is known. Whether debrid may still have a torrent of it says
/// [triesDebrid].
typedef _Play = ({
  SourcesRequest request,
  StreamResult link,
  bool triesDebrid,
  Duration? at,
});

/// A torrent that is ready for another player, and whether it is our own server
/// that hands it out. No [video] where it isn't, and [why], if a person can make
/// something of that.
typedef _Ready = ({ExternalVideo? video, bool isServed, OtherPlayerNote? why});

const _Ready _notReady = (video: null, isServed: false, why: null);

/// What is saved of a request: the [request] that plays it, which names a film's
/// copy, and its file, null when that can't be reached.
typedef SavedLook = ({SourcesRequest request, DownloadedCopy? copy});

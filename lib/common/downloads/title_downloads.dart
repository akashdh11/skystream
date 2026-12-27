/// Downloads as a title's page, its dialogs and the player use them (plan 4A,
/// contract 2): what is saved of a title, whether a link can be saved, and the
/// copy to play in place of a link.
///
/// How files are named, where they go, and how they are fetched is up to
/// whoever implements [TitleDownloads].
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DownloadProblem,
        Episode,
        MultimediaItem,
        StreamResult,
        SubtitleFile,
        TitleTarget,
        downloadKeyOf,
        redactAddresses;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;

export 'package:sky_core/sky_core.dart' show DownloadPhase, DownloadProblem;

part 'title_downloads.g.dart';

/// One thing that can be downloaded: a film, or one episode.
///
/// [DownloadId.of] makes it, by [downloadKeyOf]. It gives a film or an episode
/// the same id whoever asks: the title's page, the player, or the record of a
/// download that v2 made.
@immutable
final class DownloadId {
  /// The id made of these two parts. [DownloadId.of] works them out.
  const DownloadId(this.title, [this.episode]);

  /// The id of [item], or of its [episode]. Give the episode whenever there is
  /// one; how the page shows the title makes no difference ([downloadKeyOf]).
  factory DownloadId.of(MultimediaItem item, [Episode? episode]) {
    final key = downloadKeyOf(item, episode);
    return DownloadId(key.title, key.episode);
  }

  /// The title's address, or what stands for it where it has none.
  final String title;

  /// The episode, or null for a film.
  final String? episode;

  @override
  bool operator ==(Object other) =>
      other is DownloadId && other.title == title && other.episode == episode;

  @override
  int get hashCode => Object.hash(title, episode);

  /// Every address cut to its host: one can hold a person's key.
  @override
  String toString() => redactAddresses(
    'DownloadId($title${episode == null ? '' : ', $episode'})',
  );
}

/// How one download is doing. Equal by value.
@immutable
final class DownloadState {
  /// A failed one needs its [problem], a waiting one may have one, and any
  /// other has none.
  const DownloadState({
    required this.phase,
    this.progress,
    this.receivedBytes,
    this.totalBytes,
    this.isSizeGuess = false,
    this.isWithoutLink = false,
    this.bytesPerSecond,
    this.left,
    this.problem,
  }) : assert(
         phase == DownloadPhase.waiting ||
             (phase == DownloadPhase.failed) == (problem != null),
         'a download has a problem when it failed, may have one while it '
         'waits, and never else',
       ),
       assert(
         progress == null || (progress >= 0 && progress <= 1),
         'progress is 0 to 1, or null when it is unknown',
       );

  /// How far it has come.
  final DownloadPhase phase;

  /// How much has arrived, from 0 to 1; null while the size is unknown.
  final double? progress;

  /// How many bytes have arrived, or null when that is unknown.
  final int? receivedBytes;

  /// How many bytes it has in all, or null while the size is unknown.
  final int? totalBytes;

  /// Whether [totalBytes] is a guess, as a stream's is: say "about". What
  /// [progress] and [left] say is right all the same.
  final bool isSizeGuess;

  /// Whether it waits for its turn, or begins, and has no link yet: that is
  /// looked for when its turn is near.
  final bool isWithoutLink;

  /// How fast it arrives now, or null when that is unknown or nothing does.
  final int? bytesPerSecond;

  /// How long it will still take, or null when that is unknown.
  final Duration? left;

  /// Why it failed, or why it waits when that is known. There whenever [phase]
  /// is [DownloadPhase.failed], and never in one that does neither.
  final DownloadProblem? problem;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadState &&
          other.phase == phase &&
          other.progress == progress &&
          other.receivedBytes == receivedBytes &&
          other.totalBytes == totalBytes &&
          other.isSizeGuess == isSizeGuess &&
          other.isWithoutLink == isWithoutLink &&
          other.bytesPerSecond == bytesPerSecond &&
          other.left == left &&
          other.problem == problem;

  @override
  int get hashCode => Object.hash(
    phase,
    progress,
    receivedBytes,
    totalBytes,
    isSizeGuess,
    isWithoutLink,
    bytesPerSecond,
    left,
    problem,
  );

  @override
  String toString() {
    final parts = [
      phase.name,
      if (progress != null) 'progress: $progress',
      if (receivedBytes != null) 'received: $receivedBytes',
      if (totalBytes != null) '${isSizeGuess ? 'about' : 'total:'} $totalBytes',
      if (isWithoutLink) 'without a link',
      if (bytesPerSecond != null) 'a second: $bytesPerSecond',
      if (left != null) 'left: $left',
      if (problem case final problem?) problem.name,
    ];
    return 'DownloadState(${parts.join(', ')})';
  }
}

/// What became of a [TitleDownloads.start].
enum DownloadStart {
  /// It is in the queue or running: a new one, a paused one that goes on, or a
  /// failed one that starts again.
  started,

  /// It waits, runs or is saved already. Nothing changed.
  alreadyThere,

  /// The app may not save files: the person or the system said no. Nothing was
  /// queued.
  noPermission,

  /// The device has no room for it. Nothing was queued.
  noSpace,

  /// Anything else. Nothing was queued.
  failed,
}

/// The downloads, from [titleDownloadsProvider].
///
/// Nothing here throws: what goes wrong is an answer, or a state with its
/// problem. An order that comes too late, as a pause after the download has
/// ended, does nothing.
abstract interface class TitleDownloads {
  /// Every download of [item], the film or its episodes, by id. Empty when
  /// there is none.
  ///
  /// The ids are those of [item]'s own list as it is now. A list can change
  /// after a file was saved: with a second language in it, an episode's id gets
  /// its name too. So a saved file belongs to an entry when their ids are the
  /// same, or when the season, the number, the dub and the name all are. The
  /// second way is not for an entry whose number is only its place
  /// ([Episode.numberIsPlace]), nor for a file saved from such a one: in a list
  /// without numbers and names the newest is always the first, and would get
  /// the file of the one before. An entry without a number of its own gets the
  /// file that was saved with its address, its dub and its name: v2 counted a
  /// number for it, so the id is another.
  ///
  /// An [item] whose list isn't known (its `episodes` are null) gets every
  /// download of its address, each by the id it was saved with. So whether
  /// anything of a title is saved can be asked before its page has loaded.
  ///
  /// A finished one whose file is gone, as after it was deleted outside the
  /// app, is not among them. One whose folder can't be reached, because the
  /// card or the drive is out, still is; [copyOf] then gives null.
  ///
  /// The current answer comes on listen, so a page never flickers from "not
  /// downloaded" to "downloaded". After that a new map comes at most twice a
  /// second, and only when something changed. A state that didn't change is the
  /// same object in it, so a tick rebuilds one control.
  Stream<Map<DownloadId, DownloadState>> watchTitle(MultimediaItem item);

  /// Whether [link] can be saved, and its size when that is known. It may ask
  /// the site, so it can take a while: show the dialog first.
  ///
  /// Never throws. Ends at once when [scope] is cancelled, as a dialog that
  /// closes does; that answer is one that can't be downloaded.
  Future<DownloadCheck> check(StreamResult link, {required CallScope scope});

  /// The same of a [link] that nobody has picked yet, for a list of several. It
  /// opens nothing, not even for a site that wants a bot check passed
  /// ([DownloadCheck.wantsCheck]).
  ///
  /// Null when nothing can be said of it, or it isn't the time to ask: of a
  /// torrent, of a film that a debrid service would make for the asking
  /// (`isMadeWhenAsked`), while a download from its site runs, since some sites
  /// give one file at a time, and once [scope] is cancelled. Never throws.
  Future<DownloadCheck?> look(StreamResult link, {required CallScope scope});

  /// Asks the system for what it needs (notifications, storage), then puts
  /// [request] in the queue. [watchTitle] tells how it goes on.
  ///
  /// The same id never runs twice: a paused one goes on, a failed one starts
  /// again with this link, and so does a finished one whose file is gone.
  ///
  /// One without a link ([DownloadRequest.like]) is queued as any other, and
  /// finds its link shortly before its turn. If nobody has one, it fails alone,
  /// with [DownloadProblem.noLink].
  ///
  /// One whose [DownloadRequest.link] is a torrent waits while the person's
  /// debrid service fetches it: [DownloadPhase.waiting] with
  /// [DownloadProblem.debridFetches]. After a day in vain it has failed with
  /// that problem, and Retry gives it another one.
  Future<DownloadStart> start(DownloadRequest request);

  /// Pauses it. What has arrived is kept.
  Future<void> pause(DownloadId id);

  /// Goes on with a paused one.
  Future<void> resume(DownloadId id);

  /// Stops one that isn't finished, a failed one too, and removes what was
  /// saved of it. [watchTitle] no longer has it.
  Future<void> cancel(DownloadId id);

  /// Starts a failed one again, with the same link.
  ///
  /// After [DownloadProblem.linkExpired] that link is of no use: a new one is
  /// looked for where it came from, while the state is
  /// [DownloadPhase.waiting] with that problem. What has arrived is gone on
  /// with when the new link brings the same file. A page can also find one
  /// itself and call [start].
  Future<void> retry(DownloadId id);

  /// Deletes a finished one and its file. True when it is gone.
  ///
  /// With [entryOnly] its file stays where it is and only the entry goes: for
  /// one whose file the system won't give up, or whose card or drive is out.
  Future<bool> delete(DownloadId id, {bool entryOnly = false});

  /// What to play in place of a link: the saved copy of [item], or of its
  /// [episode]. Null when nothing is there, also when the file was removed
  /// outside the app or its folder can't be reached. Works with no network.
  Future<DownloadedCopy?> copyOf(MultimediaItem item, [Episode? episode]);

  /// The title behind [target] as its downloads kept it, for a page that can't load
  /// it. Null when nothing of it is saved, or what is saved can't be told, and for an
  /// AniList title, whose downloads are kept under another address.
  ///
  /// Its episodes are those that [watchTitle] calls finished, so one whose card or
  /// drive is out is among them. It asks what the device has and nothing else: no
  /// extension, no network.
  Future<SavedTitle?> savedTitle(TitleTarget target);
}

/// What [TitleDownloads.start] is to save. Its id is [DownloadId.of] of [item]
/// and [episode].
///
/// It has a [link], or it is to find one [like] another: exactly one of them.
@immutable
final class DownloadRequest {
  const DownloadRequest({
    required this.item,
    this.episode,
    this.link,
    this.like,
    this.bytes,
  }) : assert(
         (link == null) != (like == null),
         'a download has a link, or one to find its own by',
       );

  /// The title: the download is shown, found and played by it.
  final MultimediaItem item;

  /// The episode, or null for a film.
  final Episode? episode;

  /// The link to save, with the headers its site asks for. Or a torrent's
  /// magnet, once the person's debrid service has said that it fetches it, and
  /// not before: nothing is sent there that the person hasn't asked for.
  /// [TitleDownloads.check] says of every torrent that it can't be saved.
  final StreamResult? link;

  /// What its link is to be like, for one of several episodes at once: the link
  /// that the person picked for the first. The others find theirs when their
  /// turn is near, from the same source and never higher, since a link that is
  /// found now is dead by then. With a torrent here they may take one too.
  final StreamResult? like;

  /// Its size, when [TitleDownloads.check] found one.
  final int? bytes;
}

/// Whether a link can be saved: [TitleDownloads.check]'s answer.
@immutable
final class DownloadCheck {
  const DownloadCheck({
    this.problem,
    this.bytes,
    this.isSizeGuess = false,
    this.folder,
    this.hasLostFolder = false,
    this.wantsCheck = false,
  });

  /// Why it can't be saved, or null when it can. With
  /// [DownloadProblem.siteBusy] it can too: the site couldn't say anything of
  /// it now, and the download waits for its turn.
  final DownloadProblem? problem;

  /// Its size, or null when the site doesn't say.
  final int? bytes;

  /// Whether [bytes] is a guess, as a stream's is: say "about".
  final bool isSizeGuess;

  /// The folder it will go to, when the person chose one; null for the usual
  /// one.
  final String? folder;

  /// Whether it goes to the usual one since the app can't reach the one that the
  /// person chose, as on iOS after v2. Say so: this is true until the first
  /// download has begun.
  final bool hasLostFolder;

  /// Whether its site wants a bot check passed first, and more isn't known yet:
  /// only in the answer of [TitleDownloads.look].
  final bool wantsCheck;

  /// Whether it can be saved: when there is no [problem], or the site is only
  /// busy.
  bool get canDownload =>
      problem == null || problem == DownloadProblem.siteBusy;
}

/// A title as its downloads kept it ([TitleDownloads.savedTitle]).
///
/// `item` is the title as it was when something of it was saved last, under the
/// address that was asked for. It has the whole list that the title had then, since
/// the ids of its downloads go by that; one that never comes with a list, as TMDB's,
/// has none. `episodes` are the entries that are saved, in the title's order: none of
/// a film that lists nothing.
typedef SavedTitle = ({MultimediaItem item, List<Episode> episodes});

/// A saved film or episode, to play in place of a link.
///
/// Hand it to the player as the one link of `PlayerLaunch.preloadedStreams`,
/// with [path] as its address and with its [subtitles], and leave `videoUrl`
/// the address it would have without a copy. History then keeps its key, and
/// the player keeps the subtitles, which it drops for a bare file path.
@immutable
final class DownloadedCopy {
  const DownloadedCopy({
    required this.path,
    this.subtitles = const [],
    this.streamAddonUrl,
  });

  /// The file, on this device.
  final String path;

  /// The subtitles saved beside it. Empty when there are none.
  final List<SubtitleFile> subtitles;

  /// The Stremio add-on whose link was saved, which the player asks for the next
  /// episode; null for any other link's. An address can hold a person's own key:
  /// it goes into no log, no error and no `toString`.
  final String? streamAddonUrl;
}

/// The app's downloads, or null while there are none to offer: a screen then
/// shows no download control.
///
/// The lane `library` binds the real ones with an override among
/// `appOverrides` (`lib/app/bootstrap/bootstrap.dart`), where the app gives
/// `lib/common` what it asks for. Until then this gives null.
///
/// A test gives its own:
/// `titleDownloadsProvider.overrideWithValue(FakeTitleDownloads())`
/// (`test/support/fake_title_downloads.dart`).
@Riverpod(keepAlive: true)
TitleDownloads? titleDownloads(Ref ref) => null;

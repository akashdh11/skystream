/// What a person can do to the player.
library;

import 'dart:async';

import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo, VideoFit;

import '../domain/side_car_subtitles.dart' show SideCarTrack;
import '../domain/torrent_files.dart' show TorrentFile;
import 'player_session.dart';
import 'player_track_actions.dart';

/// The commands of a [PlayerSession], for whoever draws a button: all that a
/// viewer can ask for, and nothing of what the session does about it.
///
/// It keeps nothing itself, so two of them for one session are one.
class PlayerController implements PlayerTrackActions {
  const PlayerController(this._session);

  final PlayerSession _session;

  // Playing, and the place in what plays.

  void play() => _session.play();

  void pause() => _session.pause();

  void togglePlay() => _session.togglePlay();

  /// Goes to [place], and says whether the film does.
  Future<bool> jumpTo(Duration place) => _session.jumpTo(place);

  /// Moves by [delta], and stops at both ends.
  void seekRelative(Duration delta) => _session.seekRelative(delta);

  /// To [fraction] of the stretch a live stream lets a viewer seek in.
  void seekInLiveWindow(double fraction) => _session.seekInLiveWindow(fraction);

  /// Back to the live edge.
  void goLive() => _session.goLive();

  // What plays.

  /// Looks for something to play again, from the failed screen.
  void retry() => _session.retry();

  /// Opens the sign-in of the Wi-Fi.
  void signIn() => unawaited(_session.signIn());

  /// Plays from the beginning what has ended.
  void startOver() => _session.startOver();

  /// The bars' Next, and the ended card's.
  void next() => _session.next();
  void nextFromEnded() => _session.nextFromEnded();

  void previous() => unawaited(_session.previous());

  void pickEpisode(Episode episode) => unawaited(_session.pickEpisode(episode));

  /// Another file of the torrent that plays.
  void pickTorrentFile(TorrentFile file) =>
      unawaited(_session.pickTorrentFile(file));

  /// Another source. [onTrial] puts the one that plays now back when the pick
  /// won't play; there is none to put back on the failed screen.
  void pickSource(int index, {required bool onTrial}) =>
      _session.pickSource(index, onTrial: onTrial);

  /// A source, from the start-up view's list.
  void pickFromStartup(int index) => _session.pickFromStartup(index);

  /// The source in [row] once more, now that there may be a new link for it.
  void renewLink(int row) => _session.renewLink(row);

  /// Somebody with a remote is choosing there: no other source is tried until
  /// they have.
  void holdStartup() => _session.holdStartup();

  /// A height out of the Quality tab, or null for Auto.
  void pickQuality(int? height) => _session.pickQuality(height);

  // The cards over the picture.

  /// The up-next card's two answers, and the card itself ahead of its time,
  /// for a viewer who skips the credits.
  void acceptUpNext() => _session.acceptUpNext();
  void declineUpNext() => _session.declineUpNext();
  void offerUpNextNow() => _session.offerUpNextNow();

  /// The resume hint's two answers, and the one to the offer that comes in its
  /// place.
  void startOverFromHint() => _session.startOverFromHint();
  void goOnFromOtherPlace() => _session.goOnFromOtherPlace();
  void dismissResumeHint() => _session.dismissResumeHint();

  // The side panel.

  /// The viewer is about to choose tracks: from here on no rule of the app's
  /// chooses for them.
  void panelOpened() => _session.tracks.panelOpened();

  @override
  Future<void> selectAudio(TrackInfo track) =>
      _session.trackActions.selectAudio(track);

  @override
  Future<void> selectSubtitle(TrackInfo track) =>
      _session.trackActions.selectSubtitle(track);

  @override
  Future<void> disableSubtitles() => _session.trackActions.disableSubtitles();

  @override
  Future<bool> selectSideCar(SideCarTrack track) =>
      _session.trackActions.selectSideCar(track);

  @override
  Future<bool> addSubtitleFile(Uri file, {String? label, String? language}) =>
      _session.trackActions.addSubtitleFile(
        file,
        label: label,
        language: language,
      );

  @override
  void subtitleFileLost() => _session.trackActions.subtitleFileLost();

  @override
  Future<void> setAudioDelay(Duration delay) =>
      _session.trackActions.setAudioDelay(delay);

  @override
  Future<void> setSubtitleDelay(Duration delay) =>
      _session.trackActions.setSubtitleDelay(delay);

  // The picture and the device around it.

  /// Scales the video another way.
  void setFit(VideoFit fit) => _session.setFit(fit);

  void enterPip() => unawaited(_session.enterPip());

  /// Takes the picture back from a small window beside the app. Null: no engine
  /// can. The port has no call for it yet (NP-08 Task 9), and that window has a
  /// button of its own for it.
  void Function()? get leavePip => null;

  /// Asks a desktop's window to go in or out of full screen. What comes of it
  /// is in the view state, as the window says it.
  void toggleFullscreen() => _session.toggleFullscreen();

  /// Turns the device the other way, for the rest of this video.
  void flipOrientation() => _session.flipOrientation();

  /// Gives the device back as the rest of the app wants it. Before the player's
  /// page goes, so that it happens with the page's way out and not after it.
  void handBack() => _session.handBack();
}

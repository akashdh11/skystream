/// What the viewer does to the sound and the subtitles.
library;

import 'dart:async' show unawaited;

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show ValueChanged, VoidCallback;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../domain/side_car_subtitles.dart';
import 'playback_notifier.dart';

/// Every choice a list of tracks offers.
///
/// Choosing a track fails where the engine refuses it, and the list it came
/// from is out of date then.
abstract interface class PlayerTrackActions {
  /// Puts [track] on. It has to say its language where anything tells it
  /// (`withTrackLanguage`): by that it is found again in another source.
  Future<void> selectAudio(TrackInfo track);

  /// Puts a subtitle of the video itself on, in place of a file.
  Future<void> selectSubtitle(TrackInfo track);

  /// No subtitle, neither the video's nor a file's.
  Future<void> disableSubtitles();

  /// Puts on a file that the app draws, at once, filling in as it arrives.
  /// False when it can't be read.
  Future<bool> selectSideCar(SideCarTrack track);

  /// Adds a file from this device and puts it on. False when it can't be used.
  Future<bool> addSubtitleFile(Uri file, {String? label, String? language});

  /// Tells the viewer that the file they picked can't be used.
  void subtitleFileLost();

  Future<void> setAudioDelay(Duration delay);
  Future<void> setSubtitleDelay(Duration delay);
}

/// Hears that the engine has taken a file of the viewer's: the track it lists it
/// as, where it does, and whether that is still the last thing they picked.
typedef FileAdded = void Function(
  ExternalSubtitle file, {
  required TrackInfo? track,
  required bool isPicked,
});

/// The choices, made on the engine and on the files that the app draws.
class EngineTrackActions implements PlayerTrackActions {
  EngineTrackActions(
    this._playback, {
    SideCarSubtitles? sideCars,
    ValueChanged<TrackInfo>? onAudioPicked,
    ValueChanged<TrackInfo>? onSubtitlePicked,
    ValueChanged<SideCarTrack?>? onSubtitleFilePicked,
    VoidCallback? onSubtitleFileLost,
    VoidCallback? onSubtitlesOff,
    FileAdded Function()? onAddingFile,
    ValueChanged<Duration>? onAudioDelay,
  }) : _sideCars = sideCars,
       _onAudioPicked = onAudioPicked,
       _onSubtitlePicked = onSubtitlePicked,
       _onSubtitleFilePicked = onSubtitleFilePicked,
       _onSubtitleFileLost = onSubtitleFileLost,
       _onSubtitlesOff = onSubtitlesOff,
       _onAddingFile = onAddingFile,
       _onAudioDelay = onAudioDelay;

  final PlaybackNotifier _playback;

  /// Null where nothing draws them. The engine gets the viewer's files then, as
  /// one does that reads files itself ([PlaybackNotifier.appDrawsFiles]).
  final SideCarSubtitles? _sideCars;

  /// Hear of what the viewer picks, which outranks every rule that chooses.
  final ValueChanged<TrackInfo>? _onAudioPicked;
  final ValueChanged<TrackInfo>? _onSubtitlePicked;

  /// With the file that the app draws, or null for one that the engine gets.
  final ValueChanged<SideCarTrack?>? _onSubtitleFilePicked;
  final VoidCallback? _onSubtitlesOff;

  /// Hears that a file the viewer picked can't be read.
  final VoidCallback? _onSubtitleFileLost;

  /// Counts the subtitles picked, "none" included: nobody waits any more for the
  /// one before the last.
  int _picks = 0;

  /// Asked before the engine gets a file; the answer hears of the file once the
  /// engine has taken it. The engine forgets it with the next open.
  final FileAdded Function()? _onAddingFile;

  /// Hears of the delay the viewer gives the sound.
  final ValueChanged<Duration>? _onAudioDelay;

  static const _noText = TrackRef.off(TrackType.text);

  @override
  Future<void> selectAudio(TrackInfo track) async {
    // Told before the engine is asked, or a rule that is already past its last
    // check would send its own track after this one and win. A pick that the
    // engine refuses is told all the same: it is what the viewer wants.
    _onAudioPicked?.call(track);
    await _playback.engine.selectTrack(track.ref);
  }

  @override
  Future<void> selectSubtitle(TrackInfo track) async {
    _picks++;
    _onSubtitlePicked?.call(track);
    await _sideCars?.select(null);
    await _playback.engine.selectTrack(track.ref);
  }

  @override
  Future<void> disableSubtitles() async {
    _picks++;
    _onSubtitlesOff?.call();
    await _sideCars?.select(null);
    await _playback.engine.selectTrack(_noText);
  }

  @override
  Future<bool> selectSideCar(SideCarTrack track) async {
    final pick = ++_picks;
    final shown = await _show(track);
    if (!shown &&
        pick == _picks &&
        _sideCars?.statusOf(track) == SideCarStatus.failed) {
      subtitleFileLost();
    }
    return shown;
  }

  @override
  void subtitleFileLost() => _onSubtitleFileLost?.call();

  Future<bool> _show(SideCarTrack track) async {
    final files = _sideCars;
    if (files == null) return false;
    _onSubtitleFilePicked?.call(track);
    final shown = files.select(track, from: _playback.value.position);
    try {
      await _playback.engine.selectTrack(_noText);
    } on Exception catch (_) {
      // The engine's own subtitle is kept off under a file anyway. Asking now
      // only saves the wait for its next report.
    }
    // One that left the list went to the engine, which reads more kinds.
    return await shown || !files.tracks.contains(track);
  }

  @override
  Future<bool> addSubtitleFile(
    Uri file, {
    String? label,
    String? language,
  }) async {
    final pick = ++_picks;
    final files = _sideCars;
    if (files == null || !_playback.appDrawsFiles) {
      final subtitle = ExternalSubtitle(
        uri: file,
        label: label,
        language: language,
      );
      final keep = _onAddingFile?.call();
      final engine = _playback.engine;
      final before = {for (final track in engine.tracks) track.ref};
      // A playlist that the app still gathers would take this one's place.
      final gathered = files?.active;
      await files?.select(null);
      // It is on once it was taken.
      final taken = await engine.addSubtitle(subtitle);
      if (taken) {
        final isPicked = pick == _picks;
        // But for one that was there already: that stays on or off.
        final added = engine.tracks.firstWhereOrNull(
          (track) => _isFile(track) && !before.contains(track.ref),
        );
        final there =
            added ??
            engine.tracks.lastWhereOrNull(
              (track) => _isFile(track) && track.label == label,
            );
        if (isPicked && added == null && there != null && !there.selected) {
          await engine.selectTrack(there.ref);
        }
        if (isPicked) _onSubtitleFilePicked?.call(null);
        keep?.call(subtitle, track: there, isPicked: isPicked);
      } else if (gathered != null && pick == _picks) {
        // It may have reached the engine meanwhile.
        final joined = engine.tracks.firstWhereOrNull(
          (track) =>
              track.ref.type == TrackType.text && !before.contains(track.ref),
        );
        joined == null
            ? unawaited(files?.select(gathered, from: _playback.value.position))
            : await engine.selectTrack(joined.ref);
      }
      return taken;
    }
    return _show(files.addViewerTrack(file, label: label, language: language));
  }

  static bool _isFile(TrackInfo track) =>
      track.ref.type == TrackType.text &&
      track.flags.contains(TrackFlag.external);

  @override
  Future<void> setAudioDelay(Duration delay) {
    _onAudioDelay?.call(delay);
    return _playback.setDelays(audio: delay);
  }

  @override
  Future<void> setSubtitleDelay(Duration delay) =>
      _playback.setDelays(subtitles: delay);
}

import 'capabilities.dart';
import 'options.dart';
import 'tracks.dart';

/// Rule 7 of the port, for engines to call first in each method: every check
/// throws [UnsupportedError] when the engine lacks what the call needs.
extension CapabilityGuards on EngineCapabilities {
  void checkScrubbing(bool active) =>
      _need(!active || scrubbing, 'setScrubbing(true)');

  void checkFrameStep() => _need(frameStep, 'frameStep');

  void checkLiveEdgeSeek() => _need(liveEdgeSeek, 'seekToLiveEdge');

  void checkRate(double rate) => _need(
    rate == 1.0 || (rate >= minRate && rate <= maxRate),
    'setRate($rate)',
  );

  void checkVolume(double volume) =>
      _need(volume <= 1.0 || volume <= maxVolume, 'setVolume($volume)');

  void checkSecondarySubtitle(TrackRef? track) =>
      _need(track == null || secondarySubtitles, 'selectSecondarySubtitle');

  void checkAddSubtitle() => _need(externalSubtitles, 'addSubtitle');

  void checkSubtitleEncoding() =>
      _need(subtitleEncoding, 'setSubtitleEncoding');

  void checkDelays({required Duration audio, required Duration subtitles}) {
    _need(audio == Duration.zero || audioDelay, 'setDelays(audio: $audio)');
    _need(
      subtitles == Duration.zero || subtitleDelay,
      'setDelays(subtitles: $subtitles)',
    );
  }

  void checkVideoFit(VideoFit fit) =>
      _need(videoFits.contains(fit), 'setVideoFit(${fit.name})');

  void checkVideoTransform({
    required double scale,
    required double panX,
    required double panY,
  }) => _need(
    videoTransform || (scale == 1 && panX == 0 && panY == 0),
    'setVideoTransform',
  );

  void checkPictureInPicture() => _need(pip, 'enterPictureInPicture');

  void checkAutoPip(bool enabled) => _need(!enabled || pip, 'setAutoPip(true)');

  void checkBackgroundPlayback(bool enabled) =>
      _need(!enabled || backgroundAudio, 'setBackgroundPlayback(true)');

  void checkStats() => _need(stats, 'stats');

  void _need(bool met, String call) {
    if (!met) throw UnsupportedError('$call: the $name engine has no support');
  }
}

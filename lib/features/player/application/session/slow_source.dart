part of '../player_session.dart';

/// The record's word for an open of another source because the one before came too
/// slowly.
const String _kTooSlow = 'too-slow';

/// A film that went on in another source by itself, because [from] came too
/// slowly.
final class _SlowChange {
  _SlowChange({required this.to, required this.from, required this.lines});

  /// The row it went on in.
  final int to;

  final StreamResult from;

  /// How tall the picture was, or null where nobody knows.
  final int? lines;

  /// Whether the viewer has been told.
  bool said = false;
}

/// A source that can't give what the film needs: it goes on in another one, or
/// the viewer hears where the others are. [SlowSourceWatch] says when, and
/// [SlowSourcePolicy] what.
extension _SlowSource on PlayerSession {
  /// How often the engine is asked for its figures, once the film has waited.
  static const Duration _asksEvery = Duration(seconds: 2);

  /// With this much ahead an engine may have all that it can hold, and what comes
  /// says nothing of the line.
  static const Duration _enough = Duration(seconds: 10);

  /// One look at the film, every [_SlowHost._step] while it plays or waits for
  /// more. [runsDry] is what [SlowLoadWatch] says.
  void _mindSlowSource(PlaybackValue value, {required bool runsDry}) {
    if (!_sawFrames ||
        _isLive ||
        !_foreground ||
        // A small window has no room to say anything.
        _inPip ||
        // It may yet go back to the source before.
        _policy.onTrial) {
      return _slowWatch.interrupted();
    }
    final rung = _rungOf(value);
    if (rung != null && rung != _slowRung) {
      // Each quality is judged by itself, as each source is: what the film waited
      // for in a larger one says nothing of the smallest.
      if (_slowRung != null) _slowWatch.startOver();
      _slowRung = rung;
    }
    if (_slowWatch.hasWaited) unawaited(_askForFigures());
    // Zero is what an engine says that doesn't know.
    final buffered = value.buffered ?? Duration.zero;
    final reach = buffered > value.position ? buffered : value.position;
    final isSlow = _slowWatch.reported(
      since: _SlowHost._step,
      asked: (
        playback.seekRequests,
        playback.pauseRequests,
        value.activeAudioId,
        _qualityPick,
      ),
      paused: value.paused,
      waits: value.stalled,
      // Hurried on, a film runs dry on a line that is good enough for it.
      runsDry: runsDry && value.rate <= 1,
      reach: reach,
      loads: reach - value.position < _enough,
      lineBits: _lineFigures?.line,
      filmBits: _lineFigures?.film,
    );
    if (isSlow) _leaveSlowSource(value);
  }

  /// The quality that shows, of those that the open stream lists, or null where
  /// it lists only one or nobody knows. By the heights of that list, in which a
  /// wide film's are lower than its name says.
  int? _rungOf(PlaybackValue value) =>
      _hasQualities && _qualityLadder.length > 1
      ? nearestLadderHeight(value.videoSize?.height, _qualityLadder)
      : null;

  /// What the engine tells of the line and of the film, by the names that all of
  /// them use.
  Future<void> _askForFigures() async {
    final now = clock.now();
    final last = _figuresAskedAt;
    if (!engine.capabilities.stats ||
        (last != null && now.difference(last).abs() < _asksEvery)) {
      return;
    }
    _figuresAskedAt = now;
    // What was told a while ago is no look before this one.
    if (last == null || now.difference(last) > _asksEvery * 3) {
      _reads.startOver();
    }
    final generation = _generation;
    final Map<String, String> told;
    try {
      told = (await engine.stats()).extra;
    } on Object {
      return;
    }
    if (_disposed || generation != _generation) return;
    final bytes = int.tryParse(told['networkBytesPerSecond'] ?? '');
    final film = int.tryParse(told['filmBitsPerSecond'] ?? '');
    if (_reads.comesIn(bytesPerSecond: bytes, filmBitsPerSecond: film)) {
      _bytesArrivedAt = _attemptAge;
      // Where the film is loaded, and stands, it is on its way nowhere.
      final PlaybackValue(:buffered, :position) = playback.value;
      final ahead = (buffered ?? Duration.zero) - position;
      if (ahead < _kIsLoaded) _cameInAt = _attemptAge;
    }
    if (!_sawFrames) return;
    _lineFigures = bytes == null || film == null || film <= 0
        ? null
        : (line: bytes * 8, film: film);
  }

  void _leaveSlowSource(PlaybackValue value) {
    final streams = _resolved?.streams;
    final source = _lastOpen?.source;
    if (streams == null ||
        _asksBefore ||
        // Its server may be one that slows each connection. That is found out
        // first, for it costs nobody the picture.
        (source is RemoteSource && _read(slowHostsProvider).isAsked(source))) {
      return;
    }
    final from = _attemptIndex;
    final rows = _slowRows(streams, value);
    final hasLadder = _hasQualities && _qualityLadder.length > 1;
    // A quality that was picked in a stream holds for the next one too, and says
    // nothing of a file, or of a stream that has only one.
    final isQualityPicked = _qualityPick != null && hasLadder;
    final rung = _rungOf(value);
    final hasLower =
        hasLadder &&
        (rung == null
            ? isLighter(_qualityLadder.last, than: rows[from].lines ?? 0)
            : rung > _qualityLadder.last);
    final step = _slowPolicy.next(
      source: from,
      rows: rows,
      changesByItself: !isQualityPicked && _isAdaptive,
      isAtLowest: rung != null && !hasLower,
      isPicked: _pickedRows.contains(from) || isQualityPicked,
      hasLower: hasLower,
      lineBits: _slowWatch.lineBits,
    );
    if (step case SlowSourceChanges(:final to)
        when !_probes.containsKey(to) && !isUncheckableSource(streams[to])) {
      // It comes back here at the next look that finds the film waiting.
      return unawaited(_askBefore(to, streams[to]));
    }
    // It has its answer, and what the film waits from now on is another matter.
    _slowWatch.startOver();
    switch (step) {
      case SlowSourceStays():
        break;
      case SlowSourceOffers():
        _notify(
          SlowSourceNotice(
            hasLower ? PlayerPanelTab.quality : PlayerPanelTab.sources,
          ),
        );
      case final SlowSourceChanges change:
        final to = change.to;
        _slowPolicy.went(change);
        talker.warning('Playback: the source comes too slowly, on to another');
        _log.waitEnd();
        _slowChange = _SlowChange(
          to: to,
          from: streams[from],
          lines: rows[from].lines,
        );
        unawaited(
          _openAttempt(
            to,
            startAt: _reopenTarget(to),
            reason: _kTooSlow,
            // As with a pick of the viewer's: the one before did play.
            revertTo: from,
            keepPicture: true,
            notice: const ReconnectingNotice(),
          ),
        );
    }
  }

  /// Asks the server of row [index], of which nobody knows anything yet, while the
  /// film stays where it is: a dead link must cost it neither its picture nor one
  /// of its changes. The race has only checked the first few.
  Future<void> _askBefore(int index, StreamResult stream) async {
    final generation = _resolveGeneration;
    _asksBefore = true;
    _onProbe(generation, index, ProbeOutcome.trying);
    var outcome = ProbeOutcome.unhealthy;
    try {
      final result = await checkSource(
        stream,
        headAfterError: true,
        known: _read(knownServersProvider),
      );
      outcome = result.outcome;
      // That is no "no": it may allow one connection, and the film has it.
      if (result.kind == CheckClass.busy && generation == _resolveGeneration) {
        _busyRows.add(index);
      }
    } on Object {
      // Nobody is there.
    }
    _asksBefore = false;
    _onProbe(generation, index, outcome);
  }

  /// Whether the engine goes to a lower quality of what is open by itself. One
  /// that doesn't list them may.
  bool get _isAdaptive {
    final can = engine.capabilities;
    if (!_hasQualities || !can.adaptiveBitrate) return false;
    if (can.videoSelection == VideoSelection.none) return true;
    // Held to one of them, it stays there ([_heldTo]).
    if (can.videoSelection == VideoSelection.pin && !_videoAsked.isAuto) {
      return false;
    }
    final videos = engine.tracks.where(
      (track) => track.ref.type == TrackType.video,
    );
    return videos.length > 1;
  }

  /// The film's sources as [SlowSourcePolicy] looks at them.
  List<SlowSourceRow> _slowRows(
    List<StreamResult> streams,
    PlaybackValue value,
  ) {
    final seconds = value.duration.inSeconds;
    return [
      for (final (index, stream) in streams.indexed)
        SlowSourceRow(
          lines:
              (index == _attemptIndex
                  ? linesOfPicture(value.videoSize)
                  : null) ??
              linesOfSource(stream),
          host: switch (Uri.tryParse(stream.url)) {
            final address? => SlowHosts.serverBehind(address),
            null => '',
          },
          needs: switch (probedSizeOf(stream.url) ??
              sourceFactsOf(stream).bytes) {
            final bytes? when seconds > 0 => bytes * 8 ~/ seconds,
            _ => null,
          },
          usable: _keepsPlace(index),
          speaksAlike: keepsLanguage(stream, now: streams[_attemptIndex]),
          isTorrent: index == _attemptIndex
              ? _attemptIsTorrent
              : isTorrentSource(stream) || torrent.pickedAt(stream.url) != null,
          isStream: switch (Uri.tryParse(stream.url)) {
            final address? =>
              mediaTypeOf(declared: stream.mediaType, uri: address) !=
                  MediaType.progressive,
            null => false,
          },
        ),
    ];
  }

  /// Whether the film can go on in row [index], by all that is known of it.
  bool _keepsPlace(int index) =>
      !_failedRows.contains(index) &&
      !_deferred.contains(index) &&
      !_refusesPlace.contains(index) &&
      !_fromStart.contains(index) &&
      !_breaksAtPlace.containsKey(index) &&
      (_busyRows.contains(index) ||
          switch (_probes[index]) {
            null || ProbeOutcome.healthy => true,
            _ => false,
          });

  /// The first picture of an open is up. Where the film has changed its source by
  /// itself, that is said now, for only now it is so.
  void _saySlowChange() {
    final change = _slowChange;
    final now = _resolved?.streams.elementAtOrNull(_attemptIndex);
    if (change == null || change.said || now == null) return;
    change.said = true;
    final before = change.lines;
    final lines =
        linesOfPicture(playback.value.videoSize) ?? linesOfSource(now);
    _notify(
      lines != null && before != null && isLighter(lines, than: before)
          ? SlowQualityNotice(lines, tooMuch: before)
          : SlowSourceChangedNotice(now, before: change.from),
    );
  }

  /// Row [index] opens, [reason] is the record's.
  void _judgeAnew(int index, String reason) {
    if (index == _attemptIndex && reason != _kOverSeveral) {
      // The same once more: the waits so far were its own.
      _slowWatch.interrupted();
    } else {
      _slowWatch.startOver();
      _slowRung = null;
      _lineFigures = null;
    }
    if (_slowChange?.to != index) _slowChange = null;
  }

  /// Another film, or its links anew.
  void _forgetSlowSources() {
    _slowWatch.startOver();
    _slowPolicy.startOver();
    _slowChange = null;
    _slowRung = null;
    _lineFigures = null;
    _pickedRows.clear();
    _busyRows.clear();
  }
}

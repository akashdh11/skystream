part of '../player_session.dart';

/// What somebody chooses before there is a picture: a link, while the player
/// would try one after the other, and a video of a torrent.
extension PlayerSessionChoosing on PlayerSession {
  // ------------------------------------------------------------------- a link

  /// Somebody with a remote chooses among the links: none is opened by itself
  /// until they have picked one. What is opening goes on, and plays once it has
  /// a picture: that is what they came for.
  void holdStartup() {
    if (_disposed || pictureUp || _stage == PlayerStage.failed) return;
    // Whoever moves in the list isn't holding OK down.
    _pickCooldown?.cancel();
    _choosing ??= Completer<void>();
  }

  void _endChoosing() {
    final choosing = _choosing;
    _choosing = null;
    choosing?.complete();
  }

  /// The link that was being opened has failed while somebody is choosing: what
  /// comes next is theirs to say, and until then nothing is tried.
  void _rest() {
    // What is still on its way there belongs to nobody.
    _generation++;
    _dropLinkAsk();
    question.leave();
    _firstFrame = null;
    _parked = false;
    _attemptIsTorrent = false;
    _handedToEngine = false;
    unawaited(engine.stop());
    // Its row says it.
    _setFailReason(null);
    _setStatus(null);
    _rests = true;
    _setKeptPicture(false);
    _setSawFrames(false);
    // Nothing plays here: the display may sleep. A pick wakes it again.
    unawaited(system.keepScreenOn(false));
    _changed();
    _publishPanelData();
  }

  // -------------------------------------------------------- a video of a torrent

  /// The server's number of the video that the torrent plays or opens, whoever
  /// said that it is to be this one.
  int? get _playingFile =>
      _pickedFile?.index ?? (_attemptIsTorrent ? _openedFile : null);

  /// Says which of the [videos] of [torrent] is to play, in the open of
  /// [generation]. The viewer is asked where the videos don't tell.
  Future<int?> _chooseVideo(
    List<TorrentEntry> videos, {
    required StreamResult torrent,
    required int generation,
  }) async {
    bool gone() => _disposed || generation != _generation;
    // Before it asks: this would end the question of the open that is there now.
    if (gone()) return null;
    final episode = currentEpisode;
    final answer = question.ask(
      [for (final video in videos) TorrentFile.of(video)],
      link: torrent.url,
      episode: episode,
    );
    final asked = question.value.isNotEmpty;
    if (asked) {
      // However long somebody thinks about it, the torrent isn't late.
      _firstFrame = null;
      // They are asked in the app's window, and what played before doesn't go on
      // behind it.
      unawaited(engine.stop());
      _takeFilmAway();
      // Nobody may be there to answer: the display may sleep meanwhile.
      unawaited(system.keepScreenOn(false));
    }
    final file = await answer;
    if (file == null || gone()) return null;
    if (asked) {
      // Whoever was choosing a link has chosen this one: if it fails, the next
      // one is tried.
      _endChoosing();
      unawaited(system.keepScreenOn(_opensPlaying));
      if (_episodeOf(file) case final other? when other != episode) {
        unawaited(_goOnWith(other, file, torrent));
        return null;
      }
      question.keep(file, link: torrent.url, episode: episode);
      _watchFirstFrame(generation, torrent: true);
    }
    return file.index;
  }

  /// The episode that [file] is by its name. Null where that names none, or none
  /// of this title.
  Episode? _episodeOf(TorrentFile file) {
    final current = currentEpisode;
    if (current == null) return null;
    return episodeOfFile(
      file,
      // Of two entries for one episode the one that plays.
      [current, ...effectiveEpisodes(_args.item, current)],
      season: current.season,
    );
  }

  /// Switches playback to another file inside the season-pack torrent.
  ///
  /// One that is an episode by its name counts as that: its place, what was
  /// watched and what follows are the episode's. The file that the torrent opened
  /// with is the title too, whatever it is called, and so is a film's other size.
  /// Any other is something beside the title, and has a place of its own.
  Future<void> pickTorrentFile(TorrentFile picked) async {
    final at = _torrentAt;
    if (at == null || _resolved == null || _disposed || _handedBack) return;
    if (picked.index == _playingFile) return;
    final current = currentEpisode;
    final episode = _episodeOf(picked);
    if (episode != null && episode != current) {
      if (!_mayGoOnTo(episode)) return;
      return _goOnWith(episode, picked, at.torrent);
    }
    if (episode == null && !_isTitle(picked, at.file)) {
      return _playBeside(picked, row: at.row);
    }
    // The same from another file, where the viewer is in it.
    question.keep(picked, link: at.torrent.url, episode: current);
    _putInRow(at.row, at.torrent);
    _publishPanelData();
    _changed();
    await _openAttempt(
      at.row,
      startAt: history.placeIn(at.torrent.url),
      reason: 'pick',
    );
  }

  /// Whether [picked], which names no episode, is the title all the same:
  /// [opened] is the number of the file that was the title in this torrent.
  bool _isTitle(TorrentFile picked, int? opened) {
    if (picked.index == opened) return true;
    if (opened == null || currentEpisode != null) return false;
    final film = torrentFilesOf(torrent.status)
        .firstWhereOrNull((file) => file.index == opened);
    return film != null && isSameFilm(film, picked);
  }

  /// [file] of [torrent] is [next], and the viewer goes on with it. The other
  /// links there are belong to the episode before: only the torrent stays.
  Future<void> _goOnWith(
    Episode next,
    TorrentFile file,
    StreamResult torrent,
  ) async {
    question.keep(file, link: torrent.url, episode: next);
    _advances++;
    try {
      history.finish(goesOn: true);
      await _startEpisode(next, links: [torrent]);
    } finally {
      _advances--;
    }
  }

  /// Plays [picked], which isn't the title, in the torrent's own [row]: so the
  /// failover list stays a list of sources. It starts at zero: a different file
  /// is different media.
  Future<void> _playBeside(TorrentFile picked, {required int row}) async {
    final url = await _read(torrentServiceProvider)
        .getStreamUrlForFileIndex(picked.index);
    final resolved = _resolved;
    if (_disposed || resolved == null || row >= resolved.streams.length) return;
    if (url == null) {
      _notify(const TorrentFileNotReadyNotice());
      return;
    }
    // Still the same source, which the next episode's is chosen by. Only its
    // subtitles were for the file before.
    _putInRow(
      row,
      resolved.streams[row].copyWith(
        url: url,
        source: 'Torrent (${picked.name})',
        subtitles: const [],
      ),
    );
    torrent.picked(picked, url: url);
    _publishPanelData();
    _changed();
    history.filePicked(url);
    await _openAttempt(row, startAt: Duration.zero, reason: 'pick');
  }

  /// [link] is what row [row] plays from now on. A deliberate switch, not a
  /// failure: the walk that led here is over.
  void _putInRow(int row, StreamResult link) {
    final resolved = _resolved!;
    final streams = [...resolved.streams]..[row] = link;
    // Where the file before broke says nothing about this one.
    _breaksAtPlace.remove(row);
    _beganAnew.remove(row);
    _resolved = ResolvedPlayback(
      streams: streams,
      index: row,
      qualityFilteredFallback: resolved.qualityFilteredFallback,
      askedAhead: resolved.askedAhead,
    );
    _policy
      ..candidatesChanged(_recoveryCandidates(streams))
      ..reset();
  }

  // ------------------------------------------------------------ another player

  /// Whether [link] is the copy of what plays that is saved on this device, and
  /// not a path that an extension gave.
  Future<bool> isSavedCopy(StreamResult link) async {
    final copy = await _savedCopyOf(currentEpisode);
    if (copy == null) return false;
    return link.url == (copy.links?.firstOrNull?.url ?? copy.videoUrl);
  }
}

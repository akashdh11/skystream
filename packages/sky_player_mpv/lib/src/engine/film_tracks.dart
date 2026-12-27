import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'call_queue.dart';
import 'film_quality.dart';
import 'mpv_cache_state.dart';
import 'mpv_state.dart';
import 'mpv_subtitles.dart';
import 'mpv_tracks.dart';
import 'mpv_values.dart';
import 'running_mpv.dart';
import 'subtitle_fetch.dart';
import 'track_picker.dart';

/// The tracks of one film: what there is, and what of it plays.
///
/// It lives as long as the film's `open`, and keeps in the port's words what the
/// viewer picked. mpv's own numbers count for one file only: a film that is
/// opened again gets its picks and its external subtitles back with [take].
///
/// All that mpv is asked for goes out in a turn, and goes by a `track-list` that
/// was read in that turn. What mpv tells by itself comes later, and is only for
/// showing.
final class FilmTracks {
  FilmTracks({
    required List<ExternalSubtitle> subtitles,
    required this._preferences,
    required this._state,
    required this._values,
    required this._quality,
    required this._encoding,
    required this._inTurn,
    required this._onChanged,
    required this._onReadAgain,
    required this._onFarOff,
  }) {
    for (final subtitle in subtitles) {
      _externals.add(_External(++_lastNumber, subtitle));
    }
  }

  /// What to play where the viewer has picked nothing.
  final TrackPreferences _preferences;
  final MpvState _state;
  final MpvValues _values;

  /// Picks among several qualities of one picture.
  final FilmQuality _quality;

  /// The encoding the viewer wants external subtitles to be read with.
  final String? Function() _encoding;

  /// Has something done when it is this film's turn.
  final Future<void> Function(Future<void> Function(Turn turn) work) _inTurn;

  /// Is called when [look] may have something new to say.
  final void Function() _onChanged;

  /// Is called when mpv is to read the film once more from where it is, for
  /// another track of its own, and again when it has been told all: what it has
  /// loaded is gone then.
  final Future<void> Function(Turn turn) _onReadAgain;

  /// Is called when a track begins only where the loaded part of the film ends.
  /// Gets where the film is, in seconds of mpv's time.
  final void Function(double time) _onFarOff;

  // What stays when the film is opened again.

  /// What the viewer picked, by type. The second subtitle is no pick of its own
  /// in the port, but in [_second].
  ///
  /// A pick is noted before mpv is asked for anything: when the film is opened
  /// again meanwhile, that ends the turn, and the pick has to play all the same.
  final Map<TrackType, TrackRef> _picks = {};
  TrackRef? _second;

  /// The source's subtitles, then those that were added and that mpv could read.
  final List<_External> _externals = [];
  int _lastNumber = 0;

  /// The `gamma` of each picture that has played, by its `vid`.
  final Map<int, String> _gammas = {};

  /// The external subtitles on their way to be the first or the second one.
  _Coming? _comingFirst;
  _Coming? _comingSecond;
  final Set<_Coming> _underWay = {};
  bool _isClosed = false;

  // What is so in the file that is open.

  RunningMpv? _mpv;
  MpvTracks _tracks = MpvTracks.read(null);

  /// Ends when [take] is through with that file, or when all is over.
  Completer<void> _ready = Completer();
  bool _areReferencesClosed = false;

  /// The numbers of the subtitles that mpv has a newer copy of. They go once that
  /// one shows, so that no line blinks.
  final List<Object> _outdated = [];

  // What shows.

  /// Whether a turn is at it. What mpv tells meanwhile isn't for the viewer.
  bool _isBusy = false;

  /// What [look] said last. Null when it has to work that out anew, because
  /// something in here has changed or for what mpv told of these two.
  List<TrackInfo>? _shown;
  Object? _seenList;
  Object? _seenGamma;

  // The film's file comes and goes.

  /// mpv has loaded the film's file. Has it play what the viewer picked, else what
  /// they prefer and the line carries.
  Future<void> take(Turn turn, RunningMpv mpv) async {
    _mpv = mpv;
    await _refresh(turn);
    final best = _quality.opened(
      [
        if (_state.isInParts)
          for (final track in _tracks.infos)
            if (track.ref.type == TrackType.video) track,
      ],
      isDash: _state.isDash,
      serverOf: _tracks.serverOf,
    );
    // It knows of the viewer's pick, and leaves that only if its server is lost.
    if (best ?? _picked(TrackType.video) case final picture?) {
      await _playPicture(turn, picture);
    }
    final sound =
        _picked(TrackType.audio) ?? pickAudio(_tracks.infos, _preferences)?.ref;
    if (sound != null) await _playSound(turn, sound);
    await _playFirst(turn);
    if (!turn.counts) return;
    _ready.complete();
    _shown = null;
    _onChanged();
  }

  /// That file goes, and the film is opened again.
  void leave() {
    _mpv = null;
    _areReferencesClosed = false;
    _outdated.clear();
    for (final external in _externals) {
      external.file = null;
    }
    if (_ready.isCompleted) _ready = Completer();
  }

  /// The film is over. Nothing comes of what is still on its way.
  void close() {
    _isClosed = true;
    for (final coming in _underWay) {
      coming.fetch?.cancel();
    }
    if (!_ready.isCompleted) _ready.complete();
  }

  /// Whether mpv has the film's file, with the picks in it.
  bool get _isOpen => _ready.isCompleted && !_isClosed && _state.isLoaded;

  /// The picture that plays, as far as mpv has told.
  TrackRef? get picture => _playing(TrackType.video)?.ref;

  /// Whether what plays beside it comes in the same parts, see [MpvTracks].
  bool get isInOneList => _tracks.isInOneList;

  /// What kind of subtitle shows, see [MpvTracks].
  String? get subtitleCodec => _tracks.subtitleCodec;

  /// The tracks for the port. Null while they aren't known, or on the move.
  List<TrackInfo>? look() {
    if (!_isOpen || _isBusy) return null;
    final isAsBefore =
        _shown != null &&
        identical(_values['track-list'], _seenList) &&
        _values[_gamma] == _seenGamma;
    if (!isAsBefore) _read();
    return _shown;
  }

  // What the app asks for. Each takes the turn it is given.

  Future<void> select(Turn turn, TrackRef ref) => _change(() async {
    if (!await _knows(turn, ref)) return;
    switch (ref.type) {
      case TrackType.video:
        await _selectPicture(turn, ref);
      case TrackType.audio:
        await _selectSound(turn, ref);
      case TrackType.text:
        final external = _externalOf(ref);
        if (external != null && !_isInMpv(external)) {
          return _bringFirst(external, isPicked: true);
        }
        _callOffFirst();
        _note(ref);
        if (!_isOpen) return;
        await _refresh(turn);
        await _playFirst(turn);
    }
  });

  Future<void> selectSecond(Turn turn, TrackRef? ref) => _change(() async {
    final second = ref == null || ref.isOff ? null : ref;
    if (second != null) {
      if (second.type != TrackType.text || second.isAuto) return;
      if (!await _knows(turn, second)) return;
    }
    _callOffSecond();
    final external = _externalOf(second);
    if (external != null && !_isInMpv(external)) return _bringSecond(external);
    _second = second;
    if (!_isOpen) return;
    await _refresh(turn);
    await _playSecond(turn);
  });

  /// Fetches [subtitle] and selects it. Answers true once it is one of the tracks,
  /// and false when that won't be. Its turn is over right away.
  ///
  /// One whose address is here already is fetched anew, since there may be more in
  /// it by now. It stays the track it is, and shows as it did: as the first, as
  /// the second or not at all.
  Future<bool> add(ExternalSubtitle subtitle) {
    final before = [
      ..._externals,
      for (final coming in _underWay) coming.external,
    ].firstWhereOrNull((external) => external.subtitle.uri == subtitle.uri);
    final external = before ?? _External(++_lastNumber, subtitle);
    final coming = external.newest = _Coming(
      external,
      isAdded: true,
      isAnew: before != null,
      isPicked: true,
    );
    final playing = _picks[TrackType.text] ?? _playing(TrackType.text)?.ref;
    final first = _comingFirst?.external ?? _externalOf(playing);
    final second = _comingSecond?.external ?? _externalOf(_second);
    if (before == null || first == before) {
      _callOffFirst();
      _comingFirst = coming;
    } else if (second == before) {
      _callOffSecond();
      _comingSecond = coming;
    }
    return _bring(coming);
  }

  /// The viewer wants another encoding: what shows is read once more.
  Future<void> readAgain(Turn turn) => _change(() async {
    if (!_isOpen) return;
    await _refresh(turn);
    final first = _externalOf(_playing(TrackType.text)?.ref);
    if (first != null && !_isInMpv(first)) {
      if (await _give(turn, first, first.content, isFirst: true)) {
        await _playSubtitle(turn, first.ref);
      }
    }
    final second = _externalOf(_second);
    if (second != null && !_isInMpv(second)) {
      if (await _give(turn, second, second.content, isFirst: false)) {
        await _playSecond(turn);
      }
    }
    await _removeOutdated(turn);
  });

  /// The engine itself wants another [quality]. The sound and the subtitle that
  /// play stay. Only a sound on the server that the film [leaves] is replaced, if
  /// there is another one like it.
  Future<void> changeQuality(Turn turn, TrackRef quality, {int? leaves}) =>
      _change(() async {
        if (!_isOpen) return;
        await _refresh(turn);
        if (_has(quality)) await _playPicture(turn, quality, leaves: leaves);
      });

  /// The sound that plays, if only that is lost with its server: the picture comes
  /// from another one, and has been read farther. Null otherwise.
  TrackRef? get lostSound {
    final (sound, picture) = (_playing(TrackType.audio)?.ref, this.picture);
    if (sound == null || picture == null || !_state.isInParts) return null;
    final server = _tracks.serverOf(sound);
    if (server == null || server == _tracks.serverOf(picture)) return null;
    final MpvCacheState(:soundEnd, :pictureEnd) = MpvCacheState.of(
      _values[FilmQuality.cacheState],
    );
    final isBehind =
        pictureEnd != null && (soundEnd == null || soundEnd < pictureEnd);
    return isBehind ? sound : null;
  }

  /// Whether another server has one like [sound], too.
  bool isElsewhere(TrackRef sound) => _elsewhere(sound) != null;

  /// Another sound like this one, from another server that may be there.
  TrackRef? _elsewhere(TrackRef sound) =>
      _tracks.insteadOf(sound, elsewhere: true, isGone: _quality.isGone);

  /// Another sound like this one, from another server. If the viewer has gone over
  /// to another one meanwhile, that stays.
  Future<void> takeSoundElsewhere(Turn turn, TrackRef sound) =>
      _change(() async {
        if (!_isOpen) return;
        await _refresh(turn);
        if (!_isPlaying(sound)) return;
        final other = _elsewhere(sound);
        if (other == null) return;
        if (_tracks.serverOf(sound) case final server?) _quality.lose(server);
        if (await _goOver(turn, _tracks.settingsFor(other))) return;
        await _playSound(turn, other);
      });

  /// The sound that plays is silent from here on. Answers it, and the one to
  /// [replaceSound] with: another one like it that has not been silent, too. Null
  /// for none.
  (TrackRef, TrackRef)? soundLost() {
    final sound = _playing(TrackType.audio)?.ref;
    if (sound == null) return null;
    _lostSounds.add(sound);
    final other = _tracks.insteadOf(sound, lost: _lostSounds);
    return other == null ? null : (sound, other);
  }

  final Set<TrackRef> _lostSounds = {};

  /// The film is silent, so this is worth a moment in which it stands. Unless the
  /// viewer has gone over from [lost] to another one meanwhile.
  Future<void> replaceSound(
    Turn turn, {
    required TrackRef lost,
    required TrackRef by,
  }) => _change(() async {
    if (!_isOpen) return;
    await _refresh(turn);
    if (_isPlaying(lost) && _has(by)) await _playSound(turn, by);
  });

  // Pictures and sounds.

  /// With auto the engine may want another one now. Whoever has asked for this
  /// makes that change.
  Future<void> _selectPicture(Turn turn, TrackRef ref) async {
    _note(ref);
    _quality.picked(ref);
    if (!_isOpen) return;
    await _refresh(turn);
    if (!ref.isAuto) return _playPicture(turn, ref);
    if (_playing(TrackType.video) == null) {
      await _write(turn, const {'vid': 'auto'});
    }
  }

  /// Another picture may cost what plays beside it.
  Future<void> _playPicture(Turn turn, TrackRef ref, {int? leaves}) async {
    if (_isPlaying(ref)) return;
    var sound = _playing(TrackType.audio)?.ref;
    final settings = {..._tracks.settingsFor(ref)};
    if (sound != null &&
        leaves != null &&
        !settings.containsKey('aid') &&
        _tracks.serverOf(sound) == leaves) {
      sound = _elsewhere(sound) ?? sound;
      settings.addAll(_tracks.settingsFor(sound));
    }
    final others = [?sound, ?_playing(TrackType.text)?.ref];
    if (!await _goOver(turn, settings)) await _write(turn, settings);
    for (final other in others) {
      if (!_isPlaying(other)) await _write(turn, _tracks.settingsFor(other));
    }
  }

  /// Our own mpv goes over to another quality without a stop: it loads that from
  /// some seconds ahead of the picture, and plays on what it has of the old one up
  /// to there. Nothing is read again, so the subtitles stay as they are.
  ///
  /// Not for another sound, which the viewer wants to hear at once. A live stream
  /// can't be read from another place.
  ///
  /// Answers whether that is how it is done. If not, nothing has changed yet, or
  /// mpv has made the change as any other.
  Future<bool> _goOver(Turn turn, Map<String, Object> settings) async {
    if (!_itsMpv.goesOver || !_state.isInParts || !_isReadAgain) return false;
    if (_playing(TrackType.video) == null) return false;
    final before = await _look(turn);
    final mpv = _itsMpv;
    try {
      // It is mpv's own and not the film's, so it goes back whatever ends the turn.
      await turn(mpv.set(RunningMpv.changeAhead, _ahead));
      _quality.changing();
      for (final MapEntry(key: name, :value) in settings.entries) {
        await turn(_set(name, value));
      }
    } finally {
      mpv.set(RunningMpv.changeAhead, 0.0).ignore();
    }
    final cache = (await _look(turn)).cache;
    if (cache.changes == before.cache.changes) {
      await _onReadAgain(turn);
      // With a subtitle on mpv may not have read again.
      if (before case (:final time?, cache: final held)
          when held.ahead > _nearEnd && cache.goesOnFrom(held)) {
        _onFarOff(time);
      }
    }
    await _refresh(turn);
    return true;
  }

  /// How far ahead of the picture mpv begins with the other quality, in seconds.
  /// It adds twice the time that the server needs for an answer.
  static const _ahead = 4.0;

  Future<void> _selectSound(Turn turn, TrackRef ref) async {
    final before = _picks[TrackType.audio];
    _note(ref);
    if (!_isOpen) return;
    await _refresh(turn);
    final sound = ref.isAuto
        ? pickAudio([
            for (final track in _tracks.infos) track.withSelected(false),
          ], _preferences)?.ref
        : ref;
    if (sound == null) return;
    if (!await _playSound(turn, sound)) {
      return _note(before ?? const TrackRef.auto(TrackType.audio));
    }
    // A forced subtitle goes by the language of the sound.
    if (_preferences.subtitles == SubtitleSelection.forcedOnly &&
        !_picks.containsKey(TrackType.text) &&
        !(_comingFirst?.isPicked ?? false)) {
      await _playFirst(turn);
    }
  }

  /// Answers whether it plays. mpv says yes to a sound that it can't decode, and
  /// is silent then: the one before comes back.
  Future<bool> _playSound(Turn turn, TrackRef ref) async {
    if (_isPlaying(ref)) return true;
    final before = _playing(TrackType.audio)?.ref;
    await _write(turn, _tracks.settingsFor(ref));
    if (_isPlaying(ref)) return true;
    if (before != null && _playing(TrackType.audio) == null) {
      await _write(turn, _tracks.settingsFor(before));
    }
    return false;
  }

  // Subtitles.

  /// Has the subtitle play that the viewer picked, else the one they prefer. One
  /// that mpv doesn't have yet follows in a turn of its own.
  Future<void> _playFirst(Turn turn) async {
    const off = TrackRef.off(TrackType.text);
    // The newest pick is still to come, and this is only what plays until then.
    final waits = _comingFirst?.isPicked ?? false;
    final ref =
        _picked(TrackType.text) ?? (waits ? off : _preferredSubtitle ?? off);
    final external = _externalOf(ref);
    if (!waits && _comingFirst?.external != external) _callOffFirst();
    if (external == null || _isInMpv(external)) return _playSubtitle(turn, ref);
    await _playSubtitle(turn, off);
    if (waits) return;
    _bringFirst(external, isPicked: _picks[TrackType.text] == ref);
  }

  TrackRef? get _preferredSubtitle => pickSubtitle(
    [
      for (final track in _tracks.infos)
        if (!(_externalOf(track.ref)?.hasFailed ?? false)) track,
    ],
    _preferences,
    sound: _playing(TrackType.audio),
  )?.ref;

  Future<void> _playSubtitle(Turn turn, TrackRef ref) async {
    if (!_isPlaying(ref)) {
      if (ref == _second && _tracks.secondSid != null) {
        // mpv would leave it where it is, and say nothing of that.
        await _write(turn, const {'secondary-sid': 'no'});
      }
      await _write(turn, _tracks.settingsFor(ref));
    }
    // It loses its track to the first one, or gets the one that the first has
    // left.
    if (_second != null && _comingSecond == null) await _playSecond(turn);
  }

  /// Has the second subtitle show that is wanted, or none. One track can't be
  /// both: then there is no second one, unless another first is on its way and
  /// will leave it its track.
  Future<void> _playSecond(Turn turn) async {
    final ref = _second;
    final external = _externalOf(ref);
    if (external != null && !_isInMpv(external)) return _bringSecond(external);
    final sid = ref == null || _isPlaying(ref)
        ? null
        : _tracks.settingsFor(ref)['sid'];
    if (sid == null && _comingFirst == null) _second = null;
    if (sid == _tracks.secondSid) return;
    await _write(turn, {'secondary-sid': sid ?? 'no'});
  }

  void _bringSecond(_External external) =>
      unawaited(_bring(_comingSecond = _Coming(external)));

  void _bringFirst(_External external, {required bool isPicked}) {
    if (_comingFirst case final coming? when coming.external == external) {
      coming.isPicked |= isPicked;
      return;
    }
    _callOffFirst();
    final coming = _comingFirst = _Coming(external, isPicked: isPicked);
    unawaited(_bring(coming));
  }

  void _callOffFirst() {
    _comingFirst?.callOff();
    _comingFirst = null;
  }

  void _callOffSecond() {
    _comingSecond?.callOff();
    _comingSecond = null;
  }

  /// Fetches a subtitle unless it is here, and has mpv take it in a turn of its
  /// own: a slow host holds up nobody. Answers whether mpv has it.
  Future<bool> _bring(_Coming coming) async {
    _underWay.add(coming);
    try {
      return await _bringNow(coming);
    } finally {
      _underWay.remove(coming);
    }
  }

  Future<bool> _bringNow(_Coming coming) async {
    final external = coming.external;
    if (external.content == null || coming.isAnew) {
      final fetch = coming.fetch = SubtitleFetch(external.subtitle);
      coming.content = await fetch.result;
      // What mpv has goes on until it has taken the new one.
      if (!coming.isAnew) external.content ??= coming.content;
    }
    bool? isThere;
    do {
      await _ready.future;
      if (_isClosed) return false;
      await _inTurn((turn) async {
        if (!_ready.isCompleted) return;
        await _change(() async => isThere = await _settle(turn, coming));
      });
      // The film may have been opened again meanwhile. Then once more.
    } while (isThere == null && !_ready.isCompleted);
    return (isThere ?? false) && (!coming.isAnew || coming.content != null);
  }

  /// A subtitle has come, or never will. Answers whether mpv has it now.
  Future<bool> _settle(Turn turn, _Coming coming) async {
    final external = coming.external;
    final isFirst = identical(coming, _comingFirst);
    final isSecond = identical(coming, _comingSecond);
    // Another one was picked since.
    if (!isFirst && !isSecond && !coming.isAdded) return false;

    await _refresh(turn);
    // Of one that can't be had anew, what mpv has already stays as it is.
    final stays = coming.isAnew && external.file != null;
    final isThere = switch (coming.isAnew) {
      false =>
        _isInMpv(external) ||
            await _give(turn, external, external.content, isFirst: isFirst),
      // It was asked for once more since, and that one holds at least as much.
      true when !identical(external.newest, coming) => stays,
      // After another opening mpv has nothing of it, and gets the old one again.
      true => await _give(
        turn,
        external,
        coming.content ?? (stays ? null : external.content),
        isFirst: isFirst,
      ),
    };
    if (!stays) external.hasFailed = !isThere;
    // Without it the one that was picked before plays on, or plays again.
    if (isFirst) {
      _comingFirst = null;
      if (isThere && coming.isPicked) _note(external.ref);
      if (!isThere && !stays && _picks[TrackType.text] == external.ref) {
        _picks.remove(TrackType.text);
      }
      isThere
          ? await _playSubtitle(turn, external.ref)
          : await _playFirst(turn);
    }
    if (isSecond) {
      _comingSecond = null;
      if (isThere) {
        _second = external.ref;
      } else if (!stays && _second == external.ref) {
        _second = null;
      }
    }
    if (isSecond || _second == external.ref) await _playSecond(turn);
    await _removeOutdated(turn);
    return isThere;
  }

  /// Has mpv read [content] for [external], as the viewer wants it to. Answers
  /// whether it could. What it had of it before stays until [_removeOutdated], and
  /// for good if it couldn't.
  Future<bool> _give(
    Turn turn,
    _External external,
    FetchedSubtitle? content, {
    required bool isFirst,
  }) async {
    final mpv = _itsMpv;
    if (content == null || !_state.isLoaded) return false;
    final before = _tracks.settingsFor(external.ref)['sid'];
    // It may show until another one comes.
    final isSelected = isFirst || _isPlaying(external.ref);
    if (!_areReferencesClosed) {
      // What the fetcher took for a subtitle may be a list after all. It leads
      // nowhere then. The film needs its own references until it is open.
      const option = 'file-local-options/access-references';
      if (!await turn(mpv.set(option, 'no'))) return false;
      _areReferencesClosed = true;
    }
    final encoding = _encodingOf(external);
    for (final MapEntry(key: name, :value) in encoding.entries) {
      await turn(mpv.set(name, value));
    }
    final ExternalSubtitle(:label, :language) = external.subtitle;
    String? file;
    final MpvAnswer answer;
    try {
      answer = await turn(
        content.withFile((path) {
          file = path;
          return mpv.command([
            ...['sub-add', path, if (isSelected) 'select' else 'auto'],
            ...[label ?? '', language ?? ''],
          ]);
        }),
      );
    } on FileSystemException {
      return false; // There is no room for it.
    }
    if (answer.isDone) {
      external
        ..content = content
        ..file = file
        ..encoding = encoding;
      if (!_externals.contains(external)) _externals.add(external);
      if (before != null) _outdated.add(before);
    }
    await _refresh(turn);
    return answer.isDone;
  }

  Future<void> _removeOutdated(Turn turn) async {
    if (_outdated.isEmpty) return;
    while (_outdated.isNotEmpty) {
      await turn(_itsMpv.command(['sub-remove', _outdated.removeLast()]));
    }
    await _refresh(turn);
  }

  Map<String, Object> _encodingOf(_External external) =>
      subtitleEncodingOptions(
        chosen: _encoding(),
        declared: external.subtitle.charset,
      );

  /// Whether mpv has [external], read as the viewer wants it to.
  bool _isInMpv(_External external) =>
      external.file != null &&
      const MapEquality<String, Object>().equals(
        external.encoding,
        _encodingOf(external),
      );

  _External? _externalOf(TrackRef? ref) =>
      _externals.firstWhereOrNull((external) => external.ref == ref);

  // What plays.

  /// Keeps what the viewer has picked. For auto that is nothing.
  void _note(TrackRef ref) =>
      ref.isAuto ? _picks.remove(ref.type) : _picks[ref.type] = ref;

  /// What the viewer has picked, if the file has it.
  TrackRef? _picked(TrackType type) => switch (_picks[type]) {
    final ref? when _has(ref) => ref,
    _ => null,
  };

  bool _has(TrackRef ref) =>
      ref.isAuto || ref.isOff || _tracks.infos.any((track) => track.ref == ref);

  /// Whether the viewer can have [ref]. The app has what it picks from here, so mpv
  /// is only asked about one that nobody knows.
  Future<bool> _knows(Turn turn, TrackRef ref) async {
    if (!_isOpen || _has(ref)) return true;
    await _refresh(turn);
    return _has(ref);
  }

  TrackInfo? _playing(TrackType type) => _tracks.infos.firstWhereOrNull(
    (track) => track.ref.type == type && track.selected,
  );

  /// Whether mpv reads the film once more from where it is, to have another track
  /// begin there. Not a live one, whatever plays.
  bool get _isReadAgain => !_state.isOpenEnded;

  /// The subtitles that show and lie in the parts of the stream itself, as mpv
  /// was given them.
  Map<String, Object> get _ownSubtitles {
    if (!_state.isInParts || !_isReadAgain) return const {};
    final first = _playing(TrackType.text)?.ref;
    final second = _tracks.secondSid;
    return {
      if (first != null && _externalOf(first) == null)
        ..._tracks.settingsFor(first),
      if (second != null && _externalOf(_second) == null)
        'secondary-sid': second,
    };
  }

  bool _isPlaying(TrackRef ref) =>
      ref.isOff ? _playing(ref.type) == null : _playing(ref.type)?.ref == ref;

  /// The mpv that the turn under way is about. Without one the film is being opened
  /// again, and so the turn is over.
  RunningMpv get _itsMpv => _mpv ?? (throw const TurnEnded());

  /// Does [work] in one go: only what comes of all of it shows.
  Future<void> _change(Future<void> Function() work) async {
    _isBusy = true;
    try {
      await work();
    } finally {
      _isBusy = false;
      _shown = null;
      _onChanged();
    }
  }

  /// Another track begins where the film is, because mpv reads the film from
  /// there once more. It doesn't while a subtitle plays whose lines overlap, as
  /// they do where two parts of HLS meet: then the new one began only where the
  /// loaded part of the film ends, minutes later. So the stream's own subtitles
  /// are off meanwhile. For a subtitle from outside mpv reads nothing again, and
  /// they stay.
  ///
  /// Other tracks can keep mpv from it as well, by times that don't rise. So a
  /// look at what it holds then tells whether it did read again.
  Future<void> _write(Turn turn, Map<String, Object> settings) async {
    final isNew = settings.entries.any((it) => _isRead(it.key, it.value));
    final isInParts = isNew && _state.isInParts;
    final aside = {
      if (isInParts)
        for (final MapEntry(key: name, :value) in _ownSubtitles.entries)
          if (!settings.containsKey(name)) name: value,
    };
    final before = isInParts ? await _look(turn) : null;
    if (isNew) await _onReadAgain(turn);
    _quality.changing();
    for (final name in aside.keys) {
      await turn(_itsMpv.set(name, 'no'));
    }
    final all = {...settings, ...aside}.entries;
    bool isSubtitle(MapEntry<String, Object> it) => it.key.endsWith('sid');
    for (final MapEntry(key: name, :value) in all.whereNot(isSubtitle)) {
      await turn(_set(name, value));
    }
    // In one go: once the first is read, it would hold up the second.
    final subtitles = [
      for (final MapEntry(key: name, :value) in all.where(isSubtitle))
        _set(name, value),
    ];
    await turn(subtitles.wait);
    if (before case (:final time?, :final cache) when cache.ahead > _nearEnd) {
      if ((await _look(turn)).cache.goesOnFrom(cache)) _onFarOff(time);
    }
    // mpv may have taken its time, and waits for the track only from now on.
    if (isNew) await _onReadAgain(turn);
    _quality.changing();
    await _refresh(turn);
  }

  /// Sets [name] in mpv.
  ///
  /// For a subtitle mpv goes ten seconds further back, and reads the picture and
  /// the sound from there as well: over a slow line the film stood twice as long.
  /// It is for a line that has begun by then. That one is mostly there without
  /// it, since mpv begins with the part that has the film's place, and in a file
  /// with the key frame before it; where a Matroska file says how long its lines
  /// last, mpv goes back to that line by itself. So the subtitle counts as ten
  /// seconds early while mpv notes where to begin.
  ///
  /// Not in a pause. There mpv reads the subtitle's next lines at once, by that
  /// same delay, and of lines that are pictures it keeps four: the one that is on
  /// and those behind it would be lost. And nobody waits then.
  Future<void> _set(String name, Object value) {
    final delay = switch (name) {
      'sid' => 'sub-delay',
      'secondary-sid' => 'secondary-sub-delay',
      _ => null,
    };
    final isPaused = _values.isTrue('pause');
    if (delay == null || isPaused || !_isRead(name, value)) {
      return _itsMpv.set(name, value);
    }
    final wanted = _itsMpv.sent(delay) as double? ?? 0;
    return [
      _itsMpv.set(delay, wanted - 10),
      _itsMpv.set(name, value),
      _itsMpv.set(delay, wanted),
    ].wait;
  }

  /// Whether setting [name] to [value] brings a track that lies in the film
  /// itself, and mpv has to read that again for it.
  bool _isRead(String name, Object value) {
    if (!_isReadAgain || value == 'no') return false;
    return !name.endsWith('sid') ||
        !_externals.any(
          (external) => _tracks.settingsFor(external.ref)['sid'] == value,
        );
  }

  /// In seconds. What begins so close behind the film's place is there soon.
  static const _nearEnd = 1;

  /// Where the film is by mpv's time, and what mpv holds of it.
  Future<({double? time, MpvCacheState cache})> _look(Turn turn) async {
    const held = 'demuxer-cache-state';
    final now = await turn(_itsMpv.readAll(const ['time-pos', held]));
    return (
      time: (now['time-pos'] as num?)?.toDouble(),
      cache: MpvCacheState.of(now[held]),
    );
  }

  /// Asks mpv how things stand now.
  Future<void> _refresh(Turn turn) async {
    _values.addAll(await turn(_itsMpv.readAll(const ['track-list', _gamma])));
    _read();
  }

  void _read() {
    _seenList = _values['track-list'];
    _seenGamma = _values[_gamma];
    MpvTracks read({TrackRef? picked}) => MpvTracks.read(
      _seenList,
      gammas: _gammas,
      external: [for (final external in _externals) external.listed],
      picked: picked,
    );
    _tracks = read();
    if ((_playing(TrackType.video), _seenGamma) case (
      TrackInfo(:final ref),
      final String gamma,
    )) {
      final vid = _tracks.settingsFor(ref)['vid']! as int;
      if (_gammas[vid] != gamma) {
        _gammas[vid] = gamma;
        _tracks = read();
      }
    }
    // One that is on its way shows as if it were there. One that was added isn't
    // in the list before that.
    final coming = _comingFirst?.external;
    _shown = coming != null && _externals.contains(coming)
        ? read(picked: coming.ref).infos
        : _tracks.infos;
  }

  static const _gamma = 'video-params/gamma';
}

/// A subtitle that isn't inside the media.
final class _External {
  _External(this.number, this.subtitle);

  final int number;
  final ExternalSubtitle subtitle;

  /// Once it was fetched. It is needed for another encoding, and when the film is
  /// opened again.
  FetchedSubtitle? content;

  /// The last time the app has added it.
  _Coming? newest;

  /// Whether it couldn't be had. Then only the viewer has it tried again.
  bool hasFailed = false;

  /// The path that mpv was given for it in the file that is open, and what it was
  /// told to read it with.
  String? file;
  Map<String, Object>? encoding;

  MpvExternalSubtitle get listed =>
      MpvExternalSubtitle(number, subtitle, file: file);
  TrackRef get ref => listed.ref;
}

/// An external subtitle on its way from its host to mpv.
final class _Coming {
  _Coming(
    this.external, {
    this.isAdded = false,
    this.isAnew = false,
    this.isPicked = false,
  });

  final _External external;

  /// Whether the app has added it. Then mpv gets it also when another one is
  /// picked by then.
  final bool isAdded;

  /// Whether it was there before, and is fetched once more.
  final bool isAnew;

  /// Whether the viewer wants it, and not only the preferences.
  bool isPicked;

  SubtitleFetch? fetch;

  /// What that has brought.
  FetchedSubtitle? content;

  /// Another one is wanted.
  void callOff() {
    if (!isAdded) fetch?.cancel();
  }
}

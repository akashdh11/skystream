part of '../player_session.dart';

/// Whoever has watched this much of the film is in it, and is offered no other
/// place any more, nor its start.
const Duration _kOfferedWithin = Duration(minutes: 2);

/// A place no further away than this is where the film is already.
const Duration _kSamePlace = Duration(minutes: 1);

/// The place where another device left the title. Known before the film opens it
/// is where that begins. Told later it is only offered: nothing moves under the
/// viewer by itself.
extension PlayerSessionOtherPlace on PlayerSession {
  /// The session picks up where [lookup] says by now. An answer that is still to
  /// come is listened for, but not to a second play in the same player: that
  /// one's place is this device's.
  void _pickUpFrom(ResumeLookup lookup) {
    // From here the resume point belongs to the session rather than to the
    // stored history entry: every later attempt, failover or hand-picked,
    // starts from wherever playback actually got to.
    history.resumeFrom(lookup.point);
    if (_beginsAt case final at?) history.resumePosition = at;
    final listens = !lookup.isAnswered && !history.hasPlayed(_videoUrl);
    _late = listens ? lookup : null;
    // What was sought before this was in something else.
    _appSeeks = playback.seekRequests;
  }

  /// What another device has told by now, as long as the film begins there: no
  /// picture of it has been shown, and the viewer hasn't gone anywhere by
  /// themselves.
  ResumeLookup? get _toldInTime => switch (_late) {
    final late? when late.isAnswered && late.began == null && !_viewerSought =>
      late,
    _ => null,
  };

  /// A report of what plays: offers the place once it is told, and all is known
  /// that it takes. The same rules hold for as long as the offer is up, and one
  /// that they have taken back doesn't come again. Nothing is offered to a
  /// viewer who has gone somewhere by themselves, "Start over" included.
  void _mindOtherPlace(PlaybackValue value) {
    final late = _late;
    if (late == null) return;
    if (_viewerSought || isInHand) return _dropOtherPlace();
    if (!value.pictured) return;
    // Neither a channel nor a clip nor a file beside the title is the film,
    // which can still come from another source.
    if (value.live ||
        _pickedFile != null ||
        history.isStandIn(value.duration, mayGoElsewhere: true)) {
      return _endOffer();
    }
    final began = late.began ??= value.position;
    if ((value.position - began).abs() >= _kOfferedWithin) {
      return _dropOtherPlace();
    }
    if (!late.isAnswered) return;

    final told = late.point;
    // This device's own is the newer one, or the film was watched to its end.
    if (told == null || !told.isElsewhere) return _dropOtherPlace();
    final place = told.within(value.duration);
    if (place == null || !value.seekable) return _endOffer();
    if ((place.position - value.position).abs() <= _kSamePlace) {
      return _dropOtherPlace();
    }
    if (_placeAsked != _generation) return unawaited(_askForPlace(place));
    if (!_placeGoes || place.position == _otherPlace?.position) return;
    _showResumeHint = false;
    _otherPlace = place;
    _changed();
  }

  /// A report of what plays: whether to begin again instead of going on is
  /// offered for as long as the film is about where it went on.
  void _mindStartOver(PlaybackValue value) {
    final from = history.initialResume;
    if (!_showResumeHint || from == null || !value.pictured) return;
    if ((value.position - from.position).abs() < _kOfferedWithin) return;
    _showResumeHint = false;
    _changed();
  }

  /// A server that may only send the whole film is asked first, once for each
  /// open.
  Future<void> _askForPlace(ResumePoint place) async {
    final open = _placeAsked = _generation;
    _placeGoes = false;
    final goes = await _canGoTo(place.position, SeekMode.exact);
    if (_disposed || open != _generation) return;
    if (!goes) return _endOffer();
    _placeGoes = true;
    // The film has played on meanwhile.
    _mindOtherPlace(playback.value);
  }

  /// The viewer goes on from there: a seek like any other of theirs, and from
  /// then on the place is this device's.
  void goOnFromOtherPlace() {
    final place = _otherPlace;
    if (place == null || _disposed) return;
    _dropOtherPlace();
    unawaited(playback.seekTo(place.position));
  }

  /// An offer that is up is over. One that is still to come isn't.
  void _endOffer() {
    if (_otherPlace != null) _dropOtherPlace();
  }

  /// The place is of no use any more, and nothing is offered from here on.
  void _dropOtherPlace() {
    _late = null;
    if (_otherPlace == null) return;
    _otherPlace = null;
    _changed();
  }
}

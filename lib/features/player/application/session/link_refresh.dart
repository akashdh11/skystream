part of '../player_session.dart';

/// The record's word for an open of the link that takes a run-out one's place.
const String _kNewLink = 'refresh';

/// How long whoever gave the links has to give them again. The viewer waits
/// meanwhile, and after it another mirror opens. It stands still while
/// something is in front of the player.
const Duration _kLinkAskLimit = Duration(seconds: 20);

/// How young a link is that can't have run out yet: a server that refuses one
/// before its first picture will refuse the next one too.
const Duration _kLinkIsNew = Duration(minutes: 1);

/// How much of the film may still be loaded as a new link takes the place of one
/// whose server refuses the engine.
const Duration _kSpareOpensAt = Duration(seconds: 5);

/// How long the picture stands still before that link opens although more than
/// that is loaded: after a jump it does for a moment.
const Duration _kSpareWaitsStill = Duration(seconds: 2);

/// How much more is loaded once a server that has refused the engine lets it in
/// again. What was already on its way as it said no is less, or comes sooner.
const Duration _kLetInAfter = Duration(seconds: 3);
const Duration _kOnItsWay = Duration(seconds: 2);

/// How long a server may take to show whether a web page stands in the place of
/// a film that has just failed: nothing else is done about that meanwhile.
const Duration _kPageLook = Duration(seconds: 3);

/// Whether [status] is how a server says that a link has run out, as the port
/// reads it too (`FailureKind.expired`).
bool _ranOut(int? status) => status == 403 || status == 410;

/// Whether a new link may help, by what a check found. What has [played] was
/// there, so for that any way counts to say that it isn't. A site's check too:
/// whoever gave the link meets it as they ask, and a person can pass it there. And
/// a web page in the film's place, where [isOwnPage] says that it is the site's.
bool _maybeRenewed(
  CheckResult result, {
  required bool played,
  required bool isOwnPage,
}) =>
    result.isSiteCheck ||
    result.isPage && isOwnPage ||
    result.kind == CheckClass.gone &&
        (_ranOut(result.status) ||
            played && kGoneStatuses.contains(result.status));

/// An ask for the links there are now, from when it is sent until its answer is
/// used.
final class _LinkAsk {
  /// [rests]: see [rest].
  _LinkAsk({required bool rests, this.isQuiet = false}) {
    rest(rests);
  }

  /// Whether nothing may come up for it: the film still plays, and may never need
  /// the answer. Where only a person gets one, it is empty.
  final bool isQuiet;

  final CallScope scope = CallScope();

  /// Runs while the limit does.
  final Stopwatch _waited = clock.stopwatch();
  Timer? _limit;

  /// What happens when no new link comes of it.
  void Function() withoutHelp = _nothing;
  static void _nothing() {}

  /// Whether the engine is still at the old link, which only a check has
  /// refused so far: a picture settles it.
  bool stillOpening = false;

  /// The answer, empty for none, from when it is there: it waits for a viewer
  /// who is away, or until the film needs it.
  List<StreamResult>? answer;

  /// Since when it is there.
  DateTime? answeredAt;

  /// Whether there was nobody to ask, as for a link that was opened on its own.
  bool ofNobody = false;

  /// The new link of what plays, until the engine has been offered it.
  StreamResult? link;

  /// What waits for that link, and goes on with it as soon as it is there.
  void Function()? onLink;

  /// Whether the engine is finding out if it can go on from that link without
  /// a stop.
  bool isOffered = false;

  /// Whether it has brought nothing because a person was missing, for all we know.
  bool get needsPerson => isQuiet && (answer?.isEmpty ?? false);

  /// Whether the limit stands still: a site's check may be what stands over
  /// the player, and a person takes as long for one as they take.
  void rest(bool rests) {
    if (scope.isCancelled) return;
    _limit?.cancel();
    if (rests) return _waited.stop();
    _waited.start();
    _limit = Timer(_kLinkAskLimit - _waited.elapsed, scope.cancel);
  }

  void end() {
    _limit?.cancel();
    scope.cancel();
  }
}

/// A link that runs out while its film plays: the same mirror is asked for
/// again, and goes on where it was (spec 2, *Expiring links*).
extension _LinkRefresh on PlayerSession {
  /// Whether a web page in the place of the source at [index] comes from its
  /// site, before anybody has asked the system about a Wi-Fi's sign-in: such a
  /// Wi-Fi has none for a sealed line.
  bool _isOwnPage(int index) => switch (_resolved?.streams[index]) {
    final link? =>
      PlayerSessionSignIn._isSealed(link) && !_isIntercepted(index),
    null => false,
  };

  /// Whether an extension has a hand in what is asked for of the source at
  /// [index]. It may get a film where our check gets a page.
  bool _isIntercepted(int index) =>
      _resolved?.streams.elementAtOrNull(index)?.interceptorHandle != null;

  /// The engine has given up on what plays for what its file is ([kind]). It says
  /// so of a web page too, which may stand in the film's place by now: true where
  /// that is known, or is looked at first. [otherwise] follows where there is
  /// none.
  bool _isLeftToPage(FailureKind kind, {required void Function() otherwise}) {
    final link = _resolved?.streams.elementAtOrNull(_attemptIndex);
    final isFile =
        kind == FailureKind.source ||
        kind == FailureKind.wholeFileOnly ||
        kind == FailureKind.unsupported;
    if (!isFile ||
        link == null ||
        _isIntercepted(_attemptIndex) ||
        isUncheckableSource(link)) {
      return false;
    }
    if (_playedRows.contains(_attemptIndex)) {
      // It was a film then, whatever a check has said of it before.
      final seen = _pageLook;
      final isSeen = seen != null && seen.attempt == _generation;
      if (!_hasNetwork) return false;
      if (isSeen && !_isPageNow(link, seen.result)) return false;
      if (!isSeen) {
        unawaited(_lookForOwnPage(link, otherwise));
        return true;
      }
    } else if (!_isAtPage) {
      return false;
    }
    _onFailure(FailureSign.engineError, const LinkGoneFailure(_kPageForLog));
    return true;
  }

  Future<void> _lookForOwnPage(
    StreamResult link,
    void Function() otherwise,
  ) async {
    final (generation, attempt) = (_checkGeneration, _generation);
    CheckResult? result;
    try {
      result = await _read(sourceCheckProvider)(link).timeout(_kPageLook);
    } on Object {
      // No answer is no page.
    }
    if (_disposed || generation != _checkGeneration || attempt != _generation) {
      return;
    }
    if (result == null || !_isPageNow(link, result)) return otherwise();
    _onProbe(_resolveGeneration, _attemptIndex, result.outcome);
    _onFailure(FailureSign.engineError, const LinkGoneFailure(_kPageForLog));
  }

  /// Whether [result] is a page of the site that has [link]. Where the system
  /// says that the Wi-Fi wants a sign-in, one over an open line can be from
  /// something in between, and a new link would bring the same.
  bool _isPageNow(StreamResult link, CheckResult result) =>
      result.isPage &&
      (PlayerSessionSignIn._isSealed(link) || !_read(wifiSignInProvider));

  /// The engine says that the link ran out.
  void _onExpired(PlayerFailure failure) {
    void recover({bool pauseNoted = false}) =>
        _onFailure(FailureSign.engineError, failure, pauseNoted: pauseNoted);
    // Recovery that is under way finds it out by its own check. So does one
    // that has lost a part of the film: the link itself may be good.
    if (_policy.phase != RecoveryPhase.watching ||
        _policy.leapsNext ||
        !_askForLinkAgain(withoutHelp: () => recover(pauseNoted: true))) {
      recover();
    }
  }

  /// The source that opens plays through an extension that has been unloaded
  /// since it gave the link: a new link loads it again. Otherwise the engine
  /// doesn't get the source, for [reason], and the link is of no use to anybody.
  void _onInterceptorGone(UnplayableReason reason) {
    void skip({bool pauseNoted = false}) => _onFailure(
      FailureSign.unplayable,
      LinkGoneFailure('no extension, ${reason.name}'),
      pauseNoted: pauseNoted,
    );
    if (!_askForLinkAgain(withoutHelp: () => skip(pauseNoted: true))) {
      return skip();
    }
    // The source before this one would play on behind the wait. A stop would
    // close the engine's small window, where a pause does. Behind other apps
    // that one has ended.
    if (_lastOpen == null) return;
    if (!_stopEndsMore) {
      unawaited(engine.stop());
    } else if (_pipBeside) {
      unawaited(playback.hush());
    }
  }

  /// Asks for the link that plays once more, where that can help. False when
  /// it can't: nothing has happened then. Otherwise [withoutHelp] runs if no
  /// new link comes of it.
  ///
  /// [stillOpening] is for a link that only a check has refused, while the
  /// engine goes on with it.
  bool _askForLinkAgain({
    required void Function() withoutHelp,
    bool stillOpening = false,
  }) {
    if (_linkAsk != null || !_attended || (stillOpening && _sawFrames)) {
      return false;
    }
    final spare = _takeSpare();
    final playing = spare == null ? _takeLinkAsk() : null;
    if (spare == null && playing == null) return false;
    // Otherwise recovery noted it as the failure came. An engine that was still
    // at the source has let the viewer pause and play since.
    if (_policy.phase == RecoveryPhase.watching || _policy.engineHolds) {
      _notePauseAtFailure();
    }
    if (_playsAfterFailure) unawaited(system.keepScreenOn(true));
    final ask = _linkAsk = (spare ?? _LinkAsk(rests: _covered))
      ..withoutHelp = withoutHelp
      ..stillOpening = stillOpening;
    // Nobody knows how long the answer takes, and a channel isn't kept waiting
    // for in sight of its last picture.
    if (stillOpening) {
      if (isLive) _setKeptPicture(false);
    } else {
      _dropHeldPicture();
      if (pictureUp) _park(staysUp: !isLive);
    }
    // Nothing has been given up on: it is this source that comes back.
    if (identical(
      _failReason?.source,
      _resolved?.streams.elementAtOrNull(_attemptIndex),
    )) {
      _failReason = null;
    }
    _notice = const ReconnectingNotice();
    _changed();
    _armRecoveryTimer();
    if (playing != null) unawaited(_sendLinkAsk(ask, playing));
    _settleLinkAsk();
    return true;
  }

  /// The link that plays, if whoever gave it can be asked for it once more; then
  /// it counts as asked for. Else null. One that was asked for [quietly] without
  /// an answer can be asked for once more by somebody who waits.
  StreamResult? _takeLinkAsk({bool quietly = false}) {
    final playing = _resolved?.streams.elementAtOrNull(_attemptIndex);
    if (_disposed ||
        _handedBack ||
        !_attended ||
        playing == null ||
        _linkAsk != null ||
        _spareLink != null ||
        _askedAgainFor == _generation ||
        quietly && _askedQuietlyFor == _generation ||
        isUncheckableSource(playing)) {
      return null;
    }
    final came = _linksCame[_attemptIndex];
    if (came != null && clock.now().difference(came) < _kLinkIsNew) return null;
    final asks = quietly ? _quietRefreshes : _refreshes;
    if (!asks.take(_attemptIndex)) return null;
    _askedQuietlyFor = _generation;
    if (!quietly) _askedAgainFor = _generation;
    // An extension answers one call at a time, and this one has a limit.
    _endAheadAsk();
    return playing;
  }

  /// Whether somebody is being asked for the link that plays, or the film waits
  /// for the one they gave.
  bool get _asksForLink =>
      _linkAsk != null || _spareLink != null && _spareLink?.answeredAt == null;

  /// Whether the server refuses the link that plays.
  bool get _isRefused => _policy.engineIsRefused || _foundRefused;

  /// Gets a new link for a film whose server refuses the engine, which goes on
  /// asking and may be let in again: the film plays on what is loaded, and then
  /// there is the other one at once. It opens as soon as the film needs it.
  ///
  /// Asked for it is quietly, for the film may never need it. Once it does, and
  /// nothing came of that, a person may be asked to help. While the film is paused
  /// one that has grown old isn't asked for anew, but where [somebodyCame] back to
  /// it.
  void _mindSpareLink({bool somebodyCame = false}) {
    if (_disposed || _linkAsk != null || !_isRefused) return;
    final spare = _spareLink;
    if (spare != null) {
      final came = spare.answeredAt;
      if (came == null) return;
      if (clock.now().difference(came) < kNextLinksLast) {
        if (spare.link case final link? when _attended) {
          spare.link = null;
          unawaited(_goOnFrom(spare, link));
        }
        final stands =
            playback.value.stalled || _policy.phase != RecoveryPhase.watching;
        if (spare.isOffered && !stands) return;
        if (_attended && _needsSpare) _openSpare();
        return;
      }
      if (playback.value.paused && !somebodyCame) return;
    }
    _askForSpareLink(quietly: playback.value.paused || !_needsSpare);
  }

  /// Asks for a new link that is kept until something needs it, in place of one
  /// that has grown old.
  void _askForSpareLink({required bool quietly}) {
    if (_isSpareOld) _dropSpare();
    final playing = _takeLinkAsk(quietly: quietly);
    if (playing == null) return;
    final ask = _spareLink = _LinkAsk(rests: _covered, isQuiet: quietly);
    unawaited(_sendLinkAsk(ask, playing));
  }

  /// Whether so little is loaded of a film that is to play that it can't wait
  /// for its server any longer. One that is paused can always wait, but where
  /// they have just come back to it, now is when they miss nothing.
  bool get _needsSpare {
    final PlaybackValue(:paused, :stalled, :position, :buffered) =
        playback.value;
    final watches = _policy.phase == RecoveryPhase.watching;
    if (watches && _isAllThere && !stalled) return false;
    if (paused) return _foundRefused;
    if (!watches) return true;
    if (stalled && (buffered == null || _stalledFor >= _kSpareWaitsStill)) {
      return true;
    }
    return buffered != null && buffered - position <= _kSpareOpensAt;
  }

  /// Whether the film is loaded to its end. A channel never is: its length is its
  /// window's.
  bool get _isAllThere {
    final PlaybackValue(:live, :buffered, :duration) = playback.value;
    return !live &&
        buffered != null &&
        duration > Duration.zero &&
        buffered >= duration - const Duration(seconds: 1);
  }

  void _openSpare() {
    final playsOn = !playback.value.paused;
    final fresh = _takeSpare()?.answer;
    if (fresh == null || !_takeLinks(fresh)) return;
    _notice = null;
    _publishPanelData();
    _changed();
    unawaited(_openNewLink(autoPlay: playsOn));
  }

  /// An answer that is to be kept for later has come.
  void _onSpareAnswered(_LinkAsk ask) {
    final resolved = _resolved;
    final fresh = ask.answer;
    if (resolved == null || fresh == null) return;
    final renewed = renewedLinks(
      resolved.streams,
      fresh,
      playing: _attemptIndex,
    );
    if (renewed[_attemptIndex] case final link?) {
      ask.link = link;
      // The other sources have theirs from now on. This one's waits.
      if (renewed.length > 1) {
        _takeLinks(fresh, butPlaying: true);
        _publishPanelData();
        _changed();
      }
      if (ask.onLink case final goOn?) return goOn();
      return _mindSpareLink();
    }
    _spareLink = null;
    // Somebody may have to help, once the film needs it.
    if (ask.needsPerson) return;
    // It is the one that the engine asks for already, or none.
    _askedAgainFor = _generation;
    if (!ask.ofNobody) _notRenewed.add(_attemptIndex);
    _takeLinks(fresh);
    _publishPanelData();
    _changed();
  }

  /// Has the engine go on from [link], the new one of [ask], where it can do that
  /// without a stop. Then that is what plays. Where it can't, the link waits until
  /// the film needs it, and opens.
  Future<void> _goOnFrom(_LinkAsk ask, StreamResult link) async {
    final (attempt, last) = (_generation, _lastOpen);
    if (last == null ||
        !_handedToEngine ||
        !_attended ||
        _isLive ||
        _sendsOnlyFromStart ||
        last.delivery.via != AppRoute.direct) {
      return;
    }
    final source = _plainSourceOf(link);
    if (source == null) return;
    ask.isOffered = true;
    var goesOn = false;
    try {
      final able = await engine.capabilitiesFor(source);
      goesOn =
          attempt == _generation &&
          identical(ask, _spareLink) &&
          _isRefused &&
          opensAsItIs(source, able, dnsOverHttps: _dohUrl != null) &&
          await engine.goOnFrom(source);
    } on Object catch (error) {
      // A player that was left meanwhile takes no more calls.
      if (_disposed) return;
      talker.warning('Player: no way on from there (${error.runtimeType})');
    }
    ask.isOffered = false;
    if (_disposed || attempt != _generation) return;
    // Nothing keeps it from opening now, if the film needs it.
    if (!goesOn) return _mindSpareLink();
    final delivery = Handed(source);
    _given.add(delivery);
    _lastOpen = (source: source, delivery: delivery, startAt: last.startAt);
    _letGoOf(last.delivery);
    _spareLink = null;
    _takeLinks(ask.answer ?? const []);
    history.goesOnFrom(link.url);
    // It has shown that it is good.
    _linksCame.remove(_attemptIndex);
    _notice = null;
    _publishPanelData();
    _changed();
    _isLetIn();
  }

  /// The server of what plays gives it to the engine: the next refusal is another
  /// one.
  void _isLetIn() {
    _refusedFrom = null;
    _foundRefused = false;
    _askedAgainFor = _askedQuietlyFor = -1;
    // Not in here: it can open a source, which reports at once.
    scheduleMicrotask(() {
      if (!_disposed) _run(_policy.engineIsLetIn());
    });
  }

  /// The one that was got ready, or is still on its way, if it is any good yet.
  _LinkAsk? _takeSpare() {
    if (_isSpareOld) {
      _dropSpare();
      return null;
    }
    final spare = _spareLink;
    _spareLink = null;
    return spare;
  }

  /// Whether that one came so long ago that it has run out itself by now.
  bool get _isSpareOld => switch (_spareLink?.answeredAt) {
    final came? => clock.now().difference(came) >= kNextLinksLast,
    null => false,
  };

  /// Nobody has that link any more: it may be asked for anew.
  void _dropSpare() {
    if (_spareLink == null) return;
    _spareLink?.end();
    _spareLink = null;
    _askedAgainFor = _askedQuietlyFor = -1;
  }

  /// Notices that a server which has refused the engine lets it in again: the
  /// film is loaded further, now up to [reach]. The link that was got ready is
  /// kept, for the next time.
  ///
  /// It counts from when the picture moves, after the refusal and after each jump:
  /// before that an engine still says what was loaded at the place before.
  void _hearLetIn(Duration reach, {required bool moves}) {
    if (!_isRefused) {
      _refusedFrom = null;
      return;
    }
    // As soon as it is reported: a jump beyond what is loaded needs it now.
    if (_spareLink?.answer != null) scheduleMicrotask(_mindSpareLink);
    final now = clock.now();
    final seeks = playback.seekRequests;
    final from = _refusedFrom;
    if (from == null ||
        from.seeks != seeks ||
        !from.moved ||
        reach < from.reach) {
      _refusedFrom = (
        reach: reach,
        since: now,
        seeks: seeks,
        moved: moves || from != null && from.seeks == seeks && from.moved,
      );
      return;
    }
    if (now.difference(from.since) < _kOnItsWay) {
      if (reach > from.reach) {
        _refusedFrom = (
          reach: reach,
          since: from.since,
          seeks: seeks,
          moved: true,
        );
      }
      return;
    }
    if (reach - from.reach >= _kLetInAfter) _isLetIn();
  }

  Future<void> _sendLinkAsk(_LinkAsk ask, StreamResult playing) async {
    List<StreamResult>? fresh;
    var ofNobody = false;
    try {
      fresh = await Future.any([
        _read(linkReloadProvider)(
          item: _args.item,
          episode: currentEpisode,
          videoUrl: _videoUrl,
          playing: playing,
          quietly: ask.isQuiet,
          scope: ask.scope,
        ).then((links) {
          // Debrid is somebody.
          ofNobody = links == null && playing.madeFrom == null;
          return links;
        }),
        ask.scope.whenCancelled.then((_) => null),
      ]);
    } on Object {
      // No answer, as when nobody has the link: another mirror opens.
    }
    final isSpare = identical(ask, _spareLink);
    if (_disposed || !isSpare && !identical(ask, _linkAsk)) return;
    final answer = fresh ?? const <StreamResult>[];
    ask
      ..end()
      ..ofNobody = ofNobody
      ..answeredAt = clock.now()
      ..answer = answer;
    // Also when nothing came: the next mirror's link is asked for in the same
    // place, which has just been asked. Another add-on's isn't: nobody has
    // heard from it. Debrid was asked for one link alone, or not at all.
    if (!ask.needsPerson) {
      final heard = {playing.finder, for (final link in answer) link.finder};
      _noteLinksCame(
        playing.madeFrom != null
            ? (row) => row == _attemptIndex
            : (row) => switch (_resolved?.streams[row]) {
                StreamResult(madeFrom: null, :final finder) => heard.contains(
                  finder,
                ),
                _ => false,
              },
      );
    }
    isSpare ? _onSpareAnswered(ask) : _settleLinkAsk();
  }

  /// The links in the [rows] it is true of have come, now or [at].
  void _noteLinksCame(bool Function(int row) rows, {DateTime? at}) {
    final came = at ?? clock.now();
    for (var row = 0; row < (_resolved?.streams.length ?? 0); row++) {
      if (rows(row)) _linksCame[row] = came;
    }
  }

  /// Uses the answer, once there is one and a viewer to open it for.
  void _settleLinkAsk() {
    final ask = _linkAsk;
    final fresh = ask?.answer;
    if (ask == null || fresh == null || !_attended) return;
    _linkAsk = null;
    if (ask.needsPerson) {
      if (_takeLinkAsk() case final playing?) {
        // The film waits by now, and so does whoever watches it.
        final again = _linkAsk = _LinkAsk(rests: _covered)
          ..withoutHelp = ask.withoutHelp
          ..stillOpening = ask.stillOpening;
        unawaited(_sendLinkAsk(again, playing));
        return;
      }
    }
    final renewed = _takeLinks(fresh);
    _notice = null;
    _publishPanelData();
    _changed();
    if (!renewed) {
      if (!ask.ofNobody) _notRenewed.add(_attemptIndex);
      return ask.withoutHelp();
    }
    unawaited(_openNewLink(autoPlay: _playsAfterFailure));
  }

  /// Opens what plays with its new link, where it was.
  Future<void> _openNewLink({required bool autoPlay}) {
    // It may have waited for its old one.
    _log.waitEnd();
    return _openAttempt(
      _attemptIndex,
      startAt: _reopenTarget(),
      reason: _kNewLink,
      keepPicture: true,
      autoPlay: autoPlay,
    );
  }

  /// The mirrors of [fresh] take the places of the ones they were. Says
  /// whether the one that plays has a new link. All [butPlaying] leaves that one
  /// its old one: the engine is still at it.
  bool _takeLinks(List<StreamResult> fresh, {bool butPlaying = false}) {
    final resolved = _resolved;
    if (resolved == null) return false;
    final renewed = renewedLinks(
      resolved.streams,
      fresh,
      playing: _attemptIndex,
    );
    if (butPlaying) renewed.remove(_attemptIndex);
    if (renewed.isEmpty) return false;
    final streams = [...resolved.streams];
    final untried = <int>{};
    for (final MapEntry(key: row, value: link) in renewed.entries) {
      final old = streams[row];
      streams[row] = link;
      // What knows a source by its link goes on knowing it.
      if (identical(_lastShown, old)) _lastShown = link;
      if (_lastPlayed case (:final episode, link: final last)
          when identical(last, old)) {
        _lastPlayed = (episode: episode, link: link);
      }
      if (_qualityLadderOf == old.url) _qualityLadderOf = link.url;
      if (_lighterTrial
          case (of: final url, :final before, :final cap, :final was)
          when url == old.url) {
        _lighterTrial = (of: link.url, before: before, cap: cap, was: was);
      }
      tracks.sourceMoved(from: old.url, to: link.url);
      history.linkMoved(from: old.url, to: link.url);
      _probes.remove(row);
      _notRenewed.remove(row);
      // All that was wrong with it was its link, and nobody has tried this one.
      if (_rowFailures[row] is LinkGoneFailure) {
        _rowFailures.remove(row);
        _failedRows.remove(row);
        untried.add(row);
      }
      _refusesPlace.remove(row);
      _breaksAtPlace.remove(row);
      _busyRows.remove(row);
      _beganAnew.remove(row);
      _secondWays.remove(row);
      _fromStart.remove(row);
      _tookPlace.remove(row);
      _middles.remove(row);
      _partsAsked.remove(row);
      _sentMiddle.remove(row);
    }
    // A check that is out may be of an old link: its answer is dropped, and its
    // row says nothing until it is asked again.
    _resolveGeneration++;
    _probes.removeWhere((_, outcome) => outcome == ProbeOutcome.trying);
    _resolved = ResolvedPlayback(
      streams: streams,
      index: resolved.index,
      qualityFilteredFallback: resolved.qualityFilteredFallback,
    );
    // Retry opens the list that was handed over.
    if (_preloaded != null) _preloaded = streams;
    _policy.addressesChanged(_recoveryCandidates(streams), untried: untried);
    _tellPolicyOfProbes();
    return renewed.containsKey(_attemptIndex);
  }

  /// Whoever gave the link in [row] may have a new one after all: they are asked
  /// again, however lately and however often they were before.
  void _mayRenew(int row) {
    _linksCame.remove(row);
    _refreshes.forgetRow(row);
    _quietRefreshes.forgetRow(row);
  }

  /// Nobody waits for the links any more.
  void _dropLinkAsk() {
    _linkAsk?.end();
    _linkAsk = null;
    _spareLink?.end();
    _spareLink = null;
    _foundRefused = false;
  }
}

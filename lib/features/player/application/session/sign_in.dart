part of '../player_session.dart';

/// A Wi-Fi that first wants a sign-in, as a hotel's does: the device has a
/// connection, and nothing loads until the person has signed in on its page.
///
/// The system is asked once something has failed here ([wifiSignInProvider]).
/// While it says so, nothing that fails is a source's fault: recovery waits as
/// it does without a network, and goes on at its place after the sign-in.
///
/// Some systems say so where there is none: a filter or a company's network
/// answers their question in its own way. There a film would wait for good, so a
/// few servers are asked as well ([_othersAnswer]).
extension PlayerSessionSignIn on PlayerSession {
  /// Opens the sign-in, and says so where nothing opened.
  Future<void> signIn() async {
    if (await _read(wifiSignInProvider.notifier).open()) return;
    _notify(const SignInNotOpenedNotice());
  }

  /// The system's word has changed, for whoever asked. It counts here only once
  /// something has failed here.
  void onSignInWanted({required bool wanted}) {
    if (_disposed || wanted) return;
    // What it says after this is news.
    _reach = _Reach();
    if (!_signInWanted) return;
    // That ends the wait as well.
    if (_stage == PlayerStage.failed) return retry();
    _signInIsOver();
  }

  /// How long our own check may take where the engine has said already what it
  /// got ([_isLeftToWifi]).
  static const _pageCheck = Duration(seconds: 3);

  static const _nobody = CheckResult(
    kind: CheckClass.network,
    outcome: ProbeOutcome.unhealthy,
    fault: NetworkFault.other,
  );

  /// Whether [link] comes over a line that such a Wi-Fi can't answer on with a
  /// page of its own: there it shows a wrong certificate, or nothing.
  static bool _isSealed(StreamResult link) =>
      Uri.tryParse(link.url)?.isScheme('https') ?? false;

  /// Whether [result] can be such a Wi-Fi's page in place of [link], or the wrong
  /// certificate it shows.
  static bool _isPage(StreamResult link, CheckResult result) =>
      result.status == HttpStatus.networkAuthenticationRequired ||
      result.fault == NetworkFault.certificate ||
      result.outcome == ProbeOutcome.notVideo &&
          !result.isArchive &&
          !_isSealed(link);

  /// Whether [result] can't come from such a Wi-Fi, which has no film to send, nor
  /// anything over a sealed line. Whatever the server of [link] says there, it is
  /// reached.
  static bool _isFromOutside(StreamResult link, CheckResult result) =>
      switch (result.outcome) {
        ProbeOutcome.healthy || ProbeOutcome.unseekable => true,
        _ => result.kind != CheckClass.network && _isSealed(link),
      };

  /// What recovery is to make of [result], which the check of [source] has
  /// brought.
  Future<CheckResult> _throughSignIn(int source, CheckResult result) async {
    final link = _resolved!.streams[source];
    if (_isFromOutside(link, result)) {
      _isReached();
      return result;
    }
    // Before a source is given up on for what isn't its own answer.
    final isPage = !_signInWanted && _isPage(link, result);
    if (isPage || result.kind == CheckClass.network || _signInWanted) {
      final answer = _askOfSignIn();
      if (isPage) await answer;
    }
    if (!_signInWanted) return result;
    // One that the viewer picked on the failed screen waits as well.
    if (!_policy.offline) _run(_policy.connectivity(online: false));
    return _nobody;
  }

  /// Whether what plays lies on this device.
  bool get _isOfThisDevice =>
      switch (_resolved?.streams.elementAtOrNull(_attemptIndex)) {
        final playing? => isFilePath(playing.url),
        null => false,
      };

  /// An engine has given up on what plays, for a reason of [kind], with the
  /// [status] of its server's answer if that was the reason. Where that can be the
  /// Wi-Fi's page in place of the film, the source isn't blamed: true, and nothing
  /// else is to be done about it. The system may have to be asked first;
  /// [otherwise] follows then, where it says no.
  bool _isLeftToWifi(
    FailureKind kind,
    PlayerFailure failure, {
    required int? status,
    required void Function() otherwise,
  }) {
    final link = _resolved?.streams.elementAtOrNull(_attemptIndex);
    if (link == null || _isOfThisDevice || !_canBeSignIn(failure)) return false;
    if (_signInWanted) {
      _onFailure(FailureSign.engineError, failure);
      return true;
    }
    final isPage = switch (kind) {
      FailureKind.source ||
      FailureKind.wholeFileOnly ||
      FailureKind.unsupported => !_isSealed(link),
      // Without a status it was a page. Where the new link is there already, it
      // opens.
      FailureKind.expired =>
        status == null &&
            !_isSealed(link) &&
            (_spareLink?.answer == null || _isSpareOld),
      // What a check follows is asked about there.
      _ => false,
    };
    if (!isPage || !_hasNetwork || !_playedRows.contains(_attemptIndex)) {
      return false;
    }
    // The page can be the site's too: then a new link helps, and the look takes
    // no time from it.
    if (kind == FailureKind.expired) _askForSpareLink(quietly: true);
    unawaited(_lookForPage(link, failure, otherwise));
    return true;
  }

  Future<void> _lookForPage(
    StreamResult link,
    PlayerFailure failure,
    void Function() otherwise,
  ) async {
    final generation = _checkGeneration;
    final spare = _spareLink;
    var hasNewLink = false;
    bool isOver() => hasNewLink || _disposed || generation != _checkGeneration;
    // Whoever has given one has been reached.
    spare?.onLink = () {
      if (isOver()) return;
      hasNewLink = true;
      otherwise();
    };
    final isSignIn = await _isAtSignIn(link, isOver);
    if (isOver()) return;
    spare?.onLink = null;
    if (!isSignIn) return otherwise();
    _onFailure(FailureSign.engineError, failure);
    _waitForSignIn();
  }

  /// Whether a sign-in is wanted in place of [link], as far as that can be found
  /// out before it [isOver].
  Future<bool> _isAtSignIn(StreamResult link, bool Function() isOver) async {
    // On Apple's systems the ask is a request: only after both have failed.
    final result = await _read(sourceCheckProvider)(link)
        .timeout(_pageCheck)
        .onError((_, _) => _nobody);
    if (isOver()) return false;
    _pageLook = (attempt: _generation, result: result);
    if (_isFromOutside(link, result)) {
      _isReached();
    } else if (result.kind == CheckClass.network || _isPage(link, result)) {
      await _read(wifiSignInProvider.notifier).ask();
      if (isOver() || _signInCounts && await _othersAnswer()) return false;
    }
    return _signInCounts;
  }

  /// Whether such a Wi-Fi can be why nothing plays.
  bool _canBeSignIn(PlayerFailure failure) {
    final links = _resolved?.streams ?? const <StreamResult>[];
    if (links.isNotEmpty && links.every((link) => isFilePath(link.url))) {
      return false;
    }
    return switch (failure) {
      // The last to fail isn't the only one.
      NoSourcesPlayableFailure(:final reason?) =>
        _canBeSignIn(reason) || _rowFailures.values.any(_canBeSignIn),
      DrmBlockedFailure() ||
      UnsupportedByEngineFailure() ||
      UndecodableFailure() => false,
      _ => true,
    };
  }

  /// Asks the system, which may be asked again while the same trouble lasts.
  Future<void> _askOfSignIn({bool anew = false}) async {
    if (!_hasNetwork) return;
    final again = !anew && _signInAskedIn == _checkGeneration;
    _signInAskedIn = _checkGeneration;
    await _read(wifiSignInProvider.notifier)
        .ask(again: again || _reach.isWordWrong);
    if (_disposed || !_signInCounts || await _othersAnswer()) return;
    if (!_disposed && _signInCounts) _waitForSignIn();
  }

  /// Whether the system says that a sign-in is wanted, and nothing speaks against
  /// it.
  bool get _signInCounts => _read(wifiSignInProvider) && !_reach.isWordWrong;

  /// Whether the internet is there all the same. Before a film waits for the
  /// sign-in, and at each look while it does, the next two servers are asked, each
  /// of them once in all. One that answers later than [_pageCheck] ends the wait.
  Future<bool> _othersAnswer() {
    final reach = _reach;
    // One that has just been reached, before the system was asked.
    if (reach.isFresh) return Future.value(true);
    return reach.looking ??= _look(reach)
        .whenComplete(() => reach.looking = null);
  }

  Future<bool> _look(_Reach reach) {
    final found = Completer<bool>();
    Future<void> ask(StreamResult link) async {
      final result = await _read(sourceCheckProvider)(link)
          .onError((_, _) => _nobody);
      if (_disposed || reach != _reach || !_isFromOutside(link, result)) return;
      _isReached();
      if (!found.isCompleted) found.complete(true);
    }

    unawaited(
      Future.wait(_nextToAsk(reach).map(ask)).then((_) {
        if (!found.isCompleted) found.complete(false);
      }),
    );
    return found.future.timeout(_pageCheck, onTimeout: () => false);
  }

  /// The servers of the next two sources that may still play, and once there is
  /// none, the one that has the title's picture: the app asks it anyway.
  List<StreamResult> _nextToAsk(_Reach reach) {
    final links = _resolved?.streams ?? const <StreamResult>[];
    bool isNew(StreamResult link) {
      final at = Uri.tryParse(link.url);
      return at != null &&
          (at.isScheme('https') || at.isScheme('http')) &&
          reach.asked.add(at.authority);
    }

    // What plays is asked by recovery itself.
    final playing = links.elementAtOrNull(_attemptIndex);
    if (playing != null) isNew(playing);
    final next = [
      for (var step = 1; step < links.length; step++)
        (_attemptIndex + step) % links.length,
    ].whereNot(_policy.isFailed).map((row) => links[row]);
    final two = next.where(isNew).take(2).toList();
    if (two.isNotEmpty) return two;
    final title = _args.item;
    return [_episode?.posterUrl, title.posterUrl, title.bannerUrl].nonNulls
        .map((picture) => StreamResult(url: picture, source: ''))
        .where(_isSealed)
        .where(isNew)
        .take(1)
        .toList();
  }

  /// A server has answered, so the internet is there. Where the system says that a
  /// sign-in is wanted, that is wrong, or it hasn't noticed the sign-in yet: it
  /// doesn't count any more, until the system takes it back or the device has
  /// another network.
  void _isReached() {
    _reach.last = clock.now();
    if (_read(wifiSignInProvider)) _reach.isWordWrong = true;
    _signInIsOver(isReached: true);
  }

  void _waitForSignIn() {
    if (_signInWanted || !_hasNetwork) return;
    final failed = _stage == PlayerStage.failed;
    // It has come right meanwhile, or the next one opens: that may play.
    if (!failed && _policy.phase == RecoveryPhase.watching) return;
    _signInWanted = true;
    if (!failed) _run(_policy.connectivity(online: false));
    _changed();
  }

  /// The device has another network, or none.
  void _onNetworkForSignIn() {
    _signInAskedIn = -1;
    _reach = _Reach();
    final failed = _stage == PlayerStage.failed;
    if (!_hasNetwork) {
      // Whoever picks the network anew in the Wi-Fi settings loses it first.
      _signInLost = failed && _signInWanted;
      return _endSignInWait();
    }
    if (failed && _signInLost) {
      _signInLost = false;
      unawaited(
        _askOfSignIn(anew: true).then((_) {
          final isStill = !_disposed && _stage == PlayerStage.failed;
          if (isStill && !_signInWanted) retry();
        }),
      );
      return;
    }
    // Until it answers, what it said last stands ([onSignInWanted]).
    if (_signInWanted) unawaited(_read(wifiSignInProvider.notifier).ask());
  }

  /// What waited for the sign-in goes on. [isReached]: a server has answered.
  void _signInIsOver({bool isReached = false}) {
    if (!_signInWanted) return;
    _endSignInWait();
    _run(_policy.connectivity(online: isReached || _hasNetwork));
  }

  void _endSignInWait() {
    _signInAskedIn = -1;
    if (!_signInWanted) return;
    _signInWanted = false;
    _changed();
  }
}

/// What speaks against the system's word that the Wi-Fi wants a sign-in, on this
/// network and until it takes that back.
class _Reach {
  /// Whether a server has answered although the system said so.
  bool isWordWrong = false;

  /// When one did so last, whatever the system said.
  DateTime? last;

  /// The servers that were asked for this alone, each once.
  final asked = <String>{};

  /// The look at some of them that is under way.
  Future<bool>? looking;

  bool get isFresh => switch (last) {
    final last? => clock.now().difference(last) < _freshFor,
    null => false,
  };

  /// A film can fail for good some moments after its server has answered.
  static const _freshFor = Duration(seconds: 30);
}

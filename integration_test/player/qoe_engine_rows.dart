part of 'qoe_test.dart';

// The rows that go by their own rules in `report.py`, and not by the figures of
// a saved run.

/// Whether the scenario server has the file [path].
Future<bool> _serves(WidgetTester tester, String path) async {
  final status = await tester.runAsync(() async {
    try {
      final answer = await http
          .head(Uri.parse('http://$_host:$_port/$path'))
          .timeout(const Duration(seconds: 5));
      return answer.statusCode;
    } on Object {
      return null;
    }
  });
  return status == 200;
}

/// Registers such a row. It is skipped, with the reason, where the engine
/// [lacks] what the row asks for, and where the server has no [media].
void _engineRow(
  String name,
  Future<void> Function(WidgetTester tester, String name) body, {
  String? media,
  String? Function(EngineCapabilities able)? lacks,
}) => _scenario(name, (tester) async {
  final able = SkyPlayerPlatform.capabilities;
  if (able != null) {
    if (lacks?.call(able) case final why?) return _skip(name, why);
  }
  if (media != null && !await _serves(tester, media)) {
    _skip(
      name,
      'the server has no $media (tool/qoe/mkaccept.sh or mkmedia.sh)',
    );
    return;
  }
  await body(tester, name);
});

/// What the player gave the engine to hold, in MiB: the QoE log's last
/// `engine` event. Null where it says none.
int? _budgetMb() => switch ((QoeLog.latest?.events ?? const <QoeEvent>[])
    .where((e) => e.kind == QoeEventKind.engine)
    .lastOrNull
    ?.fields['budgetMb']) {
  final int mb => mb,
  _ => null,
};

/// What went wrong on the player's side since [from] on [trace]'s clock: the
/// kinds of the QoE events that a stream playing well has none of. A step-down
/// is the decoder's, on an emulator, and no trouble of the row's.
List<String> _troubles(_Trace trace, {int from = 0}) => [
  for (final e in _timedEvents(trace))
    if (e.t >= from &&
        const {'reopen', 'error', 'failover'}.contains(e.kind) &&
        e.fields['reason'] != 'step-down')
      e.kind,
];

/// The decoders the engine names, for a row that has to say what played it.
Future<Map<String, Object?>> _decoders(PlaybackNotifier playback) async {
  if (!playback.capabilities.stats) return const {};
  final stats = await playback.engine.stats();
  return {
    'videoDecoder': ?stats.videoDecoder,
    'audioDecoder': ?stats.audioDecoder,
    'hardwareVideo': ?stats.hardwareVideo,
  };
}

/// Turns a subtitle track on, as a viewer does, unless one is on already.
/// Its id, or null when the engine lists none or none came on.
Future<String?> _subtitlesOn(WidgetTester tester, _Trace trace) async {
  final playback = trace.playback;
  if (playback.value.activeTextId case final id?) return id;
  if (_tracksOf(playback, TrackType.text).isEmpty) return null;
  await _pickOtherTrack(tester, trace, audio: false);
  await _closePanel(tester);
  await _watch(
    tester,
    trace,
    const Duration(seconds: 5),
    until: () => playback.value.activeTextId != null,
  );
  return playback.value.activeTextId;
}

/// How the picture moves in the five seconds from now, after a seek: the sound's
/// clock runs on over a picture that stands still.
Future<Map<String, Object?>> _motionAfter(
  WidgetTester tester,
  _Trace trace,
) async {
  final from = trace.now;
  await _watch(tester, trace, const Duration(seconds: 5));
  final motion = pictureMotion(trace.pictures, from: from, end: trace.now);
  return {
    'pictureFrozenMs': motion.frozenMs,
    'pictureMovingAtEnd': motion.movingAtEnd,
  };
}

/// A seek back over what has just played: 25 s, inside the 30 s that the
/// player asks an engine to keep. What it asked the server for again is in the
/// server's log, which `report.py` reads.
Future<void> _backSeekRow(WidgetTester tester, String name, String film) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  final (playback, trace, ttff) = await _open(tester, film);
  trace.watchPictures();
  await _watch(tester, trace, const Duration(seconds: 40));
  final from = trace.now;
  final taken = await _seekStep(
    tester,
    trace,
    -25000,
    hls: false,
    settledAt: playback.value.position.inMilliseconds,
  );
  final motion = await _motionAfter(tester, trace);
  final keeps = playback.capabilities.backBuffer;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'seeks': [taken.result],
    'backBuffer': keeps,
    ...motion,
    'troubles': _troubles(trace, from: from),
    ...trace.stallFields(from: from),
    'leaveMs': leave,
  });
}

/// The player's settings, as the app has them.
PlayerSettingsNotifier _playerSettings(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(playerSettingsProvider.notifier);

/// Runs [row] as if the viewer had picked the smallest buffer there is.
Future<void> _withSmallestBuffer(
  WidgetTester tester,
  Future<void> Function() row,
) async {
  final settings = _playerSettings(tester);
  final before = (await settings.future).bufferOverrideMb;
  await tester.runAsync(
    () => settings.setBufferOverrideMb(kNetworkBufferChoicesMb.first),
  );
  try {
    await row();
  } finally {
    await tester.runAsync(() => settings.setBufferOverrideMb(before));
  }
}

/// Three minutes of a 20 Mbit/s film on a link three times as fast: what the
/// engine holds, asked once a second, against what it was given. What a device
/// gets by itself can be more than the whole film, so this has the smallest
/// buffer.
Future<void> _budgetRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '60000'});
  final (playback, trace, ttff) = await _open(tester, 'accept/prog_20m.mp4');
  final able = playback.capabilities;
  if (!able.byteBudget || !able.stats) {
    await _leave(tester);
    trace.dispose();
    _skip(
      name,
      able.byteBudget
          ? 'the engine does not say how much it holds'
          : 'the engine takes no budget in bytes',
    );
    return;
  }
  final held = <int>[];
  final end = trace.now + 180000;
  while (trace.now < end) {
    await _watch(tester, trace, const Duration(seconds: 1));
    final bytes = (await playback.engine.stats()).bufferedBytes;
    if (bytes != null) held.add(bytes);
  }
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    'budgetMb': _budgetMb(),
    'heldReadings': held.length,
    'heldMaxMb': held.isEmpty ? null : (held.reduce(max) / (1 << 20)).ceil(),
    'rssAtOpenMb': trace.rssAtOpen ~/ (1 << 20),
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    'troubles': _troubles(trace),
    'leaveMs': leave,
  });
}

const _choosesNone = 'the engine chooses no rendition itself';

/// Skips a row whose stream is open already. What an engine can do hangs on the
/// route a stream takes, so only the one that plays it can say so: at rest
/// Apple's answers for a plain file.
Future<void> _leaveOut(
  WidgetTester tester,
  String name,
  _Trace trace,
  String why,
) async {
  await _leave(tester);
  trace.dispose();
  _skip(name, why);
}

/// A live ladder on a link that becomes too slow for what plays: the engine
/// has to step down before its buffer is empty.
Future<void> _throttleRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _startLiveFeed(tester, 'hls-ladder', 6);
  final ladder = _ladderOf(
    hlsVariantsOf(await _fetch(tester, 'live/master.m3u8')),
  );
  final (playback, trace, ttff) = await _open(
    tester,
    'live/master.m3u8',
    live: true,
  );
  if (!playback.capabilities.adaptiveBitrate) {
    return _leaveOut(tester, name, trace, _choosesNone);
  }

  /// The renditions loaded since [from]. They say what plays: a decoder that
  /// goes on over a change of rendition can keep the size it began with.
  Future<List<int>> loadedSince(int from) async => renditionSegments(
    await _servedSince(
          tester,
          trace.startEpochMs + from + _serverClockOffsetMs,
        ) ??
        const [],
  );
  int? reported() => trace.samples.where((x) => x.h > 0).lastOrNull?.h.round();
  await _watch(tester, trace, const Duration(seconds: 20));
  final sizeBefore = reported();
  final loadedBefore = (await loadedSince(0)).lastOrNull;
  final before = loadedBefore ?? sizeBefore;
  // Under the bitrate of what plays, over the next rendition's (live.sh:
  // 6 Mbit/s for 1080p, 3 for 720p, 1.2 for 480p).
  final kbps = (before ?? 0) > 720 ? 4000 : 2000;
  final at = trace.now;
  trace.watchPictures();
  await _control(tester, 'rate', {'kbps': '$kbps'});
  await _watch(tester, trace, const Duration(seconds: 60));
  final value = playback.value;
  final until = trace.now;
  // The sound's clock runs on over a decoder that shows no picture of the new
  // size, so the picture is watched by itself.
  final motion = pictureMotion(trace.pictures, from: at, end: until);
  final after = await loadedSince(at);
  final sizeAfter = value.videoSize?.height.round();
  // Both heights by the same measure: the size a decoder tells can be the one it
  // began with, and beside a height of the segments it would look like a step.
  final bySize = loadedBefore == null && after.isEmpty;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'ladder': ladder,
    'throttledTo': kbps,
    'heightBefore': bySize ? sizeBefore : loadedBefore,
    'heightAfter': bySize ? sizeAfter : after.lastOrNull,
    'sizeBefore': sizeBefore,
    'sizeAfter': sizeAfter,
    'segmentsAfter': after,
    'longestWaitMs': longestWait(trace.reports, from: at, until: until),
    'pictureFrozenMs': motion.frozenMs,
    'pictureMovingAtEnd': motion.movingAtEnd,
    'playingAtEnd': value.isPlaying && !value.stalled,
    'troubles': _troubles(trace, from: at),
    ...trace.stallFields(from: at),
    'leaveMs': leave,
  });
}

/// A film whose best picture is 4K, in automatic quality. A device that can't
/// keep up with it goes down to 1080p by itself, says so and plays on, before
/// the player calls the film too heavy.
Future<void> _uhdRow(WidgetTester tester, String name) async {
  // The other rows count with a screen of 1080 lines.
  if (Platform.isWindows || Platform.isLinux) {
    addTearDown(withScreen(const ui.Size(3840, 2160)));
  }
  await _control(tester, 'reset', {'kbps': '100000'});
  // A film before it tells the engine how fast the line is: one that doesn't
  // know begins lower.
  final (_, first, _) = await _open(tester, 'hls/master.m3u8');
  await _watch(tester, first, const Duration(seconds: 20));
  await _leave(tester);
  first.dispose();
  final (playback, trace, ttff) = await _open(tester, 'uhd/master.m3u8');
  if (playback.capabilities.videoSelection == VideoSelection.none) {
    return _leaveOut(tester, name, trace, 'the engine lists no qualities');
  }
  trace.watchPictures();
  final screen = find.byType(PlayerScreen);
  final hooks = tester.state(screen) as PlayerScreenTestHooks;
  final words = AppLocalizations.of(tester.element(screen))!
      .playerQualityLowered(resolutionLabelFor(1080), resolutionLabelFor(2160));
  final said = <String>[];
  Future<void> watch(int seconds, {bool Function()? until}) => _watch(
    tester,
    trace,
    Duration(seconds: seconds),
    until: () {
      if (hooks.debugToast?.message case final now?
          when now != said.lastOrNull) {
        said.add(now);
      }
      return until?.call() ?? false;
    },
  );
  // The words come after two bad windows of five seconds, fifteen seconds in at
  // the earliest.
  await watch(40, until: () => said.isNotEmpty);
  final (at, place) = (trace.now, playback.value.position.inMilliseconds);
  final before = playback.capabilities.stats
      ? await playback.engine.stats()
      : null;
  await watch(15);
  final value = playback.value;
  final after = playback.capabilities.stats
      ? await playback.engine.stats()
      : null;
  final motion = pictureMotion(trace.pictures, from: at, end: trace.now);
  final opened = trace.startEpochMs + _serverClockOffsetMs;
  final served = await _servedSince(tester, opened) ?? const <ServedRequest>[];
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'said': said,
    'lowered': said.contains(words),
    'loweredAtMs': said.isEmpty ? null : at,
    'heightBefore': tallestLoadedBy(served, opened + at),
    'heightAfter': renditionSegments(served).lastOrNull,
    'sizeAfter': value.videoSize?.height.round(),
    'playedOnMs': value.position.inMilliseconds - place,
    'droppedBefore': before?.droppedFrames,
    'shownBefore': before?.renderedFrames,
    'droppedAfter': after?.droppedFrames,
    'shownAfter': after?.renderedFrames,
    'hardwareVideo': after?.hardwareVideo,
    'pictureFrozenMs': motion.frozenMs,
    'pictureMovingAtEnd': motion.movingAtEnd,
    'playingAtEnd': value.isPlaying && !value.stalled,
    'startupViews': trace.startupViews,
    'troubles': _troubles(trace),
    'leaveMs': leave,
  });
}

/// A DASH film under ClearKey: [set] has one key for the picture and the
/// sound, or one for each. The keys come from the server's own file as the row
/// runs, and nothing here prints them.
Future<void> _clearKeyRow(WidgetTester tester, String name, String set) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  final keys = await tester.runAsync(
    () => fetchJson(Uri.parse('http://$_host:$_port/accept/keys.json')),
  );
  final own = keys is Map ? keys[set] : null;
  if (own == null) {
    _skip(name, 'the server has no keys for $set');
    return;
  }
  final path = 'accept/$set/manifest.mpd';
  final (opened, why) = await _openOrWhy(
    tester,
    path,
    sources: [
      StreamResult(
        url: _url(path),
        source: 'QoE',
        providerName: 'QoE',
        drmKey: jsonEncode(own),
      ),
    ],
    timeout: const Duration(seconds: 60),
  );
  if (opened == null) {
    _report(name, {'neverPlayed': why});
    return;
  }
  final (:playback, :trace, :ttff) = opened;
  trace.watchPictures();
  final from = trace.now;
  await _watch(tester, trace, const Duration(seconds: 15));
  final motion = pictureMotion(trace.pictures, from: from, end: trace.now);
  final sound = playback.value.activeAudioId != null;
  final decoders = await _decoders(playback);
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    ...decoders,
    'pictureFrozenMs': motion.frozenMs,
    'pictureMovingAtEnd': motion.movingAtEnd,
    'soundOn': sound,
    'troubles': _troubles(trace),
    'leaveMs': leave,
  });
}

/// A seek far ahead in a Matroska file whose index is at its end: the engine
/// has to fetch that before it knows where to go. The link would need 39 s for
/// all that lies before the target, which is more than the seek is watched for:
/// so an engine that just reads on doesn't land.
Future<void> _cuesRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '6000'});
  final (playback, trace, ttff) = await _open(tester, 'accept/hevc_ac3.mkv');
  trace.watchPictures();
  await _watch(tester, trace, const Duration(seconds: 5));
  final at = trace.now;
  final length = playback.value.duration.inMilliseconds;
  final here = playback.value.position.inMilliseconds;
  final taken = await _seekStep(
    tester,
    trace,
    length * 8 ~/ 10 - here,
    hls: false,
    settledAt: here,
  );
  final landed = trace.now;
  final motion = await _motionAfter(tester, trace);
  final playing = playback.value.isPlaying && !playback.value.stalled;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'lengthMs': length,
    'seeks': [taken.result],
    'playingAtEnd': playing,
    ...motion,
    ...trace.stallFields(from: landed),
    'troubles': _troubles(trace, from: at),
    'leaveMs': leave,
  });
}

/// Many moving, turning, blurred signs over a light film: three minutes with
/// them against half a minute without, in pictures a second, and what the
/// process gained meanwhile. It has the smallest buffer, which is full within
/// the first minute: a larger one still fills in the three that count, and the
/// film itself would pass for what the signs take.
Future<void> _heavySignsRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  final (playback, trace, ttff) = await _open(tester, 'accept/ass_heavy.mkv');
  if (!playback.capabilities.stats) {
    await _leave(tester);
    trace.dispose();
    _skip(name, 'the engine does not count its pictures');
    return;
  }
  trace.watchPictures();
  final track = await _subtitlesOn(tester, trace);
  // The buffer fills and the memory settles in the first minute.
  await _watch(tester, trace, const Duration(seconds: 60));
  final from = trace.now;
  final before = await playback.engine.stats();
  final rssBefore = ProcessInfo.currentRss;
  await _watch(tester, trace, const Duration(minutes: 3));
  final until = trace.now;
  final rssAfter = ProcessInfo.currentRss;
  final after = await playback.engine.stats();
  final stillOn = playback.value.activeTextId;
  await playback.engine.selectTrack(const TrackRef.off(TrackType.text));
  // A few seconds until the signs on their way are gone.
  await _watch(tester, trace, const Duration(seconds: 5));
  final plainFrom = trace.now;
  await _watch(tester, trace, const Duration(seconds: 30));
  final plainUntil = trace.now;
  final gone = playback.value.activeTextId == null;
  final leave = await _leave(tester);
  trace.dispose();
  double? rate(int from, int until) {
    final rate = pictureRate(trace.pictures, from: from, until: until);
    return rate == null ? null : (rate * 100).round() / 100;
  }

  _report(name, {
    'ttffMs': ttff,
    'signsOn': track != null && stillOn == track,
    'signsGone': gone,
    'fpsWithSigns': rate(from, until),
    'fpsWithout': rate(plainFrom, plainUntil),
    'droppedWithSigns': after.droppedFrames - before.droppedFrames,
    'heldMb': [
      for (final stats in [before, after])
        if (stats.bufferedBytes case final bytes?) (bytes / (1 << 20)).round(),
    ],
    'growthMb': (rssAfter - rssBefore) ~/ (1 << 20),
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    ...trace.stallFields(from: from, until: until),
    'troubles': _troubles(trace),
    'leaveMs': leave,
  });
}

/// Picture subtitles in a film of 14 s: the track is listed, can be chosen and
/// stays on while the film plays to its end. Whether the words can be seen is
/// for the engines' own suites, which look at the screen.
Future<void> _pictureSubtitlesRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  final (playback, trace, ttff) = await _open(tester, 'accept/pgs.mkv');
  final listed = _tracksOf(playback, TrackType.text);
  final track = await _subtitlesOn(tester, trace);
  final from = trace.now;
  await _watch(
    tester,
    trace,
    const Duration(seconds: 25),
    until: () => trace.statesAfter(from).endedOrError,
  );
  // The track of every value the player published while the film played.
  final lost = trace.samples.any(
    (x) =>
        x.t >= from && x.state == PlaybackPhase.playing && x.subtitle != track,
  );
  final states = trace.statesAfter(from).states;
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    'listed': [for (final t in listed) t.codec ?? 'unnamed'],
    'chosen': track != null,
    'stayedOn': track != null && !lost,
    'states': states.take(12).toList(),
    'playedToTheEnd': states.contains(PlaybackPhase.ended.name),
    'troubles': _troubles(trace),
    'leaveMs': leave,
  });
}

/// How long the site of the next row takes to name an episode's links.
const _slowSite = Duration(seconds: 10);

/// "Next" to the picture, from an extension whose site is slow: the links were
/// asked for while the first episode still played, so its ten seconds are none
/// of the viewer's.
Future<void> _nextReadyRow(WidgetTester tester, String name) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  const package = 'test.qoe.slow';
  final extensions = _container!.read(skyStreamRuntimeProvider);
  await extensions.register(
    SkyStreamPluginSource(
      packageName: package,
      version: 1,
      manifest: const {'packageName': package, 'name': 'Slow site'},
      script:
          '''
function loadStreams(url, cb) {
  setTimeout(function () {
    cb({ success: true, data: [{ url: url, source: 'Auto' }] });
  }, ${_slowSite.inMilliseconds});
}
''',
    ),
  );
  try {
    final (first, second) = (_url('prog.mp4'), '${_url('prog.mp4')}&part=2');
    final (playback, trace, ttff) = await _open(
      tester,
      'prog.mp4',
      sources: [StreamResult(url: first, source: 'Auto')],
      series: MultimediaItem(
        title: 'QoE series',
        url: _url('series'),
        posterUrl: '',
        provider: package,
        contentType: MultimediaContentType.series,
        episodes: [
          Episode(name: 'One', url: first, season: 1, episode: 1),
          Episode(name: 'Two', url: second, season: 1, episode: 2),
        ],
      ),
    );
    final able = playback.capabilities;
    final metered = await _container!.read(networkIsMeteredProvider)();
    final late = nextLinksAgainFrom(playback.value.duration);
    await _seekStep(
      tester,
      trace,
      late.inMilliseconds - playback.value.position.inMilliseconds + 2000,
      hls: false,
      settledAt: playback.value.position.inMilliseconds,
    );
    // The site's answer, and the check of the link it names.
    await _watch(tester, trace, _slowSite + const Duration(seconds: 6));
    final pressed = trace.now;
    final pressedEpochMs =
        DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;
    (tester.state(find.byType(PlayerScreen)) as PlayerScreenTestHooks)
        .debugSession
        .next();
    TimedEvent? after(QoeEventKind kind) =>
        _timedEvents(trace)
            .where((e) => e.kind == kind.name && e.t >= pressed)
            .firstOrNull;
    await _watch(
      tester,
      trace,
      const Duration(seconds: 40),
      until: () => after(QoeEventKind.firstFrame) != null,
    );
    final picture = after(QoeEventKind.firstFrame);
    await _watch(tester, trace, const Duration(seconds: 3));
    final leave = await _leave(tester);
    trace.dispose();
    _printEvents(name, trace);
    _report(name, {
      'ttffMs': ttff,
      'siteMs': _slowSite.inMilliseconds,
      'nextMs': picture == null ? null : picture.t - pressed,
      'askedAhead': after(QoeEventKind.open)?.fields['ahead'] == true,
      // Whether the engine can get its start ready, and was told to. How much of
      // it came by then, and how much of that once more, is in the server's log,
      // by the server's clock.
      'mayPreload': able.preload && !metered,
      'preloaded': after(QoeEventKind.open)?.fields['preloaded'] == true,
      'pressedEpochMs': pressedEpochMs,
      'troubles': _troubles(trace, from: pressed),
      'leaveMs': leave,
    });
  } finally {
    await extensions.unregister(package);
  }
}

/// A film whose own list has two sources, the first from a server that gives 60 %
/// of what the film needs, however many connections ask. Nobody has picked it, so
/// the player goes on in the other one by itself, at the same second, and says so.
///
/// Both are the same film, so the picture is no smaller after the change, and the
/// words are those of another source. The other one is another server's: one that
/// needs as much isn't taken from the server that is slow.
Future<void> _slowSourceRow(WidgetTester tester, String name) async {
  if (!await _secondServer(tester)) {
    return _skip(name, 'no second server on port $_port2 (run.sh starts one)');
  }
  await _control(tester, 'reset', {'kbps': '30000'});
  await _control(tester, 'reset', {'kbps': '30000'}, _port2);
  const package = 'test.qoe.two';
  final extensions = _container!.read(skyStreamRuntimeProvider);
  // The film has 4.5 Mbit/s.
  final slow = _url('as/line=2680/prog.mp4');
  final quick = 'http://$_host:$_port2/r/$_tag/prog.mp4?qoe=$_tag';
  await extensions.register(
    SkyStreamPluginSource(
      packageName: package,
      version: 1,
      manifest: const {'packageName': package, 'name': 'Two sources'},
      script:
          '''
function loadStreams(url, cb) {
  cb({ success: true, data: [
    { url: '$slow', source: 'Slow 1080p', quality: '1080p' },
    { url: '$quick', source: 'Quick 720p', quality: '720p' }
  ] });
}
''',
    ),
  );
  try {
    final (playback, trace, ttff) = await _fromElsewhere(
      () => _open(
        tester,
        'prog.mp4',
        series: MultimediaItem(
          title: 'QoE film',
          url: _url('film'),
          posterUrl: '',
          provider: package,
          contentType: MultimediaContentType.movie,
        ),
      ),
    );
    final hooks =
        tester.state(find.byType(PlayerScreen)) as PlayerScreenTestHooks;
    final said = <String>[];
    Future<void> watch(Duration d, {bool Function()? until}) => _watch(
      tester,
      trace,
      d,
      until: () {
        if (hooks.debugToast?.message case final now?
            when now != said.lastOrNull) {
          said.add(now);
        }
        return until?.call() ?? false;
      },
    );
    TimedEvent? since(int from, QoeEventKind kind, {String? reason}) =>
        _timedEvents(trace)
            .where(
              (e) =>
                  e.kind == kind.name &&
                  e.t >= from &&
                  (reason == null || e.fields['reason'] == reason),
            )
            .firstOrNull;
    final started = trace.now;
    await watch(
      const Duration(minutes: 5),
      until: () =>
          since(started, QoeEventKind.failover, reason: 'too-slow') != null,
    );
    final change = since(started, QoeEventKind.failover, reason: 'too-slow');
    final at = change?.t ?? trace.now;
    final before = stallIntervals(
      trace.published,
      from: started,
      until: at,
      now: trace.now,
    );
    final left = trace.samples.where((x) => x.t <= at).lastOrNull?.pos;
    if (change != null) {
      await watch(
        const Duration(seconds: 40),
        until: () => since(at, QoeEventKind.firstFrame) != null,
      );
    }
    final picture = change == null ? null : since(at, QoeEventKind.firstFrame);
    final shown = trace.now;
    final place = playback.value.position.inMilliseconds;
    if (picture != null) await watch(const Duration(seconds: 60));
    final value = playback.value;
    final after = trace.waits(from: shown);
    final leave = await _leave(tester);
    trace.dispose();
    _printEvents(name, trace);
    _report(name, {
      'ttffMs': ttff,
      'waitsBefore': before.length,
      'waitedBeforeMs': before.fold<int>(0, (sum, wait) => sum + wait.ms),
      'changedAtMs': change == null ? null : at - started,
      'backMs': picture == null ? null : picture.t - at,
      // Forward where it is more than nothing.
      'movedMs': picture == null || left == null ? null : place - left,
      'waitsAfter': after.count,
      'waitedAfterMs': after.ms,
      'playedOnMs': value.position.inMilliseconds - place,
      'playingAtEnd': value.isPlaying && !value.stalled,
      'said': said,
      'troubles': [
        for (final e in _timedEvents(trace))
          if (e.t >= started &&
              const {'reopen', 'error', 'failover'}.contains(e.kind) &&
              e.fields['reason'] != 'too-slow')
            e.kind,
      ],
      'leaveMs': leave,
    });
  } finally {
    await extensions.unregister(package);
  }
}

void _engineRows() {
  // A decoder has to work its way from the key frame before the place: up to
  // 10 s of pictures in the one film, up to 2 s in the other.
  _engineRow(
    'back-seek',
    (tester, name) => _backSeekRow(tester, name, 'prog.mp4'),
  );
  _engineRow(
    'back-seek-2s',
    (tester, name) => _backSeekRow(tester, name, 'accept/prog_20m.mp4'),
    media: 'accept/prog_20m.mp4',
  );
  _engineRow(
    'budget-20m',
    (tester, name) =>
        _withSmallestBuffer(tester, () => _budgetRow(tester, name)),
    media: 'accept/prog_20m.mp4',
  );
  _engineRow('live-hls-throttle', _throttleRow);
  _engineRow('uhd-film', _uhdRow, media: 'uhd/master.m3u8');
  _engineRow(
    'clearkey-1',
    (tester, name) => _clearKeyRow(tester, name, 'dash_ck1'),
    media: 'accept/dash_ck1/manifest.mpd',
    lacks: (able) => able.clearKey ? null : 'the engine plays no ClearKey',
  );
  _engineRow(
    'clearkey-2',
    (tester, name) => _clearKeyRow(tester, name, 'dash_ck2'),
    media: 'accept/dash_ck2/manifest.mpd',
    lacks: (able) =>
        able.clearKeyMultiKey ? null : 'the engine plays one key at a time',
  );
  _engineRow('mkv-cues-end', _cuesRow, media: 'accept/hevc_ac3.mkv');
  _engineRow(
    'ass-heavy',
    (tester, name) =>
        _withSmallestBuffer(tester, () => _heavySignsRow(tester, name)),
    media: 'accept/ass_heavy.mkv',
  );
  _engineRow('pgs', _pictureSubtitlesRow, media: 'accept/pgs.mkv');
  _engineRow('next-ready', _nextReadyRow);
  _engineRow('slow-2src', _slowSourceRow);
}

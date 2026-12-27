import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'test_server.dart';

/// As `1:02:03.456`, without the hours where there are none.
String time(Duration it) {
  final ms = it.inMilliseconds.abs();
  final (hours, minutes, seconds) = (
    ms ~/ 3600000,
    ms ~/ 60000 % 60,
    ms ~/ 1000 % 60,
  );
  String digits(int number, int count) => '$number'.padLeft(count, '0');
  return [
    if (it.isNegative) '-',
    if (hours > 0) '$hours:${digits(minutes, 2)}' else '$minutes',
    ':${digits(seconds, 2)}.${digits(ms % 1000, 3)}',
  ].join();
}

String percent(double share) => '${(share * 100).round()} %';

String _megabits(int bitsPerSecond) =>
    '${(bitsPerSecond / 1e6).toStringAsFixed(2)} Mbit/s';

/// [address] as it may be written down. A login or a token can be in the query,
/// in front of the host, and on some servers in the path: only its last part
/// stays, but for this computer's own servers and the test server.
String shownAddress(Uri address) {
  // Never decoded: an old server's address may not be UTF-8.
  final path = address.path;
  if (address.isScheme('file')) return path;
  if (address.host.isEmpty) return '${address.scheme}:…';
  final server = Uri(
    scheme: address.scheme,
    host: address.host,
    port: address.hasPort ? address.port : null,
  );
  final isOurs = isLoopback(address) || address.host == testServer.host;
  final lastPart = path.lastIndexOf('/');
  final shown = switch (address.scheme) {
    'http' || 'https' when isOurs || lastPart <= 0 => path,
    'http' || 'https' => '/…${path.substring(lastPart)}',
    _ => '/…',
  };
  return '$server$shown';
}

/// [source] as it may be written down: of its headers and keys only the names
/// and the number.
String describeSource(PlaybackSource source) => [
  ...switch (source) {
    RemoteSource() => [
      shownAddress(source.uri),
      source.mediaType.name,
      if (source.isLiveHint case final isLive?) isLive ? 'live' : 'not live',
      if (source.headers.isNotEmpty) 'headers ${source.headers.keys.join(' ')}',
      if (source.clearKeys.isNotEmpty) 'ClearKey ×${source.clearKeys.length}',
    ],
    TorrentSource(:final streamUri) => ['torrent', shownAddress(streamUri)],
    LocalSource(:final uri) => ['file', shownAddress(uri)],
  },
  if (source.subtitles.isNotEmpty) 'subtitles ×${source.subtitles.length}',
].join(', ');

/// [track] in a line.
String describeTrack(TrackInfo track) => [
  [
    track.ref.type.name,
    withoutAddresses(track.ref.id),
    if (track.label.isNotEmpty) withoutAddresses(track.label),
  ].join(' '),
  ?track.language,
  ?track.codec,
  if (track.height case final height?) '${track.width ?? '?'} × $height',
  if (track.frameRate case final rate?) '${rate.toStringAsFixed(2)} fps',
  if (track.bitrate case final rate?) _megabits(rate),
  if (track.channels case final channels?) '$channels channels',
  ?track.hdr,
  for (final flag in track.flags) flag.name,
  if (track.selected) 'plays',
].join(', ');

/// What an app would do next with what it is told.
String describeDelivery(Delivery delivery) => switch (delivery) {
  Direct(degraded: null) => 'plays directly',
  Direct(:final degraded?) => 'plays directly, but: ${degraded.name}',
  ViaProxy(:final reason) => 'needs a proxy: ${reason.name}',
  Unplayable(:final reason) => 'cannot play: ${reason.name}',
};

/// The state in [now] in a line, for the log. The rate and the volume are in it
/// when they are other ones than [before].
String describeSnapshot(PlayerSnapshot now, PlayerSnapshot before) => [
  now.state.name,
  if (now.paused) 'paused',
  if (now.clock.playing) 'playing',
  'at ${time(now.clock.now)}',
  if (now.clock.rate != before.clock.rate) 'rate ${now.clock.rate}',
  if (now.volume != before.volume) 'volume ${percent(now.volume)}',
].join(', ');

/// [event] in a line, for the log.
String describeEvent(PlayerEvent event) => switch (event) {
  Failed() =>
    'Failed ${event.kind.name}'
        '${event.httpStatus == null ? '' : ', HTTP ${event.httpStatus}'}'
        ', ${event.recoverable ? 'tries again' : 'given up'}: ${event.message}',
  Ended() => 'Ended',
  TracksChanged(:final tracks) => 'TracksChanged: ${_describeTracks(tracks)}',
  VideoSizeChanged(:final width, :final height) =>
    'VideoSizeChanged: $width × $height',
  CuesChanged(:final cues, :final secondaryCues) =>
    'CuesChanged: ${_describeCues(cues)}'
        '${secondaryCues.isEmpty ? '' : ', second ${_describeCues(secondaryCues)}'}',
  DecoderSelected() =>
    'DecoderSelected: ${event.type.name} ${describeDecoder(event)}',
  SoundMissing() => 'SoundMissing',
  PipChanged(:final active) => 'PipChanged: ${active ? 'on' : 'off'}',
  RemoteCommand(:final action, :final position, :final handled) => [
    'RemoteCommand: ${action.name}',
    if (position != null) ' to ${time(position)}',
    handled ? ', done' : ', for the app to do',
  ].join(),
  CapabilitiesChanged() => 'CapabilitiesChanged',
};

String _describeTracks(List<TrackInfo> tracks) {
  int count(TrackType type) =>
      tracks.where((track) => track.ref.type == type).length;
  return [
    for (final type in TrackType.values) '${count(type)} ${type.name}',
    for (final TrackInfo(:ref, :selected) in tracks)
      if (selected) 'plays ${ref.type.name} ${withoutAddresses(ref.id)}',
  ].join(', ');
}

String describeDecoder(DecoderSelected it) =>
    '${it.name}, ${_where(it.hardware)}';

String _where(bool hardware) => hardware ? 'hardware' : 'software';

String _describeCues(List<TextCue> cues) => cues.isEmpty
    ? 'none'
    : cues.map((cue) => '"${cue.text.replaceAll('\n', ' / ')}"').join(' ');

/// [event] in a line, for the log.
String describeWindowEvent(EngineWindowEvent event) => switch (event) {
  WindowCloseRequested() => 'WindowCloseRequested',
  WindowFullscreenChanged(:final fullscreen) =>
    'WindowFullscreenChanged: $fullscreen',
  WindowMaximizedChanged(:final maximized) =>
    'WindowMaximizedChanged: $maximized',
  WindowLost() => 'WindowLost',
};

/// Every field of [it] by its name.
Map<String, Object> capabilitiesByName(EngineCapabilities it) => {
  'name': it.name,
  'hls': it.hls,
  'dash': it.dash,
  'dashLive': it.dashLive,
  'dashMultiPeriod': it.dashMultiPeriod,
  'clearKey': it.clearKey,
  'clearKeyMultiKey': it.clearKeyMultiKey,
  'widevine': it.widevine,
  'headers': it.headers,
  'videoInterceptor': it.videoInterceptor,
  'dnsOverHttps': it.dnsOverHttps,
  'serverCookies': it.serverCookies,
  'authorizationStays': it.authorizationStays,
  'byteBudget': it.byteBudget,
  'backBuffer': it.backBuffer,
  'diskCache': it.diskCache,
  'adaptiveBitrate': it.adaptiveBitrate,
  'videoSelection': it.videoSelection,
  'preload': it.preload,
  'keepsPicture': it.keepsPicture,
  'seekPreviews': it.seekPreviews,
  'scrubbing': it.scrubbing,
  'frameStep': it.frameStep,
  'liveEdgeSeek': it.liveEdgeSeek,
  'dvrWindow': it.dvrWindow,
  'minRate': it.minRate,
  'maxRate': it.maxRate,
  'maxVolume': it.maxVolume,
  'audioDelay': it.audioDelay,
  'audioPassthrough': it.audioPassthrough,
  'audioCompressor': it.audioCompressor,
  'decoderModes': it.decoderModes,
  'tunneling': it.tunneling,
  'frameRateMatching': it.frameRateMatching,
  'toneMapping': it.toneMapping,
  'deinterlace': it.deinterlace,
  'hdrOutput': it.hdrOutput,
  'videoFits': it.videoFits,
  'videoTransform': it.videoTransform,
  'rendersTextSubtitles': it.rendersTextSubtitles,
  'externalSubtitles': it.externalSubtitles,
  'externalSubtitlesWithoutReload': it.externalSubtitlesWithoutReload,
  'subtitleStyleFields': it.subtitleStyleFields,
  'assStyleOverride': it.assStyleOverride,
  'subtitleDelay': it.subtitleDelay,
  'embeddedSubtitleDelay': it.embeddedSubtitleDelay,
  'subtitleEncoding': it.subtitleEncoding,
  'secondarySubtitles': it.secondarySubtitles,
  'pip': it.pip,
  'backgroundAudio': it.backgroundAudio,
  'mediaSession': it.mediaSession,
  'stats': it.stats,
  'controlsDrawnByEngine': it.controlsDrawnByEngine,
  'ownsWindow': it.ownsWindow,
};

/// What an engine with [it] can do, can't do, and within which limits. With
/// [before], only what is different now.
String describeCapabilities(
  EngineCapabilities it, {
  EngineCapabilities? before,
}) {
  final fields = capabilitiesByName(it);
  if (before != null) {
    final old = capabilitiesByName(before);
    fields.removeWhere((name, value) => value == old[name]);
  }
  String named(bool value) => [
    for (final MapEntry(:key, value: it) in fields.entries)
      if (it == value) key,
  ].join(' ');
  String words(Object value) => switch (value) {
    Enum(:final name) => name,
    Set<Enum>() => value.map((it) => it.name).join(' '),
    _ => '$value',
  };
  return [
    for (final MapEntry(:key, :value) in fields.entries)
      if (value is! bool) '$key: ${words(value)}',
    if (named(true) case final can when can.isNotEmpty) 'can: $can',
    if (named(false) case final cannot when cannot.isNotEmpty)
      'can\'t: $cannot',
  ].join('\n');
}

/// What [it] asks for beyond the usual.
String describePreferences(TrackPreferences it) {
  const usual = TrackPreferences();
  return _changes({
    'sound': (it.audioLanguages, usual.audioLanguages),
    'subtitles': (it.subtitleLanguages, usual.subtitleLanguages),
    'subtitleSelection': (it.subtitles, usual.subtitles),
    'avoidCommentary': (it.avoidCommentary, usual.avoidCommentary),
    'maxVideoHeight': (it.maxVideoHeight, usual.maxVideoHeight),
  });
}

/// What [it] asks for beyond the usual.
String describeOptions(EngineOptions it) {
  const usual = EngineOptions();
  return _changes({
    'decoderMode': (it.decoderMode, usual.decoderMode),
    'passthrough': (it.passthrough, usual.passthrough),
    'tunneling': (it.tunneling, usual.tunneling),
    'frameRateMatching': (it.frameRateMatching, usual.frameRateMatching),
    'toneMapping': (it.toneMapping, usual.toneMapping),
    'deinterlace': (it.deinterlace, usual.deinterlace),
    'compressor': (it.compressor != null, usual.compressor != null),
    'doh': (it.dohUrl?.host, usual.dohUrl?.host),
    'dohAddresses': (it.dohAddresses, usual.dohAddresses),
    'seekPreviews': (it.seekPreviews, usual.seekPreviews),
  });
}

/// What [it] asks for beyond the usual.
String describeStyle(SubtitleStyle it) {
  const usual = SubtitleStyle();
  return _changes({
    'fontFamily': (it.fontFamily, usual.fontFamily),
    'fontScale': (it.fontScale, usual.fontScale),
    'bold': (it.bold, usual.bold),
    'italic': (it.italic, usual.italic),
    'text': (_argb(it.textArgb), _argb(usual.textArgb)),
    'edge': (it.edge, usual.edge),
    'edgeColor': (_argb(it.edgeArgb), _argb(usual.edgeArgb)),
    'edgeSize': (it.edgeSize, usual.edgeSize),
    'background': (_argb(it.backgroundArgb), _argb(usual.backgroundArgb)),
    'backgroundRadius': (it.backgroundRadius, usual.backgroundRadius),
    'window': (_argb(it.windowArgb), _argb(usual.windowArgb)),
    'alignment': (it.alignment, usual.alignment),
    'bottomOffset': (it.bottomOffsetFraction, usual.bottomOffsetFraction),
    'assRendering': (it.assRendering, usual.assRendering),
  });
}

String _argb(int color) => '#${color.toRadixString(16).padLeft(8, '0')}';

/// The [fields] whose value, the first of the two, is not the usual one.
String _changes(Map<String, (Object?, Object?)> fields) {
  String words(Object? value) => switch (value) {
    Enum(:final name) => name,
    double() => value.toStringAsFixed(2),
    List<String>() => value.join(' '),
    _ => '$value',
  };
  final changes = [
    for (final MapEntry(:key, value: (value, usual)) in fields.entries)
      if (words(value) != words(usual)) '$key ${words(value)}',
  ];
  return changes.isEmpty ? 'as usual' : changes.join(', ');
}

/// [stats] by name.
List<(String, String)> describeStats(PlaybackStats stats) => [
  (
    'video',
    [
      stats.videoDecoder ?? 'no decoder known',
      if (stats.hardwareVideo case final hardware?) _where(hardware),
      if (stats.videoBitrate case final rate?) _megabits(rate),
    ].join(', '),
  ),
  (
    'audio',
    [
      stats.audioDecoder ?? 'no decoder known',
      if (stats.audioBitrate case final rate?) _megabits(rate),
    ].join(', '),
  ),
  (
    'pictures',
    [
      if (stats.renderedFrames case final shown?) '$shown shown',
      '${stats.droppedFrames} dropped',
    ].join(', '),
  ),
  if (stats.bufferedBytes case final bytes?)
    ('memory', '${(bytes / (1 << 20)).toStringAsFixed(1)} MiB'),
  for (final MapEntry(:key, :value) in stats.extra.entries) (key, value),
];

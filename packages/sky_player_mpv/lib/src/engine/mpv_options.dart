import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../sky_player_mpv.dart';
import 'engine_cache.dart';
import 'host_info.dart';
import 'mpv_cache_plan.dart';
import 'mpv_subtitles.dart';
import 'request_headers.dart';

/// The options mpv starts with.
///
/// [fontsDir] is the package's own folder of fonts, and [platformOptions] are
/// what this machine needs: they win.
Map<String, String> startupOptions(
  MpvEngineConfig config,
  MpvHostInfo host, {
  String? fontsDir,
  Map<String, String> platformOptions = const {},
}) {
  final isWindows = host.platform == MpvPlatform.windows;
  final isLinux = host.platform == MpvPlatform.linux;
  final isWayland = isLinux && host.isWaylandSession;
  final hidesTitleBar = config.titleBar == MpvTitleBar.none;
  final fonts = config.fontsDir ?? fontsDir;
  return {
    // Nothing of an mpv the viewer may have: not its settings, its scripts or
    // what it remembers of a film. Nor any file that lies beside the film.
    'config': 'no',
    'load-scripts': 'no',
    'osc': 'no',
    'ytdl': 'no',
    'load-stats-overlay': 'no',
    'load-console': 'no',
    'load-commands': 'no',
    'load-auto-profiles': 'no',
    'load-select': 'no',
    'load-context-menu': 'no',
    'load-positioning': 'no',
    'terminal': 'no',
    'save-position-on-quit': 'no',
    'resume-playback': 'no',
    'autoload-files': 'no',
    'audio-file-auto': 'no',
    'sub-auto': 'no',
    'cover-art-auto': 'no',
    'audio-display': 'no',

    // mpv outlives its films, and stands still at the end of one.
    'idle': 'yes',
    'keep-open': 'yes',
    'keep-open-pause': 'no',
    'stop-screensaver': 'yes',
    // An address can turn out to be a list. What it names gets the same options,
    // even on another host. The port wants the headers on every request for a
    // source, and the extension that sets them also names the address. And what
    // may not name a file here must not name one there.
    'playlist-inherit-options': 'yes',
    // Every quality is a video track, on HLS as on DASH.
    'flatten-editions': 'yes',
    'audio-client-name': config.appName,

    // The window opens, moves and changes only when the engine says so.
    'force-window': 'no',
    'auto-window-resize': 'no',
    'keepaspect-window': 'no',
    'hidpi-window-scale': 'no',
    'drag-and-drop': 'no',
    'input-builtin-dragging': 'no',
    'taskbar-progress': 'no',
    'cursor-autohide': '1000',
    'wayland-app-id': config.appId,
    'x11-name': config.appId,
    // The edges mpv draws itself, where a press resizes the window. Only an mpv
    // built for Wayland knows this one.
    if (isLinux) 'wayland-edge-pixels-pointer': '8',
    // On X11 the bar stays: without it nobody could resize the window.
    if (hidesTitleBar && isWindows) 'title-bar': 'no',
    if (hidesTitleBar && isWayland) 'border': 'no',

    // Every key and click goes to the engine, and mpv acts on none.
    'input-default-bindings': 'no',
    'input-builtin-bindings': 'no',
    'input-vo-keyboard': 'yes',
    'input-cursor': 'yes',
    // A finger as Windows tells of it, and not as the mouse that Windows makes
    // of it: that one presses only once the finger has lifted or moved, so that
    // holding the picture did nothing. mpv makes a press of it at once.
    if (isWindows) 'native-touch': 'yes',
    'input-media-keys': 'no',
    'media-controls': isWindows ? 'yes' : 'no',
    'input-ar-delay': '400',
    'input-ar-rate': '15',
    'input-doubleclick-time': '300',
    'input-key-fifo-size': '64',
    'input-ime': 'no',
    'native-keyrepeat': 'no',

    // Only the engine draws on the picture, in its own font and with nothing
    // added to what it draws.
    'osd-level': '0',
    'osd-bar': 'no',
    'osd-on-seek': 'no',
    'osd-fonts-dir': ?fonts,
    'sub-fonts-dir': ?fonts,
    'osd-font': 'Instrument Sans',
    'osd-outline-size': '0',
    'osd-shadow-offset': '0',
    'osd-margin-x': '0',
    'osd-margin-y': '0',
    'osd-bold': 'no',

    // The picture. Without a graphics driver the processor draws it: slowly,
    // but the film plays.
    'vo': 'gpu-next,gpu',
    'gpu-sw': 'yes',
    'gpu-api': 'auto',
    'gpu-context': 'auto',
    'hwdec': 'auto-safe',
    'video-sync': 'display-resample',
    'interpolation': 'no',
    'target-colorspace-hint': 'auto',
    'tone-mapping': 'auto',
    'gamut-mapping-mode': 'auto',
    'hdr-compute-peak': 'auto',
    'target-peak': 'auto',
    'dither-depth': 'auto',
    'image-subs-hdr-peak': 'sdr',
    // With `config=no` mpv has no folder of its own for them.
    if (config.cacheDir case final folder?)
      'gpu-shader-cache-dir': EngineCache.shadersIn(folder),

    // See [SoundReturn].
    'audio-fallback-to-null': 'yes',
    'volume': '100',
    'volume-max': '200',

    // The engine picks the subtitle by the viewer's preferences. Until it has,
    // mpv must not go by the system's language, or show a forced one because it
    // matches the sound.
    'subs-match-os-language': 'no',
    'subs-fallback-forced': 'no',
    // A film's own subtitle styles and fonts stay. Only their size changes.
    'sub-ass-override': 'scale',
    'embeddedfonts': 'yes',
    // So many MB of drawn signs are kept. With what libass keeps by itself a
    // film full of moving ones costs 200 MB more and is no faster. The signs of
    // one picture may need more than this: they aren't drawn anew each time.
    'sub-bitmap-max-size': '64',
    // Of our own mpv alone, and what mpv has by itself. One that refuses it has a
    // single margin for both sides: see [subtitleMarginOptions].
    marginRight: '$ownMargin',
    // Of our own mpv alone as well: see [subtitleRoomOptions].
    roomLeft: '0',
    roomRight: '0',

    // The last one is for FFmpeg's own protocols, but not for RTMP and RTSP: mpv
    // leaves it out there. A server that takes a request over one of these, and
    // never answers, is given up by the film's judge alone.
    'tls-verify': 'yes',
    'cookies': 'no',
    'curl-connect-timeout': '10',
    'curl-max-retries': '5',
    'network-timeout': '15',
    // Of our own mpv alone: once a film is open, it waits for a server that is
    // lost, and for one that is silent for so many seconds, and asks again. After a
    // third of them it asks for the same beside the request, and sends that again if
    // the second one is answered first. Any other mpv refuses both, and a lost
    // connection is the end of the file there.
    'curl-patience': 'yes',
    'curl-silence-timeout': '15',
    // Another one refuses this, too. It is set for each change of the quality.
    'track-change-ahead': '0',

    // Our own mpv chooses the first quality by the screen, too: see [QualityLimit].
    QualityLimit.option: '0',

    // In memory only, since mpv's file on the disk never shrinks.
    'cache': 'auto',
    'cache-on-disk': 'no',
    'demuxer-seekable-cache': 'yes',
    'demuxer-donate-buffer': 'yes',
    'cache-pause': 'yes',

    ...platformOptions,
  };
}

/// The log level to ask mpv for, where the config says [asked]. With less than
/// `warn` the engine wouldn't learn why a stream failed, and beyond `info` mpv
/// logs headers and keys.
String mpvLogLevel(String asked) => switch (asked) {
  'info' || 'v' || 'debug' || 'trace' => 'info',
  _ => 'warn',
};

/// What to write while mpv runs so that it follows [options]. mpv has no part in
/// the options that are missing here.
Map<String, String> engineOptionSets(EngineOptions options) => {
  'hwdec': options.decoderMode == DecoderMode.swPlusHw ? 'no' : 'auto-safe',
  'tone-mapping': switch (options.toneMapping) {
    ToneMapping.auto => 'auto',
    ToneMapping.bt2390 => 'bt.2390',
    ToneMapping.spline => 'spline',
    ToneMapping.hable => 'hable',
    ToneMapping.mobius => 'mobius',
    ToneMapping.reinhard => 'reinhard',
    ToneMapping.bt2446a => 'bt.2446a',
  },
  'deinterlace': switch (options.deinterlace) {
    DeinterlaceMode.auto => 'auto',
    DeinterlaceMode.on => 'yes',
    DeinterlaceMode.off => 'no',
  },
  'af': switch (options.compressor) {
    null => '',
    final compressor => _compressorFilter(compressor),
  },
};

/// FFmpeg's compressor. Each value is held to what FFmpeg takes: with one beyond
/// that it refuses the whole filter, and mpv only logs it and plays on without.
String _compressorFilter(AudioCompressor compressor) {
  String held(double value, double min, double max) =>
      value.clamp(min, max).toStringAsFixed(2);
  return 'lavfi=[acompressor='
      'threshold=${held(compressor.thresholdDb, -60, 0)}dB:'
      'ratio=${held(compressor.ratio, 1, 20)}:'
      'attack=${held(compressor.attackMs, 0.01, 2000)}:'
      'release=${held(compressor.releaseMs, 0.01, 9000)}:'
      'makeup=${held(compressor.makeupDb, 0, 36)}dB]';
}

/// What [openPlan] says to a source: an [MpvOpenPlan] or an [MpvOpenRefused].
@immutable
sealed class MpvOpenAnswer {
  const MpvOpenAnswer();
}

/// How mpv opens a source. It holds addresses, cookies and keys: they go to mpv
/// and nowhere else.
final class MpvOpenPlan extends MpvOpenAnswer {
  const MpvOpenPlan({
    required this.address,
    required this.options,
    required this.cache,
  });

  /// The `url` of `loadfile`: an address, or the path of a file.
  final String address;

  /// The `options` of `loadfile`. mpv takes them back when the file ends.
  final Map<String, String> options;

  /// What [options] say of reading ahead, for the parts that change later.
  final MpvCachePlan cache;

  /// What mpv asks the server for, and how it reads the answer. What was opened
  /// for one plan serves another one with the same. It is a secret like the
  /// address.
  String get reads =>
      [address, for (final name in _reading) '${options[name]}'].join('\n');

  static const _reading = [
    'user-agent',
    'referrer',
    'http-header-fields',
    'cookies',
    'curl-silence-timeout',
    'demuxer',
    lavfFormat,
    'demuxer-lavf-o',
  ];

  @override
  String toString() => 'MpvOpenPlan';
}

/// mpv must not open this source.
final class MpvOpenRefused extends MpvOpenAnswer {
  const MpvOpenRefused(this.kind, this.message);

  /// Both for the `Failed` of it. The message names no address.
  final FailureKind kind;
  final String message;
}

/// What mpv goes by when it chooses the quality that a film begins with, beside the
/// bits a second that it may need.
@immutable
final class QualityLimit {
  const QualityLimit({required this.maxHeight, required this.enough});

  /// mpv's option for the [maxHeight]. An mpv that refuses it knows no such limit.
  static const option = 'vid-max-height';

  /// The tallest picture that may play, if there is such a limit.
  final int? maxHeight;

  /// For each screen the least width and height: a picture that has one of them is
  /// large enough, and no taller one plays than the smallest that is so for all.
  final List<(int, int)> enough;
}

/// What mpv is told that a source is.
enum OpenAs {
  /// What the source says of itself.
  said,

  /// HLS, whatever its address and its type say.
  hls,

  /// Anything mpv finds, a plain list of films too.
  list,
}

/// mpv's option for the format FFmpeg reads a file as, whatever it looks like. It
/// holds for a subtitle from outside as well, as long as it is set.
const lavfFormat = 'demuxer-lavf-format';

/// How mpv opens [source]. Files come from a [LocalSource] only, and network
/// addresses only from the others: a stranger's link must not name a file.
///
/// To open it once more at another place, ask again with that [start]. A source
/// that isn't what it says it is goes in again, [openAs] something else.
MpvOpenAnswer openPlan(
  PlaybackSource source,
  MpvHostInfo host, {
  Duration? start,
  required BufferBudget budget,
  TrackPreferences preferences = const TrackPreferences(),
  int? startBitrate,
  QualityLimit? limit,
  OpenAs openAs = OpenAs.said,
}) {
  final address = switch (source) {
    LocalSource(:final uri) => _pathOf(uri, host.platform),
    RemoteSource(:final uri) ||
    TorrentSource(streamUri: final uri) => _networkAddressOf(uri),
  };
  if (address == null) {
    return const MpvOpenRefused(
      FailureKind.unsupported,
      'The player does not open addresses of this kind.',
    );
  }

  final remote = source is RemoteSource ? source : null;
  final mediaType = switch (openAs) {
    OpenAs.said => remote?.mediaType ?? MediaType.progressive,
    OpenAs.hls => MediaType.hls,
    OpenAs.list => MediaType.progressive,
  };
  final isHttp =
      remote != null &&
      (remote.uri.isScheme('http') || remote.uri.isScheme('https'));
  final cache = MpvCachePlan(
    budget,
    isDash: mediaType == MediaType.dash,
    isLive: remote?.isLiveHint ?? false,
  );
  final TrackPreferences(:audioLanguages, :subtitleLanguages, :subtitles) =
      preferences;
  return MpvOpenPlan(
    address: address,
    cache: cache,
    options: {
      // For zero, too, mpv would seek before the first picture: it reads the index
      // at a file's end first, and the first part of a playlist twice.
      if (start != null && start > Duration.zero) 'start': mpvSeconds(start),
      ..._headerOptions(isHttp ? remote : null, mediaType),
      // Others have to send TorrServer a part before it can answer.
      if (source is TorrentSource) 'curl-silence-timeout': '180',
      // By itself mpv takes a playlist whose parts are refused for a list of
      // films, and asks for them one by one.
      if (mediaType != MediaType.progressive) 'demuxer': 'lavf',
      if (openAs == OpenAs.hls) lavfFormat: 'hls',
      'demuxer-lavf-o': [
        'seg_max_retry=3',
        // When HLS opens, mpv asks for the first segments of every quality. Two
        // of each at a time would share the line, and the picture came later.
        'http_multiple=0',
        // FFmpeg reads twenty pictures of each quality to find out how many a
        // second has. Three do, and the film opens in a third of the time.
        if (mediaType != MediaType.progressive) 'fpsprobesize=3',
        // FFmpeg opens a playlist without its last line three parts before its
        // end, and counts back from there where it begins. Many playlists round
        // the length of each part, and then a film's clock began at some minute.
        if (start != null) 'live_start_index=0',
        // FFmpeg asks for the endings of files alone. A playlist on this
        // computer names its key and its parts as it likes, one from the network
        // names no file at all.
        if (source is LocalSource)
          'allowed_extensions=ALL'
        else
          _networkProtocols,
        ..._keyOptions(remote?.clearKeys ?? const {}),
      ].join(','),

      // mpv's first guess at the tracks, until the engine has seen them. An
      // empty list of languages would be one with an empty language in it.
      'vid': 'auto',
      'aid': 'auto',
      'sid': subtitles == SubtitleSelection.auto ? 'auto' : 'no',
      'secondary-sid': 'no',
      if (audioLanguages.isNotEmpty) 'alang': _list(audioLanguages),
      if (subtitleLanguages.isNotEmpty) 'slang': _list(subtitleLanguages),
      'subs-fallback': 'default',
      'subs-with-matching-audio': 'yes',
      if (startBitrate != null)
        'hls-bitrate': '${math.min(startBitrate, _largestBitrate)}',
      if (limit != null) ...{
        QualityLimit.option: '${limit.maxHeight ?? 0}',
        'vid-enough': [
          for (final (width, height) in limit.enough) '${width}x$height',
        ].join(','),
      },

      ...cache.readAhead,
      'cache-pause-initial': 'yes',
      'cache-pause-wait': cache.startWait,
    },
  );
}

/// The path of the file [uri], or null when it is none.
String? _pathOf(Uri uri, MpvPlatform platform) {
  if (!uri.isScheme('file')) return null;
  try {
    final path = uri.toFilePath(windows: platform == MpvPlatform.windows);
    // mpv would open what stands before a zero byte.
    return path.contains('\x00') ? null : path;
  } on UnsupportedError {
    return null; // It names no path on this system.
  } on FormatException {
    return null; // It isn't UTF-8.
  }
}

/// The network address [uri], or null when mpv must not open it.
String? _networkAddressOf(Uri uri) {
  // Without the "//" of an authority mpv takes an address for a file's name.
  final mayOpen = _networkSchemes.contains(uri.scheme) && uri.hasAuthority;
  return mayOpen ? '$uri' : null;
}

/// The only schemes that reach mpv beside `file`. It knows many more, and a
/// stranger's link must not get to those: `edl`, for one, can name any file on
/// this computer.
const _networkSchemes = {
  'http',
  'https',
  'rtmp',
  'rtmpe',
  'rtmps',
  'rtmpt',
  'rtmpte',
  'rtmpts',
  'rtsp',
  'rtsps',
  'mms',
  'rtp',
  'udp',
};

/// What a stream from the network may open besides itself. Without this, a
/// playlist could name files on this computer, or on a stranger's server, which
/// on Windows then gets the viewer's login. FFmpeg holds a playlist it fetched
/// over HTTP to this very list, but here mpv fetches it. RTSP and RTP need the
/// list too: they open `tcp`, `udp` and `rtp` themselves.
///
/// The brackets keep mpv from taking each comma for the end of the option.
const _networkProtocols =
    'protocol_whitelist='
    '[http,https,tls,rtp,tcp,udp,crypto,httpproxy,data]';

/// The options that carry the headers of [source], or of none.
Map<String, String> _headerOptions(RemoteSource? source, MediaType mediaType) {
  String? userAgent;
  var referrer = '';
  final fields = <String, String>{
    // mpv takes compression for a film in one file too. Some servers then answer
    // with the whole file, whatever part it asks for, and no seek lands.
    if (source != null && mediaType == MediaType.progressive)
      'accept-encoding': 'Accept-Encoding: identity',
  };
  final headers = sendableHeaders(source?.headers ?? const {});
  for (final MapEntry(key: name, :value) in headers.entries) {
    switch (name.toLowerCase()) {
      case 'user-agent':
        userAgent = value;
      case 'referer':
        referrer = value;
      case 'host':
        break; // It would go to every other host, too.
      case final key:
        fields[key] = '$name: $value';
    }
  }
  return {
    // Left out, mpv says its own name. An empty one would send none at all, and
    // some servers refuse that.
    'user-agent': ?userAgent,
    'referrer': referrer,
    'http-header-fields': _list(fields.values),
    // Some servers set a cookie and send the player to the same address again until
    // it brings that along. mpv does so within one request. Beside a cookie of the
    // source's own it would be a second Cookie header, which not all servers read.
    if (source != null && !fields.containsKey('cookie')) 'cookies': 'yes',
  };
}

/// FFmpeg's options for [clearKeys]. A pair that isn't one is left out: a comma
/// in it would begin an option of its own.
List<String> _keyOptions(Map<String, String> clearKeys) {
  final pairs = [
    for (final MapEntry(key: id, value: key) in clearKeys.entries)
      if (_hexKey.hasMatch(id) && _hexKey.hasMatch(key)) (id, key),
  ];
  return [
    if (pairs.isNotEmpty) 'cenc_decryption_key=${pairs.first.$2}',
    if (pairs.length > 1)
      'cenc_decryption_keys='
          '${[for (final (id, key) in pairs) '$id=$key'].join(':')}',
  ];
}

final _hexKey = RegExp(r'^[0-9a-fA-F]{32}$');

/// [items] as the one text that mpv reads as a list. A comma inside an item gets
/// a backslash before it. Nothing else has a meaning there, but a backslash at
/// the end of an item would join it to the next: a space behind it prevents
/// that, and HTTP doesn't count it.
String _list(Iterable<String> items) => [
  for (final item in items)
    '${item.replaceAll(',', r'\,')}${item.endsWith(r'\') ? ' ' : ''}',
].join(',');

/// The largest `hls-bitrate` mpv takes. To mpv it means the best there is.
const _largestBitrate = 0x7fffffff;

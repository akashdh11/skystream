import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data' show BytesBuilder, Uint8List;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        isArchive,
        isPlaylist,
        isWebPage,
        kProbeSniffBytes,
        triageChallengeBody,
        triageChallengeHeaders,
        triageChallengePage;

import 'clearance/clearance_interceptor.dart' show ClearanceExtra;
import 'dio_client_provider.dart';

part 'link_probe_service.g.dart';

@Riverpod(keepAlive: true)
LinkProbeService linkProbeService(Ref ref) =>
    LinkProbeService(ref.watch(dioClientProvider));

/// One rendition advertised inside an HLS master playlist, or one video
/// Representation of a DASH manifest.
class HlsVariant {
  final int? width;
  final int? height;
  final int? bandwidth;
  const HlsVariant({this.width, this.height, this.bandwidth});
}

final RegExp _resolutionRe = RegExp(r'RESOLUTION=(\d+)x(\d+)');
final RegExp _bandwidthRe = RegExp(r'(?<![-A-Z])BANDWIDTH=(\d+)');

/// The variants an HLS master playlist lists, in its order: one per
/// `#EXT-X-STREAM-INF` line. An I-frame playlist
/// (`#EXT-X-I-FRAME-STREAM-INF`) is trick play, not something to watch, and
/// a media playlist lists none.
List<HlsVariant> hlsVariantsOf(String playlist) {
  final variants = <HlsVariant>[];
  for (final line in playlist.split('\n')) {
    if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
    final res = _resolutionRe.firstMatch(line);
    final bandwidth = _bandwidthRe.firstMatch(line);
    variants.add(
      HlsVariant(
        width: res == null ? null : int.tryParse(res.group(1)!),
        height: res == null ? null : int.tryParse(res.group(2)!),
        bandwidth: bandwidth == null ? null : int.tryParse(bandwidth.group(1)!),
      ),
    );
  }
  return variants;
}

final RegExp _adaptationSetRe = RegExp(
  r'<AdaptationSet\b([^>]*?)(?:/>|>(.*?)</AdaptationSet>)',
  dotAll: true,
);
final RegExp _representationRe = RegExp(r'<Representation\b([^>]*)>');
final RegExp _trickModeRe = RegExp(
  r'<EssentialProperty\b[^>]*dashif\.org/guidelines/trickmode',
);

/// The value of the attribute [name] in a tag's [attributes], in either
/// quotes.
String? _attributeOf(String attributes, String name) {
  final match = RegExp('(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')')
      .firstMatch(attributes);
  return match == null ? null : match.group(1) ?? match.group(2);
}

/// The video AdaptationSets a DASH manifest lists, each as its video
/// Representations, in its order across its periods. Trick play is not
/// something to watch, whatever a set's role is otherwise. A Representation
/// takes its AdaptationSet's height and type when it names none; audio,
/// subtitles and thumbnail tiles are no video.
///
/// Read as text, as the proxy's manifest rewrite reads it: a live manifest
/// can be 300 KB.
List<List<HlsVariant>> dashVideoSetsOf(String manifest) {
  final sets = <List<HlsVariant>>[];
  for (final set in _adaptationSetRe.allMatches(manifest)) {
    final setAttributes = set.group(1)!;
    final body = set.group(2) ?? '';
    if (_trickModeRe.hasMatch(body)) continue;
    final setMime = _attributeOf(setAttributes, 'mimeType');
    final setHeight = _attributeOf(setAttributes, 'height');
    final setVideo = _attributeOf(setAttributes, 'contentType') == 'video';
    final variants = <HlsVariant>[];
    for (final representation in _representationRe.allMatches(body)) {
      final attributes = representation.group(1)!;
      final mime = _attributeOf(attributes, 'mimeType') ?? setMime;
      if (!(mime == null ? setVideo : mime.startsWith('video/'))) continue;
      final height = _attributeOf(attributes, 'height') ?? setHeight;
      final bandwidth = _attributeOf(attributes, 'bandwidth');
      variants.add(
        HlsVariant(
          height: height == null ? null : int.tryParse(height),
          bandwidth: bandwidth == null ? null : int.tryParse(bandwidth),
        ),
      );
    }
    if (variants.isNotEmpty) sets.add(variants);
  }
  return sets;
}

/// How a height reads in the source lists and the player's Quality tab:
/// `4K`, `2K`, else `1080p`.
String resolutionLabelFor(int height) {
  if (height >= 2160) return '4K';
  if (height >= 1440) return '2K';
  return '${height}p';
}

/// What a test of a link found ([LinkProbeService.test]).
enum LinkTestOutcome {
  /// It answers with something to play.
  works,

  /// It does, and it can only be played from its start: its server sends no
  /// part of the file.
  unseekable,

  /// It answers with a web page.
  notVideo,

  /// Its server answers with an error number ([LinkTestResult.status]).
  refused,

  /// Its server can't be reached, or hung up.
  unreachable,

  /// Its server gave no answer in time.
  timedOut,

  /// Nobody knows, and it may well play: its site wants a check first, or
  /// refused a request that went without what proves who asks; its server is
  /// busy; or the test was ended.
  untested,
}

/// A test's answer. It holds no address, and nothing a server or an error
/// said, which can hold one.
@immutable
class LinkTestResult {
  const LinkTestResult(this.outcome, {this.status, this.height, this.bytes});

  final LinkTestOutcome outcome;

  /// The error number, for [LinkTestOutcome.refused].
  final int? status;

  /// The height of its best picture, as people name one: 1080 for a film of
  /// 1920x800, whose black bars were cut off. Null when the link doesn't say:
  /// only a playlist does.
  final int? height;

  /// Its size in bytes; null when its server names none, and for a playlist,
  /// whose own size is no film's.
  final int? bytes;

  @override
  bool operator ==(Object other) =>
      other is LinkTestResult &&
      other.outcome == outcome &&
      other.status == status &&
      other.height == height &&
      other.bytes == bytes;

  @override
  int get hashCode => Object.hash(outcome, status, height, bytes);

  @override
  String toString() =>
      'LinkTestResult(${outcome.name}, status: $status, height: $height, '
      'bytes: $bytes)';
}

/// The heights a picture is named by, each with the least width of one: a
/// width a little under the usual one is still that picture's.
const List<(int width, int height)> _heightsByWidth = [
  (3648, 2160),
  (2432, 1440),
  (1824, 1080),
  (1216, 720),
  (811, 480),
  (608, 360),
];

/// The height [variant]'s picture is named by, its own lines or its width's
/// height, whichever is more: a film keeps its width when its black bars are
/// cut off, so 1920x800 is 1080, and an old one loses it, so 1440x1080 is too.
/// Null when the playlist names no size.
int? _heightOf(HlsVariant variant) {
  final HlsVariant(:width, :height) = variant;
  if (width == null || height == null) return null;
  for (final (least, named) in _heightsByWidth) {
    if (width >= least) return max(height, named);
  }
  return height;
}

/// An answer to a test's request, its body read no further than need be.
class _Answer {
  _Answer(this._response, {required this.isAway})
    : _chunks = StreamIterator(_response.data!.stream);

  final Response<ResponseBody> _response;

  /// Whether the way to it led away from the link's own site.
  final bool isAway;

  final StreamIterator<Uint8List> _chunks;
  final _read = BytesBuilder(copy: false);

  /// Whether the body ended within what was read.
  bool isWhole = false;

  /// The address it came from.
  Uri get from => _response.realUri;

  int get status => _response.statusCode ?? 0;

  String? header(String name) => _response.headers[name]?.join('\n');

  /// Its first [most] bytes, or all of it when it is shorter.
  Future<Uint8List> upTo(int most) async {
    while (!isWhole && _read.length < most) {
      if (await _chunks.moveNext()) {
        _read.add(_chunks.current);
      } else {
        isWhole = true;
      }
    }
    final read = _read.toBytes();
    return read.length <= most ? read : Uint8List.sublistView(read, 0, most);
  }

  /// [upTo], as text.
  Future<String> textUpTo(int most) async =>
      utf8.decode(await upTo(most), allowMalformed: true);

  /// Whether its site wants a check first, as its headers say, or its page
  /// where they leave it open.
  Future<bool> get isCheck async {
    var triage = triageChallengeHeaders(status, header);
    if (triage == ChallengeTriage.unsure) {
      triage = triageChallengeBody(await textUpTo(_checkMost));
    }
    return triage == ChallengeTriage.challenge;
  }

  /// Whether it is a check that a site answers with as if all were well.
  Future<bool> get isCheckPage async =>
      triageChallengePage(status, header, await textUpTo(_checkMost)) ==
      ChallengeTriage.challenge;

  /// How much of a web page is read to tell a site's check from it: a check's
  /// marks are in the page's head.
  static const int _checkMost = 16 * 1024;
}

/// The requests of one test. They go out as the player's do (its
/// `checkSource`), one at a time: the next one hangs up on the last.
class _Requests {
  _Requests(this._dio, this._headers);

  final Dio _dio;

  /// The link's own headers. Every request to its own site has them.
  final Map<String, String> _headers;

  /// The headers that any site may have: what a browser sends to all of them.
  static final RegExp _forAnySite = RegExp(
    r'^(user-agent|accept(-.+)?|range|origin|sec-(fetch|ch)-.+|connection'
    r'|cache-control|pragma|dnt|upgrade-insecure-requests)$',
    caseSensitive: false,
  );

  /// The [_headers] for another site than the link's own. One that no browser
  /// sends may prove who asks, whatever it is called, so it stays behind; and of
  /// the page the link is on only the site goes there, as a browser has it.
  late final Map<String, String> _headersAway = {
    for (final MapEntry(:key, :value) in _headers.entries)
      if (_forAnySite.hasMatch(key))
        key: value
      else if (key.toLowerCase() == 'referer')
        key: ?_siteOf(value),
  };

  /// The site of [page], or null when it names none; [page] as it is written
  /// when that says no more.
  static String? _siteOf(String page) {
    final uri = Uri.tryParse(page.trim());
    if (uri == null || uri.host.isEmpty) return null;
    if (!uri.isScheme('http') && !uri.isScheme('https')) return null;
    final site = '${uri.origin}/';
    return '$uri' == uri.origin || '$uri' == site ? page : site;
  }

  /// The most redirects followed to an answer.
  static const int _redirectsMost = 5;

  var _last = CancelToken();
  bool _isOver = false;

  /// Whether a site on the way went without something that may prove who asks: a
  /// cookie of the person's that its clearance holds, or a header of the link's
  /// own that is for another site.
  bool keptProofBack = false;

  /// What [link] leads to, or its first kilobyte when it is [ranged].
  Future<_Answer> get(Uri link, {bool ranged = false}) =>
      _follow(link, ranged: ranged, isAway: false);

  /// All of what [answer] began.
  Future<_Answer> whole(_Answer answer) =>
      _follow(answer.from, ranged: false, isAway: answer.isAway);

  /// Redirects are followed here. dart:io would give the next stop an agent of
  /// its own in place of the link's, and none of the cookies of the check there.
  ///
  /// Once they lead to another site, what proves who asks stays behind, as with
  /// a browser and curl, and is not taken up again: the rest of the way is of
  /// that site's choosing.
  Future<_Answer> _follow(
    Uri start, {
    required bool ranged,
    required bool isAway,
  }) async {
    var stop = start;
    var away = isAway;
    for (var left = _redirectsMost; ; left--) {
      final answer = await _send(stop, ranged: ranged, isAway: away);
      final next = answer.header('location');
      if (left == 0 ||
          next == null ||
          !const {301, 302, 303, 307, 308}.contains(answer.status)) {
        return answer;
      }
      final to = answer.from.resolve(next);
      if (!to.isScheme('http') && !to.isScheme('https')) return answer;
      away = away || !_isSameSite(stop, to);
      stop = to;
    }
  }

  /// Whether [to] is the site of [from], or the same over TLS.
  static bool _isSameSite(Uri from, Uri to) =>
      from.host == to.host &&
      (from.scheme == to.scheme && from.port == to.port ||
          from.isScheme('http') && from.port == 80 && to.port == 443);

  Future<_Answer> _send(
    Uri url, {
    required bool ranged,
    required bool isAway,
  }) async {
    _last.cancel();
    _last = CancelToken();
    if (_isOver) _last.cancel();
    final headers = isAway ? _headersAway : _headers;
    if (!mapEquals(headers, _headers)) keptProofBack = true;
    final response = await _dio.getUri<ResponseBody>(
      url,
      cancelToken: _last,
      options: Options(
        // A range the link names itself is the one that is asked for.
        headers: {
          if (ranged) 'Range': 'bytes=0-${kProbeSniffBytes - 1}',
          ...headers,
        },
        responseType: ResponseType.stream,
        followRedirects: false,
        validateStatus: (_) => true,
        extra: {
          ClearanceExtra.linkTest: true,
          ClearanceExtra.checkCookiesOnly: true,
          ClearanceExtra.keepUserAgent: _headers.keys.any(
            (name) => name.toLowerCase() == 'user-agent',
          ),
        },
      ),
    );
    if (response.requestOptions.extra[ClearanceExtra.cookiesLeftOut] == true) {
      keptProofBack = true;
    }
    return _Answer(response, isAway: isAway);
  }

  /// Ends the last request, and asks nothing more. Nothing else ends a body
  /// that is not read to its end: Dio takes it in all the same.
  void hangUp() {
    _isOver = true;
    _last.cancel();
  }
}

/// Tests a link before a person commits to it: whether it plays, how big it is,
/// and how high the best picture of an HLS playlist is.
class LinkProbeService {
  LinkProbeService(this._dio);

  final Dio _dio;

  /// The most a [test] takes, all of it.
  static const Duration testLimit = Duration(seconds: 8);

  /// How much of a playlist a [test] reads for the pictures it lists.
  static const int _playlistMost = 64 * 1024;

  /// Tests the link at [url], with the [headers] it needs, for a list a person
  /// looks at (4A-R11): whether it answers with something to play, and what it
  /// says of its picture and its size.
  ///
  /// It asks for the link's first kilobyte, reads no more than it must, and
  /// then hangs up. [testLimit] is for the whole of it, and [scope]'s cancel
  /// ends it at once. It never throws, and nothing is kept of it: the next test
  /// asks the server again.
  ///
  /// **It asks as the player's own check does** (its `checkSource`), so that a
  /// link that plays is not told dead: [headers], an agent among them, go to
  /// every stop of a redirect, and a server that refuses a part of a file is
  /// asked once more for all of it. But no person asked for that link, so a test
  /// opens no browser, of the cookies a site's clearance holds it sends a
  /// check's alone, never a sign-in, and what may prove who asks among [headers]
  /// goes to the link's own site alone: one that then doesn't answer with
  /// something to play is [LinkTestOutcome.untested].
  Future<LinkTestResult> test(
    String url, {
    Map<String, String>? headers,
    required CallScope scope,
  }) async {
    final done = Completer<LinkTestResult>();
    void end(LinkTestResult result) {
      if (!done.isCompleted) done.complete(result);
    }

    var atLimit = const LinkTestResult(LinkTestOutcome.timedOut);
    final limit = Timer(testLimit, () => end(atLimit));
    // A scope of the test's own, so that [scope] keeps nothing of it after.
    final watch = CallScope(parent: scope);
    unawaited(
      watch.whenCancelled.then(
        (_) => end(const LinkTestResult(LinkTestOutcome.untested)),
      ),
    );
    final requests = _Requests(_dio, headers ?? const {});
    unawaited(_test(url, requests, (known) => atLimit = known).then(end));

    final result = await done.future;
    limit.cancel();
    watch.detach();
    requests.hangUp();
    return result;
  }

  /// The statuses a server answers with that has the whole file and refuses a
  /// part of it.
  static const Set<int> _refusesParts = {400, 403, 405, 416, 501};

  /// [test]'s work, through [requests], which end it as they are hung up on. It
  /// tells [playable] that the link plays when it has yet to find out how high
  /// its picture is.
  Future<LinkTestResult> _test(
    String url,
    _Requests requests,
    void Function(LinkTestResult known) playable,
  ) async {
    const untested = LinkTestResult(LinkTestOutcome.untested);
    try {
      final uri = Uri.parse(url);
      var answer = await requests.get(uri, ranged: true);
      if (_refusesParts.contains(answer.status) && !await answer.isCheck) {
        answer = await requests.get(uri);
      }
      final status = answer.status;
      final isBusy = status == 408 || status == 429 || status >= 500;
      if (isBusy || await answer.isCheck) return untested;
      if (status < 200 || status > 299) {
        // A site that misses something says so in its own way: with a 404, or
        // with the way back to where the link began.
        return requests.keptProofBack
            ? untested
            : LinkTestResult(LinkTestOutcome.refused, status: status);
      }

      final type = answer.header(Headers.contentTypeHeader)?.toLowerCase();
      final isPart = status == 206;
      // `bytes 0-1023/<size>`, or `/*` when the server doesn't know.
      final size = isPart
          ? int.tryParse(answer.header('content-range')?.split('/').last ?? '')
          : int.tryParse(answer.header(Headers.contentLengthHeader) ?? '');
      final seeks =
          isPart || (answer.header('accept-ranges') ?? '').contains('bytes');
      final asFile = LinkTestResult(
        seeks ? LinkTestOutcome.works : LinkTestOutcome.unseekable,
        bytes: size,
      );
      final Uint8List head;
      if (!(type ?? '').startsWith('video/')) {
        head = await answer.upTo(kProbeSniffBytes);
      } else if (isPart) {
        // A video is taken at its word, and none of it read.
        head = Uint8List(0);
      } else {
        playable(asFile);
        head = await _headOfWhole(answer);
      }
      if (isWebPage(type, head)) {
        // It can be the page to sign in on.
        return requests.keptProofBack || await answer.isCheckPage
            ? untested
            : const LinkTestResult(LinkTestOutcome.notVideo);
      }
      if (isArchive(head)) {
        return const LinkTestResult(LinkTestOutcome.notVideo);
      }

      if (isPlaylist(uri, type, head)) {
        const works = LinkTestResult(LinkTestOutcome.works);
        playable(works);
        final height = await _bestHeightIn(
          answer,
          isWhole: !isPart || size != null && size <= kProbeSniffBytes,
          whole: () => requests.whole(answer),
        );
        return LinkTestResult(works.outcome, height: height);
      }
      return asFile;
    } on DioException catch (error) {
      return LinkTestResult(switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => LinkTestOutcome.timedOut,
        _ => LinkTestOutcome.unreachable,
      });
    } on Object {
      return const LinkTestResult(LinkTestOutcome.unreachable);
    }
  }

  /// The first bytes of [answer], sent whole as a video. Hosts send playlists
  /// under any type, and those whole, as they do a file they serve no parts of:
  /// only this tells the two apart, for the player too. Nothing more is read once
  /// it can't be a playlist, and what stands still or breaks off is a video.
  static Future<Uint8List> _headOfWhole(_Answer answer) async {
    try {
      final first = await answer.upTo(1).timeout(_headWait);
      if (first.isEmpty || !_beforeText.contains(first.single)) return first;
      return await answer.upTo(kProbeSniffBytes).timeout(_headWait);
    } on Object {
      return Uint8List(0);
    }
  }

  /// How long that waits, as the player does.
  static const Duration _headWait = Duration(seconds: 3);

  /// What a text can begin with that is a playlist: `#EXTM3U` or a tag, with a
  /// byte order mark or white space before it.
  static const Set<int> _beforeText = {
    0x23,
    0x3C,
    0xEF,
    0x20,
    0x09,
    0x0A,
    0x0D,
  };

  /// The height of the best picture the HLS playlist starting at [start] lists,
  /// or null when it lists none, as a playlist of one picture's segments
  /// doesn't. Unless [isWhole], [start] is only a part of it, and [whole] asks
  /// for all.
  static Future<int?> _bestHeightIn(
    _Answer start, {
    required bool isWhole,
    required Future<_Answer> Function() whole,
  }) async {
    try {
      var text = (await start.textUpTo(kProbeSniffBytes)).trimLeft();
      // Only a list of pictures says it, which comes before any segment. A
      // DASH manifest is not read for it, as v2 didn't.
      if (!text.startsWith('#EXTM3U') || text.contains('#EXTINF')) return null;
      final all = isWhole ? start : await whole();
      text = await all.textUpTo(_playlistMost);
      // A line cut in two would name another size.
      if (!all.isWhole) text = text.substring(0, text.lastIndexOf('\n') + 1);
      final heights = [for (final v in hlsVariantsOf(text)) ?_heightOf(v)];
      return heights.isEmpty ? null : heights.reduce(max);
    } on Object {
      // It plays all the same: its first kilobyte came.
      return null;
    }
  }
}

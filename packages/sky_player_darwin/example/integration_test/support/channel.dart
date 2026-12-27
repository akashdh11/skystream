// A live channel of a test's own, cut from the segments of the test ladder. So
// nothing has to be encoded, and it breaks when the test says so.
import 'dart:async';
import 'dart:io';

import 'fetcher.dart';

/// What was asked of a channel, and what it answered. [status] is null where it
/// said nothing at all. Of the headers it holds names and no value: whether there
/// was an `Authorization`, and which of [Channel.requires] it came without.
typedef Ask = ({
  Duration at,
  String path,
  int? status,
  bool hasAuthorization,
  Set<String> lacks,
});

/// One line of the playlist, and the ladder's segment behind it.
typedef _Segment = ({int number, int part, DateTime date, bool isBreak});

final class Channel {
  Channel._(
    this._server,
    this._media,
    this.length,
    this.dates,
    this.isEvent,
    this.isYoung,
    this.reusesAddresses,
    this.requires,
    this._folder,
    this._parts,
    this._nextNumber,
  ) : _port = _server.port {
    _listen();
    // What was there before anybody tuned in.
    _grow(before: length);
  }

  /// [media] gives the address of a file below `tool/qoe/media`. The playlist has
  /// [length] segments of six seconds each; an [isEvent] keeps them all. Whoever
  /// asks for anything without the headers that it [requires], or with others'
  /// values in them, is refused with 403. [picture] is the folder of another film
  /// to cut from, with [parts] segments. The first segment that anybody sees has
  /// the number [first]. One that [isYoung] keeps them all too, and nothing says
  /// so. Where it [reusesAddresses], a segment's says no more than its number, and
  /// once the encoder has started anew something else stands behind it.
  static Future<Channel> open(
    Uri Function(String path) media, {
    int length = 5,
    bool dates = true,
    bool isEvent = false,
    bool isYoung = false,
    bool reusesAddresses = false,
    int port = 0,
    Map<String, String> requires = const {},
    String picture = 'hls/v480',
    int parts = 100,
    int first = 0,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    return Channel._(
      server,
      media,
      length,
      dates,
      isEvent,
      isYoung,
      reusesAddresses,
      requires,
      picture,
      parts,
      first,
    );
  }

  static const segment = Duration(seconds: 6);

  final Uri Function(String path) _media;
  final int length;
  final bool dates;
  final bool isEvent;
  final bool isYoung;
  final bool reusesAddresses;
  final Map<String, String> requires;
  final String _folder;
  final int _parts;

  HttpServer _server;

  /// The same one after the channel was gone for a while.
  final int _port;
  final _fetcher = Fetcher();
  final _clock = Stopwatch()..start();

  final _segments = <_Segment>[];

  /// Until when segments have been cut, on [_clock].
  Duration _cut = Duration.zero;
  int _nextNumber;
  int _nextPart = 0;
  bool _breaksNext = false;

  /// How many lines with a break have left the playlist.
  int _breaksGone = 0;

  Duration _stoppedUntil = Duration.zero;
  Duration _silentUntil = Duration.zero;
  ({Duration until, Duration each})? _delay;
  ({Duration until, int status, Pattern what})? _refusal;
  bool _isOver = false;
  bool _isClosed = false;

  /// Everything that was asked, in its order.
  final asked = <Ask>[];

  Duration get _now => _clock.elapsed;

  Uri _uri(String path) =>
      Uri(scheme: 'http', host: '127.0.0.1', port: _port, path: '/$path');

  /// The picture and the sound apart, in one quality.
  Uri get uri => _uri('master.m3u8');

  /// The picture's own playlist, which says of no codec.
  Uri get picture => _uri('picture.m3u8');

  /// The sound alone.
  Uri get radio => _uri('sound.m3u8');

  // What a test can have it do.

  /// The encoder stands for [time], and goes on where it stopped.
  void stops(Duration time) => _stoppedUntil = _now + time;

  /// Every request waits for [time], and nobody hears why.
  void isSilent(Duration time) => _silentUntil = _now + time;

  /// For [time] each answer comes only after [each].
  void isSlow(Duration each, Duration time) =>
      _delay = (until: _now + time, each: each);

  /// For [time] whatever has [what] in its path is answered with [status].
  void refuses(int status, Duration time, {Pattern what = ''}) =>
      _refusal = (until: _now + time, status: status, what: what);

  /// Nobody listens for [time]. The channel goes on meanwhile.
  Future<void> isGone(Duration time) async {
    await _server.close(force: true);
    await Future<void>.delayed(time);
    if (_isClosed) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
    _listen();
  }

  /// The encoder starts anew and nothing says so: its numbers begin at 0, its
  /// clock at the ladder's [part], and there are only [segments] segments yet.
  void startsAnew({int segments = 3, int part = 40}) {
    _segments.clear();
    _breaksGone = 0;
    _nextNumber = 0;
    _nextPart = part;
    _cut = _now;
    _grow(before: segments);
  }

  /// [parts] of the ladder are left out, and nothing says so: the numbers go on,
  /// the clock jumps.
  void skips(int parts) => _nextPart = (_nextPart + parts) % _parts;

  /// Something else comes, by a clock of its own. The playlist says so.
  void breaks() {
    _nextPart = (_nextPart + 30) % _parts;
    _breaksNext = true;
  }

  /// The last segment is there.
  void ends() => _isOver = true;

  Future<void> close() async {
    _isClosed = true;
    await _server.close(force: true);
    await _fetcher.close();
  }

  void _listen() => _server.listen((it) => unawaited(_answer(it)));

  void _add(DateTime date) {
    _segments.add((
      number: _nextNumber++,
      part: _nextPart,
      date: date,
      isBreak: _breaksNext,
    ));
    _nextPart = (_nextPart + 1) % _parts;
    // The ladder begins again, and its clock with it.
    _breaksNext = _nextPart == 0;
  }

  void _grow({int before = 0}) {
    final now = DateTime.now().toUtc();
    for (var i = before; i > 0; i--) {
      _add(now.subtract(segment * i));
    }
    if (_stoppedUntil > _cut) {
      // The one that was half done is done later.
      final stood = _stoppedUntil < _now ? _stoppedUntil : _now;
      if (_isStanding || stood > _cut) _cut = stood;
    }
    while (!_isOver && _cut + segment <= _now) {
      _cut += segment;
      _add(now.subtract(_now - _cut + segment));
    }
    while (!isEvent && !isYoung && _segments.length > length) {
      if (_segments.removeAt(0).isBreak) _breaksGone++;
    }
  }

  bool get _isStanding => _now < _stoppedUntil;

  String _playlist(String folder) {
    _grow();
    final text = StringBuffer('''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:7
#EXT-X-MEDIA-SEQUENCE:${_segments.first.number}
#EXT-X-DISCONTINUITY-SEQUENCE:$_breaksGone
''');
    if (isEvent) text.writeln('#EXT-X-PLAYLIST-TYPE:EVENT');
    for (final it in _segments) {
      if (it.isBreak) text.writeln('#EXT-X-DISCONTINUITY');
      if (dates) {
        text.writeln('#EXT-X-PROGRAM-DATE-TIME:${it.date.toIso8601String()}');
      }
      // The number is in the address: what comes round again is another segment.
      final name = reusesAddresses ? 'segment.ts' : _name(it);
      text.writeln('#EXTINF:6.000,\n$folder/${it.number}/$name');
    }
    if (_isOver) text.writeln('#EXT-X-ENDLIST');
    return '$text';
  }

  static String _name(_Segment it) => 'seg${'${it.part}'.padLeft(3, '0')}.ts';

  static const _master = '''
#EXTM3U
#EXT-X-VERSION:4
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,CHANNELS="2",URI="sound.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=1700000,RESOLUTION=854x480,CODECS="avc1.4d401f,mp4a.40.2",AUDIO="aud"
picture.m3u8
''';

  Future<void> _answer(HttpRequest request) async {
    final path = request.uri.path.substring(1);
    final at = _now;
    final response = request.response;
    final lacks = {
      for (final MapEntry(key: name, :value) in requires.entries)
        if (!(request.headers[name] ?? []).any((it) => it.contains(value)))
          name,
    };
    void log(int? status) => asked.add((
      at: at,
      path: path,
      status: status,
      hasAuthorization: request.headers['authorization'] != null,
      lacks: lacks,
    ));
    var status = 200;
    try {
      while (_now < _silentUntil) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (_delay case (:final until, :final each) when _now < until) {
        await Future<void>.delayed(each);
      }
      if (lacks.isNotEmpty) {
        response.statusCode = status = HttpStatus.forbidden;
        await response.close();
      } else if (_refusal case (:final until, status: final no, :final what)
          when _now < until && path.contains(what)) {
        status = no;
        response.statusCode = no;
        await response.close();
      } else if (path.endsWith('.m3u8')) {
        response.headers
          ..set('content-type', 'application/vnd.apple.mpegurl')
          ..set('cache-control', 'no-store');
        response.write(switch (path) {
          'master.m3u8' => _master,
          'sound.m3u8' => _playlist('aud_eng'),
          _ => _playlist('v480'),
        });
        await response.close();
      } else {
        final [folder, number, named] = path.split('/');
        final name = reusesAddresses
            ? _name(_segments.firstWhere((it) => '${it.number}' == number))
            : named;
        final from = folder == 'v480' ? _folder : 'hls/$folder';
        final answer = await (await _fetcher.ask(_media('$from/$name')))
            .close();
        response
          ..statusCode = status = answer.statusCode
          ..contentLength = answer.contentLength;
        response.headers.set('content-type', 'video/mp2t');
        await answer.pipe(response);
      }
      log(status);
    } on Exception {
      // The player has gone away in the middle, or the channel has.
      log(null);
    }
  }
}

/// The posters, backdrops and logo the perf suites show, and the silence the
/// memory tour's player plays, served from the test's own process, so a run
/// needs no network.
library;

import 'dart:convert' show ByteConversionSink;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show HSVColor;

/// A loopback HTTP server of posters, backdrops and one logo, and of one silent
/// WAV. The pictures are PNGs, but for the backdrops of a server that is started
/// with JPEGs.
///
/// Poster `i` is at `<baseUrl>/poster/<i>.png`: [sourceWidth] × [_height]
/// pixels of one colour, of hue `i × 7°`. Backdrop `i` is at
/// `<baseUrl>/backdrop/<i>.png`: [backdropWidth] × [backdropHeight] pixels of
/// one colour, of hue `200 + i × 40°` (plan 3C, Ruling 3C-39). With JPEGs it is
/// at `<baseUrl>/backdrop/<i>.jpg` instead, [jpegWidth] × [jpegHeight] pixels of
/// the same colour, and the backdrops' other addresses answer with it too. The
/// WAV is at `<baseUrl>/media/silence.wav`: 10 s of 8 kHz, 16-bit mono silence,
/// the media the memory tour opens the player on. Every poster, backdrop and the
/// WAV are made in [start], so no measurement window pays for making one: a
/// request is answered with bytes that are already made.
///
/// It serves TMDB's art addresses too (plan 3H, Ruling 3H-15), for a TMDB
/// client whose endpoints' images are [tmdbImages]: a poster address,
/// `<tmdbImages>/<width>/poster/<m|t><id>.png`, the art path `TmdbStandIn`
/// gives a film or a series, is poster `id % count`, at each of TMDB's poster
/// widths but `original`, `w92` to `w780`.
///
/// Since plan 3F (Ruling 3F-26) it serves the rest of the art Explore shows:
/// - **TMDB's backdrops,** `<tmdbImages>/<width>/backdrop/<m|t><id>.png`, at
///   each of TMDB's backdrop widths but `original`, `w300` to `w1280`:
///   backdrop `id % backdrops`, while the server has any;
/// - **TMDB's PNG logos,**
///   `<tmdbImages>/<width>/logo/<m|t><id>-<en|kn|textless>.png`, the PNGs
///   `TmdbStandIn` lists, at each of TMDB's logo widths but `original`, `w45`
///   to `w500`: one made-up logo, [logoWidth] × [logoHeight] pixels of one
///   colour, whatever the title. The Hindi SVG it lists too is a 404, so a
///   hero in Hindi opens on the kit's grey box, not on its title as text;
/// - **AniList's art** under [aniListArt], at the paths `AniListStandIn`
///   gives once it is started with it: a cover, `cover/<id>.png` or
///   `cover/<id>-large.png`, is poster `id % count`; a banner,
///   `banner/<id>.jpg`, and ani.zip's fanart, `fanart/<id>.jpg`, are backdrop
///   `id % backdrops`, while the server has any; ani.zip's clear logo,
///   `clearlogo/<id>.png`, is the logo. Each is labelled as what its bytes
///   are, whatever its path ends in.
///
/// Since plan 3S (Task 3S-13) it serves an add-on's art too, under
/// [stremioArt], at the paths `StremioStandIn` gives once it is started with
/// it: `poster/<n>.png` is poster `n % count`, and `backdrop/<n>.png` backdrop
/// `n % backdrops`, while the server has any.
///
/// A GET of any backdrop, whosever address it is, counts in
/// [backdropRequests].
///
/// Anything but a GET of one of them, a poster or a backdrop past the last, a
/// TMDB, an AniList or an add-on's address of another width, kind, form or
/// art, the logo of any other language or form, and the WAV while
/// [failSilence] is set, is a 404.
class PosterServer {
  PosterServer._(
    this._server,
    this._posters,
    this._backdrops,
    this._logo,
    this._silence,
    this.baseUrl,
    this._backdropPath,
  );

  final HttpServer _server;

  /// The PNG bytes of each poster, by its index.
  final List<Uint8List> _posters;

  /// The bytes of each backdrop, PNG or JPEG, by its index.
  final List<Uint8List> _backdrops;

  /// The PNG bytes of the logo.
  final Uint8List _logo;

  /// The WAV bytes of the silence.
  final Uint8List _silence;

  /// The path of the silence.
  static const String _silencePath = '/media/silence.wav';

  /// How many GETs of the WAV the server has answered. The memory tour reads
  /// it to know that the player asked for its media, which a launch that
  /// never reaches the engine does not.
  int get silenceRequests => _silenceRequests;
  int _silenceRequests = 0;

  /// While set, a GET of the WAV answers 404 and is not counted in
  /// [silenceRequests]: media that fails until it is cleared, as the core
  /// loop's Stremio retry needs (plan 2I, Task 2I-8). Off as a server starts.
  bool failSilence = false;

  /// A poster's width in pixels: the source's, which a decode never goes
  /// past, since it never scales a picture up.
  static const int sourceWidth = 342;

  /// A backdrop's width and height in pixels: the 16:9 of a hero backdrop,
  /// wider than the 4K TV band's cover decode, 3,923 px, so no backdrop decode
  /// of the kit perf screen is capped by its source, up to 4K (plan 3C,
  /// Ruling 3C-39).
  static const int backdropWidth = 4096, backdropHeight = 2304;

  /// The width and height in pixels of a backdrop that is a JPEG, as a site's
  /// are. The engine decodes a JPEG near the size that is asked for, and a PNG
  /// whole: one of [backdropWidth] × [backdropHeight] is 49 MB on the graphics
  /// card, which a phone's title page kept there for the 32 pixels of its colour
  /// (29 December 2026).
  static const int jpegWidth = 1920, jpegHeight = 1080;

  /// How many GETs of a backdrop the server has answered: what a hero fetched
  /// from it. The kit idle suite reads it to show that a hero focused at
  /// launch fetches its own backdrop alone (plan 3C, Ruling 3C-31).
  int get backdropRequests => _backdropRequests;
  int _backdropRequests = 0;

  /// The logo's width and height in pixels: TMDB's widest logo size, `w500`,
  /// and a wordmark's 5:2 (plan 3F, Ruling 3F-26).
  static const int logoWidth = 500, logoHeight = 200;

  /// A poster's height in pixels.
  static const int _height = 513;

  /// The path of a poster: `/poster/<index>.png`.
  static final RegExp _posterPath = RegExp(r'^/poster/(\d+)\.png$');

  /// The path of a backdrop: `/backdrop/<index>.png`, or `.jpg` where they are
  /// JPEGs.
  final RegExp _backdropPath;

  /// The path of a TMDB poster address on [tmdbImages]:
  /// `/tmdb/<width>/poster/<m|t><id>.png`, the art path `TmdbStandIn` gives
  /// film `id` (`m`) or series `id` (`t`), whose id has no leading zero.
  static final RegExp _tmdbPosterPath = RegExp(
    r'^/tmdb/(w\d+)/poster/[mt]([1-9]\d*)\.png$',
  );

  /// The widths TMDB serves a poster at, its configuration's `poster_sizes`
  /// but `original`: a poster address of another is a 404.
  static const Set<String> _tmdbPosterWidths = {
    'w92',
    'w154',
    'w185',
    'w342',
    'w500',
    'w780',
  };

  /// The path of a TMDB backdrop address on [tmdbImages]:
  /// `/tmdb/<width>/backdrop/<m|t><id>.png`, the art path `TmdbStandIn` gives
  /// film `id` or series `id`.
  static final RegExp _tmdbBackdropPath = RegExp(
    r'^/tmdb/(w\d+)/backdrop/[mt]([1-9]\d*)\.png$',
  );

  /// The widths TMDB serves a backdrop at, its configuration's
  /// `backdrop_sizes` but `original`.
  static const Set<String> _tmdbBackdropWidths = {'w300', 'w780', 'w1280'};

  /// The path of a TMDB PNG logo address on [tmdbImages]:
  /// `/tmdb/<width>/logo/<m|t><id>-<en|kn|textless>.png`, a PNG logo
  /// `TmdbStandIn` lists. Its Hindi logo, an SVG, is none.
  static final RegExp _tmdbLogoPath = RegExp(
    r'^/tmdb/(w\d+)/logo/[mt]([1-9]\d*)-(?:en|kn|textless)\.png$',
  );

  /// The widths TMDB serves a logo at, its configuration's `logo_sizes` but
  /// `original`.
  static const Set<String> _tmdbLogoWidths = {
    'w45',
    'w92',
    'w154',
    'w185',
    'w300',
    'w500',
  };

  /// The path of an AniList cover under [aniListArt]:
  /// `/anilist/cover/<id>.png`, its `extraLarge`, or
  /// `/anilist/cover/<id>-large.png`, its `large`.
  static final RegExp _aniListCoverPath = RegExp(
    r'^/anilist/cover/([1-9]\d*)(?:-large)?\.png$',
  );

  /// The path of an AniList banner, `/anilist/banner/<id>.jpg`, or of
  /// ani.zip's fanart, `/anilist/fanart/<id>.jpg`, under [aniListArt].
  static final RegExp _aniListBackdropPath = RegExp(
    r'^/anilist/(?:banner|fanart)/([1-9]\d*)\.jpg$',
  );

  /// The path of ani.zip's clear logo under [aniListArt]:
  /// `/anilist/clearlogo/<id>.png`.
  static final RegExp _aniListLogoPath = RegExp(
    r'^/anilist/clearlogo/([1-9]\d*)\.png$',
  );

  /// The path of an add-on's poster under [stremioArt]:
  /// `/stremio/poster/<n>.png`.
  static final RegExp _stremioPosterPath = RegExp(
    r'^/stremio/poster/([1-9]\d*)\.png$',
  );

  /// The path of an add-on's backdrop under [stremioArt]:
  /// `/stremio/backdrop/<n>.png`.
  static final RegExp _stremioBackdropPath = RegExp(
    r'^/stremio/backdrop/([1-9]\d*)\.png$',
  );

  /// Draws [count] posters, writes [backdrops] backdrops, as JPEGs when [jpegs],
  /// and the logo, and makes the WAV, then serves them on
  /// [InternetAddress.loopbackIPv4], on a port the system picks.
  static Future<PosterServer> start({
    int count = 50,
    int backdrops = 0,
    bool jpegs = false,
  }) async {
    final posters = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      posters.add(await _draw(i));
    }
    final written = [
      for (var i = 0; i < backdrops; i++) _backdrop(i, jpeg: jpegs),
    ];
    final logo = _solidPng(logoWidth, logoHeight, _logoHue);
    final silence = _silentWav();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final posterServer = PosterServer._(
      server,
      posters,
      written,
      logo,
      silence,
      'http://${server.address.address}:${server.port}',
      RegExp('^/backdrop/(\\d+)\\.${jpegs ? 'jpg' : 'png'}\$'),
    );
    server.listen(posterServer._answer);
    return posterServer;
  }

  /// Where the posters are served, as `http://127.0.0.1:<port>` with no slash
  /// at the end. It is read once the server is up, so it still reads after
  /// [close], when the server has no address of its own.
  final String baseUrl;

  /// TMDB's image root on this server, `<baseUrl>/tmdb`, for a TMDB client's
  /// endpoints (`TmdbEndpoints.images`; plan 3H, Ruling 3H-15): a poster
  /// address that client composes on it is served as the class says. Like
  /// [baseUrl], it still reads after [close].
  String get tmdbImages => '$baseUrl/tmdb';

  /// AniList's art root on this server, `<baseUrl>/anilist`, for
  /// `AniListStandIn.start`'s `art` (plan 3F, Ruling 3F-26): each art address
  /// the stand-in gives under it is served as the class says. Like
  /// [baseUrl], it still reads after [close].
  Uri get aniListArt => Uri.parse('$baseUrl/anilist');

  /// An add-on's art root on this server, `<baseUrl>/stremio`, for
  /// `StremioStandIn.start`'s `art` (plan 3S, Task 3S-13): each art address the
  /// stand-in gives under it is served as the class says. Like [baseUrl], it
  /// still reads after [close].
  Uri get stremioArt => Uri.parse('$baseUrl/stremio');

  /// Stops the server, and closes the connections that are still open.
  Future<void> close() => _server.close(force: true);

  void _answer(HttpRequest request) {
    final response = request.response;
    final path = request.uri.path;
    final art = request.method == 'GET' ? _artAt(path) : null;
    if (art != null) {
      response
        // A JPEG begins with 0xFF, and a PNG with 0x89.
        ..headers.contentType = ContentType(
          'image',
          art.first == 0xFF ? 'jpeg' : 'png',
        )
        ..contentLength = art.length
        ..add(art);
    } else if (request.method == 'GET' &&
        path == _silencePath &&
        !failSilence) {
      _silenceRequests++;
      response
        ..headers.contentType = ContentType('audio', 'wav')
        ..contentLength = _silence.length
        ..add(_silence);
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    // The answer is in the socket's hands now. A client that hangs up before
    // it has read all of it fails its own download, and is no fault of the
    // server's, so the error that closing reports then is not raised here.
    response.close().ignore();
  }

  /// The index that [path] names, when [pattern] matches it and the index is
  /// under [count]; else null.
  static int? _indexIn(RegExp pattern, String path, int count) {
    final index = switch (pattern.firstMatch(path)) {
      final match? => int.tryParse(match[1]!),
      null => null,
    };
    return index != null && index < count ? index : null;
  }

  /// The picture that a GET of [path] is answered with, a backdrop counted in
  /// [backdropRequests], when [path] names a poster, a backdrop or the logo
  /// the server has; else null.
  Uint8List? _artAt(String path) {
    final poster =
        _indexIn(_posterPath, path, _posters.length) ??
        _tmdbArtIn(_tmdbPosterPath, _tmdbPosterWidths, path, _posters.length) ??
        _numberedArtIn(_aniListCoverPath, path, _posters.length) ??
        _numberedArtIn(_stremioPosterPath, path, _posters.length);
    if (poster != null) {
      return _posters[poster];
    }
    final backdrop =
        _indexIn(_backdropPath, path, _backdrops.length) ??
        _tmdbArtIn(
          _tmdbBackdropPath,
          _tmdbBackdropWidths,
          path,
          _backdrops.length,
        ) ??
        _numberedArtIn(_aniListBackdropPath, path, _backdrops.length) ??
        _numberedArtIn(_stremioBackdropPath, path, _backdrops.length);
    if (backdrop != null) {
      _backdropRequests++;
      return _backdrops[backdrop];
    }
    // The logo is the one of its kind, whatever the title.
    final logo =
        _tmdbArtIn(_tmdbLogoPath, _tmdbLogoWidths, path, 1) ??
        _numberedArtIn(_aniListLogoPath, path, 1);
    return logo == null ? null : _logo;
  }

  /// The art that the TMDB address [path] names, its id mod [count], when
  /// [pattern] matches it, at one of [widths], and [count] is above zero;
  /// else null.
  static int? _tmdbArtIn(
    RegExp pattern,
    Set<String> widths,
    String path,
    int count,
  ) {
    final match = pattern.firstMatch(path);
    if (match == null || !widths.contains(match[1]) || count == 0) {
      return null;
    }
    // Null for an id past an int's range, which no title has.
    final id = int.tryParse(match[2]!);
    return id == null ? null : id % count;
  }

  /// The art that [path], an AniList or an add-on's address, names: its number
  /// mod [count], when [pattern] matches it and [count] is above zero; else
  /// null.
  static int? _numberedArtIn(RegExp pattern, String path, int count) {
    final match = pattern.firstMatch(path);
    if (match == null || count == 0) {
      return null;
    }
    // Null for an id past an int's range, which no title has.
    final id = int.tryParse(match[1]!);
    return id == null ? null : id % count;
  }

  /// 10 s of silence as a WAV file: the canonical 44-byte RIFF header of 8 kHz,
  /// 16-bit mono PCM, then 160,000 bytes of zeros.
  static Uint8List _silentWav() {
    const sampleRate = 8000;
    const bytesPerSample = 2;
    const dataLength = sampleRate * bytesPerSample * 10;
    // Zeros throughout, so only the header is written.
    final wav = Uint8List(44 + dataLength);
    final header = ByteData.sublistView(wav, 0, 44);
    void tag(int offset, String text) =>
        wav.setRange(offset, offset + 4, text.codeUnits);
    tag(0, 'RIFF');
    // The RIFF chunk's size: the file, less its tag and this field.
    header.setUint32(4, 36 + dataLength, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    header
      // The fmt chunk's size, for PCM.
      ..setUint32(16, 16, Endian.little)
      // The format, PCM, then one channel.
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      // The bytes a second and the bytes a frame, of one channel.
      ..setUint32(28, sampleRate * bytesPerSample, Endian.little)
      ..setUint16(32, bytesPerSample, Endian.little)
      // The bits a sample.
      ..setUint16(34, bytesPerSample * 8, Endian.little);
    tag(36, 'data');
    header.setUint32(40, dataLength, Endian.little);
    return wav;
  }

  /// Poster [index]: [sourceWidth] × [_height] pixels of the colour of hue
  /// `index × 7°`, at saturation 0.6 and value 0.8, encoded as a PNG through
  /// `dart:ui`.
  static Future<Uint8List> _draw(int index) async {
    final recorder = ui.PictureRecorder();
    final hue = (index * 7 % 360).toDouble();
    ui.Canvas(recorder).drawPaint(
      ui.Paint()..color = HSVColor.fromAHSV(1, hue, 0.6, 0.8).toColor(),
    );
    final picture = recorder.endRecording();
    final ui.Image image;
    try {
      image = await picture.toImage(sourceWidth, _height);
    } finally {
      picture.dispose();
    }
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) {
        throw StateError('Poster $index could not be encoded as a PNG.');
      }
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      image.dispose();
    }
  }

  /// Backdrop [index]: [backdropWidth] × [backdropHeight] pixels of the colour
  /// of hue `200 + index × 40°`, through [_solidPng] (plan 3C, Ruling 3C-39), or
  /// [jpegWidth] × [jpegHeight] of it through [_solidJpeg].
  static Uint8List _backdrop(int index, {required bool jpeg}) {
    final hue = ((200 + index * 40) % 360).toDouble();
    return jpeg
        ? _solidJpeg(jpegWidth, jpegHeight, hue)
        : _solidPng(backdropWidth, backdropHeight, hue);
  }

  /// The logo's hue, 45°, a gold: no backdrop's, `200 + index × 40°`, and no
  /// poster's, `index × 7°`, below the 316th.
  static const double _logoHue = 45;

  /// [width] × [height] pixels of the colour of [hue], at saturation 0.6 and
  /// value 0.8, as the posters, written as a PNG here, with no GPU, so the
  /// measured process makes and reads back no texture (plan 3C, Ruling
  /// 3C-39): each backdrop, and since plan 3F the logo (Ruling 3F-26).
  ///
  /// The file is the PNG signature, then an IHDR of 8-bit RGB, one IDAT and
  /// an IEND, each chunk ending in its CRC-32. The IDAT holds [height]
  /// identical rows, each a filter byte 0, then the colour [width] times: a
  /// backdrop's is 12,289 bytes. They go to zlib's deflater one at a time,
  /// all from one buffer, so the pixels are never built raw, a backdrop's
  /// 28 MB among them (Ruling 3C-40, N4), and a backdrop's file comes out a
  /// few tens of KB.
  static Uint8List _solidPng(int width, int height, double hue) {
    final argb = HSVColor.fromAHSV(1, hue, 0.6, 0.8).toColor().toARGB32();
    // The row: its filter byte, 0 as made, then the colour's red, green and
    // blue for each pixel.
    final row = Uint8List(1 + width * 3);
    for (var at = 1; at < row.length; at += 3) {
      row
        ..[at] = (argb >> 16) & 0xFF
        ..[at + 1] = (argb >> 8) & 0xFF
        ..[at + 2] = argb & 0xFF;
    }
    late final List<int> deflated;
    final rows = ZLibEncoder().startChunkedConversion(
      ByteConversionSink.withCallback((bytes) => deflated = bytes),
    );
    for (var y = 0; y < height; y++) {
      rows.add(row);
    }
    rows.close();
    final header = ByteData(13)
      ..setUint32(0, width)
      ..setUint32(4, height)
      // 8 bits a channel, and colour type 2, RGB. The compression, filter and
      // interlace methods are 0: deflate, the standard filters, none.
      ..setUint8(8, 8)
      ..setUint8(9, 2);
    return (BytesBuilder(copy: false)
          ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
          ..add(_chunk('IHDR', Uint8List.sublistView(header)))
          ..add(_chunk('IDAT', deflated))
          ..add(_chunk('IEND', const [])))
        .takeBytes();
  }

  /// [width] × [height] pixels, both a multiple of 8, of the colour that
  /// [_solidPng] has for [hue], written as a baseline JPEG here: with no GPU
  /// either.
  ///
  /// Every block of 8 × 8 pixels is one level in each of Y, Cb and Cr, so it has
  /// its first coefficient alone, which is 8 times the level less 128, and all of
  /// them are divided by 8. It is told as what it differs by from the block
  /// before: the first block of each says the level, all others nothing.
  static Uint8List _solidJpeg(int width, int height, double hue) {
    final argb = HSVColor.fromAHSV(1, hue, 0.6, 0.8).toColor().toARGB32();
    final red = (argb >> 16) & 0xFF, green = (argb >> 8) & 0xFF;
    final blue = argb & 0xFF;
    // JFIF's Y, Cb and Cr, each less 128.
    final levels = [
      (.299 * red + .587 * green + .114 * blue).round() - 128,
      (-.168736 * red - .331264 * green + .5 * blue).round(),
      (.5 * red - .418688 * green - .081312 * blue).round(),
    ];
    // By the tables below: a difference is its number of bits, 0 as `0` and 1 to
    // 8 as `10000` to `10111`, then those bits, of a negative one with 1 taken
    // off; and `0` ends the block.
    final first = StringBuffer();
    for (final level in levels) {
      final size = level.abs().bitLength;
      first.write(size == 0 ? '0' : (15 + size).toRadixString(2));
      if (size > 0) {
        final bits = level < 0 ? level + (1 << size) - 1 : level;
        first.write(bits.toRadixString(2).padLeft(size, '0'));
      }
      first.write('0');
    }
    final blocks = (width ~/ 8) * (height ~/ 8);
    // Two zeros for each of the three in all blocks but the first.
    final scan = Uint8List((first.length + (blocks - 1) * 6 + 7) ~/ 8);
    final head = first.toString().padRight((first.length + 7) ~/ 8 * 8, '0');
    for (var at = 0; at < head.length ~/ 8; at++) {
      scan[at] = int.parse(head.substring(at * 8, at * 8 + 8), radix: 2);
    }
    final jpeg = BytesBuilder(copy: false)
      // The start, and JFIF 1.1 with square pixels.
      ..add(const [0xFF, 0xD8, 0xFF, 0xE0, 0, 16])
      ..add(const [0x4A, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0])
      // What the coefficients are divided by: 8, all 64.
      ..add([0xFF, 0xDB, 0, 67, 0, for (var i = 0; i < 64; i++) 8])
      // A baseline frame of 8 bits, and its three components, none made smaller.
      ..add([0xFF, 0xC0, 0, 17, 8, height >> 8, height & 0xFF])
      ..add([width >> 8, width & 0xFF, 3])
      ..add(const [1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
      // The codes of the first coefficient's sizes: one of 1 bit, eight of 5.
      ..add(const [0xFF, 0xC4, 0, 28, 0x00])
      ..add(const [1, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
      ..add(const [0, 1, 2, 3, 4, 5, 6, 7, 8])
      // The code of the other coefficients: the block's end alone, of 1 bit.
      ..add(const [0xFF, 0xC4, 0, 20, 0x10])
      ..add(const [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
      // The scan, all three components in one.
      ..add(const [0xFF, 0xDA, 0, 12, 3, 1, 0, 2, 0, 3, 0, 0, 63, 0]);
    for (final byte in scan) {
      jpeg.addByte(byte);
      // So that no pixels read as a marker.
      if (byte == 0xFF) jpeg.addByte(0);
    }
    return (jpeg..add(const [0xFF, 0xD9])).takeBytes();
  }

  /// A PNG chunk of [type] holding [data]: the data's length, the type, the
  /// data, and the CRC-32 of the type and the data, each number big-endian.
  static Uint8List _chunk(String type, List<int> data) {
    final chunk = Uint8List(12 + data.length)
      ..setRange(4, 8, type.codeUnits)
      ..setRange(8, 8 + data.length, data);
    ByteData.sublistView(chunk)
      ..setUint32(0, data.length)
      ..setUint32(
        8 + data.length,
        _crc32(Uint8List.sublistView(chunk, 4, 8 + data.length)),
      );
    return chunk;
  }

  /// The CRC-32 of [bytes], as PNG has it (ISO 3309): the reflected
  /// polynomial 0xEDB88320, from all ones and inverted at the end, a byte at a
  /// time through [_crcTable].
  static int _crc32(List<int> bytes) {
    var crc = 0xFFFFFFFF;
    for (final byte in bytes) {
      crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFF;
  }

  /// The CRC-32 register after each byte value, for [_crc32].
  static final Uint32List _crcTable = Uint32List.fromList([
    for (var byte = 0; byte < 256; byte++) _crcOfByte(byte),
  ]);

  /// The CRC-32 register after [byte], from zero: one bit at a time.
  static int _crcOfByte(int byte) {
    var crc = byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 1 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
    }
    return crc;
  }
}

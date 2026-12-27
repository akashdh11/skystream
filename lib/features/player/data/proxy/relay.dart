part of 'proxy_server.dart';

/// Makes the addresses in a manifest the proxy's own. [base] is where it came
/// from.
typedef _Rewrite = String Function(ManifestKind kind, String text, Uri base);

/// What a server says of its own connection. The player's is another one.
const Set<String> _ofTheConnection = {
  'connection',
  'keep-alive',
  'proxy-connection',
  'trailer',
  'transfer-encoding',
  'upgrade',
};

/// How a source's answer goes to the player: by what it is, not by its address
/// or its type.
extension _Relay on ProxyServer {
  /// The longest answer that is read whole as a manifest.
  static const int _longestManifest = 16 << 20;

  /// How much is read at most to see whether an answer is a manifest.
  static const int _longestLook = 4096;

  /// The key of an encrypted playlist's parts, AES-128, has 16 bytes.
  static const int _keyLength = 16;

  /// Answers [request] with [answer], which the client that unpacks nothing
  /// has fetched.
  ///
  /// What starts like a manifest is read whole and goes out with [rewrite]'s
  /// addresses. Everything else goes on as it comes, as soon as its first bytes
  /// say that it is none; an error does at once.
  ///
  /// No HLS playlist goes on unread. The player has the proxy's token in its
  /// address, and a playlist can make it tell that to any server (see
  /// [rewriteHls]). So a head isn't believed: whatever a player may play is
  /// looked at, AVPlayer even plays a 302 that leads nowhere, and never mind
  /// what it says of its length and its range. A playlist that is too long, or
  /// can't be rewritten, is a 502; and so is what may still turn out to be one
  /// after the look. A DASH manifest has no such way, and goes on as it came.
  ///
  /// [stays] are the source's headers that don't go on. [alsoHls] may know a
  /// playlist that doesn't start like one, by what has been looked at: 50 bytes
  /// at least, unless there are fewer. [mendsRange] is for a CDN that unpacks
  /// at its edge: it answers an open range in chunks, with the packed file's
  /// size in the `Content-Range`, and FFmpeg stops reading there. That goes out
  /// as a whole file.
  ///
  /// [head] is for a film that is read in pieces: what the player hears of its
  /// length and its range, where [answer] is about the first piece alone.
  ///
  /// [asked] hears that some of the film comes: a playlist is nothing of it, nor
  /// is a key.
  Future<void> _relay(
    HttpRequest request,
    UpstreamAnswer answer, {
    required _Rewrite rewrite,
    required Set<String> stays,
    FilmHead? head,
    AskedSource? asked,
    bool mendsRange = false,
    bool Function(List<int> start)? alsoHls,
    String? allowedOrigin,
  }) async {
    final source = answer.response;
    final range = request.headers[HttpHeaders.rangeHeader]?.first.trim();
    final whole = _isWhole(source, asked: range);
    var body = PeekedBody(answer.body);
    // A piece out of the middle can't be unpacked, and goes on packed.
    var packed =
        whole &&
        const {
          'gzip',
          'x-gzip',
        }.contains(headerOf(source, HttpHeaders.contentEncodingHeader));

    ({ManifestKind kind, List<int> bytes})? manifest;
    try {
      if (packed) {
        while (body.length < 2 &&
            await body.readOn(within: upstreamIdleTimeout)) {}
        // Some say it of a file that isn't. A HEAD has nothing to look at.
        packed = body.length == 0 || _isGzip(body.start);
      }
      if (packed) body = PeekedBody(body.stream.transform(gzip.decoder));
      if (source.statusCode < HttpStatus.badRequest) {
        manifest = await _manifestIn(body, answer.finalUri, rewrite, alsoHls);
      }
    } on Object catch (error) {
      unawaited(body.cancel());
      return _failed(request, error);
    }

    if (manifest == null &&
        request.method != 'HEAD' &&
        source.statusCode >= HttpStatus.ok &&
        source.statusCode < HttpStatus.multipleChoices &&
        source.contentLength != _keyLength) {
      asked?.shows();
    }

    // Nothing may throw from here to [_send], or nobody ends the body.
    final remade = packed || manifest != null;
    final film = remade ? null : head;
    final misnamed =
        film == null &&
        mendsRange &&
        whole &&
        range == 'bytes=0-' &&
        source.statusCode == HttpStatus.partialContent &&
        source.contentLength < 0;
    final behind = {
      ..._ofTheConnection,
      ...stays,
      // The proxy asks for nothing packed and unpacks what it can. A player
      // that unpacked the rest would find what nobody has looked at.
      HttpHeaders.contentEncodingHeader,
      // Apple's HTTP takes such an answer apart by itself, and AVPlayer plays a
      // playlist that stands inside.
      if (headerOf(source, HttpHeaders.contentTypeHeader).contains('multipart'))
        HttpHeaders.contentTypeHeader,
      if (remade) ...const {
        HttpHeaders.acceptRangesHeader,
        HttpHeaders.contentLengthHeader,
      },
      if (remade || misnamed || film != null) HttpHeaders.contentRangeHeader,
      if (film != null) HttpHeaders.contentLengthHeader,
    };
    final response = request.response;
    response.statusCode = remade || misnamed
        ? HttpStatus.ok
        : film?.status ?? source.statusCode;
    source.headers.forEach((name, values) {
      if (behind.contains(name.toLowerCase())) return;
      for (final value in values) {
        try {
          response.headers.add(name, value);
        } on Exception {
          // It holds a letter outside ASCII, which dart:io reads and won't
          // write. That one alone stays behind.
        }
      }
    });
    if (allowedOrigin != null) {
      response.headers.set(
        HttpHeaders.accessControlAllowOriginHeader,
        allowedOrigin,
      );
    }
    if (manifest != null) {
      _manifests++;
      response.headers
        ..contentType = ContentType(
          'application',
          manifest.kind == ManifestKind.dash ? 'dash+xml' : 'vnd.apple.mpegurl',
          charset: 'utf-8',
        )
        ..contentLength = manifest.bytes.length;
    } else if (source.statusCode == HttpStatus.noContent ||
        source.statusCode == HttpStatus.notModified) {
      // Neither has a body, and [_send] would write the end of one in chunks.
      response.contentLength = 0;
    } else if (film != null) {
      response.headers
        ..contentLength = film.length
        ..set(
          film.range == null
              ? HttpHeaders.acceptRangesHeader
              : HttpHeaders.contentRangeHeader,
          film.range ?? 'bytes',
        );
    }

    try {
      await _send(
        request,
        manifest == null ? body.stream : Stream.value(manifest.bytes),
      );
    } on Object catch (error) {
      // The source broke off or fell silent, and the player was told.
      _upstreamErrors++;
      if (kDebugMode) debugPrint('[PROXY] cut: ${error.runtimeType}');
    }
  }

  /// The manifest that [body] is, rewritten; null when it is none, or goes on
  /// as it came. Throws where nothing of it may go on.
  Future<({ManifestKind kind, List<int> bytes})?> _manifestIn(
    PeekedBody body,
    Uri base,
    _Rewrite rewrite,
    bool Function(List<int> start)? alsoHls,
  ) async {
    Future<bool> readOn() => body.readOn(within: upstreamIdleTimeout);

    bool unclear() =>
        body.length < _longestLook &&
        (couldBeManifest(body.start) || (alsoHls != null && body.length < 50));
    while (unclear() && await readOn()) {}
    var kind = sniffManifest(body.start);
    if (kind == ManifestKind.none && (alsoHls?.call(body.start) ?? false)) {
      kind = ManifestKind.hls;
    }
    if (kind == ManifestKind.none) {
      if (body.length >= _longestLook && endsBeforePlaylist(body.start)) {
        throw const FormatException('It may still be a playlist');
      }
      return null;
    }

    while (body.length <= _longestManifest && await readOn()) {}
    try {
      if (body.length > _longestManifest) {
        throw const FormatException('The manifest is too long');
      }
      final text = utf8.decode(body.start, allowMalformed: true);
      return (kind: kind, bytes: utf8.encode(rewrite(kind, text, base)));
    } on FormatException {
      if (kind == ManifestKind.hls) rethrow;
      return null;
    }
  }

  static bool _isGzip(List<int> start) =>
      start.length > 1 && start[0] == 0x1F && start[1] == 0x8B;

  /// Whether [source] brings a file from its first byte to its last. [asked] is
  /// the range that the player wants.
  static bool _isWhole(HttpClientResponse source, {required String? asked}) {
    if (source.statusCode == HttpStatus.ok) return true;
    if (source.statusCode != HttpStatus.partialContent) return false;
    final range = _fromTheStart.firstMatch(
      headerOf(source, HttpHeaders.contentRangeHeader),
    );
    if (range == null) return false;
    final length = int.tryParse(range[2]!);
    return length == null
        ? asked == 'bytes=0-'
        : int.parse(range[1]!) + 1 == length;
  }

  /// A `Content-Range` from the first byte on: where it ends, and how long the
  /// file is, if the server knows.
  static final RegExp _fromTheStart = RegExp(
    r'^bytes 0-(\d{1,18})/(\d{1,18}|\*)$',
  );
}

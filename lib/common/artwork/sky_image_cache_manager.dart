import 'dart:async' show TimeoutException;
import 'dart:io'
    show File, FileSystemException, HttpHeaders, Platform, RawZLibFilter;
import 'dart:isolate' show Isolate;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
// The one import of package:http that new code has: the type `HttpGetResponse`
// takes. Every request goes through the `Dio` the file service is given.
import 'package:http/http.dart' as http show StreamedResponse;
import 'package:nightfall/nightfall.dart'
    show ArtworkRefusals, ArtworkTooLarge, kArtworkMaxBytes;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show publicHostOf;
import 'package:sky_net/sky_net.dart'
    show ClearanceGate, RetryPolicy, SkyHttpConfig, kDefaultBrowserUserAgent;

import '../../core/logger/app_logger.dart' show talker;
import 'whole_file_system.dart';

/// Gives the headers to send with a request for the image at [uri]: the
/// caller's [headers], with what the app adds to them, which is the clearance
/// that [uri]'s site earned (`Clearance.withClearance`). It may give [headers]
/// back as they are.
typedef ArtworkHeaderDecorator = Map<String, String> Function(
  Uri uri,
  Map<String, String> headers,
);

/// The artwork cache's way of fetching a file: a GET through the [Dio] it is
/// given, which is sky_net's, with the headers [decorateHeaders] adds.
///
/// - **Clearance.** Cloudflare answers an image request that carries no
///   clearance with its check page, so on a site that checks every request its
///   posters never show. The decorator adds the clearance a plugin's own request
///   earned for the site, as the player's stream requests get it. It only
///   attaches: an image never starts a check of its own, which would open hidden
///   pages, or the check sheet, for a picture. A check page is an answer like
///   any other, and one request: the [Dio] has no clearance gate, `createSkyDio`
///   without a `clearance` hook. The constructor asserts it: a client with a
///   `ClearanceGate`, such as the one `skyDioProvider` gives, is refused in a
///   debug build.
/// - **Every status is an answer.** The request accepts any status, so what the
///   server says reaches the cache manager as the answer's `statusCode`. It
///   saves the body of a 200 or a 202, keeps the file it has on a 304, and fails
///   the load on every other status, a 403 check page and a 404 included.
/// - **A web page is no image (1F Ruling 36).** A 200 answer whose `content-type`
///   starts with `text/html`, such as a captive portal's page, a hotlink block or
///   a check page that answers 200, fails the load as an
///   `HttpExceptionWithStatus` with status 200 whose message says that a page
///   came where an image was expected. The cache saves nothing, and keeps the
///   file it has when the answer was a refresh. A missing or
///   `application/octet-stream` content type still passes, because some image
///   servers send those, and any other status keeps being the answer it is.
/// - **A body over [kArtworkMaxBytes] is stopped.** Anybody's repository or
///   add-on can name a picture. The bytes are counted as they come, unpacked, for
///   a length that the server names can be missing or untrue; one that is over
///   the bound already ends the load before the body. The load fails as an
///   [ArtworkTooLarge], the request is cancelled, and for the rest of the run the
///   URL fails at once: a cached picture whose refresh is too large would be
///   asked for again each time it shows.
/// - **It unpacks a packed body itself,** a piece at a time: dart:io unpacks all
///   that a read brought at once, and 64 KiB can hold 64 MiB. So [artworkHttpConfig]
///   has `gzip` off, and the request asks for gzip here.
/// - **A body that the cache won't read is let go.** dio keeps what comes until
///   somebody reads it, without a bound. Of an answer that is no picture up to
///   64 KiB are read and dropped, for the connection to be used again, and a
///   longer one is cancelled.
/// - **A failure of the client is the load's failure.** A connection that cannot
///   be made, a timeout, or any other `DioException` comes out of [get] as it
///   is. The cache manager reports it on its stream, and the artwork shows its
///   failed placeholder. The [Dio] must have finite timeouts, as the one
///   `createSkyDio` builds from [artworkHttpConfig]: 15 s to connect and 15 s
///   between the chunks of a body. A download that stalls then ends, and the
///   load that waits on it with it.
/// - **The answer** is wrapped as an `http.StreamedResponse` for the library's
///   `HttpGetResponse`, which reads the validity (`cache-control`), the ETag and
///   the extension of the file (`content-type`). It looks a header up by its
///   lower-case name and wants a header sent more than once as one value, as
///   package:http gives them, so the names are lower-cased and the values joined
///   with commas.
/// - **A host whose failed request held its slot is left alone for a minute (1F
///   Rulings 32, 41 and 44).** The cache manager serves every image from one
///   queue of six slots, in order and across all hosts, so the images of a host
///   that does not answer hold every slot, and the images of live hosts queued
///   behind them, for up to 15 s a try each. A request that fails, after the
///   client's own retry, marks its host down until a minute from then when it
///   held its slot: it failed with a connect, send or receive timeout, whatever
///   its time, or with any other failure but a cancel [slowFailure] or more after
///   it was sent. The time is what tells a slow failure that is no timeout, such
///   as a lookup whose name servers do not answer: dio reports a connect-time
///   socket error that does not say "timed out" as a connection error, however
///   long it took, and each try can take up to the 15 s connect timeout. A
///   request for that host then fails at once, sends nothing, and says so: a
///   `DioException` of type `connectionError` whose message says the host was
///   unreachable in the last minute. The queue goes on to the images that can
///   load. An answer from the host, whatever its status, clears the mark: a
///   request that was on its way when the host was marked can bring one. Once
///   the minute is over the next request is sent as any other is.
/// - **A fast failure marks nothing, and neither does a cancel.** A lookup that
///   fails at once (no network), a connection that is refused or reset, and
///   every other failure that comes in under [slowFailure], retry included,
///   leave the mark as it was. Such a request gives its slot back in no time, so
///   it holds the queue for no time, and a mark would turn a blink of the
///   network, or a phone changing networks, into a minute of failed posters,
///   which a failed artwork keeps until it mounts anew (1F Ruling 22). A cancel
///   is the app's doing and says nothing of the host, however long it took. A
///   failure that straddles a change of network is the case [forgetDownHosts] is
///   for: a request starts on a network that goes silent, and fails up to 15 s
///   after the app has been told of the change, with the new network up and its
///   host alive. The app calls [forgetDownHosts] on each change of
///   connectivity, whether a host is marked then or not, and on each return
///   to the foreground: a request in flight
///   across an iOS suspension or an Android freeze is timed on the wall clock,
///   so it can look slow and mark a live host. The call clears every mark, and a
///   request that began before the latest call never marks its host, however it
///   fails. An answer still clears a mark, whenever its request began. The mark
///   is by the URL's host, whatever its path, query, scheme or port, and the
///   time is `clock`'s.
///
/// It fetches six files at once; the library's default is ten.
class SkyImageFileService extends FileService {
  SkyImageFileService({
    required Dio dio,
    ArtworkHeaderDecorator? decorateHeaders,
  }) : assert(
         !dio.interceptors.any((interceptor) => interceptor is ClearanceGate),
         'An image never starts a bot check, and the decorator only attaches '
         'the clearance a site has earned: give the file service a client '
         'built without a clearance hook, as createSkyDio(artworkHttpConfig) '
         'is, and not one with a ClearanceGate',
       ),
       _dio = dio,
       _decorateHeaders = decorateHeaders {
    concurrentFetches = 6;
  }

  /// How long a host is left alone once a failed request of its held its slot.
  static const Duration hostDownFor = Duration(seconds: 60);

  /// How long a request has to take, from its send to its failure, retry
  /// included, for a failure that is no timeout to mark its host (1F Ruling 44).
  static const Duration slowFailure = Duration(seconds: 5);

  final Dio _dio;
  final ArtworkHeaderDecorator? _decorateHeaders;

  /// Until when each marked host counts as down, by host. A host has an entry
  /// from a failure that held its slot until an answer or [forgetDownHosts]
  /// clears it, and an entry whose time is over means nothing: one for each
  /// host that was ever marked is all there is.
  final Map<String, DateTime> _downUntil = <String, DateTime>{};

  /// How many times [forgetDownHosts] has been called. A request reads it
  /// before it is sent, and marks its host when it fails only if it is still
  /// the same: a request that began before the latest call is of the network
  /// that the call forgot.
  int _forgotten = 0;

  /// Clears every mark: each host is asked again, as any other is. The app calls
  /// it at two moments (plan 1G's `AppStartup`):
  ///
  /// - on each change of connectivity, for a failure that straddles a change
  ///   of network: a request starts on a network that goes silent and fails up
  ///   to 15 s after the call, with the new one up and its host alive. It has
  ///   to be at the change, marks or none, since only a request begun before
  ///   the call is kept from marking its host (the W2 re-review's N2);
  /// - on each return to the foreground: a request in flight across an iOS
  ///   suspension or an Android 11+ freeze is timed on the wall clock, so it can
  ///   look slow and mark a host that is alive.
  ///
  /// A request that began before this call never marks its host, however it
  /// fails: the call counts, and each request compares the count as it was when
  /// it began. An answer, from any request, still clears a mark.
  void forgetDownHosts() {
    _forgotten++;
    _downUntil.clear();
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    if (_tooLarge[url] case final why?) throw why;
    final uri = Uri.parse(url);
    final host = uri.host;
    _refuseWhileDown(url, host);
    final sent = headers ?? const <String, String>{};
    final decorate = _decorateHeaders;
    // A URL with no host is no site's, and has no clearance.
    final own = decorate == null || host.isEmpty ? sent : decorate(uri, sent);
    final forgotten = _forgotten;
    final sentAt = clock.now();
    final request = CancelToken();
    final Response<ResponseBody> response;
    try {
      response = await _dio.getUri<ResponseBody>(
        uri,
        cancelToken: request,
        options: Options(
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
          headers: {HttpHeaders.acceptEncodingHeader: 'gzip', ...own},
        ),
      );
    } on DioException catch (error) {
      // A failure that held the slot, after the client's own retry: the host is
      // left alone for a minute (1F Rulings 32, 41 and 44). A fast one or a
      // cancel leaves the mark as it was, and so does any failure of a request
      // that began before the latest forgetDownHosts().
      final failedAt = clock.now();
      if (forgotten == _forgotten &&
          _heldItsSlot(error, failedAt.difference(sentAt))) {
        _downUntil[host] = failedAt.add(hostDownFor);
      }
      rethrow;
    }
    // An answer, whatever its status, clears the mark.
    _downUntil.remove(host);
    // A stream request's answer is its body, which nothing has read.
    final body = response.data!;
    final received = {
      for (final MapEntry(:key, :value) in body.headers.entries)
        key.toLowerCase(): value.join(','),
    };
    // A page where an image was expected, which the cache would save as the
    // image and the decoder would refuse for ever (1F Ruling 36).
    if (body.statusCode == 200 && _isWebPage(received)) {
      _letGo(request, body.stream);
      throw HttpExceptionWithStatus(
        200,
        'A web page (${received['content-type']}) came where an image was '
        'expected',
        uri: uri,
      );
    }
    final length = _lengthOf(received);
    final Stream<List<int>> content;
    if (_isRead.contains(body.statusCode)) {
      if (length != null && length > kArtworkMaxBytes) {
        throw _stop(url, request, length);
      }
      // One that is packed is counted twice: as it comes, for not all of it needs
      // to unpack to something, and unpacked.
      content = _counted(
        url,
        request,
        _isPacked(received)
            ? _unpacked(_counted(url, request, body.stream))
            : body.stream,
      );
    } else {
      _letGo(request, body.stream);
      content = const Stream.empty();
    }
    return HttpGetResponse(
      http.StreamedResponse(
        content,
        body.statusCode,
        contentLength: length,
        headers: received,
      ),
    );
  }

  /// The statuses whose body the cache manager reads, and 304, which has none.
  static const Set<int> _isRead = {200, 202, 304};

  static const int _mostUnread = 64 << 10;

  /// Reads up to [_mostUnread] bytes of [body], which nobody wants, and cancels
  /// the [request] when there are more.
  static void _letGo(CancelToken request, Stream<List<int>> body) {
    var bytes = 0;
    body.listen(
      (chunk) {
        bytes += chunk.length;
        if (bytes > _mostUnread) request.cancel();
      },
      // The cancel comes as one too.
      onError: (Object _) {},
      cancelOnError: true,
    );
  }

  /// What [packed] holds, in pieces of 64 KiB at most, each made when the one
  /// before it is taken.
  static Stream<List<int>> _unpacked(Stream<List<int>> packed) async* {
    // Without the word, it passes in silence over all that follows the first
    // member, be it the next one or no gzip at all.
    final filter = RawZLibFilter.inflateFilter(gzip: true);
    var isEmpty = true;
    List<int>? piece;
    await for (final chunk in packed) {
      if (chunk.isEmpty) continue;
      isEmpty = false;
      filter.process(chunk, 0, chunk.length);
      while ((piece = filter.processed(flush: false)) != null) {
        yield piece!;
      }
    }
    // A connection that broke off has failed above. A body that was cut before it
    // was sent ends here as it does in dart:io, and its picture doesn't decode.
    if (isEmpty) return;
    while ((piece = filter.processed(end: true)) != null) {
      yield piece!;
    }
  }

  /// What was stopped in this run, by URL.
  final Map<String, ArtworkTooLarge> _tooLarge = <String, ArtworkTooLarge>{};

  static const int _mostRemembered = 1000;

  /// [body], as far as [kArtworkMaxBytes]. Unless it is read to its end, the
  /// [request] is cancelled: a body can go on after what was made of it failed.
  Stream<List<int>> _counted(
    String url,
    CancelToken request,
    Stream<List<int>> body,
  ) async* {
    var bytes = 0;
    var isWhole = false;
    try {
      await for (final chunk in body) {
        bytes += chunk.length;
        if (bytes > kArtworkMaxBytes) throw _stop(url, request, bytes);
        yield chunk;
      }
      isWhole = true;
    } finally {
      if (!isWhole) request.cancel();
    }
  }

  /// Cancels the [request] for [url], whose body has [bytes] or more, and gives
  /// what the load fails with.
  ArtworkTooLarge _stop(String url, CancelToken request, int bytes) {
    request.cancel();
    if (_tooLarge.length >= _mostRemembered) {
      _tooLarge.remove(_tooLarge.keys.first);
    }
    return _tooLarge[url] = ArtworkTooLarge.bytes(bytes);
  }

  /// Fails the request for [url] at once, sending nothing, while its [host] is
  /// marked down. A mark whose time is over means nothing, and the request goes
  /// on.
  void _refuseWhileDown(String url, String host) {
    final until = _downUntil[host];
    if (until == null || !clock.now().isBefore(until)) return;
    throw DioException(
      requestOptions: RequestOptions(path: url),
      type: DioExceptionType.connectionError,
      message:
          '$host was unreachable in the last minute, so the request was not '
          'sent',
    );
  }

  /// Whether a request that failed with [error] after [took] held its slot, so
  /// that its host is marked (1F Ruling 44): a timeout of the client (connect,
  /// send or receive), whatever its time, or any other failure but a cancel that
  /// took [slowFailure] or more. A cancel is the app's, however long it took.
  static bool _heldItsSlot(DioException error, Duration took) =>
      switch (error.type) {
        DioExceptionType.cancel => false,
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => true,
        _ => took >= slowFailure,
      };

  /// Whether [headers] say the body is a web page: a `content-type` that starts
  /// with `text/html`, in any case. A missing one, `application/octet-stream` and
  /// the like are no such thing, since some image servers send them.
  static bool _isWebPage(Map<String, String> headers) =>
      (headers['content-type'] ?? '').toLowerCase().startsWith('text/html');

  /// Whether [headers] say the body is packed with gzip, which is all that was
  /// asked for.
  static bool _isPacked(Map<String, String> headers) =>
      headers[HttpHeaders.contentEncodingHeader]?.trim().toLowerCase() ==
      'gzip';

  /// The length of the body in bytes, when [headers] give one that is a length.
  static int? _lengthOf(Map<String, String> headers) {
    final length = int.tryParse(headers['content-length'] ?? '');
    return length != null && length >= 0 ? length : null;
  }
}

/// The app's disk cache of artwork: one cache, on the key v2's image cache had,
/// that holds 2,000 objects and about 500 MB, keeps each object for 30 days and
/// fetches through [SkyImageFileService].
///
/// - **The key** is `DefaultCacheManager.key`, `libCachedImageData`. The folder
///   of the cache, which Settings clears, and the images already in it stay as
///   they were.
/// - **The size** is [maxObjects] where the library's default is 200, and
///   [maxBytes], which the library has no bound for (spec §5.8: "about 500 MB or
///   2,000 files, 30 days", 1F Rulings 34 and 43). The least recently used go
///   first. The library evicts by count alone, in its clean-up, and its sqflite
///   repository offers only objects untouched for a day, 100 to a run, so the
///   byte bound is [trimToByteBound]'s (the next bullet). Until it runs, the
///   2,000-object bound alone holds. An object is kept for [stalePeriod], which
///   is the library's default too.
/// - **The byte bound is trimmed whole while the app is idle (1F Ruling 43).**
///   [trimToByteBound] reads all the records once, works out the oldest objects
///   beyond [maxBytes], and takes each one out with [removeFile] only if its
///   record is still the one it read. Plan 1G runs it as its low-priority idle
///   task `artwork.disk-bound`. It is not the library's clean-up, which runs on
///   the UI isolate about every ten seconds while someone browses, and which is
///   left as the library has it. The trim keeps nothing from one run to the
///   next: ids kept for later can name other records by then, since both
///   repositories number a new record from the largest id plus 1, and after
///   Settings' Clear cache (`emptyCache`) new records take the old ids from 1
///   again.
/// - **The trim's read is its one large step on the UI isolate**: every record,
///   decoded into objects and sorted, in one answer. Plan 1J measures it on the
///   TV stick, and if it is over 16 ms the read is narrowed to the id, length,
///   key and touched columns. Each later step is one record's read or removal,
///   and the idle task can yield before each (spec §5.12).
/// - **A file shows at once, even when stale.** `getFileStream` is the library's
///   own: it gives the file on disk first and the refreshed one after it. A
///   reader that takes the first and cancels, as `NfArtworkImage` does, leaves
///   the refresh of the disk copy going; an override that is an `async*`
///   generator would stop it, so this class has none.
/// - It is an [ImageCacheManager], for the resized copies that image widgets ask
///   for.
/// - **What `NfArtworkImage` refused is told in the log** ([ArtworkRefusals]).
class SkyImageCacheManager extends CacheManager
    with ImageCacheManager
    implements ArtworkRefusals {
  /// A cache that fetches through [dio] and adds [decorateHeaders] to each
  /// request. The [dio] must have finite timeouts, as the one `createSkyDio`
  /// builds (see [SkyImageFileService]).
  ///
  /// [repo] keeps the records of the cache and [fileSystem] its files. One that
  /// is left out is the platform's, as in v2: for the records sqflite on
  /// Android, iOS and macOS and a JSON file elsewhere, and for the files the
  /// `libCachedImageData` folder of the temporary directory. A test gives both,
  /// since the platform's starts path_provider, and sqflite where it is the
  /// records', at once. The records, given or the platform's, are the ones that
  /// [trimToByteBound] reads.
  SkyImageCacheManager({
    required Dio dio,
    ArtworkHeaderDecorator? decorateHeaders,
    CacheInfoRepository? repo,
    FileSystem? fileSystem,
  }) : this._(
         configFor(
           SkyImageFileService(dio: dio, decorateHeaders: decorateHeaders),
           repo: repo,
           fileSystem: fileSystem,
         ),
       );

  /// The same cache, fetching with [fileService] and keeping its records in
  /// [repo] and its files in [fileSystem].
  @visibleForTesting
  SkyImageCacheManager.storedIn({
    required CacheInfoRepository repo,
    required FileSystem fileSystem,
    required FileService fileService,
  }) : this._(configFor(fileService, repo: repo, fileSystem: fileSystem));

  /// The cache of [config], which [configFor] made: the manager keeps the
  /// records that it put in it, for [trimToByteBound] to read.
  SkyImageCacheManager._(super.config) : _records = config.repo;

  /// The records of the cache: the repository in [config], as it was given or
  /// as the platform keeps it.
  final CacheInfoRepository _records;

  /// The hosts whose refused pictures the log tells of.
  final Set<String> _refusedOf = <String>{};

  static const int _mostRefusedOf = 20;

  /// One line for each host, and for [_mostRefusedOf] of them: a list can name a
  /// thousand such pictures. The line has the host and no more of [url], which can
  /// hold a key.
  @override
  void artworkRefused(String url, ArtworkTooLarge why) {
    final host = publicHostOf(Uri.tryParse(url)?.host ?? '');
    if (_refusedOf.length < _mostRefusedOf && _refusedOf.add(host)) {
      talker.warning('Artwork from $host is too large and is not shown: $why');
    }
  }

  /// Clears the marks of its file service ([SkyImageFileService.forgetDownHosts]).
  /// The app calls it on each change of connectivity, which it watches for the
  /// whole session, and on each return to the foreground (plan 1G's
  /// `AppStartup`). A cache that fetches with another kind of file service has
  /// none, and this does nothing.
  void forgetDownHosts() {
    final service = config.fileService;
    if (service is SkyImageFileService) service.forgetDownHosts();
  }

  /// Takes the oldest objects beyond [maxBytes] out of the cache, files and
  /// records, and gives how many it took out (1F Ruling 43).
  ///
  /// 1. It opens the records for itself (`open`), and closes them again
  ///    (`close`) when it is done, whether it finishes, stops or throws. The
  ///    cache opens them as it is made, but on sqflite nothing can be read
  ///    until that open is done, and the trim may come first: plan 1G's idle
  ///    task can be what makes the cache. The repositories count their
  ///    connections, and only the last `close` truly closes: so the trim's own
  ///    `open` waits for one that is under way, the cache's open stays open,
  ///    and over records that nobody has open the trim opens and closes its
  ///    own. It waits for the open for at most [recordsOpenTimeout]: the
  ///    library completes an open only when it succeeds, so after one that
  ///    failed every later open waits for ever, and a trim that never ended
  ///    would hold plan 1G's idle queue, which runs one task at a time. Past
  ///    that it throws a `TimeoutException` that says the records did not
  ///    open, having read, removed and closed nothing. Its open never
  ///    completed, so it does not close, and the connection count stays one
  ///    higher: harmless, since the repository is the cache's own, which holds
  ///    it open for the life of the process anyway. Plan 1G's recurring task
  ///    logs the throw by its type and tries again after its floor.
  /// 2. It reads the records once, with `getAllObjects` of the cache's own
  ///    repository. It works out the objects beyond the bound newest touched
  ///    first: their recorded lengths are added up, and the object that passes
  ///    [maxBytes] and every one older are beyond. A length that was never
  ///    recorded counts as nothing, and an object with no touched time is the
  ///    oldest.
  /// 3. It takes those oldest touched first. Before each one it awaits
  ///    [beforeEachRemoval], when it is given, and stops there when it answers
  ///    false, giving the number it took out so far. Then it reads that
  ///    object's record again by its key (`get`), and moves on, taking nothing
  ///    out, unless the record is still the one it read: the same id, and
  ///    touched no later. So an object whose record the library has written
  ///    since the read, as it does when a look-up reads a record and when it
  ///    saves a download, stays, and so do a record made again for the key and
  ///    one that is gone.
  /// 4. Otherwise it calls [removeFile] with the key, which takes the record,
  ///    the file and the library's memory entry out together.
  ///
  /// Each step awaits, so frames run between steps. An idle task yields
  /// between its steps (spec §5.12), and the read is one step and each removal
  /// another: [beforeEachRemoval] is where the task yields. Plan 1G's idle
  /// task `artwork.disk-bound` passes one over its `IdleContext`, which waits
  /// while the scheduler asks it to yield and answers false once the task is
  /// cancelled. It is awaited before the record is read again, so the check is
  /// made after the wait, just before the removal.
  ///
  /// What it read is good for this call alone, and nothing of it is kept for
  /// the next. Nothing calls it before plan 1G.
  Future<int> trimToByteBound({Future<bool> Function()? beforeEachRemoval}) =>
      _withRecords(() => _trimToByteBound(beforeEachRemoval));

  /// What [action] gives, run with the records open: opened for it, waiting at
  /// most [recordsOpenTimeout], and closed again, as [trimToByteBound] says.
  Future<T> _withRecords<T>(Future<T> Function() action) async {
    await _records.open().timeout(
      recordsOpenTimeout,
      onTimeout: () => throw TimeoutException(
        'The artwork cache\'s records did not open within '
        '${recordsOpenTimeout.inSeconds} s',
        recordsOpenTimeout,
      ),
    );
    try {
      return await action();
    } finally {
      await _records.close();
    }
  }

  Future<int> _trimToByteBound(
    Future<bool> Function()? beforeEachRemoval,
  ) async {
    final newestFirst = [...await _records.getAllObjects()]
      ..sort((a, b) => _touched(b).compareTo(_touched(a)));
    var kept = 0;
    final beyond = <CacheObject>[];
    for (final object in newestFirst) {
      kept += object.length ?? 0;
      if (kept > maxBytes) beyond.add(object);
    }
    var removed = 0;
    for (final read in beyond.reversed) {
      if (beforeEachRemoval != null && !await beforeEachRemoval()) break;
      final record = await _records.get(read.key);
      if (record == null ||
          record.id != read.id ||
          _touched(record).isAfter(_touched(read))) {
        continue;
      }
      await removeFile(read.key);
      removed++;
    }
    return removed;
  }

  /// How many bytes of files the cache holds, by the length it records for
  /// each: what [maxBytes] bounds, and what [emptyCache] gives back.
  Future<int> totalBytes() => _withRecords(() async {
    final records = _records;
    if (records is CacheObjectProvider) {
      final rows = await records.db!.rawQuery(
        'SELECT SUM(${CacheObject.columnLength}) AS bytes FROM cacheObject',
      );
      return rows.single['bytes'] as int? ?? 0;
    }
    var bytes = 0;
    for (final object in await records.getAllObjects()) {
      bytes += object.length ?? 0;
    }
    return bytes;
  });

  /// Deletes every picture the cache has a record of, file and record.
  ///
  /// It takes the place of the library's own, which asks for each of up to
  /// 2,000 files on the UI isolate, and stops short at the first one that
  /// cannot be deleted. Here a worker deletes the files, and the records of
  /// those that are gone go after them.
  ///
  /// - **By name.** Only files that a record names go: on the desktops the
  ///   folder lies in the temporary directory that other programs use too, and
  ///   its name is the library's, not the app's.
  /// - **Pictures on the screen stay:** they are in memory. One that is asked
  ///   for next is fetched again, and one on its way is kept, with its record.
  /// - **A file that cannot be deleted** (Windows, while something reads it)
  ///   keeps its record, so the trim or the next clear takes it. The others go
  ///   all the same, and then this throws a [FileSystemException].
  @override
  Future<void> emptyCache() => _withRecords(() async {
    final files = await _recordedFiles();
    if (files.isEmpty) return;
    final folder = (await config.fileSystem.createFile('any')).parent.path;
    final paths = [for (final file in files) p.join(folder, file.path)];
    final left = await _deleteOnWorker(paths);
    // Read again: a picture fetched anew meanwhile has a new file under its old
    // record, and keeps both.
    final now = {for (final file in await _recordedFiles()) file.id: file.path};
    await _records.deleteAll([
      for (final (index, file) in files.indexed)
        if (!left.contains(index) && now[file.id] == file.path) file.id,
    ]);
    store.emptyMemoryCache();
    if (left.isNotEmpty) {
      throw FileSystemException(
        '${left.length} of ${files.length} pictures could not be deleted',
        folder,
      );
    }
  });

  /// The id and the file of every record, by id. From sqflite they come
  /// [_recordsPerRead] at a time and without their other columns: all of them
  /// in one answer would hold the UI isolate too long on a weak device.
  Future<List<({int id, String path})>> _recordedFiles() async {
    final records = _records;
    if (records is! CacheObjectProvider) {
      return [
        for (final object in await records.getAllObjects())
          if (object.id case final id?) (id: id, path: object.relativePath),
      ];
    }
    final files = <({int id, String path})>[];
    for (;;) {
      final rows = await records.db!.rawQuery(
        'SELECT ${CacheObject.columnId}, ${CacheObject.columnPath} '
        'FROM cacheObject WHERE ${CacheObject.columnId} > ? '
        'ORDER BY ${CacheObject.columnId} LIMIT $_recordsPerRead',
        [files.lastOrNull?.id ?? -1],
      );
      for (final row in rows) {
        files.add((
          id: row[CacheObject.columnId]! as int,
          path: row[CacheObject.columnPath]! as String,
        ));
      }
      if (rows.length < _recordsPerRead) return files;
    }
  }

  static const int _recordsPerRead = 500;

  /// When [object] was last touched, which is the oldest time there is when it
  /// says none.
  static DateTime _touched(CacheObject object) =>
      object.touched ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// The key of the cache: the default cache's, which is v2's.
  static const String key = DefaultCacheManager.key;

  /// How many objects the cache holds.
  static const int maxObjects = 2000;

  /// How many bytes of files the cache holds, by the length it records for each:
  /// about 500 MB.
  static const int maxBytes = 500 * 1024 * 1024;

  /// How long an object is kept.
  static const Duration stalePeriod = Duration(days: 30);

  /// How long [trimToByteBound] waits for the cache's records to open before
  /// it gives up.
  static const Duration recordsOpenTimeout = Duration(seconds: 10);

  /// The configuration of the cache: [key], [maxObjects] and [stalePeriod],
  /// [fileService] to fetch with, and [repo] and [fileSystem] to keep its
  /// records and files in, as they are given.
  ///
  /// A [repo] that is null is the platform's ([platformRepository]), and a
  /// [fileSystem] that is null is the platform's too: the one that `Config` builds
  /// when it is left out, in which a file is there whole or not at all
  /// ([WholeFileSystem]).
  @visibleForTesting
  static Config configFor(
    FileService fileService, {
    CacheInfoRepository? repo,
    FileSystem? fileSystem,
  }) => Config(
    key,
    stalePeriod: stalePeriod,
    maxNrOfCacheObjects: maxObjects,
    repo: repo ?? platformRepository(),
    fileSystem: fileSystem ?? WholeFileSystem(IOFileSystem(key)),
    fileService: fileService,
  );

  /// The records of the cache as the platform keeps them, which is what
  /// `Config` builds for itself when it is given none: sqflite
  /// (`CacheObjectProvider`) on Android, iOS and macOS, and a JSON file
  /// (`JsonCacheInfoRepository`) elsewhere. The cache makes that choice itself,
  /// here and nowhere else, so that a test can ask what each platform gets.
  ///
  /// Neither repository does anything until it is opened, so this starts no
  /// plugin. [operatingSystem] is a `Platform.operatingSystem` name, for a test
  /// to ask what another platform gets; it is this one's when it is left out.
  @visibleForTesting
  static CacheInfoRepository platformRepository({String? operatingSystem}) =>
      switch (operatingSystem ?? Platform.operatingSystem) {
        'android' || 'ios' || 'macos' => CacheObjectProvider(databaseName: key),
        _ => JsonCacheInfoRepository(databaseName: key),
      };
}

/// Deletes the files at [paths] on a worker isolate, and gives the places in
/// [paths] of those that are still there. One that was not there is no error.
///
/// Top-level, so that the closure it sends holds [paths] and nothing else.
Future<Set<int>> _deleteOnWorker(List<String> paths) => Isolate.run(() {
  final left = <int>{};
  for (final (index, path) in paths.indexed) {
    final file = File(path);
    try {
      file.deleteSync();
    } on FileSystemException {
      if (file.existsSync()) left.add(index);
    }
  }
  return left;
}, debugName: 'artwork-clear');

/// The config of the one client that fetches artwork: sky_net's defaults, with
/// the browser's user agent, one retry where the default is two, a receive
/// timeout of 15 s where it is 30 s, no coalescing, and `gzip` off, for
/// [SkyImageFileService] asks for it and unpacks it.
///
/// Every image waits for one of the six fetch slots of [SkyImageFileService],
/// and `flutter_cache_manager` shares them across all hosts and serves the
/// images in order, so one dead poster host can hold up every image queued
/// behind it. The config keeps what a dead host costs to about 31 s per image,
/// whichever way it is dead:
///
/// - **It cannot be reached.** A failed connection or a timeout is tried once
///   more, not twice: 15 s to connect, a short wait, and 15 s again. That is
///   about 31 s, where two retries make it about 47 s. One retry still covers a
///   blip.
/// - **It accepts the connection and says nothing.** The receive timeout also
///   bounds the wait for an answer's headers. At sky_net's 30 s that would be
///   about 61 s even with one retry, so it is 15 s, and this too costs about
///   31 s.
///
/// The connect timeout stays at sky_net's 15 s, because the DoH guards
/// (`dohResolveGuard`, 6 s) sit inside it. Coalescing is off because the
/// coalescer skips stream requests anyway, which every image request is. Every
/// status reaches the cache as an answer, because the file service accepts them
/// all, so the policy's list of statuses never applies.
///
/// The app's `skyImageCacheManagerProvider` builds the client from it, with
/// `createSkyDio` and no clearance hook.
const SkyHttpConfig artworkHttpConfig = SkyHttpConfig(
  userAgent: kDefaultBrowserUserAgent,
  receiveTimeout: Duration(seconds: 15),
  retry: RetryPolicy(maxRetries: 1),
  coalesce: false,
  gzip: false,
);

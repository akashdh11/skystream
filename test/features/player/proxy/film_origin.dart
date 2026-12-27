// A loopback origin with one film, which sends any part of it: as fast as it
// can, only so fast over each connection, or only so fast over all together.
import 'dart:async';
import 'dart:typed_data';

import 'raw_origin.dart';

/// The bytes of every film here from [from] up to the one before [to]. No two
/// places look alike, and it doesn't start like a manifest.
Uint8List filmBytes(int from, int to) => Uint8List.fromList([
  for (var at = from; at < to; at++)
    (at * 7 + (at >> 8) * 13 + (at >> 16) * 29) & 0xFF,
]);

/// A part of the film, by its first byte and its last. A request for the film
/// to its end has none.
typedef Part = (int from, int? last);

final class FilmOrigin {
  FilmOrigin._(
    this.length,
    this.each,
    this._all,
    this._most,
    this._lot,
    this._ramp,
  );

  /// Starts an origin whose film has [length] bytes. It sends [each] bytes a
  /// second over a connection, or [all] over all of them, and has a 429 for a
  /// request too many when [most] are under way. With a [lot] each connection
  /// has its speed for life, by its number: so many bytes a second, or null for
  /// as fast as it can. With a [ramp] each request has its speed by how long it
  /// has been answered.
  ///
  /// [instead] may answer a request itself, and then says so.
  static Future<FilmOrigin> start({
    required int length,
    int? each,
    int? all,
    int? most,
    int? Function(int connection)? lot,
    int Function(Duration age)? ramp,
    FutureOr<bool> Function(RawRequest request, FilmOrigin origin)? instead,
  }) async {
    final origin = FilmOrigin._(length, each, all, most, lot, ramp);
    origin.raw = await RawOrigin.start((request) async {
      final part = partOf(request);
      if (part != null) {
        origin.asked.add(part);
        origin.askedOver.add(origin.connectionOf(request));
      }
      if (await instead?.call(request, origin) ?? false) return;
      await origin.send(request);
    });
    return origin;
  }

  final int length;

  /// How many bytes a second come over a connection. It may change while a part
  /// is on its way: with 0 the line is gone.
  int? each;

  /// Nothing comes over the connections that have a speed while this is so.
  bool standsStill = false;
  final int? _all;
  final int? _most;
  final int? Function(int connection)? _lot;
  final int Function(Duration age)? _ramp;
  late final RawOrigin raw;
  final List<Future<void>> _connections = [];

  /// The parts that were asked for, in the order the requests came.
  final List<Part> asked = [];

  /// The connection that each of these came over, by its number.
  final List<int> askedOver = [];

  /// The number of the connection that [request] came over, from 0.
  int connectionOf(RawRequest request) {
    final known = _connections.indexOf(request.gone);
    if (known >= 0) return known;
    _connections.add(request.gone);
    return _connections.length - 1;
  }

  /// How many requests it answers now, and the most it did at once.
  int underWay = 0;
  int mostUnderWay = 0;

  /// How many it has refused.
  int refused = 0;

  Uri uri(String path) => Uri.parse(raw.url(path));

  /// What [request] wants of the film; null when it names no range.
  static Part? partOf(RawRequest request) {
    final range = RegExp(r'bytes=(\d+)-(\d*)')
        .firstMatch(request.named('range').join());
    return range == null
        ? null
        : (int.parse(range[1]!), int.tryParse(range[2]!));
  }

  /// Sends what [request] wants, all of it or only the first [bytes].
  Future<void> send(RawRequest request, {int? bytes}) async {
    if (_most case final most? when underWay >= most) {
      refused++;
      return request.answer([
        'HTTP/1.1 429 Too Many Requests',
        'Content-Length: 0',
      ]);
    }
    underWay++;
    if (underWay > mostUnderWay) mostUnderWay = underWay;
    var here = true;
    void stopped() {
      if (here) underWay--;
      here = false;
    }

    unawaited(request.gone.whenComplete(stopped));

    final drawn = _lot?.call(connectionOf(request));
    final part = partOf(request);
    final from = part?.$1 ?? 0;
    final end = (part?.$2 ?? length - 1) + 1;
    final last = end > length ? length : end;
    request.send(
      [
        part == null ? 'HTTP/1.1 200 OK' : 'HTTP/1.1 206 Partial Content',
        'Content-Type: video/mp4',
        'Accept-Ranges: bytes',
        'ETag: "film"',
        'Content-Length: ${last - from}',
        if (part != null) 'Content-Range: bytes $from-${last - 1}/$length',
        '\r\n',
      ].join('\r\n'),
    );
    final stop = bytes == null ? last : from + bytes;
    var at = from;
    // What is due is counted by the clock: a timer may come late.
    final watch = Stopwatch()..start();
    var before = 0;
    var due = 0.0;
    while (here && at < stop) {
      final speed = _ramp?.call(watch.elapsed) ?? (_lot == null ? each : drawn);
      if ((speed, _all) == (null, null)) {
        due = (stop - at).toDouble();
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (!here) break;
        final now = watch.elapsedMicroseconds;
        if (!standsStill) {
          due += (speed ?? _all! / underWay) * (now - before) / 1e6;
        }
        before = now;
      }
      final next = at + due.floor() > stop ? stop : at + due.floor();
      due -= next - at;
      if (here && next > at) request.send(filmBytes(at, next));
      at = next;
    }
    stopped();
  }

  Future<void> close() => raw.close();
}

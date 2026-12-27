// How some TV archives send a file: from the last full piece of so many bytes on,
// and they say that it is the place that was asked for.
import 'dart:io';
import 'dart:math';

final _begins = RegExp(r'^bytes=(\d+)-(\d*)');

/// What such a server reads for [range]: the same length from another place.
String rangeInPieces(String range, int piece) {
  final asked = _begins.firstMatch(range);
  if (asked == null) return range;
  final from = int.parse(asked[1]!);
  final by = from % piece;
  final to = int.tryParse(asked[2]!);
  if (by == 0) return range;
  return 'bytes=${from - by}-${to == null ? '' : to - by}';
}

/// What it says of [answer], and so much of it. Null where nobody has asked for a
/// part with [range].
({String says, int length, Stream<List<int>> body})? answerInPieces(
  String range,
  HttpClientResponse answer,
) {
  final begin = _begins.firstMatch(range)?[1];
  if (begin == null || answer.statusCode != HttpStatus.partialContent) {
    return null;
  }
  final from = int.parse(begin);
  final size = int.parse(
    answer.headers.value('content-range')!.split('/').last,
  );
  final length = min(answer.contentLength, size - from);
  return (
    says: 'bytes $from-${from + length - 1}/$size',
    length: length,
    body: _first(length, answer),
  );
}

Stream<List<int>> _first(int length, Stream<List<int>> all) async* {
  var left = length;
  await for (final some in all) {
    yield some.length > left ? some.sublist(0, left) : some;
    if ((left -= some.length) <= 0) return;
  }
}

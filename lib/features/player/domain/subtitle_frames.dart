/// Subtitle files that count the film's pictures instead of its seconds, as
/// MicroDVD's do: `{1025}{1110}Hello|there`. They are called .sub, or .txt.
///
/// Not every engine reads them, and none can tell what a film's rate is where
/// neither says it. So a download in this format is written as SubRip, which
/// they all read alike.
library;

import 'dart:convert';

import 'subtitle_cues.dart' show decodeSubtitleBytes;

/// The rate most films are made at. A file is read with it where neither the
/// file nor the film says one.
const double _usualRate = 24000 / 1001;

/// The rates that films have. A file or an engine may round them: 23.98, 29.97.
/// Over two hours that comes to more than a second.
const List<double> _filmRates = [
  _usualRate,
  24,
  25,
  30000 / 1001,
  30,
  48,
  50,
  60000 / 1001,
  60,
];
const double _slowest = 10;
const double _fastest = 121;

/// How long a line stays that doesn't say when it goes, if no other comes.
const Duration _openLine = Duration(seconds: 5);

/// How far into a file its first line is looked for.
const int _head = 1024;

/// More than any film's lines come to. A larger .sub holds pictures.
const int largestFramesFile = 5 * 1024 * 1024;

/// More than any line comes to.
const int _longestRow = 4096;

final RegExp _row = RegExp(r'^\{(\d{1,9})\}\{(\d{0,9})\}(.*)$');

/// How every line looks, which some files begin with: `{DEFAULT}{}{C:$00FFFF}`.
final RegExp _default = RegExp(r'^\{DEFAULT\}\{\}', caseSensitive: false);

/// A rate as a file's first line has it: alone, or in what the program that made
/// it says of the film, `movie info: XVID 640x272 23.976fps 700 MB`.
final RegExp _rateAlone = RegExp(r'^\s*(\d{2,3}(?:[.,]\d{1,6})?)\s*$');
final RegExp _rateInWords = RegExp(
  r'(?<![\d.,])(\d{2,3}(?:[.,]\d{1,6})?) ?fps\b',
  caseSensitive: false,
);

/// `{y:i}`: how the line looks that it stands in, and `{Y:i}`, all of them.
final RegExp _tag = RegExp(r'\{([a-zA-Z]):([^{}]{0,64})\}');

const List<int> _utf8Mark = [0xEF, 0xBB, 0xBF];

/// Whether the subtitle file [bytes] is timed in frames.
bool isTimedInFrames(List<int> bytes) =>
    _rows(bytes.length > _head ? bytes.sublist(0, _head) : bytes).isNotEmpty;

/// [bytes], a file timed in frames, as SubRip. Null when it is no such file, is
/// larger than one can be ([largestFramesFile]), or has no line to show.
///
/// The pictures are counted at the rate that the file names in its first line,
/// or else at the film's, [frameRate]. A film with each picture twice counts as
/// one of half its rate.
///
/// The letters stay in the encoding they are in, which whoever shows them finds
/// out or is told by the viewer; only UTF-16 becomes UTF-8. In Chinese and
/// Japanese ones a letter may hold the byte of a `|`: that line breaks there.
List<int>? subRipOfFrames(List<int> bytes, {double? frameRate}) {
  if (bytes.length > largestFramesFile) return null;
  final rows = _rows(bytes);
  if (rows.isEmpty) return null;
  final named = _namedRate(rows.first);
  final rate = named ?? _filmsRate(frameRate);
  Duration at(String frame) =>
      Duration(microseconds: (int.parse(frame) * 1000000 / rate).round());

  final out = StringBuffer();
  var number = 0;
  for (final (index, row) in rows.indexed.skip(named == null ? 0 : 1)) {
    final start = at(row.start);
    var end = row.end.isEmpty ? start + _openLine : at(row.end);
    if (row.end.isEmpty && index + 1 < rows.length) {
      final next = at(rows[index + 1].start);
      if (next > start && next < end) end = next;
    }
    final text = _textOf(row.text);
    if (end <= start || text.isEmpty) continue;
    out.write('${++number}\n${_time(start)} --> ${_time(end)}\n$text\n\n');
  }
  if (number == 0) return null;
  return _isUtf16(bytes)
      ? utf8.encode('$out')
      : [if (_isMarkedUtf8(bytes)) ..._utf8Mark, ...latin1.encode('$out')];
}

typedef _Row = ({String start, String end, String text});

/// The lines of a file timed in frames; none when its first is no such line.
List<_Row> _rows(List<int> bytes) {
  final text = _isUtf16(bytes)
      ? decodeSubtitleBytes(bytes)
      : latin1.decode(_isMarkedUtf8(bytes) ? bytes.sublist(3) : bytes);
  final rows = <_Row>[];
  for (var line in const LineSplitter().convert(text)) {
    line = _trimmed(line);
    if (line.isEmpty) continue;
    final row = line.length > _longestRow ? null : _row.firstMatch(line);
    if (row != null) {
      rows.add((start: row[1]!, end: row[2]!, text: row[3]!));
    } else if (rows.isEmpty && !_default.hasMatch(line)) {
      return const [];
    }
  }
  return rows;
}

/// [line] without the blanks of ASCII at its ends. [String.trim] takes more:
/// read byte by byte, a letter of another script may end in what looks like one.
String _trimmed(String line) {
  bool isBlank(int at) => line[at] == ' ' || line[at] == '\t';
  var start = 0;
  var end = line.length;
  while (start < end && isBlank(start)) {
    start++;
  }
  while (end > start && isBlank(end - 1)) {
    end--;
  }
  return line.substring(start, end);
}

bool _isUtf16(List<int> bytes) =>
    bytes.length > 1 &&
    (bytes[0] == 0xFF && bytes[1] == 0xFE ||
        bytes[0] == 0xFE && bytes[1] == 0xFF);

bool _isMarkedUtf8(List<int> bytes) =>
    bytes.length > 2 &&
    bytes[0] == _utf8Mark[0] &&
    bytes[1] == _utf8Mark[1] &&
    bytes[2] == _utf8Mark[2];

/// The rate that a file names in its first line, `{1}{1}23.976`, or null: many
/// name none.
double? _namedRate(_Row first) {
  if (int.parse(first.start) > 1) return null;
  final text = first.text.replaceAll(_tag, '');
  final inWords = _rateInWords.firstMatch(text)?[1];
  final said = inWords ?? _rateAlone.firstMatch(text)?[1];
  if (said == null) return null;
  final rate = _exactly(double.parse(said.replaceAll(',', '.')));
  if (rate < _slowest || rate >= _fastest) return null;
  // On the screen for a while, a number may be what somebody says: `42`.
  final isShown = first.end.isNotEmpty && int.parse(first.end) > 1;
  final isOne = said.contains(RegExp('[.,]')) && _filmRates.contains(rate);
  return inWords != null || !isShown || isOne ? rate : null;
}

double _filmsRate(double? rate) {
  // Also one that is no number, or that an engine made up.
  if (rate == null || !(rate >= _slowest && rate < _fastest)) {
    return _usualRate;
  }
  while (rate! > 31) {
    rate /= 2;
  }
  return _exactly(rate);
}

/// The rate that [rate] is short for, or [rate] itself.
double _exactly(double rate) => _filmRates.firstWhere(
  (exact) => (exact - rate).abs() < 0.01,
  orElse: () => rate,
);

/// What a line shows, broken at `|`, its italics and bold as SubRip has them.
/// Its colours, fonts and places are left out.
String _textOf(String row) {
  var allItalic = false;
  var allBold = false;
  final lines = <String>[];
  for (var line in row.split('|')) {
    var italic = false;
    var bold = false;
    line = _trimmed(
      line.replaceAllMapped(_tag, (tag) {
        final look = tag[2]!.toLowerCase();
        if (tag[1] == 'Y') {
          allItalic |= look.contains('i');
          allBold |= look.contains('b');
        } else if (tag[1] == 'y') {
          italic |= look.contains('i');
          bold |= look.contains('b');
        }
        return '';
      }),
    );
    if (line.startsWith('/')) {
      italic = true;
      line = line.substring(1);
    }
    // An empty one would end the cue.
    if (line.isEmpty) continue;
    if (italic || allItalic) line = '<i>$line</i>';
    if (bold || allBold) line = '<b>$line</b>';
    lines.add(line);
  }
  return lines.join('\n');
}

String _time(Duration time) {
  String two(int number) => '$number'.padLeft(2, '0');
  final thousandths = '${time.inMilliseconds % 1000}'.padLeft(3, '0');
  return '${two(time.inHours)}:${two(time.inMinutes % 60)}:'
      '${two(time.inSeconds % 60)},$thousandths';
}

import 'dart:convert';

import 'ts_packets.dart';

/// A part of a stream's subtitles, and where it lies in the film.
final class TextPart {
  const TextPart(
    this.text, {
    required this.at,
    required this.time,
    this.stretch = 0,
    this.stretchAt = Duration.zero,
    this.clock,
  });

  final String text;

  /// When it begins in the film and how long it plays, by its list.
  final Duration at;
  final Duration time;

  /// How many breaks the picture has before it, and when the last of them was.
  final int stretch;
  final Duration stretchAt;

  /// What the picture's clock says at that break ([clockOf]), or null when
  /// nobody could read it.
  final int? clock;
}

/// Makes one WebVTT of [parts], with their times on the film's clock, which
/// begins at 0 (plan 5D, R5). Null when none of them has a line in it.
///
/// Each part says at which moment of the picture's clock its own times begin,
/// or nothing when they are that clock's. Where that leads far away from the
/// part's place in its list, the site has meant something else: the times count
/// from the film's beginning, or from the part's.
///
/// What isn't WebVTT is a [FormatException]. A part without anything is one that
/// nobody speaks in.
String? joinTexts(List<TextPart> parts) {
  final read = [for (final part in parts) _Read(part)];
  final byStretch = <int, List<_Read>>{};
  for (final it in read) {
    (byStretch[it.part.stretch] ??= []).add(it);
  }
  final offsets = byStretch.map(
    (stretch, its) => MapEntry(stretch, _wayOf(its)),
  );

  final lines = <_Line>[];
  // The last line of each text. One that goes over the end of a part stands in
  // the next one again, whole or only its rest.
  final last = <String, _Line>{};
  for (final it in read) {
    final by = offsets[it.part.stretch]!(it);
    for (final line in it.lines) {
      final from = line.from + by;
      final to = line.to + by;
      if (to <= Duration.zero || to <= from) continue;
      final what = '${line.settings}\n${line.text}';
      final before = last[what];
      if (before != null &&
          from >= before.from - _rounding &&
          from <= before.to + _rounding) {
        if (to > before.to) before.to = to;
        continue;
      }
      final own = _Line(
        from.isNegative ? Duration.zero : from,
        to,
        line.settings,
        line.text,
      );
      lines.add(own);
      last[what] = own;
    }
  }
  if (lines.isEmpty) return null;
  // Two that begin together stay as they were.
  final order = [for (final (k, line) in lines.indexed) (k, line)]
    ..sort((a, b) {
      final byTime = a.$2.from.compareTo(b.$2.from);
      return byTime == 0 ? a.$1 - b.$1 : byTime;
    });
  final out = StringBuffer('WEBVTT\n');
  for (final style in {for (final it in read) ...it.styles}) {
    out.write('\n$style\n');
  }
  for (final (_, line) in order) {
    out
      ..write('\n${_written(line.from)} --> ${_written(line.to)}')
      ..write(line.settings.isEmpty ? '\n' : ' ${line.settings}\n')
      ..write('${line.text}\n');
  }
  return '$out';
}

/// The first of the ways to read times by which most of the parts [its], all of
/// one stretch, lie where their list has them.
Duration Function(_Read it) _wayOf(List<_Read> its) {
  // When nobody knows the picture's clock, the first part begins with it that
  // says something of a clock: an empty one doesn't.
  final first = its.firstWhere((it) => it.hasClock, orElse: () => its.first);
  final own = first.clock - first.local.inMicroseconds * 9 ~/ 100;
  Duration Function(_Read it) byClock(int clock) =>
      (it) =>
          it.part.stretchAt -
          it.local +
          Duration(microseconds: tsLater(it.clock, clock) * 100 ~/ 9);
  final spoken = its.where((it) => it.lines.isNotEmpty).toList();
  int inPlace(Duration Function(_Read it) way, {Duration within = _near}) =>
      spoken.where((it) => it.isInPlace(way(it), within: within)).length;

  var clocked = byClock(first.part.clock ?? own);
  final before = first.part.at - first.part.stretchAt;
  if (first.part.clock == null && before > Duration.zero) {
    // Its clock is that of the stretch when the site gives all parts the same,
    // and else that of its own place. Both can be near enough, so the one that
    // is right about more lines counts.
    final placed = byClock(own - before.inMicroseconds * 9 ~/ 100);
    const exactly = Duration.zero;
    if (inPlace(placed, within: exactly) > inPlace(clocked, within: exactly)) {
      clocked = placed;
    }
  }
  for (final way in [
    clocked,
    (_Read _) => Duration.zero,
    (_Read it) => it.part.at,
  ]) {
    if (inPlace(way) * 2 >= spoken.length) return way;
  }
  return clocked;
}

/// A line, and when it is seen.
final class _Line {
  _Line(this.from, this.to, this.settings, this.text);

  final Duration from;
  Duration to;

  /// Where on the picture it stands, as WebVTT writes it.
  final String settings;
  final String text;
}

/// What a part says.
final class _Read {
  _Read(this.part) {
    final rows = const LineSplitter().convert(
      part.text.startsWith('\ufeff') ? part.text.substring(1) : part.text,
    );
    if (rows.every((row) => row.trim().isEmpty)) return;
    if (!rows.first.startsWith('WEBVTT')) throw const FormatException();
    // The header goes on up to the first empty row. Some leave that out.
    var k = 1;
    for (; k < rows.length; k++) {
      final row = rows[k].trim();
      if (row.isEmpty || row.contains('-->')) break;
      if (row.startsWith(_map)) _readMap(row.substring(_map.length));
    }
    while (k < rows.length) {
      final row = rows[k].trim();
      if (_timing.firstMatch(row) case final timing?) {
        final text = <String>[];
        for (k++; k < rows.length; k++) {
          if (rows[k].trim().isEmpty || rows[k].contains('-->')) break;
          text.add(rows[k].trimRight());
        }
        _take(timing, text.join('\n').replaceAll(_innerTime, ''));
      } else if (row == 'STYLE' || row == 'REGION') {
        final style = <String>[];
        for (; k < rows.length && rows[k].trim().isNotEmpty; k++) {
          style.add(rows[k]);
        }
        styles.add(style.join('\n'));
      } else if (_remark.hasMatch(row)) {
        // It goes on up to the next empty row, whatever stands in it.
        while (k < rows.length && rows[k].trim().isNotEmpty) {
          k++;
        }
      } else {
        // A line's name.
        k++;
      }
    }
  }

  final TextPart part;
  final List<_Line> lines = [];
  final List<String> styles = [];

  /// Whether it says at which moment of the picture's clock its own time [local]
  /// is: at [clock].
  bool hasClock = false;
  int clock = 0;
  Duration local = Duration.zero;

  /// Whether its first line is in the place that its list gives it, or [within]
  /// so much of it, when all its times are moved [by] so much.
  bool isInPlace(Duration by, {required Duration within}) {
    final from = lines.first.from + by;
    return from >= part.at - within && from <= part.at + part.time + within;
  }

  void _readMap(String value) {
    hasClock = true;
    for (final said in value.split(',')) {
      final colon = said.indexOf(':');
      if (colon < 0) continue;
      final what = said.substring(colon + 1).trim();
      switch (said.substring(0, colon).trim().toUpperCase()) {
        case 'MPEGTS':
          clock = int.tryParse(what) ?? 0;
        case 'LOCAL':
          local = _timeIn(what) ?? Duration.zero;
      }
    }
  }

  void _take(RegExpMatch timing, String text) {
    final from = _timeIn(timing.group(1)!);
    final to = _timeIn(timing.group(2)!);
    if (from == null || to == null || text.trim().isEmpty) return;
    lines.add(_Line(from, to, timing.group(3)!.trim(), text));
  }

  static const String _map = 'X-TIMESTAMP-MAP=';
  static final RegExp _remark = RegExp(r'^NOTE(?:\s|$)');
  static final RegExp _timing = RegExp(r'^(\S+)\s*-->\s*(\S+)(.*)$');

  /// The moment at which a word lights up, in the middle of a text. It would
  /// have to move along.
  static final RegExp _innerTime = RegExp(r'<(?:\d+:)?\d\d:\d\d[.,]\d{3}>');
}

/// `1:02:03.500` or `02:03.500`.
Duration? _timeIn(String text) {
  final match = _time.firstMatch(text);
  if (match == null) return null;
  int number(int group) => int.parse(match.group(group) ?? '0');
  return Duration(
    hours: number(1),
    minutes: number(2),
    seconds: number(3),
    milliseconds: int.parse((match.group(4) ?? '').padRight(3, '0')),
  );
}

final RegExp _time = RegExp(
  r'^(?:(\d{1,4}):)?(\d{1,2}):(\d{1,2})(?:[.,](\d{1,3}))?$',
);

String _written(Duration time) {
  String two(int number) => '$number'.padLeft(2, '0');
  final thousandths = time.inMilliseconds % 1000;
  return '${two(time.inHours)}:${two(time.inMinutes % 60)}:'
      '${two(time.inSeconds % 60)}.${'$thousandths'.padLeft(3, '0')}';
}

/// The clock counts in other steps than the text.
const Duration _rounding = Duration(milliseconds: 2);

/// How far from its place a line may be. The picture's clock often begins at
/// 10 s, which some sites forget in their subtitles; players show those too
/// early as well.
const Duration _near = Duration(seconds: 15);

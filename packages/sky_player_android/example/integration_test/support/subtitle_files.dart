import 'dart:convert';
import 'dart:io';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// One cue of a subtitle file: from when to when, in milliseconds, and its text.
typedef Cue = (int from, int to, String text);

/// An SRT file with [cues], on this device.
Future<ExternalSubtitle> srtOnDevice(
  String name,
  List<Cue> cues, {
  String? label,
}) => onDevice(
  '$name.srt',
  [
    for (final (index, (from, to, text)) in cues.indexed)
      '${index + 1}\n${_time(from)} --> ${_time(to)}\n$text\n',
  ].join('\n'),
  label: label,
);

/// A subtitle file with [text] in it, on this device.
Future<ExternalSubtitle> onDevice(
  String name,
  String text, {
  String? label,
}) async {
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(utf8.encode(text));
  return ExternalSubtitle(uri: file.uri, label: label);
}

String _time(int ms) {
  String two(int number) => '$number'.padLeft(2, '0');
  final at = Duration(milliseconds: ms);
  return '${two(at.inHours)}:${two(at.inMinutes % 60)}:'
      '${two(at.inSeconds % 60)},${'${ms % 1000}'.padLeft(3, '0')}';
}

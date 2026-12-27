import 'dart:io' show Platform;

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'streams_need_app.g.dart';

/// For what a stream needs the open app, so that the person has to be told (plan
/// 5D, R12).
enum StreamNeed {
  /// It goes on by itself.
  nothing,

  /// To begin: the system shows a download that keeps the app awake only when
  /// that has begun in front.
  begin,

  /// All the time.
  all,
}

/// iOS itself fetches whole files alone, and shows a download that keeps the app
/// awake only from [_showsThem] on.
@Riverpod(keepAlive: true)
StreamNeed streamsNeedApp(Ref ref) => !Platform.isIOS
    ? StreamNeed.nothing
    : isIosWithoutProgress(Platform.operatingSystemVersion)
    ? StreamNeed.all
    : StreamNeed.begin;

/// Whether the iOS of [version], as dart:io says it ("Version 18.5 (Build
/// 22F76)"), can't show a download. One that nobody can read is taken for a new
/// one: the note would be wrong there for longer.
bool isIosWithoutProgress(String version) {
  final major = RegExp(r'\d+').firstMatch(version)?[0];
  return major != null && int.parse(major) < _showsThem;
}

const int _showsThem = 26;

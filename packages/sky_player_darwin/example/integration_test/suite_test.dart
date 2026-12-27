// Every device test in one app, so that it is built once.
//
// `tool/acceptance/run.sh` starts it anew for each file, with the file's name
// here in the environment as SUITE. Its table reads from the name what plays
// where a test doesn't say it. Without SUITE all of them run in one start.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'acceptance_test.dart' as acceptance;
import 'bridge_order_test.dart' as order;
import 'bridge_test.dart' as bridge;
import 'containers_test.dart' as containers;
import 'disk_cache_test.dart' as disk_cache;
import 'endless_test.dart' as endless;
import 'files_test.dart' as files;
import 'formats_test.dart' as formats;
import 'gate_test.dart' as gate;
import 'harness_test.dart' as harness;
import 'hls_test.dart' as hls;
import 'last_picture_test.dart' as last_picture;
import 'list_end_test.dart' as list_end;
import 'live_test.dart' as live;
import 'missing_text_test.dart' as missing_text;
import 'mpv_choices_test.dart' as mpv_choices;
import 'mpv_test.dart' as mpv;
import 'no_index_test.dart' as no_index;
import 'one_request_test.dart' as one_request;
import 'opened_anew_test.dart' as opened_anew;
import 'party_test.dart' as party;
import 'pictures_test.dart' as pictures;
import 'pip_test.dart' as pip;
import 'recovery_test.dart' as recovery;
import 'relay_test.dart' as relay;
import 'settings_test.dart' as settings;
import 'silent_channel_test.dart' as silent_channel;
import 'subtitles_test.dart' as subtitles;
import 'system_test.dart' as system;
import 'tracks_test.dart' as tracks;

/// In the order in which they run. The gate is first: it asks what a process
/// does before it has a player.
const _suites = {
  'gate': gate.main,
  'harness': harness.main,
  'bridge': bridge.main,
  'order': order.main,
  'files': files.main,
  'one request': one_request.main,
  'relay': relay.main,
  'no index': no_index.main,
  'disk cache': disk_cache.main,
  'formats': formats.main,
  'containers': containers.main,
  'settings': settings.main,
  'pictures': pictures.main,
  'tracks': tracks.main,
  'opened anew': opened_anew.main,
  'subtitles': subtitles.main,
  'missing text': missing_text.main,
  'hls': hls.main,
  'live': live.main,
  'endless': endless.main,
  'list end': list_end.main,
  'silent channel': silent_channel.main,
  'mpv': mpv.main,
  'mpv choices': mpv_choices.main,
  'system': system.main,
  'pip': pip.main,
  'party': party.main,
  'recovery': recovery.main,
  'last picture': last_picture.main,
  'acceptance': acceptance.main,
};

/// Dart sees no environment on an iPhone, so the name lies in a file there.
String? _only() {
  if (!Platform.isIOS) return Platform.environment['SUITE'];
  final file = File('${Directory.systemTemp.path}/SUITE');
  return file.existsSync() ? file.readAsStringSync() : null;
}

void main() {
  final only = _only();
  // What an iPhone's app prints goes into the system's log alone, and the table
  // reads what the app itself writes.
  runZoned(
    () {
      for (final MapEntry(key: name, value: tests) in _suites.entries) {
        if (only == null || only == name) group('$name:', tests);
      }
    },
    zoneSpecification: Platform.isIOS
        ? ZoneSpecification(print: (_, _, _, line) => stdout.writeln(line))
        : null,
  );
}

import 'package:flutter_test/flutter_test.dart';

import 'bridge_order_test.dart' as bridge_order;
import 'buffers_test.dart' as buffers;
import 'containers_test.dart' as containers;
import 'decoders_test.dart' as decoders;
import 'endless_test.dart' as endless;
import 'errors_test.dart' as errors;
import 'keys_test.dart' as keys;
import 'links_test.dart' as links;
import 'live_test.dart' as live;
import 'next_test.dart' as next;
import 'picture_test.dart' as picture;
import 'playback_test.dart' as playback;
import 'presence_test.dart' as presence;
import 'previews_test.dart' as previews;
import 'reports_test.dart' as reports;
import 'session_test.dart' as session;
import 'shots_test.dart' as shots;
import 'smoke_test.dart' as smoke;
import 'subtitles_test.dart' as subtitles;
import 'support/origin.dart';
import 'tracks_test.dart' as tracks;

/// Every device test in one build and one install, or the groups that
/// `tool/accept.sh --groups` names.
void main() {
  final groups = {
    'smoke': smoke.main,
    'bridge_order': bridge_order.main,
    'playback': playback.main,
    'decoders': decoders.main,
    'containers': containers.main,
    'buffers': buffers.main,
    'next': next.main,
    'previews': previews.main,
    'reports': reports.main,
    'tracks': tracks.main,
    'live': live.main,
    'endless': endless.main,
    'links': links.main,
    'picture': picture.main,
    'subtitles': subtitles.main,
    'shots': shots.main,
    'errors': errors.main,
    'presence': presence.main,
    'keys': keys.main,
    'session': session.main,
  };
  final picked = deviceProperty('debug.sky.groups');
  for (final name in picked.isEmpty ? groups.keys : picked.split(',')) {
    group('$name:', groups[name]!);
  }
}

/// Whether a pick or a tap had the player open its media, read from the
/// player's own record of its session: the newest player screen's QoE log
/// (`QoeLog.latest`), which the device suites read in the app's process,
/// whatever the app-log switch.
library;

import 'package:skystream/features/player/domain/qoe_log.dart'
    show QoeEvent, QoeEventKind, QoeLog;

/// The newest log's last open, or null before one: what [opensAfter] is
/// given, kept before a pick or a tap that opens media.
QoeEvent? latestOpen() {
  final events = QoeLog.latest?.events ?? const <QoeEvent>[];
  final open = lastOpenIndex(events);
  return open < 0 ? null : events[open];
}

/// Whether the player opens anything after [before], the newest log's last open
/// ([latestOpen]) kept before a pick or a tap that opens media: false when no
/// other open came [within] (Ruling 2K-53).
///
/// It reads the newest log's last open, calling [look] between two reads,
/// until that open is another than [before]: a new screen's, or a new one on
/// the same log, an episode's or Retry's. The core loop's [look] is a pump of
/// the app.
///
/// That the media was asked for doesn't say it: the player's own check of a
/// source fetches the WAV before it opens it, so once the WAV is fetched, the
/// last open can still be the one before, an earlier episode's on the same
/// screen, or a failed attempt's before Retry.
Future<bool> opensAfter(
  QoeEvent? before, {
  required Future<void> Function() look,
  Duration within = const Duration(seconds: 30),
}) async {
  final clock = Stopwatch()..start();
  while (true) {
    final open = latestOpen();
    if (open != null && !identical(open, before)) return true;
    if (clock.elapsed >= within) return false;
    await look();
  }
}

/// The index of the last open in [events], or -1 with none: the one search
/// for it, which the seventh case's rules share
/// (`integration_test/support/real_title.dart`).
int lastOpenIndex(List<QoeEvent> events) =>
    events.lastIndexWhere((event) => event.kind == QoeEventKind.open);

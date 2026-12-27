/// What the QoE suite measures of an outage row: what the viewer saw and
/// what recovery did, worked out from the suite's records once the row ends.
/// Pure, so `test/integration_support/qoe_measures_test.dart` pins it without
/// a device.
///
/// Three clocks meet here:
/// - the trace's ([PictureSample.t], [TimedEvent.t]): milliseconds since the
///   suite began watching the player, which was `traceEpochMs` on the
///   device's clock;
/// - the device's, which the QoE log's times are mapped from;
/// - the scenario server's ([ServedRequest.t], `outageStartMs`): the Mac's
///   epoch. `serverOffsetMs` is the server's clock minus the device's, as the
///   suite reads it at every control call.
library;

import 'dart:math' as math;

import 'package:sky_net/sky_net.dart';

/// One reading of the engine's count of video pictures, at [t] on the trace's
/// clock, with the position then. Where an engine has no count, the position
/// stands in for it ([standInCount]).
typedef PictureSample = ({int t, int pos, int decoded});

/// One QoE log event: its kind's name, its time on the trace's clock, and
/// what it carries.
typedef TimedEvent = ({String kind, int t, Map<String, Object?> fields});

/// One request the scenario server answered, at [t] on the server's clock.
/// `taken` is what share of the answer the client took before it hung up, 1 for
/// one that it didn't leave.
typedef ServedRequest = ({
  int t,
  String method,
  String path,
  int status,
  String range,
  double taken,
});

/// The range a recovery check asks for: the probe's first kilobyte
/// ([kProbeSniffBytes]). No player asks for exactly this, so it tells the
/// check's requests from a reopen's.
const String checkRange = 'bytes=0-${kProbeSniffBytes - 1}';

/// Whether [now] shows pictures decoded since [before]. A reopened media
/// counts from 0 again, so a count that falls to a new value above 0 is new
/// pictures too.
bool isNewPicture(PictureSample before, PictureSample now) =>
    now.decoded != before.decoded && now.decoded > 0;

/// The next `decoded` after [before] on an engine that counts no pictures: its
/// position while it moves. While it stands, also at another place as a source
/// opens again, the last one stays, or the jump there would pass for pictures.
int standInCount(
  List<PictureSample> before, {
  required bool moving,
  required int pos,
}) => moving ? pos : before.lastOrNull?.decoded ?? 0;

/// How the picture moved between [from] and [end].
///
/// `frozenMs` is the longest stretch without a new picture, measured between
/// readings (about a second apart), so steady playback reads about 1000.
/// `frozenAt` is the last picture before it, on the trace's clock.
/// `movingAtEnd` is whether a new picture came in the last [tail]. All are
/// null when there are fewer than two readings: a backend with no counts
/// can't be judged.
///
/// Readings from 2 s before [from] are the baseline, so a stretch that began
/// just before the cut is measured from its start.
({int? frozenMs, int? frozenAt, bool? movingAtEnd}) pictureMotion(
  List<PictureSample> pictures, {
  required int from,
  required int end,
  int tail = 5000,
}) {
  final readings = [
    for (final p in pictures)
      if (p.t >= from - 2000 && p.t <= end) p,
  ];
  if (readings.length < 2) {
    return (frozenMs: null, frozenAt: null, movingAtEnd: null);
  }
  var lastNew = readings.first.t;
  var longest = 0;
  var longestFrom = lastNew;
  var movedLately = false;
  void stoodUntil(int t) {
    if (t - lastNew <= longest) return;
    longest = t - lastNew;
    longestFrom = lastNew;
  }

  for (var i = 1; i < readings.length; i++) {
    if (!isNewPicture(readings[i - 1], readings[i])) continue;
    stoodUntil(readings[i].t);
    lastNew = readings[i].t;
    if (readings[i].t >= end - tail) movedLately = true;
  }
  stoodUntil(end);
  return (frozenMs: longest, frozenAt: longestFrom, movingAtEnd: movedLately);
}

/// Where the picture last moved at or before [before]: the position at the
/// last reading that showed new pictures, or null when none did.
int? lastPicturePosition(List<PictureSample> pictures, {required int before}) {
  for (var i = pictures.length - 1; i > 0; i--) {
    if (pictures[i].t > before) continue;
    if (isNewPicture(pictures[i - 1], pictures[i])) return pictures[i].pos;
  }
  return null;
}

/// How much of the film was never shown at or after [cut], where nobody sought:
/// what the position went further than the clock, second by second. A little
/// more than a second at a time is a late reading.
int skippedMs(List<PictureSample> pictures, {required int cut}) {
  var skipped = 0;
  for (var i = 1; i < pictures.length; i++) {
    final (before, after) = (pictures[i - 1], pictures[i]);
    if (after.t < cut) continue;
    final over = (after.pos - before.pos) - (after.t - before.t);
    if (over > 1000) skipped += over;
  }
  return skipped;
}

/// When recovery first noticed something at or after [cut]: its first
/// failure (`error`), wait or check. Null when it noticed nothing.
int? failureNoticed(List<TimedEvent> events, {required int cut}) {
  for (final e in events) {
    if (e.t < cut) continue;
    if (e.kind == 'error' || e.kind == 'wait' || e.kind == 'check') return e.t;
  }
  return null;
}

/// What recovery did from [cut] on, as an outage row reports it: every time
/// in ms after the cut. A wait carries its end's `ms` (null while it runs).
Map<String, Object?> recoveryOf(List<TimedEvent> events, {required int cut}) {
  final after = [
    for (final e in events)
      if (e.t >= cut) e,
  ];
  final waits = <Map<String, Object?>>[];
  for (final e in after) {
    if (e.kind == 'wait') {
      waits.add(<String, Object?>{
        'afterCutMs': e.t - cut,
        'label': e.fields['label'],
        'ms': null,
      });
    } else if (e.kind == 'waitEnd' &&
        waits.isNotEmpty &&
        waits.last['ms'] == null) {
      waits.last['ms'] = e.fields['ms'];
    }
  }
  return <String, Object?>{
    'reopens': [
      for (final e in after)
        if (e.kind == 'reopen')
          <String, Object?>{
            'afterCutMs': e.t - cut,
            'reason': e.fields['reason'],
            'keptPicture': e.fields['keptPicture'] == true,
          },
    ],
    'waits': waits,
    'checks': [
      for (final e in after)
        if (e.kind == 'check')
          <String, Object?>{
            'afterCutMs': e.t - cut,
            'sourceIndex': e.fields['sourceIndex'],
            'kind': e.fields['kind'],
            'status': e.fields['status'],
          },
    ],
    'failovers': [
      for (final e in after)
        if (e.kind == 'failover')
          <String, Object?>{
            'afterCutMs': e.t - cut,
            'to': e.fields['to'],
            'reason': e.fields['reason'],
          },
    ],
    'gaveUp': [
      for (final e in after)
        if (e.kind == 'gaveUp') e.fields['cause'],
    ].firstOrNull,
    'signs': [
      for (final e in after)
        if (e.kind == 'error' && e.fields['sign'] != null) e.fields['sign'],
    ],
  };
}

/// How long after [threshold] (the server's clock) a reopen's first request
/// reached the server: the first GET under [pathPrefix] the server answered
/// with media (200 or 206), other than a check's. Null when none came.
int? reopenAfterServer(
  List<ServedRequest> requests, {
  required int threshold,
  required String pathPrefix,
}) {
  final served = [
    for (final r in requests)
      if (r.t >= threshold &&
          r.method == 'GET' &&
          (r.status == 200 || r.status == 206) &&
          r.range != checkRange &&
          r.path.split('?').first.startsWith(pathPrefix))
        r.t,
  ]..sort();
  return served.isEmpty ? null : served.first - threshold;
}

/// Everything an outage row reports about the picture and the recovery.
///
/// - The reopen's timing (`reopenAfterServerMs`) is counted from when the
///   server was answering again and recovery had noticed the failure,
///   whichever came later: a film that plays on its buffer for 51 s after a
///   20 s drop is reopened at its false end, and that is when its 2 s start.
///   It is measured only when recovery opened something or ended a wait after
///   the cut; a stall the engine rides out by itself has none.
/// - The spot (`spotOffMs`) is where recovery's first open after the cut
///   started, less where the picture last moved before recovery noticed the
///   failure. A step-down's open is the device's, not recovery's, so it is
///   never the one judged. A live reopen starts at the live edge, so a live
///   row has none.
/// - `skippedMs` is what of a film was left out ([skippedMs]).
/// - `stepDowns` is every step-down's time from the cut, those before it
///   too, so one that lands next to the cut shows.
Map<String, Object?> outageMeasures({
  required List<PictureSample> pictures,
  required Set<String> statusSeen,
  required List<TimedEvent> events,
  required List<ServedRequest> requests,
  required int cut,
  required int end,
  required int traceEpochMs,
  required int serverOffsetMs,
  required int outageStartMs,
  required int outageMs,
  required String media,
  required String pathPrefix,
}) {
  int onServer(int t) => traceEpochMs + t + serverOffsetMs;
  final motion = pictureMotion(pictures, from: cut, end: end);
  final noticed = failureNoticed(events, cut: cut);
  final outageEnd = outageStartMs + outageMs;
  final threshold = noticed == null
      ? outageEnd
      : math.max(outageEnd, onServer(noticed));
  final opens = [
    for (final e in events)
      if (e.t >= cut &&
          e.kind == 'open' &&
          e.fields['reason'] != 'first' &&
          e.fields['reason'] != 'step-down')
        e,
  ];
  final acted =
      opens.isNotEmpty || events.any((e) => e.t >= cut && e.kind == 'waitEnd');
  final reopen = opens.firstOrNull;
  final startAt = reopen?.fields['startAtMs'];
  final stoppedAt = lastPicturePosition(
    pictures,
    before: noticed ?? reopen?.t ?? end,
  );
  return <String, Object?>{
    'media': media,
    'outageMs': outageMs,
    'pictureFrozenMs': motion.frozenMs,
    'pictureFrozeAfterCutMs': switch (motion.frozenAt) {
      final at? => at - cut,
      null => null,
    },
    'pictureMovingAtEnd': motion.movingAtEnd,
    'statusSeen': [...statusSeen]..sort(),
    ...recoveryOf(events, cut: cut),
    'stepDowns': [
      for (final e in events)
        if (e.kind == 'reopen' && e.fields['reason'] == 'step-down') e.t - cut,
    ],
    'reopenAfterServerMs': acted
        ? reopenAfterServer(
            requests,
            threshold: threshold,
            pathPrefix: pathPrefix,
          )
        : null,
    if (media != 'live') 'skippedMs': skippedMs(pictures, cut: cut),
    'spotOffMs': media == 'live' || startAt is! int || stoppedAt == null
        ? null
        : startAt - stoppedAt,
  };
}

/// One value the player published, at [t] on the trace's clock: its
/// state's name, the position, and whether the stall flag was up.
typedef PlayerSample = ({int t, String state, int pos, bool stalled});

/// One raw report of the engine at [t] on the trace's clock, as
/// `debugEngineReportTap` heard it: before any ordering, throttling or echo
/// handling.
typedef NativeReport = ({int t, String state, int pos});

/// One stretch the stall flag was up: from [start] on the trace's clock, for
/// [ms].
typedef StallInterval = ({int start, int ms});

/// Every stretch the stall flag was up that began in [from]..[until]: its
/// rising edge and how long it stayed up. A stall still up at the end is
/// closed at [until], or at [now] without one.
List<StallInterval> stallIntervals(
  List<PlayerSample> samples, {
  int from = 0,
  int? until,
  required int now,
}) {
  final intervals = <StallInterval>[];
  var since = -1;
  for (final x in samples) {
    if (x.t < from || (until != null && x.t > until)) continue;
    if (x.stalled && since < 0) {
      since = x.t;
    } else if (!x.stalled && since >= 0) {
      intervals.add((start: since, ms: x.t - since));
      since = -1;
    }
  }
  if (since >= 0) intervals.add((start: since, ms: (until ?? now) - since));
  return intervals;
}

/// Every stretch from [from] on in which a viewer waits for the next picture:
/// the [stalls], and each time the film was opened again in mid-play, by
/// [events], from there to the first picture of the new open. The player takes
/// its stall flag down at such an open, seconds before that picture is there.
/// Stretches that touch are one wait. One without a picture yet is closed at
/// [now].
List<StallInterval> waitsForPicture(
  List<StallInterval> stalls,
  List<TimedEvent> events, {
  int from = 0,
  required int now,
}) {
  final stretches = [
    for (final x in stalls)
      if (x.start >= from) (x.start, x.start + x.ms),
    for (final (i, e) in events.indexed)
      if (e.kind == 'reopen' && e.t >= from)
        (
          e.t,
          events
                  .skip(i + 1)
                  .where((next) => next.kind == 'firstFrame')
                  .firstOrNull
                  ?.t ??
              now,
        ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final waits = <StallInterval>[];
  for (final (start, end) in stretches) {
    final last = waits.lastOrNull;
    if (last != null && start <= last.start + last.ms) {
      waits.last = (start: last.start, ms: math.max(last.ms, end - last.start));
    } else {
      waits.add((start: start, ms: end - start));
    }
  }
  return waits;
}

/// The stalls a viewer could see: those of [minMs] or more, and their total
/// time. The shorter ones are [flashes]: the flag rising and falling while a
/// clock that moves in late whole-second steps stood still for a moment, the
/// picture moving all the while (research A 2.3).
({int count, int ms, int flashes}) visibleStalls(
  List<StallInterval> intervals, {
  int minMs = 250,
}) {
  var count = 0, ms = 0, flashes = 0;
  for (final x in intervals) {
    if (x.ms >= minMs) {
      count += 1;
      ms += x.ms;
    } else {
      flashes += 1;
    }
  }
  return (count: count, ms: ms, flashes: flashes);
}

/// When the picture began to move, for a media opened at [startAtMs]: the
/// first moving picture ([ttffMs]) less how far past its start the first
/// reported position ([firstPosMs]) already was. HLS time moves in whole
/// seconds, so the first report comes 0-1 s after the motion it reports.
///
/// Null for a live media, whose position is its place in the window, and
/// without a time. A first position below the start corrects nothing; one
/// further on than the time it took is not this start's, and gives null.
int? motionStartMs({
  required int? ttffMs,
  required int firstPosMs,
  required int startAtMs,
  required bool live,
}) {
  if (live || ttffMs == null) return null;
  final ahead = math.max(0, firstPosMs - startAtMs);
  if (ahead > ttffMs) return null;
  return ttffMs - ahead;
}

/// When and where a seek to [target], asked for at [from], began to play by
/// the published values: the first two samples up to [until] whose first sits
/// from [early] ms before the target to 1.5 s past it, and whose second has
/// moved on, playing and not stalled. An HLS seek lands on a segment's start,
/// up to a segment early. The time is in ms after [from]; null when it never
/// did.
(int, int)? seekLanding(
  List<PlayerSample> samples, {
  required int from,
  required int target,
  int until = 1 << 30,
  int early = 1500,
}) {
  final s = [
    for (final x in samples)
      if (x.t >= from && x.t <= until) x,
  ];
  for (var i = 1; i < s.length; i++) {
    final a = s[i - 1], b = s[i];
    final near = a.pos >= target - early && a.pos <= target + 1500;
    if (near && b.pos > a.pos && b.state == 'playing' && !b.stalled) {
      return (a.t - from, a.pos);
    }
  }
  return null;
}

/// A seek's resume read from the engine's reports, which come only when
/// something changes.
///
/// By the port's rules a seek shows the target at once, waiting, and says that
/// it plays when the picture is up. So this is the first report after [seekAt]
/// that plays within [early] ms before [target] and 2 s past it, and still did
/// [holdMs] later: nothing else was said by then. [now] is the trace's clock.
({int resumeMs, int landedOffMs})? engineResume(
  List<NativeReport> reports, {
  required int seekAt,
  required int target,
  required int now,
  int early = 1500,
  int watchMs = 15000,
  int holdMs = 800,
}) {
  for (final (i, r) in reports.indexed) {
    if (r.t <= seekAt || r.t > seekAt + watchMs) continue;
    if (r.state != 'playing' || now < r.t + holdMs) continue;
    if (r.pos < target - early || r.pos > target + 2000) continue;
    final held = reports
        .skip(i + 1)
        .takeWhile((q) => q.t < r.t + holdMs)
        .every((q) => q.state == 'playing');
    if (held) return (resumeMs: r.t - seekAt, landedOffMs: r.pos - target);
  }
  return null;
}

/// The longest an engine said that it waits for data between
/// [from] and [until], in ms: from a report that says `buffering` to the next
/// that doesn't. A wait that began before [from] counts from there.
int longestWait(
  List<NativeReport> reports, {
  required int from,
  required int until,
}) {
  var longest = 0;
  int? since;
  for (final r in [
    for (final r in reports)
      if (r.t < until) r,
    (t: until, state: 'end', pos: 0),
  ]) {
    if (r.state == 'buffering') {
      since ??= r.t;
    } else if (since != null) {
      longest = math.max(longest, r.t - math.max(since, from));
      since = null;
    }
  }
  return longest;
}

/// How many new pictures a second came between [from] and [until], or null
/// with fewer than two readings there. A count that began again at 0 (a
/// reopened source) counts from there.
double? pictureRate(
  List<PictureSample> pictures, {
  required int from,
  required int until,
}) {
  final readings = [
    for (final p in pictures)
      if (p.t >= from && p.t <= until) p,
  ];
  if (readings.length < 2) return null;
  var shown = 0;
  for (var i = 1; i < readings.length; i++) {
    final before = readings[i - 1].decoded, now = readings[i].decoded;
    shown += now >= before ? now - before : now;
  }
  return shown * 1000 / (readings.last.t - readings.first.t);
}

/// Whether the player is ready for a seek row's next step (research A 2.2):
/// no start-up view in the last [quietMs], the newest published value playing
/// and not stalled, and the position moved over the last 1.5 s.
bool settled(
  List<PlayerSample> samples, {
  required int now,
  int? lastStartupViewAt,
  int quietMs = 1000,
}) {
  if (lastStartupViewAt != null && now - lastStartupViewAt < quietMs) {
    return false;
  }
  final recent = [
    for (final x in samples)
      if (x.t >= now - 1500 && x.t <= now) x,
  ];
  if (recent.length < 2) return false;
  final last = recent.last;
  return last.state == 'playing' &&
      !last.stalled &&
      last.pos > recent.first.pos;
}

/// Whether a scenario runs, from `QOE_ONLY` ([only]) and `QOE_SKIP` ([skip]),
/// each a comma-separated list of names.
///
/// - a scenario [skip] names never runs;
/// - a [whenAsked] scenario runs only when [only] names it;
/// - otherwise every scenario runs when [only] is empty, and the warm-up and
///   the named ones when it is not.
bool scenarioSelected(
  String name, {
  required String only,
  required String skip,
  bool whenAsked = false,
}) {
  bool names(String list) {
    final listed = {
      for (final part in list.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    };
    return listed.contains(name);
  }

  if (names(skip)) return false;
  if (whenAsked) return names(only);
  if (only.trim().isEmpty || name == 'warmup') return true;
  return names(only);
}

/// Whether a step-down's reopen is still opening: the newest open the QoE log
/// recorded was a step-down's, and no first frame has followed it.
bool stepDownPending(List<TimedEvent> events) {
  var pending = false;
  for (final e in events) {
    if (e.kind == 'open') {
      pending = e.fields['reason'] == 'step-down';
    } else if (e.kind == 'firstFrame') {
      pending = false;
    }
  }
  return pending;
}

/// A track pick at [at] on the trace's clock, from the active track ids the
/// player published ([ids]): when the id first moved off [before] to
/// another track, when it last changed up to [until], and what it settled on
/// ([before] when it never changed).
///
/// An engine may make a track again on a switch, and then the id changes twice:
/// the pick, then the track that is heard.
({int? switchedMs, int? settledMs, Object? to}) trackSwitch(
  List<({int t, Object? id})> ids, {
  required int at,
  required Object? before,
  required int until,
}) {
  int? switchedMs, settledMs;
  var to = before;
  var previous = before;
  for (final x in ids) {
    if (x.t < at || x.t > until) continue;
    if (x.id == previous) continue;
    previous = x.id;
    if (switchedMs == null && x.id != null && x.id != before) {
      switchedMs = x.t - at;
    }
    settledMs = x.t - at;
    to = x.id;
  }
  return (switchedMs: switchedMs, settledMs: settledMs, to: to);
}

/// What a trigger row reports of the player around a real-life trigger
/// (research B 3.3). [cut] is when the row asked for the trigger, [leaveAt]
/// when the device was sent away (or the cut began) and [returnAt] when it
/// was brought back, all on the trace's clock.
///
/// - `pausedAfterMs`: the first paused value from [leaveAt] on, after it;
/// - `movingAgainMs`: the first playing value from [returnAt] on that moved,
///   after it; `spotOffMs`: where it moved from, against where it was at the
///   return;
/// - `picturesAway`: pictures decoded from the pause (or [leaveAt], when it
///   never paused) to the return; null when the backend gives no counts;
/// - `eventsAfterCut`: the kinds of the QoE events from [cut] on, its memory
///   samples aside;
/// - `endOffMs`: where the player is at [end], the row's last look
///   ([shownAtEnd]), against where it was at the return: how far one that
///   stayed paused moved, since `spotOffMs` needs it to play;
/// - `afterReturnMs`: how long the row watched after the return;
/// - and what recovery did ([recoveryOf]).
Map<String, Object?> awayMeasures({
  required List<PlayerSample> samples,
  required List<PictureSample> pictures,
  required List<TimedEvent> events,
  required int cut,
  required int leaveAt,
  required int returnAt,
  required int end,
  required int shownAtEnd,
}) {
  final pausedAt = samples
      .where((x) => x.t >= leaveAt && x.state == 'paused')
      .firstOrNull
      ?.t;
  PlayerSample? previous, movedFrom, moved;
  for (final x in samples) {
    final before = previous;
    previous = x;
    if (x.t < returnAt || before == null) continue;
    if (x.state == 'playing' && x.pos > before.pos) {
      // A move from 0 is the first report of a source opened again, which may
      // say 0 until it plays: it moves from where it landed, not from the
      // film's start.
      movedFrom = before.pos == 0 ? x : before;
      moved = x;
      break;
    }
  }
  final atReturn = samples.where((x) => x.t < returnAt).lastOrNull;
  final from = pausedAt ?? leaveAt;
  final away = [
    for (final p in pictures)
      if (p.t >= from && p.t <= returnAt) p,
  ];
  var decoded = 0;
  for (var i = 1; i < away.length; i++) {
    if (!isNewPicture(away[i - 1], away[i])) continue;
    final grew = away[i].decoded - away[i - 1].decoded;
    decoded += grew > 0 ? grew : away[i].decoded;
  }
  final after = [
    for (final e in events)
      if (e.t >= cut && e.kind != 'memory') e,
  ];
  return <String, Object?>{
    'pausedAfterMs': pausedAt == null ? null : pausedAt - leaveAt,
    'movingAgainMs': moved == null ? null : moved.t - returnAt,
    'spotOffMs': movedFrom == null || atReturn == null
        ? null
        : movedFrom.pos - atReturn.pos,
    'picturesAway': away.length < 2 ? null : decoded,
    'eventsAfterCut': [for (final e in after) e.kind],
    'endOffMs': atReturn == null ? null : shownAtEnd - atReturn.pos,
    'afterReturnMs': end - returnAt,
    ...recoveryOf(events, cut: cut),
  };
}

/// When the first step-down opened, on the trace's clock: the player's own
/// lower cap after decode trouble, which the Android emulators meet. Null
/// when there was none.
int? firstStepDown(List<TimedEvent> events) => events
    .where((e) => e.kind == 'open' && e.fields['reason'] == 'step-down')
    .firstOrNull
    ?.t;

/// How many segments a DASH manifest's first SegmentTimeline lists: one per
/// `<S>`, and its `r` repeats.
int timelineSegments(String manifest) {
  final timeline =
      RegExp(
        r'<SegmentTimeline>(.*?)</SegmentTimeline>',
        dotAll: true,
      ).firstMatch(manifest)?.group(1) ??
      '';
  var count = 0;
  for (final s in RegExp(r'<S\b([^>]*)>').allMatches(timeline)) {
    final repeats = RegExp(r'\sr="(\d+)"').firstMatch(s.group(1)!)?.group(1);
    count += 1 + (repeats == null ? 0 : int.parse(repeats));
  }
  return count;
}

/// A DASH manifest's video Representations: each id, to its height. Audio
/// names no height, so it is left out.
Map<String, int> dashHeightsById(String manifest) => {
  for (final tag in RegExp(r'<Representation\b([^>]*)>').allMatches(manifest))
    if (RegExp(r'\sid="([^"]+)"').firstMatch(tag.group(1)!) case final id?)
      if (RegExp(r'\sheight="(\d+)"').firstMatch(tag.group(1)!)
          case final height?)
        id.group(1)!: int.parse(height.group(1)!),
};

/// The video segments in [served], in order, each as its rendition's height:
/// a live HLS ladder's `<height>/segN.ts`, or a DASH segment
/// `chunk-stream<id>-N.m4s` whose id [dashHeights] knows (see
/// [dashHeightsById]). Playlists, initialization segments, audio, and what
/// was not a GET answered with the segment are left out, and so is a segment
/// that was only looked into: FFmpeg reads the beginning of the first one of
/// every rendition to learn what is in it.
List<int> renditionSegments(
  Iterable<ServedRequest> served, {
  Map<String, int> dashHeights = const {},
}) => [
  for (final s in _videoSegments(served, dashHeights))
    if (s.taken >= _lookedInto) s.height,
];

/// The [renditionSegments] of a [ladder], its heights as the stream lists them,
/// from its opening on, without that look at each of them: on a slow machine, or
/// of small segments, FFmpeg takes the whole of what it only wanted to look into.
/// Which one plays shows in what follows; the first stands for it.
///
/// It looks at the same segment of each quality in the ladder's order, or at the
/// next one where a live list moved on meanwhile. A player that changes its
/// quality takes another segment each time, or, as AVPlayer when it climbs, the
/// same one again out of that order: all of those count.
List<int> playedSegments(
  Iterable<ServedRequest> served, {
  required List<int> ladder,
  Map<String, int> dashHeights = const {},
}) {
  final all = _videoSegments(served, dashHeights);
  final opening = all.take(ladder.length);
  final looked =
      [for (final s in opening) s.height].join(' ') == ladder.join(' ') &&
          {for (final s in opening) s.number}.length < ladder.length
      ? ladder.length
      : 1;
  return [
    for (final (i, s) in all.indexed)
      if (s.taken >= _lookedInto && (i == 0 || i >= looked)) s.height,
  ];
}

/// Of a segment that plays at least this share is taken.
const double _lookedInto = 0.5;

List<({int height, int number, double taken})> _videoSegments(
  Iterable<ServedRequest> served,
  Map<String, int> dashHeights,
) => [
  for (final r in served)
    if (r.method == 'GET' && (r.status == 200 || r.status == 206))
      if (r.path.split('?').first case final path)
        if (_hlsSegment.firstMatch(path) case final hls?)
          (
            height: int.parse(hls.group(1)!),
            number: int.parse(hls.group(2)!),
            taken: r.taken,
          )
        else if (_dashSegment.firstMatch(path) case final dash?)
          if (dashHeights[dash.group(1)] case final height?)
            (height: height, number: int.parse(dash.group(2)!), taken: r.taken),
];

final RegExp _hlsSegment = RegExp(r'/(\d+)/seg(\d+)\.ts$');
final RegExp _dashSegment = RegExp(r'/chunk-stream(\d+)-(\d+)\.m4s$');

/// The tallest picture of [served] that was loaded by [until] on the server's
/// clock, or null where none was: what automatic quality had come to by then. The
/// first is no measure of that, since an engine may begin lower and go up at once,
/// and neither is the last: the player says that it went down only when the lower
/// picture is up.
int? tallestLoadedBy(Iterable<ServedRequest> served, int until) =>
    renditionSegments(served.where((r) => r.t <= until))
        .fold<int?>(null, (most, height) => math.max(most ?? 0, height));

/// One request the scenario server answered, with what it carried (P2 Part 1's
/// header rows): its User-Agent, the names of its cookies, its Origin, and
/// why the server refused it (`require:<header>`, `cookie:<name>`,
/// `redirect`, `injected`...), null when it didn't.
typedef HeaderedRequest = ({
  int t,
  String method,
  String path,
  int status,
  String? ua,
  List<String> cookies,
  String? origin,
  String? why,
});

/// The server's `/_control/requests` rows as [HeaderedRequest]s.
List<HeaderedRequest> headeredRequestsOf(List<Object?> rows) => [
  for (final row in rows)
    if (row is Map)
      (
        t: (row['t'] as num).round(),
        method: '${row['method']}',
        path: '${row['path']}',
        status: (row['status'] as num?)?.toInt() ?? 0,
        ua: row['ua'] as String?,
        cookies: [for (final c in (row['cookies'] as List?) ?? const []) '$c'],
        origin: row['origin'] as String?,
        why: row['why'] as String?,
      ),
];

final RegExp _mediaPath = RegExp(r'\.(ts|m4s|mp4|mkv|aac|vtt)$');

bool _isMedia(HeaderedRequest r) =>
    _mediaPath.hasMatch(r.path.split('?').first);

/// What a header row's requests show: how many there were, the media
/// answered 200 or 206, the requests refused for a missing header or cookie
/// by why, every User-Agent met (each once, in order) and the redirects.
Map<String, Object?> headerMeasures(List<HeaderedRequest> requests) {
  final refused = <String, int>{};
  final agents = <String>[];
  final agentFirst = <String, String>{};
  for (final r in requests) {
    final why = r.why;
    if (why != null &&
        (why.startsWith('require:') || why.startsWith('cookie:'))) {
      refused[why] = (refused[why] ?? 0) + 1;
    }
    final ua = r.ua;
    if (ua != null && !agents.contains(ua)) {
      agents.add(ua);
      agentFirst[ua] = '${r.method} ${r.path.split('?').first}';
    }
  }
  return {
    'requests': requests.length,
    'mediaServed': requests
        .where((r) => _isMedia(r) && (r.status == 200 || r.status == 206))
        .length,
    'refused': refused,
    'userAgents': agents,
    // Which request brought each agent: a stray one is named in the row.
    'agentFirst': agentFirst,
    'redirects': requests.where((r) => r.status == 302).length,
  };
}

/// How many of the scenario server's log [rows] are questions to its DNS
/// service for [name]: over HTTPS, in either form.
int lookupsOf(List<Object?> rows, String name) => rows.where((row) {
  final asked = row is Map ? row['dns'] : null;
  return asked is Map && asked['name'] == name;
}).length;

/// [playlist], an HLS one that lies at [at], with whole addresses for all that
/// it names: as an extension writes one that lies nowhere.
String withWholeAddresses(String playlist, Uri at) => [
  for (final line in playlist.split('\n'))
    if (line.startsWith('#'))
      line.replaceAllMapped(_named, (match) => 'URI="${at.resolve(match[1]!)}"')
    else
      line.trim().isEmpty ? line : '${at.resolve(line.trim())}',
].join('\n');

/// What a tag of a playlist names.
final _named = RegExp('URI="([^"]*)"');

/// The processor time, in ms, of [parent]'s child process [command] in what
/// `ps -axo ppid=,time=,comm=` [said]; null when it has none.
int? childCpuMs(String said, {required int parent, required String command}) {
  for (final line in said.split('\n')) {
    final found = _process.firstMatch(line);
    if (found == null || int.parse(found[1]!) != parent) continue;
    if (found[6]!.split('/').last != command) continue;
    int part(int group) => int.parse(found[group] ?? '0');
    final hours = part(2);
    final tenths = '${found[5] ?? ''}000'.substring(0, 3);
    final [minutes, seconds] = [part(3), part(4)];
    return ((hours * 60 + minutes) * 60 + seconds) * 1000 + int.parse(tenths);
  }
  return null;
}

/// A process: its parent, its time as `[hours:]minutes:seconds[.parts]`, and
/// its program.
final RegExp _process = RegExp(
  r'^\s*(\d+)\s+(?:(\d+):)?(\d+):(\d+)(?:\.(\d+))?\s+(.*\S)\s*$',
);

/// The processor time, in ms, that a process of Linux says in its
/// `/proc/<pid>/stat`, when it is [parent]'s child [command]; else null. The
/// kernel counts it in hundredths of a second for everybody.
int? statCpuMs(String stat, {required int parent, required String command}) {
  // The program's name comes in brackets, and may have some of its own.
  final open = stat.indexOf('(');
  final close = stat.lastIndexOf(')');
  if (open < 0 || close < open) return null;
  if (stat.substring(open + 1, close) != command) return null;
  final rest = stat.substring(close + 1).trim().split(' ');
  if (rest.length < 13 || int.tryParse(rest[1]) != parent) return null;
  return (int.parse(rest[11]) + int.parse(rest[12])) * 10;
}

/// The media segments that a player went past without them: asked for, never
/// answered 200 or 206 (a 503 burst the player gave up on), and the next one of
/// the same track asked for after that. One that the row jumped away from isn't
/// lost, but the last one that was asked for at all is. The same piece of the
/// picture in another quality counts: a player may go down for it. What the
/// seek bar's pictures ask for doesn't, on a device that has them
/// ([hasSeekPictures]): no film misses it, or goes on with it.
int segmentsLost(
  List<HeaderedRequest> requests, {
  required bool hasSeekPictures,
}) {
  final asked = <String, List<int>>{};
  final served = <(String, int)>{};
  final forPictures = hasSeekPictures ? _ofPictures(requests) : const <int>{};
  for (final (index, r) in requests.indexed) {
    if (!_isMedia(r) || forPictures.contains(index)) continue;
    final (track, piece) = _pieceOf(r);
    (asked[track] ??= []).add(piece);
    if (r.status == 200 || r.status == 206) served.add((track, piece));
  }
  var lost = 0;
  asked.forEach((track, pieces) {
    for (final piece in pieces.toSet()) {
      if (served.contains((track, piece))) continue;
      final after = pieces.skip(pieces.indexOf(piece) + 1);
      final isLast = after.every((other) => other == piece);
      if (isLast || after.contains(piece + 1)) lost++;
    }
  });
  return lost;
}

/// Which of [requests] are for pieces that the seek bar's pictures read. On
/// phones and tablets they read the film by themselves: its list comes a second
/// time, then single pieces from all over it, none behind the last one that the
/// film has asked for, nor right before the next. The first refusal ends them,
/// and they don't ask again, as a film does.
Set<int> _ofPictures(List<HeaderedRequest> requests) {
  final list = requests
      .where((r) => r.path.split('?').first.endsWith('.m3u8'))
      .firstOrNull
      ?.path;
  final reads = [
    for (final (index, r) in requests.indexed)
      if (r.path == list && r.method == 'GET' && r.status == 200) index,
  ];
  // One that comes again and again is a live channel's, or a film's that was
  // opened anew.
  if (reads.length != 2) return const {};
  final pieces = [
    for (final (index, r) in requests.indexed)
      if (_isMedia(r)) (index, _pieceOf(r), r.status),
  ];
  final ofPictures = <int>{};
  final ofTheFilm = <String, int>{};
  var areOver = false;
  for (final (i, (index, (track, piece), status)) in pieces.indexed) {
    final last = ofTheFilm[track];
    if (!areOver && index > reads.last && piece != last && piece - 1 != last) {
      final isRefused = status >= 400;
      final next = pieces
          .skip(i + 1)
          .where((it) => it.$2.$1 == track && it.$2.$2 != piece)
          .firstOrNull;
      final isThePictures = isRefused
          ? pieces.where((it) => it.$2 == (track, piece)).length == 1
          : next?.$2.$2 != piece + 1;
      if (isThePictures) {
        ofPictures.add(index);
        areOver = isRefused;
        continue;
      }
    }
    ofTheFilm[track] = piece;
  }
  return ofPictures;
}

/// The track that a segment belongs to, whatever its quality, and its number.
(String, int) _pieceOf(HeaderedRequest r) {
  final path = r.path.split('?').first.replaceFirst(_quality, '/');
  final name = _piece.firstMatch(path);
  return (name?.group(1) ?? path, int.parse(name?.group(2) ?? '0'));
}

/// The folder of a quality in an address: `/v1080/`.
final RegExp _quality = RegExp(r'/v\d+/');

/// A segment's address up to its number, and that: `/hls/aud_eng/seg002.ts`.
final RegExp _piece = RegExp(r'^(.*?)(\d+)\.\w+$');

/// Every answer of 400 and up, counted by why the server gave it, or by its
/// status when it gave none: what a hostile host refused.
Map<String, int> refusedBy(List<HeaderedRequest> requests) {
  final out = <String, int>{};
  for (final r in requests) {
    if (r.status < 400) continue;
    final why = r.why ?? '${r.status}';
    out[why] = (out[why] ?? 0) + 1;
  }
  return out;
}

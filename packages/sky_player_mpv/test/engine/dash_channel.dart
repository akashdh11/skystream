import 'dart:io';

import 'package:path/path.dart' as p;

import 'real_evening.dart';

/// How a manifest names its parts: a list of addresses, a list of times, or a
/// length by which a player counts from the clock.
enum Names { list, timeline, clock }

/// A live DASH channel. It began [before] seconds before the test, and its server
/// has the parts of the last [window] seconds, and one more of each track.
final class DashChannel {
  DashChannel(
    this.server,
    this.folder, {
    required this.names,
    this.subtitles,
    this.renewsSubtitles = false,
    this.lacksLanguage = false,
    this.window = 24,
    this.delay,
    this.ahead = 0,
    // Not where a part ends: the sound's parts end some milliseconds later.
    this.before = 41,
  }) : _since = DateTime.fromMillisecondsSinceEpoch(
         (DateTime.now().millisecondsSinceEpoch ~/ 1000 - before) * 1000,
         isUtc: true,
       ) {
    server
      ..status = HttpStatus.notFound
      ..refuses = _hasNot
      ..writes['/$folder/live.mpd'] = _manifest;
    for (final kind in Kind.values) {
      if (kind != Kind.second || hasTwoSounds) _parts[kind] = _read(kind);
    }
  }

  final FilmServer server;

  /// Where [make] put the parts.
  final String folder;
  final Names names;

  /// How the subtitles are named, if there are any.
  final Names? subtitles;

  /// Whether a list of them goes on. Else it stays as it was at first.
  final bool renewsSubtitles;

  /// The manifest names subtitles in German before them, and the server has none.
  final bool lacksLanguage;

  /// Whether [make] made a second sound, in another language.
  late final bool hasTwoSounds = File(
    p.join(server.folder, folder, 'second.mpd'),
  ).existsSync();

  /// The manifest doesn't name the second sound now.
  bool lacksSecond = false;
  final int window;
  final int before;

  /// What the manifest suggests to stay behind the end, in seconds.
  final int? delay;

  /// So many seconds the player's clock is ahead of the server's.
  final int ahead;

  /// Parts that the server never has.
  bool Function(Kind kind, int part) loses = ((_, _) => false);

  /// No new part comes for so many seconds from now on. Then all come at once, or
  /// the encoder goes on with the next one and stays behind the clock.
  void standStill(int seconds, {bool staysBehind = false}) =>
      _stands = (from: _now, to: _now + seconds, staysBehind: staysBehind);
  ({double from, double to, bool staysBehind})? _stands;

  /// The channel is over: no new part comes, and the manifest says so.
  void end() => _ended = _now;
  double? _ended;

  /// The first part of each track that was given: when it begins, in seconds of
  /// the channel, and how long that is before the end the manifest named.
  final Map<Kind, ({double at, double beforeEnd})> began = {};

  /// How long before the end that the manifest named each leap of a track went to.
  final Map<Kind, List<double>> landed = {for (final it in Kind.values) it: []};

  /// The parts of each track that were asked for, those that were given, and those
  /// that weren't there.
  final Map<Kind, List<int>> asked = {for (final it in Kind.values) it: []};
  final Map<Kind, List<int>> given = {for (final it in Kind.values) it: []};
  final List<String> lacking = [];

  /// When the parts begin that didn't follow the one before.
  List<double> leaps(Kind kind) => [
    for (final (i, part) in asked[kind]!.indexed)
      if (i > 0)
        if (part - asked[kind]![i - 1] case final step
            when step != 0 && step != 1)
          begin(kind, part),
  ];

  /// The parts between the first and the last given that were not.
  List<int> skipped(Kind kind) => [
    if (given[kind]! case [final first, ..., final last])
      for (var i = first; i < last; i++)
        if (!given[kind]!.contains(i)) i,
  ];

  static final _name = RegExp(r'(video|audio|second|text)-(\d+)\.(m4s|vtt)$');
  final Map<Kind, List<(int, int)>> _parts = {};

  // In whole seconds, as FFmpeg reads it.
  final DateTime _since;

  double get _now =>
      DateTime.now().difference(_since).inMicroseconds /
      Duration.microsecondsPerSecond;

  /// 160 seconds with sound at about 3 Mbit/s, in parts of so many seconds. The
  /// subtitles are in parts as long as the picture's. The [second] sound is lower.
  static Future<void> make(
    String root,
    String folder, {
    int video = 4,
    double audio = 4,
    double? second,
  }) async {
    await Directory(p.join(root, folder)).create();
    String time(int second) =>
        '00:0${second ~/ 60}:${'${second % 60}'.padLeft(2, '0')}.000';
    for (var i = 0; i < 160 ~/ video; i++) {
      File(p.join(root, folder, 'text-${i + 1}.vtt')).writeAsStringSync(
        'WEBVTT\n\n${time(i * video)} --> ${time((i + 1) * video)}\nLine $i\n',
      );
    }
    Future<void> track(Kind kind, double seconds, List<String> how) =>
        makeWithFfmpeg(p.join(root, folder), [
          ...how,
          ...['-t', '160', '-f', 'dash', '-seg_duration', '$seconds'],
          ...['-use_template', '1', '-use_timeline', '1'],
          ...['-init_seg_name', '${kind.name}-init.mp4'],
          ...['-media_seg_name', '${kind.name}-\$Number\$.m4s'],
          '${kind.name}.mpd',
        ]);
    await Future.wait([
      track(Kind.video, video.toDouble(), [
        ...['-f', 'lavfi', '-i'],
        'testsrc2=size=480x270:rate=25,noise=alls=60:allf=t',
        ...['-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p'],
        ...['-g', '${video * 25}', '-keyint_min', '${video * 25}'],
        ...['-sc_threshold', '0'],
        ...['-b:v', '3M', '-minrate', '3M', '-maxrate', '3M'],
        ...['-bufsize', '3M', '-nal-hrd', 'cbr'],
      ]),
      for (final (kind, seconds, tone) in [
        (Kind.audio, audio, 440),
        if (second != null) (Kind.second, second, 220),
      ])
        track(kind, seconds, [
          ...['-f', 'lavfi', '-i', 'sine=frequency=$tone:sample_rate=48000'],
          ...['-c:a', 'aac', '-ac', '2', '-b:a', '128k'],
        ]),
    ]);
  }

  /// When each part begins and ends, in the track's own units.
  List<(int, int)> _read(Kind kind) {
    final from = kind == Kind.text ? Kind.video : kind;
    final text = File(p.join(server.folder, folder, '${from.name}.mpd'))
        .readAsStringSync();
    final parts = <(int, int)>[];
    var at = 0;
    for (final it in RegExp('<S [^>]*>').allMatches(text)) {
      int? number(String name) =>
          int.tryParse(RegExp(' $name="(\\d+)"').firstMatch(it[0]!)?[1] ?? '');
      at = number('t') ?? at;
      for (var i = 0; i <= (number('r') ?? 0); i++) {
        parts.add((at, at + number('d')!));
        at = parts.last.$2;
      }
    }
    _scales[kind] = int.parse(
      RegExp('timescale="(\\d+)"').firstMatch(text)![1]!,
    );
    return parts;
  }

  final Map<Kind, int> _scales = {};
  final Map<Kind, double> _named = {};

  /// When a part begins, in seconds of the channel.
  double begin(Kind kind, int i) => _parts[kind]![i].$1 / _scales[kind]!;
  double _end(Kind kind, int i) => _parts[kind]![i].$2 / _scales[kind]!;

  /// The parts the manifest has now: the first and the last.
  (int, int) _listed(Kind kind) {
    final (double now, stands) = (_ended ?? _now, _stands);
    final made = switch (stands) {
      (:final from, :final to, staysBehind: _) when now < to => from,
      (:final from, :final to, staysBehind: true) => now - (to - from),
      _ => now,
    };
    final since = (stands?.staysBehind ?? false ? made : now) - window;
    final last = _parts[kind]!.lastIndexWhere(
      (it) => it.$2 / _scales[kind]! <= made,
    );
    final first = _parts[kind]!.indexWhere(
      (it) => it.$2 / _scales[kind]! > since,
    );
    return (first, last);
  }

  bool _hasNot(String path) {
    final name = _name.firstMatch(path);
    if (name == null) return false;
    final kind = Kind.values.byName(name[1]!);
    final part = int.parse(name[2]!) - 1;
    final (first, last) = _listed(kind);
    final at = begin(kind, part);
    if (asked[kind]!.lastOrNull case final last? when part > last + 1) {
      landed[kind]!.add(_named[kind]! - at);
    }
    asked[kind]!.add(part);
    final isThere = part >= first - 1 && part <= last && !loses(kind, part);
    if (isThere) {
      given[kind]!.add(part);
      began[kind] ??= (at: at, beforeEnd: _named[kind]! - at);
    } else {
      lacking.add('${_now.toStringAsFixed(1)} $path of $first-$last');
    }
    return !isThere;
  }

  late final (int, int) _firstSubtitles = _listed(Kind.text);

  String _manifest() {
    String track(Kind kind) {
      final isText = kind == Kind.text;
      final type = kind == Kind.second ? Kind.audio.name : kind.name;
      final language = kind == Kind.second ? 'fr' : 'en';
      final names = isText ? subtitles! : this.names;
      final (first, last) = isText && names == Names.list && !renewsSubtitles
          ? _firstSubtitles
          : _listed(kind);
      _named[kind] = _end(kind, last);
      final scale = _scales[kind]!;
      final parts = _parts[kind]!;
      final length =
          ((parts[1].$1 - parts[0].$1) / scale * 2).round() * scale ~/ 2;
      final times = [
        '<SegmentTimeline>',
        for (var i = first; i <= last; i++)
          '<S t="${parts[i].$1}" d="${parts[i].$2 - parts[i].$1}"/>',
        '</SegmentTimeline>',
      ].join();
      final init = '${kind.name}-init.mp4';
      final media = '${kind.name}-\$Number\$.${isText ? 'vtt' : 'm4s'}';
      final how = switch (names) {
        Names.clock =>
          '<SegmentTemplate timescale="$scale" duration="$length" '
              'startNumber="1" '
              '${isText ? '' : 'initialization="$init" '}media="$media"/>',
        Names.timeline =>
          '<SegmentTemplate timescale="$scale" startNumber="${first + 1}" '
              '${isText ? '' : 'initialization="$init" '}'
              'media="$media">$times</SegmentTemplate>',
        Names.list => [
          '<SegmentList timescale="$scale" duration="$length" ',
          'startNumber="${first + 1}">',
          if (!isText) '<Initialization sourceURL="$init"/>',
          for (var i = first; i <= last; i++)
            '<SegmentURL media="${media.replaceAll(r'$Number$', '${i + 1}')}"/>',
          '</SegmentList>',
        ].join(),
      };
      if (isText) {
        String of(String language, String id, String how) =>
            '<AdaptationSet contentType="text" lang="$language">'
            '<Representation id="$id" mimeType="text/vtt" bandwidth="100">'
            '$how</Representation></AdaptationSet>';
        return [
          if (lacksLanguage)
            of('de', 'none', how.replaceAll('media="text-', 'media="none-')),
          of('en', 'text', how),
        ].join();
      }
      return '<AdaptationSet contentType="$type" lang="$language" '
          'mimeType="$type/mp4"><Representation id="${kind.name}" '
          'bandwidth="${kind == Kind.video ? 3000000 : 128000}" '
          '${kind == Kind.video ? 'codecs="avc1.42c015" width="480" height="270"' : 'codecs="mp4a.40.2" audioSamplingRate="48000"'}>'
          '$how</Representation></AdaptationSet>';
    }

    String at(DateTime time) => '${time.toIso8601String().split('.').first}Z';
    final type = switch (_ended) {
      final end? =>
        'type="static" mediaPresentationDuration="PT${end.floor()}S"',
      null => 'type="dynamic" minimumUpdatePeriod="PT2S"',
    };
    return '<?xml version="1.0"?>\n'
        '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" $type '
        'profiles="urn:mpeg:dash:profile:isoff-live:2011" '
        'availabilityStartTime="${at(_since.subtract(Duration(seconds: ahead)))}" '
        'publishTime="${at(DateTime.now().toUtc())}" '
        'minBufferTime="PT2S" '
        'timeShiftBufferDepth="PT${window}S"'
        '${delay == null ? '' : ' suggestedPresentationDelay="PT${delay}S"'}>'
        '<Period id="0" start="PT0S">'
        '${[track(Kind.video), track(Kind.audio), if (hasTwoSounds && !lacksSecond) track(Kind.second), if (subtitles != null) track(Kind.text)].join()}'
        '</Period>'
        '</MPD>';
  }
}

enum Kind { video, audio, second, text }

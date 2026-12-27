part of 'qoe_test.dart';

// The one table of how servers behave (plan NP-05, B19): the same film, the
// same jumps and the same figures on every engine, whatever the host does. They
// run when `QOE_ONLY` names them, best each in a process of its own: what one
// host has taught the player holds for the others at its address.

/// A host of the table: what it does from the film's first request on, as a
/// link's switches (`tool/qoe/switches.py`), and what happens to it meanwhile.
typedef _Host = ({
  String name,
  String does,
  bool uhd,
  ({int code, int secs, int retryAfter})? refuses,
});

_Host _hostOf(
  String name,
  String does, {
  bool uhd = false,
  ({int code, int secs, int retryAfter})? refuses,
}) => (name: 'host-$name', does: does, uhd: uhd, refuses: refuses);

const _slowStart = 'ttfb=1000,ramp=0-0.4-2-4.5-9.9-13.6MB';

/// For how long a jump is looked at, and a film that stands in the end.
const _patience = Duration(seconds: 25);

/// `-4k` rows play 21 Mbit/s, the others 4.5.
final List<_Host> _hosts = [
  _hostOf('plain', ''),
  _hostOf('plain-4k', '', uhd: true),
  _hostOf('slowstart', _slowStart),
  _hostOf('slowstart-4k', _slowStart, uhd: true),
  _hostOf('latefirst', 'ttfb=8000'),
  // Refused while it plays: every connection ends, and each new request gets
  // the answer for so long.
  _hostOf('403for45', '', refuses: (code: 403, secs: 45, retryAfter: 0)),
  _hostOf(
    '403for20-4k',
    '',
    uhd: true,
    refuses: (code: 403, secs: 20, retryAfter: 0),
  ),
  _hostOf('429for45', '', refuses: (code: 429, secs: 45, retryAfter: 45)),
  _hostOf(
    '503for45-4k',
    '',
    uhd: true,
    refuses: (code: 503, secs: 45, retryAfter: 0),
  ),
  _hostOf('509for20', '', refuses: (code: 509, secs: 20, retryAfter: 0)),
  // As a real one did after a jump too many.
  _hostOf('manyasks', 'refuseafter=60,refusewithin=30,refusesecs=45'),
  // Its link runs out for good, and the row has no other.
  _hostOf('expires40', 'expires=40'),
  _hostOf('cut20', 'cut=20M'),
  _hostOf('cut20-4k', 'cut=20M', uhd: true),
  _hostOf('cutreset20-4k', 'cut=20M,cutreset=1', uhd: true),
  _hostOf('silent20', 'silent=20M'),
  _hostOf('silent20-4k', 'silent=20M', uhd: true),
  _hostOf('silentfirst', 'silent=0,silents=1'),
  _hostOf('silent20one', 'silent=20M,maxconns=1,lingers=1000'),
  // Less than the film needs, for good.
  _hostOf('line4', 'line=0.5MB'),
  // An older file: its index doesn't say how long a line of the subtitles is on.
  _hostOf('line4-bare', 'line=0.5MB,index=bare'),
  _hostOf('conn8-4k', 'connrate=1MB', uhd: true),
  _hostOf('lot-4k', 'lot=8,fast=35MB,connrate=0.4MB,seed=4', uhd: true),
  // So many bytes, then a third of what the film needs.
  _hostOf('daylimit-4k', 'full=100M,then=0.9MB', uhd: true),
  // One connection, whose end counts a while after it. What it says to a second
  // one differs from host to host.
  _hostOf('one403', 'maxconns=1,busystatus=403,lingers=1000'),
  _hostOf('one429', 'maxconns=1,busystatus=429,lingers=1000'),
  _hostOf('one503', 'maxconns=1,lingers=1000'),
  _hostOf('one503-4k', 'maxconns=1,lingers=1000', uhd: true),
  _hostOf('two503', 'maxconns=2,lingers=1000'),
  _hostOf('norange', 'norange=1'),
  _hostOf('chunked', 'chunked=1'),
  // They refuse how they are asked, not what: without an end, or for much.
  _hostOf('noopenrange', 'noopenrange=1'),
  _hostOf('open400', 'noopenrange=1,openstatus=400'),
  _hostOf('most403', 'mostasked=1M'),
  _hostOf('nolength', 'nolength=1'),
  _hostOf('toolong', 'length=+1M'),
  _hostOf('newtag', 'etagflip=1'),
  _hostOf('redirect', 'redirect=1'),
  _hostOf('moves60', 'redirect=1,moves=60'),
  // They let in who calls itself a browser, as every engine does for a source
  // that names nobody, or all but those. The proxy asks under another name then.
  _hostOf('nobrowser', 'notagent=Mozilla'),
  _hostOf('onlybrowser', 'onlyagent=Mozilla'),
  // Silent over IPv6, well over IPv4. Only where the server is on the device
  // itself its name leads to both; elsewhere it is as `host-plain`.
  _hostOf('silent6', 'silent6=1'),
  // A site's own page takes the film's place, as its link has run out.
  _hostOf('page40', 'page=40'),
];

/// Films that never show a picture, by what is at their address.
final Map<String, String Function()> _nothingThere = {
  // A page from the first request on.
  'host-page': () => _url('as/page=0/prog.mkv'),
  // No such name, and an address at which nobody is: both by the standards.
  'host-noname': () => 'http://qoe.invalid/$_tag/film.mp4',
  'host-nobody': () => 'http://192.0.2.1/$_tag/film.mp4',
};

/// A playlist's film of which some parts go wrong.
const Map<String, String> _partsGoWrong = {
  // One falls silent in its middle, once for the picture's and once for what
  // is asked for after it.
  'host-hls-silent': 'parts=8-8,silent=200K,silents=2',
  // A minute of it comes half a minute late, or never.
  'host-hls-late': 'parts=8-17,partsfor=30,errrate=1,errstatus=404',
  'host-hls-lacks': 'parts=8-17,errrate=1,errstatus=404',
};

void _hostRows() {
  for (final host in _hosts) {
    _scenario(host.name, whenAsked: true, (tester) => _hostRow(tester, host));
  }
  for (final MapEntry(key: name, value: film) in _nothingThere.entries) {
    _scenario(
      name,
      whenAsked: true,
      (tester) => _nothingThereRow(tester, name, film),
    );
  }
  for (final MapEntry(key: name, value: does) in _partsGoWrong.entries) {
    _scenario(name, whenAsked: true, (tester) => _partsRow(tester, name, does));
  }
  _scenario('connrate-middle-4k', whenAsked: true, _slowInTheMiddle);
}

/// connrate-4k's host, and a film that begins in its middle: an engine reads its
/// head first and then goes to its place, also when it is opened again there.
Future<void> _slowInTheMiddle(WidgetTester tester) async {
  await _control(tester, 'reset', {'kbps': '0'});
  final (playback, trace, ttff) = await _fromElsewhere(
    () => _open(
      tester,
      'as/long=20,connrate=1MB/big4k.mp4',
      minutes: 60,
      start: const Duration(minutes: 20),
    ),
  );
  final firstFrame = trace.now;
  await _watch(tester, trace, const Duration(seconds: 60));
  final waits = trace.waits(from: firstFrame);
  final at = playback.value.position.inMilliseconds;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents('connrate-middle-4k', trace);
  _report('connrate-middle-4k', {
    'ttffMs': ttff,
    'visibleStallsAfterStart': waits.count,
    'stalledAfterStartMs': waits.ms,
    'endedAtMs': at,
    'leaveMs': leave,
  });
}

/// How long the player takes to say that the only source has nothing, and what
/// it says. The title's picture comes over https where the device trusts the
/// test's server: that is how the player knows that its own line works.
Future<void> _nothingThereRow(
  WidgetTester tester,
  String name,
  String Function() film,
) async {
  await _control(tester, 'reset', {'kbps': '0'});
  final before = QoeLog.latest;
  QoeEvent? said() => identical(QoeLog.latest, before)
      ? null
      : QoeLog.latest?.events
            .where((event) => event.kind == QoeEventKind.gaveUp)
            .firstOrNull;
  const hasPicture = _tlsPort != 0 && _tlsTrust != 'none';
  String? why;
  int? ttff;
  try {
    (_, _, ttff) = await _open(
      tester,
      '',
      series: MultimediaItem(
        title: 'QoE $name',
        url: film(),
        posterUrl: hasPicture
            ? 'https://$_host:$_tlsPort/r/$_tag/prog.mp4'
            : '',
        provider: 'Remote',
        contentType: MultimediaContentType.movie,
        duration: 10,
      ),
      whileOpening: () {
        if (said() != null) throw StateError('given up');
      },
    );
  } on Object catch (error) {
    tester.takeException();
    why = '${said()?.fields['cause'] ?? smokeFailure(error)}';
  }
  final saidMs = said()?.atMs;
  if (_lastTrace case final trace?) _printEvents(name, trace);
  if (_player.evaluate().isNotEmpty) await _leave(tester);
  _lastTrace?.dispose();
  _report(name, {
    'ttffMs': ttff,
    'lost': true,
    'why': why,
    'saidMs': saidMs,
    'provesLine': hasPicture,
  });
}

/// Two minutes of a playlist's film whose host [does] something to parts of it.
/// `leaptMs` is how much of the film was left out on the way.
Future<void> _partsRow(WidgetTester tester, String name, String does) async {
  await _control(tester, 'reset', {'kbps': '0'});
  final (opened, why) = await _openOrWhy(tester, 'as/$does/hls/master.m3u8');
  if (opened == null) {
    _report(name, {'ttffMs': null, 'lost': true, 'why': why});
    return;
  }
  final (:playback, :trace, :ttff) = opened;
  int place() => playback.value.position.inMilliseconds;
  final from = trace.now, start = place();
  await _watch(tester, trace, const Duration(minutes: 2));
  final waits = trace.waits(from: from);
  final played = trace.now - from - waits.ms, reached = place() - start;
  await _watch(tester, trace, const Duration(seconds: 5));
  final moved = place() - start - reached;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  final events = QoeLog.latest?.events ?? const <QoeEvent>[];
  _report(name, {
    'ttffMs': ttff,
    'waits': waits.count,
    'waitedMs': waits.ms,
    'leaptMs': max(0, reached - played),
    'lost': moved < 2000,
    'reopens': [
      for (final event in events)
        if (event.kind == QoeEventKind.reopen) event.fields['reason'],
    ],
    'leaveMs': leave,
  });
}

/// [host]'s film for two minutes: three jumps of 10 s as soon as it plays, a
/// minute from there on, a jump of 10 minutes, one of 5 back, and 15 s more.
/// `lost` is a film that no longer moves then, though it moved once: not by 2 s
/// within [_patience]. On a line that gives less than the film needs an engine
/// may stand for 10 s and go on.
Future<void> _hostRow(WidgetTester tester, _Host host) async {
  await _control(tester, 'reset', {'kbps': '0'});
  final long = 'long=${host.uhd ? 20 : 6}';
  final does = host.does.isEmpty ? long : '$long,${host.does}';
  final (opened, why) = await _fromElsewhere(
    () => _openOrWhy(
      tester,
      'as/$does/${host.uhd ? 'big4k.mp4' : 'prog.mkv'}',
      minutes: 60,
    ),
  );
  if (opened == null) {
    _report(host.name, {'ttffMs': null, 'lost': true, 'why': why});
    return;
  }
  final (:playback, :trace, :ttff) = opened;
  int place() => playback.value.position.inMilliseconds;
  final jumps = <int?>[];
  var settledAt = place();
  Future<void> jump(int ms) async {
    final step = await _seekStep(
      tester,
      trace,
      ms,
      hls: false,
      settledAt: settledAt,
      watchMs: _patience.inMilliseconds,
    );
    settledAt = step.settledAt;
    jumps.add(step.result['resumeMs'] as int?);
  }

  for (var i = 0; i < 3; i++) {
    await jump(10000);
  }
  if (host.refuses case final refuses?) {
    await _control(tester, 'status', {
      'code': '${refuses.code}',
      'secs': '${refuses.secs}',
      if (refuses.retryAfter > 0) 'retryAfter': '${refuses.retryAfter}',
    });
    await _control(tester, 'drop', {'secs': '0.3'});
  }
  final from = trace.now;
  await _watch(tester, trace, const Duration(seconds: 60));
  final waits = trace.waits(from: from);
  await jump(600000);
  await jump(-300000);
  final last = trace.now;
  await _watch(tester, trace, const Duration(seconds: 15));
  final before = place();
  bool moves() => place() - before >= 2000;
  await _watch(tester, trace, _patience, until: moves);
  final lost = !moves();
  final waitsAfter = trace.waits(from: last);
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(host.name, trace);
  final events = QoeLog.latest?.events ?? const <QoeEvent>[];
  _report(host.name, {
    'ttffMs': ttff,
    'jumpMs': jumps,
    'waits': waits.count + waitsAfter.count,
    'waitedMs': waits.ms + waitsAfter.ms,
    'lost': lost,
    'reopens': [
      for (final event in events)
        if (event.kind == QoeEventKind.reopen) event.fields['reason'],
    ],
    'failovers': events.where((e) => e.kind == QoeEventKind.failover).length,
    'leaveMs': leave,
  });
}

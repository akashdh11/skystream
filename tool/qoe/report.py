#!/usr/bin/env python3
"""report.py [--compare BASELINES.json [--baseline-engine NAME]] [--write-baseline OUT.json] NAME=SPEC ...

Turns the QoE suite's output into tables, a column per target, and checks them against the baselines.

SPEC is a target's logs. Logs joined with + are one run's complementary logs (the main run, its memory rows each in
a fresh process, its torrents, its smoke and triggers); runs joined with , are repeats:
    macos=main.log+mem1.log+mem2.log,rep1.log,rep2.log
A SPEC ending in -manifest.json is matrix.sh's manifest, which names all of a target's logs (MANIFEST below). A log is
a test run's output (lines holding `QOE {json}`) or a .jsonl of the same objects. Within one run a later log's row
replaces an earlier one's (a rerun), except the warm-up: every log's warm-up is one more reading of the first open.
A row the runner marked failed (`<name> [E]`) shows as FAILED.

Each cell is the median of a row's readings with their range and count, `2.0 [1.9–2.3] ×3`. A cell research A found
too noisy to read from one run (CLASS 3) says "(1 run)" when it has one. Rows a frame stall overlapped (the log's
CS3-NO-FRAMES and CS3-FRAMES-BACK lines) or that ran while other work on the Mac took more than two cores (NAME-host.csv
and NAME-server.csv beside the log) are left out, and the column's header names them.

A column holds one engine's rows, and its header names it. Each row says which engine played it; one that doesn't is
libVLC's.

--compare checks each column named after a target (macos, ios, android, androidtv, windows, linux) against that
target's baselines of the same engine, or of the one --baseline-engine names, median against median:
  - a time more than max(200 ms, 10 %, the target's allowance for its family) worse;
  - visible stalled time up by more than max(1 s, 25 %); visible stalls up by 2, or by 1 with 1 s more stalled time;
    flashes from none to 2 or more;
  - a memory row's growth up by more than max(10 %, the target's memory allowance).
On a CLASS 3 cell either side read fewer than three times prints NEEDS REPEATS instead of REGRESSION; a REGRESSION
from fewer than five readings asks for five before anyone rules on it. The script exits 1 on a REGRESSION. Outage
and trigger rows are judged by their rules, and the smoke and the torrents are recorded, not compared.
--write-baseline writes the columns into a baseline file (BASELINE below); what it holds of other engines and
targets stays. A v2 file is libVLC's alone. So is a v1 file (the 2026-10-13 one), which holds one row per scenario and
reads as one reading each.

MANIFEST: {"name", "target", "runs": [{"role", "log", "exit", "test"?}, ...]}, logs relative to the manifest. Roles:
main, fresh, torrent, smoke, triggers and rerun are one run's logs, in that order; each repeat is a run of its own;
package, in older manifests, is a device test of the player's package of then (its log, `test` its file, `exit` its
status), counted in the header; profile is left out (a profile build's column is its own: NAME-profile=LOG).

BASELINE (v3): {"version": 3, "overheadMb": {target: MB}, "engines": {engine: {"made": {target: day},
"trees": {target: [tree]}, "allowances": {target: {family: ms or MB}},
"targets": {target: {scenario: {metric: {"median", "min", "max", "n"}}}}}}}.
"""
import json, math, os, re, statistics, sys, time
from collections import Counter, defaultdict

TARGETS = ('macos', 'ios', 'android', 'androidtv', 'windows', 'linux')
DESKTOP = ('macos', 'windows', 'linux')
# The engine of a row that names none: from before there was another.
FIRST_ENGINE = 'vlc'
# The simulator and the emulators run debug builds only: their start-up figures are compared with their own
# baselines, not with the spec's numbers (spec 7.2).
OWN_BASELINE = ('ios', 'android', 'androidtv')


def s(ms):
    return '—' if ms is None else f'{ms / 1000:.1f}'


# ---- Loading

def whole_lines(lines):
    """The lines of a log, with a row that came in pieces (`QOE-PART 2/3|...|`, for a device whose log cuts long lines)
    as one line behind its last piece. Pieces of two rows never mix; one that misses a piece is left out."""
    pieces = []
    for line in lines:
        yield line
        m = re.search(r'QOE-PART (\d+)/(\d+)\|(.*)\|', line)
        if not m:
            continue
        at, count = int(m.group(1)), int(m.group(2))
        pieces = [*pieces, m.group(3)] if at == len(pieces) + 1 else [m.group(3)] if at == 1 else []
        if pieces and at == count:
            yield 'QOE ' + ''.join(pieces)
            pieces = []


def read_log(path):
    """A log's rows by scenario, and its run header (run.sh's QOE-RUN line). A row that ran while frames stopped
    carries why in 'void'."""
    rows, header, stopped = {}, {}, None
    with open(path, errors='replace') as f:
        lines = list(whole_lines(f))
    for line in lines:
        m = re.search(r'QOE-RUN (\{.*\})', line)
        if m:
            try:
                header = json.loads(m.group(1))
            except ValueError:
                pass
            continue
        m = re.search(r'CS3-(?:NO-FRAMES for|FRAMES-BACK after) (\d+) s', line)
        if m:
            stopped = max(stopped or 0, int(m.group(1)))
            continue
        m = re.search(r'QOE (\{.*\})', line)
        text = m.group(1) if m else (line.strip() if line.lstrip().startswith('{') else None)
        if text:
            try:
                d = json.loads(text)
            except ValueError:
                continue
            if 'scenario' in d:
                if stopped is not None:
                    d['void'] = f'frames stopped for {stopped} s'
                    stopped = None
                rows[d['scenario']] = d
            continue
        m = re.search(r'\d+:\d+ \+\d+(?: ~\d+)?(?: -\d+)?: (\S+)( - did not complete)? \[E\]', line)
        if m and m.group(1) not in rows:
            # A run cut short (adb's server killed under it) prints each row it didn't reach "- did not complete".
            rows[m.group(1)] = {'scenario': m.group(1), 'failed': True, **({'cut': True} if m.group(2) else {})}
    return rows, header


def load(path):
    return read_log(path)[0]


def beside(log, suffix):
    """NAME-host.csv, NAME-server.csv: the files run.sh writes beside NAME.log."""
    base = log[:-4] if log.endswith('.log') else log
    return f'{base}-{suffix}'


def host_samples(log):
    """NAME-host.csv's lines: ('load', epoch s, load1, load5, load15, other work's CPU %, its top process) every 30 s,
    ('clock', epoch s, device minus host ms) and ('gate', epoch s, waited s, verdict)."""
    path = beside(log, 'host.csv')
    out = []
    if os.path.exists(path):
        with open(path, errors='replace') as f:
            for line in f:
                out.append(line.rstrip('\n').split(','))
    return out


def server_spans(log):
    """Each scenario tag's first and last request at the server (epoch ms, the Mac's clock), from NAME-server.csv."""
    spans = {}
    path = beside(log, 'server.csv')
    if os.path.exists(path):
        with open(path, errors='replace') as f:
            for line in f:
                p = line.split(',')
                if p[0] != 'R' or len(p) < 5:
                    continue
                m = re.search(r'qoe=([^&,\s]+)', p[4])
                if m:
                    t = float(p[1])
                    a, b = spans.get(m.group(1), (t, t))
                    spans[m.group(1)] = (min(a, t), max(b, t))
    return spans


# Other work on the Mac past this much CPU (percent of one core) voids the rows it overlapped (research A, 3.1).
LOADED_PCT = 200


def void_loaded(log, rows):
    """Marks the rows that ran while other work took more than two cores."""
    samples = [x for x in host_samples(log) if x[0] == 'load' and len(x) >= 6]
    if not samples:
        return
    spans = server_spans(log)
    for r in rows.values():
        span = spans.get(r.get('tag'))
        if span is None or r.get('void'):
            continue
        busy = [x for x in samples if span[0] - 30000 <= float(x[1]) * 1000 <= span[1] and float(x[5]) > LOADED_PCT]
        if busy:
            top = max(busy, key=lambda x: float(x[5]))
            r['void'] = f"other work took {float(top[5]) / 100:.1f} cores ({top[6] if len(top) > 6 else '?'})"


# How long a server can go on sending into a read that a seek has ended.
SEEK_LINGERS_MS = 1500


def joined(spans):
    """The same stretches without what two of them share."""
    out = []
    for a, b in sorted(spans):
        if out and a <= out[-1][1]:
            out[-1] = (out[-1][0], max(out[-1][1], b))
        else:
            out.append((a, b))
    return out


def row_traffic(path):
    """Per row tag, from a NAME-server.csv: the bytes its GETs fetched again ('refetched'), the fill rate of its main
    read's file over the main read's first 16 s in MB/s ('fill16', None without one) (P2 Part 2, Task 8), and the
    most of its reads that sent bytes within one 250 ms slice ('maxConcurrent', Task 9), and the same of those with
    again=1 in their address, in the first second from the first of them ('againConcurrent', only where there are some:
    connrate-4k's second open), and what the film itself fetched again beside an engine's seek pictures
    ('refetchedByFilm'). A row's requests run from its
    first ?qoe=<tag> request to the next tag's, so a child without the playlist's query is the row's it came in. Each
    GET answered 200 or 206 covers [start, start + bytes sent) of its path without the query, and the bytes an earlier
    request of the row covered are fetched again. The app's own first kilobyte (bytes=0-1023) is neither. The main read
    is the row's first such GET that ran a second or more; the fill counts every read of its file that starts in its
    first 16 s, to their last progress lines there (Task 18: the parallel heads' ranges are the file too)."""
    reqs, order, row = {}, [], None
    if not os.path.exists(path):
        return {}
    with open(path, errors='replace') as f:
        for line in f:
            p = line.rstrip('\n').split(',')
            if p[0] == 'R' and len(p) >= 9:
                m = re.search(r'qoe=([^&,\s]+)', p[4])
                if m:
                    row = m.group(1)
                if row is None or p[3] != 'GET' or p[6] not in ('200', '206') or p[5] == 'bytes=0-1023':
                    continue
                if not p[7].isdigit():
                    continue
                reqs[p[2]] = {'row': row, 't': float(p[1]), 'path': p[4].split('?')[0], 'start': int(p[7]),
                              'again': bool(re.search(r'[?&]again=1(&|$)', p[4])),
                              'sent': 0, 'end': None, 'progress': []}
                order.append(p[2])
            elif p[0] in ('D', 'X') and len(p) >= 4 and p[2] in reqs:
                reqs[p[2]]['sent'] = int(p[3]) if p[3].isdigit() else 0
                reqs[p[2]]['end'] = float(p[1])
            elif p[0] == 'P' and len(p) >= 4 and p[2] in reqs and p[3].isdigit():
                reqs[p[2]]['progress'].append((float(p[1]), int(p[3])))
    out, covered, main = {}, defaultdict(list), {}
    slices = defaultdict(lambda: defaultdict(set))
    by_film, open_reads = defaultdict(list), defaultdict(list)
    for rid in order:
        r = reqs[rid]
        got = out.setdefault(r['row'], {'refetched': 0, 'refetchedByFilm': 0, 'fill16': None, 'maxConcurrent': 0})
        for t, _ in r['progress']:
            slices[r['row']][int(t // 250)].add(rid)
        # A second open fetches the film anew, which is no byte too many.
        spans = covered[(r['row'], r['path'], r['again'])]
        a, b = r['start'], r['start'] + r['sent']
        got['refetched'] += sum(max(0, min(b, y) - max(a, x)) for x, y in spans)
        merged = [(x, y) for x, y in spans if y < a or x > b]
        lo = min([a] + [x for x, y in spans if not (y < a or x > b)])
        hi = max([b] + [y for x, y in spans if not (y < a or x > b)])
        covered[(r['row'], r['path'], r['again'])] = merged + [(lo, hi)]
        # A seek picture is read beside the film: the film's own read of the file goes on before, meanwhile and after. A
        # seek of the film ends the read before it instead, by the server's clock up to a second and a half late.
        beside, end = open_reads[(r['row'], r['path'])], r['end']
        if end is None or not any(e is None or e > end + SEEK_LINGERS_MS for e in beside):
            spans = by_film[(r['row'], r['path'], r['again'])]
            got['refetchedByFilm'] += sum(max(0, min(b, y) - max(a, x)) for x, y in joined(spans))
            spans.append((a, b))
            beside.append(end)
        if r['row'] not in main and (r['end'] is None or r['end'] - r['t'] >= 1000):
            main[r['row']] = r
    # The fill: every read of the main read's file from the main read's start, over its first 16 s (Task 18: the
    # parallel heads' ranges are the file too).
    for row, m in main.items():
        horizon, total, last = m['t'] + 16000, 0, None
        for rid in order:
            q = reqs[rid]
            if q['row'] != row or q['path'] != m['path'] or q['t'] < m['t'] or q['t'] > horizon:
                continue
            within = [x for x in q['progress'] if x[0] <= horizon]
            if within:
                total += within[-1][1] - q['start']
                last = max(last or within[-1][0], within[-1][0])
            elif q['end'] is not None and q['end'] <= horizon:
                total += q['sent']
                last = max(last or q['end'], q['end'])
        if last is not None and last > m['t']:
            out[row]['fill16'] = round(total / 1e6 / ((last - m['t']) / 1000), 2)
    for row, by_slice in slices.items():
        out[row]['maxConcurrent'] = max(len(ids) for ids in by_slice.values())
    for row, got in out.items():
        second = [r for r in reqs.values() if r['row'] == row and r['again']]
        if not second:
            continue
        first = min(r['t'] for r in second)
        by_slice = defaultdict(int)
        for r in second:
            for i in {int((t - first) // 250) for t, _ in r['progress'] if t < first + 1000}:
                by_slice[i] += 1
        got['againConcurrent'] = max(by_slice.values(), default=0)
    return out


def next_bytes(path, tag, at):
    """Of the next episode, the row's address with part=2: how much the server had sent the row `tag` by `at`, on its
    own clock, which is what the engine had as "Next" was pressed; and how much of just that it sent once more
    afterwards, for an engine that let go of it. The app's own first kilobyte (bytes=0-1023) doesn't count."""
    starts, before, after = {}, {}, {}
    with open(path, errors='replace') as f:
        for line in f:
            p = line.rstrip('\n').split(',')
            if len(p) < 4 or p[0] not in ('R', 'P', 'D', 'X'):
                continue
            if p[0] == 'R' and len(p) >= 9:
                if (p[3] == 'GET' and p[6] in ('200', '206') and p[5] != 'bytes=0-1023' and p[7].isdigit()
                        and re.search(rf'qoe={re.escape(tag)}&part=2\b', p[4])):
                    starts[p[2]] = int(p[7])
            elif p[2] in starts and p[3].isdigit():
                # A finished request says how much it sent, one under way how far in the file it is.
                (before if float(p[1]) <= at else after)[p[2]] = int(p[3]) + (0 if p[0] == 'P' else starts[p[2]])
    there = []
    for a, b in sorted((starts[rid], end) for rid, end in before.items()):
        if there and a <= there[-1][1]:
            there[-1][1] = max(there[-1][1], b)
        else:
            there.append([a, b])
    late = [(before.get(rid, starts[rid]), end) for rid, end in after.items()]
    return (sum(b - a for a, b in there),
            sum(max(0, min(b, y) - max(a, x)) for a, b in late for x, y in there))


def traffic_into(log, rows):
    """Each row's refetchedMb (without the seek pictures of an engine that makes some), fill16 on the rows that read one
    big file at once (row_traffic), and next-ready's readyMb and againMb (next_bytes)."""
    server = beside(log, 'server.csv')
    traffic = row_traffic(server)
    for sc, r in rows.items():
        got = traffic.get(r.get('tag'))
        if not got:
            continue
        again = 'refetchedByFilm' if r.get('hasSeekPictures') else 'refetched'
        r.setdefault('refetchedMb', round(got[again] / 1e6, 2))
        if (sc in MEMORY_ROWS or sc == 'connrate-4k') and got['fill16'] is not None:
            r.setdefault('fill16', got['fill16'])
        if sc == 'connrate-4k':
            r.setdefault('maxConcurrent', got['maxConcurrent'])
            if 'againConcurrent' in got:
                r.setdefault('againConcurrent', got['againConcurrent'])
        if sc == 'next-ready' and number(r.get('pressedEpochMs')) is not None:
            ready, again = next_bytes(server, r['tag'], r['pressedEpochMs'])
            r.setdefault('readyMb', round(ready / 1e6, 2))
            r.setdefault('againMb', round(again / 1e6, 2))


def adb_restarts(log):
    """How often adb's server started again under the invocation that wrote LOG, from its run's NAME-summary.txt
    line (run.sh's 'adb restarted N×'); 0 when nothing says so."""
    name = os.path.basename(log)
    folder = os.path.dirname(log) or '.'
    for summary in sorted(f for f in os.listdir(folder) if f.endswith('-summary.txt')):
        with open(os.path.join(folder, summary), errors='replace') as f:
            for line in f:
                if line.startswith(name + ' '):
                    m = re.search(r'adb restarted (\d+)×', line)
                    return int(m.group(1)) if m else 0
    return 0


class Column:
    """One target's runs: per scenario, its readings in log order (each run's last log that has it, and every log's
    warm-up), the rows left out and why, and what the header prints."""

    def __init__(self, name, runs, packages=(), only=None):
        self.name = name
        # The engine whose rows it holds, of a run that two played. None: all there are.
        self.only = only
        self.target = name if name in TARGETS else next((t for t in TARGETS if name.startswith(t + '-')), None)
        self.readings = defaultdict(list)
        self.voided = []
        self.headers = []
        self.logs = []
        self.cut = []
        self.packages = list(packages)
        # The engine whose baseline it is held against, where that isn't its own.
        self.against = None
        for run in runs:
            merged = {}
            for log in run:
                rows, header = read_log(log)
                void_loaded(log, rows)
                traffic_into(log, rows)
                self.logs.append(log)
                cut = [sc for sc, r in rows.items() if r.get('cut')]
                if cut:
                    self.cut.append((os.path.basename(log), len(cut), adb_restarts(log)))
                if header:
                    self.headers.append(header)
                for sc, r in rows.items():
                    if sc == 'warmup':
                        self.add(sc, r)
                    else:
                        merged[sc] = r
            for sc, r in merged.items():
                self.add(sc, r)

    def add(self, sc, r):
        if self.only and r.get('engine', self.only) != self.only:
            return
        if r.get('void'):
            self.voided.append((sc, r['void']))
        else:
            self.readings[sc].append(r)

    @property
    def engine(self):
        """The engine that played it. Rows of two in one column would compare nothing, so they end the script."""
        # A row the runner marked failed names none.
        named = sorted({r['engine'] for rows in self.readings.values() for r in rows if r.get('engine')})
        if len(named) > 1:
            stop(f"{self.name} holds rows of {' and '.join(named)}: give each engine a column of its own, "
                 f"{self.name}=LOG@{named[0]} {self.name}-{named[1]}=LOG@{named[1]}")
        return named[0] if named else self.only or FIRST_ENGINE


def stop(why):
    """Ends the script on a mistake in how it was called: 2, where a REGRESSION is 1."""
    print(why, file=sys.stderr)
    sys.exit(2)


def column(name, spec):
    """A column from NAME=SPEC: logs joined with + and runs with , or a manifest. SPEC@ENGINE takes that engine's
    rows alone, and those that name none."""
    spec, _, only = spec.partition('@')
    if spec.endswith('-manifest.json'):
        with open(spec) as f:
            manifest = json.load(f)
        here = os.path.dirname(spec)
        runs, main, packages = [], [], []
        for run in manifest.get('runs', []):
            path = os.path.join(here, run['log'])
            if run.get('role') == 'package':
                packages.append(run)
            elif run.get('role') == 'profile':
                # A profile build's starts are their own column: they never join a debug build's readings.
                continue
            elif run.get('role') == 'repeat':
                runs.append([path])
            elif os.path.exists(path):
                main.append(path)
        return Column(name, [main] + runs, packages, only=only or None)
    return Column(name, [run.split('+') for run in spec.split(',')], only=only or None)


# ---- The figures each row is compared on

FILE_STARTS = {'start-mp4-8M', 'start-mkv-8M', 'start-mp4-30M'}
HLS_STARTS = {'start-hls-8M'}
LIVE_STARTS = {'live-ts-start', 'live-hls-start'}
RESUMES = {'resume-mp4-8M', 'resume-hls-8M', 'resume-norange-mp4'}
# How far in a film's first report may be when it began at its start.
FROM_START_MS = 10_000
SEEK_ROWS = {'seeks-mp4-30M', 'seeks-mp4-8M', 'seeks-hls-8M', 'seeks-hls-30M'}
STALL_ROWS = SEEK_ROWS | {'storm-mp4-30M', 'storm-mp4-8M', 'weak-hls-3500', 'collapse-hls', 'live-hls-jitter'}
SWITCH_ROWS = {'switch-audio-mkv', 'switch-audio-hls', 'switch-subs-mkv'}
# Rows whose reopen Part 2 serves from the store (spec 11): what they fetch again is compared.
REOPEN_ROWS = {'resume-mp4-8M', 'switch-audio-hls'}
MEMORY_ROWS = {'memory-mp4-30M', 'memory-4k'}
# The event loop's longest pause, as each UI row names it.
UI_ROWS = {'leave-during-stall-hls': 'leaveBlockMs', 'pick-during-stall': 'pickBlockMs',
           'loader-burst-ui': 'uiPauseMs'}


OUTAGE_ROWS = {'drop20-mp4', 'stall20-hls', 'drop20-hls', 'drop60-mp4', 'drop60-hls', 'outage120-hls', 'offline-120',
               'gone403-2src', 'busy503-ra', 'hostdown-2src', 'live-drop20', 'loader-killed'}
# P2 Part 1's rows (spec, Goals and targets): hosts that end libVLC early, and streams that need their headers.
HOSTILE_ROWS = {'norange-mp4', 'onecon-mp4', 'etagflip-mp4', 'chunked-mp4', 'burst503-hls', 'lostpart-hls'}
HEADER_ROWS = {'header-cookie-hls', 'header-dash', 'php-playlist', 'login-hls'}
# Plan NP-05's rows: a film through the app's local proxy, for each of its reasons, and an extension's own requests.
PROXY_ROWS = {'proxy-headers-hls', 'proxy-headers-dash', 'proxy-doh-hls', 'proxy-interceptor-hls',
              'proxy-interceptor-hls-tls', 'engine-dns', 'inline-dns'}
# The rows of the engines behind the player's port (plan NP-07, Task 8). libVLC skips them.
ENGINE_ROWS = {'back-seek', 'back-seek-2s', 'budget-20m', 'live-hls-throttle', 'uhd-film', 'clearkey-1', 'clearkey-2',
               'mkv-cues-end', 'ass-heavy', 'pgs', 'next-ready', 'slow-2src'}
# The outage rows that P2's loader must hold without a reopen when the row went through it.
LOADER_HOLDS = {'drop20-mp4', 'drop20-hls', 'drop60-hls', 'busy503-ra'}


def recorded_only(sc):
    """Rows judged by their own rules (outages, triggers, the film's end, the ladders, P2's hosts and headers, the local
    proxy's, the new engines') or only recorded (smoke, torrents)."""
    return (sc in OUTAGE_ROWS or sc in LADDER_ROWS or sc in HOSTILE_ROWS or sc in HEADER_ROWS or sc in PROXY_ROWS
            or sc in ENGINE_ROWS
            or sc == 'tls13-only' or sc == 'end-mp4' or sc.startswith(('trigger-', 'smoke-', 'torrent-')))


def times(n):
    return f'{n} time' + ('' if n == 1 else 's')


def number(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def start_figure(sc, r):
    """A start: from motion for HLS VOD, whose clock moves in whole seconds so its first report comes 0–1 s late;
    the first report elsewhere: steadier than motion for files, the only figure for live (research A, 2.1)."""
    if sc in HLS_STARTS:
        if number(r.get('startMs')) is not None:
            return r['startMs']
        if number(r.get('ttffMs')) is not None and number(r.get('firstPosMs')) is not None:
            return r['ttffMs'] - r['firstPosMs']
        return None
    return number(r.get('ttffMs'))


def seek_resumes(r):
    """Each step's resume: from the native reports where the suite measured them (research A, 2.2). The four steps
    the v2 baseline has: Part 2's dwell step (20 s of play, then back 15 s) is back_seek_resume's."""
    return [x.get('nativeResumeMs', x.get('resumeMs')) for x in r.get('seeks') or [] if not x.get('dwell')]


def step_resumes(r, wanted):
    """The resume of each step of r's seeks that wanted(step) names, by its name: None for a step taken that never
    resumed."""
    out = {}
    for x in r.get('seeks') or []:
        name = wanted(x)
        if name:
            out[name] = number(x.get('nativeResumeMs', x.get('resumeMs')))
    return out


def back_seek_steps(r):
    """Part 2's back seeks onto fetched bytes (R1): the -60 s step and the dwell step (20 s of play, then back 15 s)."""
    return step_resumes(r, lambda x: 'dwell' if x.get('dwell') else '−60 s' if x.get('step') == -60 else None)


def fetched_seek_steps(r):
    """An HLS row's seeks onto fetched segments (spec 11): the +10 s and -60 s steps."""
    return step_resumes(r, lambda x: None if x.get('dwell') else
                        {10: '+10 s', -60: '−60 s'}.get(x.get('step')))


def worst_step(steps):
    """The slower of the steps, each judged on its own: None when one never resumed, or none was taken."""
    if not steps or any(v is None for v in steps.values()):
        return None
    return max(steps.values())


def back_seek_resume(r):
    """The back seeks' resume, Part 2's target (R1): the slower of the -60 s step and the dwell step."""
    return worst_step(back_seek_steps(r))


def fetched_seek_resume(r):
    """An HLS row's seeks onto fetched segments: the slower of the +10 s and -60 s steps."""
    return worst_step(fetched_seek_steps(r))


def visible_stalls(r):
    """Stalls the viewer saw (250 ms and up), their time, and the shorter flashes: the suite's figures, or for an
    older row its stalled time alone (its count held the flashes too)."""
    stalled = next((r[k] for k in ('visibleStalledMs', 'stalledMs', 'stalled') if number(r.get(k)) is not None), None)
    return number(r.get('visibleStalls')), stalled, number(r.get('flashes'))


def switch_figure(x):
    """A switch's time: until the new track settled where the suite measured it (an HLS rendition switch re-creates
    the audio track: research B, finding 8), else until the active track changed."""
    for key in ('settledMs', 'switchedMs'):
        if number(x.get(key)) is not None:
            return x[key]
    return None


def growth(r):
    """A memory row's growth, or that of ten opens: the app's, and on the desktops the loader's helper process's too
    (P2 Part 2 review, M7: the loader runs in the helper there); a row from before the helper was read counts the app
    alone."""
    if number(r.get('growthMb')) is not None:
        app = r['growthMb']
    elif number(r.get('maxRssMb')) is not None and number(r.get('rssAtOpenMb')) is not None:
        app = r['maxRssMb'] - r['rssAtOpenMb']
    else:
        return None
    helper = helper_growth(r) if r.get('platform') in DESKTOP else None
    return app if helper is None else app + round(helper)


def helper_growth(r):
    """The loader helper's growth over a memory row, in MiB: the Go runtime's memory held from the OS (sys, less what
    it released) at the row's end, less at its open; None without both readings."""
    at_open, at_end = r.get('loaderMemAtOpen'), r.get('loaderMem')
    if not isinstance(at_open, dict) or not isinstance(at_end, dict):
        return None

    def held(m):
        return (number(m.get('sys')) or 0) - (number(m.get('heapReleased')) or 0)
    return (held(at_end) - held(at_open)) / (1 << 20)


def plan(r):
    """The buffer plan a memory row measured: the suite's plan, or the QoE log's buffer event."""
    return r.get('plan') or r.get('buffer') or {}


def ram_window(r):
    """The loader store's RAM window a row opened with, from the QoE log's buffer event (the suite's plan doesn't carry
    it): None when the loader didn't serve the media (R12)."""
    return number((r.get('buffer') or {}).get('ramWindowMb')) or number(plan(r).get('ramWindowMb'))


def median_of(values):
    """The median of the values that are numbers, or None."""
    got = [v for v in values if number(v) is not None]
    return statistics.median(got) if got else None


def metrics(sc, r):
    """The figures a row is compared on."""
    out = {}

    def put(key, v):
        if number(v) is not None:
            out[key] = v

    if sc == 'warmup' or sc in FILE_STARTS | HLS_STARTS | LIVE_STARTS | RESUMES:
        put('start', start_figure(sc, r))
    if not recorded_only(sc):
        put('leave', r.get('leaveMs'))
    if sc in UI_ROWS:
        put('uiPause', r.get(UI_ROWS[sc]))
    if sc in SEEK_ROWS:
        resumes = seek_resumes(r)
        got = [v for v in resumes if number(v) is not None]
        if got:
            put('seekResume', statistics.median(got))
        put('seekNever', len(resumes) - len(got))
    if sc in ('seeks-mp4-8M', 'seeks-mp4-30M'):
        put('backSeekResume', back_seek_resume(r))
    if sc in ('seeks-hls-8M', 'seeks-hls-30M'):
        put('fetchedSeekResume', fetched_seek_resume(r))
    if sc.startswith('storm-'):
        put('stormResume', r.get('finalResumeMs'))
    if sc in STALL_ROWS:
        count, stalled, flashes = visible_stalls(r)
        put('visibleStalls', count)
        put('stalledTime', stalled)
        put('flashes', flashes)
    if sc in SWITCH_ROWS and r.get('switches'):
        put('switchOn', max((switch_figure(x) or 0) for x in r['switches']))
        put('rebuffer', max((number(x.get('rebufferMs')) or 0) for x in r['switches']))
    if sc in MEMORY_ROWS or sc == 'open-close-10':
        put('growth', growth(r))
    if sc in SEEK_ROWS or sc.startswith('storm-') or sc in REOPEN_ROWS:
        put('refetched', r.get('refetchedMb'))
    if sc in MEMORY_ROWS or sc == 'connrate-4k':
        put('fill16', r.get('fill16'))
    if sc in ('live-hls-start', 'live-hls-jitter'):
        put('behind', r.get('behindRealTimeMs'))
    if sc == 'pause-180':
        put('pauseResume', pause_resume(r))
    return out


def pause_resume(r):
    """pause-180's resume: from the native reports where the suite measured them, as a seek's."""
    return r['nativeResumeMs'] if number(r.get('nativeResumeMs')) is not None else number(r.get('resumeMs'))


def figures(sc, rows):
    """Each metric's values over a row's readings."""
    out = defaultdict(list)
    for r in rows:
        for k, v in metrics(sc, r).items():
            out[k].append(v)
    return out


# Which cells one run can read (1) and which need three readings (3), per target, from research A's 106 runs (1.3).
# A cell research A has no figure for, and every new row, needs three. Four cells need three where A's table says one:
# its 17 same-tree pairs (testdata/same-tree-pairs.json) move Windows' resume (9.1 to 10.3 s), Ubuntu's leave (0.6 to
# 0.9 s) and the phone's UI pause on leaving (0.2 to 3.5 s: the rotation, A 3.12) past their limits, and a memory row's
# growth in a fresh process has no same-tree figures yet (A read maxRss in long runs).
#                 macos ios android androidtv windows linux
CLASS = {
    'warmup': (3, 3, 3, 3, 3, 3),
    'fileStart': (1, 1, 3, 3, 3, 1),
    'hlsStart': (3, 3, 3, 3, 3, 3),
    'liveTsStart': (1, 1, 1, 1, 3, 1),
    'liveHlsStart': (3, 3, 3, 3, 3, 3),
    'resume': (1, 1, 1, 1, 3, 1),
    'seeksMp4_30M': (1, 1, 3, 3, 3, 3),
    'seeksMp4_8M': (1, 3, 3, 3, 3, 3),
    'seeksHls': (3, 3, 3, 3, 3, 3),
    'seekStalls': (3, 3, 3, 3, 3, 3),
    'stormResume': (1, 1, 3, 3, 1, 1),
    'stormStalled': (1, 3, 3, 3, 1, 1),
    'weakStalls': (3, 3, 3, 3, 3, 3),
    'weakStalled': (3, 1, 3, 3, 3, 1),
    'collapse': (3, 3, 1, 3, 3, 3),
    'switch': (1, 1, 3, 3, 3, 1),
    'memory': (3, 3, 3, 3, 3, 3),
    'behind': (1, 1, 3, 1, 1, 1),
    'leave': (1, 3, 3, 3, 3, 3),
    'uiPause': (1, 3, 3, 3, 3, 1),
}


def cell_of(sc, metric):
    if metric == 'start':
        if sc == 'warmup':
            return 'warmup'
        return ('fileStart' if sc in FILE_STARTS else 'hlsStart' if sc in HLS_STARTS else 'resume' if sc in RESUMES
                else 'liveTsStart' if sc == 'live-ts-start' else 'liveHlsStart')
    if metric in ('seekResume', 'seekNever'):
        return {'seeks-mp4-30M': 'seeksMp4_30M', 'seeks-mp4-8M': 'seeksMp4_8M'}.get(sc, 'seeksHls')
    if metric in ('visibleStalls', 'stalledTime', 'flashes'):
        if sc in SEEK_ROWS:
            return 'seekStalls'
        if sc.startswith('storm-'):
            return 'stormStalled'
        if sc == 'weak-hls-3500':
            return 'weakStalled' if metric == 'stalledTime' else 'weakStalls'
        return 'collapse' if sc == 'collapse-hls' else None
    return {'stormResume': 'stormResume', 'switchOn': 'switch', 'rebuffer': 'switch', 'growth': 'memory',
            'behind': 'behind', 'leave': 'leave', 'uiPause': 'uiPause'}.get(metric)


def readable_once(target, sc, metric):
    c = CLASS.get(cell_of(sc, metric))
    return c is not None and target in TARGETS and c[TARGETS.index(target)] == 1


# The allowance a target's figure gets before it counts as worse: the 95th-percentile no-change rise of a median of
# three (research A, 1.6). First values; --write-baseline raises one where Part 5's own repeats spread wider.
ALLOWANCES = {
    'macos': {'fileStart': 27, 'hlsStart': 105, 'liveStart': 576, 'warmup': 742, 'leave': 3, 'seekResume': 374,
              'memory': 25},
    'ios': {'fileStart': 34, 'hlsStart': 141, 'liveStart': 605, 'warmup': 287, 'leave': 37, 'seekResume': 307,
            'memory': 96},
    'android': {'fileStart': 672, 'hlsStart': 427, 'liveStart': 4715, 'warmup': 1922, 'leave': 218,
                'seekResume': 2394, 'memory': 60},
    'androidtv': {'fileStart': 685, 'hlsStart': 1104, 'liveStart': 7811, 'warmup': 4291, 'leave': 189,
                  'seekResume': 3657, 'memory': 92},
    'windows': {'fileStart': 1764, 'hlsStart': 890, 'liveStart': 0, 'warmup': 15835, 'leave': 247, 'seekResume': 2031,
                'memory': 25},
    'linux': {'fileStart': 81, 'hlsStart': 252, 'liveStart': 744, 'warmup': 453, 'leave': 54, 'seekResume': 561,
              'memory': 213},
}
# How far past the plan's ring a memory row may grow on each target: libVLC's and the app's own working memory
# (research A, 2.4: the phone about 10 MB, Windows up to 120, Ubuntu up to 174, iOS up to 75, macOS below the ring).
# First values; Part 5's matrix measures them again.
OVERHEAD_MB = {'macos': 25, 'ios': 100, 'android': 25, 'androidtv': 100, 'windows': 150, 'linux': 200}


def family(sc, metric):
    if metric == 'start':
        if sc == 'warmup':
            return 'warmup'
        return ('fileStart' if sc in FILE_STARTS else 'hlsStart' if sc in HLS_STARTS
                else 'liveStart' if sc in LIVE_STARTS else None)
    return {'leave': 'leave', 'seekResume': 'seekResume', 'growth': 'memory'}.get(metric)


# ---- Cells

def fmt(v, unit):
    if unit == 's':
        return f'{v / 1000:.1f}'
    if unit in ('MB.2', 'MB/s'):
        return f'{v:.2f}'
    return f'{round(v)}'


def spread(values, unit='s', noisy=False):
    """median [min–max] ×n; one value alone, marked when its cell needs three."""
    values = [v for v in values if number(v) is not None]
    if not values:
        return '—'
    m = statistics.median(values)
    if len(values) == 1:
        return fmt(m, unit) + (' (1 run)' if noisy else '')
    return f'{fmt(m, unit)} [{fmt(min(values), unit)}–{fmt(max(values), unit)}] ×{len(values)}'


def noisy(target, sc, metric):
    return not readable_once(target, sc, metric)


def start_cell(rows, target, sc):
    text = spread([start_figure(sc, r) for r in rows], 's', noisy(target, sc, 'start'))
    if sc in HLS_STARTS:
        text += f" (first report {spread([r.get('ttffMs') for r in rows])})"
    return text


def from_start_cell(rows, target, sc):
    """A film whose host sends it only from its start: how long that took, and whether it began there. A row without
    a first position can't be judged, and doesn't pass."""
    text = start_cell(rows, target, sc)
    # libVLC reads up to the place, and began there.
    began = [number(r.get('firstPosMs')) for r in rows if (r.get('engine') or FIRST_ENGINE) != FIRST_ENGINE]
    wrong = [v for v in began if v is None or v > FROM_START_MS]
    if not wrong:
        return text
    where = ', '.join('no first position' if v is None else f'{v / 1000:.1f} s' for v in wrong)
    return f'**FAIL** {len(wrong)} of {len(rows)} began elsewhere ({where}); {text}'


def parts(rows, target='macos', sc=''):
    """The QoE log's split of a start: the app's part, and libVLC's to the start of motion (Task 8)."""
    return f"{spread([r.get('appMs') for r in rows], 'ms')} / {spread([r.get('engineMs') for r in rows], 'ms')}"


def stall_text(rows):
    """'N visible (T s), M flashes' from the suite's figures; an older row's count and time."""
    counts = [visible_stalls(r) for r in rows]
    if all(c[0] is None for c in counts):
        stalled = [c[1] for c in counts if c[1] is not None]
        return f"{spread([r.get('stalls') for r in rows], 'n')} stalls" + (f' ({spread(stalled)} s)' if stalled else '')
    return (f"{spread([c[0] for c in counts], 'n')} visible ({spread([c[1] for c in counts])} s), "
            f"{spread([c[2] for c in counts], 'n')} flashes")


def seeks(rows, target='macos', sc=''):
    steps = [v for r in rows for v in seek_resumes(r)]
    got = [v for v in steps if number(v) is not None]
    miss = len(steps) - len(got)
    per_run = [statistics.median(x) for x in ([v for v in seek_resumes(r) if number(v) is not None] for r in rows) if x]
    text = (f'{s(min(got))}–{s(max(got))}' if got else '—') + (f', {miss} never' if miss else '')
    if len(rows) > 1 and per_run:
        text += f'; median {spread(per_run)}'
    return text + '; ' + stall_text(rows)


def switches(rows, target='macos', sc=''):
    if len(rows) == 1:
        return ', '.join(f"{s(switch_figure(x))} / {s(x.get('rebufferMs'))}" for x in rows[0]['switches'])
    on = [max((switch_figure(x) or 0) for x in r['switches']) for r in rows]
    off = [max((number(x.get('rebufferMs')) or 0) for x in r['switches']) for r in rows]
    return f'{spread(on)} / {spread(off)}'


def memory(rows, target='macos', sc=''):
    """Growth (the most resident memory less what the app held at the open) against libVLC's effective ring, the
    loader store's RAM window when the loader served the media, and the target's overhead (R12); the most resident,
    and whether the plan was the one the row means to measure."""
    grown = [growth(r) for r in rows]
    text = f"+{spread(grown, 'MB', noisy(target, sc, 'growth'))}"
    ring = median_of(plan(r).get('ringMb') for r in rows)
    window = median_of(ram_window(r) for r in rows)
    if ring is not None:
        allowed = ring + (window or 0) + OVERHEAD_MB.get(target, 0)
        text += (f'; ring {round(ring)}' + (f' + window {round(window)}' if window is not None else '')
                 + f' + {OVERHEAD_MB.get(target, 0)}')
        got = [g for g in grown if number(g) is not None]
        if got and statistics.median(got) > allowed:
            text += ' **over the plan**'
    text += f"; max {spread([r.get('maxRssMb') for r in rows], 'MB')} MB"
    wanted = EXPECTED_PLAN.get(sc)
    seen = sorted({plan(r).get('bitrateFrom') for r in rows if plan(r).get('bitrateFrom')})
    if wanted and seen and seen != [wanted]:
        text += f" **plan not as intended** ({', '.join(seen)}, not {wanted})"
    return text


# What an engine behind the port may keep over six opens of one film: 5 MB an open.
OPENS_KEEP_MB = 30


def opens_keep(r):
    """What the opens of one run keep, in MB: the lowest reading after the eighth to tenth less the lowest after the
    second to fourth, six opens apart. One reading says little: with nothing kept they swing by up to 150 MB on Windows,
    where the system takes a process's memory back when it likes. What an open keeps lifts the lowest ones too."""
    after = r.get('rssAfterMb') or []
    if len(after) != 10 or any(number(x) is None for x in after):
        return None
    return min(after[7:]) - min(after[1:4])


def open_close(rows, target='macos', sc=''):
    """The process's memory after the second and after the tenth time one film was opened and left: what every open
    keeps shows as growth."""
    second, tenth = (spread([r.get(k) for r in rows], 'MB') for k in ('rssAfter2Mb', 'rssAfter10Mb'))
    grown = median_of(growth(r) for r in rows)
    text = f'{second} → {tenth} MB' + ('' if grown is None else f' ({round(grown):+d})')
    # libVLC's own figure is its baseline; an engine that has none yet goes by the limit.
    if all(r.get('engine', FIRST_ENGINE) == FIRST_ENGINE for r in rows):
        return text
    kept = median_of(opens_keep(r) for r in rows)
    if kept is None:
        return 'not judged: the memory was never read'
    text += f', six opens keep {round(kept):+d} MB'
    return f'**FAIL**, over {OPENS_KEEP_MB} MB: {text}' if kept > OPENS_KEEP_MB else text


# The plan a memory row means to measure: the 4K-class file's real size and runtime (research A, 2.4).
EXPECTED_PLAN = {'memory-4k': 'sizeAndRuntime'}


def connrate_cell(rows):
    """connrate-4k's readings: the waits after the start and their time, each until the next picture, and the most reads
    at once; the same of its second open, where the row has one."""
    texts = []
    for r in rows:
        n = int(number(r.get('visibleStallsAfterStart')) or 0)
        ms = number(r.get('stalledAfterStartMs')) or 0
        most = int(number(r.get('maxConcurrent')) or 0)
        text = (f"{n} stall{'' if n == 1 else 's'} after the start ({s(ms)} s); "
                f"{most} read{'' if most == 1 else 's'} at once")
        again = number(r.get('againStalls'))
        if again is not None:
            text += (f"; opened again: {int(again)} stall{'' if again == 1 else 's'}, "
                     f"{int(number(r.get('againConcurrent')) or 0)} at once in its first second")
        texts.append(text)
    return ' / '.join(texts)


def torrent(r):
    """A real torrent's start (s), what its server start did to the buffer
    settings and what TorrServer read back, the write's own time, and the
    peers connected at the first frame; or a server start that failed, with
    what it wanted to write (Task 9's `torrent` event)."""
    t = r.get('torrent') or {}
    if t.get('settings') == 'failed':
        return (f"**failed start** ({t.get('error', '?')}; wanted {t.get('wantMb', '—')} MB / "
                f"{t.get('wantAhead', '—')} %)")
    back = r.get('readBack') or {}
    cache = back.get('CacheSize')
    held = f"{cache // (1 << 20)} MB / {back.get('ReaderReadAHead', '—')} %" if isinstance(cache, int) else '—'
    write = f"; set {s(t['setMs'])} s" if t.get('setMs') is not None else ''
    return f"{s(r.get('ttffMs'))}; {t.get('settings', '—')} {held}{write}; {r.get('peersAtFirstFrame', '—')} peers"


def each(f):
    """A cell from a one-row formatter: the row's text, or each reading's when they differ."""
    def cell(rows, target='macos', sc=''):
        texts = [f(r) for r in rows]
        if len(set(texts)) == 1:
            return texts[0] + (f' ×{len(texts)}' if len(texts) > 1 else '')
        return ' | '.join(texts)
    return cell


# ---- Outage rows (rule-based)

# The spec's outage target: the reopen "within 2 s of the server answering again" (spec, Goals, Failures). While it
# waits, recovery checks every 2 s, and a reopen's first request reaches the server after the app's own part of an
# open (up to 0.45 s on Part 2's emulators): 2.5 s is that target with both counted.
REOPEN_WITHIN_MS = 2500
# Through v2.9.1's loader a source reads on in the loader, whose tries after a failure came 0.5, 1, 2, 4, then 5 s
# apart: its read after the server answers comes up to 5 s later, the app's part on top.
LOADER_READ_ON_WITHIN_MS = 6000
# The loader's hold says Reconnecting… over a picture frozen past 2 s (the screen's _kLoaderHoldSaysAfter), and the
# screen is looked at about every 0.4 s: a picture frozen longer than this has had the line to show.
LOADER_LINE_AFTER_MS = 3000

# How far from where the picture stopped a reopen may start: an HLS start lands on the first picture of its segment,
# up to a segment (6 s here) early, and a file's on a keyframe before it.
SPOT_MS = {'hls': 6000, 'file': 2000}
# How much of a film may be missing after an outage, where nobody sought.
SKIPPED_MS = 2000

# The status lines over the picture, by the label the QoE log's waits carry (the app's en strings).
TEXTS = {'reconnecting': 'Reconnecting…', 'waitingForNetwork': 'Waiting for network…', 'seeking': 'Seeking…'}

# What an outage row expects besides the common rules:
#   timingMs=N or None   the reopen's limit after the server answered (REOPEN_WITHIN_MS by default); None: no target,
#                        as for a stall, whose server answers throughout and so never "answers again", or offline,
#                        where the device's network comes back, not the server
#   wait=LABEL           a wait with this label, and its line over the picture
#   check=KIND           a check answered with this class
#   failoverTo=N         exactly one failover, to source N, whose start-up view is expected
#   failoverAfterMs, failoverWithinMs   bounds on that failover, after the first check of the class above
#   fromStill=True       those bounds count from where the picture stood still
#   busyGapMs=N          busy checks at least N ms apart: Retry-After honoured
#   noStatus=True        no status line is asked for: PiP draws the video alone
EXPECT = {
    'stall20-hls': {'timingMs': None},
    'drop60-mp4': {'wait': 'reconnecting'},
    'drop60-hls': {'wait': 'reconnecting'},
    'outage120-hls': {'wait': 'reconnecting'},
    'offline-120': {'wait': 'waitingForNetwork', 'timingMs': None},
    # A film that has played stays with a server that refuses it: some do so for less than a minute. An engine that asks
    # it by itself has 60 s once the picture stands; else the app asks after 5, 10, 15 and 20 s. Then comes the second
    # server's copy. The app's own check may come only then, so the first one is nothing to count from.
    'gone403-2src': {'check': 'gone', 'wait': 'reconnecting', 'failoverTo': 1, 'failoverAfterMs': 45000,
                     'failoverWithinMs': 70000, 'fromStill': True},
    # Retry-After: 4 spaces the checks. An engine that waits by itself asks a busy server every 8 s.
    'busy503-ra': {'check': 'busy', 'busyGapMs': 3500, 'timingMs': 10500},
    # 30 s with no answer while the other host answers: this host is down, fail over (spec 2). 28 s allows for when
    # the policy starts counting against when the first check is logged.
    'hostdown-2src': {'check': 'network', 'failoverTo': 1, 'failoverAfterMs': 28000, 'failoverWithinMs': 40000},
    # A live reconnect may keep the 2 s spacing of the live branch.
    'live-drop20': {'timingMs': 4500},
    # The outage-like triggers (research B, 3.3): the device's own network gone, as offline-120 ...
    'trigger-airplane': {'wait': 'waitingForNetwork', 'timingMs': None},
    'trigger-vm-unplug': {'wait': 'waitingForNetwork', 'timingMs': None},
    # ... and a link that is up but carries nothing.
    'trigger-vm-blackhole': {'wait': 'reconnecting'},
    # A server gone while the VM was paused is back by the resume: a reader that asks again plays on with no wait (P1
    # Part 5's Windows round), and one that reopens is judged as the outage rows are.
    'trigger-vm-pause-drop': {},
    # A dropped server while the picture is in PiP, which shows no status line (research B, 2.3).
    'trigger-pip-drop': {'wait': 'reconnecting', 'noStatus': True},
    # The desktop loader helper killed mid-play: the app starts it again and plays on (P2 Part 1).
    'loader-killed': {'restart': True},
}


def loader_rule(r):
    """P2 Part 1's outage rule for a row that went through the loader: no reopen while it retries, and a 20 s drop on
    a file no longer seen (frozen 1.5 s at most: the picture's own counts move about once a second). None for a row
    that didn't, or that keeps it."""
    if not r.get('loader') or r.get('scenario') not in LOADER_HOLDS:
        return None
    reopens = r.get('reopens') or []
    if reopens:
        return f'with the loader: reopened {times(len(reopens))}'
    frozen = number(r.get('pictureFrozenMs'))
    if r.get('scenario') == 'drop20-mp4' and frozen is not None and frozen > 1500:
        return f'with the loader: frozen {s(frozen)} s, over 1.5 s'
    return None


def host_fault(r):
    """What a host with rules of its own must not bring about: the first of it, or None.

    lostpart-hls has a part that is gone for good. Most engines give up there, and the app opens the same source again
    behind it: that is no fault, any other reopen is one. The film has to have come to the part, and to play on at the
    same source."""
    lost_part = r.get('scenario') == 'lostpart-hls'
    if r.get('gaveUp'):
        return f"gave up ({r['gaveUp']})"
    signs = r.get('signs') or []
    if 'falseEnd' in signs:
        return 'a false end'
    if 'engineError' in signs and not lost_part:
        return 'an engine error'
    # A step-down is the decoder's, not the host's: the Android emulators' (the ladder rows read it the same way).
    reopens = [x for x in r.get('reopens') or [] if x.get('reason') != 'step-down']
    if lost_part:
        reopens = [x for x in reopens if x.get('reason') != 'past-hole']
    if reopens:
        return f'reopened {times(len(reopens))}'
    failovers = r.get('failovers') or []
    if failovers:
        return f"failed over to source {failovers[0].get('to')}"
    if lost_part and not r.get('requestsRead'):
        return "the server's list of requests was not read"
    if lost_part and not (r.get('refused') or {}).get('injected'):
        return 'the lost part was never asked for'
    if lost_part and r.get('overLostPartMs') is None:
        return 'it never played behind the lost part'
    return None


def hostile_rule(r):
    """A hostile host's row (P2 Part 1): played to the end with every seek resumed, nothing reopened or failed over,
    and no segment lost. The first rule broken, or None."""
    broken = host_fault(r)
    if broken is not None:
        return broken
    for i, resumed in enumerate(seek_resumes(r), 1):
        if resumed is None:
            return f'seek {i} never resumed'
    if not r.get('endedCard'):
        return 'no ended card'
    lost = r.get('segmentsLost') or 0
    if lost:
        return f"{lost} segment{'' if lost == 1 else 's'} lost"
    return None


def hostile(r):
    broken = hostile_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    over = f"; over the lost part in {r['overLostPartMs'] / 1000:.1f} s" if r.get('scenario') == 'lostpart-hls' else ''
    return f'PASS (played to the end; {len(seek_resumes(r))} seeks resumed{over})'


def hostile_cell(rows, target='macos', sc=''):
    return verdicts(rows, hostile_rule, hostile)


# How far a film gets in the 4 s behind a seek, a slow machine's first pictures left out.
PLAYED_ON_MS = 2000


def whole_rule(r):
    """A film that its host sends only as a whole: the player goes to what it holds, the app says no to the rest in
    words, and the film plays on through all of it. The step back is always held, and the last place, near the end,
    never is. The first rule broken, or None."""
    broken = host_fault(r)
    if broken is not None:
        return broken
    seeks = r.get('seeks') or []
    if len(seeks) < 2:
        return 'no seeks'
    for i, x in enumerate(seeks, 1):
        refused = x.get('went') is False
        if refused and not x.get('said'):
            return f'seek {i} was refused without a word'
        if not refused and number(x.get('nativeResumeMs', x.get('resumeMs'))) is None:
            return f'seek {i} never resumed'
        if (number(x.get('playedOnMs')) or 0) < PLAYED_ON_MS:
            return f"the film stood after seek {i}{', which was refused' if refused else ''}"
        if refused and (x.get('step') or 0) < 0:
            return f'seek {i}, a step back, was refused'
    if seeks[-1].get('went') is not False:
        return 'the last seek was not refused'
    return None


def whole(r):
    broken = whole_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    seeks = r['seeks']
    refused = sum(x.get('went') is False for x in seeks)
    return f'PASS ({len(seeks) - refused} of {len(seeks)} seeks landed, the rest refused in words)'


def whole_cell(rows, target='macos', sc=''):
    return verdicts(rows, whole_rule, whole)


def header_rule(r):
    """A stream that needs its headers on every request (P2 Part 1): it played, no request was refused for a missing
    header or cookie, one User-Agent throughout, media reached the player, and its jump landed. Where the app's proxy got
    it once the host had refused the engine, `refused` counts from the picture on."""
    if not r.get('played'):
        return f"didn't play ({r.get('failed') or 'no moving picture'})"
    refused = r.get('refused') or {}
    if refused:
        why, n = next(iter(sorted(refused.items())))
        return f"{n} request{'' if n == 1 else 's'} refused ({why})"
    agents = r.get('userAgents') or []
    if len(agents) > 1:
        # Where each came from, when the row says (its first request).
        first = r.get('agentFirst') or {}
        named = [f'{a} (first {first[a]})' if a in first else a for a in agents]
        return f"{len(agents)} user agents: {', '.join(named)}"
    if not r.get('mediaServed'):
        return 'no media served'
    if r.get('scenario') in HEADER_ROWS and 'jump' in r and (r['jump'] or {}).get('landedOffMs') is None:
        return 'the jump never landed'
    return None


def headers_kept(r):
    broken = header_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    way = f", through the proxy: {r.get('proxyReason') or 'no reason told'}" if r.get('via') == 'proxy' else ''
    return f"PASS ({r['mediaServed']} media requests, one agent{way})"


def header_cell(rows, target='macos', sc=''):
    return verdicts(rows, header_rule, headers_kept)


FOUR_K_MBPS = 25  # What a 4K film takes (plan NP-05, Task 22).
BULK_BYTES = 100_000_000  # What the interceptor's row reads of one (_bulkBytes in qoe_proxy_rows.dart).


def proxy_rule(r):
    """A row through the app's local proxy (plan NP-05): what a header row asks; it still played at its end, without the
    start-up view again; it never stood still, but for its jump's own wait, and the jump landed; with DNS over HTTPS
    somebody asked that service; and an interceptor's way carries 4K, all of what the row reads. The engine's own row plays nothing: a link with the service, none without, and one
    again."""
    if r.get('scenario') == 'engine-dns':
        links = r.get('links')
        return None if links == [True, False, True] else f'links with the DNS service, without, with it again: {links}'
    if r.get('scenario') == 'inline-dns':
        plays = r.get('plays')
        if plays != [True, False, True]:
            return f'plays with the DNS service, without, with it again: {plays}'
        return None if r.get('lookups') else 'nobody asked the DNS service'
    broken = header_rule(r)
    if broken is not None:
        return broken
    if r.get('startupViews'):
        return f"started anew {times(r['startupViews'])}"
    if not r.get('playingAtEnd'):
        return 'no longer played at its end'
    if 'jump' in r:
        if (r['jump'] or {}).get('landedOffMs') is None:
            return 'the jump never landed'
        if r.get('stallsBeforeJump'):
            return f"stood still {times(r['stallsBeforeJump'])} before the jump"
        if (r.get('stalls') or 0) > 1:  # The jump's own wait counts as one.
            return f"stood still {times(r['stalls'] - 1)} after the jump"
    elif r.get('stalls'):
        return f"stood still {times(r['stalls'])}"
    if r.get('reason') == 'dnsOverHttps' and not r.get('lookups'):
        return 'nobody asked the DNS service'
    if 'bulkMbps' in r or 'bulkBytes' in r:
        if (r.get('bulkBytes') or 0) < BULK_BYTES:
            return f"read {round((r.get('bulkBytes') or 0) / 1e6)} MB of the 4K film, not {BULK_BYTES // 1_000_000}"
        if (r.get('bulkMbps') or 0) < FOUR_K_MBPS:
            return f"carries {r.get('bulkMbps') or 0} Mbit/s, and 4K takes {FOUR_K_MBPS}"
    return None


def proxied(r):
    broken = proxy_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    notes = [f"{r['mediaServed']} media requests"] if r.get('mediaServed') else []
    if r.get('height') is not None:
        notes.append(f"{round(r['height'])} lines at the end")
    if r.get('cpuMsPerMinute') is not None:
        notes.append(f"{r['cpuMsPerMinute']} ms of processor time a minute")
    if r.get('bulkMbps') is not None:
        notes.append(f"4K at up to {r['bulkMbps']} Mbit/s")
    if r.get('bulkCpuMsPerMb') is not None:
        notes.append(f"{r['bulkCpuMsPerMb']} ms a megabyte")
    return 'PASS' + (f" ({', '.join(notes)})" if notes else '')


def proxy_cell(rows, target='macos', sc=''):
    return verdicts(rows, proxy_rule, proxied)


def tls_rule(r):
    """The TLS 1.3-only host: played over TLS 1.3, also after a jump. A refusal says which side failed: an old protocol, or a test CA
    the client didn't trust, which is not a TLS 1.3 result."""
    shakes = r.get('handshakes') or []
    if r.get('played') and any(h.get('ok') and h.get('version') == 'TLSv1.3' for h in shakes):
        # A run from before 24 December 2026 has no jump.
        return 'the jump never landed' if 'jump' in r and (r['jump'] or {}).get('landedOffMs') is None else None
    failed = next((h for h in shakes if not h.get('ok')), {})
    if failed.get('class') == 'protocol':
        return 'refused: the client offered TLS 1.2 or older'
    if failed.get('class') == 'trust':
        return "not a TLS 1.3 result: the client didn't trust the test CA"
    return f"didn't play ({failed.get('class') or r.get('failed') or 'no handshake'})"


def tls(r):
    broken = tls_rule(r)
    return f'**FAIL**: {broken}' if broken is not None else 'PASS (TLSv1.3)'


def tls_cell(rows, target='macos', sc=''):
    return verdicts(rows, tls_rule, tls)


def torrent_port_rule(r):
    """127.0.0.1:8090 held by another app before the first torrent: the app lives, moves its server elsewhere,
    keeps its token to itself, and plays."""
    if r.get('died'):
        return 'the app died'
    if r.get('serverPort') == 8090:
        return 'its server reports the held port 8090'
    if r.get('holderSawToken'):
        return "the app sent its token to the port's holder"
    if not r.get('played'):
        return "didn't play"
    return None


def torrent_port(r):
    broken = torrent_port_rule(r)
    return f'**FAIL**: {broken}' if broken is not None else f"PASS (port {r.get('serverPort')})"


def torrent_port_cell(rows, target='macos', sc=''):
    return verdicts(rows, torrent_port_rule, torrent_port)


def ended_film(r):
    """A film played to its end: whether the ended card stayed up, and every
    reopen, failover or error the QoE log had by then (none, for a clean end)."""
    after = r.get('afterEnd') or []
    return ('card' if r.get('endedCard') else 'NO CARD') + (f"; {', '.join(after)}" if after else '; nothing reopened')


def keeps_picture(r):
    """Whether the row's engine can leave the last picture up through a reopen: libVLC alone. Any other may show the
    start-up view meanwhile, and only how long the picture stood still counts."""
    return (r.get('engine') or FIRST_ENGINE) == FIRST_ENGINE


def carried(r):
    """Whether the film played through the whole row from what it had loaded: an engine that loads minutes ahead may
    never notice the outage. libVLC holds a few seconds."""
    return (not keeps_picture(r) and (number(r.get('pictureFrozenMs')) or 0) <= FROZEN_MS
            and not any(r.get(k) for k in ('failovers', 'checks', 'waits', 'reopens', 'signs')))


def outage_rule(r):
    """The first rule an outage row breaks, or None when it keeps them all (spec 2 and 7.2)."""
    expect = EXPECT.get(r.get('scenario'), {})
    held = bool(r.get('loader')) and r.get('scenario') in LOADER_HOLDS
    if held:
        # The loader retries under libVLC, Retry-After included: the app may see no failure at all, so no check or
        # busy spacing is asked of it, and its wait is asked of the screen - the hold's own line over a frozen
        # picture - not of a recovery wait (P2 Part 1, R14 and the fix pass); loader_rule holds the row to no reopen.
        expect = {k: v for k, v in expect.items() if k not in ('check', 'busyGapMs')}
    moving = r.get('pictureMovingAtEnd')
    if moving is None:
        return "the picture wasn't measured: no decoder counts"
    if r.get('gaveUp'):
        return f"gave up ({r['gaveUp']})"
    if not moving:
        return f"the picture isn't moving at the end ({r.get('finalState', '?')})"
    if not r.get('playingAtEnd'):
        return f"not playing at the end ({r.get('finalState', '?')})"
    if expect.get('restart') and number(r.get('restartMs')) is None:
        return 'the loader was never started again'
    skipped = number(r.get('skippedMs')) or 0
    if skipped > SKIPPED_MS:
        return f'{s(skipped)} s of the film were left out'
    if carried(r):
        # The viewer saw nothing. What recovery makes of the server's answer, nobody knows.
        return None if expect.get('check') is None else NotJudged('it played on from what it had loaded')
    broken = loader_rule(r)
    if broken is not None:
        return broken
    failovers = r.get('failovers') or []
    to = expect.get('failoverTo')
    went = [f.get('to') for f in failovers]
    if to is None and went:
        return f'failed over to source {went[0]}'
    if to is not None and went != [to]:
        return f'expected one failover, to source {to}, not {went}'
    checks = r.get('checks') or []
    kind = expect.get('check')
    checked = any(c.get('kind') == kind for c in checks)
    # The loader's own word that the stream's address is gone fails over with no check (P2 Part 1).
    if kind and not checked and not (r.get('loader') and kind == 'gone' and failovers):
        return f'no check answered {kind}'
    waits = r.get('waits') or []
    label = expect.get('wait')
    # Through the loader a wait is the screen's: the hold's line over the frozen picture, which needs no recovery
    # wait of the app's. An engine of our own waits for the server by itself as well, and the line says so.
    by_itself = r.get('loader') or r.get('engine') not in (None, 'vlc')
    if label and not by_itself and not any(w.get('label') == label for w in waits):
        return f'no wait labelled {label}'
    reopens = r.get('reopens') or []
    if keeps_picture(r):
        if to is None and r.get('startupViews', 0):
            return f"the start-up view was up for {s(r['startupViews'] * 250)} s"
        if any(not x.get('keptPicture') for x in reopens):
            return "a reopen didn't keep the picture"
        if reopens and not r.get('heldPictureSeen'):
            return 'no reopen held the picture on screen'
    seen = r.get('statusSeen') or []
    line_due = not by_itself or (number(r.get('pictureFrozenMs')) or 0) > LOADER_LINE_AFTER_MS
    if label and line_due and label not in seen and not expect.get('noStatus'):
        return f"'{TEXTS[label]}' never showed over the picture"
    # A wait lasts a check at least (2 s). A reopen that needed none can come and go between two looks at the
    # screen (about 0.4 s apart), so its line isn't required.
    if to is None and waits and not seen and not expect.get('noStatus'):
        return "a wait with no 'Reconnecting…' or 'Waiting for network…' over the picture"
    frozen = r.get('pictureFrozenMs')
    if frozen is None or frozen > r.get('outageMs', 0) + 4000:
        return f"the picture stood still {s(frozen)} s, through a {s(r.get('outageMs'))} s outage"
    if (reopens or failovers) and r.get('media') != 'live':
        off = r.get('spotOffMs')
        if off is None:
            return 'the reopen has no start to judge'
        if abs(off) > SPOT_MS.get(r.get('media'), SPOT_MS['file']):
            return f'reopened {s(off)} s from where the picture stopped'
    within = expect.get('timingMs', REOPEN_WITHIN_MS)
    if within is not None and to is None and (reopens or waits):
        after = r.get('reopenAfterServerMs')
        if r.get('requestsRead') is False:
            return "the server's request log could not be read: no reopen timing"
        if after is None:
            return 'no request of the reopen reached the server after it answered'
        if r.get('loader') and not reopens:
            if after > max(within, LOADER_READ_ON_WITHIN_MS):
                return (f'read on {s(after)} s after the server answered, '
                        f'past {s(max(within, LOADER_READ_ON_WITHIN_MS))} s')
        elif after > within:
            return f'reopened {s(after)} s after the server answered, past {s(within)} s'
    if to is not None and kind and checked:
        first, what = next(c.get('afterCutMs') for c in checks if c.get('kind') == kind), f'the first {kind} check'
        still = number(r.get('pictureFrozeAfterCutMs'))
        if expect.get('fromStill') and still is not None:
            first, what = still, 'the picture stood still'
        took = failovers[0].get('afterCutMs', 0) - first
        if took < expect.get('failoverAfterMs', took):
            return f"failed over {s(took)} s after {what}, before {s(expect['failoverAfterMs'])} s"
        if took > expect.get('failoverWithinMs', took):
            return f"failed over {s(took)} s after {what}, past {s(expect['failoverWithinMs'])} s"
    gap = expect.get('busyGapMs')
    if gap:
        busy = [c.get('afterCutMs') for c in checks if c.get('kind') == 'busy']
        gaps = [b - a for a, b in zip(busy, busy[1:])]
        if gaps and min(gaps) < gap:
            return f'busy checks only {s(min(gaps))} s apart, sooner than Retry-After asked'
    return None


def outage(r):
    """An outage row's cell: PASS with how long the picture stood still, and the reopen's time where the row judges
    it, or **FAIL** with the first rule broken."""
    broken = outage_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    after = r.get('reopenAfterServerMs')
    timed = EXPECT.get(r.get('scenario'), {}).get('timingMs', REOPEN_WITHIN_MS) is not None
    reopened = f'; reopened {s(after)} s after the server' if after is not None and timed else ''
    views = 0 if keeps_picture(r) else r.get('startupViews') or 0
    behind = f'; start-up view {s(views * 250)} s' if views else ''
    return f"PASS (still {s(r['pictureFrozenMs'])} s{behind}{reopened})"


class NotJudged(str):
    """What a rule answers when a run lacks what it needs to say yes or no, with what that is."""


def verdicts(rows, rule, passed):
    """A rule-based cell over its readings: the one verdict, or how many passed and the first failure. It says so
    where a moving position had to stand in for new pictures, because the engine doesn't count them. A reading that
    can't be judged is never a PASS."""
    proof = ', judged by the position' if any(r.get('picture') == 'position' for r in rows) else ''
    answers = [rule(r) for r in rows]
    open_ = [a for a in answers if isinstance(a, NotJudged)]
    fails = [a for a in answers if a is not None and not isinstance(a, NotJudged)]
    if len(rows) == 1:
        if open_:
            return f'not judged: {open_[0]}'
        return (f'**FAIL**: {fails[0]}' if fails else passed(rows[0])) + proof
    if fails:
        return f'**FAIL** {len(fails)} of {len(rows)}: {fails[0]}{proof}'
    if open_:
        return f'not judged {len(open_)} of {len(rows)}: {open_[0]}'
    return f'PASS ×{len(rows)}{proof}'


def outage_cell(rows, target='macos', sc=''):
    return verdicts(rows, outage_rule, outage)


# ---- The ladder rows (2026-10-21): a 1080/720/480 ladder, live HLS, live DASH and DASH on demand, played on Auto,
# then picked at 720p in the Quality tab. Every video segment Auto played is at the top height, where v2.9.0 dropped a
# live HLS ladder to its lowest rendition after one segment; a row whose player stepped down (decode trouble) is judged
# up to the step-down. Every one after the pick is at the pick's height.

LADDER_ROWS = {'live-hls-ladder', 'live-dash-ladder', 'dash-ladder'}


def heights_text(heights):
    """Heights with their counts, tallest first: `1080p ×1, 480p ×6`."""
    return ', '.join(f'{h}p ×{n}' for h, n in sorted(Counter(heights).items(), reverse=True))


def ladder_rule(r):
    """The first rule a ladder row breaks, or None when it keeps them both."""
    pick = r['pickedHeight']
    for part, want, got in (('Auto', r['topHeight'], r.get('autoSegments') or []),
                            (f'{pick}p pick', pick, r.get('pickedSegments') or [])):
        if not got:
            return f'{part}: no video segments served'
        wrong = [h for h in got if h != want]
        if wrong:
            where = (f'under {want}p' if part == 'Auto' and all(h < want for h in wrong)
                     else 'at another height')
            return f'{part}: {len(wrong)} of {len(got)} video segments {where} ({heights_text(wrong)})'
    return None


def ladder(r):
    """A ladder row's cell: PASS with each part's height and segments, or **FAIL** with the first rule broken."""
    broken = ladder_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    stepped = f" until a step-down at {s(r['stepDownMs'])} s" if number(r.get('stepDownMs')) is not None else ''
    return (f"PASS (Auto {r['topHeight']}p ×{len(r['autoSegments'])}{stepped}; "
            f"{r['pickedHeight']}p pick ×{len(r['pickedSegments'])})")


def ladder_cell(rows, target='macos', sc=''):
    return verdicts(rows, ladder_rule, ladder)


# ---- The rows of the engines behind the player's port (plan NP-07, Task 8): what an engine has to do before a
# platform plays with it. No baseline: each keeps its rule or not.

# A seek back inside what the engine keeps needs no server, but its decoder has to work its way there from the key frame
# before the place (NP-00 §9, A11). In accept/prog_20m.mp4 there is one every 2 s, in prog.mp4 one every 10 s: a long
# distance between key frames.
BACK_SEEK_MS = {'back-seek-2s': 500, 'back-seek': 750}
REFETCHED_MB = 1
OVER_BUDGET_MB = 16
WAIT_MS = 3000
FROZEN_MS = 3000
SIGNS_SHARE = 0.9
SIGNS_GROWTH_MB = 50
NEXT_MS = 5000
# A film that leaves a source which comes too slowly: after so many waits, or once it has stood for so long in all; the
# picture back within, the same second, and so much of the minute after it played.
SLOW_WAITS, SLOW_STOOD_MS, SLOW_BACK_MS, SLOW_MOVED_MS, SLOW_PLAYS_ON_MS = 3, 30000, 10000, 5000, 50000
# What the engine has of the next episode by "Next": more than the head of its file.
READY_MB = 0.5
FILM_FPS = 24  # ass_heavy.mkv's.
TOO_HEAVY = 30  # percent of the pictures: PictureDrops in the app.
UHD_PLAYS_ON_MS = 11000  # of the 15 s after the change, which takes up to 3 s.
BUDGET_READINGS = 90  # Of 180 s, one a second: a busy emulator answers fewer.
UNCOUNTED = NotJudged('the engine counts no pictures')
UNREAD = NotJudged('nobody read whether the picture moves')
TROUBLES = {'reopen': 'reopened', 'error': 'an error', 'failover': 'failed over to another source'}


def trouble(r):
    """What the player had to do about the stream, or None: nothing in these rows gives it a reason."""
    found = r.get('troubles') or []
    return TROUBLES.get(found[0], found[0]) if found else None


def uncounted(r):
    """Whether nobody counted the pictures: the position alone says nothing of a picture that stands under a clock
    that runs on."""
    return r.get('picture') == 'position' or r.get('pictureMovingAtEnd') is None


def unread(r):
    """For a row where a moving position is proof enough: not even that was read."""
    return UNREAD if r.get('pictureMovingAtEnd') is None else None


def stood_still(r):
    """How long the picture stood still, where that was too long."""
    frozen = number(r.get('pictureFrozenMs')) or 0
    if frozen > FROZEN_MS or r.get('pictureMovingAtEnd') is False:
        return f'the picture stood still for {s(frozen)} s'
    return None


def stalled(r):
    return f"stalled {times(r['visibleStalls'])}" if r.get('visibleStalls') else None


def back_seek_row_rule(r):
    """25 s back over what has just played: at once, and out of what the engine kept, where it keeps any."""
    resumed = (seek_resumes(r) or [None])[0]
    if resumed is None:
        return 'never resumed'
    limit = BACK_SEEK_MS[r['scenario']]
    if resumed >= limit:
        return f'resumed after {resumed} ms, not within {limit}'
    again = number(r.get('refetchedMb'))
    if r.get('backBuffer') and again is not None and again > REFETCHED_MB:
        return f'fetched {again} MB again'
    broken = stood_still(r) or stalled(r) or trouble(r)
    if broken is None and r.get('backBuffer') and again is None:
        return NotJudged(f"{resumed} ms, but the server's log wasn't read: nobody knows what was fetched again")
    return broken or unread(r)


def back_seek_row(r):
    again = number(r.get('refetchedMb'))
    fetched = 'the server log not read' if again is None else f'{again} MB fetched again'
    return f"PASS ({seek_resumes(r)[0]} ms; {fetched}{'' if r.get('backBuffer') else ', keeps nothing behind'})"


def next_rule(r):
    """From "Next" to the picture, where the site takes ten seconds to name the links: they have to be there before.
    Where the engine can get the episode's start ready too (`mayPreload`: it says so, and the link isn't metered), it
    has to have some of it by then, and to play that."""
    took = number(r.get('nextMs'))
    if took is None:
        return 'the next episode never showed a picture'
    if not r.get('askedAhead'):
        return f'its links were asked for only then ({s(took)} s)'
    if took >= NEXT_MS:
        return f'{s(took)} s, not within {s(NEXT_MS)}'
    broken = trouble(r)
    if broken or not r.get('mayPreload'):
        return broken
    if not r.get('preloaded'):
        return f'the engine could have had its start, and had nothing ({s(took)} s)'
    ready, again = number(r.get('readyMb')), number(r.get('againMb'))
    if ready is None or again is None:
        return NotJudged(f"{s(took)} s, but the server's log wasn't read: nobody knows what was there")
    if ready < READY_MB:
        return f'only {ready} MB of it there by then'
    if again * 2 > ready:
        return f'fetched {again} of the {ready} MB again that were there'
    return None


def slow_source_rule(r):
    """Two sources, the first from a server at 60 % of the film's rate: the player goes on in the other one by itself."""
    if number(r.get('changedAtMs')) is None:
        return f"stayed with the slow source ({times(r.get('waitsBefore') or 0).replace('time', 'wait')})"
    if (r.get('waitsBefore') or 0) < SLOW_WAITS and (number(r.get('waitedBeforeMs')) or 0) < SLOW_STOOD_MS:
        return f"left the source after {times(r.get('waitsBefore') or 0).replace('time', 'wait')}"
    back = number(r.get('backMs'))
    if back is None:
        return 'the other source never showed a picture'
    if back > SLOW_BACK_MS:
        return f'{s(back)} s without a picture, not within {s(SLOW_BACK_MS)}'
    moved = number(r.get('movedMs'))
    if moved is None or abs(moved) > SLOW_MOVED_MS:
        return f'went on {s(moved)} s away from where it was'
    if r.get('waitsAfter'):
        return f"stalled {times(r['waitsAfter'])} in the other source too"
    if not r.get('playingAtEnd') or (number(r.get('playedOnMs')) or 0) < SLOW_PLAYS_ON_MS:
        return f"played {s(number(r.get('playedOnMs')))} s of the minute after it"
    if not any('too slow' in words for words in r.get('said') or []):
        return 'changed the source without a word'
    return trouble(r)


def slow_source(r):
    waits = times(r['waitsBefore']).replace('time', 'wait')
    return (f"PASS (after {waits}, {s(r['changedAtMs'])} s; the picture back after "
            f"{s(r['backMs'])} s)")


def next_ready(r):
    """With what the engine had of it by then: it differs from engine to engine."""
    if not r.get('mayPreload'):
        there = '' if r.get('mayPreload') is None else '; the engine gets nothing ready here'
    else:
        there = f"; {number(r['readyMb'])} MB of it there, {number(r['againMb'])} MB of them fetched again"
    return f"PASS ({s(r['nextMs'])} s{there})"


def budget_rule(r):
    """What the engine held over three minutes of a 20 Mbit/s film, against what it was given. On a link three times
    as fast it comes near its budget, or its own figure isn't all that it holds."""
    budget, held = number(r.get('budgetMb')), number(r.get('heldMaxMb'))
    if budget is None:
        return 'the log names no budget'
    if held is None:
        return 'never said how much it holds'
    if held > budget + OVER_BUDGET_MB:
        return f'held {held} MB of a budget of {budget}'
    if held * 2 < budget:
        return f'held {held} MB at most of a budget of {budget}'
    broken = stalled(r) or trouble(r)
    readings = number(r.get('heldReadings')) or 0
    if broken is None and readings < BUDGET_READINGS:
        return NotJudged(f'only {readings} readings in three minutes')
    return broken


def budget(r):
    return f"PASS ({r['heldMaxMb']} MB held of {r['budgetMb']}; {r.get('maxRssMb')} MB in all)"


def throttle_rule(r):
    """A live ladder whose link gets too slow for what plays: down in time, with no long wait."""
    before, after, ladder_ = number(r.get('heightBefore')), number(r.get('heightAfter')), r.get('ladder') or []
    if before is None or not ladder_:
        return 'no height before the link got slow'
    if before <= min(ladder_):
        return f'played {before}p before the link got slow: nothing to step down to'
    waited = number(r.get('longestWaitMs')) or 0
    if waited > WAIT_MS:
        return f'waited {s(waited)} s for data, over {s(WAIT_MS)} s'
    if still := stood_still(r):
        return still
    if after is None:
        return NotJudged('no height after the link got slow')
    if after >= before:
        return f'still {before}p a minute after'
    if not r.get('playingAtEnd'):
        return 'no longer played at its end'
    return trouble(r) or (UNCOUNTED if uncounted(r) else None)


def throttled(r):
    return f"PASS ({r['heightBefore']}p → {r['heightAfter']}p; longest wait {s(r.get('longestWaitMs') or 0)} s)"


def uhd_lost(r):
    """What share of its 4K pictures the device dropped, in percent, or None where nobody counted them."""
    dropped, shown = number(r.get('droppedBefore')), number(r.get('shownBefore'))
    return round(100 * dropped / (dropped + shown)) if dropped is not None and shown else None


def uhd_rule(r):
    """A 4K film in automatic quality: where the device can't keep up, down to 1080p as it plays, and in words."""
    before, after, lost = number(r.get('heightBefore')), number(r.get('heightAfter')), uhd_lost(r)
    if before is None:
        return 'no picture was loaded'
    if before <= 1080:
        return NotJudged(f'automatic quality never went over {before}p here')
    if not r.get('lowered'):
        if r.get('said'):
            return f"said \"{r['said'][0]}\" at {before}p, and didn't go down"
        if after != before:
            return f'went to {after}p without a word'
        if lost is not None and lost >= TOO_HEAVY:
            return f'dropped {lost} % of the pictures, and stayed at {before}p'
    elif after is None or after > 1080:
        return f'said that it went down, and still loads {after}p'
    elif r.get('startupViews'):
        return 'the start-up view came over the film'
    if (number(r.get('playedOnMs')) or 0) < UHD_PLAYS_ON_MS:
        return f"played {s(number(r.get('playedOnMs')) or 0)} s of the last 15"
    if not r.get('playingAtEnd'):
        return 'no longer played at its end'
    return stood_still(r) or trouble(r) or (UNCOUNTED if uncounted(r) else None)


def uhd(r):
    lost = '' if uhd_lost(r) is None else f'; {uhd_lost(r)} % dropped at {r["heightBefore"]}p'
    if not r.get('lowered'):
        return f"PASS (kept {r['heightBefore']}p{lost})"
    return f"PASS ({r['heightBefore']}p → {r['heightAfter']}p after {s(r['loweredAtMs'])} s{lost})"


def clearkey_rule(r):
    """A film under ClearKey: its picture moves and its sound is on."""
    if r.get('neverPlayed'):
        return f"didn't play ({r['neverPlayed']})"
    if still := stood_still(r):
        return still
    if not r.get('soundOn'):
        return 'no sound track on'
    return trouble(r) or (UNCOUNTED if uncounted(r) else None)


def clearkey(r):
    decoders = ', '.join(r[k] for k in ('videoDecoder', 'audioDecoder') if r.get(k))
    unheard = '; the sound has a key of its own, and nobody listened' if r.get('scenario') == 'clearkey-2' else ''
    return f"PASS ({decoders or 'the engine names no decoder'}{unheard})"


def cues_rule(r):
    """A seek to 80 % of a Matroska film whose index is at its end."""
    if not number(r.get('lengthMs')):
        return 'the film had no length'
    if (seek_resumes(r) or [None])[0] is None:
        return 'the seek never landed'
    if not r.get('playingAtEnd'):
        return 'no longer played at its end'
    return stood_still(r) or stalled(r) or trouble(r) or unread(r)


def cues(r):
    return f'PASS ({s(seek_resumes(r)[0])} s)'


def signs_rule(r):
    """Three minutes of many moving signs: nearly as many pictures as without them, no stall, no memory lost."""
    if not r.get('signsOn'):
        return "the signs weren't on"
    if not r.get('signsGone'):
        return "the signs didn't go when they were switched off"
    if r.get('picture') == 'position':
        return UNCOUNTED
    with_, without = number(r.get('fpsWithSigns')), number(r.get('fpsWithout'))
    if not with_ or not without:
        return 'no pictures counted'
    if with_ < without * SIGNS_SHARE:
        return f'{with_} pictures a second with the signs, {without} without'
    grown = number(r.get('growthMb'))
    if grown is not None and grown > SIGNS_GROWTH_MB:
        return f'{grown} MB more after three minutes, over {SIGNS_GROWTH_MB}'
    broken = stalled(r) or trouble(r)
    if broken is None and without < FILM_FPS * SIGNS_SHARE:
        return NotJudged(f'{without} pictures a second of {FILM_FPS} without the signs: the device was too slow')
    if broken is None and grown is None:
        return NotJudged('nobody read how much memory it took')
    return broken


def signs(r):
    return (f"PASS ({r['fpsWithSigns']} pictures a second with the signs, {r['fpsWithout']} without; "
            f"{r.get('droppedWithSigns')} dropped; {round(number(r.get('growthMb')) or 0):+d} MB)")


def pgs_rule(r):
    """Picture subtitles: listed, chosen, and on until the film ends."""
    if not r.get('listed'):
        return 'no subtitle track listed'
    if not r.get('chosen'):
        return "the track didn't come on"
    if not r.get('stayedOn'):
        return 'the track went off while the film played'
    if not r.get('playedToTheEnd'):
        return "didn't play to its end"
    return trouble(r)


def pgs(r):
    return f"PASS ({', '.join(r['listed'])})"


def by_rule(rule, passed):
    """The cell of a row that keeps [rule] or breaks it."""
    return lambda rows, target='macos', sc='': verdicts(rows, rule, passed)


# ---- Trigger rows (research B, 3.3)

PAUSED_WITHIN_MS = 5000
MOVING_WITHIN_MS = 8000
RECOVERY = ('error', 'check', 'wait', 'reopen', 'failover')
# The frozen row watches this long after the return, where a starved video or a silent stream shows (research B,
# finding 12; Task 14's audioStarved).
FROZEN_WATCH_MS = 100000
STARVED = ('videoStarved', 'audioStarved')

# Each trigger row's rule: away (paused when it left, still while away, playing again at the spot, nothing
# recovered), paused (the viewer's pause kept), call (as away, from the ring to the call's end), pip, frozen, outage
# (outage_rule), handover, suspend, minimize.
TRIGGER_RULES = {
    'trigger-home': 'away', 'trigger-recents': 'away', 'trigger-screen': 'away', 'trigger-standby': 'away',
    'trigger-tv-home': 'away', 'trigger-ios-background': 'away', 'trigger-home-paused': 'paused',
    'trigger-call': 'call', 'trigger-pip': 'pip', 'trigger-frozen': 'frozen', 'trigger-airplane': 'outage',
    'trigger-vm-unplug': 'outage', 'trigger-vm-blackhole': 'outage', 'trigger-vm-pause-drop': 'outage',
    'trigger-pip-home': 'pip', 'trigger-pip-drop': 'outage', 'trigger-handover': 'handover', 'trigger-vm-pause': 'suspend',
    'trigger-doze-standin': 'suspend', 'trigger-minimize': 'minimize',
}


def trigger_rule(r):
    """The first rule a trigger row breaks, or None when it keeps them all (research B, 3.3)."""
    kind = TRIGGER_RULES.get(r.get('scenario'), 'away')
    if kind == 'outage':
        return outage_rule(r)
    events = r.get('eventsAfterCut') or []
    off = r.get('spotOffMs')
    # A plain resume comes back where it left; a reopen on an HLS segment's first picture, or a file's keyframe.
    hls = r.get('media', 'hls') == 'hls'
    spot = SPOT_MS['hls'] if hls else SPOT_MS['file'] if kind == 'suspend' else 1500
    if kind == 'frozen':
        pid = r.get('pid') or {}
        if pid.get('before') is not None and pid.get('before') != pid.get('after'):
            return f"the process didn't survive ({pid.get('before')} became {pid.get('after')})"
    if kind in ('away', 'call', 'frozen'):
        paused = r.get('pausedAfterMs')
        if paused is None:
            return 'never paused while the phone rang' if kind == 'call' else 'never paused after leaving'
        if paused > PAUSED_WITHIN_MS:
            return f'paused {s(paused)} s after leaving, past {s(PAUSED_WITHIN_MS)} s'
        if r.get('picturesAway'):
            return f"{r['picturesAway']} pictures decoded while away"
        moving = r.get('movingAgainMs')
        if moving is None:
            return 'not moving again after the return'
        if moving > MOVING_WITHIN_MS:
            return f'moving again {s(moving)} s after the return, past {s(MOVING_WITHIN_MS)} s'
        if off is None or abs(off) > spot:
            return f'came back {s(off)} s from where it left'
        if kind == 'frozen':
            watched = number(r.get('afterReturnMs'))
            if watched is None or watched < FROZEN_WATCH_MS:
                return f'watched {s(watched)} s after the return, short of {s(FROZEN_WATCH_MS)} s'
            starved = [x for x in r.get('signs') or [] if x in STARVED]
            if starved:
                return f'{starved[0]} after the return'
    elif kind == 'paused':
        if r.get('finalState') != 'paused':
            return f"not paused at the end ({r.get('finalState', '?')})"
        # Where the paused player ended against where it was at the return: still there.
        held = r.get('endOffMs')
        if held is None or abs(held) > 1000:
            return f'the position moved {s(held)} s while paused'
    elif kind in ('pip', 'minimize'):
        if not r.get('picturesAway'):
            return 'the picture stood still ' + ('in PiP' if kind == 'pip' else 'while minimized')
        pinned = r.get('pinned')
        if kind == 'pip' and isinstance(pinned, list) and pinned:
            if True not in pinned:
                return 'never in PiP'
            if pinned[-1]:
                return 'still in PiP after the return'
    elif kind == 'handover':
        count = r.get('visibleStalls', r.get('stalls'))
        if count:
            return f'{count} stalls of 250 ms or more'
    elif kind == 'suspend':
        if r.get('movingAgainMs') is None:
            return 'not playing again after the return'
        if off is None or abs(off) > spot:
            return f'came back {s(off)} s from where it left'
        if events.count('reopen') > 1:
            return f"{events.count('reopen')} reopens after the return"
    # What may not follow the trigger: no recovery at all where playback only paused, nothing reopened where it
    # played on, and at most the one reopen (checked above) where the connection died under it.
    forbidden = (RECOVERY if kind in ('away', 'call', 'frozen', 'paused') else ('failover',) if kind == 'suspend'
                 else ('error', 'reopen', 'failover'))
    for e in forbidden:
        if e in events:
            return f'a {e} after the trigger'
    if r.get('startupViews'):
        return f"the start-up view was up for {s(r['startupViews'] * 250)} s"
    return None


def trigger(r):
    """A trigger row's cell: PASS with when it paused and moved again (an outage-like trigger's own cell), or **FAIL**
    with the first rule broken."""
    broken = trigger_rule(r)
    if broken is not None:
        return f'**FAIL**: {broken}'
    if TRIGGER_RULES.get(r.get('scenario')) == 'outage':
        return outage(r)
    parts = [f'{name} {s(r[key])} s' for name, key in (('paused', 'pausedAfterMs'), ('moving again', 'movingAgainMs'))
             if number(r.get(key)) is not None]
    return 'PASS' + (f" ({', '.join(parts)})" if parts else '')


def trigger_cell(rows, target='macos', sc=''):
    return verdicts(rows, trigger_rule, trigger)


# ---- The real-world smoke (research B, 3.4): recorded, never compared

def smoke(r):
    """A smoke source's cell: its start, seeks, audio switch, two minutes' stalls and reopens, height and memory; or
    why it failed (research B, 3.4)."""
    if r.get('verdict', 'played') != 'played':
        return r['verdict']
    parts = [f"start {s(r.get('startMs', r.get('ttffMs')))} s"]
    resumes = [v for v in seek_resumes(r) if number(v) is not None]
    if resumes:
        parts.append(f'seeks {s(min(resumes))}–{s(max(resumes))} s')
    sw = r.get('switch') if isinstance(r.get('switch'), dict) else {}
    on = switch_figure(sw)
    if on is not None:
        parts.append(f'audio {s(on)} s' + (', no rebuffer' if not sw.get('rebufferMs') else
                                           f", rebuffer {s(sw['rebufferMs'])} s"))
    else:
        tracks = sw.get('tracks', r.get('audioTracks'))
        if number(tracks) is not None and tracks < 2:
            parts.append(f'{tracks} audio track')
    events = r.get('events') or []
    reopens = sum(1 for e in events if (e.get('kind') if isinstance(e, dict) else e) == 'reopen')
    parts.append(f"{r.get('visibleStalls', 0)} stalls, {reopens} reopens")
    heights = r.get('heights')
    heights = [h for h in ((heights.get('seen') or []) if isinstance(heights, dict) else heights or [])
               if number(h) is not None]
    if heights:
        parts.append(f'{round(max(heights))}p')
    if number(r.get('maxRssMb')) is not None:
        parts.append(f"{r['maxRssMb']} MB")
    return '; '.join(parts)


# ---- Hosts (plan NP-05, B19): recorded, never compared

def film_host(r):
    """A host's cell: the first picture, the waits, the three jumps of 10 s, the one of 10 minutes and the one back, each
    with the seconds until it played there (- for one that never did), what recovery left out of the film, and whether that
    was lost. Of one that never played: after how long the viewer heard that."""
    if number(r.get('ttffMs')) is None:
        said = f", said after {s(r['saidMs'])} s" if number(r.get('saidMs')) is not None else ''
        return f"**no picture**: {r.get('why') or 'no reason given'}{said}"
    jumps = ' '.join('-' if number(v) is None else s(v) for v in r.get('jumpMs') or [])
    waits = f"{r.get('waits', 0)} stalls" + (f" {s(r['waitedMs'])} s" if r.get('waits') else '')
    reopens = len(r.get('reopens') or [])
    leapt = [f"{s(r['leaptMs'])} s left out"] if (number(r.get('leaptMs')) or 0) >= 1000 else []
    return '; '.join([f"start {s(r['ttffMs'])} s", waits] + ([f'jumps {jumps}'] if jumps else []) + leapt
                     + ([f'{reopens} reopens'] if reopens else [])
                     + (['**lost**'] if r.get('lost') else []))


# ---- The main table

ROWS = [
    ('First open after launch (s)', 'warmup', start_cell),
    ('Start, MP4 at 8 Mbit/s (s)', 'start-mp4-8M', start_cell),
    ('Start, MKV at 8 Mbit/s (s)', 'start-mkv-8M', start_cell),
    ('Start, HLS at 8 Mbit/s, from motion (s)', 'start-hls-8M', start_cell),
    ('Start, MP4 at 30 Mbit/s (s)', 'start-mp4-30M', start_cell),
    ("Start's app part / libVLC part (ms)", 'start-mp4-30M', parts),
    ('Live TS start (s)', 'live-ts-start', start_cell),
    ('Live HLS, behind real time at first frame (s)', 'live-hls-start',
     lambda rows, t, sc: spread([r.get('behindRealTimeMs') for r in rows], 's', noisy(t, sc, 'behind'))),
    ('Resume at 3 min, MP4 at 8 Mbit/s (s)', 'resume-mp4-8M', start_cell),
    ('Resume at 3 min, HLS at 8 Mbit/s (s)', 'resume-hls-8M', start_cell),
    ('Resume of an MP4 whose host has no Range, from its start (s)', 'resume-norange-mp4', from_start_cell),
    ('Seeks ±10/60 s, MP4 at 30 Mbit/s (s)', 'seeks-mp4-30M', seeks),
    ('Seeks ±10/60 s, MP4 at 8 Mbit/s (s)', 'seeks-mp4-8M', seeks),
    ('Seeks, HLS at 8 Mbit/s (s)', 'seeks-hls-8M', seeks),
    ('Seeks ±10/60 s, HLS at 30 Mbit/s (s)', 'seeks-hls-30M', seeks),
    ('17-seek storm, MP4 at 30 Mbit/s: last resume / stalled (s)', 'storm-mp4-30M',
     lambda rows, t, sc: f"{spread([r.get('finalResumeMs') for r in rows], 's', noisy(t, sc, 'stormResume'))} / "
                         f"{spread([visible_stalls(r)[1] for r in rows], 's', noisy(t, sc, 'stalledTime'))}"),
    ('17-seek storm, MP4 at 8 Mbit/s: last resume / stalled (s)', 'storm-mp4-8M',
     lambda rows, t, sc: f"{spread([r.get('finalResumeMs') for r in rows], 's', noisy(t, sc, 'stormResume'))} / "
                         f"{spread([visible_stalls(r)[1] for r in rows], 's', noisy(t, sc, 'stalledTime'))}"),
    ('Weak 3.5 Mbit/s HLS: stalls, height', 'weak-hls-3500',
     lambda rows, t, sc: f"{stall_text(rows)}; {spread([r.get('height') for r in rows], 'n')}p"),
    ('Collapse 30→3→30 Mbit/s HLS: stalls', 'collapse-hls', lambda rows, t, sc: stall_text(rows)),
    ('20 s drop, MP4', 'drop20-mp4', outage_cell),
    ('20 s stall, HLS', 'stall20-hls', outage_cell),
    ('20 s drop, HLS', 'drop20-hls', outage_cell),
    ('60 s drop, MP4', 'drop60-mp4', outage_cell),
    ('60 s drop, HLS', 'drop60-hls', outage_cell),
    ('2-minute outage, HLS', 'outage120-hls', outage_cell),
    ('Offline 2 minutes, HLS (Android phone)', 'offline-120', outage_cell),
    ('403 on source A, HLS: fails over to B', 'gone403-2src', outage_cell),
    ('503 with Retry-After: 4 for 55 s, HLS', 'busy503-ra', outage_cell),
    ('Host A down 2 minutes while B answers, HLS: fails over', 'hostdown-2src', outage_cell),
    ('20 s drop, live HLS', 'live-drop20', outage_cell),
    ('Audio switch, MKV: track on / rebuffer (s)', 'switch-audio-mkv', switches),
    ('Audio switch, HLS: track on / rebuffer (s)', 'switch-audio-hls', switches),
    ('Subtitle switch, MKV: track on / rebuffer (s)', 'switch-subs-mkv', switches),
    ('Memory, 60 s of MP4 at 30 Mbit/s in a fresh process: growth (MB)', 'memory-mp4-30M', memory),
    ('Memory, 60 s of the 4K-class file in a fresh process: growth (MB)', 'memory-4k', memory),
    ('One film opened and left ten times: memory after the second and the tenth', 'open-close-10', open_close),
    ('4K from a host at 8 Mbit/s a connection: stalls after the start; reads at once', 'connrate-4k',
     lambda rows, t, sc: connrate_cell(rows)),
    ('Loader burst on the TV: longest UI pause (ms)', 'loader-burst-ui',
     lambda rows, t, sc: spread([r.get('uiPauseMs') for r in rows], 'n')),
    ('Live HLS on a jittery link: stalls; behind (s)', 'live-hls-jitter',
     lambda rows, t, sc: f"{stall_text(rows)}; {spread([r.get('behindRealTimeMs') for r in rows])}"),
    ('Live seek back 30 s in a 2-min window: landed off (s)', 'live-hls-seek',
     lambda rows, t, sc: spread([r.get('landedOffMs') for r in rows])),
    ('Live pause 15 s: behind live before / after (s)', 'live-hls-pause',
     lambda rows, t, sc: f"{spread([r.get('behindBeforeMs') for r in rows])} / "
                         f"{spread([r.get('behindAfterMs') for r in rows])}"),
    ('A 3-minute pause, then play: moving again (s)', 'pause-180',
     lambda rows, t, sc: spread([pause_resume(r) for r in rows], 's', True)
     + ('; **a false end**' if any(r.get('endedOrError') for r in rows) else '; no false end')),
    ('A film played to its end: the ended card; what followed', 'end-mp4', each(ended_film)),
    ('Leaving during an HLS stall (s; longest UI pause, ms)', 'leave-during-stall-hls',
     lambda rows, t, sc: f"{spread([r.get('leaveMs') for r in rows])}; "
                         f"{spread([r.get('leaveBlockMs') for r in rows], 'ms', noisy(t, sc, 'uiPause'))} ms"),
    ('A Quality pick during an HLS stall: longest UI pause (ms)', 'pick-during-stall',
     lambda rows, t, sc: f"{spread([r.get('pickBlockMs') for r in rows], 'ms', noisy(t, sc, 'uiPause'))} ms"),
    ('Live HLS ladder 1080/720/480: Auto at the top; a 720p pick', 'live-hls-ladder', ladder_cell),
    ('Live DASH ladder 1080/720/480: Auto at the top; a 720p pick', 'live-dash-ladder', ladder_cell),
    ('DASH on demand 1080/720/480: Auto at the top; a 720p pick', 'dash-ladder', ladder_cell),
    ('Real torrent, Sintel, 1080p label: start (s); settings; write; peers', 'torrent-sintel', each(torrent)),
    ('The same in a new session: no write', 'torrent-sintel-again', each(torrent)),
    ('Sintel, 720p label', 'torrent-sintel-720p', each(torrent)),
    ('New engine: 25 s back over what just played: under 0.5 s, nothing fetched again', 'back-seek-2s',
     by_rule(back_seek_row_rule, back_seek_row)),
    ('The same with a long distance between key frames, 10 s: under 0.75 s', 'back-seek',
     by_rule(back_seek_row_rule, back_seek_row)),
    ('New engine: 3 minutes at 20 Mbit/s: what it holds against its budget', 'budget-20m',
     by_rule(budget_rule, budget)),
    ('New engine: live ladder on a link that gets too slow: steps down in time', 'live-hls-throttle',
     by_rule(throttle_rule, throttled)),
    ('New engine: a 4K film in automatic quality: 1080p where the device is too slow', 'uhd-film',
     by_rule(uhd_rule, uhd)),
    ('New engine: ClearKey, one key for picture and sound', 'clearkey-1', by_rule(clearkey_rule, clearkey)),
    ('New engine: ClearKey, a key for each', 'clearkey-2', by_rule(clearkey_rule, clearkey)),
    ('New engine: seek to 80 % of an MKV with its index at the end', 'mkv-cues-end', by_rule(cues_rule, cues)),
    ('New engine: 3 minutes of many moving signs (ASS)', 'ass-heavy', by_rule(signs_rule, signs)),
    ('New engine: picture subtitles (PGS): listed, chosen, on to the end', 'pgs', by_rule(pgs_rule, pgs)),
    ('New engine: "Next" to the picture, from a site that takes 10 s', 'next-ready', by_rule(next_rule, next_ready)),
    ('New engine: a source that comes too slowly for its film: on in the other one', 'slow-2src',
     by_rule(slow_source_rule, slow_source)),
    ('P2: no Range, an MP4 with seeks: goes to what is held, says no to the rest', 'norange-mp4', whole_cell),
    ('P2: one connection per client: played to the end', 'onecon-mp4', hostile_cell),
    ('P2: a changing ETag (412 on If-Match): played to the end', 'etagflip-mp4', hostile_cell),
    ('P2: chunked answers ignoring Range: goes to what is held, says no to the rest', 'chunked-mp4', whole_cell),
    ('P2: 503s on 20 % of HLS segments: played to the end', 'burst503-hls', hostile_cell),
    ('HLS with one part of the video gone for good (404): played to the end', 'lostpart-hls', hostile_cell),
    ('P2: Cookie, Origin, a server cookie and a redirect, HLS', 'header-cookie-hls', header_cell),
    ('P2: Cookie and Origin, DASH', 'header-dash', header_cell),
    ('P2: a playlist at a .php address, served text/plain', 'php-playlist', header_cell),
    ('P2: an Authorization on every request, HLS', 'login-hls', header_cell),
    ('P2: a TLS 1.3-only host', 'tls13-only', tls_cell),
    ('P2: 127.0.0.1:8090 held by another app before the first torrent', 'torrent-8090-taken', torrent_port_cell),
    ('Proxy: live HLS that wants four headers exactly', 'proxy-headers-hls', proxy_cell),
    ('Proxy: DASH with the same headers, a jump to 80 %', 'proxy-headers-dash', proxy_cell),
    ('Proxy: HLS at a host that only DNS over HTTPS finds', 'proxy-doh-hls', proxy_cell),
    ("Proxy: HLS through an extension's interceptor, then 4K", 'proxy-interceptor-hls', proxy_cell),
    ('The same over TLS', 'proxy-interceptor-hls-tls', proxy_cell),
    ("An extension's own requests follow DNS over HTTPS", 'engine-dns', proxy_cell),
    ('A playlist that an extension wrote follows DNS over HTTPS', 'inline-dns', proxy_cell),
    ('P2: the loader helper killed mid-play (desktop)', 'loader-killed', outage_cell),
]


def cell(rows, target, sc, f):
    """A cell from a row's readings: not run, skipped, FAILED, or the formatter's text over the readings that ran
    (and how many failed)."""
    if not rows:
        return 'not run'
    ran = [r for r in rows if not r.get('failed') and not r.get('skipped')]
    if not ran:
        why = next((r['failed'] for r in rows if isinstance(r.get('failed'), str)), None)
        if any(r.get('failed') for r in rows):
            return f'FAILED: {why}' if why else 'FAILED'
        return f"skipped: {rows[0]['skipped']}"
    try:
        text = f(ran, target, sc)
    except (KeyError, TypeError, ValueError, statistics.StatisticsError):
        text = '?'
    failed = sum(1 for r in rows if r.get('failed'))
    return text + (f' ({failed} FAILED)' if failed else '')


def header(col):
    """The column's tree, dates, engine, load on the Mac, the device's clock against the Mac's, the rows left out and
    the package device tests."""
    parts = []
    trees = sorted({f"{h.get('tree', '?')}{' (dirty)' if h.get('dirty') else ''}" for h in col.headers})
    parts.append('tree ' + (', '.join(trees) if trees else 'unknown'))
    started = sorted(h['startedMs'] for h in col.headers if number(h.get('startedMs')) is not None)
    if started:
        def day(ms):
            return time.strftime('%Y-%m-%d %H:%M', time.localtime(ms / 1000))
        parts.append(day(started[0]) + (f' to {day(started[-1])}' if len(started) > 1 else ''))
    parts.append(f'engine {col.engine}'
                 + (f", against {col.against}'s baseline" if col.against and col.against != col.engine else ''))
    parts.append(f'{len(col.logs)} logs')
    loads = [x for log in col.logs for x in host_samples(log)]
    load1 = [float(x[2]) for x in loads if x[0] == 'load' and len(x) >= 6]
    other = [float(x[5]) for x in loads if x[0] == 'load' and len(x) >= 6]
    if load1:
        parts.append(f'load {statistics.median(load1):.1f} median, {max(load1):.1f} max; '
                     f'other work at most {max(other) / 100:.1f} cores')
    offsets = [r['serverOffsetMs'] for rows in col.readings.values() for r in rows
               if number(r.get('serverOffsetMs')) is not None]
    clocks = [float(x[2]) for x in loads if x[0] == 'clock' and len(x) >= 3]
    if offsets:
        parts.append(f'device clock {-statistics.median(offsets):+.0f} ms against the Mac')
    elif clocks:
        parts.append(f'device clock {clocks[-1]:+.0f} ms against the Mac')
    if col.voided:
        parts.append('left out: ' + '; '.join(f'{sc} ({why})' for sc, why in col.voided))
    if col.cut:
        parts.append('cut short: ' + '; '.join(
            f"{name} ({n} row{'' if n == 1 else 's'} did not complete{f'; adb restarted {k}×' if k else ''})"
            for name, n, k in col.cut))
    if col.packages:
        failed = [p.get('test', p.get('log')) for p in col.packages if p.get('exit') != 0]
        parts.append(f'package tests {len(col.packages) - len(failed)}/{len(col.packages)} passed'
                     + (f" (failed: {', '.join(failed)})" if failed else ''))
    return f"**{col.name}**: " + '; '.join(parts)


def table(cols):
    for col in cols:
        print(header(col))
    print()
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for label, sc, f in ROWS:
        print(f'| {label} | ' + ' | '.join(cell(c.readings.get(sc, []), c.target, sc, f) for c in cols) + ' |')


def named_table(title, prefix, cols, f, extra=()):
    names = [sc for sc in dict.fromkeys(sc for c in cols for sc in c.readings if sc.startswith(prefix))] + [
        sc for sc in extra if any(sc in c.readings for c in cols)]
    if not names:
        return
    print(f'\n### {title}\n')
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for sc in names:
        host = next((r.get('host') for c in cols for r in c.readings.get(sc, []) if r.get('host')), None)
        label = sc + (f' ({host})' if host else '')
        g = each(torrent) if sc.startswith('torrent-') else f
        print(f'| {label} | ' + ' | '.join(cell(c.readings.get(sc, []), c.target, sc, g) for c in cols) + ' |')


# ---- The spec's own targets, apart from the regression check (Goals and targets; 7.2)

def switch_ok(stands_ms):
    def check(rows):
        on = statistics.median([max((switch_figure(x) or 0) for x in r['switches']) for r in rows])
        off = statistics.median([max((number(x.get('rebufferMs')) or 0) for x in r['switches']) for r in rows])
        return on <= 1400 and off <= stands_ms, f'{s(on)} s, rebuffer {s(off)} s'
    return check


def at_most(key, limit, unit='s'):
    def check(rows):
        values = [r[key] for r in rows if number(r.get(key)) is not None]
        if not values:
            return None, '—'
        m = statistics.median(values)
        return m <= limit, (f'{s(m)} s' if unit == 's' else f'{round(m)} ms' if unit == 'ms' else f'{round(m)}')
    return check


def weak_ok(rows):
    counts = [visible_stalls(r)[0] if visible_stalls(r)[0] is not None else r.get('stalls90', r.get('stalls'))
              for r in rows]
    m = statistics.median([c for c in counts if number(c) is not None])
    return m <= 1, f'{m:g} stalls'


def hls_seek_ok(rows):
    """Never lost, and landed within a segment (6 s here) of the target: from the native reports where measured."""
    steps = [x for r in rows for x in r.get('seeks') or []]
    lost = sum(1 for x in steps if x.get('nativeResumeMs', x.get('resumeMs')) is None)
    offs = [abs(x.get('nativeLandedOffMs', x.get('landedOffMs'))) for x in steps
            if number(x.get('nativeLandedOffMs', x.get('landedOffMs'))) is not None]
    worst = max(offs) if offs else 0
    return lost == 0 and worst <= SPOT_MS['hls'], f"{lost} lost, landed up to {s(worst)} s off"


def pause_ok(rows):
    values = [pause_resume(r) for r in rows if pause_resume(r) is not None]
    m = statistics.median(values)
    false_end = any(r.get('endedOrError') for r in rows)
    return m <= 300 and not false_end, f"{s(m)} s{', a false end' if false_end else ''}"


def memory_ok(target):
    def check(rows):
        g, ring = median_of(growth(r) for r in rows), median_of(plan(r).get('ringMb') for r in rows)
        if g is None or ring is None:
            return None, '—'
        window = median_of(ram_window(r) for r in rows)
        allowed = ring + (window or 0) + OVERHEAD_MB.get(target, 0)
        held = f'{round(ring)} MB ring' + (f' + {round(window)} MB RAM window' if window is not None else '')
        return g <= allowed, f'+{round(g)} MB on a {held}'
    return check


def first_open_ok(rows):
    # The first launch after a build times Windows' debug plugin cache (research A, 6.5): the later launches count.
    later = rows[1:] or rows
    m = statistics.median([r['engineMs'] for r in later if number(r.get('engineMs')) is not None])
    return m <= 1000, f"{s(m)} s{'' if rows[1:] else ' (the first launch after a build only)'}"


ALL = TARGETS
# Another subtitle or sound where libmpv plays on Windows and Linux (the program lead, 25 December 2026). mpv lets go of
# all it has loaded when a track is picked, and reads on from the film's place: the new track is there at once, and the
# film stands for 0.1 to 0.5 s (measured on Windows 11 and Ubuntu 26.04, 24 and 25 December). In HLS the pick back loaded
# 47 MB again. "No rebuffer" needs a patch of mpv, which is on the list for 3.1. More than a second is an mpv that got worse.
MPV_WINDOW = ('windows', 'linux')
NOT_MPV_WINDOW = tuple(t for t in TARGETS if t not in MPV_WINDOW)
# (label, scenario, check(rows) -> (passed or None, text), targets, a start-up target).
SPEC = [
    ("A file at 8 Mbit/s: libVLC's part ≤ 1.6 s", 'start-mp4-8M', at_most('engineMs', 1600), ALL, True),
    ('Live TS start ≤ 2.0 s', 'live-ts-start', at_most('ttffMs', 2000), ALL, True),
    ('Windows: the first open ≤ 1 s', 'warmup', first_open_ok, ('windows',), True),
    ('Live HLS ≤ 16 s behind real time', 'live-hls-start', at_most('behindRealTimeMs', 16000), ALL, False),
    ('Weak 3.5 Mbit/s HLS: ≤ 1 stall', 'weak-hls-3500', weak_ok, ALL, False),
    ('A 30 → 3 → 30 Mbit/s collapse: ≤ 1 stall', 'collapse-hls', weak_ok, ALL, False),
    ('HLS seeks at 8 Mbit/s: never lost, landing within a segment', 'seeks-hls-8M', hls_seek_ok, ALL, False),
    ('HLS seeks at 30 Mbit/s: never lost, landing within a segment', 'seeks-hls-30M', hls_seek_ok, ALL, False),
    ('Audio switch, MKV: ≤ 1.4 s, no rebuffer', 'switch-audio-mkv', switch_ok(0), NOT_MPV_WINDOW, False),
    ('Audio switch, MKV: ≤ 1.4 s, the film stands ≤ 1 s', 'switch-audio-mkv', switch_ok(1000), MPV_WINDOW, False),
    ('Audio switch, HLS: ≤ 1.4 s, no rebuffer', 'switch-audio-hls', switch_ok(0), NOT_MPV_WINDOW, False),
    ('Audio switch, HLS: ≤ 1.4 s, the film stands ≤ 1 s', 'switch-audio-hls', switch_ok(1000), MPV_WINDOW, False),
    ('Subtitle switch, MKV: ≤ 1.4 s, no rebuffer', 'switch-subs-mkv', switch_ok(0), NOT_MPV_WINDOW, False),
    ('Subtitle switch, MKV: ≤ 1.4 s, the film stands ≤ 1 s', 'switch-subs-mkv', switch_ok(1000), MPV_WINDOW, False),
    ('Leaving a stall: the longest UI pause < 100 ms', 'leave-during-stall-hls', at_most('leaveBlockMs', 99, 'ms'),
     DESKTOP + ('ios',), False),
    ('A Quality pick during a stall: the longest UI pause < 100 ms', 'pick-during-stall',
     at_most('pickBlockMs', 99, 'ms'), DESKTOP + ('ios',), False),
    ('A 3-minute pause, then play: ≤ 0.3 s, no false end', 'pause-180', pause_ok, ALL, False),
]


def app_part(col):
    """The spec's app part (1.8): the push to the first media request at the server, for the start rows (warm) and
    the warm-up (cold), from NAME-server.csv and each row's serverOffsetMs."""
    warm, cold = [], []
    for log in col.logs:
        first = {}
        path = beside(log, 'server.csv')
        if not os.path.exists(path):
            continue
        with open(path, errors='replace') as f:
            for line in f:
                p = line.split(',')
                if p[0] == 'R' and len(p) >= 6 and p[3] == 'GET' and p[5] != 'bytes=0-1023':
                    m = re.search(r'qoe=([^&,\s]+)', p[4])
                    if m and m.group(1) not in first:
                        first[m.group(1)] = float(p[1])
        rows, _ = read_log(log)
        for sc, r in rows.items():
            at = first.get(r.get('tag'))
            if at is None or number(r.get('serverOffsetMs')) is None or number(r.get('pushEpochMs')) is None:
                continue
            ms = at - (r['pushEpochMs'] + r['serverOffsetMs'])
            if sc == 'warmup':
                cold.append(ms)
            elif sc in FILE_STARTS | HLS_STARTS:
                warm.append(ms)
    return warm, cold


def spec_targets(cols):
    print('\n### The spec\'s targets\n')
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for label, sc, check, where, startup in SPEC:
        cells = []
        for c in cols:
            rows = [r for r in c.readings.get(sc, []) if not r.get('failed') and not r.get('skipped')]
            if c.target not in where or not rows:
                cells.append('—')
                continue
            try:
                passed, text = check(rows)
            except (KeyError, TypeError, ValueError, statistics.StatisticsError):
                cells.append('?')
                continue
            if passed is None:
                cells.append(text)
            elif startup and c.target in OWN_BASELINE:
                cells.append(f'{text} (debug: its own baseline)')
            else:
                cells.append(f"{'met' if passed else '**missed**'}: {text}")
        print(f'| {label} | ' + ' | '.join(cells) + ' |')
    cells = []
    for c in cols:
        rows = c.readings
        texts = []
        for sc in sorted(MEMORY_ROWS):
            ran = [r for r in rows.get(sc, []) if not r.get('failed') and not r.get('skipped')]
            if ran:
                passed, text = memory_ok(c.target)(ran)
                if passed is not None:
                    texts.append(f"{sc}: {'met' if passed else '**missed**'}, {text}")
        cells.append('; '.join(texts) or '—')
    print("| Memory rows: growth within the plan's ring and the target's overhead | " + ' | '.join(cells) + ' |')
    cells = []
    for c in cols:
        warm, cold = app_part(c)
        if not warm and not cold:
            cells.append('—')
            continue
        profile = any(h.get('profile') for h in c.headers)
        text = f"warm {spread(warm, 'ms')} ms, cold {spread(cold, 'ms')} ms"
        if c.target in DESKTOP and profile:
            ok = (not warm or statistics.median(warm) <= 50) and (not cold or statistics.median(cold) <= 100)
            text = f"{'met' if ok else '**missed**'}: {text}"
        elif c.target == 'androidtv' and warm:
            text = f"{'met' if statistics.median(warm) <= 350 else '**missed**'}: {text}"
        else:
            text += ' (no target: debug build)' if c.target in DESKTOP else ''
        cells.append(text)
    print("| The app's part, push to the first media request: ≤ 50 ms warm, ≤ 100 ms cold (desktop profile), "
          "≤ 0.35 s (the TV) | " + ' | '.join(cells) + ' |')


# ---- P2 Part 1's targets (spec, Goals and targets), judged whether or not the row went through the loader, so the
# "before" on today's app reads as missed.

def no_reopen(frozen_ms=None):
    def check(rows):
        passed, texts = True, []
        for r in rows:
            reopens = len(r.get('reopens') or [])
            frozen = number(r.get('pictureFrozenMs'))
            if reopens:
                passed = False
                texts.append(f'reopened {times(reopens)}')
            elif frozen_ms is not None and (frozen is None or frozen > frozen_ms):
                passed = False
                texts.append(f'frozen {s(frozen)} s')
            else:
                texts.append(f'frozen {s(frozen)} s')
        return passed, '; '.join(dict.fromkeys(texts))
    return check


def rule_ok(rule):
    def check(rows):
        broken = [rule(r) for r in rows]
        fails = [b for b in broken if b is not None]
        return not fails, (fails[0] if fails else f'kept ×{len(rows)}' if len(rows) > 1 else 'kept')
    return check


P2_TARGETS = [
    ('A 20 s drop on a file: no reopen, frozen ≤ 1 s', 'drop20-mp4', no_reopen(1500)),
    ('A 20 s drop on HLS: no reopen', 'drop20-hls', no_reopen()),
    ('A 60 s drop on HLS: no reopen', 'drop60-hls', no_reopen()),
    ('503 bursts with Retry-After: no reopen', 'busy503-ra', no_reopen()),
    ('No Range: goes to what is held, says no to the rest', 'norange-mp4', rule_ok(whole_rule)),
    ('One connection per client: played to the end', 'onecon-mp4', rule_ok(hostile_rule)),
    ('A changing ETag: played to the end', 'etagflip-mp4', rule_ok(hostile_rule)),
    ('Chunked answers: goes to what is held, says no to the rest', 'chunked-mp4', rule_ok(whole_rule)),
    ('5xx bursts on segments: played to the end', 'burst503-hls', rule_ok(hostile_rule)),
    ('One part gone for good: played to the end', 'lostpart-hls', rule_ok(hostile_rule)),
    ('Cookie and Origin on every request, HLS', 'header-cookie-hls', rule_ok(header_rule)),
    ('Cookie and Origin on every request, DASH', 'header-dash', rule_ok(header_rule)),
    ('A playlist at a .php address', 'php-playlist', rule_ok(header_rule)),
    ('An Authorization on every request, HLS', 'login-hls', rule_ok(header_rule)),
    ('A TLS 1.3-only host', 'tls13-only', rule_ok(tls_rule)),
    ('127.0.0.1:8090 held by another app', 'torrent-8090-taken', rule_ok(torrent_port_rule)),
]


def p2_targets(cols):
    print('\n### P2 targets (Part 1)\n')
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for label, sc, check in P2_TARGETS:
        cells = []
        for c in cols:
            rows = [r for r in c.readings.get(sc, []) if not r.get('failed') and not r.get('skipped')]
            if not rows:
                skipped = next((r['skipped'] for r in c.readings.get(sc, []) if r.get('skipped')), None)
                cells.append(f'skipped: {skipped}' if skipped else '—')
                continue
            passed, text = check(rows)
            cells.append(f"{'met' if passed else '**missed**'}: {text}")
        print(f'| {label} | ' + ' | '.join(cells) + ' |')


# ---- P2 Part 2's targets (Task 9): each check is (rows, target, the baseline's row or None) -> (verdict, text), the
# verdict None when it can't be judged without a baseline.

EMULATORS = ('android', 'androidtv')


def steps_text(runs):
    """Each step's median over the runs, as the table prints it."""
    names = []
    for steps in runs:
        names += [k for k in steps if k not in names]
    parts = []
    for k in names:
        got = [steps[k] for steps in runs if steps.get(k) is not None]
        parts.append(f'{k} {s(statistics.median(got))} s' if got else f'{k} never resumed')
    return ', '.join(parts)


def steps_rule(rows, steps_of, limit_ms):
    """Each step on its own (P2 Part 2 review, C1 and I1): per run the slower step, across runs their median; a step
    that never resumed misses. None when no run took the steps."""
    runs = [st for st in (steps_of(r) for r in rows) if st]
    if not runs:
        return None, 'not measured', None
    text = steps_text(runs)
    if any(v is None for st in runs for v in st.values()):
        return False, f'a step never resumed: {text}', None
    med = statistics.median(max(st.values()) for st in runs)
    return med <= limit_ms, text, med


def back_seek_rule(rows, target, base):
    """The back seeks (the -60 s step and the dwell step) each resume within 1 s on macOS, iOS, Windows and Ubuntu,
    3 s on the emulators."""
    limit = 3000 if target in EMULATORS else 1000
    verdict, text, _ = steps_rule(rows, back_seek_steps, limit)
    return verdict, text if verdict is None else f'{text} (limit {s(limit)} s)'


def hls30_seek_rule(rows, target, base):
    """seeks-hls-30M's seeks onto fetched segments (+10 s, -60 s) each resume within 1 s on the desktops and iOS; on
    the emulators no slower than the v2 baseline's same steps."""
    if target not in EMULATORS:
        verdict, text, _ = steps_rule(rows, fetched_seek_steps, 1000)
        return verdict, text if verdict is None else f'{text} (limit 1.0 s)'
    verdict, text, med = steps_rule(rows, fetched_seek_steps, float('inf'))
    if med is None:
        return verdict, text
    was = ((base or {}).get('fetchedSeekResume') or {}).get('median')
    if was is None:
        return None, f'{text}; no baseline of these steps'
    limit = max(200, 0.1 * was, ALLOWANCES.get(target, {}).get('seekResume', 0))
    return med - was <= limit, f'{text}: {s(med)} s against {s(was)} s (limit +{s(limit)} s)'


def refetched_rule(rows, target, base):
    """No run fetches more than 1 MB again (P2 Part 2 review, M12: one run that did is a miss)."""
    got = [r['refetchedMb'] for r in rows if number(r.get('refetchedMb')) is not None]
    if not got:
        return None, 'no server log'
    worst = max(got)
    return worst <= 1, f'{worst:.2f} MB fetched again' + (f' (the worst of {len(got)})' if len(got) > 1 else '')


def media_of(r):
    """What a row opened: the QoE log's buffer event says it (the suite's own plan doesn't)."""
    return (r.get('buffer') or {}).get('media') or plan(r).get('media')


def ring_rule(rows, target, base):
    """libVLC's read-ahead ring is 16 MiB for a file the loader serves (spec 11): the plan each run opened with."""
    served = [r for r in rows if r.get('loader') is True and media_of(r) == 'httpFile']
    if not served:
        return None, 'no file through the loader'
    rings = sorted({plan(r).get('ringMb') for r in served}, key=lambda v: (v is None, v))
    text = ', '.join('no ring' if v is None else f'{v} MiB' for v in rings)
    return rings == [16], f'ring {text}'


# The longest wait, until the next picture, at the first film from a host that limits each connection (NP-09, gap 1).
CONNRATE_WAIT_MS = 12000


def connrate_rule(rows, target, base):
    """The 4K film from a host that limits each connection to 8 Mbit/s: while the player finds out about the host it may
    stop once, for CONNRATE_WAIT_MS at most until the next picture. Opened again, it plays with no stall after its
    start, over several connections from its first second."""
    stalls = [r.get('visibleStallsAfterStart') for r in rows]
    if any(number(x) is None for x in stalls):
        return None, 'not measured'
    most = max(int(number(r.get('maxConcurrent')) or 0) for r in rows)
    worst = max(stalls)
    longest = max(number(r.get('stalledAfterStartMs')) or 0 for r in rows)
    text = (f"{worst} visible stall{'' if worst == 1 else 's'} after the start ({s(longest)} s); "
            f"at most {most} read{'' if most == 1 else 's'} at once")
    if worst > 1 or longest > CONNRATE_WAIT_MS:
        return False, text
    if any(number(r.get('againStalls')) is None or number(r.get('againConcurrent')) is None for r in rows):
        return None, text + '; not opened again'
    again = max(r['againStalls'] for r in rows)
    fewest = min(r['againConcurrent'] for r in rows)
    return again == 0 and fewest > 1, (f"{text}; opened again: {again} stall{'' if again == 1 else 's'}, "
                                       f"{fewest} read{'' if fewest == 1 else 's'} at once in its first second")


def burst_ui_rule(rows, target, base):
    """The TV's event loop never stops 100 ms or more through a loader burst."""
    got = [r['uiPauseMs'] for r in rows if number(r.get('uiPauseMs')) is not None]
    if not got:
        return None, 'not measured'
    worst = max(got)
    return worst < 100, f'longest pause {round(worst)} ms'


def memory_part2_rule(rows, target, base):
    """memory-4k grows 300 MB less than the v2 baseline on macOS, 150 MB less on iOS, and no more elsewhere."""
    got = [g for g in (growth(r) for r in rows) if number(g) is not None]
    if not got:
        return None, 'not measured'
    med = statistics.median(got)
    was = ((base or {}).get('growth') or {}).get('median')
    if was is None:
        return None, f'{round(med)} MB; no baseline'
    drop = {'macos': 300, 'ios': 150}.get(target)
    if drop is not None:
        return med <= was - drop, f'{round(med)} MB against {round(was)} MB (limit {round(was - drop)} MB)'
    limit = max(0.1 * was, ALLOWANCES.get(target, {}).get('memory', 0))
    return med - was <= limit, f'{round(med)} MB against {round(was)} MB (limit +{round(limit)} MB)'


P2_PART2_TARGETS = [
    ('Back seeks, MP4 at 8 Mbit/s: resumed within 1 s (3 s on the emulators)', 'seeks-mp4-8M', back_seek_rule),
    ('Back seeks, MP4 at 30 Mbit/s: resumed within 1 s (3 s on the emulators)', 'seeks-mp4-30M', back_seek_rule),
    ('Seeks, HLS at 30 Mbit/s: within 1 s (no worse on the emulators)', 'seeks-hls-30M', hls30_seek_rule),
    ('Seeks, MP4 at 8 Mbit/s: ≤ 1 MB fetched again', 'seeks-mp4-8M', refetched_rule),
    ('Seeks, MP4 at 30 Mbit/s: ≤ 1 MB fetched again', 'seeks-mp4-30M', refetched_rule),
    ('Seeks, HLS at 8 Mbit/s: ≤ 1 MB fetched again', 'seeks-hls-8M', refetched_rule),
    ('Seeks, HLS at 30 Mbit/s: ≤ 1 MB fetched again', 'seeks-hls-30M', refetched_rule),
    ('Storm, MP4 at 30 Mbit/s: ≤ 1 MB fetched again', 'storm-mp4-30M', refetched_rule),
    ('Storm, MP4 at 8 Mbit/s: ≤ 1 MB fetched again', 'storm-mp4-8M', refetched_rule),
    ('4K from a host at 8 Mbit/s a connection: at most one stall after the start, of 12 s at most; none when it is '
     'opened again, read over several connections from its first second', 'connrate-4k', connrate_rule),
    ('The TV through a loader burst: no pause of 100 ms', 'loader-burst-ui', burst_ui_rule),
    ('4K memory: 300 MB less on macOS, 150 on iOS, no more elsewhere', 'memory-4k', memory_part2_rule),
    ('A reopen (the 3-minute resume) served from the store: ≤ 1 MB fetched again', 'resume-mp4-8M', refetched_rule),
    ('An audio switch back, HLS, served from the store: ≤ 1 MB fetched again', 'switch-audio-hls', refetched_rule),
    ("libVLC's ring for a file the loader serves: 16 MiB", 'memory-4k', ring_rule),
]


def p2_part2_targets(cols, baselines):
    """Part 2's targets per target, against BASELINES (as load_baselines reads them, or None) where a target is
    relative."""
    print('\n### P2 targets (Part 2)\n')
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for label, sc, check in P2_PART2_TARGETS:
        cells = []
        for c in cols:
            readings = c.readings.get(sc, [])
            rows = [r for r in readings if not r.get('failed') and not r.get('skipped')]
            failed = sum(1 for r in readings if r.get('failed'))
            if failed:
                # A run that failed is a target missed, never a row not run (review M1).
                ran = failed + len(rows)
                cells.append(f"**missed**: {failed} of {ran} run{'' if ran == 1 else 's'} failed")
                continue
            if not rows:
                skipped = next((r['skipped'] for r in readings if r.get('skipped')), None)
                cells.append(f'skipped: {skipped}' if skipped else '—')
                continue
            base = block(baselines, c.against or c.engine).get('targets', {}).get(c.target or c.name, {}).get(sc)
            verdict, text = check(rows, c.target or c.name, base)
            cells.append(f"{'met' if verdict else 'not judged' if verdict is None else '**missed**'}: {text}")
        print(f'| {label} | ' + ' | '.join(cells) + ' |')


def loader_table(cols):
    """Which rows went through the loader: every reading (loader), none (direct), some (mixed), or a row from an app
    that doesn't say (—)."""
    names = sorted({sc for c in cols for sc in c.readings})
    print('\n### Loader\n')
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    for sc in names:
        cells = []
        for c in cols:
            values = [r.get('loader') for r in c.readings.get(sc, [])]
            if not values or all(v is None for v in values):
                cells.append('—')
            elif all(v is True for v in values):
                cells.append('loader')
            elif not any(v is True for v in values):
                cells.append('direct')
            else:
                cells.append('mixed')
        print(f'| {sc} | ' + ' | '.join(cells) + ' |')


# ---- --compare

def block(baselines, engine):
    """What BASELINES hold of ENGINE: its targets, allowances and trees, or nothing."""
    return (baselines or {}).get('engines', {}).get(engine, {})


def load_baselines(path):
    """A baseline file as v3. A v2 file is libVLC's, and so is a v1 file, whose rows become one reading each."""
    with open(path) as f:
        data = json.load(f)
    if data.get('version') == 3:
        return data
    if data.get('version') == 2:
        held = {k: data.get(k, {}) for k in ('trees', 'allowances', 'targets')}
        held['made'] = {target: data['made'] for target in held['targets'] if data.get('made')}
        return {'version': 2, 'overheadMb': data.get('overheadMb', {}), 'engines': {FIRST_ENGINE: held}}
    targets = {}
    for target, rows in data.items():
        targets[target] = {}
        for sc, r in rows.items():
            if r.get('failed') or r.get('skipped') or recorded_only(sc):
                continue
            targets[target][sc] = {k: {'median': v, 'min': v, 'max': v, 'n': 1} for k, v in metrics(sc, r).items()}
    held = {'made': {}, 'trees': {}, 'allowances': {}, 'targets': targets}
    return {'version': 1, 'overheadMb': {}, 'engines': {FIRST_ENGINE: held}}


def judge(target, sc, metric, base, values, now_stalled, base_stalled, allow):
    """(kind, text) when the median moved past its limit, else None."""
    med, was, n = statistics.median(values), base['median'], min(len(values), base['n'])
    rise = med - was
    if metric == 'stalledTime':
        limit = max(1000, 0.25 * was)
        worse = rise > limit
    elif metric == 'visibleStalls':
        more_time = now_stalled is not None and base_stalled is not None and now_stalled - base_stalled >= 1000
        limit = 2
        worse = rise >= 2 or (rise >= 1 and more_time)
    elif metric == 'flashes':
        limit = 2
        worse = was == 0 and med >= 2
    elif metric in ('seekNever',):
        limit = 1
        worse = rise >= 1
    elif metric == 'growth':
        limit = max(0.1 * was, allow.get('memory', 0))
        worse = rise > limit
    elif metric == 'refetched':
        limit = max(1.0, 0.1 * was)
        worse = rise > limit
    elif metric == 'fill16':
        # A fill rate is worse lower.
        limit = 0.1 * was
        worse = -rise > limit
    else:
        limit = max(200, 0.1 * was, allow.get(family(sc, metric), 0))
        worse = rise > limit
    if not worse:
        return None
    unit = ('n' if metric in ('visibleStalls', 'flashes', 'seekNever') else 'MB' if metric == 'growth'
            else 'MB.2' if metric == 'refetched' else 'MB/s' if metric == 'fill16'
            else 'ms' if metric == 'uiPause' else 's')
    sign = '-' if metric == 'fill16' else '+'
    text = (f"{target} {sc} {metric}: {fmt(was, unit)} -> {fmt(med, unit)}"
            f" (limit {sign}{fmt(limit, unit)}; {base['n']} vs {len(values)} readings")
    if not readable_once(target, sc, metric) and n < 3:
        return 'NEEDS REPEATS', text + '; this cell needs 3)'
    return 'REGRESSION', text + ('; take 5 before ruling)' if n < 5 else ')')


def compare(cols, baselines):
    """Every figure past its limit, as (kind, text): REGRESSION or NEEDS REPEATS."""
    out = []
    for col in cols:
        if col.name not in TARGETS:
            continue
        engine = col.against or col.engine
        held = block(baselines, engine)
        if col.name not in held.get('targets', {}):
            print(f'{col.name}: {engine} has no baseline here, so nothing was compared')
            continue
        base = held['targets'][col.name]
        allow = {**ALLOWANCES.get(col.name, {}), **held.get('allowances', {}).get(col.name, {})}
        for sc, rows in col.readings.items():
            was = base.get(sc)
            ran = [r for r in rows if not r.get('failed') and not r.get('skipped')]
            if not was or not ran or recorded_only(sc):
                continue
            now = figures(sc, ran)
            now_stalled = statistics.median(now['stalledTime']) if now.get('stalledTime') else None
            base_stalled = was.get('stalledTime', {}).get('median')
            for metric, values in now.items():
                if metric in was and values:
                    found = judge(col.name, sc, metric, was[metric], values, now_stalled, base_stalled, allow)
                    if found:
                        out.append(found)
    for kind, text in out:
        print(f'{kind} {text}')
    return out


def write_baseline(cols, path):
    """Writes the columns into the baseline file at PATH: each figure's median, range and count, and each target's
    allowances, raised where these readings spread wider above their median than research A's first values allow. What
    the file holds of other engines and targets stays."""
    out = {'version': 3, 'overheadMb': dict(OVERHEAD_MB),
           'engines': load_baselines(path)['engines'] if os.path.exists(path) else {}}
    for col in cols:
        if col.name not in TARGETS:
            continue
        held = out['engines'].setdefault(col.engine, {'made': {}, 'trees': {}, 'allowances': {}, 'targets': {}})
        held['made'][col.name] = time.strftime('%Y-%m-%d')
        held['trees'][col.name] = sorted({h.get('tree', '?') for h in col.headers}) or ['unknown']
        allow = dict(ALLOWANCES.get(col.name, {}))
        target = held['targets'][col.name] = {}
        for sc, rows in col.readings.items():
            ran = [r for r in rows if not r.get('failed') and not r.get('skipped')]
            if not ran or recorded_only(sc):
                continue
            target[sc] = {}
            for metric, values in figures(sc, ran).items():
                med = statistics.median(values)
                target[sc][metric] = {'median': med, 'min': min(values), 'max': max(values), 'n': len(values)}
                fam = family(sc, metric)
                if fam and len(values) >= 3:
                    allow[fam] = max(allow.get(fam, 0), int(math.ceil((max(values) - med) / 10.0)) * 10)
        held['allowances'][col.name] = allow
    with open(path, 'w') as f:
        json.dump(out, f, indent=1, sort_keys=True)
        f.write('\n')


# ---- TorrServer's cache under the suite's seeder (P2 Part 2, Task 20; rule R8)

# R8: the cache is bounded only if it holds more than 1.25 x its capacity at a swarm's rates, 5-20 MB/s.
CACHE_HELD_LIMIT = 1.25
SWARM_RATES = (5, 20)


def cache_point(r):
    """A torrent-cache reading's grid point: the seeder's rate (MB/s), the cache (MB) and the piece (MiB)."""
    try:
        rate = float(r.get('seedRate') or 0)
    except ValueError:
        rate = 0.0
    return rate, number(r.get('cacheMb')) or 0, number(r.get('pieceMb')) or 0


def cache_point_label(point):
    rate, mb, piece = point
    return f'{rate:g} MB/s, {mb:g} MB cache, {piece:g} MiB pieces'


def cache_cell(rows):
    """The worst reading: what the cache held at its peak against its capacity, and the process's growth."""
    r = max(rows, key=lambda x: number(x.get('heldRatio')) or 0)

    def g(k):
        return number(r.get(k)) or 0

    return (f"held {g('heldRatio'):g}× ({g('heldMaxMb'):g} of {g('capacityMb'):g} MB), "
            f"RSS +{g('rssGrowthMb'):g} MB ({g('rssRatio'):g}×)")


def torrent_cache_table(cols):
    """The torrent-cache rows: a line per grid point, a column per target, then R8's verdict."""
    points = sorted({cache_point(r) for c in cols for r in c.readings.get('torrent-cache', [])})
    if not points:
        return
    print("\n### TorrServer's cache under the seeder (R8: bounded past 1.25 × its capacity at 5–20 MB/s)\n")
    print('| | ' + ' | '.join(c.name for c in cols) + ' |')
    print('|---|' + '---|' * len(cols))
    crossed = []
    for point in points:
        cells = []
        for c in cols:
            rows = [r for r in c.readings.get('torrent-cache', []) if cache_point(r) == point]
            cells.append(cache_cell(rows) if rows else '—')
            held = max((number(r.get('heldRatio')) or 0 for r in rows), default=0)
            if SWARM_RATES[0] <= point[0] <= SWARM_RATES[1] and held > CACHE_HELD_LIMIT:
                crossed.append(f'{c.name} {cache_point_label(point)} (held {held:g}×)')
        print(f'| {cache_point_label(point)} | ' + ' | '.join(cells) + ' |')
    print('\nR8: ' + ('crossed at 5–20 MB/s: ' + '; '.join(crossed) if crossed else 'not crossed at 5–20 MB/s'))


def main(argv):
    compare_with = write_to = against = None
    args = []
    it = iter(argv)
    for a in it:
        if a == '--compare':
            compare_with = next(it)
        elif a == '--baseline-engine':
            against = next(it)
        elif a == '--write-baseline':
            write_to = next(it)
        else:
            args.append(a)
    baselines = load_baselines(compare_with) if compare_with is not None else None
    if against is not None:
        if baselines is None:
            stop('--baseline-engine needs --compare')
        if not block(baselines, against):
            stop(f"{compare_with} holds no engine {against} (it holds {', '.join(sorted(baselines['engines']))})")
    cols = [column(*a.split('=', 1)) for a in args]
    for col in cols:
        col.against = against
    table(cols)
    named_table('Triggers', 'trigger-', cols, trigger_cell)
    named_table('Real-world smoke (recorded, not compared)', 'smoke-', cols, each(smoke),
                extra=('torrent-sintel', 'torrent-sintel-again', 'torrent-sintel-720p'))
    named_table('Hosts (recorded, not compared)', 'host-', cols, each(film_host))
    spec_targets(cols)
    p2_targets(cols)
    p2_part2_targets(cols, baselines)
    loader_table(cols)
    torrent_cache_table(cols)
    if write_to:
        write_baseline(cols, write_to)
    if baselines is not None:
        print()
        found = compare(cols, baselines)
        if any(kind == 'REGRESSION' for kind, _ in found):
            sys.exit(1)


if __name__ == '__main__':
    main(sys.argv[1:])

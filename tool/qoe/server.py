#!/usr/bin/env python3
"""server.py ROOT PORT [options]: the QoE suite's scenario server (the research harness's streamserver.py) with a control endpoint and a live TS channel for tests.

  streamserver.py ROOT PORT [--bind 127.0.0.1] [--rate KBPS] [--schedule T:KBPS,...] [--rtt MS]
                  [--stall T:DUR,...] [--drop T:DUR,...] [--idle-close S] [--log FILE]

Times in --schedule/--stall/--drop are seconds after the first request. One token bucket is shared by every
connection (one link). A stall sends nothing but keeps connections open; a drop closes them and refuses
new ones. Log lines (epoch ms): R request, P progress (file offset reached, every 250 ms), D done, X aborted.

/_control/status?code=C&secs=S[&retryAfter=R] answers every request with status C for S seconds, with Retry-After
when given. /_control/offline?secs=S takes the run's phone emulator (QOE_ADB_SERIAL with QOE_ADB_TELEPHONY=1, which
run.sh sets) off its network through adb for S seconds, starting a second after it answers.

/_control/trigger?name=N&secs=S[&drop=D] runs a real-life trigger against the run's device (triggers.py: Home,
a call, airplane mode, a VM paused...) from a second after it answers; /_control/triggerlog?since=EPOCH_MS answers
{"steps": [...]}, what the triggers did since then. /_control/smoke answers the day's smoke sources: the JSON list in
$QOE_SMOKE_FILE (build/qoe/smoke.json by default, git-ignored), or [] when there is none.

/_control/require?header=H&value=V refuses (403) every request whose H doesn't contain V; with exact=1, H must be V and
come once. /_control/doh?name=N&address=A teaches /dns-query a name: a DNS-over-HTTPS service that knows no other, in
the JSON form (?name=&type=) and in RFC 8484's (GET ?dns= or POST). reset forgets both. /signed/X is X, as /r/<tag>/X
is, and /_fixture/SkyStreamTest.cs3 is SkyStream's own test extension.

/as/SWITCHES/X is X from a host that behaves as SWITCHES say, KEY=VALUE,KEY=VALUE: a slow start, refusals, cuts, a film
of hours (switches.py; README.md, "The servers a film meets"). --with and /_control/host set them for every link.

The port is served on ::1 too, where this machine has that.
"""
import argparse, base64, collections, functools, hmac, http.server, ipaddress, json, os, re, select, shutil, signal, socket, ssl, struct, subprocess, sys, threading, time
from urllib.parse import urlsplit, parse_qs

import longfilm, switches, triggers

# The day's smoke sources (P1 Part 5 decision 6): never committed, and never written into a log.
SMOKE_FILE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'build', 'qoe',
                                           'smoke.json'))
# SkyStream's own test extension, from the tree and never copied: a rebuilt one is served from then on.
FIXTURE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'packages',
                                        'cs3_engine', 'engine', 'test-fixtures', 'SkyStreamTest.cs3'))

# The controls that reach beyond the served folder: they work a device, answer the day's sources, or write a file.
# With --closed there are none, for a server that others can ask too: every app on a real phone, through adb reverse.
OUTSIDE = frozenset({'offline', 'trigger', 'triggerlog', 'smoke', 'series'})


def host_from_args(a):
    """The host behaviours the command line asked for: what reset and every host call start from. --with comes last."""
    return {**switches.PLAIN, 'no_range': a.no_range or None, 'chunked': a.chunked or None,
            'etag_flip': a.etag_flip or None, 'max_conns': a.max_conns, 'conn_rate': a.conn_rate * 1000 / 8,
            'ttfb': a.rtt / 1000.0, 'error_rate': a.error_rate, 'error_status': a.error_status,
            'error_paths': a.error_paths, 'retry_after': a.retry_after, 'redirect': a.redirect or None,
            **switches.read(switches.split(a.switches))}


def hung_up(conn):
    """Whether the client at the other end of conn has closed it. Nobody can look into a TLS connection: that one hasn't."""
    if isinstance(conn, ssl.SSLSocket):
        return False
    try:
        return bool(select.select([conn], [], [], 0)[0]) and conn.recv(1, socket.MSG_PEEK) == b''
    except (OSError, ValueError):
        return True


class Link:
    def __init__(self, a):
        self.lock = threading.Lock()
        self.first = None
        self.bucket = switches.Bucket()
        self.schedule = [(0.0, a.rate)] + [tuple(map(float, p.split(':'))) for p in filter(None, a.schedule.split(','))]
        self.stalls = [tuple(map(float, p.split(':'))) for p in filter(None, a.stall.split(','))]
        self.drops = [tuple(map(float, p.split(':'))) for p in filter(None, a.drop.split(','))]
        # /_control/status windows: (start, secs, code, Retry-After seconds or 0).
        self.statuses = []
        self.idle_close = a.idle_close or None
        self.a = a; self.etag_n = 0
        self.cli_host = host_from_args(a)
        self.host = dict(self.cli_host)
        # /_control/require: header -> (value, whether it must be the value or only contain it); /_control/cookie:
        # (name, value) a playlist sets and a segment must send back; /_control/doh: name -> the address /dns-query
        # gives for it. All per row: reset drops them.
        self.requires = {}
        self.cookie = None
        self.names = {}
        # The TLS port's handshakes, for /_control/tls: {t (epoch ms), ok, version, reason, class}.
        self.tls_port = None
        self.handshakes = collections.deque(maxlen=500)
        self.log_lock = threading.Lock()
        self.logf = open(a.log, 'a', buffering=1) if a.log else None
        self.ids = 0
        # The last requests, for the suite: /_control/requests answers from here.
        self.recent = collections.deque(maxlen=2000)
        # The answers under way: a request's row, and how many bytes it asked for.
        self.asked = {}
        # What the host has counted for each link: '' is every link without switches of its own.
        self.places = {'': switches.Place()}
        # The live feed /_control/live started, if one is running.
        self.live = None
        # The real-life triggers: /_control/trigger and /_control/triggerlog.
        self.triggers = triggers.Triggers(
            drop=self.drop_now, note=lambda step: self.log('C', ms(), 'trigger-' + step['step'], json.dumps(step)))

    def since_first(self):
        with self.lock:
            if self.first is None:
                self.first = time.monotonic()
            return time.monotonic() - self.first

    def is_full(self, h, place):
        """Whether a host with maxconns has no room for one more."""
        if not h['max_conns']:
            return False
        with place.lock:
            if h['lingers'] is None:
                return place.active >= h['max_conns']
            now = time.monotonic()
            for conn, gone in place.under_way.items():
                if gone is None and hung_up(conn):
                    place.under_way[conn] = now
            all_of_them = [*place.under_way.values(), *place.gone]
            return sum(1 for gone in all_of_them if gone is None or now - gone < h['lingers']) >= h['max_conns']

    def rate_bps(self, t):
        kbps = 0.0
        for start, k in self.schedule:
            if t >= start:
                kbps = k
        return kbps * 1000 / 8

    def in_window(self, windows, t):
        for start, dur in windows:
            if start <= t < start + dur:
                return start + dur - t
        return 0.0

    def drop_now(self, secs):
        """Drops every connection, and refuses new ones, for secs from now: a trigger's server outage."""
        t = self.since_first()
        with self.lock:
            self.drops.append((t, secs))

    def status_now(self, t):
        """The status every request gets at t, with its Retry-After, from the latest open window; (None, 0) for none."""
        for start, dur, code, retry_after in reversed(self.statuses):
            if start <= t < start + dur:
                return code, retry_after
        return None, 0.0

    def acquire(self, n):
        while True:
            t = self.since_first()
            wait = self.in_window(self.stalls, t)
            if wait:
                time.sleep(min(wait, 0.25))
                continue
            if self.in_window(self.drops, t):
                raise ConnectionAbortedError('link dropped')
            rate = self.rate_bps(t)
            if rate <= 0:
                return
            need = self.bucket.take(n, rate)
            if not need:
                return
            time.sleep(min(need, 0.05))

    def host_for(self, text):
        """The behaviours for a link with these switches, and what is counted for it. ValueError for a wrong switch."""
        own = switches.of_link(text)
        with self.lock:
            return {**self.host, **own}, self.places.setdefault(text, switches.Place())

    def set_host(self, query):
        """A host call: the command line's behaviours with the query's on top, and everything counted anew, so a row's
        injected errors repeat. An unknown key changes nothing and says which."""
        try:
            host = {**self.cli_host, **switches.read(sorted(query.items()))}
        except ValueError as e:
            return {'ok': False, 'why': str(e)}
        self.host = host
        self.places[''].start_over()
        return {'host': {k: host[k] for k in sorted(host) if host[k] is not None}}

    def set_name(self, name, address):
        """A doh call: /dns-query knows name from now on. What is no host name or IPv4 address changes nothing and says
        why."""
        if not HOST_NAME.fullmatch(name):
            return {'ok': False, 'why': f'not a host name: {name!r}'}
        try:
            self.names[name.lower().removesuffix('.')] = ipaddress.IPv4Address(address)
        except ValueError as e:
            return {'ok': False, 'why': str(e)}
        return {}

    def look_up(self, name, kind, group):
        """A question's DNS code, 0 or 3 (NXDOMAIN) for a name nobody taught, and its address: None but for type A."""
        with self.lock:
            address = self.names.get(name.lower().removesuffix('.'))
        return 0 if address else 3, address if (kind, group) == (1, 1) else None

    def keep_series(self, name, data):
        """A row's series (P2 Part 2, Task 20): kept beside the log, as <log>-<name>.json. The name is one plain word,
        so the file never leaves the log's folder; with no log there is nowhere to keep it."""
        if not self.a.log:
            return False, 'no log'
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]*', name):
            return False, 'bad name'
        try:
            json.loads(data or b'null')
        except ValueError:
            return False, 'not json'
        with open(os.path.splitext(self.a.log)[0] + f'-{name}.json', 'wb') as f:
            f.write(data)
        return True, None

    def log(self, *fields, extra=None):
        with self.log_lock:
            if fields and fields[0] == 'R':
                # The method and Range too: the suite tells a recovery check's first kilobyte (bytes=0-1023) and its
                # HEAD from the player's own requests. extra (agent, cookie names, origin, host, why, dns) goes to the
                # suite only, never to the CSV, which report.py reads by field.
                self.recent.append({'t': float(fields[1]), 'id': fields[2], 'method': fields[3], 'path': str(fields[4]),
                                    'status': fields[6] if len(fields) > 6 else None,
                                    'range': fields[5] if str(fields[5]).startswith('bytes=') else '',
                                    **(extra or {})})
                if len(fields) > 8 and fields[8]:
                    self.asked[fields[2]] = (self.recent[-1], fields[8] - fields[7] + 1)
            elif fields and fields[0] in 'DX':
                # What share of its answer the client took before it hung up: a player that only looks into a segment
                # doesn't play it.
                row, size = self.asked.pop(fields[2], (None, 0))
                if row is not None and fields[0] == 'X':
                    row['taken'] = round(fields[3] / size, 3)
            if self.logf:
                self.logf.write(','.join(str(f) for f in fields) + '\n')

    def next_id(self):
        with self.lock:
            self.ids += 1
            return self.ids

def ms():
    return '%.3f' % (time.time() * 1000)

# How long after its answer /_control/offline takes the device off the network: the answer has to reach it first.
OFFLINE_DELAY_MS = 1000


def adb(serial, *args):
    """One `adb shell` command on the run's device; what it printed, or '' when it failed."""
    try:
        out = subprocess.run([os.environ.get('QOE_ADB', 'adb'), '-s', serial, 'shell', *args],
                             capture_output=True, text=True, timeout=20)
        return out.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ''


def offline(link, serial, secs):
    """Turns the device's mobile data and Wi-Fi off for secs, then puts back the ones it had on."""
    time.sleep(OFFLINE_DELAY_MS / 1000)
    wifi = adb(serial, 'settings', 'get', 'global', 'wifi_on') == '1'
    data = adb(serial, 'settings', 'get', 'global', 'mobile_data') == '1'
    adb(serial, 'svc', 'data', 'disable')
    adb(serial, 'svc', 'wifi', 'disable')
    link.log('C', ms(), 'offline-on', json.dumps({'wifi': wifi, 'data': data}))
    time.sleep(secs)
    if data:
        adb(serial, 'svc', 'data', 'enable')
    if wifi:
        adb(serial, 'svc', 'wifi', 'enable')
    link.log('C', ms(), 'offline-off', '{}')

def smoke_sources(path):
    """The day's smoke sources: the file's JSON list, or the list under "sources" in an object; ([], None) with no
    file, and ([], why) when it holds neither."""
    if not os.path.exists(path):
        return [], None
    try:
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        return [], f'{type(e).__name__}: {e}'
    if isinstance(data, dict):
        data = data.get('sources')
    if not isinstance(data, list):
        return [], 'neither a list nor an object with a "sources" list'
    return data, None

TYPES = {'.m3u8': 'application/vnd.apple.mpegurl', '.ts': 'video/mp2t', '.vtt': 'text/vtt', '.mp4': 'video/mp4',
         '.mkv': 'video/x-matroska', '.srt': 'application/x-subrip', '.aac': 'audio/aac', '.m4a': 'audio/mp4',
         '.m4s': 'video/iso.segment', '.mpd': 'application/dash+xml', '.ass': 'text/x-ssa', '.json': 'application/json'}

@functools.lru_cache(maxsize=None)
def h264_encoder():
    """The Mac's hardware encoder when ffmpeg has it, else x264 tuned for latency: either keeps up in real time."""
    out = subprocess.run(['ffmpeg', '-hide_banner', '-encoders'], capture_output=True, text=True).stdout
    if 'h264_videotoolbox' in out:
        return ['-c:v', 'h264_videotoolbox', '-realtime', '1']
    return ['-c:v', 'libx264', '-preset', 'veryfast', '-tune', 'zerolatency']


# What /_control/cookie sets the cookie on, and what has to send it back.
PLAYLIST = re.compile(r'\.(m3u8|mpd|php)$')
SEGMENT = re.compile(r'\.(ts|m4s|aac|vtt|mp4)$')
# A row's own path, /r/<tag>/X, is X: each row of the QoE test plays its media under its own address, so no row
# reads what a player's cache kept from another (P2 Part 2, Task 21). /signed/X is X too: the folder makes the test
# extension's link one its interceptor signs (NP-05, Task 13). Each counts once, the row's first: a proxy that puts
# them in twice gets a 404.
ROW_PATH = re.compile(r'^(?:/r/[^/?]+)?(?:/signed)?(?=/)')
# After those /as/SWITCHES/X: X from a host with these switches (switches.py).
AS_PATH = re.compile(r'^/as/([^/?]*)(?=/)')

# /dns-query (NP-05, Task 21): what its answers say, and the host names it takes, the root's dot allowed.
DNS_MESSAGE, DNS_JSON, DNS_TTL = 'application/dns-message', 'application/dns-json', 60
DNS_TYPES = {'A': 1, 'AAAA': 28}
HOST_NAME = re.compile(r'(?=.{1,253}\.?$)([\w-]{1,63}\.)*[\w-]{1,63}\.?', re.ASCII)


def json_question(q):
    """The name and the type (A when it says none) a question in the JSON form asks for; ValueError when it isn't one of
    each."""
    names, kinds = q.get('name', []), q.get('type', ['A'])
    kind = DNS_TYPES.get(kinds[0].upper()) or (int(kinds[0]) if kinds[0].isdecimal() else 0)
    if len(names) != 1 or len(kinds) != 1 or not HOST_NAME.fullmatch(names[0]) or not 0 < kind < 65536:
        raise ValueError('not one name and one type')
    return names[0], kind


def dns_bytes(texts):
    """The DNS message in a GET's dns=: base64url without padding, as RFC 8484 (section 6) wants it."""
    if len(texts) != 1 or not re.fullmatch(r'[\w-]+', texts[0], re.ASCII):
        raise ValueError('not one base64url text without padding')
    return base64.urlsafe_b64decode(texts[0] + '=' * (-len(texts[0]) % 4))


def dns_question(message):
    """What a DNS message (RFC 1035, 4.1) asks for: name, type and class, and the question's own bytes for the answer.
    A dot inside a label becomes \\. so that it never reads as two labels. ValueError when it isn't a query with one
    whole question; other records the header counts (EDNS) are passed over."""
    if len(message) < 12:
        raise ValueError('cut off')
    flags, count, *others = struct.unpack_from('>5H', message, 2)
    labels, at = [], 12
    while at < len(message) and 0 < message[at] < 64:
        labels.append(message[at + 1:at + 1 + message[at]].decode('ascii', 'backslashreplace').replace('.', '\\.'))
        at += 1 + message[at]
    # flags >> 11: an answer, or no plain query. The name ends in a zero byte, its 255th at most; type and class follow.
    end = at + 5
    if flags >> 11 or count != 1 or not labels or at > 12 + 254 or len(message) < end or message[at]:
        raise ValueError('not one whole question')
    if len(message) > end and not any(others):
        raise ValueError('bytes left over')
    return '.'.join(labels), *struct.unpack_from('>2H', message, at + 1), message[12:end]


def dns_answer(message, question, code, address):
    """The answer to a DNS message: its id and question as they came, the flags of a resolver (RD and CD go back as they
    came too), and one A record when there is an address."""
    flags = 0x8080 | int.from_bytes(message[2:4], 'big') & 0x0110 | code
    # C00C: the record's name is the question's.
    record = struct.pack('>3HIH', 0xC00C, 1, 1, DNS_TTL, 4) + address.packed if address else b''
    return message[:2] + struct.pack('>5H', flags, 1, 1 if address else 0, 0, 0) + question + record


class Cut(Exception):
    """The host ends an answer in its middle."""


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    link = None
    # Whether this connection has drawn the fast lot, once a host has made it draw.
    lucky = None
    # What the host asked last on this connection does with one that has rested.
    rested = switches.PLAIN

    def log_message(self, *a):
        pass

    def setup(self):
        super().setup()
        try:
            self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 32768)
        except OSError:
            pass
        if self.link.idle_close:
            # A CDN closes a connection whose client stops reading (nginx send_timeout).
            self.connection.settimeout(self.link.idle_close)

    def handle_one_request(self):
        if self.rested['rests']:
            self.connection.settimeout(self.rested['rests'])
        try:
            self.rfile.peek(1)
        except OSError as e:
            self.close_connection = True
            if isinstance(e, TimeoutError) and self.rested['rest_silent']:
                self.play_dead()
            return
        super().handle_one_request()

    def play_dead(self):
        """Keeps the connection and answers nothing more, until the client has hung up, an hour at the most."""
        until = time.monotonic() + 3600
        self.connection.settimeout(1)
        while time.monotonic() < until:
            try:
                if not self.connection.recv(65536):
                    return
            except TimeoutError:
                pass
            except OSError:
                return

    def do_HEAD(self):
        self.serve(head=True)

    def do_POST(self):
        if ROW_PATH.sub('', self.path, count=1).split('?')[0] == '/dns-query':
            return self.serve(head=False)
        if not self.known():
            return
        # The one other thing posted: a row's series (P2 Part 2, Task 20).
        u = urlsplit(self.path)
        if u.path != '/_control/series':
            self.send_error(404)
            return
        if self.link.a.closed:
            self.send_error(403)
            return
        length = int(self.headers.get('Content-Length') or 0)
        data = self.rfile.read(min(length, 64 << 20)) if length > 0 else b''
        ok, why = self.link.keep_series(parse_qs(u.query).get('name', [''])[0], data)
        body = json.dumps({'ok': ok, **({'why': why} if why else {})}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def rlog(self, rid, col, status, start, end, dns=None):
        """A request's R line: col is its Range, or why it was refused (status, redirect, busy...); dns is what a
        resolver was asked for."""
        cookies = [c.split('=', 1)[0].strip() for c in (self.headers.get('Cookie') or '').split(';') if c.strip()]
        why = col if col and not str(col).startswith('bytes=') else None
        tls = self.connection.version() if isinstance(self.connection, ssl.SSLSocket) else None
        self.link.log('R', ms(), rid, self.command, self.path, col, status, start, end,
                      extra={'ua': self.headers.get('User-Agent'), 'cookies': cookies,
                             'origin': self.headers.get('Origin'), 'host': self.headers.get('Host'), 'why': why,
                             'tls': tls, 'dns': dns,
                             # Two requests from one port came over one connection.
                             'port': self.client_address[1]})

    def do_GET(self):
        self.serve(head=False)

    def known(self):
        """Whether who gives an order may: with QOE_WORD set only who sends that word, for on a real phone every app
        reaches the server. Anybody else has got a 403."""
        word = os.environ.get('QOE_WORD', '')
        if not word or hmac.compare_digest(self.headers.get('X-Qoe-Word', '').encode(), word.encode()):
            return True
        self.send_error(403)
        return False

    def control(self):
        if not self.known():
            return
        link = self.link
        u = urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        cmd = u.path.rsplit('/', 1)[-1]
        if link.a.closed and cmd in OUTSIDE:
            self.send_error(403)
            return
        t = link.since_first()
        if cmd == 'requests':
            since = float(q.get('since', 0))
            with link.log_lock:
                body = json.dumps([r for r in link.recent if r['t'] >= since]).encode()
        elif cmd == 'triggerlog':
            body = json.dumps({'steps': link.triggers.since(float(q.get('since', 0)))}).encode()
        elif cmd == 'tls':
            if link.tls_port is None:
                body = json.dumps({'ok': False, 'why': 'no tls port'}).encode()
            else:
                since = float(q.get('since', 0))
                with link.lock:
                    shakes = [h for h in link.handshakes if h['t'] >= since]
                body = json.dumps({'ok': True, 'port': link.tls_port, 'handshakes': shakes}).encode()
        elif cmd == 'rows':
            # What an app built beforehand runs (run.sh --app).
            body = json.dumps({'only': os.environ.get('QOE_ROWS', ''), 'skip': os.environ.get('QOE_ROWS_SKIP', '')}).encode()
        elif cmd == 'smoke':
            if os.environ.get('QOE_ADB_REAL') == '1':
                # A source can carry a signed link, and here every app on the phone can ask.
                sources, why = [], 'a real phone'
            else:
                sources, why = smoke_sources(os.environ.get('QOE_SMOKE_FILE') or SMOKE_FILE)
            # The count only: a source can carry a signed link or a header, which no log keeps.
            link.log('C', ms(), 'smoke', json.dumps({'sources': len(sources), 'why': why}))
            body = json.dumps(sources).encode()
        else:
            extra = {}
            with link.lock:
                if cmd == 'stall':
                    link.stalls.append((t, float(q.get('secs', 10))))
                elif cmd == 'drop':
                    link.drops.append((t, float(q.get('secs', 10))))
                elif cmd == 'rate':
                    link.schedule = [(0.0, float(q.get('kbps', 0)))]
                elif cmd == 'reset':
                    link.stalls, link.drops, link.statuses = [], [], []
                    link.schedule = [(0.0, float(q.get('kbps', 0)))]
                    link.host = dict(link.cli_host)
                    # What still runs keeps its own; from now on every link is a new one.
                    link.places = {'': link.places['']}
                    link.places[''].gone.clear()
                    link.places[''].start_over()
                    link.requires, link.cookie, link.names = {}, None, {}
                elif cmd == 'require':
                    exact = q.get('exact', '') not in ('', '0', 'false')
                    link.requires[q.get('header', '')] = (q.get('value', ''), exact)
                elif cmd == 'doh':
                    extra = link.set_name(q.get('name', ''), q.get('address', ''))
                elif cmd == 'cookie':
                    link.cookie = (q.get('name', ''), q.get('value', ''))
                elif cmd == 'host':
                    extra = link.set_host(q)
                elif cmd == 'status':
                    link.statuses.append((t, float(q.get('secs', 10)), int(q.get('code', 503)),
                                          float(q.get('retryAfter', 0))))
                elif cmd == 'offline':
                    # Only the phone has a cellular link to cut alone: a television's network is the test's own.
                    why = triggers.cannot('network', os.environ)
                    if why is None:
                        threading.Thread(target=offline,
                                         args=(link, os.environ['QOE_ADB_SERIAL'], float(q.get('secs', 10))),
                                         daemon=True).start()
                        extra = {'delayMs': OFFLINE_DELAY_MS}
                    else:
                        extra = {'ok': False, 'why': why}
                elif cmd == 'trigger':
                    extra = link.triggers.ask(q.get('name', ''), q.get('secs'), q.get('drop'))
                elif cmd == 'schedule':
                    steps = [tuple(map(float, s.split(':'))) for s in q.get('steps', '').split(',') if s]
                    link.schedule = [(0.0, steps[0][1] if steps else 0.0)] + [(t + s, k) for s, k in steps]
                elif cmd in ('live', 'live-stop'):
                    if link.live is not None and link.live.poll() is None:
                        link.live.kill()
                        link.live.wait()
                    link.live = None
                    # The last feed's files go before this call returns: a client polling for the new feed
                    # would otherwise read the old playlist as it.
                    shutil.rmtree(os.path.join(os.path.abspath(link.a.root), 'live'), ignore_errors=True)
                    if cmd == 'live':
                        here = os.path.dirname(os.path.abspath(__file__))
                        link.live = subprocess.Popen(
                            ['bash', os.path.join(here, 'live.sh'), q.get('kind', 'hls'), q.get('secs', '200'),
                             os.path.abspath(link.a.root)],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                else:
                    # A typo in a row's control would otherwise pass as done.
                    extra = {'ok': False, 'why': f'unknown control {cmd}'}
            link.log('C', ms(), cmd, json.dumps(q))
            # epochMs: the suite reads the Mac's clock from here, to place a device's clock against the feed's dates.
            body = json.dumps({'ok': True, 'cmd': cmd, 't': round(t, 3), 'epochMs': round(time.time() * 1000),
                               **extra}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def own(self, rid, content_type, body, dns=None):
        """An answer of the origin's own, which nothing holds up. Its R line has no byte range: with one, report.py
        would take it for the row's media."""
        self.rlog(rid, '', 200, '', '', dns)
        self.send_response(200)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(body)

    def dns(self, rid):
        """/dns-query: a question in the JSON form, or a DNS message by GET ?dns= or by POST, answered in its own form.
        What isn't one whole question gets a 400."""
        q, message = parse_qs(self.path.partition('?')[2]), None
        if self.command == 'POST':
            # No question has 10,000 bytes. With another length, or none, the body stays unread: the 400 ends the
            # connection.
            length = self.headers.get('Content-Length') or ''
            message = self.rfile.read(int(length)) if re.fullmatch(r'\d{1,4}', length) else b''
            if self.headers.get_content_type() != DNS_MESSAGE:
                self.rlog(rid, 'content-type', 415, '', ''); self.send_error(415); return
        try:
            if message is None and 'dns' in q:
                message = dns_bytes(q['dns'])
            if message is None:
                (name, kind), group = json_question(q), 1
            else:
                name, kind, group, question = dns_question(message)
        except ValueError as e:
            self.rlog(rid, 'question', 400, '', ''); self.send_error(400, explain=str(e)); return
        code, address = self.link.look_up(name, kind, group)
        asked = {'name': name, 'type': kind}
        if message is not None:
            return self.own(rid, DNS_MESSAGE, dns_answer(message, question, code, address), asked)
        said = {'Status': code, 'TC': False, 'RD': True, 'RA': True, 'AD': False, 'CD': False, 'Question': [asked]}
        if address:
            said['Answer'] = [{**asked, 'TTL': DNS_TTL, 'data': str(address)}]
        self.own(rid, DNS_JSON, json.dumps(said).encode(), asked)

    def fixture(self, rid):
        try:
            with open(FIXTURE, 'rb') as f:
                body = f.read()
        except OSError:
            self.rlog(rid, '', 404, '', ''); self.send_error(404); return
        self.own(rid, 'application/octet-stream', body)

    def live_ts(self, rid, head):
        """An IPTV-style channel: MPEG-TS from a fresh real-time encoder for every connection, until it hangs up."""
        link = self.link
        self.rlog(rid, '', 200, 0, 0)
        self.send_response(200)
        self.send_header('Content-Type', 'video/mp2t')
        self.send_header('Connection', 'close')
        self.end_headers()
        self.close_connection = True
        if head:
            return
        ff = subprocess.Popen(
            ['ffmpeg', '-hide_banner', '-loglevel', 'error',
             '-re', '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=25,noise=alls=10:allf=t',
             '-re', '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000',
             *h264_encoder(), '-b:v', '3M', '-g', '50', '-c:a', 'aac', '-b:a', '128k', '-f', 'mpegts', 'pipe:1'],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        sent = 0
        try:
            while True:
                buf = ff.stdout.read1(16384)
                if not buf:
                    break
                link.acquire(len(buf))
                self.wfile.write(buf)
                sent += len(buf)
            link.log('D', ms(), rid, sent, 0)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError, socket.timeout, OSError) as e:
            link.log('X', ms(), rid, sent, type(e).__name__)
        finally:
            ff.kill()
            ff.wait()

    def serve(self, head):
        if self.path.startswith('/_control/'):
            return self.control()
        # Served and logged as the shared media; a redirect keeps the row's path.
        asked = self.path
        self.path = ROW_PATH.sub('', self.path, count=1)
        link = self.link
        rid = link.next_id()
        own = AS_PATH.match(self.path)
        if own:
            self.path = self.path[own.end():]
        try:
            h, place = link.host_for(own[1] if own else '')
        except ValueError as e:
            # A typo in a link would otherwise pass as a host without that switch.
            self.rlog(rid, 'switches', 400, 0, 0); self.send_error(400, explain=str(e)); return
        self.rested = h
        self.connection.settimeout(h['rests'] or link.idle_close)
        bare = self.path.split('?')[0]
        # Before the link and the row's conditions: a slow link would otherwise measure the resolver.
        if bare == '/dns-query':
            return self.dns(rid)
        if bare == '/_fixture/SkyStreamTest.cs3':
            return self.fixture(rid)
        if h['silent6'] and self.connection.family == socket.AF_INET6:
            self.rlog(rid, 'silent6', 0, 0, 0)
            self.close_connection = True
            return self.play_dead()
        t = link.since_first()
        if link.in_window(link.drops, t):
            link.log('X', ms(), rid, self.command, self.path, 'refused')
            self.close_connection = True
            try:
                self.connection.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            return
        code, retry_after = link.status_now(t)
        if code:
            self.send_response(code)
            if retry_after:
                self.send_header('Retry-After', str(int(retry_after)))
            self.send_header('Content-Length', '0')
            self.end_headers()
            self.rlog(rid, 'status', code, 0, 0)
            return
        with link.lock:
            requires, cookie = dict(link.requires), link.cookie
        for name, (value, exact) in requires.items():
            # get_all has every value of a repeated header, get the first alone. A line that is no header is a defect:
            # Python drops it, most often with all that comes after it, and a repeat in there would go unseen.
            met = (not self.headers.defects and self.headers.get_all(name) == [value] if exact
                   else value in (self.headers.get(name) or ''))
            if not met:
                self.send_response(403); self.send_header('Content-Length', '0'); self.end_headers()
                self.rlog(rid, f'require:{name}', 403, 0, 0); return
        if cookie and SEGMENT.search(bare) and f'{cookie[0]}={cookie[1]}' not in (self.headers.get('Cookie') or ''):
            self.send_response(403); self.send_header('Content-Length', '0'); self.end_headers()
            self.rlog(rid, f'cookie:{cookie[0]}', 403, 0, 0); return
        set_cookie = f'{cookie[0]}={cookie[1]}; Path=/' if cookie and PLAYLIST.search(bare) else None
        if bare == '/live.ts':
            return self.live_ts(rid, head)
        a = link.a
        asked_for = self.headers.get('Range') or ''
        if h['no_open_range'] and re.fullmatch(r'bytes=\d+-', asked_for):
            if h['open_status']:
                return self.refuse(rid, 'open', h['open_status'])
            self.rlog(rid, 'hung-up', 0, 0, 0); self.hang_up(); return
        signature = re.search(r'[?&]sig=(\w+)', self.path)
        if h['redirect'] and not signature:
            place.sign(str(rid))
            self.send_response(302); self.send_header('Location', asked + ('&' if '?' in asked else '?') + f'sig={rid}')
            if set_cookie: self.send_header('Set-Cookie', set_cookie)
            self.send_header('Content-Length', '0'); self.end_headers(); self.rlog(rid, 'redirect', 302, 0, 0); return
        place.begin()
        if signature and h['redirect'] and place.has_moved(signature[1], h):
            return self.refuse(rid, 'moved', 403)
        if a.expire_after and t > a.expire_after or place.expired(h):
            return self.refuse(rid, 'expired', 403)
        if place.is_unwanted(h, self.headers.get('User-Agent') or ''):
            return self.refuse(rid, 'agent', h['refuse_status'])
        if place.refuses(h):
            return self.refuse(rid, 'refused', h['refuse_status'], h['retry_after'])
        busy = link.is_full(h, place)
        # The end of one connection may come a moment after the request on the next.
        until = time.monotonic() + (h['waits'] if h['waits'] is not None else 0 if h['lingers'] is None else 0.2)
        while busy and time.monotonic() < until and not hung_up(self.connection):
            time.sleep(0.02)
            busy = link.is_full(h, place)
        if busy:
            return self.refuse(rid, 'busy', h['busy_status'], h['retry_after'])
        if place.is_page(h):
            return self.page(rid, head)
        h = place.for_part(h, bare)
        if h['error_rate'] and re.search(h['error_paths'], self.path.split('?')[0]) and place.rng.random() < h['error_rate']:
            self.send_response(h['error_status'])
            if h['retry_after']: self.send_header('Retry-After', str(int(h['retry_after'])))
            self.send_header('Content-Length', '0'); self.end_headers()
            self.rlog(rid, 'injected', h['error_status'], 0, 0); return
        if h['etag_flip'] and (self.headers.get('If-Match') or self.headers.get('If-Range')):
            self.send_response(412); self.send_header('Content-Length', '0'); self.end_headers()
            self.rlog(rid, 'if-match', 412, 0, 0); return
        # A playlist at a .php address is served from its .m3u8, as text/plain: a script's answer.
        php = bare.endswith('.php')
        path = self.translate_path(bare[:-4] + '.m3u8' if php else bare)
        if not os.path.isfile(path):
            self.send_error(404)
            self.rlog(rid, '', 404, 0, 0)
            return
        try:
            film = longfilm.open_film(path, h['long'], h['index'])
        except ValueError as e:
            self.rlog(rid, 'switches', 400, 0, 0); self.send_error(400, explain=str(e)); return
        with film:
            self.film(rid, film, path, php, head, h, place, set_cookie)

    def page(self, rid, head):
        """A web page in the film's place, whatever part of that was asked for: a site's word that the link has run out."""
        page = b'<!DOCTYPE html><html><head><title>Not here</title></head><body>This file is gone.</body></html>'
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.send_header('Content-Length', str(len(page))); self.end_headers()
        if not head: self.wfile.write(page)
        self.rlog(rid, 'page', 200, 0, len(page) - 1)

    def refuse(self, rid, why, status, retry_after=0):
        self.send_response(status)
        if retry_after: self.send_header('Retry-After', str(int(retry_after)))
        self.send_header('Content-Length', '0'); self.end_headers()
        self.rlog(rid, why, status, 0, 0)

    def hang_up(self, reset=False):
        """Ends the connection here and now; with reset as a machine does that has lost it."""
        self.close_connection = True
        try:
            if reset:
                self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
                os.close(self.connection.detach())
            else:
                self.connection.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def film(self, rid, film, path, php, head, h, place, set_cookie):
        """The film, or a part of it, as a host with the behaviours h sends it."""
        link, there = self.link, film.size
        # What the host says the film's length is.
        wrong = h['length'] if isinstance(h['length'], int) else 0
        size = max(there + wrong, 1)
        rng = None if (h['no_range'] or h['chunked']) else self.headers.get('Range')
        start, end, status = 0, size - 1, 200
        if rng:
            m = re.match(r'bytes=(\d*)-(\d*)', rng)
            if m and m.group(1):
                start = int(m.group(1))
                end = min(int(m.group(2)) if m.group(2) else size - 1, size - 1)
            elif m and m.group(2):
                start, end = max(0, size - int(m.group(2))), size - 1
            if start >= size:
                self.send_response(416)
                self.send_header('Content-Range', f'bytes */{size}')
                self.send_header('Content-Length', '0')
                self.end_headers()
                self.rlog(rid, rng, 416, start, end)
                return
            status = 206
        if h['most_asked'] is not None and end + 1 - start > h['most_asked'] and not head:
            return self.refuse(rid, 'much', h['refuse_status'])
        self.rlog(rid, rng or '', status, start, end)
        if h['ttfb']:
            time.sleep(h['ttfb'])
        # A chunked host still says its length to HEAD, as CDNs that stream chunked GETs do (P2 Part 1, R17).
        chunked = h['chunked'] and not head
        self.send_response(status)
        self.send_header('Content-Type', 'text/plain' if php else TYPES.get(os.path.splitext(path)[1], 'application/octet-stream'))
        if set_cookie: self.send_header('Set-Cookie', set_cookie)
        if not (h['no_range'] or h['chunked']): self.send_header('Accept-Ranges', 'bytes')
        if chunked: self.send_header('Transfer-Encoding', 'chunked')
        elif h['no_length']: self.send_header('Connection', 'close')
        else: self.send_header('Content-Length', str(size if h['length'] == 'whole' else end - start + 1))
        if h['etag_flip']:
            link.etag_n += 1; self.send_header('ETag', f'"e{link.etag_n}"')
        else: self.send_header('ETag', '"stable"')
        if status == 206:
            self.send_header('Content-Range', f'bytes {start}-{end}/{"*" if h["no_length"] else size}')
        self.end_headers()
        if head:
            link.log('D', ms(), rid, 0, 0)
            return
        sent, t_begin, next_p = 0, time.monotonic(), time.monotonic() + 0.25
        with place.lock:
            first = place.active == 0
            place.active += 1
            place.under_way[self.connection] = None
        if self.lucky is None and h['lot']:
            self.lucky = place.draws_fast(h)
        conn = self.connection
        pace = switches.Pace(h, place, first, bool(self.lucky))
        broke_off = False
        try:
            film.seek(start)
            # A host that says too much ends the connection where its film ends.
            remaining = min(end + 1, there) - start
            while remaining > 0:
                n = min(16384, remaining)
                for at in (h['cut'], h['silent']):
                    if at is not None and at > sent:
                        n = min(n, at - sent)
                if sent == h['cut'] and place.once_more('cut', h['cuts']):
                    raise Cut
                if sent == h['silent'] and place.once_more('silent', h['silents']):
                    self.say_nothing()
                link.acquire(n)
                while pace.hold(sent, n):
                    self.still_wanted(h, place)
                self.still_wanted(h, place)
                buf = film.read(n)
                if not buf:
                    break
                if chunked: self.wfile.write(b'%x\r\n' % len(buf) + buf + b'\r\n')
                else: self.wfile.write(buf)
                sent += len(buf)
                remaining -= len(buf)
                pace.after(sent, len(buf))
                if time.monotonic() >= next_p:
                    link.log('P', ms(), rid, start + sent)
                    next_p = time.monotonic() + 0.25
            if chunked: self.wfile.write(b'0\r\n\r\n')
            link.log('D', ms(), rid, sent, '%.3f' % (time.monotonic() - t_begin))
            if h['no_length'] or h['length']:
                self.hang_up()
        except Cut:
            link.log('X', ms(), rid, sent, 'cut')
            self.hang_up(reset=h['cut_reset'])
            broke_off = True
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError, socket.timeout, OSError) as e:
            link.log('X', ms(), rid, sent, type(e).__name__)
            self.close_connection = True
            broke_off = True
            if isinstance(e, TimeoutError) and h['rest_silent']:
                self.play_dead()
        finally:
            with place.lock:
                place.active -= 1
                gone = place.under_way.pop(conn)
                if broke_off:
                    place.gone.append(gone or time.monotonic())

    def still_wanted(self, h, place):
        """Ends an answer whose link has run out, where such a host cuts what is under way too."""
        if h['expires_cut'] and place.expired(h):
            raise Cut

    def say_nothing(self):
        """Sends nothing more, and keeps the connection until the client has hung up, an hour at the most: nobody sees
        the end of a TLS connection."""
        until = time.monotonic() + 3600
        while time.monotonic() < until and not hung_up(self.connection):
            if self.link.in_window(self.link.drops, self.link.since_first()):
                break
            time.sleep(0.05)
        raise ConnectionAbortedError('silent')


def handshake_class(error):
    """Why a TLS handshake failed, as the tls13-only row reads it: the client offered an older protocol, didn't trust
    the test CA, hung up, or something else."""
    text = f'{getattr(error, "reason", "")} {error}'.upper()
    if 'PROTOCOL' in text or 'VERSION' in text:
        return 'protocol'
    if 'UNKNOWN_CA' in text or 'BAD_CERTIFICATE' in text or 'CERTIFICATE_UNKNOWN' in text:
        return 'trust'
    if 'EOF' in text or isinstance(error, (ConnectionResetError, BrokenPipeError)):
        return 'hangup'
    return 'other'


class Over6(http.server.ThreadingHTTPServer):
    """The same port on ::1: a host has one, whichever way it is reached."""
    address_family = socket.AF_INET6
    daemon_threads = True


class TLSServer(http.server.ThreadingHTTPServer):
    """The TLS 1.3-only port: the same Handler and Link, each connection wrapped in its own thread, so a slow or
    failed handshake never blocks the accept loop."""
    daemon_threads = True
    context = None
    link = None

    def finish_request(self, request, client_address):
        request.settimeout(10)
        try:
            tls = self.context.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError) as e:
            with self.link.lock:
                self.link.handshakes.append({'t': float(ms()), 'ok': False, 'version': None,
                                             'reason': getattr(e, 'reason', None) or type(e).__name__,
                                             'class': handshake_class(e)})
            request.close()
            return
        with self.link.lock:
            self.link.handshakes.append({'t': float(ms()), 'ok': True, 'version': tls.version(), 'reason': None,
                                         'class': None})
        try:
            tls.settimeout(self.link.idle_close)
            self.RequestHandlerClass(tls, client_address, self)
        finally:
            # The wrapped socket owns the connection now: the server's own shutdown closes only the husk.
            tls.close()


def main():
    p = argparse.ArgumentParser()
    p.add_argument('root'); p.add_argument('port', type=int)
    p.add_argument('--bind', default='127.0.0.1')
    p.add_argument('--rate', type=float, default=0.0)
    p.add_argument('--schedule', default='')
    p.add_argument('--rtt', type=float, default=0.0)
    p.add_argument('--stall', default='')
    p.add_argument('--drop', default='')
    p.add_argument('--log', default='')
    p.add_argument('--closed', action='store_true', help='refuse (403) every control that reaches beyond the served folder')
    p.add_argument('--idle-close', type=float, default=0.0)
    # Server behaviours we don't control (file hosts, CDNs), all off by default:
    p.add_argument('--no-range', action='store_true', help='ignore Range: always 200 with the whole body, no Accept-Ranges')
    p.add_argument('--conn-rate', type=float, default=0.0, help='per-connection cap in kbit/s (file-host style)')
    p.add_argument('--max-conns', type=int, default=0, help='refuse (503) a request while this many transfers are active')
    p.add_argument('--etag-flip', action='store_true', help='a new ETag on every response; If-Match / If-Range then fail (412)')
    p.add_argument('--expire-after', type=float, default=0.0, help='403 for requests that start this many seconds after the first')
    p.add_argument('--error-rate', type=float, default=0.0, help='probability that a request matching --error-paths fails')
    p.add_argument('--error-status', type=int, default=503)
    p.add_argument('--error-paths', default=r'\.(ts|m4s|mp4|mkv|vtt)$')
    p.add_argument('--retry-after', type=float, default=0.0, help='Retry-After seconds on --error-status replies')
    p.add_argument('--redirect', action='store_true', help='302 every request to the same path with a signature query')
    p.add_argument('--chunked', action='store_true', help='no Content-Length: chunked 200 replies, no Range')
    p.add_argument('--with', dest='switches', default='', help='the switches of every link, KEY=VALUE,... (switches.py)')
    p.add_argument('--tls-port', type=int, default=0, help='also serve TLS 1.3 only on this port (mkca.sh makes the leaf)')
    p.add_argument('--tls-cert', default='')
    p.add_argument('--tls-key', default='')
    a = p.parse_args()
    try:
        Handler.link = Link(a)
    except ValueError as e:
        p.error(str(e))
    handler = functools.partial(Handler, directory=a.root)
    server = http.server.ThreadingHTTPServer((a.bind, a.port), handler)
    server.daemon_threads = True
    link = Handler.link
    if ':' not in a.bind:
        try:
            over6 = Over6(('::1', a.port), handler)
            threading.Thread(target=over6.serve_forever, daemon=True).start()
        except OSError as e:
            print(f'not on ::1: {e}', file=sys.stderr, flush=True)
    if a.tls_port:
        if not ssl.HAS_TLSv1_3:
            sys.exit(f'{ssl.OPENSSL_VERSION} has no TLS 1.3: run server.py with a Python built on OpenSSL 1.1.1 or later')
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_3
        ctx.load_cert_chain(a.tls_cert, a.tls_key)
        TLSServer.context, TLSServer.link = ctx, link
        tls_server = TLSServer((a.bind, a.tls_port), handler)
        link.tls_port = a.tls_port
        threading.Thread(target=tls_server.serve_forever, daemon=True).start()

    def stop(*_):
        # A feed outlives a killed server otherwise, and ffmpeg goes on writing into the media folder.
        if link.live is not None and link.live.poll() is None:
            link.live.kill()
        # Not sys.exit: that is an exception, and Python drops it when the signal falls into a weakref's callback. Of
        # 4000 servers 23 went on after a TERM. Every row of the log is written at once, so nothing is lost here.
        os._exit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    print(f'serving {a.root} on {a.bind}:{a.port}', flush=True)
    server.serve_forever()

if __name__ == '__main__':
    main()

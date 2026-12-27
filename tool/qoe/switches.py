"""How a film's host behaves: the switches of server.py, and what it counts for them.

A switch is set for every link (server.py --with SWITCHES, /_control/host?KEY=VALUE&...) or for one: /as/SWITCHES/X is X
from a host with these, on top of those for every link. SWITCHES is KEY=VALUE,KEY=VALUE. What a playlist under /as/ names
beside itself comes from there too. README.md's table "The servers a film meets" says which switch plays what.

What a host counts (requests, bytes, connections, its clock) it counts for each different SWITCHES by itself, from the
first request on: with another id= the same switches are a new link, and an old one that has run out stays so.

Rates are kbit/s, or MB/s with MB behind them. Sizes are bytes, or K, M or G. Times are seconds, but ttfb, lingers and
waits, which are ms.
"""
import collections, random, re, threading, time
from urllib.parse import unquote

# What an answer has at once however slowly its host starts: a film's head and its index come quickly from a real one.
AT_ONCE = 256 << 10


def flag(v):
    return v not in ('', '0', 'false')


def ms(v):
    return float(v) / 1000.0


def rate(v):
    """Bytes a second."""
    m = re.fullmatch(r'([\d.]+)(MB)?', v)
    if not m:
        raise ValueError(f'no rate: {v}')
    return float(m[1]) * (1e6 if m[2] else 1000 / 8)


def ramp(v):
    """A rate for each second of an answer: the last one stays. A MB at the end is for all of them."""
    unit = 'MB' if v.endswith('MB') else ''
    return tuple(rate(step + unit) for step in v.removesuffix('MB').split('-'))


def size(v):
    m = re.fullmatch(r'(\d+(?:\.\d+)?)([KMG]?)', v)
    if not m:
        raise ValueError(f'no size: {v}')
    return int(float(m[1]) * {'': 1, 'K': 1 << 10, 'M': 1 << 20, 'G': 1 << 30}[m[2]])


def length(v):
    """What a wrong Content-Length says: so many bytes too much (+1M) or too few (-1M), or the whole film's for a part."""
    return v if v == 'whole' else (-size(v[1:]) if v[:1] == '-' else size(v.removeprefix('+')))


def times(v):
    """How often a film is played over. A hundred is days of film; each round costs the server memory."""
    if not 1 <= int(v) <= 100:
        raise ValueError('1 to 100 times')
    return int(v)


def lot(v):
    """One connection in so many is a fast one."""
    if int(v) < 1:
        raise ValueError('one in at least one')
    return int(v)


def span(v):
    """Parts of a playlist by their numbers, the first and the last: 5-14."""
    m = re.fullmatch(r'(\d+)-(\d+)', v)
    if not m or int(m[1]) > int(m[2]):
        raise ValueError(f'no parts: {v}')
    return range(int(m[1]), int(m[2]) + 1)


def index(v):
    if v not in ('front', 'end', 'bare'):
        raise ValueError(f'the index is at the front or at the end, or bare, not {v}')
    return v


# The switch, the setting it changes and how its value is read.
#
# Without lingers a client that has hung up counts towards maxconns until a write to it fails, which takes 20 ms to 1.8 s.
# With it that is noticed at the next request at the latest, and from then on the client counts for so long more. An
# emulator passes the end of a connection on up to 2 s late. With waits a full host gives a connection that long to end
# before it refuses the next: without it 200 ms beside lingers, else nothing.
#
# A connection has rested when for so long nothing was asked for on it, or its client took nothing of an answer. Most hosts
# close it then. With restsilent it stays open and is dead, as after a router on the way has forgotten it.
#
# With silent6 a request that came over IPv6 is never answered, and its connection stays open, as where big packets get
# lost on that way. Over IPv4 all is as without it.
KEYS = {
    'ttfb': ('ttfb', ms),
    'ramp': ('ramp', ramp),
    'connrate': ('conn_rate', rate),
    'onlyfirst': ('only_first', flag),
    'lot': ('lot', lot),
    'fast': ('fast_rate', rate),
    'seed': ('seed', int),
    'line': ('line', rate),
    'full': ('full', size),
    'then': ('then', rate),
    'thenfor': ('then_for', float),
    'refuseafter': ('refuse_after', int),
    'refusewithin': ('refuse_within', float),
    'refusesecs': ('refuse_secs', float),
    'refusestatus': ('refuse_status', int),
    'notagent': ('not_agent', str),
    'onlyagent': ('only_agent', str),
    'expires': ('expires', float),
    'expirescut': ('expires_cut', flag),
    'maxconns': ('max_conns', int),
    'busystatus': ('busy_status', int),
    'lingers': ('lingers', ms),
    'waits': ('waits', ms),
    'retryafter': ('retry_after', float),
    'errrate': ('error_rate', float),
    'errstatus': ('error_status', int),
    'errpaths': ('error_paths', str),
    'parts': ('parts', span),
    'partsfor': ('parts_for', float),
    'page': ('page', float),
    'cut': ('cut', size),
    'cuts': ('cuts', int),
    'cutreset': ('cut_reset', flag),
    'silent': ('silent', size),
    'silents': ('silents', int),
    'rests': ('rests', float),
    'restsilent': ('rest_silent', flag),
    'silent6': ('silent6', flag),
    'norange': ('no_range', flag),
    'noopenrange': ('no_open_range', flag),
    'openstatus': ('open_status', int),
    'mostasked': ('most_asked', size),
    'chunked': ('chunked', flag),
    'nolength': ('no_length', flag),
    'length': ('length', length),
    'etagflip': ('etag_flip', flag),
    'redirect': ('redirect', flag),
    'moves': ('moves', float),
    'long': ('long', times),
    'index': ('index', index),
    'id': ('id', str),
}
# What only who may give orders sets, for every link: on a phone any app can ask for a link, and a pattern can be one that
# never ends.
NOT_IN_A_LINK = frozenset({'errpaths'})
# What a host does without a switch.
PLAIN = {name: None for name, _ in KEYS.values()} | {
    'ttfb': 0.0, 'conn_rate': 0.0, 'refuse_status': 403, 'max_conns': 0, 'busy_status': 503, 'retry_after': 0.0,
    'fast_rate': 0.0, 'seed': 7, 'error_rate': 0.0, 'error_status': 503, 'error_paths': r'\.(ts|m4s|mp4|mkv|vtt)$', 'long': 1}


def read(pairs):
    """The settings that pairs of a switch and its value make. ValueError says what is wrong with one."""
    settings = {}
    for key, value in pairs:
        if key not in KEYS:
            raise ValueError(f'unknown host key {key}')
        name, how = KEYS[key]
        try:
            settings[name] = how(value)
        except ValueError as e:
            raise ValueError(f'{key}={value}: {e}') from None
    return settings


def of_link(text):
    """The settings that a link's SWITCHES make."""
    pairs = split(text)
    for key, _ in pairs:
        if key in NOT_IN_A_LINK:
            raise ValueError(f'{key} is for every link, not for one')
    return read(pairs)


def split(text):
    """SWITCHES as pairs."""
    return [(k, v) for k, _, v in (part.partition('=') for part in unquote(text).split(',') if part)]


class Bucket:
    """What a shared rate has left to give."""

    def __init__(self):
        self.lock = threading.Lock()
        self.tokens = 0.0
        self.last = time.monotonic()

    def take(self, n, bps):
        """0 when n bytes may go now, which are taken then; else for how many seconds they have to wait."""
        with self.lock:
            now = time.monotonic()
            self.tokens = min(max(bps * 0.05, n), self.tokens + bps * (now - self.last))
            self.last = now
            if self.tokens >= n:
                self.tokens -= n
                return 0.0
            return (n - self.tokens) / bps


class Place:
    """What a host has counted for one link."""

    def __init__(self):
        self.lock = threading.Lock()
        # The answers under way, by their connection, with when the client was seen to have hung up, and when others did.
        self.under_way = {}
        self.gone = []
        self.active = 0
        self.start_over()

    def start_over(self):
        """Everything is counted anew, but not what is under way."""
        self.begun = None
        self.asked = collections.deque()
        self.refuses_until = 0.0
        self.sent = 0
        self.slowed = None
        self.parts_since = None
        self.done = collections.Counter()
        self.bucket = Bucket()
        self.signed = {}
        self.rng = random.Random(7)
        self.lots = None

    def begin(self):
        """A request has come: the link's clock runs from the first one on."""
        with self.lock:
            if self.begun is None:
                self.begun = time.monotonic()

    def is_unwanted(self, h, agent):
        """Whether the host refuses who calls itself agent: some take no browsers, others nobody else."""
        return bool(h['not_agent'] and h['not_agent'] in agent or h['only_agent'] and h['only_agent'] not in agent)

    def expired(self, h):
        return h['expires'] is not None and time.monotonic() - self.begun >= h['expires']

    def for_part(self, h, path):
        """The behaviours h for this path: with parts only those of a playlist go wrong that have one of these numbers, and
        with parts_for only for so long after one of them was asked for."""
        if h['parts'] is None:
            return h
        number = re.search(r'(\d+)\.\w+$', path)
        if number and int(number[1]) in h['parts']:
            with self.lock:
                now = time.monotonic()
                if self.parts_since is None:
                    self.parts_since = now
            if h['parts_for'] is None or now - self.parts_since < h['parts_for']:
                return h
        return {**h, 'error_rate': 0.0, 'cut': None, 'silent': None}

    def is_page(self, h):
        """Whether a web page stands in the film's place by now."""
        return h['page'] is not None and time.monotonic() - self.begun >= h['page']

    def refuses(self, h):
        """Whether the host refuses this request: after refuse_after others, or that many within refuse_within seconds.
        After refuse_secs it counts anew; without them it refuses for good."""
        if h['refuse_after'] is None:
            return False
        with self.lock:
            now = time.monotonic()
            if now < self.refuses_until:
                return True
            if h['refuse_within']:
                while self.asked and now - self.asked[0] >= h['refuse_within']:
                    self.asked.popleft()
            if len(self.asked) < h['refuse_after']:
                self.asked.append(now)
                return False
            self.asked.clear()
            self.refuses_until = now + h['refuse_secs'] if h['refuse_secs'] else float('inf')
            return True

    def draws_fast(self, h):
        """Whether the next connection is a fast one, by the order that the seed gives."""
        with self.lock:
            if self.lots is None:
                self.lots = random.Random(h['seed'])
            return self.lots.randrange(h['lot']) == 0

    def sign(self, name):
        with self.lock:
            self.signed[name] = time.monotonic()

    def has_moved(self, name, h):
        """Whether the address with this signature is dead by now, or never was one."""
        with self.lock:
            given = self.signed.get(name)
        return h['moves'] is not None and (given is None or time.monotonic() - given >= h['moves'])

    def once_more(self, what, most):
        """Whether the host does what (a cut, a silence) again: with most, no more often than that."""
        with self.lock:
            if most is not None and self.done[what] >= most:
                return False
            self.done[what] += 1
            return True

    def line_bps(self, h, n):
        """What all of the link's connections together get for the next n bytes; 0 is as much as there is."""
        line = h['line'] or 0.0
        if h['full'] is None:
            return line
        with self.lock:
            now = time.monotonic()
            if self.slowed is None and self.sent + n > h['full']:
                self.slowed = now
            if self.slowed is None or (h['then_for'] is not None and now - self.slowed >= h['then_for']):
                return line
        return min(line, h['then']) if line else h['then']

    def took(self, n):
        with self.lock:
            self.sent += n


class Pace:
    """How fast one answer goes out."""

    def __init__(self, h, place, first, lucky):
        """first: no other answer of the link is under way. lucky: its connection has drawn the fast lot, for its life."""
        self.h, self.place = h, place
        self.ramp = h['ramp']
        self.bps = h['fast_rate'] if lucky else 0.0 if h['only_first'] and not first else h['conn_rate']
        self.begun = time.monotonic()

    def allowed(self):
        """How many bytes the slow start has let out by now."""
        t = time.monotonic() - self.begun
        whole = int(t)
        out = sum(self.ramp[:whole]) + self.ramp[min(whole, len(self.ramp) - 1)] * (t - min(whole, len(self.ramp)))
        return out + AT_ONCE

    def hold(self, sent, n):
        """Until the next n bytes may go, sent of them being out. Wakes the caller every 50 ms at the latest, with True
        while it has to wait on."""
        if self.ramp and sent + n > self.allowed():
            time.sleep(0.01)
            return True
        bps = self.place.line_bps(self.h, n)
        wait = self.place.bucket.take(n, bps) if bps else 0.0
        if wait:
            time.sleep(min(wait, 0.05))
        return bool(wait)

    def after(self, sent, n):
        """The connection's own limit, once sent bytes are out, the last n of them just now."""
        self.place.took(n)
        ahead = sent - self.bps * (time.monotonic() - self.begun) if self.bps else 0.0
        if ahead > 0:
            time.sleep(ahead / self.bps)

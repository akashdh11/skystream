"""server.py's control endpoint, each test on a server of its own; and its real-life triggers (triggers.py), on
stand-ins for adb, xcrun and prlctl that record what they were asked.

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import base64, concurrent.futures, contextlib, http.client, json, os, re, shutil, socket, ssl, struct, subprocess, sys, tempfile, threading, time, unittest, unittest.mock, urllib.error, urllib.parse, urllib.request

import longfilm

HERE = os.path.dirname(os.path.abspath(__file__))


def free_port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


def wait_for(check, limit=10):
    """Until check() holds, for at most limit seconds."""
    deadline = time.time() + limit
    while not check():
        if time.time() > deadline:
            raise AssertionError(f'not within {limit} s')
        time.sleep(0.05)


def logged(server, count):
    """The requests in the server's log once count of them are there: a refusal is logged after its answer."""
    wait_for(lambda: len(server.control('requests', since=0)) >= count)
    return server.control('requests', since=0)


class Server:
    """server.py serving a folder with one 4 KB file, a.bin, and any files= (path: size in bytes), on a free port;
    args go to its command line; env adds to its environment, which holds none of the caller's QOE_ settings; here is
    the folder server.py runs from."""

    def __init__(self, env=None, files=None, args=(), here=HERE):
        self.dir = tempfile.TemporaryDirectory()
        for path, size in {'a.bin': 4096, **(files or {})}.items():
            os.makedirs(os.path.dirname(os.path.join(self.dir.name, path)), exist_ok=True)
            with open(os.path.join(self.dir.name, path), 'wb') as f:
                f.write(size if isinstance(size, bytes) else bytes(range(256)) * (size // 256) + bytes(size % 256))
        self.port = free_port()
        self.word = (env or {}).get('QOE_WORD')
        self.log = os.path.join(self.dir.name, 'server.csv')
        base = {k: v for k, v in os.environ.items() if not k.startswith('QOE_')}
        self.proc = subprocess.Popen(
            [sys.executable, os.path.join(here, 'server.py'), self.dir.name, str(self.port), '--log', self.log,
             *args],
            env={**base, **(env or {})}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.time() + 10
        while True:
            try:
                self.control('requests')
                return
            except OSError:
                if time.time() > deadline:
                    self.close()
                    raise
                time.sleep(0.1)

    def get(self, path, headers=None, data=None):
        """The status, headers and body of a GET, or of a POST of data; an error status is an answer too."""
        req = urllib.request.Request(f'http://127.0.0.1:{self.port}/{path}', headers=headers or {}, data=data)
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                return resp.status, resp.headers, resp.read()
        except urllib.error.HTTPError as e:
            with e:
                return e.code, e.headers, e.read()

    def head(self, path):
        """The status and headers of a HEAD."""
        req = urllib.request.Request(f'http://127.0.0.1:{self.port}/{path}', method='HEAD')
        try:
            with urllib.request.urlopen(req, timeout=5) as resp:
                return resp.status, resp.headers
        except urllib.error.HTTPError as e:
            with e:
                return e.code, e.headers

    def control(self, cmd, **query):
        q = urllib.parse.urlencode(query)
        req = urllib.request.Request(f'http://127.0.0.1:{self.port}/_control/{cmd}?{q}',
                                     headers={'X-Qoe-Word': self.word} if self.word else {})
        with urllib.request.urlopen(req, timeout=5) as resp:
            return json.loads(resp.read())

    def marks(self):
        """The control marks in the server's log, in order."""
        with open(self.log) as f:
            return [line.split(',')[2] for line in f if line.startswith('C,')]

    def close(self):
        self.proc.terminate()
        self.proc.wait(timeout=5)
        self.dir.cleanup()


class Requests(unittest.TestCase):
    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)

    def test_each_request_carries_its_method_and_range(self):
        # The suite tells the check's first kilobyte from a player's requests by the range.
        self.server.get('a.bin', {'Range': 'bytes=0-1023'})
        self.server.get('a.bin?qoe=x', {'Range': 'bytes=2048-'})
        self.server.get('a.bin')
        rows = self.server.control('requests', since=0)
        self.assertEqual([(r['method'], r['path'], r['status'], r['range']) for r in rows], [
            ('GET', '/a.bin', 206, 'bytes=0-1023'),
            ('GET', '/a.bin?qoe=x', 206, 'bytes=2048-'),
            ('GET', '/a.bin', 200, ''),
        ])

    def test_an_answer_that_was_left_says_how_much_of_it_was_taken(self):
        # A player that looks into a segment hangs up; what it plays, it takes to the end.
        with open(os.path.join(self.server.dir.name, 'big.bin'), 'wb') as f:
            f.write(bytes(40 << 20))
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s:
            s.sendall(b'GET /big.bin HTTP/1.1\r\nHost: x\r\n\r\n')
            s.recv(1000)
        self.server.get('a.bin')
        rows = lambda: self.server.control('requests', since=0)
        wait_for(lambda: 'taken' in rows()[0])
        self.assertLess(rows()[0]['taken'], 0.5)
        self.assertNotIn('taken', rows()[1])

    def test_each_request_carries_its_agent_cookie_names_and_origin(self):
        self.server.get('a.bin', {'User-Agent': 'UA/1', 'Cookie': 'a=1; b=2', 'Origin': 'http://qoe.test'})
        r = self.server.control('requests', since=0)[-1]
        self.assertEqual((r['ua'], r['cookies'], r['origin'], r['why']), ('UA/1', ['a', 'b'], 'http://qoe.test', None))

    def test_requests_over_one_connection_have_one_port(self):
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s:
            for _ in range(2):
                s.sendall(b'GET /a.bin HTTP/1.1\r\nHost: x\r\nRange: bytes=0-0\r\n\r\n')
                s.recv(4000)
            own = s.getsockname()[1]
        self.server.get('a.bin')
        ports = [r['port'] for r in self.server.control('requests', since=0)]
        self.assertEqual((ports[:2], ports[2] == own), ([own, own], False))

    def test_a_refusal_says_why(self):
        self.server.control('host', etagflip=1)
        self.server.get('a.bin', {'If-Match': '"x"'})
        r = self.server.control('requests', since=0)[-1]
        self.assertEqual((r['status'], r['why']), (412, 'if-match'))


class Controls(unittest.TestCase):
    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)

    def test_an_unknown_command_says_so(self):
        answer = self.server.control('bogus')
        self.assertEqual((answer['ok'], answer['why']), (False, 'unknown control bogus'))

    def test_a_closed_server_does_nothing_beyond_its_folder(self):
        with tempfile.NamedTemporaryFile('w', suffix='.json') as smoke:
            smoke.write('[{"url": "https://films.example/a.mp4", "title": "a made-up one"}]')
            smoke.flush()
            closed = Server(args=['--closed'], env={'QOE_SMOKE_FILE': smoke.name})
            self.addCleanup(closed.close)
            for cmd in ('offline', 'trigger?name=home', 'triggerlog', 'smoke', 'x/smoke', 'series'):
                self.assertEqual(closed.get(f'_control/{cmd}')[0], 403, cmd)
            self.assertEqual(closed.get('_control/series?name=a', data=b'{}')[0], 403)
            self.assertEqual(sorted(os.listdir(closed.dir.name)), ['a.bin', 'server.csv'])
        # What a test needs of it goes on.
        self.assertTrue(closed.control('rate', kbps=8000)['ok'])
        self.assertEqual(closed.get('a.bin')[0], 200)

    def test_a_server_with_a_word_takes_orders_only_from_who_knows_it(self):
        # On a real phone every app reaches it through adb reverse.
        server = Server({'QOE_WORD': 'made-up'})
        self.addCleanup(server.close)
        for headers in ({}, {'X-Qoe-Word': ''}, {'X-Qoe-Word': 'another'}, {'X-Qoe-Word': 'gemäß'.encode()}):
            for path, data in (('_control/requests', None), ('_control/rate?kbps=1', None), ('_control/smoke', None),
                               ('_control/x/trigger?name=home', None), ('_control/series?name=a', b'{}')):
                self.assertEqual(server.get(path, headers, data)[0], 403, (headers, path))
        self.assertEqual(server.marks(), [])
        self.assertEqual([f for f in os.listdir(server.dir.name) if f.endswith('.json')], [])
        self.assertTrue(server.control('rate', kbps=8000)['ok'])
        known = {'X-Qoe-Word': 'made-up'}
        self.assertEqual(server.get('_control/series?name=a', known, b'{}')[0], 200)
        # The films themselves are for a player, which knows no word.
        self.assertEqual(server.get('a.bin')[0], 200)



class Stop(unittest.TestCase):
    # SIGTERM while a request's thread starts: threading makes a RuntimeError of whatever is raised there, and
    # socketserver prints that and serves on. It happens to about one stop in a thousand, and here to every one.
    LOST = '''
import os, runpy, signal, socketserver, sys
def process_request(self, request, client):
    try:
        os.kill(os.getpid(), signal.SIGTERM)
    except SystemExit:
        raise RuntimeError('release unlocked lock')
socketserver.ThreadingMixIn.process_request = process_request
sys.argv.pop(0)
runpy.run_path(sys.argv[0], run_name='__main__')
'''

    def test_a_stop_is_never_lost_in_a_request_that_starts(self):
        port = free_port()
        proc = subprocess.Popen([sys.executable, '-c', self.LOST, os.path.join(HERE, 'server.py'), HERE, str(port)],
                                cwd=HERE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.addCleanup(proc.stdout.close)
        self.addCleanup(proc.wait)
        self.addCleanup(proc.kill)
        self.assertIn(b'serving', proc.stdout.readline())
        socket.create_connection(('127.0.0.1', port), timeout=5).close()
        self.assertEqual(proc.wait(timeout=10), 0)


class Series(unittest.TestCase):
    """A row's series (P2 Part 2, Task 20's torrent-cache): posted to the server, kept next to its log."""

    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)

    def post(self, name, body):
        req = urllib.request.Request(f'http://127.0.0.1:{self.server.port}/_control/series?name={name}', data=body,
                                     headers={'Content-Type': 'application/json'}, method='POST')
        with urllib.request.urlopen(req, timeout=5) as resp:
            return json.loads(resp.read())

    def test_a_posted_series_is_kept_next_to_the_log(self):
        answer = self.post('torrent-cache', json.dumps({'samples': [{'t': 0, 'held': 1}]}).encode())
        self.assertEqual(answer, {'ok': True})
        with open(os.path.join(self.server.dir.name, 'server-torrent-cache.json')) as f:
            self.assertEqual(json.load(f), {'samples': [{'t': 0, 'held': 1}]})

    def test_a_name_never_leaves_the_logs_folder(self):
        self.assertEqual(self.post('..%2Fx', b'{}'), {'ok': False, 'why': 'bad name'})
        self.assertEqual(sorted(os.listdir(self.server.dir.name)), ['a.bin', 'server.csv'])


MB = 1 << 20


class HostControl(unittest.TestCase):
    """Per-row host behaviours (P2 Part 1, Task 1): each host call starts from the command line's values."""

    def setUp(self):
        self.server = Server(files={'big.bin': MB, 'slow.bin': 64 * 1024, 'pace.bin': 256 * 1024, 'hls/seg1.ts': 4096})
        self.addCleanup(self.server.close)

    def test_norange_answers_the_whole_body_with_no_accept_ranges(self):
        self.assertTrue(self.server.control('host', norange=1)['ok'])
        st, h, body = self.server.get('big.bin', {'Range': 'bytes=100-199'})
        self.assertEqual((st, h.get('Accept-Ranges'), len(body)), (200, None, MB))

    def test_chunked_answers_have_no_length_and_ignore_range(self):
        # GET is chunked and ignores Range; HEAD still says the length, as CDNs that stream chunked GETs do (R17).
        self.server.control('host', chunked=1)
        st, h, body = self.server.get('big.bin', {'Range': 'bytes=100-199'})
        self.assertEqual((st, h.get('Transfer-Encoding'), h.get('Content-Length'), len(body)), (200, 'chunked', None, MB))
        st, h = self.server.head('big.bin')
        self.assertEqual((st, h.get('Content-Length'), h.get('Transfer-Encoding')), (200, str(MB), None))

    def test_etagflip_changes_the_etag_and_refuses_if_match_with_412(self):
        self.server.control('host', etagflip=1)
        _, first, _ = self.server.get('big.bin', {'Range': 'bytes=0-9'})
        _, second, _ = self.server.get('big.bin', {'Range': 'bytes=0-9'})
        self.assertNotEqual(first['ETag'], second['ETag'])
        self.assertEqual(self.server.get('big.bin', {'Range': 'bytes=10-19', 'If-Match': second['ETag']})[0], 412)

    def test_maxconns_refuses_a_second_transfer_with_503(self):
        # slow.bin at 256 kbit/s takes 2 s; a second request during it is refused.
        self.server.control('host', maxconns=1, connrate=256)
        slow = threading.Thread(target=self.server.get, args=('slow.bin',))
        slow.start()
        wait_for(lambda: any(r['path'] == '/slow.bin' for r in self.server.control('requests', since=0)))
        time.sleep(0.3)
        self.assertEqual(self.server.get('big.bin', {'Range': 'bytes=0-0'})[0], 503)
        slow.join()

    def begin_and_hang_up(self):
        """A client that lets go of an answer in its middle."""
        conn = socket.create_connection(('127.0.0.1', self.server.port))
        conn.sendall(b'GET /slow.bin HTTP/1.1\r\nHost: a\r\n\r\n')
        self.assertIn(b' 200 ', conn.recv(4096))
        self.assertEqual(self.first_byte(), 503, 'while it reads')
        conn.close()

    def first_byte(self):
        return self.server.get('big.bin', {'Range': 'bytes=0-0'})[0]

    def test_with_lingers_0_nobody_counts_who_has_hung_up(self):
        self.server.control('host', maxconns=1, connrate=256, lingers=0)
        for _ in range(5):
            self.begin_and_hang_up()
            self.assertEqual(self.first_byte(), 206)

    def test_with_lingers_one_who_has_hung_up_counts_for_so_long(self):
        self.server.control('host', maxconns=1, lingers=1500)
        self.assertEqual([self.first_byte() for _ in range(3)], [206] * 3, 'one that was read to its end is over')
        self.server.control('host', maxconns=1, connrate=256, lingers=1500)
        self.begin_and_hang_up()
        t0 = time.monotonic()
        self.assertEqual(self.first_byte(), 503)
        wait_for(lambda: self.first_byte() == 206)
        self.assertGreater(time.monotonic() - t0, 1.2)

    def test_with_waits_a_full_host_gives_one_who_hangs_up_that_long(self):
        # slow.bin at 64 kbit/s takes 8 s: it hangs up, or it stays.
        for hangs_up, answer in ((True, 206), (False, 503)):
            with self.subTest(hangs_up=hangs_up):
                self.server.control('host', maxconns=1, connrate=64, lingers=0, waits=1500)
                conn = socket.create_connection(('127.0.0.1', self.server.port))
                conn.sendall(b'GET /slow.bin HTTP/1.1\r\nHost: a\r\n\r\n')
                self.assertIn(b' 200 ', conn.recv(4096))
                if hangs_up:
                    threading.Timer(0.7, conn.close).start()
                t0 = time.monotonic()
                self.assertEqual(self.first_byte(), answer)
                self.assertGreater(time.monotonic() - t0, 0.6)
                conn.close()

    def test_connrate_paces_each_connection(self):
        # 256 KB at 1,024 kbit/s: about 1.9 s (the first 16 KB piece goes at once); two at once each keep their
        # own pace.
        self.server.control('host', connrate=1024)
        t0 = time.monotonic()
        self.server.get('pace.bin')
        one = time.monotonic() - t0
        self.assertGreater(one, 1.5)
        pair = [threading.Thread(target=self.server.get, args=('pace.bin',)) for _ in range(2)]
        t0 = time.monotonic()
        for t in pair:
            t.start()
        for t in pair:
            t.join()
        self.assertLess(time.monotonic() - t0, one * 1.6)

    def test_ttfb_delays_every_answer(self):
        self.server.control('host', ttfb=500)
        t0 = time.monotonic()
        self.server.get('slow.bin', {'Range': 'bytes=0-0'})
        self.assertGreaterEqual(time.monotonic() - t0, 0.45)

    def test_errors_fail_only_matching_paths_and_repeat_after_each_host_call(self):
        rule = dict(errrate=0.5, errstatus=503, errpaths=r'\.ts$')
        self.server.control('host', **rule)
        first = [self.server.get('hls/seg1.ts')[0] for _ in range(20)]
        self.assertEqual(set(first), {200, 503})
        self.assertEqual({self.server.get('big.bin', {'Range': 'bytes=0-0'})[0] for _ in range(5)}, {206})
        self.server.control('host', **rule)
        self.assertEqual([self.server.get('hls/seg1.ts')[0] for _ in range(20)], first)

    def test_redirect_sends_each_request_once_to_a_signed_path(self):
        self.server.control('host', redirect=1)
        st, _, body = self.server.get('big.bin', {'Range': 'bytes=0-9'})
        self.assertEqual((st, len(body)), (206, 10))
        rows = self.server.control('requests', since=0)
        self.assertEqual([(r['status'], r['why']) for r in rows], [(302, 'redirect'), (206, None)])
        self.assertIn('sig=', rows[1]['path'])

    def test_reset_puts_the_command_lines_behaviour_back(self):
        server = Server(files={'big.bin': MB}, args=['--no-range'])
        self.addCleanup(server.close)
        server.control('host', chunked=1)
        self.assertEqual(server.get('big.bin')[1].get('Transfer-Encoding'), 'chunked')
        server.control('reset')
        st, h, _ = server.get('big.bin', {'Range': 'bytes=0-9'})
        self.assertEqual((st, h.get('Transfer-Encoding'), h.get('Accept-Ranges')), (200, None, None))

    def test_a_host_key_it_does_not_know_is_refused_and_changes_nothing(self):
        self.server.control('host', norange=1)
        answer = self.server.control('host', bogus=1, chunked=1)
        self.assertEqual((answer['ok'], answer['why']), (False, 'unknown host key bogus'))
        st, h, _ = self.server.get('big.bin', {'Range': 'bytes=0-9'})
        self.assertEqual((st, h.get('Transfer-Encoding')), (200, None))


MASTER = b'#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1000000\nmedia.m3u8\n'


class OneLink(unittest.TestCase):
    """The switches of one link, /as/SWITCHES/X, and what a host counts for it."""

    def setUp(self):
        self.server = Server(files={'big.bin': MB, 'hls/m.m3u8': MASTER, 'hls/media.m3u8': b'#EXTM3U\n',
                                    'hls/seg1.ts': 4096, 'hls/seg004.ts': 4096})
        self.addCleanup(self.server.close)

    def answer(self, path, header='bytes=0-', limit=20):
        """The status, how many bytes came, after how many seconds, and how it ended: whole, short, reset or silent."""
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=limit) as s:
            s.sendall(f'GET /{path} HTTP/1.1\r\nHost: a\r\n'.encode()
                      + (f'Range: {header}\r\n' if header else '').encode() + b'\r\n')
            t0, got = time.monotonic(), b''
            while b'\r\n\r\n' not in got:
                part = s.recv(65536)
                if not part:
                    return None, 0, 0.0, 'nothing'
                got += part
            head, got = got.split(b'\r\n\r\n', 1)
            status = int(head.split()[1])
            told = re.search(rb'Content-Length: (\d+)', head)
            came, end = len(got), 'whole'
            while told is None or came < int(told[1]):
                try:
                    part = s.recv(65536)
                except socket.timeout:
                    end = 'silent'
                    break
                except ConnectionResetError:
                    end = 'reset'
                    break
                if not part:
                    end = 'short' if told else 'whole'
                    break
                came += len(part)
            return status, came, time.monotonic() - t0, end

    def statuses(self, path, count):
        return [self.server.get(path, {'Range': 'bytes=0-0'})[0] for _ in range(count)]

    def test_a_connection_has_the_speed_it_has_drawn_for_life(self):
        def draws(link, count=12):
            fast = []
            for _ in range(count):
                with contextlib.closing(http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=20)) as c:
                    took = []
                    for _ in range(2):
                        t0 = time.monotonic()
                        c.request('GET', f'/as/lot=8,fast=35MB,connrate=1MB,{link}/big.bin', headers={'Range': 'bytes=0-99999'})
                        self.assertEqual(len(c.getresponse().read()), 100000)
                        took.append(time.monotonic() - t0)
                # 100 KB take 0.1 s at the slow rate. The second request says what the first one did.
                self.assertEqual(took[0] < 0.05, took[1] < 0.05, took)
                fast.append(took[0] < 0.05)
            return ''.join('F' if x else '.' for x in fast)
        self.assertEqual(draws('id=a'), '...F...F.F..')
        self.assertEqual(draws('id=b'), '...F...F.F..')
        self.assertEqual(draws('seed=5'), '..F..F......')
        self.assertEqual(self.server.get('as/lot=0/big.bin')[0], 400)

    def test_a_links_switches_are_its_own(self):
        self.assertEqual(self.server.get('as/norange=1/big.bin', {'Range': 'bytes=0-9'})[0], 200)
        self.assertEqual(self.server.get('big.bin', {'Range': 'bytes=0-9'})[0], 206)
        # On top of what holds for every link, and behind a row's own path.
        self.server.control('host', norange=1)
        self.assertEqual(self.server.get('r/row/as/norange=0/big.bin', {'Range': 'bytes=0-9'})[0], 206)
        self.assertEqual(self.server.control('requests', since=0)[-1]['path'], '/big.bin')

    def test_the_command_line_sets_them_for_every_link(self):
        server = Server(files={'big.bin': MB}, args=['--with', 'norange=1,etagflip=1'])
        self.addCleanup(server.close)
        st, h, _ = server.get('big.bin', {'Range': 'bytes=0-9'})
        self.assertEqual((st, h['ETag']), (200, '"e1"'))
        server.control('host', etagflip=0)
        self.assertEqual(server.get('big.bin', {'Range': 'bytes=0-9'})[0], 200)

    def test_a_playlists_parts_come_from_the_same_host(self):
        base = f'http://127.0.0.1:{self.server.port}/as/norange=1/hls/m.m3u8'
        self.assertEqual(urllib.parse.urljoin(base, 'media.m3u8').partition('/as/')[2], 'norange=1/hls/media.m3u8')
        self.assertEqual(self.server.get('as/norange=1/hls/media.m3u8', {'Range': 'bytes=0-0'})[0], 200)

    def test_a_wrong_switch_is_no_link(self):
        for wrong, why in (('bogus=1', 'unknown host key bogus'), ('cut=many', 'cut=many'), ('ramp=', 'ramp='),
                           ('errpaths=(a%2B)%2B$', 'not for one'), ('long=101', '1 to 100'), ('long=0', '1 to 100')):
            with self.subTest(wrong):
                st, _, body = self.server.get(f'as/{wrong}/big.bin')
                self.assertEqual(st, 400)
                self.assertIn(why, body.decode())
        self.assertFalse(self.server.control('host', cut='many')['ok'])

    def test_a_slow_start_is_slow_at_each_request(self):
        # 256 KB at once, nothing in the first half second... in steps of a second: 0, then 0.2 MB/s, then 4 MB/s.
        for _ in range(2):
            st, came, secs, end = self.answer('as/ramp=0-0.2-4MB/big.bin')
            self.assertEqual((st, came, end), (206, MB, 'whole'))
            self.assertGreater(secs, 1.95)
            self.assertLess(secs, 3.0)
        st, came, secs, _ = self.answer('as/ramp=0-0.2-4MB/big.bin', 'bytes=-65536')
        self.assertLess(secs, 0.5, "a film's index comes at once")

    def test_a_host_that_has_had_enough_refuses_for_a_while(self):
        link = 'as/refuseafter=3,refusesecs=1/big.bin'
        self.assertEqual(self.statuses(link, 5), [206] * 3 + [403] * 2)
        self.assertEqual(self.statuses('big.bin', 1), [206], 'another link of the same host')
        self.assertEqual(logged(self.server, 6)[4]['why'], 'refused')
        time.sleep(1.05)
        self.assertEqual(self.statuses(link, 4), [206] * 3 + [403], 'as before')

    def test_a_host_may_count_only_the_last_seconds(self):
        link = 'as/refuseafter=2,refusewithin=1,refusesecs=1/big.bin'
        for _ in range(3):
            self.assertEqual(self.statuses(link, 1), [206])
            time.sleep(0.6)
        self.assertEqual(self.statuses(link, 3), [206, 403, 403])

    def test_a_refusal_has_its_status_and_says_when_to_come_back(self):
        for status in (403, 429, 503):
            path = f'as/refuseafter=0,refusesecs=5,refusestatus={status},retryafter=5/big.bin'
            st, h, _ = self.server.get(path)
            self.assertEqual((st, h['Retry-After']), (status, '5'))
        self.assertIsNone(self.server.get('as/refuseafter=0,refusestatus=429/big.bin')[1]['Retry-After'])

    def test_a_host_refuses_for_the_name_of_who_asks(self):
        def asked(switches, agent, status=403):
            answer = self.server.get(f'as/{switches}/big.bin', {'Range': 'bytes=0-0', 'User-Agent': agent})[0]
            self.assertIn(answer, (206, status))
            return answer == 206

        browser, player = 'Mozilla/5.0 (X11)', 'Lavf/61.7.100'
        self.assertEqual([asked('notagent=Mozilla', a) for a in (browser, player, '')], [False, True, True])
        self.assertEqual(logged(self.server, 1)[0]['why'], 'agent')
        self.assertEqual([asked('onlyagent=Mozilla', a) for a in (browser, player, '')], [True, False, False])
        self.assertFalse(asked('notagent=Mozilla,refusestatus=428', browser, 428))
        # What it refuses for the name counts for no other limit.
        self.assertEqual([asked('notagent=Mozilla,refuseafter=1', a) for a in (browser, browser, player, player)],
                         [False, False, True, False])

    def test_a_link_runs_out_for_good_and_a_new_one_works(self):
        self.assertEqual(self.statuses('as/expires=1/big.bin', 1), [206])
        time.sleep(1.05)
        self.assertEqual(self.statuses('as/expires=1/big.bin', 2), [403, 403])
        self.assertEqual(self.statuses('as/expires=1,id=new/big.bin', 1), [206])
        # What is under way goes on, or is cut with it.
        self.assertEqual(self.answer('as/expires=1,id=a,connrate=4000/big.bin')[1:4:2], (MB, 'whole'))
        st, came, secs, end = self.answer('as/expires=1,expirescut=1,id=b,connrate=4000/big.bin')
        self.assertEqual((st, end), (206, 'short'))
        self.assertAlmostEqual(secs, 1, delta=0.3)

    def test_a_web_page_stands_in_the_film_s_place(self):
        st, h, body = self.server.get('as/page=0/big.bin', {'Range': 'bytes=100-199'})
        self.assertEqual((st, h['Content-Type'], h.get('Content-Range')), (200, 'text/html; charset=utf-8', None))
        self.assertTrue(body.startswith(b'<!DOCTYPE html>'))
        self.assertEqual(logged(self.server, 1)[-1]['why'], 'page')
        self.assertEqual(self.statuses('as/page=1/big.bin', 1), [206], 'the film until then')
        time.sleep(1.05)
        self.assertEqual(self.statuses('as/page=1/big.bin', 2), [200, 200])

    def test_only_some_parts_of_a_playlist_go_wrong(self):
        lacks = 'as/parts=1-3,errrate=1,errstatus=404/'
        self.assertEqual([self.server.get(lacks + name)[0] for name in ('hls/seg1.ts', 'hls/seg004.ts', 'big.bin')],
                         [404, 200, 200])
        breaks = 'as/parts=1-1,cut=1K/hls/'
        self.assertEqual([self.answer(breaks + name)[1] for name in ('seg1.ts', 'seg004.ts')], [1024, 4096])
        late = 'as/parts=1-3,partsfor=1,errrate=1,errstatus=404/hls/seg1.ts'
        self.assertEqual(self.server.get(late)[0], 404)
        time.sleep(1.05)
        self.assertEqual(self.server.get(late)[0], 200, 'it has come after all')
        for wrong in ('parts=5', 'parts=5-4'):
            self.assertEqual(self.server.get(f'as/{wrong}/big.bin')[0], 400)

    def test_a_connection_is_cut_once_or_again_and_again(self):
        self.assertEqual([self.answer('as/cut=100K/big.bin')[1::2] for _ in range(3)], [(102400, 'short')] * 3)
        self.assertEqual(self.answer('as/cut=100K/big.bin', 'bytes=0-102399')[1::2], (102400, 'whole'), 'a short answer')
        self.assertEqual([self.answer('as/cut=100K,cuts=2/big.bin')[1::2] for _ in range(3)],
                         [(102400, 'short')] * 2 + [(MB, 'whole')])
        self.assertEqual(self.answer('as/cut=0,cutreset=1/big.bin')[3], 'reset')

    def test_a_connection_goes_silent_and_stays_open(self):
        for _ in range(2):
            self.assertEqual(self.answer('as/silent=100K,silents=2/big.bin', limit=0.7)[1::2], (102400, 'silent'))
        self.assertEqual(self.answer('as/silent=100K,silents=2/big.bin')[1::2], (MB, 'whole'))
        # The host lets go of it when the client does.
        rows = lambda: [r for r in self.server.control('requests', since=0) if 'taken' in r]
        wait_for(lambda: len(rows()) == 2)

    def test_over_ipv6_all_is_the_same_but_for_a_link_that_is_silent_there(self):
        def ask(to, path, limit):
            with socket.create_connection((to, self.server.port), timeout=limit) as s:
                s.sendall(f'GET /{path} HTTP/1.1\r\nHost: a\r\nRange: bytes=0-9\r\n\r\n'.encode())
                try:
                    return s.recv(65536).split(b'\r\n')[0]
                except socket.timeout:
                    return 'silent'

        self.assertEqual(ask('::1', 'big.bin', 5), b'HTTP/1.1 206 Partial Content')
        self.assertEqual(ask('::1', 'as/silent6=1/big.bin', 0.7), 'silent')
        self.assertEqual(ask('127.0.0.1', 'as/silent6=1/big.bin', 5), b'HTTP/1.1 206 Partial Content')
        self.assertEqual([(r['path'], r['why']) for r in self.server.control('requests', since=0)],
                         [('/big.bin', None), ('/big.bin', 'silent6'), ('/big.bin', None)])

    def ask_on(self, s, path, part):
        """Asks for a part of a file on the open connection s: what came, b'' if the host has closed it."""
        s.sendall(f'GET /{path} HTTP/1.1\r\nHost: a\r\nRange: bytes={part}\r\n\r\n'.encode())
        got = b''
        while b'\r\n\r\n' not in got or len(got.split(b'\r\n\r\n', 1)[1]) < 100:
            more = s.recv(65536)
            if not more:
                break
            got += more
        return got

    def test_a_connection_that_has_rested_is_closed(self):
        path = 'as/rests=0.5/big.bin'
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s:
            for _ in range(3):
                self.assertIn(b' 206 ', self.ask_on(s, path, '0-99'), 'before it has rested')
                time.sleep(0.2)
            t0 = time.monotonic()
            self.assertEqual(s.recv(1), b'')
            self.assertAlmostEqual(time.monotonic() - t0, 0.3, delta=0.2)
        # A host without the switch keeps it.
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s:
            for _ in range(2):
                self.assertIn(b' 206 ', self.ask_on(s, 'big.bin', '0-99'))
                time.sleep(0.8)

    def test_a_connection_that_has_rested_stays_open_and_is_dead(self):
        path = 'as/rests=0.3,restsilent=1/big.bin'
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=1) as s:
            self.assertIn(b' 206 ', self.ask_on(s, path, '0-99'))
            time.sleep(0.6)
            with self.assertRaises(TimeoutError):
                self.ask_on(s, path, '0-99')
            self.assertEqual(self.answer(path, 'bytes=0-99')[:2], (206, 100), 'a new one')

    def test_a_connection_whose_client_takes_nothing_has_rested_too(self):
        # 40 MB don't fit into the buffers of both ends.
        server = Server(files={'film.bin': 40 * MB})
        self.addCleanup(server.close)
        for switches, end in (('rests=0.5', 'short'), ('rests=0.5,restsilent=1', 'silent')):
            with self.subTest(switches), socket.create_connection(('127.0.0.1', server.port), timeout=1) as s:
                s.sendall(f'GET /as/{switches}/film.bin HTTP/1.1\r\nHost: a\r\n\r\n'.encode())
                time.sleep(1.2)
                came, ended = 0, 'short'
                try:
                    while part := s.recv(1 << 20):
                        came += len(part)
                except TimeoutError:
                    ended = 'silent'
                self.assertEqual(ended, end)
                self.assertLess(came, 40 * MB)

    def together(self, *asked):
        """answer() for each of these, all at the same time, in their order."""
        with concurrent.futures.ThreadPoolExecutor(len(asked)) as pool:
            return list(pool.map(lambda a: self.answer(*a), asked))

    def test_a_line_is_shared_by_all_connections(self):
        # 256 KB at 1 MB/s: a quarter of a second alone, a half for each of two.
        path, part = 'as/line=1MB/big.bin', 'bytes=0-262143'
        self.assertAlmostEqual(self.answer(path, part)[2], 0.25, delta=0.1)
        for st, came, secs, _ in self.together((path, part), (path, part)):
            self.assertEqual((st, came), (206, 262144))
            self.assertAlmostEqual(secs, 0.5, delta=0.15)
        # Another link has a line of its own.
        mine, other = self.together((path, part), ('as/line=1MB,id=b/big.bin', part))
        self.assertAlmostEqual(mine[2], 0.25, delta=0.1)
        self.assertAlmostEqual(other[2], 0.25, delta=0.1)

    def test_only_the_first_connection_is_slow_and_those_beside_it_are_not(self):
        path = 'as/connrate=0.2MB,onlyfirst=1/big.bin'
        with concurrent.futures.ThreadPoolExecutor(1) as pool:
            first = pool.submit(self.answer, path, 'bytes=0-199999')
            wait_for(lambda: self.server.control('requests', since=0))
            time.sleep(0.1)
            self.assertLess(self.answer(path, 'bytes=0-199999')[2], 0.3)
            self.assertGreater(first.result()[2], 0.8)

    def test_a_link_gets_slow_after_so_many_bytes(self):
        # For good: 512 KB at once, and the other half at 0.5 MB/s, whichever connection asks for it.
        path = 'as/full=512K,then=0.5MB/big.bin'
        self.assertLess(self.answer(path, 'bytes=0-524287')[2], 0.3)
        for _ in range(2):
            self.assertAlmostEqual(self.answer(path, 'bytes=524288-786431')[2], 0.5, delta=0.15)
        # For a second only.
        path = 'as/full=512K,then=0.2MB,thenfor=1/big.bin'
        st, came, secs, _ = self.answer(path)
        self.assertEqual((st, came), (206, MB))
        self.assertAlmostEqual(secs, 1, delta=0.3)
        self.assertLess(self.answer(path)[2], 0.3)

    def test_a_connection_too_many_is_refused_or_waits(self):
        slow = 'connrate=1MB,maxconns=1'
        for busy, status in (('', 503), (',busystatus=429', 429)):
            path = f'as/{slow}{busy}/big.bin'
            with concurrent.futures.ThreadPoolExecutor(1) as pool:
                first = pool.submit(self.answer, path, 'bytes=0-499999')
                time.sleep(0.2)
                self.assertEqual(self.answer(path)[0], status)
                self.assertEqual(first.result()[1], 500000, 'the one that is there goes on')
            # The host lets go of it once its last bytes have had their time.
            wait_for(lambda: self.statuses(path, 1) == [206])
        one, two = self.together(*[(f'as/{slow},waits=3000/big.bin', 'bytes=0-499999')] * 2)
        self.assertEqual((one[:2], two[:2]), ((206, 500000),) * 2)

    def test_a_length_can_be_wrong_or_missing(self):
        def told(switches, headers=None):
            with contextlib.closing(http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=20)) as c:
                c.request('GET', f'/as/{switches}/big.bin', headers=headers or {})
                answer = c.getresponse()
                try:
                    came = len(answer.read())
                except http.client.IncompleteRead as e:
                    came = len(e.partial)
                return answer.status, answer.headers['Content-Length'], answer.headers['Content-Range'], came
        part = {'Range': 'bytes=1000000-'}
        self.assertEqual(told('length=%2B1K'), (200, str(MB + 1024), None, MB))
        self.assertEqual(told('length=%2B1K', part), (206, str(MB + 1024 - 1000000), f'bytes 1000000-{MB + 1023}/{MB + 1024}',
                                                    MB - 1000000))
        self.assertEqual(told('length=-1K'), (200, str(MB - 1024), None, MB - 1024))
        self.assertEqual(told('length=whole', part)[1:], (str(MB), f'bytes 1000000-{MB - 1}/{MB}', MB - 1000000))
        self.assertEqual(told('nolength=1'), (200, None, None, MB))
        self.assertEqual(told('nolength=1', part), (206, None, f'bytes 1000000-{MB - 1}/*', MB - 1000000))

    def test_each_request_is_sent_to_a_new_address_and_the_old_one_dies(self):
        def address():
            with contextlib.closing(http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=20)) as c:
                c.request('GET', '/as/redirect=1,moves=1/big.bin')
                answer = c.getresponse()
                self.assertEqual(answer.status, 302)
                return answer.headers['Location'].lstrip('/')
        old, new = address(), address()
        self.assertNotEqual(old, new)
        self.assertEqual(self.statuses(old, 2) + self.statuses(new, 1), [206] * 3)
        time.sleep(1.05)
        self.assertEqual(self.statuses(old, 1), [403])
        self.assertEqual(self.statuses(address(), 1), [206])
        self.assertEqual(self.statuses(old.rpartition('=')[0] + '=zz', 1), [403], 'one that it never gave')

    def test_a_host_hangs_up_on_a_request_without_an_end(self):
        path = 'as/noopenrange=1/big.bin'
        self.assertEqual(self.answer(path, 'bytes=0-')[3], 'nothing')
        self.assertEqual(self.answer(path, 'bytes=0-99')[:2], (206, 100))
        self.assertEqual(self.answer(path, 'bytes=-100')[:2], (206, 100))
        self.assertEqual(self.answer(path, None)[:2], (200, MB))
        path = 'as/noopenrange=1,openstatus=400/big.bin'
        self.assertEqual(self.answer(path)[0], 400)
        self.assertEqual(self.answer(path, 'bytes=0-99')[:2], (206, 100))

    def test_a_host_refuses_a_request_for_much(self):
        path = 'as/mostasked=1K/big.bin'
        for much in ('bytes=0-', 'bytes=0-1024', None):
            self.assertEqual(self.answer(path, much)[0], 403, much)
        for little in ('bytes=0-1023', f'bytes={MB - 1024}-', 'bytes=-1024'):
            self.assertEqual(self.answer(path, little)[:2], (206, 1024), little)
        self.assertEqual(self.answer('as/mostasked=1K,refusestatus=416/big.bin', 'bytes=0-')[0], 416)

    def test_several_at_once(self):
        # A slow start, a cut at each 300 KB, and a refusal after two requests.
        link = 'as/ramp=0.1-4MB,cut=300K,refuseafter=2/big.bin'
        for _ in range(2):
            st, came, secs, end = self.answer(link)
            self.assertEqual((st, came, end), (206, 300 << 10, 'short'))
            self.assertGreater(secs, 0.3)
        self.assertEqual(self.statuses(link, 1), [403])


class LongFilm(unittest.TestCase):
    """A film several times over (longfilm.py): what ffmpeg reads of it, through the server."""

    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.dir.cleanup)
        made = {}
        for name in ('film.mkv', 'film.mp4'):
            path = os.path.join(cls.dir.name, name)
            subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=25', '-f', 'lavfi',
                            '-i', 'sine=frequency=440:sample_rate=48000', '-t', '10', '-c:v', 'libx264', '-preset',
                            'veryfast', '-g', '50', '-c:a', 'aac', '-ac', '1', path], check=True)
            with open(path, 'rb') as f:
                made[name] = f.read()
        cls.server = Server(files=made)
        cls.addClassCleanup(cls.server.close)

    def url(self, switches, name):
        return f'http://127.0.0.1:{self.server.port}/as/{switches}/{name}'

    def packets(self, url, *args):
        out = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries', 'packet=pts_time,flags',
                              '-of', 'csv=p=0', *args, url], capture_output=True, text=True, timeout=30)
        self.assertEqual(out.stderr, '')
        return [line.split(',') for line in out.stdout.split()]

    def test_every_picture_comes_at_its_time(self):
        for name in ('film.mkv', 'film.mp4'):
            for index in ('front', 'end'):
                with self.subTest(name, index=index):
                    times = sorted(float(p[0]) for p in self.packets(self.url(f'long=4,index={index}', name)))
                    self.assertEqual(len(times), 1000)
                    steps = [b - a for a, b in zip(times, times[1:])]
                    self.assertGreater(min(steps), 0.03)
                    self.assertLess(max(steps), 0.12, 'the rounds follow one another')

    def test_a_jump_finds_its_picture(self):
        for name in ('film.mkv', 'film.mp4'):
            with self.subTest(name):
                url = self.url('long=6', name)
                first = self.packets(url, '-read_intervals', '47%+#1')[0]
                self.assertTrue(first[1].startswith('K'))
                self.assertAlmostEqual(float(first[0]), 46, delta=1.5)

    def test_its_index_leads_to_each_line_and_says_how_long_it_is_on(self):
        lines = ((1, 3), (4.2, 5), (7.5, 9))
        with tempfile.TemporaryDirectory() as own:
            path, said = os.path.join(own, 'lines.mkv'), os.path.join(own, 'lines.srt')
            with open(said, 'w') as f:
                f.write('\n'.join(f'{i}\n00:00:{a:06.3f} --> 00:00:{b:06.3f}\nline {i}\n'.replace('.', ',')
                                  for i, (a, b) in enumerate(lines, 1)))
            subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=25', '-i', said, '-t',
                            '10', '-c:v', 'libx264', '-preset', 'veryfast', '-g', '50', '-c:s', 'srt', path], check=True)
            for index in (None, 'front', 'bare'):
                with self.subTest(index=index), longfilm.open_film(path, 3, index) as film:
                    led = [cue for cue in self.cues(film.read(film.size)) if cue['track'] == 2]
                    self.assertEqual([round(cue['at'] / 1000, 1) for cue in led],
                                     [10 * k + a for k in range(3) for a, _ in lines])
                    for cue, (a, b) in zip(led, lines * 3):
                        self.assertEqual(cue['lasts'], None if index == 'bare' else round((b - a) * 1000))
                        self.assertEqual(cue['block'], None if index == 'bare' else (2, cue['at']))

    def cues(self, film):
        """A Matroska film's index: when, which track, for how long, and the track and the time of the block it leads to."""
        def parts(at, end):
            return list(longfilm.children(film, at, end))

        def told(at, end):
            return {i: int.from_bytes(film[p:p + n], 'big') for i, p, n in parts(at, end)}

        segment, = [(p, p + n) for i, p, n in parts(0, len(film)) if i == longfilm.SEGMENT]
        for i, p, n in parts(*segment):
            if i != longfilm.CUES:
                continue
            for _, q, m in parts(p, p + n):
                at = told(q, q + m)[longfilm.CUE_TIME]
                for j, r, o in parts(q, q + m):
                    if j != longfilm.CUE_PLACE:
                        continue
                    place, block = told(r, r + o), None
                    _, body = longfilm.vint(film, segment[0] + place[longfilm.CUE_CLUSTER], True)
                    size, body = longfilm.vint(film, body, False)
                    if (within := place.get(longfilm.CUE_IN_CLUSTER)) is not None:
                        kind, b = longfilm.vint(film, body + within, True)
                        _, b = longfilm.vint(film, b, False)
                        if kind == 0xA0:  # A group: the block is in it.
                            _, b = longfilm.vint(film, b, True)
                            _, b = longfilm.vint(film, b, False)
                        track, b = longfilm.vint(film, b, False)
                        block = track, told(body, body + 17)[longfilm.TIME] + int.from_bytes(film[b:b + 2], 'big', signed=True)
                    yield dict(at=at, track=place[longfilm.CUE_TRACK], lasts=place.get(longfilm.CUE_LASTS), block=block)

    def test_all_of_it_can_be_shown_and_heard(self):
        for name in ('film.mkv', 'film.mp4'):
            with self.subTest(name):
                out = subprocess.run(['ffmpeg', '-v', 'warning', '-xerror', '-i', self.url('long=3', name), '-f', 'null',
                                      '-'], capture_output=True, text=True, timeout=30)
                self.assertEqual((out.returncode, out.stderr), (0, ''))

    def test_its_pictures_come_as_evenly_as_in_the_film(self):
        # A player counts all pictures first when the length and the rate don't fit.
        for name in ('film.mkv', 'film.mp4'):
            with self.subTest(name):
                out = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries',
                                      'stream=r_frame_rate,avg_frame_rate', '-of', 'csv=p=0', self.url('long=7', name)],
                                     capture_output=True, text=True, timeout=30)
                self.assertEqual(out.stdout.strip(), '25/1,25/1')

    def test_its_length_is_what_it_says_and_parts_are_parts_of_it(self):
        for name in ('film.mkv', 'film.mp4'):
            with self.subTest(name):
                st, h, whole = self.server.get(f'as/long=3/{name}')
                self.assertEqual((st, int(h['Content-Length'])), (200, len(whole)))
                for a, b in ((0, 99), (len(whole) // 2 - 70000, len(whole) // 2 + 70000), (len(whole) - 5, len(whole) - 1)):
                    st, h, part = self.server.get(f'as/long=3/{name}', {'Range': f'bytes={a}-{b}'})
                    self.assertEqual((st, h['Content-Range']), (206, f'bytes {a}-{b}/{len(whole)}'))
                    self.assertEqual(part, whole[a:b + 1])

    def test_what_is_no_film_is_told(self):
        self.assertEqual(self.server.get('as/long=2/a.bin')[0], 400)
        self.assertEqual(self.server.get('as/long=2/none.mkv')[0], 404)


class Require(unittest.TestCase):
    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)

    def test_a_request_without_the_header_gets_403_and_says_which(self):
        self.server.control('require', header='Origin', value='http://qoe.test')
        self.assertEqual(self.server.get('a.bin')[0], 403)
        self.assertEqual(self.server.control('requests', since=0)[-1]['why'], 'require:Origin')
        self.assertEqual(self.server.get('a.bin', {'Origin': 'http://qoe.test'})[0], 200)

    def test_the_value_need_only_be_in_the_header(self):
        self.server.control('require', header='Cookie', value='qoe=1')
        self.assertEqual(self.server.get('a.bin', {'Cookie': 'x=2; qoe=1'})[0], 200)

    def test_control_calls_never_need_it(self):
        self.server.control('require', header='Origin', value='http://qoe.test')
        self.assertIsInstance(self.server.control('requests', since=0), list)

    def test_reset_drops_the_requirements(self):
        self.server.control('require', header='Origin', value='http://qoe.test')
        self.server.control('reset')
        self.assertEqual(self.server.get('a.bin')[0], 200)


class RequireExact(unittest.TestCase):
    """exact=1 (NP-05, Task 21): the header is the value and comes once, as a host that ties its links to the headers
    wants it. Without it the value need only be in the header, as above."""

    COOKIE = ('Cookie', 'qoe=a+b/c%20==; lang=de')

    def setUp(self):
        self.server = Server(files={'hls/master.m3u8': MASTER})
        self.addCleanup(self.server.close)
        self.server.control('require', header='Cookie', value=self.COOKIE[1], exact=1)

    def status(self, *headers, method='GET', path='/a.bin'):
        """The answer to a request with these headers alone, each sent as it stands: urllib sends a repeated one once,
        and http.client no line without a colon."""
        lines = (f'{method} {path} HTTP/1.0', *map(': '.join, headers), '', '')
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s, s.makefile('rb') as answer:
            s.sendall('\r\n'.join(lines).encode())
            return int(answer.read().split(None, 2)[1])

    def test_a_header_that_is_the_value_passes(self):
        self.assertEqual(self.status(self.COOKIE), 200)
        # A header's name has no case.
        self.assertEqual(self.status(('cookie', self.COOKIE[1])), 200)
        # Among the headers a client adds of its own.
        self.assertEqual(self.server.get('a.bin', dict([self.COOKIE]))[0], 200)

    def test_a_longer_or_changed_header_is_refused(self):
        right = self.COOKIE[1]
        for value in (f'{right}; x=2', f'x=2; {right}', f'{right};', right.upper(), right[:-1], ''):
            with self.subTest(value):
                self.assertEqual(self.status(('Cookie', value)), 403)

    def test_a_missing_header_is_refused_and_the_log_says_which(self):
        self.assertEqual(self.status(), 403)
        self.assertEqual(logged(self.server, 1)[0]['why'], 'require:Cookie')

    def test_a_header_sent_twice_is_refused_even_when_both_are_right(self):
        for other in (self.COOKIE, ('cookie', self.COOKIE[1]), ('Cookie', 'x=2'), ('Cookie', '')):
            with self.subTest(other):
                self.assertEqual(self.status(self.COOKIE, other), 403)
                self.assertEqual(self.status(other, self.COOKIE), 403)

    def test_a_line_that_is_no_header_hides_no_repeat(self):
        # Python's parser ends the headers at such a line, and drops an indented first one.
        spoilt = ((self.COOKIE, ('Cookie ', 'x=2'), ('Cookie', 'x=3')), (self.COOKIE, ('x=2',), ('Cookie', 'x=3')),
                  ((' Cookie', 'x=2'), self.COOKIE))
        for exact, status in ((1, 403), (0, 200)):
            self.server.control('require', header='Cookie', value=self.COOKIE[1], exact=exact)
            for headers in spoilt:
                with self.subTest(headers, exact=exact):
                    self.assertEqual(self.status(*headers), status)

    def test_it_holds_for_a_head_a_range_and_a_playlist_too(self):
        for method, path, others, right in (('HEAD', '/a.bin', (), 200),
                                            ('GET', '/a.bin', (('Range', 'bytes=0-9'),), 206),
                                            ('GET', '/hls/master.m3u8', (), 200)):
            with self.subTest(method=method, path=path, others=others):
                self.assertEqual(self.status(*others, method=method, path=path), 403)
                self.assertEqual(self.status(self.COOKIE, *others, method=method, path=path), right)

    def test_several_headers_are_required_at_once_each_in_its_own_way(self):
        referer, agent = ('Referer', 'http://qoe.test/watch?v=1&t=2'), ('User-Agent', 'before QoE/1 after')
        self.server.control('require', header='Referer', value=referer[1], exact=1)
        self.server.control('require', header='User-Agent', value='QoE/1')
        self.assertEqual(self.status(self.COOKIE, referer, agent), 200)
        self.assertEqual(self.status(self.COOKIE, ('Referer', referer[1] + '#t'), agent), 403)
        self.assertEqual(self.status(('Cookie', 'x=2'), referer, agent), 403)
        self.assertEqual(self.status(self.COOKIE, referer), 403)
        self.assertEqual([r['why'] for r in logged(self.server, 4)],
                         [None, 'require:Referer', 'require:Cookie', 'require:User-Agent'])

    def test_the_last_call_for_a_header_counts_and_exact_0_is_no_exact(self):
        self.server.control('require', header='Cookie', value='qoe=1', exact=0)
        self.assertEqual(self.status(('Cookie', 'x=2; qoe=1')), 200)

    def test_reset_drops_it(self):
        self.server.control('reset')
        self.assertEqual(self.status(), 200)


class ServerCookie(unittest.TestCase):
    def setUp(self):
        self.server = Server(files={'hls/master.m3u8': MASTER, 'hls/seg1.ts': 4096})
        self.addCleanup(self.server.close)

    def test_playlists_set_it_and_segments_need_it(self):
        self.server.control('cookie', name='cdn_tok', value='abc')
        st, h, _ = self.server.get('hls/master.m3u8')
        self.assertEqual((st, h.get('Set-Cookie')), (200, 'cdn_tok=abc; Path=/'))
        self.assertEqual(self.server.get('hls/seg1.ts')[0], 403)
        self.assertEqual(self.server.control('requests', since=0)[-1]['why'], 'cookie:cdn_tok')
        self.assertEqual(self.server.get('hls/seg1.ts', {'Cookie': 'cdn_tok=abc'})[0], 200)


class RowPath(unittest.TestCase):
    """Each row of the QoE test plays its media under a path of its own, /r/<tag>/X, served and logged as X: no row
    reads what a player's cache kept from another (P2 Part 2, Task 21)."""

    def setUp(self):
        self.server = Server(files={'hls/master.m3u8': MASTER, 'hls/seg1.ts': 4096})
        self.addCleanup(self.server.close)

    def test_a_rows_path_serves_the_shared_file_and_logs_it_without_the_row(self):
        st, _, body = self.server.get('r/start-hls-8M-1/hls/master.m3u8?qoe=start-hls-8M-1')
        self.assertEqual((st, body), (200, MASTER))
        self.assertEqual(self.server.control('requests', since=0)[-1]['path'], '/hls/master.m3u8?qoe=start-hls-8M-1')

    def test_a_redirect_keeps_the_rows_path(self):
        self.server.control('host', redirect=1)
        c = http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=5)
        self.addCleanup(c.close)
        c.request('GET', '/r/x-1/hls/seg1.ts')
        resp = c.getresponse()
        resp.read()
        self.assertEqual(resp.status, 302)
        self.assertRegex(resp.getheader('Location'), r'^/r/x-1/hls/seg1\.ts\?sig=\d+$')

    def test_a_signed_path_is_the_path_without_it(self):
        # The folder tells the test extension to sign (NP-05, Task 13); the server drops it, as it does a row's path.
        for path in ('signed/hls/master.m3u8', 'r/x-1/signed/hls/master.m3u8'):
            with self.subTest(path):
                st, _, body = self.server.get(path + '?qoe=x-1')
                self.assertEqual((st, body), (200, MASTER))
                self.assertEqual(self.server.control('requests', since=0)[-1]['path'], '/hls/master.m3u8?qoe=x-1')
        for path in ('signed', 'signedhls/master.m3u8', 'hls/signed/master.m3u8'):
            with self.subTest(path):
                self.assertEqual(self.server.get(path)[0], 404)

    def test_a_path_put_in_twice_or_the_wrong_way_round_is_no_path(self):
        # What a proxy would ask for that adds the row's path to an address that has it.
        for path in ('r/x-1/r/x-1/hls/master.m3u8', 'signed/signed/hls/master.m3u8',
                     'r/x-1/signed/r/x-1/signed/hls/master.m3u8', 'signed/r/x-1/hls/master.m3u8'):
            with self.subTest(path):
                self.assertEqual(self.server.get(path)[0], 404)

    def test_a_redirect_keeps_the_signed_folder(self):
        self.server.control('host', redirect=1)
        c = http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=5)
        self.addCleanup(c.close)
        c.request('GET', '/r/x-1/signed/hls/seg1.ts?qoe=x-1')
        resp = c.getresponse()
        resp.read()
        self.assertRegex(resp.getheader('Location'), r'^/r/x-1/signed/hls/seg1\.ts\?qoe=x-1&sig=\d+$')


def dns_query(name, kind=1, ident=0, flags=0x0100, count=1, group=1):
    """A DNS message that asks for name (RFC 1035, 4.1), with id 0 and recursion wanted as OkHttp writes it. Kind 1 is
    an IPv4 address and 28 an IPv6 one."""
    labels = b''.join(bytes([len(x)]) + x.encode() for x in name.split('.'))
    return struct.pack('>6H', ident, flags, count, 0, 0, 0) + labels + struct.pack('>B2H', 0, kind, group)


def dns_read(message):
    """A DNS answer as a careful client reads it: id, flags, [(name, type, class)] it answers and its records,
    [(name, type, class, TTL, data)]. Pointers are followed, and nothing may be left over."""
    def name(at):
        labels, end = [], None
        while message[at]:
            if message[at] < 64:
                labels.append(message[at + 1:at + 1 + message[at]].decode())
                at += 1 + message[at]
            else:
                end = end or at + 2
                at = int.from_bytes(message[at:at + 2], 'big') & 0x3fff
        return '.'.join(labels), end or at + 1

    ident, flags, asked, answered, *others = struct.unpack_from('>6H', message)
    at, questions, records = 12, [], []
    for _ in range(asked):
        text, at = name(at)
        questions.append((text, *struct.unpack_from('>2H', message, at)))
        at += 4
    for _ in range(answered):
        text, at = name(at)
        kind, group, ttl, size = struct.unpack_from('>2HIH', message, at)
        at += 10 + size
        records.append((text, kind, group, ttl, message[at - size:at]))
    if others != [0, 0] or at != len(message):
        raise AssertionError(f'{len(message) - at} bytes left over, {others} other records: {message.hex()}')
    return ident, flags, questions, records


class Dns(unittest.TestCase):
    """The origin's own resolver (NP-05, Task 21) knows the names /_control/doh taught it. The app's DohResolver alone
    asks it, for the CloudStream engine too (Task 15A), in the JSON form or in RFC 8484's."""

    NAME = 'qoe-origin.invalid'
    WIRE = 'application/dns-message'
    # What OkHttp 5.3.2's DnsOverHttps sends for NAME, recorded: an A and an AAAA question.
    OKHTTP = {1: 'AAABAAABAAAAAAAACnFvZS1vcmlnaW4HaW52YWxpZAAAAQAB',
              28: 'AAABAAABAAAAAAAACnFvZS1vcmlnaW4HaW52YWxpZAAAHAAB'}

    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)
        self.server.control('doh', name=self.NAME, address='10.0.2.2')

    def send(self, message, post, path='dns-query'):
        """The status, headers and body of the answer to message, sent as RFC 8484 has it."""
        if post:
            return self.server.get(path, {'Content-Type': self.WIRE}, message)
        return self.server.get(f"{path}?dns={base64.urlsafe_b64encode(message).rstrip(b'=').decode()}")

    def wire(self, message, post=False, path='dns-query'):
        """What the answer to message says."""
        status, headers, body = self.send(message, post, path)
        self.assertEqual((status, headers['Content-Type']), (200, self.WIRE))
        return dns_read(body)

    def json(self, query):
        """The status and body of the answer to a question in the JSON form."""
        status, headers, body = self.server.get(f'dns-query?{query}', {'Accept': 'application/dns-json'})
        self.assertEqual(headers['Content-Type'], 'application/dns-json')
        return status, json.loads(body)

    def test_okhttps_own_questions_are_answered_to_the_byte(self):
        name = b'\x0aqoe-origin\x07invalid\x00'
        a = bytes.fromhex('0000 8180 0001 0001 0000 0000') + name + bytes.fromhex(
            '0001 0001 c00c 0001 0001 0000003c 0004 0a000202')
        aaaa = bytes.fromhex('0000 8180 0001 0000 0000 0000') + name + bytes.fromhex('001c 0001')
        for kind, answer in ((1, a), (28, aaaa)):
            by_get = self.server.get(f'dns-query?dns={self.OKHTTP[kind]}')
            by_post = self.server.get('dns-query', {'Content-Type': self.WIRE}, base64.b64decode(self.OKHTTP[kind]))
            for status, headers, body in (by_get, by_post):
                self.assertEqual((status, headers['Content-Type'], body), (200, self.WIRE, answer))

    def test_the_question_in_a_get_has_no_padding(self):
        # RFC 8484, 4.1.1: its second example, which has the - of base64url and would end in ==.
        name = 'a.62characterlabel-makes-base64url-distinct-from-standard-base64.example.com'
        text = ('AAABAAABAAAAAAAAAWE-NjJjaGFyYWN0ZXJsYWJlbC1tYWtlcy1iYXNlNjR1cmwtZGlzdGluY3Qt'
                'ZnJvbS1zdGFuZGFyZC1iYXNlNjQHZXhhbXBsZQNjb20AAAEAAQ')
        for taught in (name, 'a.invalid', 'ab.invalid', 'abc.invalid'):
            self.server.control('doh', name=taught, address='10.0.2.2')
            with self.subTest(taught):
                self.assertEqual(self.wire(dns_query(taught))[3], [(taught, 1, 1, 60, bytes([10, 0, 2, 2]))])
        status, _, body = self.server.get(f'dns-query?dns={text}')
        self.assertEqual((status, dns_read(body)[2] if status == 200 else None), (200, [(name, 1, 1)]))
        for bad in (text + '==', text.replace('-', '%2B'), text.replace('-', '+'), text[:-1], text[:-1] + '*'):
            with self.subTest(bad):
                self.assertEqual(self.server.get(f'dns-query?dns={bad}')[0], 400)

    def test_the_json_form_says_the_address(self):
        asked = {'name': self.NAME, 'type': 1}
        answer = {'Status': 0, 'TC': False, 'RD': True, 'RA': True, 'AD': False, 'CD': False, 'Question': [asked],
                  'Answer': [{**asked, 'TTL': 60, 'data': '10.0.2.2'}]}
        for kind in ('&type=A', '&type=a', '&type=1', '&type=', ''):
            with self.subTest(kind):
                self.assertEqual(self.json(f'name={self.NAME}{kind}'), (200, answer))

    def test_ipv6_and_every_other_type_get_an_empty_answer(self):
        for kind in (28, 65, 16):
            with self.subTest(kind):
                self.assertEqual(self.wire(dns_query(self.NAME, kind)), (0, 0x8180, [(self.NAME, kind, 1)], []))
                _, answer = self.json(f'name={self.NAME}&type={kind}')
                self.assertEqual((answer['Status'], answer['Question'], answer.get('Answer')),
                                 (0, [{'name': self.NAME, 'type': kind}], None))
        self.assertEqual(self.json(f'name={self.NAME}&type=AAAA'), self.json(f'name={self.NAME}&type=28'))
        # Class 3 isn't the internet's.
        self.assertEqual(self.wire(dns_query(self.NAME, group=3)), (0, 0x8180, [(self.NAME, 1, 3)], []))

    def test_any_other_name_is_nxdomain(self):
        for name in ('other.invalid', 'invalid', f'www.{self.NAME}', f'{self.NAME}.x', 'localhost'):
            for kind in (1, 28):
                with self.subTest(name, kind=kind):
                    for post in (False, True):
                        self.assertEqual(self.wire(dns_query(name, kind), post), (0, 0x8183, [(name, kind, 1)], []))
                    status, answer = self.json(f'name={name}&type={kind}')
                    self.assertEqual((status, answer['Status'], answer['Question'], answer.get('Answer')),
                                     (200, 3, [{'name': name, 'type': kind}], None))
        # The whole name written as one label is another name: a client that forgets to split it must not get by.
        unsplit = dns_query('x').replace(b'\x01x', bytes([len(self.NAME)]) + self.NAME.encode())
        self.assertEqual(self.wire(unsplit)[1::2], (0x8183, []))

    def test_the_question_comes_back_as_it_was_asked(self):
        written = 'Qoe-Origin.INVALID'
        # Recursion not wanted, then wanted with checking disabled: both flags go back as they came.
        for flags, back in ((0, 0x8080), (0x0110, 0x8190)):
            self.assertEqual(self.wire(dns_query(written, ident=0xBEEF, flags=flags)),
                             (0xBEEF, back, [(written, 1, 1)], [(written, 1, 1, 60, bytes([10, 0, 2, 2]))]))
        for name in (written, written + '.'):
            _, answer = self.json(f'name={name}&type=A')
            self.assertEqual((answer['Question'][0]['name'], answer['Answer'][0]['name'], answer['Answer'][0]['data']),
                             (name, name, '10.0.2.2'))

    def test_a_question_with_edns_is_answered_without_it(self):
        # One additional record, OPT (RFC 6891), as resolvers in browsers send it: 1,232 bytes, no options.
        whole = dns_query(self.NAME)
        edns = whole[:11] + bytes([1]) + whole[12:] + bytes.fromhex('00 0029 04d0 00000000 0000')
        self.assertEqual(self.wire(edns), self.wire(whole))

    def test_names_are_taught_one_by_one_and_again(self):
        self.server.control('doh', name='Second.invalid.', address='127.0.0.1')
        self.server.control('doh', name=self.NAME.upper(), address='10.211.55.2')
        self.assertEqual([self.json(f'name={n}')[1]['Answer'][0]['data'] for n in ('second.invalid', self.NAME)],
                         ['127.0.0.1', '10.211.55.2'])

    def test_only_a_host_name_and_an_ipv4_address_are_taught(self):
        answer = self.server.control('doh', name='second.invalid', address='127.0.0.1')
        self.assertEqual((answer['ok'], answer['cmd']), (True, 'doh'))
        for address in ('', 'abc', '10.0.2', '127.1', '10.0.2.256', '10.0.2.9:80', ' 10.0.2.9', '::1', 'localhost'):
            with self.subTest(address):
                answer = self.server.control('doh', name=self.NAME, address=address)
                self.assertEqual((answer['ok'], bool(answer['why'])), (False, True))
        for name in ('', '.', 'a..b', '.a', f'http://{self.NAME}', f'{self.NAME}:18081', 'x' * 64, 'ab.' * 85):
            with self.subTest(name):
                answer = self.server.control('doh', name=name, address='10.0.2.9')
                self.assertEqual((answer['ok'], answer['why'][:15]), (False, 'not a host name'))
        self.assertEqual(self.json(f'name={self.NAME}')[1]['Answer'][0]['data'], '10.0.2.2')

    def test_a_broken_or_empty_question_gets_400(self):
        whole = dns_query(self.NAME)
        broken = {f'cut off after {n}': whole[:n] for n in range(len(whole))}
        broken.update({
            'no question': dns_query(self.NAME, count=0), 'two, one of them there': dns_query(self.NAME, count=2),
            'two': dns_query(self.NAME, count=2) + whole[12:], 'two, one of them counted': whole + whole[12:],
            'a byte left over': whole + bytes(1), 'an answer': dns_query(self.NAME, flags=0x8180),
            'no query': dns_query(self.NAME, flags=0x1100), 'no name': whole[:12] + bytes([0, 0, 1, 0, 1]),
            'a name that points to itself': whole[:23] + bytes([0xc0, 12]) + whole[-4:],
            'a name with no zero byte at its end': whole[:23] + bytes([0x40]) + whole[-4:],
            'a name of 257 bytes': dns_query('.'.join(['x' * 63] * 4))})
        for why, message in broken.items():
            for post in (False, True):
                with self.subTest(why, post=post):
                    self.assertEqual(self.send(message, post)[0], 400)
        known = f'name={self.NAME}'
        for query in ('', 'dns', 'type=A', 'name=', 'name=.', 'name=a..b', 'name=qoe+origin.invalid', 'name=%C3%BC.x',
                      f'name={"x" * 64}.invalid', f'{known}&{known}', f'{known}&type=A&type=AAAA',
                      *(f'{known}&type={kind}' for kind in ('X', '0', '-1', '65536', '1.0', '%C2%B2', '9' * 5000)),
                      f'dns={self.OKHTTP[1]}&dns={self.OKHTTP[28]}'):
            with self.subTest(query[:60]):
                self.assertEqual(self.server.get(f'dns-query?{query}')[0], 400)
        last = self.server.control('requests', since=0)[-1]
        self.assertEqual((last['status'], last['why'], last['dns']), (400, 'question', None))
        self.assertEqual(len(self.wire(whole)[3]), 1)

    def test_the_longest_name_is_answered_and_a_longer_one_is_broken(self):
        # 253 letters, 255 bytes in a message (RFC 1035, 2.3.4).
        longest = '.'.join(['x' * 63] * 3 + ['y' * 61])
        self.assertTrue(self.server.control('doh', name=longest, address='10.0.2.2')['ok'])
        self.assertEqual(self.wire(dns_query(longest))[3], [(longest, 1, 1, 60, bytes([10, 0, 2, 2]))])
        self.assertEqual(self.json(f'name={longest}.')[1]['Status'], 0)
        self.assertFalse(self.server.control('doh', name=longest + 'y', address='10.0.2.2')['ok'])
        self.assertEqual(self.send(dns_query(longest + 'y'), post=True)[0], 400)
        self.assertEqual(self.server.get(f'dns-query?name={longest}y')[0], 400)

    def test_a_post_that_says_no_length_a_question_can_have_gets_400(self):
        for length in (None, 'abc', '-36', '65536', '9' * 5000):
            with self.subTest(str(length)[:9]):
                c = http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=5)
                try:
                    c.putrequest('POST', '/dns-query')
                    c.putheader('Content-Type', self.WIRE)
                    if length:
                        c.putheader('Content-Length', length)
                    c.endheaders()
                    # No body follows: the answer mustn't wait for one, and whatever came would be read as a request.
                    resp = c.getresponse()
                    resp.read()
                    self.assertEqual((resp.status, resp.getheader('Connection')), (400, 'close'))
                finally:
                    c.close()

    def test_a_post_of_another_content_type_gets_415(self):
        whole = dns_query(self.NAME)
        for kind in ('application/json', 'application/x-www-form-urlencoded', 'text/plain'):
            self.assertEqual(self.server.get('dns-query', {'Content-Type': kind}, whole)[0], 415)
        self.assertEqual(self.server.get('dns-query', {'Content-Type': 'Application/DNS-Message; x=1'}, whole)[0], 200)
        # Only the resolver takes one: a file has no POST.
        self.assertEqual(self.server.get('a.bin', {'Content-Type': self.WIRE}, whole)[0], 404)

    def test_one_connection_carries_one_question_after_another(self):
        c = http.client.HTTPConnection('127.0.0.1', self.server.port, timeout=5)
        self.addCleanup(c.close)
        for method, path, body in (('POST', '/dns-query', dns_query(self.NAME)), ('POST', '/dns-query', dns_query('x')),
                                   ('GET', f'/dns-query?dns={self.OKHTTP[28]}', None), ('GET', '/a.bin', None)):
            c.request(method, path, body, {'Content-Type': self.WIRE} if body else {})
            resp = c.getresponse()
            resp.read()
            # http.client lets go of its socket when an answer ends the connection.
            self.assertEqual((resp.status, c.sock is None), (200, False))

    def test_head_gets_the_headers_alone(self):
        with socket.create_connection(('127.0.0.1', self.server.port), timeout=5) as s:
            s.sendall(f'HEAD /dns-query?name={self.NAME} HTTP/1.1\r\nConnection: close\r\n\r\n'.encode())
            answer = b''.join(iter(lambda: s.recv(65536), b''))
        self.assertRegex(answer, rb'(?s)^HTTP/1\.1 200 .*Content-Length: \d\d+\r\n\r\n$')

    def test_nothing_that_holds_the_media_up_holds_an_answer_up(self):
        self.server.control('require', header='Origin', value='http://qoe.test', exact=1)
        self.server.control('host', ttfb=60000, redirect=1, errrate=1, errpaths='.')
        self.server.control('rate', kbps=1)
        for cmd in ('stall', 'status', 'drop'):
            self.server.control(cmd, secs=60)
        with self.assertRaises(OSError):
            self.server.get('a.bin')
        for post in (False, True):
            self.assertEqual(len(self.wire(dns_query(self.NAME), post)[3]), 1)
        self.assertEqual(self.json(f'name={self.NAME}')[1]['Status'], 0)
        self.assertEqual(self.json('name=other.invalid')[1]['Status'], 3)
        self.assertEqual(self.server.get('_fixture/SkyStreamTest.cs3')[0], 200)

    def test_the_log_says_which_host_was_named_and_which_name_was_asked_for(self):
        self.server.get('a.bin', {'Host': f'{self.NAME}:{self.server.port}'})
        self.wire(dns_query('Other.invalid', 28), path='r/x-1/dns-query')
        self.wire(dns_query(self.NAME), post=True, path='r/x-1/dns-query')
        self.json(f'name={self.NAME}&type=AAAA&qoe=x-1')
        here = f'127.0.0.1:{self.server.port}'
        rows = self.server.control('requests', since=0)
        self.assertEqual([(r['method'], r['path'].split('?')[0], r['status'], r['host'], r['dns']) for r in rows], [
            ('GET', '/a.bin', 200, f'{self.NAME}:{self.server.port}', None),
            ('GET', '/dns-query', 200, here, {'name': 'Other.invalid', 'type': 28}),
            ('POST', '/dns-query', 200, here, {'name': self.NAME, 'type': 1}),
            ('GET', '/dns-query', 200, here, {'name': self.NAME, 'type': 28}),
        ])

    def test_reset_forgets_the_names_and_leaves_the_log(self):
        self.json(f'name={self.NAME}')
        self.server.control('reset')
        self.assertEqual(self.json(f'name={self.NAME}')[1]['Status'], 3)
        self.assertEqual(self.wire(dns_query(self.NAME))[1], 0x8183)
        # An outage row resets the link in its middle and reads its requests afterwards.
        self.assertEqual([r['dns']['name'] for r in self.server.control('requests', since=0)], [self.NAME] * 3)

    def test_the_report_takes_no_question_for_a_rows_read(self):
        import report
        self.server.get(f'r/x-1/dns-query?qoe=x-1&name={self.NAME}')
        self.server.get('_fixture/SkyStreamTest.cs3')
        self.assertEqual(report.row_traffic(self.server.log), {})
        self.server.get('r/x-1/a.bin?qoe=x-1')
        self.assertEqual(list(report.row_traffic(self.server.log)), ['x-1'])


class Fixture(unittest.TestCase):
    """SkyStream's own test extension at /_fixture/SkyStreamTest.cs3 (NP-05, Task 21), for the app under test."""

    PATH = '_fixture/SkyStreamTest.cs3'

    def test_run_sh_hands_the_app_its_address(self):
        with open(os.path.join(HERE, 'run.sh')) as f:
            defines = re.findall(r'"--dart-define=CS3_TEST_EXTENSION=http://\$host:\$port/([^"]+)"', f.read())
        self.assertEqual(defines, [self.PATH])
        server = Server()
        self.addCleanup(server.close)
        status, headers, body = server.get(self.PATH)
        self.assertEqual((status, headers['Content-Type'], body[:2]), (200, 'application/octet-stream', b'PK'))

    def test_it_is_read_from_the_tree_at_each_request(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        here = os.path.join(tree.name, 'tool', 'qoe')
        file = os.path.join(tree.name, 'packages', 'cs3_engine', 'engine', 'test-fixtures', 'SkyStreamTest.cs3')
        for folder in (here, os.path.dirname(file)):
            os.makedirs(folder)
        for name in ('server.py', 'triggers.py', 'switches.py', 'longfilm.py'):
            shutil.copy(os.path.join(HERE, name), here)
        server = Server(here=here)
        self.addCleanup(server.close)
        self.assertEqual(server.get(self.PATH)[0], 404)
        for build in (b'PK one', b'PK another'):
            with open(file, 'wb') as f:
                f.write(build)
            self.assertEqual(server.get(self.PATH)[::2], (200, build))


class PhpPlaylist(unittest.TestCase):
    def setUp(self):
        self.server = Server(files={'hls/master.m3u8': MASTER})
        self.addCleanup(self.server.close)

    def test_a_php_address_serves_its_playlist_as_text_plain(self):
        st, h, body = self.server.get('hls/master.php?x=1')
        self.assertEqual((st, h.get('Content-Type'), body), (200, 'text/plain', MASTER))


class ContentTypes(unittest.TestCase):
    """What a player goes by when an address says too little; most of these are files of mkaccept.sh's set."""

    def test_each_kind_of_file_has_the_type_players_know(self):
        wanted = {'a.m3u8': 'application/vnd.apple.mpegurl', 'a.ts': 'video/mp2t', 'a.mpd': 'application/dash+xml',
                  'a.m4s': 'video/iso.segment', 'a.mp4': 'video/mp4', 'a.mkv': 'video/x-matroska',
                  'a.srt': 'application/x-subrip', 'a.ass': 'text/x-ssa', 'a.json': 'application/json',
                  'a.m4a': 'audio/mp4',
                  # An HLS key and picture subtitles have none of their own.
                  'a.bin': 'application/octet-stream', 'a.sup': 'application/octet-stream'}
        server = Server(files={name: b'x' for name in wanted})
        self.addCleanup(server.close)
        self.assertEqual({name: server.head(name)[1].get('Content-Type') for name in wanted}, wanted)


class LiveFeeds(unittest.TestCase):
    """/_control/live and live.sh, on a stand-in for ffmpeg that has the encoders in $ENCODERS and writes down the
    feed it was asked for."""

    def asked(self, kind, encoders):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        asked = os.path.join(folder.name, 'asked')
        with open(os.path.join(folder.name, 'ffmpeg'), 'w') as f:
            f.write('#!/bin/bash\n[[ "$*" != *-encoders* ]] || { echo "$ENCODERS"; exit; }\n'
                    'echo "$*" > "$ASKED.part" && mv "$ASKED.part" "$ASKED"\n')
        os.chmod(f.name, 0o755)
        server = Server(env={'PATH': f'{folder.name}:{os.environ["PATH"]}', 'ENCODERS': encoders, 'ASKED': asked})
        self.addCleanup(server.close)
        self.assertTrue(server.control('live', kind=kind)['ok'])
        wait_for(lambda: os.path.exists(asked))
        with open(asked) as f:
            return f.read()

    def test_the_plain_the_long_and_the_hevc_channel(self):
        mac, linux = 'h264_videotoolbox hevc_videotoolbox libx264 libx265', 'libx264 libx265'
        for kind, encoders, encoder, window in (
                ('hls', mac, 'h264_videotoolbox', 6), ('hls', linux, 'libx264', 6),
                ('hls-long', mac, 'h264_videotoolbox', 30),
                ('hls-hevc', mac, 'hevc_videotoolbox', 6), ('hls-hevc', linux, 'libx265', 6)):
            with self.subTest(f'{kind} with {encoders}'):
                words = self.asked(kind, encoders)
                self.assertIn(f' -c:v {encoder} ', words)
                self.assertIn(f' -hls_list_size {window} ', words)
                self.assertIn(' live/seg%05d.ts live/index.m3u8', words)


class Tls(unittest.TestCase):
    """The TLS 1.3-only port (P2 Part 1, Task 3) on a CA from mkca.sh."""

    @classmethod
    def setUpClass(cls):
        if not shutil.which('openssl') or not ssl.HAS_TLSv1_3:
            raise unittest.SkipTest('needs openssl and an ssl module with TLS 1.3')
        cls.ca = tempfile.TemporaryDirectory()
        subprocess.run(['bash', os.path.join(HERE, 'mkca.sh'), cls.ca.name], check=True, capture_output=True)

    @classmethod
    def tearDownClass(cls):
        cls.ca.cleanup()

    def setUp(self):
        self.tls_port = free_port()
        self.server = Server(args=['--tls-port', str(self.tls_port), '--tls-cert', os.path.join(self.ca.name, 'leaf.pem'),
                                   '--tls-key', os.path.join(self.ca.name, 'leaf.key')])
        self.addCleanup(self.server.close)

    def trusting(self, maximum=None):
        ctx = ssl.create_default_context(cafile=os.path.join(self.ca.name, 'ca.pem'))
        if maximum:
            ctx.maximum_version = maximum
        return ctx

    def fetch(self, ctx):
        with urllib.request.urlopen(f'https://127.0.0.1:{self.tls_port}/a.bin', context=ctx, timeout=5) as resp:
            return resp.status

    def handshakes(self):
        wait_for(lambda: self.server.control('tls', since=0)['handshakes'])
        return self.server.control('tls', since=0)['handshakes']

    def test_the_tls_port_speaks_tls13_only(self):
        self.assertEqual(self.fetch(self.trusting()), 200)
        self.assertEqual([(h['ok'], h['version']) for h in self.handshakes()], [(True, 'TLSv1.3')])

    def test_a_tls12_client_is_refused_and_logged_as_protocol(self):
        with self.assertRaises((ssl.SSLError, urllib.error.URLError)):
            self.fetch(self.trusting(ssl.TLSVersion.TLSv1_2))
        last = self.handshakes()[-1]
        self.assertEqual((last['ok'], last['class']), (False, 'protocol'))

    def test_a_client_without_the_ca_is_logged_as_trust(self):
        with self.assertRaises((ssl.SSLError, urllib.error.URLError)):
            self.fetch(ssl.create_default_context())
        last = self.handshakes()[-1]
        self.assertEqual((last['ok'], last['class']), (False, 'trust'))

    def test_the_tls_port_shares_the_link_and_its_controls(self):
        self.server.control('status', code=503, secs=10)
        with self.assertRaises(urllib.error.HTTPError) as caught:
            self.fetch(self.trusting())
        caught.exception.close()
        self.assertEqual(caught.exception.code, 503)
        self.assertEqual(self.server.control('requests', since=0)[-1]['tls'], 'TLSv1.3')

    def test_the_tls_port_serves_the_resolver_the_signed_folder_and_the_extension(self):
        self.server.control('doh', name='qoe-origin.invalid', address='127.0.0.1')
        paths = ('dns-query?name=qoe-origin.invalid', f'dns-query?dns={Dns.OKHTTP[1]}', 'signed/a.bin', Fixture.PATH)
        for path in paths:
            with self.subTest(path), urllib.request.urlopen(f'https://127.0.0.1:{self.tls_port}/{path}', timeout=5,
                                                            context=self.trusting()) as resp:
                self.assertEqual(resp.status, 200)
        self.assertEqual([r['tls'] for r in self.server.control('requests', since=0)], ['TLSv1.3'] * len(paths))

    def test_without_a_tls_port_the_tls_control_says_so(self):
        server = Server()
        self.addCleanup(server.close)
        answer = server.control('tls')
        self.assertEqual((answer['ok'], answer['why']), (False, 'no tls port'))

    def test_the_ca_signs_for_the_suites_addresses_only(self):
        ca, leaf = os.path.join(self.ca.name, 'ca.pem'), os.path.join(self.ca.name, 'leaf.pem')
        for ip in ('127.0.0.1', '10.0.2.2', '10.211.55.2'):
            ok = subprocess.run(['openssl', 'verify', '-CAfile', ca, '-verify_ip', ip, leaf], capture_output=True)
            self.assertEqual(ok.returncode, 0, ip)
        # A leaf the same CA signs for an address outside the constraints fails to verify.
        with tempfile.TemporaryDirectory() as d:
            key, csr, ext, bad = (os.path.join(d, n) for n in ('bad.key', 'bad.csr', 'bad.ext', 'bad.pem'))
            subprocess.run(['openssl', 'ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', key], check=True)
            subprocess.run(['openssl', 'req', '-new', '-key', key, '-subj', '/CN=lan', '-out', csr], check=True)
            with open(ext, 'w') as f:
                f.write('subjectAltName=IP:192.168.1.5\n')
            subprocess.run(['openssl', 'x509', '-req', '-in', csr, '-CA', ca, '-CAkey', os.path.join(self.ca.name, 'ca.key'),
                            '-CAcreateserial', '-CAserial', os.path.join(d, 'ca.srl'), '-days', '1', '-extfile', ext,
                            '-out', bad], check=True, capture_output=True)
            refused = subprocess.run(['openssl', 'verify', '-CAfile', ca, '-verify_ip', '192.168.1.5', bad],
                                     capture_output=True)
            self.assertNotEqual(refused.returncode, 0)

    def test_the_vms_ca_has_no_constraint_that_darts_tls_refuses(self):
        with tempfile.TemporaryDirectory() as d:
            subprocess.run(['bash', os.path.join(HERE, 'mkca.sh'), d, 'vm'], check=True, capture_output=True)
            text = subprocess.run(['openssl', 'x509', '-in', os.path.join(d, 'ca.pem'), '-noout', '-text'],
                                  check=True, capture_output=True, text=True).stdout
        constraints = text.split('Name Constraints: critical')[1].split('Signature')[0]
        self.assertIn('DNS:qoe.test', constraints)
        self.assertNotIn('IP:', constraints)


class Status(unittest.TestCase):
    def setUp(self):
        self.server = Server()
        self.addCleanup(self.server.close)

    def test_a_status_window_answers_every_request_with_its_code(self):
        self.server.control('status', code=503, secs=30, retryAfter=4)
        status, headers, body = self.server.get('a.bin', {'Range': 'bytes=0-1023'})
        self.assertEqual((status, headers['Retry-After'], body), (503, '4', b''))
        self.server.control('status', code=403, secs=30)
        status, headers, _ = self.server.get('a.bin')
        # The later window wins while both are open, as a server changing its mind does.
        self.assertEqual((status, headers['Retry-After']), (403, None))
        self.assertEqual([r['status'] for r in self.server.control('requests', since=0)], [503, 403])

    def test_a_status_window_ends(self):
        self.server.control('status', code=503, secs=0.3)
        time.sleep(0.5)
        self.assertEqual(self.server.get('a.bin')[0], 200)

    def test_reset_ends_a_status_window(self):
        self.server.control('status', code=503, secs=30)
        self.server.control('reset', kbps=0)
        self.assertEqual(self.server.get('a.bin')[0], 200)


class Offline(unittest.TestCase):
    """The offline mode takes the run's phone emulator off its network through adb; here adb is a script that records
    what it was asked and reports Wi-Fi off and mobile data on, as run.sh leaves a phone emulator."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.calls = os.path.join(self.dir.name, 'calls')
        adb = os.path.join(self.dir.name, 'adb')
        with open(adb, 'w') as f:
            f.write('#!/bin/sh\necho "$*" >> "$ADB_CALLS"\n'
                    'case "$*" in *mobile_data*) echo 1 ;; *wifi_on*) echo 0 ;; esac\n')
        os.chmod(adb, 0o755)
        self.env = {'QOE_ADB': adb, 'ADB_CALLS': self.calls}

    def test_offline_takes_the_device_off_its_network_and_puts_back_what_it_had(self):
        server = Server({**self.env, 'QOE_ADB_SERIAL': 'emulator-5554', 'QOE_ADB_TELEPHONY': '1'})
        self.addCleanup(server.close)
        answer = server.control('offline', secs=0.5)
        self.assertEqual((answer['ok'], answer['delayMs']), (True, 1000))
        time.sleep(0.5)
        # The answer is on its way to the device before it goes: nothing yet.
        self.assertFalse(os.path.exists(self.calls))
        wait_for(lambda: 'offline-off' in server.marks())
        with open(self.calls) as f:
            calls = f.read().splitlines()
        self.assertEqual(calls, [
            '-s emulator-5554 shell settings get global wifi_on',
            '-s emulator-5554 shell settings get global mobile_data',
            '-s emulator-5554 shell svc data disable',
            '-s emulator-5554 shell svc wifi disable',
            '-s emulator-5554 shell svc data enable',
        ])
        self.assertEqual(server.marks(), ['offline', 'offline-on', 'offline-off'])

    def test_without_a_device_offline_says_why_and_does_nothing(self):
        server = Server({**self.env, 'QOE_ADB_SERIAL': ''})
        self.addCleanup(server.close)
        answer = server.control('offline', secs=1)
        self.assertFalse(answer['ok'])
        self.assertIn('no Android device', answer['why'])
        time.sleep(1.5)
        self.assertFalse(os.path.exists(self.calls))

    def test_a_television_has_no_cellular_link_to_cut(self):
        # Every emulator now hands the server its serial; telephony marks the phone.
        server = Server({**self.env, 'QOE_ADB_SERIAL': 'emulator-5554'})
        self.addCleanup(server.close)
        answer = server.control('offline', secs=1)
        self.assertFalse(answer['ok'])
        self.assertIn('the phone emulator only', answer['why'])
        time.sleep(1.5)
        self.assertFalse(os.path.exists(self.calls))

    def test_a_real_phone_stays_on_its_network(self):
        # Every app on it reaches the server through adb reverse.
        server = Server({**self.env, **REAL})
        self.addCleanup(server.close)
        answer = server.control('offline', secs=1)
        self.assertFalse(answer['ok'])
        self.assertIn('on a real phone every app could ask for it', answer['why'])
        time.sleep(1.5)
        self.assertFalse(os.path.exists(self.calls))


# The stand-ins. Each records its arguments in CALLS and answers the reads as the devices did in research B's probes.
ADB = r'''#!/bin/sh
echo "$*" >> "CALLS"
case "$*" in
  *pidof*) echo 4242 ;;
  *'dumpsys activity activities'*) echo '  topResumedActivity=ActivityRecord{1 u0 dev.akash.skystream.preview/dev.akash.skystream.MainActivity t9}' ;;
  *'dumpsys activity processes'*) echo '    curProcState=2 mRepProcState=2'; echo '    isPendingFreeze=false isFrozen=false' ;;
  *'dumpsys power'*) echo '  mWakefulness=Awake' ;;
  *'dumpsys connectivity'*) echo 'Active default network: 113' ;;
  *'settings get global'*) echo 0 ;;
  *'wm size'*) echo 'Physical size: 1080x2400' ;;
  *'am start'*) echo 'Warning: Activity not started, its current task has been brought to the front' ;;
  *gsm*) echo OK ;;
esac
'''
XCRUN = r'''#!/bin/sh
echo "$*" >> "CALLS"
case "$*" in
  *'launchctl list'*) printf '4343\t0\tUIKitApplication:dev.akash.skystream.preview[1a2b][rb-legacy]\n' ;;
  *' launch '*) echo "$4: 4343" ;;
esac
'''
# FAILS holds how many more resumes fail.
PRLCTL = r'''#!/bin/sh
echo "$*" >> "CALLS"
case "$1" in
  status) echo "VM $2 exist running" ;;
  resume) n=$(cat "FAILS" 2>/dev/null || echo 0)
          if [ "$n" -gt 0 ]; then echo $((n - 1)) > "FAILS"; echo 'Unable to resume the VM' >&2; exit 1; fi ;;
esac
'''
PHONE = {'QOE_ADB_SERIAL': 'emulator-5554', 'QOE_ADB_TELEPHONY': '1'}
TV = {'QOE_ADB_SERIAL': 'emulator-5554'}
REAL = {'QOE_ADB_SERIAL': 'PHONE1', 'QOE_ADB_TELEPHONY': '1', 'QOE_ADB_REAL': '1'}
SIM = {'QOE_SIM_UDID': '5A0C0F2E-1111-4222-8333-944455556666'}
VM = {'QOE_PRL_VM': 'Windows 11'}


class Tools:
    """adb, xcrun and prlctl stand-ins in a folder of the test's own."""

    def __init__(self, test):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.dir.cleanup)
        self.calls = os.path.join(self.dir.name, 'calls')
        self.fails = os.path.join(self.dir.name, 'fails')
        self.env = {'QOE_TRIGGER_SETTLE': '0.01'}
        for name, var, body in (('adb', 'QOE_ADB', ADB), ('xcrun', 'QOE_XCRUN', XCRUN), ('prlctl', 'QOE_PRLCTL', PRLCTL)):
            path = os.path.join(self.dir.name, name)
            with open(path, 'w') as f:
                f.write(body.replace('CALLS', self.calls).replace('FAILS', self.fails))
            os.chmod(path, 0o755)
            self.env[var] = path

    def actions(self):
        """What the tools were asked to do, the reads of the device's state left out."""
        if not os.path.exists(self.calls):
            return []
        with open(self.calls) as f:
            calls = f.read().splitlines()
        reads = ('pidof', 'dumpsys', 'settings get', 'wm size', 'launchctl')
        return [c for c in calls if not any(r in c for r in reads) and not c.startswith('status ')]


def wait_done(read, limit=10):
    """The steps once the trigger's done step is in them."""
    deadline = time.time() + limit
    while time.time() < deadline:
        steps = read()
        if any(s['step'] == 'done' for s in steps):
            return steps
        time.sleep(0.05)
    raise AssertionError(f'no done step in {limit} s: {read()}')


HOME = '-s emulator-5554 shell input keyevent KEYCODE_HOME'
SLEEP = '-s emulator-5554 shell input keyevent KEYCODE_SLEEP'
AM_START = '-s emulator-5554 shell am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity'
WAKE = ['-s emulator-5554 shell input keyevent KEYCODE_WAKEUP', '-s emulator-5554 shell wm dismiss-keyguard']
RECENTS = ['-s emulator-5554 shell input keyevent KEYCODE_APP_SWITCH', '-s emulator-5554 shell input tap 540 1200']
U = SIM['QOE_SIM_UDID']
# Every trigger: the device it runs on, and its commands in order (research B, section 2.2).
EXPECTED = {
    'home': (PHONE, [HOME, AM_START]),
    'home-paused': (PHONE, [HOME, AM_START]),
    'tv-home': (TV, [HOME, AM_START]),
    'recents': (PHONE, [HOME, *RECENTS]),
    'frozen': (PHONE, [HOME, *RECENTS]),
    'screen': (PHONE, [SLEEP, *WAKE]),
    'standby': (TV, [SLEEP, *WAKE]),
    'doze-standin': (PHONE, [SLEEP, *WAKE]),
    'call': (PHONE, ['-s emulator-5554 emu gsm call 5551234', '-s emulator-5554 emu gsm cancel 5551234']),
    'pip': (PHONE, [AM_START]),
    'pip-home': (PHONE, [HOME, AM_START]),
    'pip-drop': (PHONE, [AM_START]),
    'airplane': (PHONE, ['-s emulator-5554 shell cmd connectivity airplane-mode enable',
                         '-s emulator-5554 shell cmd connectivity airplane-mode disable']),
    # Wi-Fi on, off (the handover), on again; and off at the end, as the run had it.
    'handover': (PHONE, ['-s emulator-5554 shell svc wifi enable', '-s emulator-5554 shell svc wifi disable',
                         '-s emulator-5554 shell svc wifi enable', '-s emulator-5554 shell svc wifi disable']),
    'ios-background': (SIM, [f'simctl launch {U} com.apple.Preferences', f'simctl launch {U} dev.akash.skystream.preview']),
    'vm-pause': (VM, ['pause Windows 11', 'resume Windows 11']),
    'vm-pause-drop': (VM, ['pause Windows 11', 'resume Windows 11']),
    'vm-unplug': (VM, ['set Windows 11 --device-disconnect net0', 'set Windows 11 --device-connect net0']),
    # Parallels 27.0.2's prlctl parses --network-conditioner, whatever its help says (P1 Part 5, the Windows round).
    'vm-blackhole': (VM, ['set Windows 11 --network-conditioner on --network-conditioner-profile 100-percent-loss',
                          'set Windows 11 --network-conditioner off']),
    'minimize': ({}, []),
}


class TriggerSteps(unittest.TestCase):
    """Each trigger on its own, through triggers.py with no second's wait, on the stand-ins."""

    def setUp(self):
        import triggers
        self.triggers = triggers
        self.tools = Tools(self)
        self.drops = []

    def start(self, env, name, secs=0, drop=None, **kw):
        trigger = self.triggers.Triggers(drop=kw.get('on_drop', self.drops.append),
                                         env={**self.tools.env, **env}, delay_ms=0)
        return trigger, trigger.ask(name, secs, drop)

    def run_one(self, env, name, secs=0, drop=None, **kw):
        trigger, answer = self.start(env, name, secs, drop, **kw)
        self.assertNotIn('why', answer)
        return wait_done(lambda: trigger.since(0))

    def test_every_trigger_runs_its_commands_in_order(self):
        self.assertEqual(sorted(EXPECTED), sorted(self.triggers.TRIGGERS))
        for name, (env, commands) in EXPECTED.items():
            with self.subTest(name):
                if os.path.exists(self.tools.calls):
                    os.remove(self.tools.calls)
                steps = self.run_one(env, name)
                self.assertEqual(self.tools.actions(), commands)
                self.assertEqual(steps[-1]['detail'], {'ok': True})

    def test_a_trigger_logs_its_steps_in_order(self):
        steps = self.run_one(PHONE, 'home', secs=0.2)
        self.assertEqual([(s['step'], s['detail'].get('label')) for s in steps], [
            ('start', None), ('state', 'before'), ('leave', None), ('state', 'away'), ('return', None),
            ('state', 'back'), ('done', None)])
        self.assertEqual({s['trigger'] for s in steps}, {'home'})
        start, before, leave, away, back = steps[0], steps[1], steps[2], steps[3], steps[4]
        self.assertEqual(start['detail'], {'secs': 0.2, 'drop': 0.2, 'device': 'emulator-5554'})
        # Before the trigger the pid alone: a whole read would hold up its start.
        self.assertEqual(before['detail'], {'label': 'before', 'pid': 4242})
        self.assertEqual((leave['detail']['cmd'], leave['detail']['rc']), ('adb ' + HOME, 0))
        self.assertEqual(away['detail'], {
            'label': 'away', 'pid': 4242,
            'resumed': 'topResumedActivity=ActivityRecord{1 u0 dev.akash.skystream.preview/dev.akash.skystream.MainActivity t9}',
            'appOnTop': True, 'pinned': False, 'wake': 'Awake', 'airplane': False, 'network': '113',
            'procState': 2, 'frozen': False})
        self.assertEqual((back['detail']['tries'], back['detail']['out']),
                         (1, 'Warning: Activity not started, its current task has been brought to the front'))
        # The return comes secs after the leave, both timed from when their commands started.
        self.assertGreaterEqual(back['atMs'] - leave['atMs'], 200)

    def test_the_way_out_of_the_small_window_is_waited_for(self):
        small, large = ['mode=pinned'], ['mode=fullscreen']
        for looks_small, looks, at_back in ((5, 7, False), (1000, None, True)):
            with self.subTest(looks_small=looks_small):
                seen = []

                def activities(trigger):
                    seen.append(small if len(seen) < looks_small else large)
                    return seen[-1]

                with unittest.mock.patch.object(self.triggers._Run, 'activities', activities):
                    steps = self.run_one(PHONE, 'pip-home')
                self.assertEqual([s['detail']['pinned'] for s in steps if 'pinned' in s['detail']], [True, True, at_back])
                self.assertEqual(steps[-1]['detail'], {'ok': True})
                # Twice while it is away, until it is large, and once more for the state.
                if looks:
                    self.assertEqual(len(seen), looks)

    def test_the_simulator_and_a_vm_report_their_own_state(self):
        steps = self.run_one(SIM, 'ios-background')
        self.assertEqual([s['detail'] for s in steps if s['step'] == 'state'],
                         [{'label': label, 'pid': 4343} for label in ('before', 'away', 'back')])
        steps = self.run_one(VM, 'vm-pause')
        self.assertEqual([s['detail'] for s in steps if s['step'] == 'state'],
                         [{'label': label, 'status': 'running'} for label in ('before', 'away', 'back')])

    def test_the_drop_triggers_cut_the_servers_own_link(self):
        steps = self.run_one(PHONE, 'pip-drop', secs=0.1, drop=90)
        self.assertEqual(self.drops, [90.0])
        self.assertEqual([s['step'] for s in steps][:4], ['start', 'state', 'leave', 'drop'])
        self.assertEqual(steps[2]['detail'], {'by': 'app'})
        self.run_one(PHONE, 'doze-standin', secs=0.1)
        self.run_one(VM, 'vm-pause-drop', secs=0.1)
        # Without drop=, the drop lasts as long as the trigger is away.
        self.assertEqual(self.drops, [90.0, 0.1, 0.1])

    def test_a_trigger_the_device_cant_do_says_why_and_does_nothing(self):
        for env, name, why in (
                ({}, 'home', 'no Android device: QOE_ADB_SERIAL is unset'),
                (TV, 'call', 'the phone emulator only'),
                (TV, 'airplane', 'the phone emulator only'),
                (REAL, 'call', 'on a real phone every app could ask for it'),
                (REAL, 'airplane', 'on a real phone every app could ask for it'),
                (REAL, 'handover', 'on a real phone every app could ask for it'),
                (PHONE, 'tv-home', 'the television emulator only'),
                (PHONE, 'ios-background', 'no iOS simulator'),
                (SIM, 'vm-pause', 'no VM: QOE_PRL_VM is unset'),
                (PHONE, 'minimize', 'a desktop window only: this run is on an Android emulator'),
                (SIM, 'minimize', 'a desktop window only: this run is on the iOS simulator'),
                (PHONE, 'nap', "no trigger named 'nap'"),
                (PHONE, 'home', 'at most 50 s'),
                (PHONE, 'screen', 'from 0 to 600'),
                (PHONE, 'screen', 'numbers of seconds')):
            with self.subTest(name=name, why=why):
                secs = {'at most 50 s': 51, 'from 0 to 600': 601, 'numbers of seconds': 'soon'}.get(why, 0)
                trigger, answer = self.start(env, name, secs)
                self.assertFalse(answer['ok'])
                self.assertIn(why, answer['why'])
                self.assertEqual(trigger.since(0), [])
        self.assertEqual(self.tools.actions(), [])

    def test_frozen_has_no_limit_on_its_time_away(self):
        # It returns through Recents, which unfreezes the app first (research B, finding 2).
        self.assertIsNone(self.triggers.TRIGGERS['frozen'].limit)
        self.assertEqual(self.triggers.TRIGGERS['home'].limit, 50)

    def test_one_trigger_runs_at_a_time(self):
        trigger, answer = self.start(PHONE, 'home', secs=0.3)
        self.assertEqual(answer, {'delayMs': 0})
        self.assertEqual(trigger.ask('screen', 0), {'ok': False, 'why': 'the trigger home is still running'})
        wait_done(lambda: trigger.since(0))
        self.assertEqual(trigger.ask('screen', 0), {'delayMs': 0})
        wait_done(lambda: [s for s in trigger.since(0) if s['trigger'] == 'screen'])

    def test_a_failed_return_is_tried_again(self):
        with open(self.tools.fails, 'w') as f:
            f.write('1')
        steps = self.run_one(VM, 'vm-pause')
        back = next(s for s in steps if s['step'] == 'return')
        self.assertEqual((back['detail']['rc'], back['detail']['tries']), (0, 2))
        self.assertEqual(steps[-1]['detail'], {'ok': True})
        self.assertEqual(self.tools.actions(), ['pause Windows 11', 'resume Windows 11', 'resume Windows 11'])

    def test_a_return_that_keeps_failing_ends_the_trigger_with_why(self):
        with open(self.tools.fails, 'w') as f:
            f.write('5')
        steps = self.run_one(VM, 'vm-pause')
        back = next(s for s in steps if s['step'] == 'return')
        self.assertEqual((back['detail']['rc'], back['detail']['tries']), (1, 3))
        self.assertEqual(steps[-1]['detail'], {
            'ok': False, 'why': 'return prlctl resume Windows 11: Unable to resume the VM'})

    def test_the_way_back_runs_after_a_fault(self):
        # A VM paused and never resumed would stop the run, so the return runs whatever came before it.
        def broken(secs):
            raise RuntimeError('the link is gone')
        steps = self.run_one(VM, 'vm-pause-drop', on_drop=broken)
        self.assertEqual(self.tools.actions(), ['pause Windows 11', 'resume Windows 11'])
        self.assertEqual(steps[-1]['detail'], {'ok': False, 'why': 'RuntimeError: the link is gone'})

    def test_the_handover_waits_for_wifi_and_says_what_it_saw(self):
        steps = self.run_one(PHONE, 'handover')
        wifi = next(s['detail'] for s in steps if s['step'] == 'state' and s['detail']['label'] == 'wifi')
        # The stand-in's default network never changes, so the wait ran out and says so.
        self.assertEqual(wifi, {'label': 'wifi', 'networkBefore': '113', 'network': '113'})

    def test_minimize_keeps_the_timeline_and_runs_nothing(self):
        steps = self.run_one({}, 'minimize', secs=0.1)
        self.assertEqual([(s['step'], s['detail']) for s in steps[2:]], [
            ('leave', {'by': 'app'}), ('return', {'by': 'app'}), ('done', {'ok': True})])
        self.assertFalse(os.path.exists(self.tools.calls))


class TriggerEndpoint(unittest.TestCase):
    """/_control/trigger and /_control/triggerlog on a server."""

    def setUp(self):
        self.tools = Tools(self)

    def server(self, env):
        server = Server({**self.tools.env, **env})
        self.addCleanup(server.close)
        return server

    def test_a_trigger_answers_at_once_and_acts_a_second_later(self):
        server = self.server(PHONE)
        answer = server.control('trigger', name='home', secs=0)
        self.assertEqual((answer['ok'], answer['delayMs']), (True, 1000))
        time.sleep(0.5)
        # The answer is on its way to the device: only the pid has been read.
        self.assertEqual(self.tools.actions(), [])
        steps = wait_done(lambda: server.control('triggerlog', since=0)['steps'])
        self.assertEqual(self.tools.actions(), [HOME, AM_START])
        leave = next(s for s in steps if s['step'] == 'leave')
        # The leave starts a second after the answer's clock reading, give or take the millisecond between them.
        self.assertTrue(990 <= leave['atMs'] - answer['epochMs'] < 2500, leave['atMs'] - answer['epochMs'])

    def test_the_log_answers_the_steps_since_a_time(self):
        server = self.server(PHONE)
        server.control('trigger', name='screen', secs=0)
        steps = wait_done(lambda: server.control('triggerlog', since=0)['steps'])
        self.assertEqual(set(steps[0]), {'trigger', 'step', 'atMs', 'detail'})
        self.assertEqual(server.control('triggerlog', since=steps[-1]['atMs'] + 1), {'steps': []})
        later = [s for s in steps if s['atMs'] >= steps[3]['atMs']]
        self.assertEqual(server.control('triggerlog', since=steps[3]['atMs'])['steps'], later)

    def test_each_step_goes_into_the_servers_log(self):
        server = self.server(PHONE)
        server.control('trigger', name='home', secs=0)
        wait_done(lambda: server.control('triggerlog', since=0)['steps'])
        self.assertEqual([m for m in server.marks() if m.startswith('trigger-')], [
            'trigger-start', 'trigger-state', 'trigger-leave', 'trigger-state', 'trigger-return', 'trigger-state',
            'trigger-done'])
        self.assertIn('trigger', server.marks())

    def test_a_trigger_the_run_cant_do_says_why(self):
        server = self.server({})
        answer = server.control('trigger', name='home', secs=20)
        self.assertEqual((answer['ok'], answer['why']), (False, 'no Android device: QOE_ADB_SERIAL is unset'))
        self.assertEqual(server.control('triggerlog', since=0), {'steps': []})

    def test_a_drop_trigger_refuses_connections_while_it_lasts(self):
        server = self.server(VM)
        server.control('trigger', name='vm-pause-drop', secs=2.5)
        # The drop starts with the pause, a second after the answer, and lasts as long as the VM is away.
        wait_for(lambda: any(s['step'] == 'drop' for s in server.control('triggerlog', since=0)['steps']))
        with self.assertRaises(OSError):
            server.get('a.bin')
        wait_done(lambda: server.control('triggerlog', since=0)['steps'])
        time.sleep(1.0)
        self.assertEqual(server.get('a.bin')[0], 200)


class RowsControl(unittest.TestCase):
    """/_control/rows: what an app built beforehand runs."""

    def rows(self, env):
        server = Server(env)
        self.addCleanup(server.close)
        with urllib.request.urlopen(f'http://127.0.0.1:{server.port}/_control/rows', timeout=5) as resp:
            return json.loads(resp.read())

    def test_the_runs_rows_are_said(self):
        self.assertEqual(self.rows({'QOE_ROWS': 'back-seek,pgs', 'QOE_ROWS_SKIP': 'memory-4k'}),
                         {'only': 'back-seek,pgs', 'skip': 'memory-4k'})
        self.assertEqual(self.rows({'QOE_ROWS': '', 'QOE_ROWS_SKIP': ''}), {'only': '', 'skip': ''})


class Smoke(unittest.TestCase):
    """/_control/smoke: the day's sources from the git-ignored file, never into the log."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.file = os.path.join(self.dir.name, 'smoke.json')

    def server(self, **env):
        server = Server({'QOE_SMOKE_FILE': self.file, **env})
        self.addCleanup(server.close)
        return server

    def smoke(self, server):
        with urllib.request.urlopen(f'http://127.0.0.1:{server.port}/_control/smoke', timeout=5) as resp:
            return json.loads(resp.read())

    def test_the_days_sources_are_served_as_they_are(self):
        sources = [{'id': 'link1', 'kind': 'link', 'url': 'https://media.example/a.m3u8',
                    'headers': {'Referer': 'https://example/'}}]
        with open(self.file, 'w') as f:
            json.dump(sources, f)
        server = self.server()
        self.assertEqual(self.smoke(server), sources)
        with open(server.log) as f:
            log = f.read()
        # The count goes into the log, never a link or a header.
        self.assertIn('{"sources": 1, "why": null}', log)
        self.assertNotIn('media.example', log)

    def test_an_object_with_sources_is_served_as_its_list(self):
        with open(self.file, 'w') as f:
            json.dump({'sources': [{'id': 'ia', 'kind': 'cloudstream'}]}, f)
        self.assertEqual(self.smoke(self.server()), [{'id': 'ia', 'kind': 'cloudstream'}])

    def test_no_file_serves_an_empty_list(self):
        self.assertEqual(self.smoke(self.server()), [])

    def test_a_real_phone_gets_none(self):
        # A source can carry a signed link, and every app on the phone reaches the server.
        with open(self.file, 'w') as f:
            json.dump([{'id': 'link1', 'kind': 'link', 'url': 'https://media.example/a.m3u8'}], f)
        self.assertEqual(self.smoke(self.server(QOE_ADB_REAL='1')), [])

    def test_a_file_that_isnt_a_list_serves_an_empty_list_and_says_why_in_the_log(self):
        with open(self.file, 'w') as f:
            f.write('{"sources": [')
        server = self.server()
        self.assertEqual(self.smoke(server), [])
        with open(server.log) as f:
            self.assertIn('JSONDecodeError', f.read())


class Hygiene(unittest.TestCase):
    def test_the_server_tests_close_what_they_open(self):
        # An HTTPError holds its response open: unread and unclosed, it warns when collected (research A, 3.14).
        out = subprocess.run([sys.executable, '-X', 'dev', '-B', '-m', 'unittest', 'test_server.Requests',
                              'test_server.Status', 'test_server.Smoke', 'test_server.Controls',
                              'test_server.HostControl', 'test_server.Require', 'test_server.ServerCookie',
                              'test_server.RequireExact', 'test_server.RowPath', 'test_server.Dns',
                              'test_server.Fixture', 'test_server.Stop',
                              'test_server.PhpPlaylist', 'test_server.Tls'], cwd=HERE, capture_output=True, text=True, timeout=180)
        self.assertNotIn('ResourceWarning', out.stderr)
        self.assertIn('OK', out.stderr)


if __name__ == '__main__':
    unittest.main()

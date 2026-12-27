#!/usr/bin/env python3
"""links.py PORT [--emulator SERIAL] [--viewer NAME:PASSWORD] [--feed none]: a channel at links that aren't `http`, for
the engines' device suites. It is on 127.0.0.1 only, and all of it on one number:

  http://127.0.0.1:PORT/      takes orders. /start begins the channel, and /stop ends it. It is encoded once and then only
                              copied, or on a busy Mac it would come more slowly than it plays.
                              /break?secs=5 sends nothing for so long and closes every line. /state says who is there:
                              {"on": true, "sessions": 1, "over": ["tcp"], "played": 3, "broken": false}
  rtsp://127.0.0.1:PORT/live  720p H.264 and AAC, over the session's own line or over UDP, as the player asks. /tcp and
                              /udp refuse the other of the two (461), /moved sends one on to /live (302)
  UDP, to PORT                the same as a transport stream, whoever listens

An emulator reaches the first two at 10.0.2.2. What is sent to it over UDP needs a way in: with `--emulator` it comes to
the ports that the player asked for, and the transport stream to the device's port 5004. `--feed none` is for its own
test, which sends the RTP: it says where to.
"""
import argparse, base64, json, os, re, select, signal, socket, subprocess, sys, tempfile, threading, time
import urllib.parse

HERE = '127.0.0.1'
SESSION = '20260101'
# Seven packets of 188 bytes: more doesn't fit into one of Ethernet's.
TS_BYTES = 1316
# Where an emulator gets the transport stream.
TS_PLACE = 5004
TEST_SDP = ('v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=links\r\nt=0 0\r\nm=video 0 RTP/AVP 96\r\na=control:track0\r\n'
            'a=rtpmap:96 H264/90000\r\nm=audio 0 RTP/AVP 97\r\na=control:track1\r\na=rtpmap:97 MPEG4-GENERIC/48000/2\r\n')


class Feed:
    """What there is to send, and whether it is sent just now."""

    def __init__(self, port, emulator=None, encodes=True):
        self.encodes, self.ffmpeg, self.sdp = encodes, None, None if encodes else TEST_SDP
        self.emulator, self.ways = emulator, {}
        self.sessions = set()
        self.lock = threading.Lock()
        # Held by who starts or stops ffmpeg, or opens a way into the emulator.
        self.work = threading.Lock()
        self.broken_until = 0
        self.played = 0
        self.port = port
        # What is sent over and over again, once it is made.
        self.film = None
        self.sender = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sender.bind((HERE, 0))
        # Per track: the socket that its packets come to, and the number and the time of the last one.
        self.tracks = []
        for _ in range(2):
            rtp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            rtp.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 20)
            rtp.bind((HERE, 0))
            self.tracks.append({'socket': rtp, 'port': rtp.getsockname()[1], 'seq': 0, 'time': 0})

    def start(self):
        with self.work:
            if not self.encodes or self.ffmpeg and self.ffmpeg.poll() is None:
                return
            place = self.way_to(TS_PLACE, self.port) if self.emulator else self.port
            if not self.film:
                folder = tempfile.TemporaryDirectory()
                self.film = make_film(folder.name)
                # It goes with this.
                self.film_folder = folder
            with tempfile.TemporaryDirectory() as folder:
                path = os.path.join(folder, 'links.sdp')
                self.ffmpeg = start_ffmpeg(self, path)
                threading.Thread(target=self.send_ts, args=(self.ffmpeg.stdout, place), daemon=True).start()
                deadline = time.monotonic() + 20
                while not (os.path.exists(path) and (sdp := described(path))):
                    if self.ffmpeg.poll() is not None or time.monotonic() > deadline:
                        raise OSError('ffmpeg gives nothing')
                    time.sleep(0.05)
                self.sdp = sdp

    def stop(self):
        with self.work:
            if self.ffmpeg:
                self.ffmpeg.kill()
                self.ffmpeg.wait()
                self.ffmpeg = self.sdp = None
            for port in self.ways.values():
                self.redir('del', f'udp:{port}')
            self.ways.clear()

    def redir(self, *order):
        said = subprocess.run(['adb', '-s', self.emulator, 'emu', 'redir', *order], capture_output=True, text=True)
        return 'OK' in said.stdout

    def way_to(self, place, port=None):
        """The port of this Mac that leads to that of the emulator."""
        if place not in self.ways:
            if port is None:
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as free:
                    free.bind((HERE, 0))
                    port = free.getsockname()[1]
            if not self.redir('add', f'udp:{port}:{place}'):
                raise OSError('there is no way into the emulator')
            self.ways[place] = port
        return self.ways[place]

    @property
    def broken(self):
        return time.monotonic() < self.broken_until

    def state(self):
        with self.lock:
            playing = [s for s in self.sessions if s.plays]
        over = sorted({kind for s in playing for kind, _ in s.goes_to.values()})
        on = bool(self.ffmpeg and self.ffmpeg.poll() is None)
        return {'on': on, 'sessions': len(playing), 'over': over, 'played': self.played, 'broken': self.broken}

    def take_a_break(self, secs):
        self.broken_until = time.monotonic() + secs
        with self.lock:
            sessions = list(self.sessions)
        for session in sessions:
            session.close()

    def relay(self):
        """Hands every packet of ffmpeg's to all who play."""
        by_socket = {track['socket']: i for i, track in enumerate(self.tracks)}
        while True:
            for ready in select.select(list(by_socket), [], [])[0]:
                i, packet = by_socket[ready], ready.recv(65535)
                if len(packet) < 12:
                    continue
                self.tracks[i]['seq'] = int.from_bytes(packet[2:4], 'big')
                self.tracks[i]['time'] = int.from_bytes(packet[4:8], 'big')
                if self.broken:
                    continue
                with self.lock:
                    sessions = [s for s in self.sessions if s.plays]
                for session in sessions:
                    session.send(i, packet)

    def send_ts(self, pipe, place):
        """Sends the transport stream on, and ends with it."""
        while True:
            piece = pipe.read(TS_BYTES)
            if len(piece) < TS_BYTES:
                return
            if not self.broken:
                try:
                    self.sender.sendto(piece, (HERE, place))
                except OSError:
                    # Nobody listens, and the system says so.
                    pass


class Session:
    """One line of a player's, or of whoever gives an order."""

    def __init__(self, line, feed, viewer):
        self.line, self.feed = line, feed
        self.viewer = viewer and 'Basic ' + base64.b64encode(viewer.encode()).decode()
        self.goes_to = {}
        self.plays = False
        self.lock = threading.Lock()

    def close(self):
        try:
            self.line.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def say(self, data):
        with self.lock:
            self.line.sendall(data)

    def send(self, track, packet):
        kind, place = self.goes_to.get(track, (None, None))
        if kind == 'udp':
            try:
                self.feed.sender.sendto(packet, (HERE, place))
            except OSError:
                # A packet that gets lost, as over UDP it may. Whether somebody is there says the line.
                pass
        elif kind == 'tcp':
            try:
                self.say(b'$' + bytes([place]) + len(packet).to_bytes(2, 'big') + packet)
            except OSError:
                self.plays = False

    def run(self):
        # A player that is paused reads nothing. Whoever takes nothing for so long is gone.
        self.line.settimeout(None)
        self.line.setsockopt(socket.SOL_SOCKET, socket.SO_SNDTIMEO, (5).to_bytes(8, sys.byteorder) + bytes(8))
        reader = self.line.makefile('rb')
        try:
            while True:
                lines = []
                while not lines or lines[-1]:
                    line = reader.readline(8192)
                    if not line:
                        return
                    if lines or line.strip():
                        lines.append(line.decode('utf-8', 'replace').strip())
                if lines[0].startswith('GET '):
                    return self.obey(lines[0].split(' ')[1])
                if self.feed.broken:
                    return
                with self.feed.lock:
                    self.feed.sessions.add(self)
                self.answer(lines)
        except OSError:
            pass
        finally:
            with self.feed.lock:
                self.feed.sessions.discard(self)
            self.line.close()

    def obey(self, order):
        order = urllib.parse.urlsplit(order)
        does = {'/start': self.feed.start, '/stop': self.feed.stop, '/state': lambda: None,
                '/break': lambda: self.feed.take_a_break(float(urllib.parse.parse_qs(order.query)['secs'][0]))}
        status = '200 OK' if order.path in does else '404 Not Found'
        try:
            does.get(order.path, lambda: None)()
        except OSError as e:
            print(f'links.py: {e}', file=sys.stderr, flush=True)
            status = '500 Internal Server Error'
        body = json.dumps(self.feed.state())
        self.say((f'HTTP/1.1 {status}\r\nContent-Type: application/json\r\n'
                  f'Content-Length: {len(body)}\r\nConnection: close\r\n\r\n{body}').encode())

    def answer(self, lines):
        method, url = (lines[0].split(' ') + ['', ''])[:2]
        headers = {k.strip().lower(): v.strip() for k, _, v in (line.partition(':') for line in lines[1:])}
        path = urllib.parse.urlsplit(url).path

        def reply(status, *more, body=''):
            head = [f'RTSP/1.0 {status}', f'CSeq: {headers.get("cseq", "0")}', *more]
            if body:
                head += ['Content-Type: application/sdp', f'Content-Length: {len(body)}']
            self.say(('\r\n'.join(head) + '\r\n\r\n' + body).encode())

        if self.viewer and headers.get('authorization') != self.viewer:
            return reply('401 Unauthorized', 'WWW-Authenticate: Basic realm="links"')
        if method == 'OPTIONS':
            return reply('200 OK', 'Public: OPTIONS, DESCRIBE, SETUP, PLAY, PAUSE, TEARDOWN')
        if not re.match(r'/(live|tcp|udp|moved)(/|$)', path):
            return reply('404 Not Found')
        if not self.feed.sdp:
            return reply('503 Service Unavailable')
        if method == 'DESCRIBE':
            if path.startswith('/moved'):
                return reply('302 Moved Temporarily', 'Location: ' + url.replace('/moved', '/live'))
            return reply('200 OK', f'Content-Base: {url.rstrip("/")}/', body=self.feed.sdp)
        if method == 'SETUP':
            return self.set_up(path, headers.get('transport', ''), reply)
        if method == 'PLAY':
            # Both at one moment, so that picture and sound fit together.
            base = url.rstrip('/')
            info = ','.join(f'url={base}/track{i};seq={(t["seq"] + 1) % 65536};rtptime={t["time"]}'
                            for i, t in enumerate(self.feed.tracks) if i in self.goes_to)
            reply('200 OK', f'Session: {SESSION}', 'Range: npt=now-', f'RTP-Info: {info}')
            self.feed.played += 1
            self.plays = True
            return None
        if method in ('PAUSE', 'TEARDOWN'):
            self.plays = False
            return reply('200 OK', f'Session: {SESSION}')
        return reply('501 Not Implemented')

    def set_up(self, path, transport, reply):
        track = re.search(r'/track([01])$', path)
        tcp = re.search(r'interleaved=(\d+)', transport)
        udp = re.search(r'client_port=(\d+)', transport)
        if not track:
            return reply('404 Not Found')
        if tcp and not path.startswith('/udp'):
            self.goes_to[int(track[1])] = ('tcp', int(tcp[1]))
        elif udp and not path.startswith('/tcp'):
            place = int(udp[1])
            if self.feed.emulator:
                with self.feed.work:
                    place = self.feed.way_to(place)
            self.goes_to[int(track[1])] = ('udp', place)
        else:
            return reply('461 Unsupported Transport')
        return reply('200 OK', f'Session: {SESSION};timeout=60', f'Transport: {transport}')


def make_film(folder):
    """A minute of picture and sound, with a keyframe in each second."""
    encoders = subprocess.run(['ffmpeg', '-hide_banner', '-encoders'], capture_output=True, text=True).stdout
    encoder = 'h264_videotoolbox' if 'h264_videotoolbox' in encoders else 'libx264'
    film = os.path.join(folder, 'film.mkv')
    done = subprocess.run(
        ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin',
         '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=25', '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000',
         '-t', '60', '-c:v', encoder, '-b:v', '2M', '-g', '25', '-bf', '0', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '128k',
         film])
    if done.returncode:
        raise OSError('ffmpeg makes no film')
    return film


def start_ffmpeg(feed, sdp):
    copy, rtp = ['-c', 'copy'], ['-f', 'rtp']
    # Nobody reads the RTCP, which it would send to the next port, whoever that is.
    sizes = f'pkt_size=1300&rtcpport={feed.sender.getsockname()[1]}'
    return subprocess.Popen(
        ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin', '-sdp_file', sdp,
         '-stream_loop', '-1', '-re', '-i', feed.film,
         '-map', '0:v', *copy, *rtp, f'rtp://{HERE}:{feed.tracks[0]["port"]}?{sizes}',
         '-map', '0:a', *copy, *rtp, f'rtp://{HERE}:{feed.tracks[1]["port"]}?{sizes}',
         '-map', '0', *copy, '-f', 'mpegts', '-mpegts_flags', '+resend_headers', '-pat_period', '0.5', 'pipe:1'],
        stdout=subprocess.PIPE)


def described(path):
    """ffmpeg's description, with a name for each track and without where it sends them."""
    with open(path) as f:
        lines = f.read().splitlines()
    out, track = [], 0
    for line in lines:
        if line.startswith('m='):
            line = re.sub(r'^(m=\w+) \d+', r'\1 0', line)
            out += [line, f'a=control:track{track}']
            track += 1
        elif not line.startswith(('a=control', 'c=')):
            out.append(line)
    return '\r\n'.join(out) + '\r\n' if track == 2 else None


def main(argv):
    args = argparse.ArgumentParser(usage=__doc__)
    args.add_argument('port', type=int)
    args.add_argument('--emulator')
    args.add_argument('--viewer')
    args.add_argument('--feed', choices=('ffmpeg', 'none'), default='ffmpeg')
    args = args.parse_args(argv)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    feed = Feed(args.port, args.emulator, encodes=args.feed != 'none')
    lines = socket.create_server((HERE, args.port))
    threading.Thread(target=feed.relay, daemon=True).start()
    print(f'serving on {args.port}, RTP from', *(track['port'] for track in feed.tracks), flush=True)
    try:
        while True:
            session = Session(lines.accept()[0], feed, args.viewer)
            threading.Thread(target=session.run, daemon=True).start()
    finally:
        feed.stop()


if __name__ == '__main__':
    main(sys.argv[1:])

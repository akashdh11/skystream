"""links.py, each test on a server of its own that sends what the test gives it.

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import base64, json, os, re, shutil, socket, subprocess, sys, tempfile, time, unittest, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))


def free_port():
    """One that is free for both, TCP and UDP."""
    while True:
        with socket.socket() as tcp, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
            tcp.bind(('127.0.0.1', 0))
            try:
                udp.bind(tcp.getsockname())
            except OSError:
                continue
            return tcp.getsockname()[1]


class Links:
    def __init__(self, *args, path=''):
        self.port = free_port()
        self.proc = subprocess.Popen([sys.executable, '-B', os.path.join(HERE, 'links.py'), str(self.port), *args],
                                     stdout=subprocess.PIPE, text=True,
                                     env={**os.environ, 'PATH': path + os.pathsep + os.environ['PATH']})
        self.tracks = [int(port) for port in re.findall(r'\d+', self.proc.stdout.readline().partition('from')[2])]
        self.sender = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    def order(self, order):
        with urllib.request.urlopen(f'http://127.0.0.1:{self.port}/{order}', timeout=10) as answer:
            return json.load(answer)

    def give(self, track, seq, content=b'x'):
        """One packet of ffmpeg's."""
        head = bytes([0x80, 96 + track]) + seq.to_bytes(2, 'big') + (seq * 100).to_bytes(4, 'big') + bytes(4)
        self.sender.sendto(head + content, ('127.0.0.1', self.tracks[track]))
        return head + content

    def close(self):
        self.proc.terminate()
        self.proc.wait()
        self.proc.stdout.close()
        self.sender.close()


class Line:
    """A player's line to it."""

    def __init__(self, links):
        self.links = links
        self.line = socket.create_connection(('127.0.0.1', links.port), timeout=10)
        self.reader = self.line.makefile('rb')

    def ask(self, method, path='/live', *headers):
        url = f'rtsp://127.0.0.1:{self.links.port}{path}'
        self.line.sendall('\r\n'.join([f'{method} {url} RTSP/1.0', 'CSeq: 7', *headers, '', '']).encode())
        lines = []
        while not lines or lines[-1]:
            lines.append(self.reader.readline().decode().strip())
        headers = dict(line.split(': ', 1) for line in lines[1:-1])
        assert headers['CSeq'] == '7'
        body = self.reader.read(int(headers.get('Content-Length', 0))).decode()
        return int(lines[0].split(' ')[1]), headers, body

    def play(self, transport='RTP/AVP/TCP;unicast;interleaved=%d-%d', first=0):
        for track in range(2):
            place = first + 2 * track
            status, _, _ = self.ask('SETUP', f'/live/track{track}', 'Transport: ' + transport % (place, place + 1))
            assert status == 200
        return self.ask('PLAY')

    def packet(self):
        mark, channel, high, low = self.reader.read(4)
        assert mark == ord('$')
        return channel, self.reader.read(high * 256 + low)

    def close(self):
        self.reader.close()
        self.line.close()


class LinksTest(unittest.TestCase):
    def start(self, *args):
        links = Links('--feed', 'none', *args)
        self.addCleanup(links.close)
        return links

    def line(self, links):
        line = Line(links)
        self.addCleanup(line.close)
        return line

    def wait_for(self, check):
        deadline = time.monotonic() + 10
        while not check():
            self.assertLess(time.monotonic(), deadline)
            time.sleep(0.02)

    def test_a_session_over_its_own_line(self):
        links = self.start()
        line = self.line(links)
        status, _, sdp = line.ask('DESCRIBE')
        self.assertEqual((200, 2), (status, sdp.count('a=control:track')))
        links.give(0, 41)
        links.give(1, 51)
        time.sleep(0.2)
        status, headers, _ = line.play(first=4)
        self.assertEqual(200, status)
        self.assertRegex(headers['RTP-Info'], r'/live/track0;seq=42;rtptime=4100,url=.*/live/track1;seq=52;rtptime=5100$')
        self.assertEqual({'on': False, 'sessions': 1, 'over': ['tcp'], 'played': 1, 'broken': False}, links.order('state'))
        self.assertEqual((4, links.give(0, 42)), line.packet())
        self.assertEqual((6, links.give(1, 52)), line.packet())
        self.assertEqual(200, line.ask('PAUSE')[0])
        self.assertEqual(0, links.order('state')['sessions'])
        line.close()

    def test_a_session_over_udp(self):
        links = self.start()
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as player:
            player.bind(('127.0.0.1', 0))
            player.settimeout(10)
            line = self.line(links)
            place = player.getsockname()[1]
            self.assertEqual(200, line.ask('SETUP', '/udp/track1', f'Transport: RTP/AVP;client_port={place}-{place + 1}')[0])
            line.ask('PLAY', '/udp')
            self.assertEqual(['udp'], links.order('state')['over'])
            self.assertEqual(links.give(1, 9), player.recv(2000))

    def test_what_it_refuses(self):
        links = self.start('--viewer', 'a:b')
        line = self.line(links)
        self.assertEqual(401, line.ask('DESCRIBE')[0])
        known = 'Authorization: Basic ' + base64.b64encode(b'a:b').decode()
        for path, transport, status in [('/tcp', 'RTP/AVP;client_port=5000-5001', 461), ('/udp', 'RTP/AVP/TCP;interleaved=0-1', 461),
                                        ('/live', 'RAW', 461), ('/tcp', 'RTP/AVP/TCP;interleaved=0-1', 200)]:
            self.assertEqual(status, line.ask('SETUP', path + '/track0', known, f'Transport: {transport}')[0], path)
        self.assertEqual(404, line.ask('DESCRIBE', '/other', known)[0])
        status, headers, _ = line.ask('DESCRIBE', '/moved', known)
        self.assertEqual((302, f'rtsp://127.0.0.1:{links.port}/live'), (status, headers['Location']))

    def test_a_break_closes_every_line_and_ends(self):
        links = self.start()
        line = self.line(links)
        line.play()
        self.assertTrue(links.order('break?secs=1')['broken'])
        self.assertEqual(b'', line.reader.read(1))
        early = self.line(links)
        early.line.sendall(b'OPTIONS * RTSP/1.0\r\nCSeq: 1\r\n\r\n')
        self.assertEqual(b'', early.reader.read(1))
        self.wait_for(lambda: not links.order('state')['broken'])
        again = self.line(links)
        again.play()
        self.assertEqual((0, links.give(0, 1)), again.packet())

    @unittest.skipUnless(shutil.which('ffmpeg'), 'there is no ffmpeg')
    def test_what_ffmpeg_makes_comes_as_rtp_and_as_a_transport_stream(self):
        links = Links()
        self.addCleanup(links.close)
        self.assertEqual(503, self.line(links).ask('DESCRIBE')[0])
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as player:
            player.bind(('127.0.0.1', links.port))
            player.settimeout(20)
            self.assertTrue(links.order('start')['on'])
            piece = player.recv(2000)
        self.assertEqual((7 * 188, {0x47}), (len(piece), set(piece[::188])))
        line = self.line(links)
        _, _, sdp = line.ask('DESCRIBE')
        self.assertRegex(sdp, r'(?s)m=video 0 RTP/AVP 96\r\na=control:track0.*sprop-parameter-sets.*m=audio 0 RTP/AVP 97\r\na=control:track1')
        line.play()
        self.assertEqual({0, 2}, {line.packet()[0] for _ in range(300)})
        self.assertFalse(links.order('stop')['on'])
        links.proc.terminate()
        self.assertEqual(0, links.proc.wait(timeout=10))

    def test_an_emulator_gets_its_udp_by_ways_that_are_closed_in_the_end(self):
        with tempfile.TemporaryDirectory() as folder, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as player:
            said = os.path.join(folder, 'said')
            with open(os.path.join(folder, 'adb'), 'w') as f:
                f.write(f'#!/bin/sh\necho "$@" >> {said}\necho OK\n')
            os.chmod(f.name, 0o700)
            links = Links('--feed', 'none', '--emulator', 'emulator-1', path=folder)
            self.addCleanup(links.close)
            line = self.line(links)
            for _ in range(2):
                line.ask('SETUP', '/udp/track0', 'Transport: RTP/AVP;client_port=5000-5001')
            line.ask('PLAY', '/udp')
            with open(said) as f:
                way = re.fullmatch(r'-s emulator-1 emu redir add udp:(\d+):5000\n', f.read())
            player.bind(('127.0.0.1', int(way[1])))
            player.settimeout(10)
            self.assertEqual(links.give(0, 3), player.recv(2000))
            links.order('stop')
            with open(said) as f:
                self.assertEqual(f'-s emulator-1 emu redir del udp:{way[1]}', f.read().splitlines()[1])


if __name__ == '__main__':
    unittest.main()

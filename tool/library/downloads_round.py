#!/usr/bin/env python3
"""The device round of the downloads (plan 5B, section 8).

It drives the preview app with its remote control
(integration_test/library/downloads_remote.dart) and a site on this computer
(packages/sky_downloads/tool/film_site.dart), and ends each step with the same
question: is the file on the device the film, to the byte?

  downloads_round.py SERIAL STEP...        an Android device or emulator
  downloads_round.py --desktop=APP STEP... the app on this computer: the program itself,
                                           which is started and killed here
  downloads_round.py --simulator=ID STEP...  an iPhone's simulator that is up

A desktop's films go to a folder of the round's own: FOLDER, on a small disk image,
say, which `full` then fills. Two rounds at once take two pairs of ports: SITE and
REMOTE (the app is built with --dart-define=DOWNLOADS_REMOTE_PORT for another one).

A step can take a number: home=600 stays away for ten minutes. The app has to be
installed, and is started here. Everything stays on this computer.

The steps with streams (plan 5D) need the site started with a folder of them, and
beside that the files that they have to become:
  HLS=.../hls-check  dart run tool/film_site.dart 18487 $HLS/streams
"""
import concurrent.futures
import hashlib
import http.client
import errno
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.parse
import urllib.request

# The preview app, or another one with the same remote control: APP=dev.akash.skystream
APP = os.environ.get('APP', 'dev.akash.skystream.preview')
ACTIVITY = f'{APP}/dev.akash.skystream.MainActivity'
SITE, REMOTE = int(os.environ.get('SITE', 18487)), int(os.environ.get('REMOTE', 18491))
# The control's port in an Android app, where two devices at once need two here.
REMOTE_THERE = int(os.environ.get('REMOTE_THERE', REMOTE))

# Each stream's list, and the file that it becomes: hls-check/right/, made from the
# same streams by hls-check/tools/joiner.py, which isn't the app's joiner.
STREAMS = {
    'A': ('a.m3u8', 'A.ts'), 'B': ('main.m3u8', 'B.ts'), 'C': ('main.m3u8', 'C.ts'),
    'D': ('d.m3u8', 'D.ts'), 'E': ('e.m3u8', 'E.mp4'), 'F': ('main.m3u8', 'F.mp4'),
    'G': ('g.m3u8', 'G.ts'), 'H': ('h.m3u8', 'H.mp4'), 'I': ('i.m3u8', 'A.ts'),
    'K': ('k.m3u8', 'A.ts'), 'S': ('main.m3u8', 'S.ts'), 'T': ('main.m3u8', 'T.mp4'),
    # With holes in the picture and in one sound, which the lists mark. These two
    # were made by the app's joiner, and looked at with ffmpeg. So were those in right/hi/,
    # the ones with two sounds and the Hindi one first.
    'U': ('main.m3u8', 'U.ts'), 'V': ('main.m3u8', 'V.mp4'),
}

# Two of 12 minutes in two parts of 58 MB each, TS and mp4.
BIG = {'X': ('x.m3u8', 'X.ts'), 'Y': ('y.m3u8', 'Y.mp4')}
STREAMS_AND_BIG = STREAMS | BIG


class Failed(Exception):
    pass


# A screen that has ended in the same process can hold the control's port for long, so the next one takes the next
# port of these. `_control` is the newest that has answered.
PORTS = 8
_control = REMOTE


def ask(port, path, within):
    with urllib.request.urlopen(f'http://127.0.0.1:{port}{path}', timeout=within) as answer:
        body = answer.read()
    return json.loads(body) if body else None


def newest():
    """The control of the screen that came last, and what it says of itself."""
    def who(port):
        try:
            return port, ask(port, '/who', 3)
        except (OSError, ValueError, http.client.HTTPException):
            return port, None
    with concurrent.futures.ThreadPoolExecutor(PORTS) as all_at_once:
        there = [(said['since'], port, said) for port, said in all_at_once.map(who, range(REMOTE, REMOTE + PORTS)) if said]
    if not there:
        raise OSError('no control answers')
    return max(there, key=lambda it: it[0])[1:]


def get(port, path, within=60):
    global _control
    if port != REMOTE:
        return ask(port, path, within)
    if path in ('/who', '/state'):
        # These two change nothing, so they may look for another one.
        try:
            if path == '/state':
                return ask(_control, path, within)
        except (OSError, ValueError, http.client.HTTPException):
            pass
        _control, said = newest()
        if path == '/who':
            return said
    return ask(_control, path, within)


class Android:
    # This computer, for an emulator. A phone on a cable reaches the site through `adb reverse`: SITE_HOST=127.0.0.1.
    host = os.environ.get('SITE_HOST', '10.0.2.2')

    def __init__(self, serial):
        self.serial = serial

    def sh(self, *words):
        run = subprocess.run(['adb', '-s', self.serial, 'shell', *words],
                             stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
        return run.stdout.replace('\r', '').strip()

    def open(self):
        # Right after a kill Android hands this to the window that is going away, and nothing starts. So it is asked
        # until the app shows.
        end = time.time() + 60
        while True:
            self.sh('am', 'start', '-W', '-n', ACTIVITY)
            shown = self.sh('dumpsys activity activities | grep ResumedActivity')
            if APP in shown and self.sh('pidof', APP):
                break
            if time.time() > end:
                raise Failed('Android never showed the app')
            time.sleep(1)
        for n in range(PORTS):
            subprocess.run(['adb', '-s', self.serial, 'forward', f'tcp:{REMOTE + n}', f'tcp:{REMOTE_THERE + n}'],
                           check=True, capture_output=True)

    def home(self):
        self.sh('input', 'keyevent', 'KEYCODE_HOME')

    def kill(self):
        """As the system does it: no word to the app, and none of its own."""
        pid = self.sh('pidof', APP)
        if not pid:
            raise Failed('the app does not run')
        self.sh('run-as', APP, 'kill', '-9', pid)
        if self.sh('pidof', APP) == pid:
            self.sh('su', '0', 'kill', '-9', pid)
        # On a busy computer a process takes a moment to go.
        until(lambda: self.sh('pidof', APP) != pid, 'the app is killed', 20)

    def stop(self):
        self.sh('am', 'force-stop', APP)

    def network(self, there):
        # A TV's emulator is on a cable, and flight mode doesn't cut that.
        self.sh('cmd', 'connectivity', 'airplane-mode', 'disable' if there else 'enable')
        # Android 9 and 10 have no such command.
        for kind in ('wifi', 'data'):
            self.sh('svc', kind, 'enable' if there else 'disable')

    def fill(self, leave_mb):
        free = int(self.sh('df', '-k', '/data').splitlines()[-1].split()[3]) // 1024
        if free > leave_mb:
            self.sh('fallocate', '-l', f'{(free - leave_mb) << 20}', '/data/local/tmp/fill')

    def empty(self):
        self.sh('rm', '-f', '/data/local/tmp/fill')

    def restart(self):
        subprocess.run(['adb', '-s', self.serial, 'reboot'], check=True)
        time.sleep(20)
        subprocess.run(['adb', '-s', self.serial, 'wait-for-device'], check=True, timeout=300)
        until(lambda: self.sh('getprop', 'sys.boot_completed') == '1', 'the restart', 300)
        time.sleep(20)


    def memory(self):
        """How much the app takes, in MB (PSS)."""
        for line in self.sh('dumpsys', 'meminfo', APP).splitlines():
            words = line.split()
            if words[:1] == ['TOTAL'] and len(words) > 1 and words[1].isdigit():
                return int(words[1]) // 1024
        raise Failed('nobody says how much memory the app takes')


class Desktop:
    host = '127.0.0.1'

    def __init__(self, app):
        self.app, self.runs = app, None
        self.folder = os.environ['FOLDER']

    def open(self):
        if self.runs is None or self.runs.poll() is not None:
            self.runs = subprocess.Popen([self.app], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                         stderr=subprocess.DEVNULL)

    def kill(self):
        self.runs.kill()
        self.runs.wait()

    def fill(self, leave_mb):
        free = shutil.disk_usage(self.folder).free >> 20
        if free > 4096:
            raise Failed('FOLDER is no small disk')
        with open(f'{self.folder}/fill', 'wb', buffering=0) as file:
            # The film grows meanwhile, so the room is asked for again and again.
            while shutil.disk_usage(self.folder).free >> 20 > leave_mb:
                try:
                    file.write(b'\1' * (1 << 20))
                except OSError as error:
                    if error.errno != errno.ENOSPC:
                        raise
                    break

    def empty(self):
        if os.path.exists(f'{self.folder}/fill'):
            os.remove(f'{self.folder}/fill')

    def memory(self):
        rss = subprocess.run(['ps', '-o', 'rss=', '-p', str(self.runs.pid)], capture_output=True, text=True).stdout
        return int(rss) // 1024


class IPhone:
    """A simulator: its network is this computer's, and its app one of our programs."""
    host = '127.0.0.1'

    def __init__(self, identifier):
        self.identifier, self.pid = identifier, None

    def launch(self, app):
        said = subprocess.run(['xcrun', 'simctl', 'launch', self.identifier, app], check=True,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120).stdout
        return int(said.rsplit(':', 1)[1])

    def open(self):
        self.pid = self.launch(APP)

    def home(self):
        # Another app in front is the same to ours, and simctl has no Home.
        self.launch('com.apple.Preferences')

    def kill(self):
        os.kill(self.pid, 9)
        time.sleep(1)

    def memory(self):
        rss = subprocess.run(['ps', '-o', 'rss=', '-p', str(self.pid)], capture_output=True, text=True).stdout
        return int(rss) // 1024


def until(is_so, what, within):
    end = time.time() + within
    while time.time() < end:
        try:
            if is_so():
                return
        except (OSError, ValueError):
            pass  # The app isn't up yet.
        time.sleep(0.5)
    raise Failed(f'not within {within} s: {what}')


class Round:
    def __init__(self, device):
        self.device = device
        self.number = 0
        self.before = {}

    # -- what the steps are made of

    def ctl(self, **what):
        get(SITE, '/ctl?' + '&'.join(f'{key}={value}' for key, value in what.items()))

    def open(self):
        self.device.open()
        until(lambda: get(REMOTE, '/who') is not None and get(REMOTE, '/state', 20) is not None, 'the app answers', 90)
        get(REMOTE, '/open?tab=downloads')

    def begin(self):
        """Opens the app. What an earlier round left there, in a folder that may be gone, keeps its number."""
        self.open()
        self.number = max((row['i'] or 0 for row in get(REMOTE, '/state')), default=0)
        self.first = self.number + 1
        # The streams with two sounds have to become files with both.
        get(REMOTE, '/set?sound=hi')

    def end(self):
        """Nothing of this round stays."""
        for i in range(self.first, self.number + 1):
            if row := self.of(i):
                self.order(i, 'delete' if row['phase'] == 'done' else 'cancel')
        get(REMOTE, '/set?folder=&sound=')

    def start(self, mb):
        self.number += 1
        i = self.number
        got = get(REMOTE, f'/start?i={i}&mb={mb}&site={self.device.host}:{SITE}')
        if got != {'started': 'started'}:
            raise Failed(f'film {i} did not start: {got}')
        return i

    def start_stream(self, name):
        if 'HLS' not in os.environ:
            raise Failed('where are the streams? Set HLS')
        self.number += 1
        i = self.number
        # The site counts by the stream's name, and an earlier step may have had the same.
        self.before[name] = self.sent(name)
        got = get(REMOTE, f'/start?i={i}&list={name}/{STREAMS_AND_BIG[name][0]}&site={self.device.host}:{SITE}')
        if got != {'started': 'started'}:
            raise Failed(f'stream {name} did not start: {got}')
        return i

    def whole_stream(self, i, name, within=300):
        row = self.until_phase(i, 'done', 'failed', within=within)
        if row['phase'] != 'done':
            raise Failed(f'stream {name} is {row}')
        # With two sounds the app writes the wished one first, and the wish here is Hindi.
        there = f"{os.environ['HLS']}/right"
        file = f'{there}/hi/{STREAMS_AND_BIG[name][1]}'
        if not os.path.exists(file):
            file = f'{there}/{STREAMS_AND_BIG[name][1]}'
        with open(file, 'rb') as sample:
            right = hashlib.sha256(sample.read()).hexdigest()
        got = get(REMOTE, f'/sum?i={i}', 120)
        if got.get('sha256') != right:
            raise Failed(f'stream {name}: {got}, and right are {os.path.getsize(file)} bytes')
        if row['total'] != got['length'] or row['guess']:
            raise Failed(f'stream {name} has {got["length"]} bytes, and its row says {row}')
        return name

    def of(self, i):
        for row in get(REMOTE, '/state'):
            if row['i'] == i:
                return row
        return None

    def order(self, i, what):
        got = get(REMOTE, f'/order?i={i}&do={what}')
        if 'done' not in got:
            raise Failed(f'{what} of film {i}: {got}')

    def sent(self, i):
        return sum(line['sent'] for line in get(SITE, '/log') if line['i'] == i)

    def until_sent(self, i, mb, within=120):
        there = self.before.get(i, 0)
        until(lambda: self.sent(i) - there >= mb << 20, f'{mb} MB of film {i} were sent', within)

    def until_phase(self, i, *phases, within=120):
        def is_so():
            row = self.of(i)
            return row is not None and row['phase'] in phases
        try:
            until(is_so, '', within)
        except Failed:
            raise Failed(f'film {i} is {self.of(i)}, not {phases}, after {within} s') from None
        return self.of(i)

    def whole(self, i, mb, within=300):
        row = self.until_phase(i, 'done', 'failed', within=within)
        if row['phase'] != 'done':
            raise Failed(f'film {i} is {row}')
        got = get(REMOTE, f'/check?i={i}&mb={mb}', 120)
        if got != {'file': 'right'}:
            raise Failed(f'film {i}: {got}')
        again = self.sent(i) / (1 << 20) - mb
        return f'film {i} right, {again:.1f} MB sent twice'

    # -- the steps

    def six(self, _):
        """Six at once: three run (on iOS as many as its system wants), and all come whole."""
        self.ctl(kbps=40000)
        films = [self.start(20) for _ in range(6)]
        said = [self.whole(i, 20) for i in films]
        # A line counts as open until its socket is closed, a moment after its film is whole.
        log = [line for line in get(SITE, '/log') if line['i'] in films]
        most = max(sum(other['at'] <= line['at'] < (other['over'] or 1 << 60) - 250 for other in log) for line in log)
        # iOS has no queue of ours: its system takes all six, and runs as many as it wants.
        if most > 3 and not isinstance(self.device, IPhone):
            raise Failed(f'{most} ran at once')
        return f'{len(said)} right, {most} at once'

    def home(self, seconds):
        """At Home, and back."""
        self.ctl(kbps=4000)
        i = self.start(40)
        self.until_sent(i, 5)
        self.device.home()
        before = self.sent(i)
        time.sleep(seconds or 60)
        behind = (self.sent(i) - before) / (1 << 20)
        self.ctl(kbps=0)
        self.open()
        return f'{behind:.1f} MB came meanwhile; ' + self.whole(i, 40)

    def kill(self, _):
        """Killed without a word, and Library opened again."""
        self.ctl(kbps=16000)
        runs, paused = self.start(40), self.start(40)
        for i in (runs, paused):
            self.until_sent(i, 10)
        self.order(paused, 'pause')
        self.device.kill()
        self.ctl(kbps=0)
        self.open()
        said = self.whole(runs, 40)
        row = self.of(paused)
        if row['phase'] != 'paused':
            raise Failed(f'the paused one is {row}')
        self.order(paused, 'resume')
        return said + '; paused: ' + self.whole(paused, 40)

    def restart(self, _):
        """The device started again."""
        self.ctl(kbps=16000)
        i = self.start(40)
        self.until_sent(i, 15)
        self.device.restart()
        self.ctl(kbps=0)
        self.open()
        return self.whole(i, 40)

    def flight(self, seconds):
        """Without a network for a while. The remote control needs none."""
        self.ctl(kbps=8000)
        i = self.start(40)
        self.until_sent(i, 10)
        self.device.network(False)
        try:
            row = self.until_phase(i, 'waiting', within=120)
            if row['problem'] not in ('noNetwork', None):
                raise Failed(f'without a network it is {row}')
            time.sleep(seconds or 60)
            # Every two minutes it tries once, and says so as long as that takes.
            row = self.until_phase(i, 'waiting', within=30)
        finally:
            self.device.network(True)
        self.ctl(kbps=0)
        since = time.time()
        said = self.whole(i, 40)
        return f'{said}, {time.time() - since:.0f} s after the network was back'

    def full(self, _):
        """No room left in the middle of it."""
        self.ctl(kbps=8000)
        i = self.start(60)
        self.until_sent(i, 5)
        self.device.fill(10)
        try:
            row = self.until_phase(i, 'failed', within=180)
            if row['problem'] != 'noSpace':
                raise Failed(f'on a full disk it is {row}')
        finally:
            self.device.empty()
        self.ctl(kbps=0)
        self.order(i, 'retry')
        return self.whole(i, 60)

    def gone(self, _):
        """The link dies half-way, and comes back."""
        self.ctl(kbps=16000)
        i = self.start(40)
        self.until_sent(i, 15)
        self.ctl(i=i, how='gone')
        row = self.until_phase(i, 'failed')
        if row['problem'] != 'linkExpired' or not row['received']:
            raise Failed(f'after its link died it is {row}')
        self.ctl(i=i, how='plain')
        self.ctl(kbps=0)
        self.order(i, 'retry')
        return self.whole(i, 40)

    def cut(self, _):
        """The line is cut five times."""
        self.ctl(kbps=30000)
        i = self.start(60)
        for mb in (8, 16, 24, 32, 40):
            self.until_sent(i, mb)
            self.ctl(i=i, how='cut')
            time.sleep(0.5)
            self.ctl(i=i, how='plain')
        return self.whole(i, 60)

    def connections(self, _):
        """The same film over 1, 4 and 8 connections."""
        said = []
        for number in (1, 4, 8):
            get(REMOTE, f'/set?connections={number}')
            self.ctl(kbps=20000)
            i = self.start(40)
            since = time.time()
            self.whole(i, 40)
            said.append(f'{number}: {time.time() - since:.0f} s')
        get(REMOTE, '/set?connections=')
        self.ctl(kbps=0)
        return 'right, ' + ', '.join(said)

    def noranges(self, _):
        """A site that always sends the whole film."""
        self.ctl(kbps=0, i='*', how='noranges')
        try:
            return self.whole(self.start(20), 20)
        finally:
            self.ctl(i='*', how='plain')

    def streams(self, _):
        """Each kind of stream becomes the file that it has to become."""
        self.ctl(kbps=0)
        films = [(self.start_stream(name), name) for name in STREAMS
                 if os.path.isdir(f"{os.environ.get('HLS')}/streams/{name}")]
        return 'right: ' + ' '.join(self.whole_stream(i, name) for i, name in films)

    def bigparts(self, _):
        """Parts of 58 MB, and how much memory they take on top (5D-R9: 150 MB at most)."""
        said = []
        for name in BIG:
            self.ctl(kbps=0)
            before = self.device.memory()
            i = self.start_stream(name)
            most = before
            while (self.of(i) or {}).get('phase') not in ('done', 'failed'):
                most = max(most, self.device.memory())
            self.whole_stream(i, name)
            said.append(f'{name} took {most - before} MB on top of {before}')
        return ', '.join(said)

    def streamkill(self, _):
        """Streams killed without a word, one that runs and one that is paused."""
        self.ctl(kbps=8000)
        runs, paused = self.start_stream('F'), self.start_stream('S')
        for i, name in ((runs, 'F'), (paused, 'S')):
            self.until_sent(name, 5)
        self.order(paused, 'pause')
        self.device.kill()
        self.ctl(kbps=0)
        self.open()
        said = self.whole_stream(runs, 'F')
        row = self.of(paused)
        if row['phase'] != 'paused' or not row['received']:
            raise Failed(f'the paused one is {row}')
        self.order(paused, 'resume')
        return said + ' and paused ' + self.whole_stream(paused, 'S')

    def streamhome(self, seconds):
        """A stream while the app is out of sight, and back."""
        self.ctl(kbps=2000)
        i = self.start_stream('F')
        self.until_sent('F', 3)
        self.device.home()
        before = self.sent('F')
        time.sleep(seconds or 60)
        behind = (self.sent('F') - before) / (1 << 20)
        self.ctl(kbps=0)
        self.open()
        return f'{behind:.1f} MB came meanwhile; ' + self.whole_stream(i, 'F')

    def streamgone(self, _):
        """A stream's link dies half-way, and comes back."""
        self.ctl(kbps=8000)
        i = self.start_stream('E')
        self.until_sent('E', 5)
        self.ctl(i='E', how='gone')
        row = self.until_phase(i, 'failed')
        if row['problem'] != 'linkExpired' or not row['received']:
            raise Failed(f'after its link died it is {row}')
        self.ctl(i='E', how='plain')
        self.ctl(kbps=0)
        self.order(i, 'retry')
        return self.whole_stream(i, 'E')

    def streamfull(self, _):
        """No room left in the middle of a stream, an mp4 and a transport stream."""
        said = []
        for name in ('F', 'S'):
            self.ctl(kbps=8000)
            i = self.start_stream(name)
            self.until_sent(name, 5)
            self.device.fill(5)
            try:
                row = self.until_phase(i, 'failed', within=180)
                if row['problem'] != 'noSpace' or not row['received']:
                    raise Failed(f'on a full disk it is {row}')
            finally:
                self.device.empty()
            before = self.sent(name)
            self.ctl(kbps=0)
            self.order(i, 'retry')
            self.whole_stream(i, name)
            all_of_it = os.path.getsize(f"{os.environ['HLS']}/right/{STREAMS[name][1]}")
            if self.sent(name) - before > all_of_it - row['received'] + (12 << 20):
                raise Failed(f'stream {name} began anew: {row}, and then {self.sent(name) - before} bytes')
            said.append(f'{name} went on from {row["received"] >> 20} MB')
        return ', '.join(said)

    def remove(self, _):
        """Removed while it runs: nothing of it stays, and nothing comes."""
        self.ctl(kbps=8000)
        i = self.start(40)
        self.until_sent(i, 5)
        self.order(i, 'cancel')
        until(lambda: self.of(i) is None, 'its row is gone', 30)
        time.sleep(1)
        before = self.sent(i)
        time.sleep(3)
        if self.sent(i) != before:
            raise Failed('it goes on without a row')
        return 'gone'

    def stranger(self, _):
        """Cancelled while somebody else's film lies at its place: that one stays."""
        self.ctl(kbps=8000)
        for is_killed in (False, True):
            i = self.start(40)
            self.until_sent(i, 5)
            path = get(REMOTE, f'/leave?i={i}')['path']
            if not path:
                raise Failed(f'film {i} has no place yet: {self.of(i)}')
            if is_killed:
                self.device.kill()
                self.open()
            self.order(i, 'cancel')
            until(lambda: self.of(i) is None, 'its row is gone', 30)
            time.sleep(1)
            if get(REMOTE, f'/left?path={urllib.parse.quote(path)}') != {'left': True}:
                raise Failed("somebody else's film is gone")
        self.ctl(kbps=0)
        return 'it stayed, also after a kill'

    def say_all(self):
        """What the app says of each film, to find out why a step failed."""
        try:
            for row in get(REMOTE, '/state'):
                print(f'     {row}', flush=True)
        except OSError as error:
            print(f'     the app does not answer: {error}', flush=True)

    def run(self, steps):
        failed = 0
        for step in steps:
            name, _, number = step.partition('=')
            since = time.time()
            try:
                said = getattr(self, name)(int(number) if number else None)
                print(f'PASS {step} ({time.time() - since:.0f} s): {said}', flush=True)
            except (Failed, OSError, subprocess.SubprocessError) as error:
                failed += 1
                print(f'FAIL {step} ({time.time() - since:.0f} s): {error}', flush=True)
                self.say_all()
                self.ctl(kbps=0, i='*', how='plain')
        return failed


def main(arguments):
    if len(arguments) < 2:
        sys.exit(__doc__)
    kind, _, app = arguments[0].partition('=')
    if kind != '--desktop':
        todo = Round(IPhone(app) if kind == '--simulator' else Android(arguments[0]))
        todo.begin()
        failed = todo.run(arguments[1:])
        todo.end()
        sys.exit(1 if failed else 0)
    todo = Round(Desktop(app))
    try:
        todo.begin()
        got = get(REMOTE, f'/set?folder={urllib.parse.quote(todo.device.folder)}')
        if got != {'set': True}:
            sys.exit(f'the folder: {got}')
        failed = todo.run(arguments[1:])
        todo.end()
    finally:
        todo.device.kill()
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main(sys.argv[1:])

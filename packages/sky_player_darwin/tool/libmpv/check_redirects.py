#!/usr/bin/env python3
"""Checks which of a source's headers the servers get when an address is redirected.

usage: check_redirects.py [SKYMPV]

SKYMPV is the library in the framework for the Mac, without it the one in this package. It plays from two servers
on this Mac, as the app does through mpv's client API. All headers have to go wherever a redirect leads, but for
Authorization: that one is only for the server the address names (patches/ffmpeg-authorization-redirect.patch), which
is its scheme, its host and its port. Behind a redirect to another one nothing that a playlist names gets it there. The
servers note the names of the headers and never a value.

Each server answers http and https on its one port, with a certificate that macOS's openssl makes for the run. So mpv
doesn't look at certificates here.
"""

import ctypes
import http.server
import io
import os
import pathlib
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import wave

HEADERS = ['Authorization', 'Cookie', 'Referer', 'X-Made-Up']
ELSEWHERE = HEADERS[1:]
LIBRARY = (
    pathlib.Path(__file__).resolve().parents[2]
    / 'darwin/sky_player_darwin/Frameworks/SkyMpv.xcframework/macos-arm64_x86_64/SkyMpv.framework/SkyMpv'
)
OPENSSL = '/usr/bin/openssl'
END_FILE, PLAYBACK_RESTART = 7, 21  # events of mpv
# A part of a playlist: 5.5 seconds of silence, as AAC in ADTS. The last two are under a key.
PART = bytes.fromhex('fff1508001bffc 211004608c1c') * 237
PARTS, CLEAR = 14, 12

redirects = {}  # path -> address
files = {}  # path -> (type, bytes)
requests = []  # (address, names of the headers it came with, number of the connection)


def silence(seconds):
    file = io.BytesIO()
    with wave.open(file, 'wb') as sound:
        sound.setparams((2, 2, 44100, 0, 'NONE', None))
        sound.writeframes(bytes(4 * 44100 * seconds))
    return file.getvalue()


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'  # a connection stays open for the next request

    def do_GET(self):
        names = [name for name in HEADERS if name in self.headers]
        scheme = 'https' if isinstance(self.connection, ssl.SSLSocket) else 'http'
        requests.append((f'{scheme}://{self.headers["Host"]}{self.path}', names, self.client_address[1]))
        if self.path in redirects:
            self.send_response(302)
            self.send_header('Location', redirects[self.path])
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        kind, data = files[self.path]
        start = int(self.headers.get('Range', 'bytes=0-')[6:].split('-')[0])
        self.send_response(206 if 'Range' in self.headers else 200)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(data) - start))
        if 'Range' in self.headers:
            self.send_header('Content-Range', f'bytes {start}-{len(data) - 1}/{len(data)}')
        self.end_headers()
        try:
            self.wfile.write(data[start:])
        except OSError:
            self.close_connection = True  # mpv has seeked, or has enough

    def log_message(self, *_):
        pass


class Server(http.server.ThreadingHTTPServer):
    def __init__(self, tls):
        super().__init__(('127.0.0.1', 0), Handler)
        self.tls = tls
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def finish_request(self, request, client_address):
        if request.recv(1, socket.MSG_PEEK) == b'\x16':  # how a TLS connection begins
            request = self.tls.wrap_socket(request, server_side=True)
        super().finish_request(request, client_address)

    def handle_error(self, *_):
        pass  # mpv has gone away; what it should have asked for and didn't is noticed below


def make_tls():
    with tempfile.TemporaryDirectory() as folder:
        both = f'{folder}/both.pem'
        command = [OPENSSL, 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=localhost', '-days', '2']
        subprocess.run([*command, '-keyout', both, '-out', f'{folder}/cert.pem'], check=True, capture_output=True)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(f'{folder}/cert.pem', both)
    return tls


def add_playlist(path, part):
    """Names its parts by `part`, which gets their number."""
    lines = ['#EXTM3U', '#EXT-X-VERSION:3', '#EXT-X-TARGETDURATION:6', '#EXT-X-PLAYLIST-TYPE:VOD']
    for i in range(PARTS):
        if i == CLEAR:
            lines.append(f'#EXT-X-KEY:METHOD=AES-128,URI="/key",IV=0x{bytes(16).hex()}')
        lines += ['#EXTINF:5.500,', part.format(i)]
    files[path] = ('application/vnd.apple.mpegurl', '\n'.join([*lines, '#EXT-X-ENDLIST', '']).encode())


def play(mpv, address, wanted):
    """Opens an address and seeks in it, and goes on until each of the `wanted` ones was asked for. Says whether it
    played."""
    player = ctypes.c_void_p(mpv.mpv_create())
    options = {
        'vid': 'no',
        'ao': 'null',
        'start': '30',
        'tls-verify': 'no',
        'referrer': 'http://made.up/',
        'http-header-fields': 'Authorization: made-up,Cookie: made=up,X-Made-Up: made-up',
    }
    for name, value in options.items():
        if mpv.mpv_set_option_string(player, name.encode(), value.encode()) < 0:
            sys.exit(f"mpv doesn't take the option {name}")
    mpv.mpv_initialize(player)
    mpv.mpv_command(player, (ctypes.c_char_p * 3)(b'loadfile', address.encode(), None))
    event = -1
    while event not in (0, END_FILE, PLAYBACK_RESTART):  # 0 is no event for 20 seconds
        event = mpv.mpv_wait_event(player, ctypes.c_double(20))[0]
    until = time.monotonic() + 10
    while not set(wanted) <= {it[0] for it in requests} and time.monotonic() < until:
        time.sleep(0.05)
    mpv.mpv_terminate_destroy(player)
    return event == PLAYBACK_RESTART


def main():
    mpv = ctypes.CDLL(str(sys.argv[1] if len(sys.argv) > 1 else LIBRARY))
    mpv.mpv_create.restype = ctypes.c_void_p
    mpv.mpv_wait_event.restype = ctypes.POINTER(ctypes.c_int)

    tls = make_tls()
    ports = [Server(tls).server_port for _ in range(2)]
    first, second = (f'127.0.0.1:{port}' for port in ports)
    home, away, secure, other_host = f'http://{first}', f'http://{second}', f'https://{first}', f'http://localhost:{ports[0]}'
    redirects.update({
        '/same': f'{home}/film',
        '/port': f'{away}/film',
        '/host': f'{other_host}/film',
        '/secure': f'{secure}/film',
        '/stays-secure': f'{secure}/film',
        '/open': f'{home}/film',
        '/away': f'{away}/back',
        '/back': f'{home}/film',
        '/sent.m3u8': f'{away}/list.m3u8',
        **{f'/far{i}.aac': f'{away}/part{i}.aac' for i in range(PARTS)},
    })
    key = os.urandom(16)
    encrypt = [OPENSSL, 'enc', '-aes-128-cbc', '-K', key.hex(), '-iv', bytes(16).hex()]
    hidden = subprocess.run(encrypt, input=PART, check=True, capture_output=True).stdout
    files.update({'/film': ('audio/wav', silence(60)), '/key': ('application/octet-stream', key)})
    files.update({f'/part{i}.aac': ('audio/aac', hidden if i >= CLEAR else PART) for i in range(PARTS)})
    add_playlist('/list.m3u8', '/part{}.aac')
    add_playlist('/far.m3u8', '/far{}.aac')
    # From the one that holds the 30th second on.
    behind = range(5, PARTS)

    failed = False
    for what, address, names, twice in (
        ('no redirect', f'{home}/film', {}, True),
        ('to the same server', f'{home}/same', {f'{home}/film': HEADERS}, True),
        ('to another port', f'{home}/port', {f'{away}/film': ELSEWHERE}, True),
        ('to another host', f'{home}/host', {f'{other_host}/film': ELSEWHERE}, True),
        ('to https on the same port', f'{home}/secure', {f'{secure}/film': ELSEWHERE}, True),
        ('https to the same server', f'{secure}/stays-secure', {f'{secure}/film': HEADERS}, True),
        ('https to http', f'{secure}/open', {f'{home}/film': ELSEWHERE}, True),
        ('away and home again', f'{home}/away', {f'{away}/back': ELSEWHERE, f'{home}/film': HEADERS}, True),
        ('a playlist, its parts and its key', f'{home}/list.m3u8',
         {f'{home}/key': HEADERS, **{f'{home}/part{i}.aac': HEADERS for i in behind}}, False),
        ('a playlist whose parts are elsewhere', f'{home}/far.m3u8',
         {f'{home}/key': HEADERS, **{f'{home}/far{i}.aac': HEADERS for i in behind},
          **{f'{away}/part{i}.aac': ELSEWHERE for i in behind}}, False),
        ('a playlist on another port, its parts and its key', f'{home}/sent.m3u8',
         {f'{away}/list.m3u8': ELSEWHERE, f'{away}/key': ELSEWHERE,
          **{f'{away}/part{i}.aac': ELSEWHERE for i in behind}}, False),
    ):
        requests.clear()
        wanted = {address: HEADERS, **names}
        played = play(mpv, address, wanted)
        asked = list(requests)
        # What was asked for besides, such as a playlist's first part, has to follow the same rule.
        rule = {f'{away}/part': ELSEWHERE, f'{home}/part': HEADERS, f'{home}/far': HEADERS}
        wrong = []
        for url, got, _ in asked:
            right = wanted.get(url) or next((it for start, it in rule.items() if url.startswith(start)), None)
            if got != right:
                wrong.append(f'{url} got {got}')
        for url in wanted:
            # Each address of a film is asked again for the seek, which starts from the first one with all headers.
            if sum(it[0] == url for it in asked) < (2 if twice else 1):
                wrong.append(f'{url} was not asked {"twice" if twice else "for"}')
        if address.endswith('/list.m3u8'):
            shared = [it[2] for it in asked if '/part' in it[0]]
            if max(map(shared.count, shared), default=0) < 3:
                wrong.append('its parts did not share a connection')
        if not played:
            wrong.append("mpv didn't play it")
        print(f'{what}: {"; ".join(dict.fromkeys(wrong)) or "ok"}')
        failed = failed or bool(wrong)
    sys.exit(failed)


if __name__ == '__main__':
    main()

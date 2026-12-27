"""Loads a libmpv of ours and asks it for what the app needs of it. One line for each rule, with what it found; the
first broken rule ends it.

    python3 -I tool/check_libmpv.py LIBRARY

It runs on the library's own system and processor. check_libmpv_linux.sh calls it; on Windows it is called alone, beside
check_libmpv_windows.sh, which runs anywhere. It needs openssl, for the rules on https.
"""

import ctypes, functools, http.server, json, os, platform, re, shutil, ssl, struct, subprocess, sys, tempfile
import threading, time, wave, zlib
from ctypes import POINTER, Structure, c_char_p, c_double, c_int, c_uint64, c_ulong, c_void_p

FEATURES = {
    'Linux': '''alsa dmabuf-interop-gl dmabuf-wayland egl egl-wayland egl-x11 gl gpl iconv libass libcurl libplacebo
        pulse uchardet vaapi vaapi-wayland vaapi-x11 wayland x11 x11-clipboard zlib''',
    'Windows': '''cuda-hwaccel d3d-hwaccel d3d11 ffnvcodec gpl iconv libass libcurl libplacebo shaderc spirv-cross
        uchardet wasapi win32-desktop win32-smtc zlib''',
}.get(platform.system(), '').split()
if (platform.system(), platform.machine()) == ('Linux', 'x86_64'):
    FEATURES += ['ffnvcodec', 'cuda-hwaccel', 'cuda-interop']
# They would run code that a media folder or a user's own setup brings along.
NOT_FEATURES = r'cplugins|javascript|lua.*'
DECODERS = '''h264 hevc vp8 vp9 av1 mpeg2video mpeg4 vc1 aac ac3 eac3 dts truehd opus vorbis flac alac mp3
    pcm_s16le'''.split()
DEMUXERS = 'aac dash flac flv hls matroska mov mp3 mpegts ogg wav'.split()
PROTOCOLS = 'http https mms rtmp rtmps rtp rtsp rtsps udp'.split()


def ok(text):
    print('ok:', text, flush=True)


def fail(text):
    sys.exit('error: ' + text)


def lacks(wanted, there):
    return ' '.join(w for w in wanted if w not in there)


if len(sys.argv) != 2 or not os.path.isfile(sys.argv[1]):
    fail('usage: check_libmpv.py LIBRARY')
try:
    mpv = ctypes.CDLL(os.path.abspath(sys.argv[1]))
except OSError as error:
    fail(f'it does not load: {error}')


class LogMessage(Structure):
    _fields_ = [('prefix', c_char_p), ('level', c_char_p), ('text', c_char_p), ('log_level', c_int)]


class EndFile(Structure):
    _fields_ = [('reason', c_int), ('error', c_int)]


class Event(Structure):
    _fields_ = [('event_id', c_int), ('error', c_int), ('reply_userdata', c_uint64), ('data', c_void_p)]


for name, result, *arguments in (
    ('client_api_version', c_ulong),
    ('create', c_void_p),
    ('error_string', c_char_p, c_int),
    ('free', None, c_void_p),
    ('get_property_string', c_void_p, c_void_p, c_char_p),
    ('initialize', c_int, c_void_p),
    ('command', c_int, c_void_p, POINTER(c_char_p)),
    ('request_log_messages', c_int, c_void_p, c_char_p),
    ('set_option_string', c_int, c_void_p, c_char_p, c_char_p),
    ('terminate_destroy', None, c_void_p),
    ('wait_event', POINTER(Event), c_void_p, c_double),
):
    function = getattr(mpv, 'mpv_' + name)
    function.restype, function.argtypes = result, arguments
NONE, LOG_MESSAGE, END_FILE, FILE_LOADED = 0, 2, 7, 8

version = mpv.mpv_client_api_version()
if version < (2 << 16 | 6) or version >> 16 != 2:
    fail(f'its client API is {version >> 16}.{version & 0xffff}, not 2.6 or newer')
ok(f'loads, client API {version >> 16}.{version & 0xffff}')


class Player:
    def __init__(self, **options):
        self.log = []
        self.handle = mpv.mpv_create()
        if not self.handle:
            fail('mpv_create gives nothing')
        options = dict(config='no', vo='null', ao='null', ao_null_untimed='yes', idle='yes', **options)
        for name, value in options.items():
            self.check(mpv.mpv_set_option_string(self.handle, name.replace('_', '-').encode(), value.encode()), name)
        self.check(mpv.mpv_request_log_messages(self.handle, b'v'), 'mpv_request_log_messages')
        self.check(mpv.mpv_initialize(self.handle), 'mpv_initialize')

    def check(self, code, what):
        if code < 0:
            fail(f'{what}: {mpv.mpv_error_string(code).decode()}')

    def property(self, name):
        text = mpv.mpv_get_property_string(self.handle, name.encode())
        if not text:
            fail(f'it has no property {name}')
        value = ctypes.string_at(text).decode()
        mpv.mpv_free(text)
        return value

    # Reads events until the wanted one, or until none comes for the given time, and keeps the log.
    def wait(self, wanted, seconds):
        until = time.monotonic() + 60
        while time.monotonic() < until:
            event = mpv.mpv_wait_event(self.handle, seconds).contents
            if event.event_id == LOG_MESSAGE:
                message = ctypes.cast(event.data, POINTER(LogMessage)).contents
                self.log.append((message.prefix + b': ' + message.text).decode(errors='replace').rstrip())
            elif event.event_id == wanted:
                return event
        return None

    # How it ended: 0 at the end of the file, 4 with an error.
    def play(self, url):
        command = (c_char_p * 3)(b'loadfile', url.encode(), None)
        self.check(mpv.mpv_command(self.handle, command), 'loadfile')
        event = self.wait(END_FILE, 1)
        return ctypes.cast(event.data, POINTER(EndFile)).contents.reason if event else None

    def close(self):
        mpv.mpv_terminate_destroy(self.handle)


player = Player()
player.wait(NONE, 1)
versions = player.property('mpv-version'), player.property('ffmpeg-version')
if not re.match(r'mpv v\d+\.\d+', versions[0]):
    fail(f'it does not know its version: {versions[0]}')
# The app reads the numbers at the front, and at the end that patches/ffmpeg-dash-interrupt.patch is in.
if not re.fullmatch(r'n\d+\.\d+(\.\d+)?-dashfix', versions[1]):
    fail(f'its FFmpeg is {versions[1]}, not like n9.1-dashfix')
ok(f'{versions[0]}, FFmpeg {versions[1]}')

# mpv switches its curl off with an FFmpeg it does not trust with it. Then nothing would open https.
if player.property('curl-enabled') != 'yes':
    fail('curl-enabled is not yes: mpv would not open https')
ok('curl-enabled is yes')

features = next((line.split(': ')[-1].split() for line in player.log if 'List of enabled features' in line), [])
missing = lacks(FEATURES, features)
if missing:
    fail(f'it is built without {missing}. It has: {" ".join(features)}')
unwanted = [f for f in features if re.fullmatch(NOT_FEATURES, f)]
if unwanted:
    fail(f'it is built with {" ".join(unwanted)}')
ok(f'features: {" ".join(features)}')

decoders = {(d['codec'], d['driver']) for d in json.loads(player.property('decoder-list'))}
missing = lacks(DECODERS, {codec for codec, _ in decoders})
if missing:
    fail(f'it can\'t decode {missing}')
if ('av1', 'libdav1d') not in decoders:
    fail('it has no dav1d, so AV1 needs hardware')
demuxers = set(player.property('demuxer-lavf-list').split(','))
missing = lacks(DEMUXERS, demuxers)
if missing:
    fail(f'it can\'t read {missing}')
protocols = set(player.property('protocol-list').split(','))
missing = lacks(PROTOCOLS, protocols)
if missing:
    fail(f'it can\'t open {missing}')
player.close()
ok(f'{len(decoders)} decoders with {" ".join(DECODERS)}, {len(demuxers)} formats with {" ".join(DEMUXERS)}, '
   f'{len(protocols)} protocols with {" ".join(PROTOCOLS)}')


work = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
WORK = work.name

# FFmpeg says why a film can't be read to one mpv of a process only. The app starts another one when an mpv hangs, and
# that one has to hear it. Without patches/mpv-ffmpeg-log.patch it never does.
with open(WORK + '/broken.mp4', 'wb') as film:
    film.write(bytes.fromhex('00000018667479706d703432000000006d7034326d703431') + bytes(1000))
first, second = Player(), Player()
for when in 'beside an older mpv', 'after an older mpv has ended':
    second.log.clear()
    second.play(WORK + '/broken.mp4')
    if not any(line.startswith('ffmpeg') and 'moov' in line for line in second.log):
        fail(f'{when} it does not hear what FFmpeg says of a broken film: patches/mpv-ffmpeg-log.patch\n' +
             '\n'.join(second.log[-20:]))
    if first:
        first.close()
        first = None
second.close()
ok('a second mpv hears what FFmpeg says of a broken film')


# A certificate for this one run, from an authority for this one run. As a company's own often does, it doesn't say
# where to ask whether it was revoked, and Windows must not refuse it for that: patches/mpv-revocation.patch.
def openssl(*arguments):
    run = subprocess.run(['openssl', *arguments], cwd=WORK, capture_output=True, text=True)
    if run.returncode:
        fail(f'openssl made no certificate: {run.stderr[-500:]}')


CONFIG = '''[req]
distinguished_name = name
prompt = no
[name]
CN = %s
[extensions]
%s
'''
for file, name, extension in (
    ('ca', 'libmpv check', 'basicConstraints = critical, CA:TRUE'),
    ('server', '127.0.0.1', 'subjectAltName = IP:127.0.0.1'),
):
    with open(f'{WORK}/{file}.cnf', 'w') as config:
        config.write(CONFIG % (name, extension))
    openssl('req', '-config', file + '.cnf', '-newkey', 'rsa:2048', '-nodes', '-keyout', file + '.key',
            '-out', file + '.csr')
    by = ('-signkey', 'ca.key') if file == 'ca' else ('-CA', 'ca.pem', '-CAkey', 'ca.key', '-CAcreateserial')
    openssl('x509', '-req', '-in', file + '.csr', *by, '-days', '2', '-extfile', file + '.cnf',
            '-extensions', 'extensions', '-out', file + '.pem')


class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == self.server.gone_at:
            self.server.gone_at, self.server.gone_until = None, time.monotonic() + 2
        if time.monotonic() < self.server.gone_until:
            self.close_connection = True
        elif self.path == '/moved':
            self.send_response(302)
            self.send_header('Location', self.server.moved_to)
            self.send_header('Content-Length', '0')
            self.end_headers()
        else:
            self.server.got = self.headers
            self.server.given.append(self.path)
            if self.path in LISTS:
                self.server.at_once += 1
                self.server.most = max(self.server.most, self.server.at_once)
                time.sleep(0.5)
                self.server.at_once -= 1
            super().do_GET()

    def log_message(self, *_):
        pass


# With gone_at it is gone for two seconds, once somebody asks for that file: it breaks off every connection.
class Server(http.server.ThreadingHTTPServer):
    def __init__(self, gone_at=None):
        super().__init__(('127.0.0.1', 0), functools.partial(Handler, directory=WORK + '/www'))
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(WORK + '/server.pem', WORK + '/server.key')
        self.socket = context.wrap_socket(self.socket, server_side=True)
        self.url = f'https://127.0.0.1:{self.server_port}'
        self.given, self.gone_at, self.gone_until = [], gone_at, 0
        self.at_once = self.most = 0
        threading.Thread(target=self.serve_forever, daemon=True).start()

    # A client that does not trust the certificate hangs up; that is no news.
    def handle_error(self, *_):
        pass


os.mkdir(WORK + '/www')
with wave.open(WORK + '/www/sound.wav', 'wb') as sound:
    sound.setnchannels(2)
    sound.setsampwidth(2)
    sound.setframerate(48000)
    sound.writeframes(bytes(4 * 9600))
# The same as HLS, in three parts: each a second of MP3 frames without a sound in them.
PARTS = ['/1.mp3', '/2.mp3', '/3.mp3']
with open(WORK + '/www/sound.m3u8', 'w') as playlist:
    playlist.write('#EXTM3U\n#EXT-X-TARGETDURATION:2\n')
    for name in PARTS:
        with open(WORK + '/www' + name, 'wb') as part:
            part.write((bytes.fromhex('fffb9064') + bytes(413)) * 40)
        playlist.write(f'#EXTINF:1.04,\n{name}\n')
    playlist.write('#EXT-X-ENDLIST\n')

# A playlist of four qualities with something before its first line. The server doesn't have the first quality's own.
LISTS = [f'/list{number}.m3u8' for number in range(4)]
with open(WORK + '/www/qualities.m3u8', 'w', encoding='utf-8') as playlist:
    playlist.write('\ufeff\n#EXTM3U\n')
    for number, name in enumerate(LISTS):
        playlist.write(f'#EXT-X-STREAM-INF:BANDWIDTH={number + 1}00000\n{name}\n')
        if number:
            shutil.copy(WORK + '/www/sound.m3u8', WORK + '/www' + name)


def png_chunk(name, data):
    return struct.pack('>I', len(data)) + name + data + struct.pack('>I', zlib.crc32(name + data))


# One dot, and a comment that makes it 5 KB.
PICTURE = (b'\x89PNG\r\n\x1a\n' + png_chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)) +
           png_chunk(b'tEXt', b'Comment\0' + b'a' * 5000) + png_chunk(b'IDAT', zlib.compress(bytes(4))) +
           png_chunk(b'IEND', b''))


# The packets of MPEG-TS that data takes, the last one filled up.
def ts_packets(pid, count, data):
    out = b''
    for i in range(0, len(data), 184):
        piece = data[i:i + 184]
        fill = 184 - len(piece)
        flags = 0x10 if not fill else 0x30
        out += struct.pack('>BHB', 0x47, (0x4000 if i == 0 else 0) | pid, flags | (count + i // 184) % 16)
        out += (bytes([fill - 1]) + (b'\0' + b'\xff' * (fill - 2) if fill > 1 else b'') if fill else b'') + piece
    return out


# A table of MPEG-TS with its checksum, in one packet.
def ts_table(pid, data):
    data = data[:1] + struct.pack('>H', 0xb000 | len(data) + 1) + data[3:]
    crc = 0xffffffff
    for byte in data:
        crc ^= byte << 24
        for _ in range(8):
            crc = (crc << 1 ^ (0x04c11db7 if crc & 0x80000000 else 0)) & 0xffffffff
    data = b'\0' + data + struct.pack('>I', crc)
    return ts_packets(pid, 0, data.ljust(184, b'\xff'))


# The same sound in MPEG-TS, each part with a picture in front, as hosts have it that take pictures only.
HIDDEN = ['/1.png', '/2.png', '/3.png']
with open(WORK + '/www/hidden.m3u8', 'w') as playlist:
    playlist.write('#EXTM3U\n#EXT-X-TARGETDURATION:2\n')
    for number, name in enumerate(HIDDEN):
        part = ts_table(0, bytes.fromhex('0000000001c100000001e100'))
        part += ts_table(256, bytes.fromhex('0200000001c10000e101f00003e101f000'))
        for frame in range(40):
            clock = 90000 + 2351 * (40 * number + frame)
            clock = struct.pack('>BHH', 0x21 | clock >> 29 & 14, clock >> 14 & 0xfffe | 1, clock << 1 & 0xfffe | 1)
            sound = b'\x80\x80\x05' + clock + bytes.fromhex('fffb9064') + bytes(413)
            part += ts_packets(257, 3 * (40 * number + frame), b'\0\0\1\xc0' + struct.pack('>H', len(sound)) + sound)
        with open(WORK + '/www' + name, 'wb') as file:
            file.write(PICTURE + part)
        playlist.write(f'#EXTINF:1.04,\n{name}\n')
    playlist.write('#EXT-X-ENDLIST\n')
server, other = Server(), Server()
url = server.url + '/sound.wav'

for path, what in (('/sound.wav', 'a sound'), ('/sound.m3u8', 'an HLS stream: does its FFmpeg know https?')):
    player = Player(tls_ca_file=WORK + '/ca.pem')
    ended = player.play(server.url + path)
    if ended != 0:
        fail(f'it does not play over https {what} (end: {ended}):\n' + '\n'.join(player.log[-20:]))
    player.close()
player = Player()
ended = player.play(url)
if ended != 4:
    fail(f'it plays over https without knowing the certificate (end: {ended})')
player.close()
ok('plays a sound and an HLS stream over https, and refuses to when it does not know the certificate')

player = Player(tls_ca_file=WORK + '/ca.pem')
ended = player.play(server.url + '/hidden.m3u8')
missing = lacks(HIDDEN, server.given)
if ended != 0 or missing or not any('--aid=1' in line and 'mp3' in line for line in player.log):
    fail(f'it does not play an HLS stream whose parts begin with a picture (end: {ended}), and leaves out '
         f'{missing or "nothing"}: patches/ffmpeg-hls-picture.patch\n' + '\n'.join(player.log[-20:]))
player.close()
ok('plays an HLS stream whose parts begin with a picture')

# patches/ffmpeg-hls-first-line.patch, -refused-first, -list and -side-by-side, and patches/mpv-side-by-side.patch.
player = Player(tls_ca_file=WORK + '/ca.pem', pause='yes')
player.check(mpv.mpv_command(player.handle, (c_char_p * 3)(b'loadfile', (server.url + '/qualities.m3u8').encode(), None)),
             'loadfile')
if not player.wait(FILE_LOADED, 1):
    fail('it does not open an HLS stream with something before its first line, whose first quality is refused:\n' +
         '\n'.join(player.log[-20:]))
known = player.property('metadata/by-key/hls_list')
length = float(player.property('duration'))
if not known.startswith('index=1 first=0 parts=3 length=3.120 ') or ' ends=1 ' not in known or not 3 < length < 3.3:
    fail(f'its playlist says "{known}", and the film is {length} s long, not 3.12')
if server.most != len(LISTS):
    fail(f'it asks for {server.most} of {len(LISTS)} playlists at once')
player.close()
ok('opens an HLS stream whose first quality is refused, asks for its playlists side by side, and knows what they say')

# Without patches/mpv-patience.patch FFmpeg goes on with the next part when it can't get one.
lost = Server(gone_at=PARTS[1])
player = Player(tls_ca_file=WORK + '/ca.pem', curl_patience='yes', curl_silence_timeout='15')
ended = player.play(lost.url + '/sound.m3u8')
missing = lacks(PARTS, lost.given)
if ended != 0 or missing:
    fail(f'a server that is gone for two seconds costs it {missing} (end: {ended}):\n' +
         '\n'.join(player.log[-20:]))
player.close()
ok('waits for a server that is gone for two seconds, and loses nothing')

# Another port is another host to curl.
server.moved_to = other.url + '/sound.wav'
player = Player(tls_ca_file=WORK + '/ca.pem', http_header_fields='Cookie: a=b,Authorization: c,X-D: e')
ended = player.play(server.url + '/moved')
if ended != 0:
    fail(f'it does not follow a redirect to another host (end: {ended}):\n' + '\n'.join(player.log[-20:]))
player.close()
sent = [name for name in ('Cookie', 'Authorization', 'X-D') if name in other.got]
if sent != ['Cookie', 'X-D']:
    fail(f'to the host a redirect leads to it sends {sent}, not Cookie and X-D: patches/curl-cookie-redirect.patch')
ok('sends a cookie also to the host a redirect leads to, but no Authorization')
print(f'ok: {sys.argv[1]} does all the app needs')

# play.py LIBMPV_SO_2 FILM OUT_DIR [COMMAND...]: plays the film on the Wayland display in the environment, without X11, and
# says what the compositor made of it. COMMAND runs in the middle of the film: a program that takes a picture of the screen.
# OUT_DIR gets mpv's log, mpv's own picture of its window, and every word between mpv and the compositor.
import ctypes, os, re, subprocess, sys, time
from ctypes import POINTER, Structure, c_char_p, c_double, c_int, c_uint64, c_void_p

LIB, FILM, OUT = sys.argv[1:4]
COMMAND = sys.argv[4:]
FILE_LOADED, END_FILE, PLAYBACK_RESTART = 8, 7, 21


def ok(text):
    print('ok:', text, flush=True)


def fail(text):
    print('error:', text, flush=True)
    os._exit(1)


# libwayland writes them to file number 2 when it is told to, so Python's own errors go elsewhere.
os.environ['WAYLAND_DEBUG'] = '1'
os.dup2(os.open(OUT + '/wayland.log', os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644), 2)
sys.stderr = sys.stdout


class Event(Structure):
    _fields_ = [('id', c_int), ('error', c_int), ('userdata', c_uint64), ('data', c_void_p)]


class EndFile(Structure):
    _fields_ = [('reason', c_int), ('error', c_int)]


mpv = ctypes.CDLL(LIB)
for name, result, *arguments in (
    ('create', c_void_p),
    ('error_string', c_char_p, c_int),
    ('free', None, c_void_p),
    ('get_property_string', c_void_p, c_void_p, c_char_p),
    ('initialize', c_int, c_void_p),
    ('command', c_int, c_void_p, POINTER(c_char_p)),
    ('set_option_string', c_int, c_void_p, c_char_p, c_char_p),
    ('terminate_destroy', None, c_void_p),
    ('wait_event', POINTER(Event), c_void_p, c_double),
):
    function = getattr(mpv, 'mpv_' + name)
    function.restype, function.argtypes = result, arguments


def check(code, what):
    if code < 0:
        fail(f'{what}: {mpv.mpv_error_string(code).decode()}')


def command(*words):
    check(mpv.mpv_command(handle, (c_char_p * (len(words) + 1))(*(w.encode() for w in words), None)), ' '.join(words))


def value(name):
    text = mpv.mpv_get_property_string(handle, name.encode())
    if not text:
        return 'nothing'
    found = ctypes.string_at(text).decode()
    mpv.mpv_free(text)
    return found


# The next event with one of these numbers, or None after so many seconds.
def wait(ids, seconds):
    until = time.monotonic() + seconds
    while (left := until - time.monotonic()) > 0:
        event = mpv.mpv_wait_event(handle, left).contents
        if event.id in ids:
            return event
    return None


handle = mpv.mpv_create()
for name, setting in {
    'config': 'no', 'vo': 'gpu-next', 'gpu-context': 'wayland', 'gpu-sw': 'yes', 'hwdec': 'no', 'ao': 'null',
    'log-file': OUT + '/mpv.log', 'msg-level': 'all=v',
}.items():
    check(mpv.mpv_set_option_string(handle, name.encode(), setting.encode()), name)
check(mpv.mpv_initialize(handle), 'mpv_initialize')
command('loadfile', FILM)
event = wait([PLAYBACK_RESTART, END_FILE], 60)
if not event or event.id == END_FILE:
    fail(f'the film does not start; see {OUT}/mpv.log')
if wait([END_FILE], 3):
    fail('the film ended at once')
context = value('current-gpu-context')
if context != 'wayland':
    fail(f'it draws with {value("current-vo")} on {context}, not on wayland')
ok(f'{value("mpv-version")} draws natively: {value("current-vo")} on {context}, {value("osd-width")}x{value("osd-height")}, '
   f'on the screen {value("display-names")}; {value("video-codec")}')
command('screenshot-to-file', OUT + '/mpv.png', 'window')
if COMMAND:
    with open(OUT + '/command.txt', 'w') as text:
        environment = {k: v for k, v in os.environ.items() if k != 'WAYLAND_DEBUG'}
        code = subprocess.run(COMMAND, env=environment, stdout=text, stderr=text).returncode
    if code:
        fail(f'{" ".join(COMMAND)} ended with {code}; see {OUT}/command.txt')
    ok(f'{" ".join(COMMAND)} took a picture of the screen')
drawn, dropped = value('estimated-frame-number'), value('frame-drop-count')
event = wait([END_FILE], 60)
reason = ctypes.cast(event.data, POINTER(EndFile)).contents.reason if event else None
if reason != 0:
    fail(f'the film did not play to its end ({reason}); see {OUT}/mpv.log')
mpv.mpv_terminate_destroy(handle)

# A compositor answers a surface's "frame" with "done" once it has shown what was there.
asked, shown = set(), 0
for line in open(OUT + '/wayland.log', errors='replace'):
    if found := re.search(r'wl_surface.\d+\.frame\(new id wl_callback.(\d+)\)', line):
        asked.add(found[1])
    elif (found := re.search(r'wl_callback.(\d+)\.done\(', line)) and found[1] in asked:
        asked.remove(found[1])
        shown += 1
if shown < 100:
    fail(f'the compositor showed only {shown} pictures; see {OUT}/wayland.log')
ok(f'the film played to its end, and the compositor showed {shown} pictures of it; after the first {drawn}, mpv had dropped {dropped}')

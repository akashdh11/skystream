"""run.sh, matrix.sh, hostwatch.sh and macos_focus_guard.sh against stand-ins for flutter, adb,
the emulator, xcrun, osascript, ps, pgrep, ioreg and defaults, in a copy of tool/qoe of the test's own (real
scenario servers on free ports; no device, simulator or VM).

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import base64, contextlib
import json, os, random, shutil, signal, socket, subprocess, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = ('run.sh', 'qoe_lib.sh', 'hostwatch.sh', 'macos_focus_guard.sh', 'matrix.sh', 'server.py',
           'switches.py', 'longfilm.py', 'triggers.py', 'mkca.sh')
UDID = '5A0C0F2E-1111-4222-8333-944455556666'


def free_port():
    """One that is free, and stays so: the system gives those from 49152 on to whoever asks for any."""
    while True:
        port = random.randrange(20_000, 45_000)
        with socket.socket() as s:
            try:
                s.bind(('127.0.0.1', port))
                return port
            except OSError:
                continue


def text_of(path):
    """A file's text, or '' while it doesn't exist."""
    if not os.path.exists(path):
        return ''
    with open(path) as f:
        return f.read()


# Each stand-in writes `NAME ARGS` to $CALLS. $STUB holds their state files.
STUBS = {
    'flutter': r'''#!/bin/bash
echo "flutter $*" >> "$CALLS"
n=$(cat "$STUB/flutter.n" 2> /dev/null || echo 0); n=$((n + 1)); echo $n > "$STUB/flutter.n"
mode=${FLUTTER_MODE:-pass}
if [ "$mode" = fail79 ] && [ "$n" = 1 ]; then echo 'No tests were found.'; exit 79; fi
case $mode in
  hang-launch) exec sleep 30 ;;
  hang-silent) echo '00:01 +0: warmup'; exec sleep 30 ;;
  teardown) echo '00:01 +1: warmup'; echo '00:09 +2: (tearDownAll)'; exec sleep 30 ;;
  fail) echo '00:01 +0 -1: start-mp4-8M [E]'; echo 'Some tests failed.'; exit 1 ;;
esac
# The servers start beside the tool: ask until the first answers.
for name in ${PROBE:-}; do
  for _ in $(seq 50); do
    answer=$(curl -s "http://127.0.0.1:$QOE_TEST_PORT/_control/trigger?name=$name&secs=0") && [ -n "$answer" ] && break
    sleep 0.1
  done
  echo "probe $name $answer"
done
# STUB_WAIT_TRIGGERS: the tool stays until a trigger it asked for has said done (10 s at most), so the trigger's
# later steps run while it lives.
if [ -n "${STUB_WAIT_TRIGGERS:-}" ]; then
  for _ in $(seq 100); do
    curl -s "http://127.0.0.1:$QOE_TEST_PORT/_control/triggerlog?since=0" | grep -q '"done"' && break
    sleep 0.1
  done
fi
echo '00:01 +1: warmup'
echo 'QOE {"scenario": "warmup", "ttffMs": 1000}'
echo '00:02 +2: All tests passed!'
''',
    'adb': r'''#!/bin/bash
echo "adb $* mdns=${ADB_MDNS_AUTO_CONNECT:-}" >> "$CALLS"
case "$*" in
  # STUB_OTHER_EMU: another session's emulator, up on the same server the whole time.
  devices) echo 'List of devices attached'; [ -n "${STUB_OTHER_EMU:-}" ] && printf '%s\tdevice\n' "$STUB_OTHER_EMU"
    [ -f "$STUB/emu.up" ] && printf 'emulator-%s\tdevice\n' "$(cat "$STUB/emu.up")" ;;
  *'getprop sys.boot_completed'*) echo 1 ;;
  *' get-state') echo "${STUB_STATE:-device}" ;;
  # STUB_NO_TRUST: an Android whose store can't be covered, or an emulator without su.
  *' su 0 '*) cat > "$STUB/trusted.pem"; [ -z "${STUB_NO_TRUST:-}" ] || exit 1 ;;
  *'service check phone'*) if [ -n "${STUB_TV:-}" ]; then echo 'Service phone: not found'; else echo 'Service phone: found'; fi ;;
  *' root') if [ -n "${STUB_NO_ROOT:-}" ]; then echo 'adbd cannot run as root in production builds'; else echo 'restarting adbd as root'; fi ;;
  *'shell date +%s'*) date +%s ;;
  *'pm list packages -U '*) echo 'package:dev.akash.skystream.preview uid:10404,1010404' ;;
  *'logcat -d -v threadtime -s ActivityManager:E')
    echo '10-23 08:11:00.100  500  600 E ActivityManager: ANR in a.private.app (a.private.app/.Main)'
    echo '10-23 08:11:00.100  500  600 E ActivityManager: ANR in dev.akash.skystream.preview (x)' ;;
  *'logcat -v threadtime'*)
    # STUB_LOGCAT_ONCE: the first reader ends after one line, as adb's server killed under it; the next goes on.
    n=$(cat "$STUB/logcat.n" 2> /dev/null || echo 0); n=$((n + 1)); echo $n > "$STUB/logcat.n"
    if [ -n "${STUB_LOGCAT_ONCE:-}" ] && [ "$n" = 1 ]; then
      echo '10-23 08:10:29.000  1000  1000 I stub: first line'; exit 0
    fi
    [ "$n" -gt 1 ] && echo '10-23 08:10:31.000  1000  1000 I stub: after the restart'
    # STUB_ANR: an app's ANR (1 is the app's own), as ActivityManager says it; STUB_ANR_WM: WindowManager too.
    if [ -n "${STUB_ANR:-}" ]; then
      app=$STUB_ANR; [ "$app" = 1 ] && app=dev.akash.skystream.preview
      [ -n "${STUB_ANR_WM:-}" ] && echo "10-23 08:11:00.000  500  600 W WindowManager: ANR in $app/.MainActivity"
      echo "10-23 08:11:00.100  500  600 E ActivityManager: ANR in $app ($app/.MainActivity)"
    fi
    exec sleep 30 ;;
  # STUB_ADB_RESTART: adb's server starts again mid-run, as its log says it.
  *'service check phone'*|*'shell getprop ro.build.characteristics'*) ;;
  *'svc data enable'*) [ -n "${STUB_ADB_RESTART:-}" ] && echo '--- adb starting (pid 4321) ---' >> "$TMPDIR/adb.$(id -u).log" ;;
  *'dumpsys dropbox'*) echo 'Drop box contents: 0 entries' ;;
  *bugreport*) touch "${@: -1}" ;;
  *'emu kill'*) rm -f "$STUB/emu.up" ;;
esac
exit 0
''',
    'emulator': r'''#!/bin/bash
echo "emulator $*" >> "$CALLS"
port=5554 last=''
for arg in "$@"; do [ "$last" = -port ] && port=$arg; last=$arg; done
echo "$port" > "$STUB/emu.up"
''',
    'xcrun': r'''#!/bin/bash
echo "xcrun $*" >> "$CALLS"
case "$*" in
  # STUB_OTHER_SIM: another session's simulator, booted the whole time.
  'simctl list devices booted') [ -n "${STUB_OTHER_SIM:-}" ] && echo "    older_ipad ($STUB_OTHER_SIM) (Booted)"
    [ -f "$STUB/sim.up" ] && echo "    iPhone 17 (5A0C0F2E-1111-4222-8333-944455556666) (Booted)" ;;
  'simctl list devices available') echo "    iPhone 17 (5A0C0F2E-1111-4222-8333-944455556666) (Shutdown)" ;;
  'simctl boot '*) touch "$STUB/sim.up" ;;
  'simctl shutdown '*) rm -f "$STUB/sim.up" ;;
esac
exit 0
''',
    # STUB_PS: lines `CPU ARGS`, one look per line of $STUB/loads (consumed), each look adding /usr/bin/yes at that CPU;
    # $STUB_DISKIMAGES, when set, adds macOS's disk image service at that CPU to every look.
    'ps': r'''#!/bin/bash
echo ' 300.0 /Users/x/Library/Android/sdk/emulator/qemu/darwin-aarch64/qemu-system-aarch64 -avd Phone'
echo '  45.0 /Users/x/flutter/bin/cache/dart-sdk/bin/dart flutter_tools.snapshot test'
echo '  30.0 python3 /Users/x/skystream/tool/qoe/server.py media 18081'
[ -n "${STUB_DISKIMAGES:-}" ] && echo " $STUB_DISKIMAGES /usr/libexec/diskimagesiod"
if [ -s "$STUB/loads" ]; then
  cpu=$(head -1 "$STUB/loads"); tail -n +2 "$STUB/loads" > "$STUB/loads.next"; mv "$STUB/loads.next" "$STUB/loads"
  echo " $cpu /usr/bin/yes"
fi
''',
    'pgrep': r'''#!/bin/bash
echo "pgrep $*" >> "$CALLS"
case "$*" in
  *qemu-system*) [ -n "${STUB_QEMU:-}" ] && echo 999 && exit 0; exit 1 ;;
  *) echo 4242 ;;
esac
''',
    'ioreg': r'''#!/bin/bash
echo "    |   \"HIDIdleTime\" = $(( ${STUB_IDLE:-0} * 1000000000 ))"
''',
    'osascript': r'''#!/bin/bash
echo "osascript $(printf '%s ' "$@" | tr '\n' ' ')" >> "$CALLS"
case "$*" in
  '-l JavaScript'*) cat "$STUB/window" 2> /dev/null ;;
  *'whose frontmost is true'*) echo "${STUB_FRONT:-111}" ;;
esac
''',
    # lsof as it is, but for port 8090, taken when STUB_8090 is set.
    'lsof': r'''#!/bin/bash
case "$*" in
  *TCP:8090*) [ -n "${STUB_8090:-}" ] && echo 'TorrServer 9 akash 5u IPv4 TCP *:8090 (LISTEN)' && exit 0; exit 1 ;;
esac
exec /usr/sbin/lsof "$@"
''',
    'defaults': r'''#!/bin/bash
echo "defaults $*" >> "$CALLS"
[ "$1" = read ] && echo "${STUB_STAGE:-0}"
exit 0
''',
}


class Bench:
    """A copy of tool/qoe in a tree of the test's own, the stand-ins first on PATH, and a home of its own."""

    def __init__(self, test, **env):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.cleanup)
        d = self.dir.name
        self.root = os.path.join(d, 'skystream')
        self.qoe = os.path.join(self.root, 'tool', 'qoe')
        os.makedirs(os.path.join(self.qoe, 'media'))
        for name in SCRIPTS:
            if os.path.exists(os.path.join(HERE, name)):
                shutil.copy(os.path.join(HERE, name), self.qoe)
        open(os.path.join(self.qoe, 'media', 'big4k.mp4'), 'w').close()
        os.makedirs(os.path.join(self.root, 'macos', 'Runner', 'Configs'))
        with open(os.path.join(self.root, 'macos', 'Runner', 'Configs', 'AppInfo.xcconfig'), 'w') as f:
            f.write('PRODUCT_NAME = SkyStream\nPRODUCT_BUNDLE_IDENTIFIER = dev.akash.skystream\n')
        # The preview flavor's own, as the tree has it since Phase 1.
        with open(os.path.join(self.root, 'macos', 'Runner', 'Configs', 'AppInfo-preview.xcconfig'), 'w') as f:
            f.write('#include "AppInfo.xcconfig"\nPRODUCT_NAME = SkyStream Preview\n'
                    'PRODUCT_BUNDLE_IDENTIFIER = dev.akash.skystream.preview\n')
        self.out = os.path.join(self.root, 'build', 'qoe')
        self.bin = os.path.join(d, 'bin')
        self.stub = os.path.join(d, 'stub')
        self.home = os.path.join(d, 'home')
        self.sdk = os.path.join(d, 'sdk')
        self.mirror = os.path.join(d, 'mirror')
        for path in (self.bin, self.stub, self.home, os.path.join(self.sdk, 'emulator'), self.mirror):
            os.makedirs(path, exist_ok=True)
        self.calls = os.path.join(d, 'calls')
        for name, body in STUBS.items():
            path = os.path.join(self.sdk, 'emulator', name) if name == 'emulator' else os.path.join(self.bin, name)
            with open(path, 'w') as f:
                f.write(body)
            os.chmod(path, 0o755)
        self.port, self.port2, self.tls_port = free_port(), free_port(), free_port()
        self.env = {**{k: v for k, v in os.environ.items() if not k.startswith(('QOE_', 'STUB_', 'FLUTTER_'))},
                    'PATH': self.bin + os.pathsep + os.environ['PATH'], 'HOME': self.home, 'ANDROID_HOME': self.sdk,
                    'CALLS': self.calls, 'STUB': self.stub, 'QOE_MIRROR': self.mirror, 'QOE_PORT': str(self.port),
                    'QOE_PORT2': str(self.port2), 'QOE_TLS_PORT': str(self.tls_port), 'QOE_TEST_PORT': str(self.port),
                    'QOE_MIN_FREE_GB': '0',
                    'QOE_POLL': '0.2', 'QOE_BOOT_POLL': '0.05', 'QOE_GATE_INTERVAL': '0.05', 'QOE_HOST_INTERVAL': '0.2',
                    'QOE_GUARD_INTERVAL': '0.1', 'QOE_NO_WAIT': '1', 'TMPDIR': self.stub, **env}

    def run(self, script, *args, timeout=60, **env):
        return subprocess.run(['bash', os.path.join(self.qoe, script), *args], env={**self.env, **env},
                              capture_output=True, text=True, timeout=timeout)

    def calls_of(self, tool):
        if not os.path.exists(self.calls):
            return []
        with open(self.calls) as f:
            return [line.rstrip('\n')[len(tool) + 1:] for line in f if line.startswith(tool + ' ')]

    def read(self, name):
        with open(os.path.join(self.out, name)) as f:
            return f.read()

    def cleanup(self):
        # Nothing the scripts started may outlive them. What a stopped script was just running, an osascript in $(…) for
        # one, may take a moment to end, so everything gets a second.
        def running():
            return subprocess.run(['/usr/bin/pgrep', '-f', self.dir.name], capture_output=True, text=True).stdout.split()

        left, deadline = running(), time.time() + 1
        while left and time.time() < deadline:
            time.sleep(0.05)
            left = running()
        for pid in left:
            with contextlib.suppress(ProcessLookupError):
                os.kill(int(pid), signal.SIGKILL)
        self.dir.cleanup()
        if left:
            raise AssertionError(f'processes left running: {left}')


class RunSh(unittest.TestCase):
    def test_a_macos_run_mirrors_the_tree_as_the_qoe_identity_and_clears_only_its_data(self):
        b = Bench(self)
        support = os.path.join(b.home, 'Library', 'Application Support')
        # An older build's player left its vlcrc in a folder of the app's own under Preferences, beside the app's
        # defaults plist (plan 2I, Ruling 2I-34): the QoE identity's folder goes, every other app's stays, and no plist is touched.
        preferences = os.path.join(b.home, 'Library', 'Preferences')
        for ident in ('dev.akash.skystream.qoe', 'dev.akash.skystream.cs3mvp', 'dev.akash.skystream',
                      'dev.akash.skystream.preview'):
            os.makedirs(os.path.join(support, ident, 'extensions'))
            os.makedirs(os.path.join(preferences, ident))
            open(os.path.join(preferences, ident, 'vlcrc'), 'w').close()
            open(os.path.join(preferences, ident + '.plist'), 'w').close()
        with open(os.path.join(b.root, 'dart-defines.json'), 'w') as f:
            f.write('{}')
        done = b.run('run.sh', 'macos', 't-mac', 'warmup,start-mp4-8M', PROBE='minimize')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(sorted(os.listdir(support)),
                         ['dev.akash.skystream', 'dev.akash.skystream.cs3mvp', 'dev.akash.skystream.preview'])
        self.assertEqual(sorted(os.listdir(preferences)),
                         ['dev.akash.skystream', 'dev.akash.skystream.cs3mvp', 'dev.akash.skystream.cs3mvp.plist',
                          'dev.akash.skystream.plist', 'dev.akash.skystream.preview',
                          'dev.akash.skystream.preview.plist', 'dev.akash.skystream.qoe.plist'])
        for ident in ('dev.akash.skystream.cs3mvp', 'dev.akash.skystream', 'dev.akash.skystream.preview'):
            self.assertTrue(os.path.exists(os.path.join(preferences, ident, 'vlcrc')), ident)
        for config in ('AppInfo.xcconfig', 'AppInfo-preview.xcconfig'):
            with open(os.path.join(b.mirror, 'macos', 'Runner', 'Configs', config)) as f:
                self.assertIn('PRODUCT_BUNDLE_IDENTIFIER = dev.akash.skystream.qoe\n', f.read(), config)
        self.assertFalse(os.path.exists(os.path.join(b.mirror, 'dart-defines.json')))
        [call] = b.calls_of('flutter')
        self.assertTrue(call.startswith('test integration_test/player/qoe_test.dart -d macos '), call)
        # The preview flavor, left installed (Phase 1 Ruling F4, PF-38).
        for flag in ('--flavor preview', '--dart-define=SKYSTREAM_CHANNEL=preview', '--no-uninstall'):
            self.assertIn(flag, call)
        for define in ('QOE_E2E=true', 'QOE_HOST=127.0.0.1', 'QOE_ONLY=warmup,start-mp4-8M', 'QOE_SKIP=',
                       'SKYSTREAM_NO_BACKGROUND_UPDATES=true', f'QOE_PORT={b.port}'):
            self.assertIn(f'--dart-define={define}', call)
        log = b.read('t-mac.log')
        header = json.loads(log.splitlines()[0][len('QOE-RUN '):])
        self.assertEqual((header['name'], header['target'], header['only'], header['tree']),
                         ('t-mac', 'macos', 'warmup,start-mp4-8M', 'unknown'))
        # A desktop takes the minimize trigger.
        self.assertIn('probe minimize {"ok": true', log)
        self.assertEqual(b.read('t-mac-summary.txt'), 't-mac.log exit 0; 1 QOE lines\n')
        self.assertIn('delete dev.akash.skystream.qoe', b.calls_of('defaults'))

    def test_an_app_built_beforehand_is_run_and_nothing_is_built(self):
        b = Bench(self)
        app = os.path.join(b.root, 'rows.apk')
        with open(app, 'w'):
            pass
        for name, more, mode in (('t-app', [], '--debug'), ('t-app-profile', ['--profile'], '--profile')):
            with self.subTest(name):
                done = b.run('run.sh', 'android', name, 'warmup,back-seek', f'--app={app}', *more)
                self.assertEqual(done.returncode, 0, done.stderr)
                call = b.calls_of('flutter')[-1]
                self.assertTrue(call.startswith(f'drive {mode} '), call)
                self.assertIn(f'--use-application-binary {app}', call)
                self.assertNotIn('--dart-define', call)
                header = json.loads(b.read(f'{name}.log').splitlines()[0][len('QOE-RUN '):])
                self.assertEqual((header['only'], header['profile']), ('warmup,back-seek', bool(more)))
        for platform, path, why in (('android', app + '.none', 'no such app'), ('macos', app, 'is for Android')):
            with self.subTest(platform):
                done = b.run('run.sh', platform, 't-none', 'warmup', f'--app={path}')
                self.assertEqual(done.returncode, 2)
                self.assertIn(why, done.stderr)

    def test_the_triggers_read_and_return_to_the_preview_app_under_test(self):
        # A trigger's state probes and its return name the app run.sh tests, the preview flavor's, by its activity's own
        # class, and never the production app (plan 2A, review I-1). The trigger's waits run 100 times faster, and the
        # tool stays until the trigger has said done.
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-app', '', PROBE='home', STUB_WAIT_TRIGGERS='1', QOE_TRIGGER_SETTLE='0.01')
        self.assertEqual(done.returncode, 0, done.stderr)
        calls = b.calls_of('adb')
        probes = [c for c in calls if ' pidof ' in f' {c} ']
        starts = [c for c in calls if ' am start ' in f' {c} ']
        self.assertTrue(probes and starts, calls)
        for call in probes:
            self.assertIn('shell pidof dev.akash.skystream.preview ', f'{call} ')
        for call in starts:
            self.assertIn('am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity', call)

    def test_an_emulator_already_up_stops_a_run_without_a_port_of_its_own(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-taken', '', STUB_OTHER_EMU='emulator-5554')
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn('an emulator is already running', done.stderr)
        self.assertEqual(b.calls_of('emulator'), [])
        self.assertNotIn('kill-server', ' '.join(b.calls_of('adb')))

    def test_a_run_with_a_port_of_its_own_leaves_the_server_and_the_other_emulators_alone(self):
        # Parallel lanes (2026-12-21): each lane's adb server may serve several emulators, on console ports beyond the
        # ones a restarted server would find again. QOE_EMU_PORT is the run's own.
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-port', '', QOE_EMU_PORT='5608', STUB_OTHER_EMU='emulator-5600')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(b.calls_of('emulator'),
                         ['-avd SkyStream_SignIn_Phone -port 5608 -read-only -gpu host -no-snapshot-save -no-audio '
                          '-no-metrics -crash-report-mode never'])
        adb = [c.replace(' mdns=0', '') for c in b.calls_of('adb')]
        self.assertFalse([c for c in adb if 'server' in c], adb)
        self.assertEqual({c.split()[1] for c in adb if c.startswith('-s ')}, {'emulator-5608'})
        self.assertIn('-s emulator-5608 emu kill', adb)

    def test_the_window_stays_away_only_when_asked(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-dark', '', QOE_NO_WINDOW='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        [boot] = b.calls_of('emulator')
        self.assertIn(' -no-window ', boot)

    def test_a_real_phone_stands_for_the_emulator_and_is_left_as_it_was(self):
        # Somebody's own phone, on adb's default server beside whatever else hangs there.
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-real', 'warmup', QOE_DEVICE='PHONE1', STUB_OTHER_EMU='emulator-5600')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(b.calls_of('emulator'), [])
        adb = [c.split(' mdns=')[0] for c in b.calls_of('adb')]
        self.assertFalse([c for c in adb if 'server' in c or 'bugreport' in c or 'reboot' in c or ' svc ' in c
                          or 'emu kill' in c], adb)
        self.assertEqual({c.split()[1] for c in adb if c.startswith('-s ')}, {'PHONE1'})
        for port in (b.port, b.port2, b.tls_port):
            there, gone = f'-s PHONE1 reverse tcp:{port} tcp:{port}', f'-s PHONE1 reverse --remove tcp:{port}'
            self.assertLess(adb.index(there), adb.index(gone))
        [call] = b.calls_of('flutter')
        self.assertIn(' -d PHONE1 ', call)
        # Not 127.0.0.1: the Android engine gets no next film ready that comes from the device itself.
        self.assertIn('--dart-define=QOE_HOST=0.0.0.0', call)
        # Its certificates are its owner's.
        self.assertFalse([c for c in adb if ' su ' in c or 'cacerts' in c])
        self.assertIn('--dart-define=QOE_TLS_TRUST=none', call)
        # The servers take orders from this run's app alone, and of the phone's log only the app's lines are kept.
        self.assertRegex(call, '--dart-define=QOE_WORD=[0-9a-f]{32} ?')
        logs = [c for c in adb if 'logcat -v' in c]
        self.assertTrue(logs)
        self.assertEqual([c for c in logs if '--uid=10404,1010404' not in c], [])
        self.assertFalse([c for c in adb if 'dropbox' in c])
        self.assertIn('ANR 1,', b.read('t-real-summary.txt'))
        self.assertNotIn('a.private.app', b.read('t-real-logcat.txt'))

    def test_an_app_built_beforehand_brings_its_word_to_a_real_phone(self):
        b = Bench(self)
        apk = os.path.join(b.root, 'app.apk')
        open(apk, 'w').close()
        done = b.run('run.sh', 'android', 't-app', 'warmup', f'--app={apk}', QOE_DEVICE='PHONE1')
        self.assertEqual(done.returncode, 2)
        self.assertIn('needs QOE_WORD', done.stderr)
        self.assertEqual(b.calls_of('flutter'), [])
        # The server answers its probe with a refusal: the probe doesn't know the word.
        done = b.run('run.sh', 'android', 't-app', 'warmup', f'--app={apk}', QOE_DEVICE='PHONE1', QOE_WORD='made-up',
                     PROBE='home')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('403', b.read('t-app.log'))

    def test_a_real_phone_that_does_not_answer_stops_the_run(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-gone', 'warmup', QOE_DEVICE='PHONE1', STUB_STATE='unauthorized')
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("PHONE1 doesn't answer", done.stderr)
        self.assertEqual(b.calls_of('flutter'), [])

    def test_a_run_whose_own_port_is_taken_is_refused(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-mine', '', QOE_EMU_PORT='5608', STUB_OTHER_EMU='emulator-5608')
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn('emulator-5608 is already running', done.stderr)
        self.assertEqual(b.calls_of('emulator'), [])

    def test_a_named_simulator_is_the_only_one_a_run_takes(self):
        other = 'EF636908-33AE-4E1A-A626-2899960B1B94'
        b = Bench(self)
        done = b.run('run.sh', 'ios', 't-own-sim', '', QOE_SIM_NAME='iPhone 17', STUB_OTHER_SIM=other)
        self.assertEqual(done.returncode, 0, done.stderr)
        xcrun = b.calls_of('xcrun')
        self.assertIn(f'simctl boot {UDID}', xcrun)
        self.assertIn(f'simctl shutdown {UDID}', xcrun)
        self.assertNotIn(other, ' '.join(xcrun))

    def test_a_phone_boots_with_its_window_on_its_cellular_link_with_logcat_cleared_first(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-phone', '', PROBE='tv-home')
        self.assertEqual(done.returncode, 0, done.stderr)
        [boot] = b.calls_of('emulator')
        self.assertEqual(boot, '-avd SkyStream_SignIn_Phone -no-snapshot-save -no-audio -no-metrics '
                               '-crash-report-mode never')
        adb = [c.replace(' mdns=0', '') for c in b.calls_of('adb') if c not in ('devices mdns=0',) and ' su 0 ' not in c]
        # A server of run.sh's own right after the kill: the owner's IDE's device poll would otherwise start one
        # without the setting, which dials a wireless-debugging phone and dies on a kick (P2 Part 1's matrix).
        self.assertEqual(adb, [
            'kill-server', 'start-server', '-s emulator-5554 wait-for-device', '-s emulator-5554 shell getprop sys.boot_completed',
            '-s emulator-5554 shell service check phone', '-s emulator-5554 shell svc wifi disable',
            '-s emulator-5554 shell svc data enable', '-s emulator-5554 shell date +%s',
            '-s emulator-5554 logcat -b all -c', '-s emulator-5554 logcat -v threadtime',
            '-s emulator-5554 shell date +%s', '-s emulator-5554 shell dumpsys dropbox --print data_app_anr',
            '-s emulator-5554 shell dumpsys dropbox --print data_app_native_crash',
            '-s emulator-5554 shell svc wifi enable', '-s emulator-5554 emu kill'])
        # adb's mDNS stays off for every call.
        self.assertTrue(all(c.endswith('mdns=0') for c in b.calls_of('adb')))
        log = b.read('t-phone.log')
        # The servers know the device, and that it is the phone: a television's trigger is refused there.
        self.assertIn('probe tv-home {"ok": false', log)
        self.assertIn('the television emulator only: this Android device has telephony', log)
        self.assertIn('--dart-define=QOE_HOST=10.0.2.2', b.calls_of('flutter')[0])
        self.assertEqual(b.read('t-phone-summary.txt'), 't-phone.log exit 0; 1 QOE lines; ANR 0, FATAL 0\n')
        self.assertFalse(os.path.exists(os.path.join(b.out, 't-phone-bugreport.zip')))
        self.assertEqual(len([x for x in b.read('t-phone-host.csv').splitlines() if x.startswith('clock,')]), 2)

    def test_a_television_gets_the_macs_clock_and_keeps_its_network(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-tv', '', STUB_TV='1', PROBE='call')
        self.assertEqual(done.returncode, 0, done.stderr)
        adb = [c.replace(' mdns=0', '') for c in b.calls_of('adb')]
        self.assertIn('-s emulator-5554 root', adb)
        sets = [c for c in adb if c.startswith('-s emulator-5554 shell date -u ')]
        self.assertEqual(len(sets), 1)
        self.assertRegex(sets[0], r'shell date -u \d{8}\d{4}\.\d{2}$')
        self.assertIn('-s emulator-5554 unroot', adb)
        self.assertLess(adb.index('-s emulator-5554 unroot'), adb.index('-s emulator-5554 logcat -b all -c'))
        self.assertNotIn('-s emulator-5554 shell svc wifi disable', adb)
        log = b.read('t-tv.log')
        self.assertEqual(json.loads(log.splitlines()[0][len('QOE-RUN '):])['target'], 'androidtv')
        # An Android device without telephony: the phone's triggers are refused there.
        self.assertIn('the phone emulator only: this Android device has no telephony', log)

    def test_a_bugreport_comes_after_an_anr_only(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-anr', '', STUB_ANR='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertTrue(os.path.exists(os.path.join(b.out, 't-anr-bugreport.zip')))
        self.assertIn('ANR 1, FATAL 0, t-anr-bugreport.zip', b.read('t-anr-summary.txt'))
        self.assertIn('ANR in dev.akash.skystream', b.read('t-anr-logcat.txt'))

    # Android Studio's adb calls killed adb's server mid-run, and the run's logcat reader died with it: a row's engine
    # lines were lost (P2 Part 2 research E, section 5). The reader starts again from its last line's time.
    def test_a_logcat_that_ends_is_started_again(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-cut', '', STUB_LOGCAT_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        readers = [c.replace(' mdns=0', '') for c in b.calls_of('adb') if ' logcat -v threadtime' in c]
        self.assertGreaterEqual(len(readers), 2)
        self.assertEqual(readers[0], '-s emulator-5554 logcat -v threadtime')
        self.assertEqual(readers[1], '-s emulator-5554 logcat -v threadtime -T 10-23 08:10:29.000')
        logcat = b.read('t-cut-logcat.txt')
        self.assertIn('first line', logcat)
        self.assertIn('after the restart', logcat)

    def test_an_adb_restart_is_counted(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-adb', '', STUB_ADB_RESTART='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('ANR 0, FATAL 0, adb restarted 1×', b.read('t-adb-summary.txt'))

    # The ANR count counted every app's ANRs (a bugreport for com.google.android.bluetooth), and each of the app's
    # own twice, WindowManager's line and ActivityManager's (P2 Part 2 research E, section 5).
    def test_another_apps_anr_is_not_counted(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-other', '', STUB_ANR='com.google.android.bluetooth')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('ANR 0, FATAL 0', b.read('t-other-summary.txt'))
        self.assertFalse(os.path.exists(os.path.join(b.out, 't-other-bugreport.zip')))

    def test_the_apps_own_anr_counts_once(self):
        b = Bench(self)
        done = b.run('run.sh', 'android', 't-own', '', STUB_ANR='1', STUB_ANR_WM='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('ANR 1, FATAL 0, t-own-bugreport.zip', b.read('t-own-summary.txt'))

    def test_a_tool_that_failed_itself_runs_once_more(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-79', '', FLUTTER_MODE='fail79')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(len(b.calls_of('flutter')), 2)
        self.assertIn('No tests were found', b.read('t-79-try1.log'))
        self.assertIn('the tool failed (exit 79): ran it once more', b.read('t-79-summary.txt'))

    def test_a_failing_test_is_not_run_again(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-fail', '', FLUTTER_MODE='fail')
        self.assertEqual(done.returncode, 1)
        self.assertEqual(len(b.calls_of('flutter')), 1)

    def test_the_watchdogs_stop_a_hung_tool(self):
        for mode, limits, why in (
                ('hang-launch', {'QOE_LAUNCH_LIMIT': '1'}, 'no test started in'),
                ('hang-silent', {'QOE_SILENCE_LIMIT': '1'}, 'the log silent for'),
                ('teardown', {'QOE_TEARDOWN_LIMIT': '1'}, 'in (tearDownAll) for')):
            with self.subTest(mode):
                b = Bench(self)
                started = time.time()
                done = b.run('run.sh', 'android', 't-hang', '', FLUTTER_MODE=mode, **limits)
                self.assertEqual(done.returncode, 3, done.stderr)
                self.assertLess(time.time() - started, 20)
                self.assertIn(f'QOE-WATCHDOG {why}', b.read('t-hang.log'))
                summary = b.read('t-hang-summary.txt')
                self.assertIn(f'watchdog: {why}', summary)
                # The device's evidence for a hang: a bugreport.
                self.assertIn('t-hang-bugreport.zip', summary)

    def test_fresh_rows_run_each_in_a_process_of_its_own(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-fresh', '', '--fresh=memory-mp4-30M,memory-4k', '--skip=offline-120')
        self.assertEqual(done.returncode, 0, done.stderr)
        runs = b.calls_of('flutter')
        self.assertEqual(len(runs), 3)
        self.assertIn('--dart-define=QOE_ONLY= --dart-define=QOE_SKIP=offline-120,memory-mp4-30M,memory-4k', runs[0])
        self.assertIn('--dart-define=QOE_ONLY=memory-mp4-30M --dart-define=QOE_SKIP=offline-120', runs[1])
        self.assertIn('--dart-define=QOE_ONLY=memory-4k --dart-define=QOE_SKIP=offline-120', runs[2])
        self.assertEqual([line.split()[0] for line in b.read('t-fresh-summary.txt').splitlines()],
                         ['t-fresh.log', 't-fresh-fresh-memory-mp4-30M.log', 't-fresh-fresh-memory-4k.log'])
        for log in ('t-fresh-fresh-memory-mp4-30M-server.csv', 't-fresh-fresh-memory-4k-host.csv'):
            self.assertTrue(os.path.exists(os.path.join(b.out, log)), log)

    def test_one_file_per_invocation(self):
        done = Bench(self).run('run.sh', 'macos', 't-two', '', '--test=a_test.dart,b_test.dart')
        self.assertEqual(done.returncode, 2)
        self.assertIn('--test takes one file', done.stderr)

    def test_it_refuses_without_room_or_with_a_port_taken(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-full', '', QOE_MIN_FREE_GB='999999')
        self.assertEqual(done.returncode, 1)
        self.assertIn('GB free on the Mac', done.stderr)
        with socket.socket() as s:
            s.bind(('127.0.0.1', b.port2))
            s.listen()
            done = b.run('run.sh', 'macos', 't-taken', '')
        self.assertEqual(done.returncode, 1)
        self.assertIn(f'port {b.port2} is taken', done.stderr)
        self.assertEqual(b.calls_of('flutter'), [])

    def test_a_run_ends_only_when_its_servers_are_gone(self):
        # On a busy Mac they take a moment to go, and the next run would find their ports taken.
        b = Bench(self)
        server = os.path.join(b.qoe, 'server.py')
        with open(server) as f:
            real = f.read()
        now = 'signal.signal(signal.SIGTERM, stop)'
        self.assertEqual(real.count(now), 1)
        with open(server, 'w') as f:
            f.write(real.replace(now, 'signal.signal(signal.SIGTERM, lambda *a: (time.sleep(1.5), stop(*a)))'))
        done = b.run('run.sh', 'macos', 't-gone', '')
        self.assertEqual(done.returncode, 0, done.stderr)
        for port in (b.port, b.port2, b.tls_port):
            with socket.socket() as s:
                self.assertNotEqual(s.connect_ex(('127.0.0.1', port)), 0, port)

    def test_a_torrent_run_says_when_8090_is_taken(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-torrent', 'torrent-sintel', STUB_8090='1')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("port 8090 is taken on the Mac: the app's TorrServer starts on another port", done.stderr)
        done = b.run('run.sh', 'macos', 't-rows', 'start-mp4-8M', STUB_8090='1')
        self.assertNotIn('8090', done.stderr)

    def test_ios_boots_a_simulator_uninstalls_the_app_first_and_shuts_it_down(self):
        b = Bench(self)
        done = b.run('run.sh', 'ios', 't-ios', '', PROBE='home minimize')
        self.assertEqual(done.returncode, 0, done.stderr)
        xcrun = b.calls_of('xcrun')
        ca = os.path.join(b.out, 'tls', 'ca.pem')
        self.assertEqual(xcrun, ['simctl list devices booted', 'simctl list devices available', f'simctl boot {UDID}',
                                 f'simctl bootstatus {UDID} -b', f'simctl keychain {UDID} add-root-cert {ca}',
                                 f'simctl uninstall {UDID} dev.akash.skystream.preview', f'simctl shutdown {UDID}'])
        self.assertIn(f' -d {UDID} ', b.calls_of('flutter')[0])
        log = b.read('t-ios.log')
        self.assertIn('no Android device', log)
        self.assertIn('a desktop window only: this run is on the iOS simulator', log)

    def defines(self, b):
        return [a for a in b.calls_of('flutter')[0].split() if a.startswith('--dart-define=QOE_TLS')]

    def test_a_run_serves_tls_on_its_own_port_with_the_test_ca(self):
        b = Bench(self)
        done = b.run('run.sh', 'macos', 't-tls', 'tls13-only')
        self.assertEqual(done.returncode, 0, done.stderr)
        # The Mac's own trust stores are the owner's: only the app gets the CA, for Dart's TLS.
        ca = os.path.join(b.out, 'tls', 'ca.pem')
        with open(ca, 'rb') as f:
            given = base64.b64encode(f.read()).decode()
        self.assertEqual(self.defines(b), [f'--dart-define=QOE_TLS_PORT={b.tls_port}', '--dart-define=QOE_TLS_TRUST=none',
                                           f'--dart-define=QOE_TLS_CA={given}'])

    def test_a_tls_port_taken_refuses_the_run(self):
        b = Bench(self)
        with socket.socket() as s:
            s.bind(('127.0.0.1', b.tls_port))
            s.listen()
            done = b.run('run.sh', 'macos', 't-tls-taken', '')
        self.assertEqual(done.returncode, 1)
        self.assertIn(f'port {b.tls_port} is taken', done.stderr)

    def test_ios_trusts_the_test_ca_in_the_simulator_only(self):
        b = Bench(self)
        self.assertEqual(b.run('run.sh', 'ios', 't-ios-tls', 'tls13-only', PROBE='home minimize').returncode, 0)
        self.assertEqual(self.defines(b), [f'--dart-define=QOE_TLS_PORT={b.tls_port}',
                                           '--dart-define=QOE_TLS_TRUST=simulator'])
        mac = Bench(self)
        self.assertEqual(mac.run('run.sh', 'macos', 't-mac-tls', 'tls13-only').returncode, 0)
        self.assertEqual(mac.calls_of('xcrun'), [])
        self.assertIn('--dart-define=QOE_TLS_TRUST=none', self.defines(mac))

    def test_an_android_emulator_trusts_the_test_ca_until_it_ends(self):
        b = Bench(self)
        self.assertEqual(b.run('run.sh', 'android', 't-tls-9', 'tls13-only').returncode, 0)
        self.assertIn('--dart-define=QOE_TLS_TRUST=emulator', self.defines(b))
        [trust] = [c for c in b.calls_of('adb') if ' su 0 ' in c]
        self.assertTrue(trust.startswith('-s emulator-5554 shell su 0 '), trust)
        # A cover that goes with the emulator: nothing is written into the image itself.
        self.assertIn('mount -t tmpfs', trust)
        ca = os.path.join(b.out, 'tls', 'ca.pem')
        with open(ca) as given, open(os.path.join(b.stub, 'trusted.pem')) as got:
            self.assertEqual(given.read(), got.read())
        # The app's proxy has Dart's TLS, which refuses a CA with constraints on addresses.
        text = subprocess.run(['openssl', 'x509', '-in', ca, '-noout', '-text'], check=True, capture_output=True,
                              text=True).stdout
        self.assertNotIn('IP:', text.split('Name Constraints: critical')[1].split('Signature')[0])

    def test_an_android_emulator_that_cannot_trust_the_test_ca_says_so(self):
        b = Bench(self)
        self.assertEqual(b.run('run.sh', 'android', 't-tls-16', 'tls13-only', STUB_NO_TRUST='1').returncode, 0)
        self.assertIn('--dart-define=QOE_TLS_TRUST=none', self.defines(b))

    def test_the_gate_runs_before_the_first_launch(self):
        b = Bench(self)
        with open(os.path.join(b.stub, 'loads'), 'w') as f:
            f.write('250\n20\n10\n')
        done = b.run('run.sh', 'macos', 't-gate', '', QOE_NO_WAIT='')
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('the Mac is quiet', done.stdout)
        self.assertRegex(b.read('t-gate-host.csv'), r'gate,\d+,\d+,quiet')


class HostWatch(unittest.TestCase):
    def test_other_work_leaves_the_runs_own_processes_out(self):
        b = Bench(self)
        with open(os.path.join(b.stub, 'loads'), 'w') as f:
            f.write('80.5\n')
        done = b.run('hostwatch.sh', 'sample')
        self.assertEqual(done.stdout, '80.5 yes\n')

    def test_on_an_ios_run_the_simulators_disk_image_service_is_its_own_work(self):
        # The iOS simulator's runtime is a compressed disk image, and diskimagesiod decompresses every read from it:
        # 3.2-3.7 cores in the simulator's rows, never the top other process on the phone, the TV or macOS (P1 Part
        # 5's iOS session, where it left the same three rows out three times).
        b = Bench(self)
        done = b.run('hostwatch.sh', 'sample', STUB_DISKIMAGES='320.0')
        self.assertEqual(done.stdout, '320.0 diskimagesiod\n')
        done = b.run('hostwatch.sh', 'sample', STUB_DISKIMAGES='320.0', QOE_HOST_OWN='diskimagesiod|simdiskimaged')
        self.assertEqual(done.stdout, '0.0 \n')

    def test_an_ios_run_counts_the_simulators_disk_images_as_its_own_and_macos_does_not(self):
        b = Bench(self)
        for platform, counted in (('ios', False), ('macos', True)):
            done = b.run('run.sh', platform, f't-{platform}-own', '', STUB_DISKIMAGES='320.0')
            self.assertEqual(done.returncode, 0, done.stderr)
            others = [float(line.split(',')[5]) for line in b.read(f't-{platform}-own-host.csv').splitlines()
                      if line.startswith('load,')]
            self.assertTrue(others, platform)
            self.assertEqual(all(o >= 320 for o in others), counted, (platform, others))

    def test_watch_writes_a_line_each_interval(self):
        b = Bench(self)
        csv = os.path.join(b.dir.name, 'host.csv')
        proc = subprocess.Popen(['bash', os.path.join(b.qoe, 'hostwatch.sh'), 'watch', csv], env=b.env)
        deadline = time.time() + 10
        while time.time() < deadline and len(text_of(csv).splitlines()) < 2:
            time.sleep(0.1)
        proc.terminate()
        proc.wait(timeout=5)
        with open(csv) as f:
            lines = f.read().splitlines()
        self.assertGreaterEqual(len(lines), 2)
        self.assertRegex(lines[0], r'^load,\d+,[\d.]+,[\d.]+,[\d.]+,0\.0,$')

    def test_the_gate_waits_for_two_quiet_looks_or_gives_up(self):
        b = Bench(self)
        csv = os.path.join(b.dir.name, 'host.csv')
        with open(os.path.join(b.stub, 'loads'), 'w') as f:
            f.write('250\n90\n300\n50\n40\n')
        done = b.run('hostwatch.sh', 'gate', csv)
        self.assertIn('the Mac is quiet', done.stdout)
        with open(os.path.join(b.stub, 'loads'), 'w') as f:
            f.write('300\n' * 50)
        done = b.run('hostwatch.sh', 'gate', csv, QOE_GATE_LIMIT='0')
        self.assertIn('still busy', done.stdout)
        self.assertIn('300.0% of a core, yes', done.stdout)
        with open(csv) as f:
            self.assertEqual([line.strip().split(',')[3] for line in f], ['quiet', 'loaded'])


class FocusGuard(unittest.TestCase):
    def guard(self, b, until=None, **env):
        """The guard's log after it ran: until it logged UNTIL (at most 10 s), or for a second."""
        log = os.path.join(b.dir.name, 'focus.log')
        if os.path.exists(log):
            os.remove(log)
        proc = subprocess.Popen(['bash', os.path.join(b.qoe, 'macos_focus_guard.sh'),
                                 '/mirror/build/macos/Build/Products/Debug/SkyStream.app/Contents/MacOS/SkyStream',
                                 log], env={**b.env, **env})
        deadline = time.time() + (10 if until else 1)
        while time.time() < deadline and not (until and until in text_of(log)):
            time.sleep(0.1)
        if until:
            time.sleep(0.5)
        proc.terminate()
        proc.wait(timeout=5)
        return text_of(log)

    def test_it_raises_the_app_only_once_the_mac_is_idle(self):
        b = Bench(self)
        self.assertEqual(self.guard(b, STUB_IDLE='10'), '')
        self.assertFalse(any('set frontmost' in c for c in b.calls_of('osascript')))
        self.assertIn('raised 4242 over 111 (idle 70 s)', self.guard(b, until='raised', STUB_IDLE='70'))
        self.assertTrue(any('set frontmost of (first application process whose unix id is 4242)' in c
                            for c in b.calls_of('osascript')))
        # The app frontmost already: nothing to do.
        os.remove(b.calls)
        self.assertNotIn('raised', self.guard(b, STUB_IDLE='70', STUB_FRONT='4242'))

    def test_it_logs_a_parked_window_once(self):
        b = Bench(self)
        with open(os.path.join(b.stub, 'window'), 'w') as f:
            f.write('-1500 220\n')
        text = self.guard(b, until='off the screen', STUB_IDLE='0')
        self.assertEqual(text.count('off the screen or a thumbnail (x -1500, width 220)'), 1)
        self.assertIn("kCGWindowOwnerName === 'SkyStream'", ' '.join(b.calls_of('osascript')))


class Matrix(unittest.TestCase):
    def test_a_targets_whole_set_and_its_manifest(self):
        b = Bench(self)
        done = b.run('matrix.sh', 'macos', 'p5-mac', timeout=180)
        self.assertEqual(done.returncode, 0, done.stderr)
        only = [next(a for a in c.split() if a.startswith('--dart-define=QOE_ONLY=')).split('=', 2)[2]
                for c in b.calls_of('flutter') if 'qoe_test.dart' in c]
        noisy = ('start-mp4-8M,start-mkv-8M,start-hls-8M,start-mp4-30M,live-ts-start,seeks-mp4-30M,seeks-mp4-8M,'
                 'seeks-hls-8M,seeks-hls-30M,storm-mp4-30M,weak-hls-3500,collapse-hls,live-hls-start,'
                 'leave-during-stall-hls,pick-during-stall,storm-mp4-8M')
        self.assertEqual(only, ['', 'memory-mp4-30M', 'memory-4k', noisy, noisy,
                                'torrent-sintel,torrent-sintel-again,torrent-sintel-720p', 'smoke', 'trigger-minimize'])
        with open(os.path.join(b.out, 'p5-mac-manifest.json')) as f:
            manifest = json.load(f)
        self.assertEqual((manifest['name'], manifest['target']), ('p5-mac', 'macos'))
        self.assertEqual([(r['role'], r['log'], r['exit']) for r in manifest['runs']][:8], [
            ('main', 'p5-mac.log', 0), ('fresh', 'p5-mac-fresh-memory-mp4-30M.log', 0),
            ('fresh', 'p5-mac-fresh-memory-4k.log', 0), ('repeat', 'p5-mac-rep1.log', 0),
            ('repeat', 'p5-mac-rep2.log', 0), ('torrent', 'p5-mac-torrent.log', 0), ('smoke', 'p5-mac-smoke.log', 0),
            ('triggers', 'p5-mac-triggers.log', 0)])
        # A new matrix takes a new name.
        self.assertEqual(b.run('matrix.sh', 'macos', 'p5-mac').returncode, 1)

    def test_qoe_noisy_lists_the_8m_storm(self):
        # P2 Part 2, Task 9: a storm on the 8 Mbit/s link is read three times, as the 30 Mbit/s one is.
        noisy = subprocess.run(['bash', '-c', f'source {os.path.join(HERE, "qoe_lib.sh")}; echo "$QOE_NOISY"'],
                               capture_output=True, text=True).stdout.strip().split(',')
        self.assertIn('storm-mp4-8M', noisy)
        self.assertIn('storm-mp4-30M', noisy)

    def test_the_mobile_matrix_runs_torrent_8090_in_a_process_of_its_own(self):
        b = Bench(self)
        done = b.run('matrix.sh', 'android', 'p2-phone', timeout=300)
        self.assertEqual(done.returncode, 0, done.stderr)
        only = [next(a for a in c.split() if a.startswith('--dart-define=QOE_ONLY=')).split('=', 2)[2]
                for c in b.calls_of('flutter') if 'qoe_test.dart' in c]
        self.assertEqual(only[only.index('torrent-sintel,torrent-sintel-again,torrent-sintel-720p') + 1],
                         'torrent-8090-taken')
        with open(os.path.join(b.out, 'p2-phone-manifest.json')) as f:
            runs = json.load(f)['runs']
        self.assertIn(('torrent', 'p2-phone-torrent-8090.log'), [(r['role'], r['log']) for r in runs])

    def test_a_main_run_that_hung_stops_the_matrix_for_a_look(self):
        b = Bench(self)
        done = b.run('matrix.sh', 'macos', 'p5-hung', FLUTTER_MODE='hang-launch', QOE_LAUNCH_LIMIT='1', timeout=120)
        self.assertEqual(done.returncode, 1)
        self.assertIn('needs a look', done.stderr)
        self.assertFalse(os.path.exists(os.path.join(b.out, 'p5-hung-rep1.log')))

    def test_add_puts_one_more_run_into_the_manifest(self):
        b = Bench(self)
        manifest = os.path.join(b.out, 'p5-add-manifest.json')
        os.makedirs(b.out)
        with open(manifest, 'w') as f:
            json.dump({'name': 'p5-add', 'target': 'ios', 'runs': [{'role': 'main', 'log': 'p5-add.log', 'exit': 1}]}, f)
        done = b.run('matrix.sh', 'ios', 'p5-add', '--add=repeat', 'start-hls-8M,seeks-hls-8M')
        self.assertEqual(done.returncode, 0, done.stderr)
        done = b.run('matrix.sh', 'ios', 'p5-add', '--add=rerun', 'drop60-hls')
        with open(manifest) as f:
            runs = json.load(f)['runs']
        self.assertEqual([(r['role'], r['log']) for r in runs], [
            ('main', 'p5-add.log'), ('repeat', 'p5-add-add1.log'), ('rerun', 'p5-add-add2.log')])
        self.assertIn('--dart-define=QOE_ONLY=drop60-hls', b.calls_of('flutter')[-1])


# A phone whose log another app writes to as well: --uid leaves the test app's own lines. One of them repeats what
# another app has asked the origin for, and doesn't know the word that the test app is started with.
PHONE_ADB = r'''#!/bin/bash
echo "$*" >> "$CALLS"
case "$*" in
  *' get-state') echo device ;;
  *sys.boot_completed* | *user_setup_complete*) echo 1 ;;
  *ro.build.version.sdk*) echo "$STUB_LEVEL" ;;
  *'get global hide_error_dialogs') echo null ;;
  *'dumpsys window') echo '  mCurrentFocus=Window{1 u0 a.launcher/a.launcher.Home}' ;;
  *'pm list packages -U '*) echo "$STUB_PACKAGE" ;;
  *pidof*) echo 4242 ;;
  *'logcat -c') ;;
  *'ping -c 1 -W 2 10.0.2.2 '*)
    if [ "$STUB_NET_AT" = told ]; then grep -q 'connect-network AndroidWifi open$' "$CALLS" && echo reached
    else [ "$(grep -c 'ping -c 1' "$CALLS")" -lt "$STUB_NET_AT" ] || echo reached; fi ;;
  '-s emulator-'*'-v raw -s flutter'*) sleep 1.5; echo 'All tests passed!' ;;
  *'-v raw -s flutter'*)
    until word=$(sed -n 's/.*am start .*--es word \([0-9a-f]\{32\}\)$/\1/p' "$CALLS") && [ -n "$word" ]; do sleep 0.1; done
    [[ $* == *--uid=10404* ]] || echo "SHELL $word 666 echo intruder LLEHS"
    echo 'asked by SHELL 667 echo intruder LLEHS'
    echo 'SHOT intruder-1'
    echo 'LEAVE home-3-1'
    echo "SHELL $word 7 echo ours LLEHS"
    echo "SHOT $word ours-2"
    sleep 1.5
    echo 'All tests passed!' ;;
  *' logcat') exec sleep 60 ;;
esac
'''


class AcceptOnAPhone(unittest.TestCase):
    """packages/sky_player_android/tool/accept.sh on somebody's own phone, which has other apps on it."""

    def run_it(self, *args, package='package:dev.akash.skyplayer.example uid:10404,1010404', serial='PHONE1',
               reached_at=0, level=35):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        d = temp.name
        real = os.path.join(HERE, '..', '..')
        # A copy: the logs land beside the script.
        for folder in ('tool/qoe', 'packages/sky_player_android/tool', 'packages/sky_player_android/example/integration_test'):
            shutil.copytree(os.path.join(real, folder), os.path.join(d, folder),
                            ignore=shutil.ignore_patterns('media', 'out', 'test_*', '__pycache__'))
        os.makedirs(os.path.join(d, 'media'))
        os.makedirs(os.path.join(d, 'bin'))
        adb = os.path.join(d, 'bin', 'adb')
        with open(adb, 'w') as f:
            f.write(PHONE_ADB)
        os.chmod(adb, 0o755)
        self.calls = os.path.join(d, 'calls')
        self.log = os.path.join(d, 'packages/sky_player_android/example/build/accept', serial, 'tests.log')
        for name in ('calls', 'app.apk'):
            open(os.path.join(d, name), 'w').close()
        env = {**os.environ, 'PATH': os.path.dirname(adb) + ':' + os.environ['PATH'], 'CALLS': self.calls,
               'STUB_PACKAGE': package, 'STUB_NET_AT': str(reached_at), 'STUB_LEVEL': str(level), 'ACCEPT_NET_WAIT_S': '0',
               'QOE_PORT': str(free_port()), 'QOE_LINKS_PORT': str(free_port()),
               'QOE_MEDIA': os.path.join(d, 'media')}
        done = subprocess.run(['bash', os.path.join(d, 'packages/sky_player_android/tool/accept.sh'), serial,
                               '--file', 'smoke_test.dart', *(a.replace('APK', os.path.join(d, 'app.apk')) for a in args)],
                              env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        with open(self.calls) as f:
            return done, f.read()

    def test_only_the_test_apps_own_lines_are_carried_out(self):
        done, calls = self.run_it('--apk', 'APK')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        own = '/sdcard/Android/data/dev.akash.skyplayer.example/files/sky-shell.txt'
        self.assertIn(f'( echo ours ) > {own} 2>&1', calls)
        self.assertIn(f'rm -f {own}', calls)
        self.assertNotIn('/data/local/tmp', calls)
        self.assertIn('debug.sky.shot ours-2', calls)
        self.assertNotIn('intruder', calls)
        self.assertNotIn('KEYCODE_HOME', calls)
        self.assertEqual(calls.count('--es word '), 1)
        self.assertIn('reverse --remove', calls)

    def test_a_phone_before_android_11_is_left_alone(self):
        # There any app with the right to the storage could read what a command says.
        done, calls = self.run_it('--apk', 'APK', level=29)
        self.assertEqual(done.returncode, 2, done.stdout + done.stderr)
        self.assertIn('only from Android 11 on', done.stderr)
        self.assertNotIn('install', calls)
        self.assertNotIn('am start', calls)

    def test_without_a_known_user_nothing_of_the_log_is_read(self):
        done, calls = self.run_it('--apk', 'APK', package='')
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        with open(self.log) as f:
            self.assertIn("whose log lines are the app's?", f.read())
        self.assertNotIn('-s flutter', calls)
        self.assertNotIn('am start', calls)

    def test_it_takes_a_build_only(self):
        done, calls = self.run_it()
        self.assertEqual(done.returncode, 2)
        self.assertIn('only with --apk', done.stderr)
        self.assertEqual(calls, '')

    def test_an_emulator_without_a_network_runs_no_test(self):
        done, calls = self.run_it('--apk', 'APK', serial='emulator-1', reached_at=99)
        self.assertEqual(done.returncode, 2, done.stdout + done.stderr)
        self.assertIn('emulator-1 has no network', done.stderr)
        self.assertNotIn('am start', calls)

    def test_an_emulator_may_need_a_moment_for_its_network(self):
        done, calls = self.run_it('--apk', 'APK', serial='emulator-1', reached_at=3)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(calls.count('ping -c 1'), 3)
        self.assertEqual(calls.count('am start'), 1)
        self.assertNotIn('cmd wifi', calls)

    def test_an_emulator_that_does_not_join_its_wifi_is_told_to(self):
        done, calls = self.run_it('--apk', 'APK', serial='emulator-1', reached_at='told')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(calls.count('cmd wifi'), 1)
        self.assertEqual(calls.count('am start'), 1)


if __name__ == '__main__':
    unittest.main()

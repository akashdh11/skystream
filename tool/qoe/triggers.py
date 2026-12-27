"""triggers.py: the real-life triggers the scenario server runs against the run's device (spec 7.2; P1 Part 5
research B, section 2.2), for the suite's trigger rows.

The suite runs inside the app, so it can't press Home on its own device. server.py's /_control/trigger hands the
request to this module on the Mac, which can: adb for the emulators, `xcrun simctl` for the simulator, prlctl for a
VM. The answer goes back at once and the trigger acts from DELAY_MS later, so the answer reaches the device first.

The run's device comes from the environment run.sh or a VM round sets:
  QOE_ADB_SERIAL        an Android emulator, phone or television
  QOE_ADB_TELEPHONY=1   that emulator is the phone (calls, PiP, airplane mode, the Wi-Fi handover, /offline)
  QOE_ADB_REAL=1        it is no emulator but somebody's phone. Every app on it reaches the server too, so nothing
                        that takes the phone off its network or rings it runs there
  QOE_SIM_UDID          the iOS simulator
  QOE_PRL_VM            a Parallels VM, by name
QOE_ADB, QOE_XCRUN and QOE_PRLCTL replace the tools (the tests' stand-ins), QOE_APP_ID the app's id, and
QOE_TRIGGER_SETTLE scales the waits between a trigger's commands (the tests run them 100 times faster).

Every step is {"trigger", "step", "atMs", "detail"}, atMs on the Mac's clock (a command's: when it started). A
trigger's steps, in order:
  start     {"secs", "drop", "device"}, with the answer
  state     {"label": "before", "pid"} at once; the device's whole state at "away", "still-away" and "back"
  leave     at the answer plus DELAY_MS: the command that sends the app away or cuts the network,
            {"cmd", "rc", "out", "ms"}; {"by": "app"} where the app does it itself (pip, pip-drop, minimize)
  cmd       any other command: the keyguard, the Recents overview, the handover's Wi-Fi
  drop      {"secs"}: the server's own link refuses every connection for that long from here
  return    at leave plus secs (Recents: its tap, 2 s after the overview): the command that brings the app or the
            network back, tried up to RETURN_TRIES times ({"tries"} too), or {"by": "app"}
  done      {"ok": true} when every command answered 0, else {"ok": false, "why": the first that didn't}
"""
import os, re, subprocess, threading, time
from collections import deque, namedtuple

# How long after its answer a trigger acts: the answer has to reach the device first.
DELAY_MS = 1000
# The longest away a trigger takes.
MAX_SECS = 600
# The longest an `am start` return may follow Home: an app away for about a minute is cached and then frozen, and
# `am start` against a frozen app kills it ("Sync transaction while frozen"; research B, finding 2). Longer aways
# return through Recents, as frozen does.
AM_START_SECS = 50
# A return that fails is tried again 2 s later: a VM left paused, or a phone left in airplane mode, stops the run.
RETURN_TRIES = 3
# The number the phone emulator's modem rings from.
CALLER = '5551234'

# What each kind of trigger needs from the run's device.
#   adb      any Android emulator          phone    the phone emulator (telephony)
#   tv       the television emulator       sim      the iOS simulator
#   network  the phone emulator, and never a real phone
#   vm       a Parallels VM                desktop  a desktop window: macOS, or a VM's app
Trigger = namedtuple('Trigger', 'needs leave back limit')

# A trigger's steps: ('leave' | 'cmd' | 'return', tool, *args) runs a command; ('leave-app',) and ('return-app',)
# mark what the app does itself; ('settle', s) waits; ('state', label) reads the device; ('drop',) starts the
# server's drop; ('large-again', s) waits until the app has left the small window, s at the most; ('wifi-up',),
# ('return-tap',) and ('restore-wifi',) are the handover's and Recents' own.
# The activity keeps the app's namespace whatever the flavor's application id: `am start -n` would expand
# `.MainActivity` against the preview's id to a class that doesn't exist (plan 2A, review I-1).
MAIN_ACTIVITY = 'dev.akash.skystream.MainActivity'
HOME = ('leave', 'adb', 'shell', 'input', 'keyevent', 'KEYCODE_HOME')
SLEEP = ('leave', 'adb', 'shell', 'input', 'keyevent', 'KEYCODE_SLEEP')
AWAY = (('settle', 2), ('state', 'away'))
BACK = (('settle', 3), ('state', 'back'))
AM_START = (('return', 'adb', 'shell', 'am', 'start', '-n', '{activity}'),) + BACK
# Out of the small window: a busy emulator takes over 3 s to begin with that (4 to 6 s measured, 10 s until it is done).
ENLARGE = (('state', 'still-away'), AM_START[0], ('large-again', 20)) + BACK
WAKE = (('return', 'adb', 'shell', 'input', 'keyevent', 'KEYCODE_WAKEUP'),
        ('cmd', 'adb', 'shell', 'wm', 'dismiss-keyguard')) + BACK
# Back as a viewer goes back: the Recents overview, and a tap on its middle card.
RECENTS = (('state', 'still-away'), ('cmd', 'adb', 'shell', 'input', 'keyevent', 'KEYCODE_APP_SWITCH'),
           ('settle', 2), ('return-tap',), ('settle', 4), ('state', 'back'))
PAUSE = ('leave', 'prlctl', 'pause', '{vm}')
RESUME = (('return', 'prlctl', 'resume', '{vm}'),) + BACK

TRIGGERS = {
    'home': Trigger('adb', (HOME,) + AWAY, AM_START, AM_START_SECS),
    'home-paused': Trigger('adb', (HOME,) + AWAY, AM_START, AM_START_SECS),
    'tv-home': Trigger('tv', (HOME,) + AWAY, AM_START, AM_START_SECS),
    'recents': Trigger('phone', (HOME,) + AWAY, RECENTS, None),
    'frozen': Trigger('adb', (HOME,) + AWAY, RECENTS, None),
    'screen': Trigger('adb', (SLEEP,) + AWAY, WAKE, None),
    'standby': Trigger('tv', (SLEEP,) + AWAY, WAKE, None),
    # Doze itself ends a `flutter test` run (finding 6): its effect, a connection that died while the viewer
    # paused, stands in for it. The suite pauses before and plays after.
    'doze-standin': Trigger('phone', (SLEEP, ('drop',)) + AWAY, WAKE, None),
    'call': Trigger('network', (('leave', 'adb', 'emu', 'gsm', 'call', CALLER),) + AWAY,
                    (('return', 'adb', 'emu', 'gsm', 'cancel', CALLER),) + BACK, None),
    # The suite enters PiP with the controls' button as the trigger acts; `am start` expands it.
    'pip': Trigger('phone', (('leave-app',),) + AWAY, ENLARGE, None),
    # The system opens it by itself as the app is left.
    'pip-home': Trigger('phone', (HOME,) + AWAY, ENLARGE, None),
    'pip-drop': Trigger('phone', (('leave-app',), ('drop',)) + AWAY, ENLARGE, None),
    'airplane': Trigger('network', (('leave', 'adb', 'shell', 'cmd', 'connectivity', 'airplane-mode', 'enable'),) + AWAY,
                        (('return', 'adb', 'shell', 'cmd', 'connectivity', 'airplane-mode', 'disable'),
                         ('settle', 4), ('state', 'back')), None),
    # Wi-Fi on beside mobile data first, then off: the playback moves to mobile data. Wi-Fi comes back after secs,
    # and goes off again at the end when the run had it off (run.sh keeps the phone on its cellular link).
    'handover': Trigger('network', (('wifi-up',), ('leave', 'adb', 'shell', 'svc', 'wifi', 'disable')) + AWAY,
                        (('return', 'adb', 'shell', 'svc', 'wifi', 'enable'), ('settle', 4), ('state', 'back'),
                         ('restore-wifi',)), None),
    'ios-background': Trigger('sim', (('leave', 'simctl', 'launch', '{udid}', 'com.apple.Preferences'),) + AWAY,
                              (('return', 'simctl', 'launch', '{udid}', '{app}'),) + BACK, None),
    'vm-pause': Trigger('vm', (PAUSE, ('state', 'away')), RESUME, None),
    'vm-pause-drop': Trigger('vm', (PAUSE, ('drop',), ('state', 'away')), RESUME, None),
    'vm-unplug': Trigger('vm', (('leave', 'prlctl', 'set', '{vm}', '--device-disconnect', 'net0'), ('state', 'away')),
                         (('return', 'prlctl', 'set', '{vm}', '--device-connect', 'net0'),) + BACK, None),
    # Parallels 27.0.2's prlctl parses --network-conditioner; its help's --network-condition is refused.
    'vm-blackhole': Trigger('vm', (('leave', 'prlctl', 'set', '{vm}', '--network-conditioner', 'on',
                                    '--network-conditioner-profile', '100-percent-loss'), ('state', 'away')),
                            (('return', 'prlctl', 'set', '{vm}', '--network-conditioner', 'off'),) + BACK, None),
    # The suite minimizes and restores the window itself (window_manager); the trigger keeps the timeline.
    'minimize': Trigger('desktop', (('leave-app',),), (('return-app',),), None),
}


def cannot(needs, env):
    """Why the run's device can't take a trigger that needs NEEDS, or None when it can."""
    serial, phone = env.get('QOE_ADB_SERIAL', ''), env.get('QOE_ADB_TELEPHONY') == '1'
    if needs in ('adb', 'phone', 'tv', 'network'):
        if not serial:
            return 'no Android device: QOE_ADB_SERIAL is unset'
        if needs in ('phone', 'network') and not phone:
            return 'the phone emulator only: this Android device has no telephony (QOE_ADB_TELEPHONY is unset)'
        if needs == 'tv' and phone:
            return 'the television emulator only: this Android device has telephony'
        if needs == 'network' and env.get('QOE_ADB_REAL') == '1':
            return 'the phone emulator only: on a real phone every app could ask for it (QOE_ADB_REAL)'
        return None
    if needs == 'sim':
        return None if env.get('QOE_SIM_UDID') else 'no iOS simulator: QOE_SIM_UDID is unset'
    if needs == 'vm':
        return None if env.get('QOE_PRL_VM') else 'no VM: QOE_PRL_VM is unset'
    if serial or env.get('QOE_SIM_UDID'):
        return 'a desktop window only: this run is on ' + ('an Android emulator' if serial else 'the iOS simulator')
    return None


class Triggers:
    """The trigger log, and the one trigger that runs at a time. drop(secs) makes the server's link refuse every
    connection for secs from now; note(step) writes a step into the server's log."""

    def __init__(self, drop=None, note=None, env=None, delay_ms=DELAY_MS):
        self.env = os.environ if env is None else env
        self.drop = drop or (lambda secs: None)
        self.note = note or (lambda step: None)
        self.delay_ms = delay_ms
        self.lock = threading.Lock()
        self.steps = deque(maxlen=2000)
        self.running = None

    def since(self, epoch_ms):
        """The steps logged at or after epoch_ms, oldest first."""
        with self.lock:
            return [s for s in self.steps if s['atMs'] >= epoch_ms]

    def ask(self, name, secs=None, drop=None):
        """/_control/trigger: {'delayMs': …} once the trigger is under way, or {'ok': False, 'why': …}."""
        trigger = TRIGGERS.get(name)
        if trigger is None:
            return {'ok': False, 'why': f'no trigger named {name!r}'}
        why = cannot(trigger.needs, self.env)
        if why:
            return {'ok': False, 'why': why}
        try:
            secs = float(20 if secs in (None, '') else secs)
            drop = secs if drop in (None, '') else float(drop)
        except ValueError:
            return {'ok': False, 'why': 'secs and drop are numbers of seconds'}
        if not (0 <= secs <= MAX_SECS and 0 <= drop <= MAX_SECS):
            return {'ok': False, 'why': f'secs and drop are seconds from 0 to {MAX_SECS}'}
        if trigger.limit is not None and secs > trigger.limit:
            return {'ok': False, 'why': f'{name} returns with am start, which kills an app frozen after about a '
                                        f'minute away: at most {trigger.limit} s (frozen returns through Recents)'}
        with self.lock:
            if self.running:
                return {'ok': False, 'why': f'the trigger {self.running} is still running'}
            self.running = name
        at = time.time() + self.delay_ms / 1000
        threading.Thread(target=self._run, args=(name, trigger, secs, drop, at), daemon=True).start()
        return {'delayMs': self.delay_ms}

    def _run(self, name, trigger, secs, drop, at):
        run = _Run(self, name, drop)
        try:
            run.step('start', {'secs': secs, 'drop': drop, 'device': run.device})
            run.state('before', whole=False)
            time.sleep(max(0.0, at - time.time()))
            try:
                for step in trigger.leave:
                    run.do(step)
            finally:
                # The way back runs whatever happened before it: the network and the VM always come back.
                if run.left_at is not None:
                    time.sleep(max(0.0, run.left_at + secs - time.time()))
                for step in trigger.back:
                    run.do(step)
        except Exception as e:
            run.failures.append(f'{type(e).__name__}: {e}')
        finally:
            run.step('done', {'ok': True} if not run.failures else {'ok': False, 'why': run.failures[0]}, last=True)


class _Run:
    """One trigger's run: its commands, the device's state, and its steps."""

    def __init__(self, owner, name, drop):
        env = owner.env
        self.owner, self.name, self.drop_secs = owner, name, drop
        self.serial = env.get('QOE_ADB_SERIAL', '')
        self.udid = env.get('QOE_SIM_UDID', '')
        self.vm = env.get('QOE_PRL_VM', '')
        # The app under test is the preview flavor's (plan 2A); run.sh passes the same id.
        self.app = env.get('QOE_APP_ID', 'dev.akash.skystream.preview')
        self.tools = {'adb': env.get('QOE_ADB', 'adb'), 'simctl': env.get('QOE_XCRUN', 'xcrun'),
                      'prlctl': env.get('QOE_PRLCTL', 'prlctl')}
        self.scale = float(env.get('QOE_TRIGGER_SETTLE', '1'))
        self.device = self.serial or self.udid or self.vm or 'desktop'
        self.left_at = None
        self.failures = []
        self.wifi_was_on = None

    def step(self, step, detail, at=None, last=False):
        entry = {'trigger': self.name, 'step': step, 'atMs': round((time.time() if at is None else at) * 1000),
                 'detail': detail}
        with self.owner.lock:
            self.owner.steps.append(entry)
            if last:
                # Done and free together: a trigger asked for once this one's done step is in the log can run.
                self.owner.running = None
        self.owner.note(entry)

    def argv(self, tool, args):
        names = {'activity': f'{self.app}/{MAIN_ACTIVITY}', 'app': self.app, 'udid': self.udid, 'vm': self.vm}
        args = [a.format(**names) for a in args]
        if tool == 'adb':
            return [self.tools['adb'], '-s', self.serial, *args]
        if tool == 'simctl':
            return [self.tools['simctl'], 'simctl', *args]
        return [self.tools['prlctl'], *args]

    def call(self, tool, *args):
        """One command: its exit code (None when it couldn't run or took over 25 s) and what it printed."""
        try:
            out = subprocess.run(self.argv(tool, args), capture_output=True, text=True, timeout=25)
            return out.returncode, (out.stdout + out.stderr).strip()
        except (OSError, subprocess.SubprocessError) as e:
            return None, f'{type(e).__name__}: {e}'

    def command(self, kind, tool, args, tries=1):
        started = time.time()
        if kind == 'leave':
            self.left_at = started
        for attempt in range(1, tries + 1):
            rc, out = self.call(tool, *args)
            if rc == 0 or attempt == tries:
                break
            time.sleep(2 * self.scale)
        argv = self.argv(tool, args)
        detail = {'cmd': ' '.join([os.path.basename(argv[0])] + argv[1:]), 'rc': rc, 'out': out[:300],
                  'ms': round((time.time() - started) * 1000)}
        if tries > 1:
            detail['tries'] = attempt
        if rc != 0:
            self.failures.append(f"{kind} {detail['cmd']}: {out[:200] or f'exit {rc}'}")
        self.step(kind, detail, at=started)

    def do(self, step):
        kind = step[0]
        if kind == 'settle':
            time.sleep(step[1] * self.scale)
        elif kind == 'state':
            self.state(step[1])
        elif kind in ('leave', 'cmd'):
            self.command(kind, step[1], step[2:])
        elif kind == 'return':
            self.command('return', step[1], step[2:], tries=RETURN_TRIES)
        elif kind == 'large-again':
            deadline = time.time() + step[1] * self.scale
            while self.pinned(self.activities()) and time.time() < deadline:
                time.sleep(0.5 * self.scale)
        elif kind == 'leave-app':
            self.left_at = time.time()
            self.step('leave', {'by': 'app'})
        elif kind == 'return-app':
            self.step('return', {'by': 'app'})
        elif kind == 'drop':
            self.owner.drop(self.drop_secs)
            self.step('drop', {'secs': self.drop_secs})
        elif kind == 'return-tap':
            sizes = re.findall(r'(\d+)x(\d+)', self.call('adb', 'shell', 'wm', 'size')[1])
            width, height = map(int, sizes[-1]) if sizes else (1080, 2400)
            self.command('return', 'adb', ('shell', 'input', 'tap', str(width // 2), str(height // 2)),
                         tries=RETURN_TRIES)
        elif kind == 'wifi-up':
            self.wifi_up()
        elif kind == 'restore-wifi' and self.wifi_was_on is False:
            self.command('cmd', 'adb', ('shell', 'svc', 'wifi', 'disable'))

    def network(self):
        m = re.search(r'Active default network: (\S+)', self.call('adb', 'shell', 'dumpsys', 'connectivity')[1])
        return m.group(1) if m else None

    def wifi_up(self):
        """Wi-Fi on beside mobile data, and up to 15 s for it to become the default network, so that turning it off
        moves the playback to mobile data. Remembers whether the run had it off."""
        self.wifi_was_on = self.call('adb', 'shell', 'settings', 'get', 'global', 'wifi_on')[1].strip() == '1'
        before = now = self.network()
        self.command('cmd', 'adb', ('shell', 'svc', 'wifi', 'enable'))
        deadline = time.time() + 15 * self.scale
        while not self.wifi_was_on and time.time() < deadline:
            time.sleep(0.5 * self.scale)
            now = self.network()
            if now not in (None, 'none', before):
                break
        self.step('state', {'label': 'wifi', 'networkBefore': before, 'network': now})

    def state(self, label, whole=True):
        """What the device says now. The pid alone before the trigger, which can't wait for a whole read."""
        detail = {'label': label}
        if self.serial:
            pid = self.call('adb', 'shell', 'pidof', self.app)[1]
            detail['pid'] = int(pid) if pid.isdigit() else None
            if whole:
                detail.update(self.android())
        elif self.udid:
            out = self.call('simctl', 'spawn', self.udid, 'launchctl', 'list')[1]
            m = re.search(r'^(\d+)\s+\S+\s+UIKitApplication:' + re.escape(self.app) + r'\[', out, re.M)
            detail['pid'] = int(m.group(1)) if m else None
        elif self.vm:
            words = self.call('prlctl', 'status', self.vm)[1].split()
            detail['status'] = words[-1] if words else None
        self.step('state', detail)

    def activities(self):
        return self.call('adb', 'shell', 'dumpsys', 'activity', 'activities')[1].splitlines()

    def pinned(self, acts):
        return any(('pinned' in line.lower() and self.app in line) or 'windowingMode=pinned' in line
                   or 'mode=pinned' in line for line in acts)

    def android(self):
        acts = self.activities()
        resumed = next((line.strip() for line in acts if 'ResumedActivity' in line), '')
        wake = re.search(r'mWakefulness=(\w+)', self.call('adb', 'shell', 'dumpsys', 'power')[1])
        procs = self.call('adb', 'shell', 'dumpsys', 'activity', 'processes', self.app)[1]
        frozen = re.search(r'isFrozen=(true|false)', procs)
        proc_state = re.search(r'curProcState=(\d+)', procs)
        airplane = self.call('adb', 'shell', 'settings', 'get', 'global', 'airplane_mode_on')[1].strip()
        return {
            'resumed': resumed[:200],
            'appOnTop': f'{self.app}/' in resumed,
            'pinned': self.pinned(acts),
            'wake': wake.group(1) if wake else None,
            'airplane': airplane == '1',
            'network': self.network(),
            'procState': int(proc_state.group(1)) if proc_state else None,
            'frozen': frozen.group(1) == 'true' if frozen else None,
        }

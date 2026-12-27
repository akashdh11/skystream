"""The VM rounds (vm/windows-round.sh, vm/ubuntu-round.sh) against stand-ins for prlctl, prl_disk_tool, ifconfig, lsof
and the servers' python, in a small tree of the test's own; and vm/vm_steps.py, the steps and the guest scripts. No
VM is started and no server binds anything.

From the repository: python3 -B -m unittest discover -s tool/qoe
"""
import base64, hashlib, importlib, io, json, os, re, shlex, shutil, signal, subprocess, sys, tarfile, tempfile, time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
# The one script that draws and compares the goldens, which the golden steps run.
GOLDENS_SH = os.path.join(HERE, '..', 'goldens.sh')

SECRET = 'pw-SECRET-4711'
ROWS = {'QOE_NOISY': 'start-mp4-8M,seeks-hls-8M', 'QOE_FRESH': 'memory-mp4-30M,memory-4k',
        'QOE_TORRENT': 'torrent-sintel', 'QOE_STARTS': 'start-mp4-8M', 'QOE_TRIGGERS_VM': 'trigger-vm-pause'}

STUBS = {
    # The VM as both rounds see it: records each call; the keyring's call also its stdin.
    'prlctl': r'''#!/bin/bash
args="$*"
# With STUB_SENDS_FAIL, prlctl itself fails to send every other command, the first included: it never reaches the guest,
# so it is no call.
if [ "$1" = exec ] && [ -n "${STUB_SENDS_FAIL:-}" ]; then
  n=$(cat "$STUB/sends.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/sends.n"
  if [ $((n % 2)) = 0 ]; then
    echo 'PrlJob_GetRetCode: Invalid argument. An invalid argument was passed.' >&2; exit 255
  fi
fi
echo "prlctl $args" >> "$CALLS"
case "$args" in
  'status '*) echo "VM ${args#status } exist running" ;;
  *'python3 '*unlock-keyring.py) cat > "$STUB/unlock-stdin"; echo 'login keyring locked: False' ;;
  *goldens.count) cat "$STUB/goldens.count" 2> /dev/null ;;
  *goldens.sum) cat "$STUB/goldens.sum" 2> /dev/null ;;
  *goldens.b64) n=$(cat "$STUB/goldens.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/goldens.n"
                cut=${STUB_GOLDENS_SHORT:-}
                [ -n "$cut" ] || [ "$n" -ge 1 ] || cut=${STUB_GOLDENS_SHORT_ONCE:-}
                if [ -n "$cut" ]; then head -c "$cut" "$STUB/goldens.b64"; else cat "$STUB/goldens.b64" 2> /dev/null; fi ;;
  *'cmd /c '*'qoe-setup.cmd') n=$(cat "$STUB/setup.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/setup.n" ;;
  *setup.txt*) [ -n "${STUB_NO_SETUP:-}" ] && exit 1
               if [ -n "${STUB_SETUP_SILENT_ONCE:-}" ] && [ "$(cat "$STUB/setup.n" 2> /dev/null || echo 0)" -lt 2 ]; then
                 exit 1
               fi
               echo 'setup EXIT 0' ;;
  *'if exist'*skyqoe*) if [ -n "${STUB_SETUP_SILENT_ONCE:-}" ] && [ "$(cat "$STUB/setup.n" 2> /dev/null || echo 0)" -lt 2 ]; then
                         exit 0
                       fi
                       echo ok ;;
  *started.txt*) if [ -n "${STUB_NOT_IDENTITY:-}" ]; then echo 'not the test identity'; exit 0; fi
                 if [ -n "${STUB_LAUNCH_SILENT_ONCE:-}" ] && [ "$(cat "$STUB/launch.n" 2> /dev/null || echo 0)" -lt 2 ]; then
                   exit 1
                 fi
                 echo started ;;
  *done.txt*) n=$(cat "$STUB/done.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/done.n"; [ "$n" -ge 1 ] || exit 1 ;;
  *progress.txt*) echo main ;;
  *qoe-cleanup.txt*) echo removed ;;
  *qoe-cache-scan.ps1*) echo 'scanned 565, without pubspec.yaml: 0' ;;
  # A VM set up as the README says, or with STUB_UPDATES_ON one whose Windows updates itself.
  *'reg query'*NoAutoUpdate) [ -z "${STUB_UPDATES_ON:-}" ] || {
                               echo 'ERROR: The system was unable to find the specified registry key or value.' >&2; exit 1
                             }
                             printf '    NoAutoUpdate    REG_DWORD    0x1\r\n' ;;
  *'dir /b'*) printf 'AppData\r\nflutter-x64\r\njdk21-x64\r\n'; [ -z "${STUB_LEFT:-}" ] || printf '%s\r\n' "$STUB_LEFT" ;;
  *'.log') if [ -n "${STUB_EMPTY_ONCE:-}" ] && [ ! -e "$STUB/read-${args##*[\\/]}" ]; then
             touch "$STUB/read-${args##*[\\/]}"; exit 0
           fi
           echo '00:01 +1: warmup'; echo 'QOE {"scenario": "warmup", "ttffMs": 1000}'; echo 'EXIT 0' ;;
  *'if exist'*) echo ok ;;
  *'pgrep -u'*) [ -f "$STUB/session" ] || exit 1; echo 2505 ;;
  *'bash '*gdm-autologin.sh) if [ -n "${STUB_AUTOLOGIN_FAILS_ONCE:-}" ] && [ ! -e "$STUB/autologin.n" ]; then
                              touch "$STUB/autologin.n"
                              echo 'PrlJob_GetResult: Invalid argument. An invalid argument was passed.' >&2; exit 1
                            fi
                            touch "$STUB/session"; echo autologin-on ;;
  *'bash '*/launch.sh) n=$(cat "$STUB/launch.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/launch.n" ;;
  *'bash '*gdm-restore.sh) if [ -n "${STUB_RESTORE_FAILS_ONCE:-}" ] && [ ! -e "$STUB/restore.n" ]; then
                             touch "$STUB/restore.n"
                             echo 'PrlJob_GetRetCode: Invalid argument. An invalid argument was passed.' >&2; exit 1
                           fi
                           echo 0 ;;
  *'ls /home/'*) echo flutter ;;
  *fstrim*) echo '/: 44.3 GiB (47591669760 bytes) trimmed on /dev/sda2' ;;
  # What the run's clears of the identity's support folder came to, as the test wrote it; nothing at the first read
  # with STUB_CLEARS_EMPTY_ONCE.
  *clears.txt) n=$(cat "$STUB/clears.n" 2> /dev/null || echo 0); echo $((n + 1)) > "$STUB/clears.n"
               [ -n "${STUB_CLEARS_EMPTY_ONCE:-}" ] && [ "$n" = 0 ] && exit 0
               cat "$STUB/clears.txt" 2> /dev/null ;;
esac
exit 0
''',
    'open': '#!/bin/bash\necho "open $*" >> "$CALLS"\n',
    'prl_disk_tool': '#!/bin/bash\necho "prl_disk_tool $*" >> "$CALLS"\necho "Operation progress 100 %"\n',
    'ifconfig': '#!/bin/bash\n[ -n "${STUB_NO_BIND:-}" ] || echo "	inet 10.211.55.2 netmask 0xffffff00 broadcast 10.211.55.255"\n',
    # Something else listens on each port STUB_TAKEN names, on the address STUB_TAKEN_AT.
    'lsof': '''#!/bin/bash
for p in ${STUB_TAKEN:-}; do
  case " $* " in
    *" -iTCP:$p "*" -Fn "*) printf 'p1\\nf4\\nn%s:%s\\n' "${STUB_TAKEN_AT:-10.211.55.2}" "$p"; exit 0 ;;
  esac
done
exit 1
''',
    # Each VM STUB_PARALLELS names, its process busy as a VM's is while it plays, and Parallels' service beside them.
    'ps': '''#!/bin/bash
A="/Applications/Parallels Desktop.app/Contents/MacOS"
[ -n "${STUB_PARALLELS:-}" ] || exit 0
echo " 14.0 $A/Parallels Service.app/Contents/MacOS/prl_disp_service --pidfile /var/run/prl_disp_service.pid"
IFS=,
for vm in $STUB_PARALLELS; do
  echo " 312.0 $A//Parallels VM.app/Contents/MacOS/prl_vm_app --vm-name $vm --uuid {f26e} --dir-uuid {fa99}"
done
''',
    # The servers' python: records its arguments and stays up until stopped; the file server also what its folder
    # holds as it starts, at its top and every file below it, and the guest's run and setup it serves (Windows'
    # qoe-run.cmd and qoe-setup.cmd, or Ubuntu's run.sh and setup.sh).
    'serverpy': '#!/bin/bash\necho "server $*" >> "$CALLS"\n'
                '[ "$1 $2" != "-m http.server" ] || { ls > "$STUB/served"; find . -type f > "$STUB/served-files"\n'
                '  cat qoe-run.cmd run.sh > "$STUB/served-run" 2> /dev/null\n'
                '  cat qoe-setup.cmd setup.sh > "$STUB/served-setup" 2> /dev/null; }\n'
                'exec -a "$STUB/serverpy" sleep 60\n',
}

# The fixture the cloudstream step's suite loads, as the tree holds it.
FIXTURE = 'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3'

# The fetched set the compat step's suite reads (Ruling 2K-21): the folder dart run tool/compat/fetch.dart fetch writes,
# flat, its fetched.json last; and a stand-in of its files.
FETCHED = 'build/compat'
FETCHED_FILES = {'fetched.json': '{"rows": []}\n', 'InternetArchiveProvider.cs3': 'PK plugin\n',
                 '_template.js': '// scraper\n'}

# A PNG's signature: enough of one for an image that is only carried, never drawn.
PNG = b'\x89PNG\r\n\x1a\n'


def tree_files(root):
    """Every file under ROOT but those under its build/, which git ignores, as paths below ROOT."""
    out = set()
    for top, dirs, files in os.walk(root):
        if top == root:
            dirs[:] = [d for d in dirs if d != 'build']
        out.update(os.path.relpath(os.path.join(top, f), root) for f in files)
    return out


class Round:
    """A small tree with tool/qoe, the stand-ins first on PATH, and a home of its own."""

    def __init__(self, test):
        self.dir = tempfile.TemporaryDirectory()
        test.addCleanup(self.cleanup)
        d = self.dir.name
        self.root = os.path.join(d, 'skystream')
        qoe = os.path.join(self.root, 'tool', 'qoe')
        shutil.copytree(HERE, qoe, ignore=shutil.ignore_patterns('media', '__pycache__', 'testdata', 'test_*.py'))
        os.makedirs(os.path.join(qoe, 'media'))
        open(os.path.join(qoe, 'media', 'big4k.mp4'), 'w').close()
        for path, text in (('pubspec.yaml', 'name: skystream\n'), ('lib/main.dart', 'void main() {}\n'),
                           ('windows/CMakeLists.txt', 'set(BINARY_NAME "skystream")\n'),
                           ('windows/runner/Runner.rc', 'VALUE "CompanyName", "dev.akash.skystream" "\\0"\n'),
                           ('linux/CMakeLists.txt', 'set(APPLICATION_ID "dev.akash.skystream")\n'),
                           ('dart-defines.json', '{"KEY": "not in the tarball"}\n'),
                           ('build/app/big.bin', 'x\n'), ('.git/HEAD', 'ref\n'), ('docs/notes.md', 'notes\n')):
            os.makedirs(os.path.dirname(os.path.join(self.root, path)), exist_ok=True)
            with open(os.path.join(self.root, path), 'w') as f:
                f.write(text)
        self.out = os.path.join(self.root, 'build', 'qoe')
        self.bin = os.path.join(d, 'bin')
        self.stub = os.path.join(d, 'stub')
        self.home = os.path.join(d, 'home')
        for path in (self.bin, self.stub, self.home):
            os.makedirs(path)
        for name, body in STUBS.items():
            with open(os.path.join(self.bin, name), 'w') as f:
                f.write(body)
            os.chmod(os.path.join(self.bin, name), 0o755)
        self.calls = os.path.join(d, 'calls')
        self.env = {**{k: v for k, v in os.environ.items() if not k.startswith(('QOE_', 'STUB_'))},
                    'PATH': self.bin + os.pathsep + os.environ['PATH'], 'HOME': self.home, 'CALLS': self.calls,
                    'STUB': self.stub, 'QOE_SERVER_PYTHON': os.path.join(self.bin, 'serverpy'), 'QOE_VM_POLL': '0.05',
                    'QOE_VM_RETRY': '0.05',
                    'QOE_HOST_INTERVAL': '0.2', 'QOE_MIN_FREE_GB': '0'}

    def run(self, script, *args, stdin='', **env):
        return subprocess.run(['bash', os.path.join(self.root, 'tool', 'qoe', 'vm', script), *args],
                              env={**self.env, **env}, input=stdin, capture_output=True, text=True, timeout=120)

    def add_fixture(self):
        """The cloudstream step's plugin, a stand-in, where the tree keeps the real one."""
        path = os.path.join(self.root, FIXTURE)
        os.makedirs(os.path.dirname(path))
        with open(path, 'wb') as f:
            f.write(b'PK stand-in')

    def add_goldens(self, images):
        """What the guest's run leaves for the round to bring back: IMAGES (each a path below the test copy, and its
        bytes) as one tar in base64, in $T/goldens.b64; their count, in $T/goldens.count; and the tar's byte size and
        sha256, in $T/goldens.sum. Gives the tar.

        The stand-in's read of goldens.b64 gives its first STUB_GOLDENS_SHORT characters, every time, or its first
        STUB_GOLDENS_SHORT_ONCE characters, the first time only."""
        tar = io.BytesIO()
        with tarfile.open(fileobj=tar, mode='w') as t:
            for path, data in images.items():
                info = tarfile.TarInfo(path)
                info.size = len(data)
                t.addfile(info, io.BytesIO(data))
        raw = tar.getvalue()
        with open(os.path.join(self.stub, 'goldens.b64'), 'w') as f:
            f.write(base64.b64encode(raw).decode())
        with open(os.path.join(self.stub, 'goldens.count'), 'w') as f:
            f.write(f'{len(images)}\n')
        with open(os.path.join(self.stub, 'goldens.sum'), 'w') as f:
            f.write(f'{len(raw)} {hashlib.sha256(raw).hexdigest()}\n')
        return raw

    def add_set(self, *without):
        """The compat step's fetched set, a stand-in, where the fetch tool writes it, but for the files WITHOUT names:
        fetched.json, for one a fetch left in part."""
        folder = os.path.join(self.root, FETCHED)
        os.makedirs(folder)
        for name, text in FETCHED_FILES.items():
            if name not in without:
                with open(os.path.join(folder, name), 'w') as f:
                    f.write(text)

    def served(self):
        """What the round's file server's folder held as it started."""
        with open(os.path.join(self.stub, 'served')) as f:
            return f.read().split()

    def served_files(self):
        """Every file below the round's file server's folder as it started, as paths below it."""
        with open(os.path.join(self.stub, 'served-files')) as f:
            return {line.rstrip('\n')[len('./'):] for line in f}

    def served_run(self, script='run'):
        """The guest's run, or its SCRIPT 'setup', as the round's file server served it, a line each: what the guest
        runs."""
        with open(os.path.join(self.stub, f'served-{script}'), newline='') as f:
            return f.read().replace('\r\n', '\n').split('\n')

    def calls_of(self, tool):
        if not os.path.exists(self.calls):
            return []
        with open(self.calls) as f:
            return [line.rstrip('\n')[len(tool) + 1:] for line in f if line.startswith(tool + ' ')]

    def tools(self):
        """Which stand-in each call went to, with its first word, in the order of the calls."""
        with open(self.calls) as f:
            return [' '.join(line.split()[:2]) for line in f]

    def cleanup(self):
        left = subprocess.run(['/usr/bin/pgrep', '-f', self.dir.name], capture_output=True, text=True).stdout.split()
        for pid in left:
            os.kill(int(pid), signal.SIGKILL)
        self.dir.cleanup()
        if left:
            raise AssertionError(f'processes left running: {left}')


def positions(calls, *wanted):
    """Where each wanted call (a substring) first comes, in order of the calls."""
    return [next(i for i, c in enumerate(calls) if w in c) for w in wanted]


# The guest scripts' parameters as the rounds pass them, and the identity's support folder each script clears
# (Ruling 2I-52 (2)): Windows' under the user's roaming AppData, by the test identity's company and the preview's
# product name; Ubuntu's in the run's own XDG_DATA_HOME, by its application id.
WIN = {'FLUTTER': 'C:\\Users\\akash\\flutter-x64', 'JAVA': 'C:\\Users\\akash\\jdk21-x64',
       'T': 'C:\\Users\\akash\\skyqoe', 'EXE': 'skystream_qoetest', 'HOME': 'C:\\Users\\akash',
       'COMPANY': 'dev.akash.skystream.cs3qoe'}
UBU = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
       'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
WIN_SUPPORT = 'C:\\Users\\akash\\AppData\\Roaming\\dev.akash.skystream.cs3qoe\\SkyStream Preview'
UBU_SUPPORT = '$T/xdg/dev.akash.skystream.cs3mvp'


# The Windows clear's one bounded retry, the line after its rmdir: right after a core loop, CloudStream's engine may
# hold files in the folder for up to 5 s, so the clear waits 10 s and deletes the same folder once more (Ruling 2K-42,
# m1).
WIN_RETRY = f'if exist "{WIN_SUPPORT}" (ping -n 11 127.0.0.1 > nul & rmdir /s /q "{WIN_SUPPORT}")'


def win_record(step):
    """The Windows run's record of its clear before STEP, the line after its retry: whether the folder went, in the
    round's clears.txt (Ruling 2K-21, M1)."""
    return (f'if exist "{WIN_SUPPORT}" (echo before {step}: left>> %T%\\clears.txt) '
            f'else (echo before {step}: gone>> %T%\\clears.txt)')


def ubu_record(step):
    """The Ubuntu run's, the line after its rm -rf."""
    return (f'if [ -e "{UBU_SUPPORT}" ]; then echo "before {step}: left" >> $T/clears.txt; '
            f'else echo "before {step}: gone" >> $T/clears.txt; fi')


def step_blocks(lines, progress):
    """Each step's lines in a guest script, by its name: from the line PROGRESS (a regex, its group the step's name)
    matches to the next such line."""
    out, name = {}, None
    for line in lines:
        m = re.fullmatch(progress, line)
        if m:
            name = m.group(1)
            out[name] = []
        if name is not None:
            out[name].append(line)
    return out


def golden_packer(test, pack, d, cwd):
    """The guest run's pack of the golden images, PACK, to run here with T=D, from CWD: with GNU base64's -w0 taken off
    for the Mac's, by a stub in D/bin, and the Mac's tar told to add no AppleDouble entries, as vm_tarball tells it (the
    guest's never does). It gives a function that runs the pack and returns the PNG count and the images packed, by
    path, once TEST has checked that the pack exited 0 and that the sum it wrote is the transfer's byte size and
    sha256."""
    stub = os.path.join(d, 'bin')
    os.makedirs(stub)
    with open(os.path.join(stub, 'base64'), 'w') as f:
        f.write('#!/bin/bash\nargs=()\nfor a in "$@"; do [ "$a" = -w0 ] || args+=("$a"); done\n'
                'exec /usr/bin/base64 "${args[@]}"\n')
    os.chmod(os.path.join(stub, 'base64'), 0o755)
    env = {**os.environ, 'PATH': stub + os.pathsep + os.environ['PATH'], 'COPYFILE_DISABLE': '1'}

    def packed():
        done = subprocess.run(['bash', '-c', f'T={d}\n{pack}\n'], cwd=cwd, env=env, capture_output=True, text=True)
        test.assertEqual(done.returncode, 0, done.stderr)
        with open(os.path.join(d, 'goldens.count')) as f:
            count = int(f.read().strip())
        with open(os.path.join(d, 'goldens.b64')) as f:
            raw = base64.b64decode(f.read())
        # The tar's size and sha256, as the base64 carries it: the Mac's wc pads its count with spaces.
        with open(os.path.join(d, 'goldens.sum')) as f:
            test.assertEqual(f.read().split(), [str(len(raw)), hashlib.sha256(raw).hexdigest()])
        if not raw:
            return count, {}
        with tarfile.open(fileobj=io.BytesIO(raw)) as tar:
            return count, {m.name: tar.extractfile(m).read() for m in tar.getmembers() if m.isfile()}

    return packed


class Roles(unittest.TestCase):
    def test_a_repeated_rows_step_is_a_repeat(self):
        lib = os.path.join(HERE, 'vm', 'vm_lib.sh')
        roles = subprocess.run(['bash', '-c', f'source "{lib}"; for s in main rows rows2 rows3 rep1; do vm_role $s; done'],
                               capture_output=True, text=True)
        self.assertEqual(roles.stdout.split(), ['main', 'rerun', 'repeat', 'repeat', 'repeat'], roles.stderr)


class Sends(unittest.TestCase):
    """vm_lib.sh's vm_exec and vm_exec_in: prlctl exec, sent again while prlctl itself fails to send the command (status
    255; Parallels 27.1, 2026-12-21)."""

    def send(self, prlctl, call):
        """CALL, a line of bash with vm_lib.sh sourced, with PRLCTL as prlctl's body: what bash did, how many times
        prlctl was called, and what each call read on its stdin."""
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, 'prlctl'), 'w') as f:
                f.write(f'#!/bin/bash\nn=$(ls "{d}" | grep -c "^in"); cat > "{d}/in$n"\n{prlctl}\n')
            os.chmod(os.path.join(d, 'prlctl'), 0o755)
            done = subprocess.run(['bash', '-c', f'source "{HERE}/vm/vm_lib.sh"; {call}'],
                                  env={**os.environ, 'PATH': d + os.pathsep + os.environ['PATH'], 'QOE_VM_RETRY': '0'},
                                  capture_output=True, text=True)
            read = []
            for name in sorted(x for x in os.listdir(d) if x.startswith('in')):
                with open(os.path.join(d, name)) as f:
                    read.append(f.read())
        return done, read

    def test_the_guests_output_and_status_come_through_and_a_command_that_fails_in_the_guest_is_not_sent_again(self):
        done, read = self.send('echo "$@"; echo wrong >&2; exit 7', 'vm_exec "A VM" cat "a b"')
        self.assertEqual((done.stdout, done.stderr, done.returncode), ('exec A VM cat a b\n', 'wrong\n', 7))
        self.assertEqual(read, [''])

    def test_a_command_is_sent_again_with_its_stdin_whole_until_it_goes(self):
        fails = '[ "$n" -ge 2 ] || { echo "PrlJob_GetResult: Invalid argument." >&2; exit 255; }; echo sent'
        done, read = self.send(fails, "vm_exec_in $'one\\ntwo\\n' VM cat")
        self.assertEqual((done.stdout, done.returncode), ('sent\n', 0))
        self.assertEqual(read, ['one\ntwo\n'] * 3)

    def test_a_command_cut_off_midway_is_not_sent_again_since_it_may_go_on_in_the_guest(self):
        # The setup holds its prlctl for minutes: sent a second time, it would delete the first one's tree under it.
        done, read = self.send('sleep 11; echo "PrlJob_Wait: PRL_ERR_IO_STOPPED" >&2; exit 255', 'vm_exec VM setup')
        self.assertEqual((done.returncode, len(read)), (255, 1))

    def test_ten_tries_at_most_and_the_last_ones_status(self):
        done, read = self.send('echo "PrlJob_GetRetCode: Invalid argument." >&2; exit 255', 'vm_exec VM true')
        self.assertEqual((done.stdout, done.returncode, len(read)), ('', 255, 10))


class Undo(unittest.TestCase):
    """vm_lib.sh's vm_undo_triggers: what a round undoes on its VM before the VM's stop."""

    def undo(self, state, orders='true'):
        """The orders prlctl got from it on a VM whose status is STATE, with ORDERS as what any but "status" does."""
        with tempfile.TemporaryDirectory() as d:
            calls = os.path.join(d, 'calls')
            with open(os.path.join(d, 'prlctl'), 'w') as f:
                f.write(f'#!/bin/bash\nif [ "$1" = status ]; then echo "VM $2 exist {state}"; exit; fi\n'
                        f'echo "$@" >> "{calls}"\n{orders}\n')
            os.chmod(os.path.join(d, 'prlctl'), 0o755)
            subprocess.run(['bash', '-c', f'source "{HERE}/vm/vm_lib.sh"; vm_undo_triggers "A VM"'], check=True,
                           env={**os.environ, 'PATH': d + os.pathsep + os.environ['PATH'], 'QOE_VM_UNDO_LIMIT': '1'},
                           timeout=20)
            if not os.path.exists(calls):
                return []
            with open(calls) as f:
                return f.read().splitlines()

    ALL = ['resume A VM', 'set A VM --device-connect net0', 'set A VM --network-conditioner off']

    def test_a_vm_that_runs_or_is_paused_gets_all_of_it_back(self):
        for state in ('running', 'paused'):
            self.assertEqual(self.undo(state), self.ALL, state)

    def test_a_vm_that_is_stopping_or_gone_is_left_alone(self):
        for state in ('stopping', 'stopped', 'suspended'):
            self.assertEqual(self.undo(state), [], state)

    def test_an_order_that_never_comes_back_holds_the_round_for_its_limit_only(self):
        self.assertEqual(self.undo('running', 'exec sleep 60'), self.ALL)


class Ports(unittest.TestCase):
    """Each VM's round has four ports of its own on the Mac, so a round on each can run at once (vm_lib.sh's
    vm_ports)."""

    ROUNDS = {'windows-round.sh': ('', '8767 18083 18084 18444'),
              'ubuntu-round.sh': (SECRET + '\n', '8765 18081 18082 18443')}

    def test_a_guest_is_told_the_ports_its_round_serves_and_the_two_rounds_share_none(self):
        every = []
        for script, (stdin, ports) in self.ROUNDS.items():
            r = Round(self)
            r.add_fixture()
            r.add_set()
            done = r.run(script, 'ports', 'main,compat', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            servers = '\n'.join(r.calls_of('server'))
            [files] = re.findall(r'^-m http\.server (\d+) ', servers, re.M)
            [(server, tls)] = re.findall(r'media (\d+) --bind \S+ --tls-port (\d+) ', servers)
            [server2] = re.findall(r'media (\d+) --bind \S+ --log \S+-server2\.csv', servers)
            self.assertEqual([files, server, server2, tls], ports.split(), script)
            every += ports.split()
            run = '\n'.join(r.served_run())
            for name, value in (('QOE_PORT', server), ('QOE_PORT2', server2), ('QOE_TLS_PORT', tls),
                                ('CS3_TEST_EXTENSION', f'http://10.211.55.2:{files}/SkyStreamTest.cs3'),
                                ('COMPAT_SET', f'http://10.211.55.2:{files}/compat')):
                self.assertEqual(set(re.findall(rf'--dart-define={name}=(\S+)', run)), {value}, (script, name))
            # Its scripts and the test tree come from the round's file server too.
            fetches = [c for c in r.calls_of('prlctl') if 'http://' in c] + r.served_run('setup')
            self.assertEqual(set(re.findall(r'http://([^/]+)/', '\n'.join(fetches))), {f'10.211.55.2:{files}'}, script)
        self.assertEqual(len(set(every)), 8, every)

    def test_a_round_starts_beside_the_other_vms_and_not_when_one_of_its_own_ports_is_taken(self):
        for script, (stdin, own) in self.ROUNDS.items():
            [others] = [ports for name, (_, ports) in self.ROUNDS.items() if name != script]
            r = Round(self)
            done = r.run(script, 'beside', 'main', stdin=stdin, STUB_TAKEN=others)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.out, 'beside-round.txt')) as f:
                self.assertIn(f'listening on {own.replace(" ", "/")}: 0', f.read(), script)
            for port in own.split():
                r = Round(self)
                done = r.run(script, 'taken', 'main', stdin=stdin, STUB_TAKEN=port)
                self.assertEqual(done.returncode, 1, (script, port, done.stdout + done.stderr))
                self.assertIn(f'port {port} is taken', done.stderr, script)
                self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []), (script, port))

    def test_what_listens_on_every_address_is_in_the_way_and_what_listens_on_the_loopback_is_not(self):
        for script, (stdin, own) in self.ROUNDS.items():
            for at, code in (('*', 1), ('127.0.0.1', 0)):
                r = Round(self)
                done = r.run(script, 'beside', 'main', stdin=stdin, STUB_TAKEN=own.split()[0], STUB_TAKEN_AT=at)
                self.assertEqual(done.returncode, code, (script, at, done.stdout + done.stderr))
            with open(os.path.join(r.out, 'beside-round.txt')) as f:
                self.assertIn(f'listening on {own.replace(" ", "/")}: 0', f.read(), script)


class WindowsRound(unittest.TestCase):
    def test_what_a_round_leaves_in_the_home_is_named(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', STUB_LEFT='qoe-run.cmd')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.out, 'p5-win-round.txt')) as f:
            self.assertIn('left named qoe in the home: 1 (qoe-run.cmd)', f.read())

    def test_a_fetched_script_a_delete_missed_is_deleted_again_and_nothing_else_is(self):
        # 2026-10-21: one round left qoe-cache-scan.ps1 behind.
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', STUB_LEFT='qoe-cache-scan.ps1\nqoe-notes.txt')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(r.calls) as f:
            calls = f.read().splitlines()
        self.assertEqual(sum(1 for c in calls if c.endswith('del /q C:\\Users\\akash\\qoe-cache-scan.ps1')), 2)
        self.assertFalse(any('qoe-notes.txt' in c for c in calls if ' del ' in c))

    def test_a_round_runs_its_steps_in_order_and_cleans_up_after(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main,mpv-window,mpv-system')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        # With a window on the Mac's screen: prlctl alone starts a VM that nobody sees.
        self.assertLess(r.tools().index('open -ga'), r.tools().index('prlctl start'))
        calls = r.calls_of('prlctl')
        W = 'C:\\Users\\akash'
        # The user's session before the setup's launch too: one right after a boot did nothing (P2 Part 1's re-read,
        # a 29-minute wait on setup.txt).
        order = positions(calls, 'start Windows 11', 'cmd /c ver', '--current-user cmd /c echo ok',
                          f'curl.exe -s -o {W}\\qoe-setup.cmd', f'--current-user cmd /c {W}\\qoe-setup.cmd',
                          'skyqoe\\setup.txt', 'Start-Process -WindowStyle Hidden', 'started.txt',
                          'done.txt', 'skyqoe\\main.log', 'resume Windows 11', '--device-connect net0',
                          '--network-conditioner off', f'--current-user cmd /c {W}\\qoe-cleanup.cmd',
                          f'type {W}\\qoe-cleanup.txt', f'-File {W}\\qoe-cache-scan.ps1',
                          f'--current-user cmd /c {W}\\qoe-final.cmd', f'cmd /c del /q {W}\\qoe-run.cmd', 'dir /b',
                          'stop Windows 11')
        self.assertEqual(order, sorted(order))
        for f in ('qoe-setup.cmd', 'qoe-run.cmd', 'qoe-cleanup.cmd', 'qoe-final.cmd', 'qoe-cache-scan.ps1'):
            self.assertIn(f'exec Windows 11 --current-user curl.exe -s -o {W}\\{f} http://10.211.55.2:8767/{f}', calls)
        # The servers on the VM network only, with the VM's name for its triggers; then stopped, then the compaction.
        servers = r.calls_of('server')
        self.assertEqual(len(servers), 3)
        self.assertTrue(all('--bind 10.211.55.2' in s for s in servers))
        self.assertEqual(r.calls_of('prl_disk_tool'),
                         [f'compact --hdd {r.home}/Parallels/Windows 11.pvm/harddisk.hdd'])
        with open(os.path.join(r.out, 'p5-win-round.txt')) as f:
            text = f.read()
        self.assertIn('cleanup: removed', text)
        self.assertIn('pub cache: scanned 565, without pubspec.yaml: 0', text)
        self.assertIn('left named qoe in the home: 0', text)
        self.assertIn('listening on 8767/18083/18084/18444: 0', text)
        with open(os.path.join(r.out, 'p5-win-manifest.json')) as f:
            manifest = json.load(f)
        self.assertEqual([(x['role'], x['log']) for x in manifest['runs']], [
            ('main', 'p5-win.log'), ('mpv', 'p5-win-mpv-window.log'), ('mpv', 'p5-win-mpv-system.log')])
        with open(os.path.join(r.out, 'p5-win.log')) as f:
            first = f.readline()
        self.assertEqual(json.loads(first[len('QOE-RUN '):])['target'], 'windows')
        self.assertTrue(os.path.islink(os.path.join(r.out, 'p5-win-mpv-system-server.csv')))
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p5-win-serve')))

    def test_a_vm_that_updates_itself_is_named_in_the_rounds_log_and_one_that_does_not_is_not(self):
        # Windows starts the Store's and Edge's updates at the sign-in, before a round could stop them, so the VM's own
        # settings hold them (README.md); a VM that lacks them runs its round all the same.
        for name, env, said in (('held', {}, 0), ('loose', {'STUB_UPDATES_ON': '1'}, 1)):
            r = Round(self)
            done = r.run('windows-round.sh', name, 'main', **env)
            self.assertEqual(done.returncode, 0, done.stderr)
            with open(os.path.join(r.out, f'{name}-round.txt')) as f:
                self.assertEqual(f.read().count('this Windows updates itself'), said)

    def test_a_setup_launch_that_does_nothing_is_launched_again(self):
        # prlctl's jobs into the guest sometimes do nothing (P2 Part 1's re-reads and A/B: no skyqoe folder, the round
        # waiting on setup.txt): the setup's launch is tried again until its folder appears, as the run's is.
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', STUB_SETUP_SILENT_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        launches = [c for c in r.calls_of('prlctl') if c.endswith('qoe-setup.cmd') and '--current-user cmd /c ' in c]
        self.assertEqual(len(launches), 2)

    def test_a_log_that_comes_back_empty_is_read_again(self):
        # One read of a step's log gave nothing back for two of the P1 Part 5 round's steps, and the round
        # counted them failed though the guest's own logs ended EXIT 0.
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main,mpv-system', STUB_EMPTY_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.out, 'p5-win-mpv-system.log')) as f:
            self.assertIn('EXIT 0', f.read())

    def test_the_vms_own_process_is_the_rounds_own_work(self):
        # The round's host watch counted Parallels' VM process as other work, and report.py left out about 40 of the
        # P1 Part 5 Windows round's rows for it.
        r = Round(self)
        def loads(vms, name):
            done = r.run('windows-round.sh', name, 'main', STUB_PARALLELS=vms)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.out, f'{name}-host.csv')) as f:
                return {tuple(line.rstrip('\n').split(',')[5:7]) for line in f if line.startswith('load,')}

        self.assertEqual(loads('Windows 11', 'p5-win'), {('0.0', '')})
        # Another VM is other work, as any program is: a row measured beside its round must not pass for a quiet one.
        self.assertEqual(loads('Windows 11,Ubuntu 26.04 ARM64', 'p5-win2'), {('312.0', 'Parallels')})

    def test_a_defines_file_in_the_tarball_stops_the_round_before_anything_starts(self):
        r = Round(self)
        nested = os.path.join(r.root, 'packages', 'x')
        os.makedirs(nested)
        with open(os.path.join(nested, 'dart-defines.json'), 'w') as f:
            f.write('{}')
        done = r.run('windows-round.sh', 'p5-win', 'main')
        self.assertEqual(done.returncode, 1)
        self.assertIn('ABORT: a dart-defines.json is in the tarball', done.stdout + done.stderr)
        self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []))

    def test_the_root_defines_file_never_reaches_the_tarball(self):
        r = Round(self)
        serve = os.path.join(r.dir.name, 'tgz')
        os.makedirs(serve)
        done = subprocess.run(['bash', '-c', f'. "{r.root}/tool/qoe/vm/vm_lib.sh"; vm_tarball "{r.root}" "{serve}/q.tgz"'],
                              env=r.env, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        names = subprocess.run(['tar', '-tzf', f'{serve}/q.tgz'], capture_output=True, text=True).stdout.split()
        self.assertIn('skystream/lib/main.dart', names)
        for gone in ('dart-defines.json', 'build/', '.git/', 'docs/', 'tool/qoe/media/'):
            self.assertFalse(any(gone in n for n in names), gone)

    def test_a_failed_round_still_cleans_up(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', STUB_NO_SETUP='1', QOE_VM_SETUP_LIMIT='1')
        self.assertEqual(done.returncode, 1)
        calls = r.calls_of('prlctl')
        for step in ('resume Windows 11', '--current-user cmd /c C:\\Users\\akash\\qoe-cleanup.cmd', '-File C:',
                     '--current-user cmd /c C:\\Users\\akash\\qoe-final.cmd', 'stop Windows 11'):
            self.assertTrue(any(step in c for c in calls), step)
        self.assertFalse(any('Start-Process' in c for c in calls))
        self.assertEqual(len(r.calls_of('prl_disk_tool')), 1)

    def test_no_round_without_room_on_the_mac(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', QOE_MIN_FREE_GB='999999')
        self.assertEqual(done.returncode, 1)
        self.assertIn('GB free on the Mac', done.stderr)
        self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []))

    def test_no_round_without_the_vm_network(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', STUB_NO_BIND='1')
        self.assertEqual(done.returncode, 1)
        self.assertIn('this Mac has no 10.211.55.2', done.stderr)
        self.assertEqual((r.calls_of('prlctl'), r.calls_of('server'), r.calls_of('prl_disk_tool')), ([], [], []))

    def test_a_cloudstream_round_serves_the_fixture_with_the_guests_files_and_drops_it_after(self):
        # The cloudstream step's suite loads SkyStream's own test plugin from the round's file server, which starts and
        # stops with the round's other servers (plan 2F-12, Ruling 2F-80). Another set serves none.
        r = Round(self)
        r.add_fixture()
        done = r.run('windows-round.sh', 'p2f-win', 'main')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertNotIn('SkyStreamTest.cs3', r.served())
        done = r.run('windows-round.sh', 'p2f-win', 'cloudstream')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn('SkyStreamTest.cs3', r.served())
        self.assertIn('qoe-run.cmd', r.served())
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p2f-win-serve')))
        with open(os.path.join(r.out, 'p2f-win-manifest.json')) as f:
            self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']][-1:],
                             [('cloudstream', 'p2f-win-cloudstream.log')])
        with open(os.path.join(r.out, 'p2f-win-round.txt')) as f:
            self.assertIn('listening on 8767/18083/18084/18444: 0', f.read())

    def test_a_cloudstream_round_without_the_fixture_starts_nothing(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p2f-win', 'main,cloudstream')
        self.assertEqual(done.returncode, 1)
        self.assertIn(FIXTURE, done.stderr)
        self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []))
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p2f-win-serve')))

    def test_a_company_or_exe_that_is_no_test_name_or_that_the_tree_holds_is_refused_before_anything_starts(self):
        # Ruling 2K-42, I1: the clears and the cleanup delete under %APPDATA%\COMPANY and stop EXE.exe, and the run's
        # guards look for each in a file the setup rewrites. A company the tree's Runner.rc already holds
        # (dev.akash.skystream, say) passed the guard unrewritten, and the clears deleted the owner's preview data. So
        # the round refuses, on the Mac and before anything starts, a company or exe that is no test name, or that the
        # tree's own file holds, and a tree without the file, which it can't check against.
        company, exe = '^dev\\.akash\\.skystream\\.[a-z0-9]+$', '^skystream_[a-z0-9]+$'
        rc, cmake = 'windows/runner/Runner.rc', 'windows/CMakeLists.txt'
        cases = [
            ({'QOE_WIN_COMPANY': 'dev.akash.skystream'}, None, ['QOE_WIN_COMPANY=dev.akash.skystream', company]),
            ({'QOE_WIN_COMPANY': 'Microsoft'}, None, ['QOE_WIN_COMPANY=Microsoft', company]),
            ({'QOE_WIN_COMPANY': 'dev.akash.skystream.CS3QOE'}, None, ['QOE_WIN_COMPANY=dev.akash.skystream.CS3QOE']),
            ({'QOE_WIN_COMPANY': 'dev.akash.skystream.x\\..\\..'}, None, ['QOE_WIN_COMPANY=dev.akash.skystream.x\\..']),
            ({'QOE_WIN_COMPANY': 'dev.akash.skystream.a b'}, None, ['QOE_WIN_COMPANY=dev.akash.skystream.a b']),
            ({}, (rc, '// dev.akash.skystream.cs3qoe\n'), ['QOE_WIN_COMPANY=dev.akash.skystream.cs3qoe', rc]),
            ({}, (rc, None), ['QOE_WIN_COMPANY', rc]),
            ({'QOE_WIN_EXE': 'skystream'}, None, ['QOE_WIN_EXE=skystream', exe]),
            ({'QOE_WIN_EXE': 'skystream_QOE'}, None, ['QOE_WIN_EXE=skystream_QOE', exe]),
            ({'QOE_WIN_EXE': 'skystream_qoetest.exe'}, None, ['QOE_WIN_EXE=skystream_qoetest.exe', exe]),
            ({}, (cmake, '# skystream_qoetest\n'), ['QOE_WIN_EXE=skystream_qoetest', cmake]),
            ({}, (cmake, None), ['QOE_WIN_EXE', cmake]),
        ]
        for env, tree, said in cases:
            r = Round(self)
            if tree:
                path = os.path.join(r.root, tree[0])
                if tree[1] is None:
                    os.remove(path)
                else:
                    with open(path, 'a') as f:
                        f.write(tree[1])
            done = r.run('windows-round.sh', 'p2k-win', 'main', **env)
            self.assertEqual(done.returncode, 2, (env, tree, done.stdout + done.stderr))
            for part in said + ['nothing was started']:
                self.assertIn(part, done.stderr, (env, tree))
            self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []), (env, tree))
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2k-win-round.txt')), (env, tree))

    def test_a_clears_read_that_comes_back_short_is_read_again_and_one_still_short_says_how_many_came(self):
        # Ruling 2K-42, m2: one empty read of clears.txt, the flake vm_read_log reads a log again for, said nothing, as
        # a set with no clear says nothing, so a folder left went unsaid. The round reads it again, three reads at most,
        # while it holds fewer lines than SET has clears, and says so when it is still short.
        read = 'type C:\\Users\\akash\\skyqoe\\clears.txt'

        def round_of(clears, spec='coreloop,smoke', **env):
            r = Round(self)
            r.add_fixture()
            with open(os.path.join(r.stub, 'clears.txt'), 'w', newline='') as f:
                f.write(clears)
            done = r.run('windows-round.sh', 'p2k-win', spec, **env)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.out, 'p2k-win-round.txt')) as f:
                return sum(1 for c in r.calls_of('prlctl') if c.endswith(read)), f.read()

        # Nothing at the first read: read again, and both lines said.
        reads, text = round_of('before coreloop: gone\r\nbefore smoke: left\r\n', STUB_CLEARS_EMPTY_ONCE='1')
        self.assertEqual(reads, 2)
        self.assertIn(' clear before coreloop: gone\n', text)
        self.assertIn(' the clear before smoke left its folder\n', text)
        self.assertNotIn('clears.txt:', text)
        # Short at every read: three reads, what came said, and how many lines of how many.
        reads, text = round_of('before coreloop: gone\r\n')
        self.assertEqual(reads, 3)
        self.assertIn(' clear before coreloop: gone\n', text)
        self.assertIn(' clears.txt: 1 of 2 lines read\n', text)
        # A set with no clear reads none.
        reads, text = round_of('', spec='main')
        self.assertEqual(reads, 0)
        self.assertFalse([x for x in text.splitlines() if x.split(' ', 1)[-1].startswith(('clear', 'the clear'))])

    def test_a_run_that_stops_at_its_guard_ends_the_launches_at_once_and_says_so(self):
        # Ruling 2K-42, m4: a run that stopped at its identity guard read as a launch that did nothing: three launches,
        # nine minutes, then "the run never started". Its started.txt says "not the test identity", and the run writes
        # "started" only after both guards: the round stops at once, says so, and cleans up as after any failure.
        r = Round(self)
        done = r.run('windows-round.sh', 'p2k-win', 'main', STUB_NOT_IDENTITY='1')
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        calls = r.calls_of('prlctl')
        self.assertEqual(sum(1 for c in calls if 'Start-Process' in c), 1)
        self.assertFalse(any('done.txt' in c for c in calls))
        self.assertTrue(any(c.startswith('stop Windows 11') for c in calls))
        with open(os.path.join(r.out, 'p2k-win-round.txt')) as f:
            text = f.read()
        self.assertIn(' the run stopped at its guard: not the test identity\n', text)
        self.assertNotIn('launching again', text)
        self.assertNotIn('the run never started', text)


    def test_a_command_prlctl_fails_to_send_goes_again_and_the_round_does_what_one_without_a_failure_does(self):
        # As on Ubuntu: Parallels 27.1 failed to send 14 of 80 commands to this VM too (2026-12-22).
        def round_of(**env):
            r = Round(self)
            done = r.run('windows-round.sh', 'p5-win', 'main', **env)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            return r, r.calls_of('prlctl')

        _, calm = round_of()
        r, rough = round_of(STUB_SENDS_FAIL='1')
        self.assertEqual(rough, calm)
        with open(os.path.join(r.stub, 'sends.n')) as f:
            self.assertEqual(int(f.read()), 2 * sum(1 for c in rough if c.startswith('exec ')))

    def test_the_vm_its_disk_its_home_and_its_tools_can_be_named(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', 'main', QOE_WIN_VM='Another VM', QOE_WIN_DISK='/vms/another.hdd',
                     QOE_WIN_HOME='D:\\tester', QOE_WIN_FLUTTER='D:\\sdk\\flutter', QOE_WIN_JAVA='D:\\sdk\\jdk')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        calls = r.calls_of('prlctl')
        self.assertEqual({c.split(' ')[1:3] == ['Another', 'VM'] for c in calls}, {True})
        self.assertFalse([c for c in calls if 'C:\\Users' in c])
        self.assertEqual(r.calls_of('prl_disk_tool'), ['compact --hdd /vms/another.hdd'])
        for script in ('run', 'setup'):
            lines = r.served_run(script)
            self.assertIn('set T=D:\\tester\\skyqoe', lines, script)
            self.assertIn('set PATH=D:\\sdk\\flutter\\bin;%PATH%', lines, script)
            self.assertIn('set JAVA_HOME=D:\\sdk\\jdk', lines, script)


class TlsRound(unittest.TestCase):
    """The tls13-only row on the VMs (P2 Part 1): the scenario server's TLS port on the VM network, and the test CA
    trusted in the guest for the round only."""

    def test_the_round_serves_tls_on_the_vm_network(self):
        r = Round(self)
        done = r.run('windows-round.sh', 'p2-win', 'main')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        [served] = [c for c in r.calls_of('server') if '--tls-port 18444' in c]
        self.assertIn('--bind 10.211.55.2', served)
        # On a certificate of the round's own, whose key goes with it: a round on the other VM, from the same tree,
        # makes another one meanwhile.
        self.assertIn(f'--tls-cert {r.out}/p2-win-tls/leaf.pem --tls-key {r.out}/p2-win-tls/leaf.key', served)
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p2-win-tls')))

    def test_the_ca_goes_into_the_guest_and_out_again(self):
        r = Round(self)
        self.assertEqual(r.run('windows-round.sh', 'p2-win', 'main').returncode, 0)
        with open(r.calls) as f:
            calls = f.read().splitlines()
        W = 'C:\\Users\\akash'
        added, removed = positions(calls, f'certutil -addstore -f Root {W}\\qoe-ca.pem',
                                   'certutil -delstore Root SkyStream QoE test CA')
        self.assertLess(added, positions(calls, 'started.txt')[0])
        self.assertGreater(removed, positions(calls, 'done.txt')[0])
        u = Round(self)
        self.assertEqual(u.run('ubuntu-round.sh', 'p2-ubu', 'main', stdin=SECRET + '\n').returncode, 0)
        with open(u.calls) as f:
            calls = f.read().splitlines()
        added, removed = positions(calls, 'cp /home/parallels/skyqoe-tools/qoe-ca.pem '
                                          '/usr/local/share/ca-certificates/skystream-qoe.crt',
                                   'rm -f /usr/local/share/ca-certificates/skystream-qoe.crt')
        self.assertLess(added, removed)
        self.assertTrue(any(c.endswith('update-ca-certificates --fresh') for c in calls[removed:]))


class UbuntuRound(unittest.TestCase):
    def test_the_password_reaches_the_keyring_on_stdin_alone(self):
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.stub, 'unlock-stdin')) as f:
            self.assertEqual(f.read(), SECRET + '\n')
        with open(r.calls) as f:
            self.assertNotIn(SECRET, f.read())
        self.assertNotIn(SECRET, done.stdout + done.stderr)
        for top, _, files in os.walk(r.root):
            for name in files:
                path = os.path.join(top, name)
                if os.path.islink(path):
                    continue
                with open(path, 'rb') as f:
                    self.assertNotIn(SECRET.encode(), f.read(), path)

    def test_a_log_that_comes_back_empty_is_read_again(self):
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', STUB_EMPTY_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.out, 'p5-ubu.log')) as f:
            self.assertIn('EXIT 0', f.read())

    def test_a_run_launch_that_does_nothing_is_launched_again(self):
        # prlctl's job into the guest did nothing once (P2 Part 2's before, 2026-10-23: "the run never started", no
        # row run): the run's launch is tried again, three times at most, until its started.txt appears, as Windows'.
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', STUB_LAUNCH_SILENT_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        launches = [c for c in r.calls_of('prlctl') if c.endswith('/launch.sh') and ' bash ' in c]
        self.assertEqual(len(launches), 2)
        with open(os.path.join(r.out, 'p5-ubu-round.txt')) as f:
            self.assertIn('launch 1 left no started.txt; launching again', f.read())

    def test_an_auto_login_that_fails_is_tried_again(self):
        # prlctl's job into the guest failed at the auto-login (P2 Part 2's batch 3 round, 2026-10-24: "auto-login:
        # PrlJob_GetResult: Invalid argument", then 10 minutes waiting for a session that never came): tried three
        # times at most, until GDM says autologin-on.
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', STUB_AUTOLOGIN_FAILS_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        tries = [c for c in r.calls_of('prlctl') if c.endswith('/gdm-autologin.sh') and ' bash ' in c]
        self.assertEqual(len(tries), 2)
        with open(os.path.join(r.out, 'p5-ubu-round.txt')) as f:
            text = f.read()
        self.assertIn('auto-login, try 1: PrlJob_GetResult: Invalid argument.', text)
        self.assertIn('auto-login: autologin-on', text)

    def test_a_gdm_restore_that_fails_is_tried_again(self):
        # prlctl's job into the guest failed at the restore (P2 Part 2's Task 15 round, 2026-10-23: "gdm-restore:
        # PrlJob_GetRetCode: Invalid argument", the VM stopped signing in by itself): tried three times at most,
        # until it prints the auto-login lines left.
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', STUB_RESTORE_FAILS_ONCE='1')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        restores = [c for c in r.calls_of('prlctl') if c.endswith('/gdm-restore.sh') and ' bash ' in c]
        self.assertEqual(len(restores), 2)
        with open(os.path.join(r.out, 'p5-ubu-round.txt')) as f:
            text = f.read()
        self.assertIn('gdm-restore, try 1: PrlJob_GetRetCode: Invalid argument.', text)
        self.assertIn('gdm-restore: 0', text)

    def test_a_command_prlctl_fails_to_send_goes_again_and_the_round_does_what_one_without_a_failure_does(self):
        # Parallels 27.1 failed to send one command in five (2026-12-21): with a set-up, a launch or a log's read lost
        # that way a round came to nothing, or left GDM signing the user in.
        def round_of(**env):
            r = Round(self)
            done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', **env)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.stub, 'unlock-stdin')) as f:
                self.assertEqual(f.read(), SECRET + '\n')
            return r, r.calls_of('prlctl')

        _, calm = round_of()
        r, rough = round_of(STUB_SENDS_FAIL='1')
        self.assertEqual(rough, calm)
        with open(os.path.join(r.stub, 'sends.n')) as f:
            self.assertEqual(int(f.read()), 2 * sum(1 for c in rough if c.startswith('exec ')))

    def test_the_vm_its_disk_its_flutter_and_its_user_can_be_named(self):
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n', QOE_UBU_VM='Another VM',
                     QOE_UBU_DISK='/vms/another.hdd', QOE_UBU_FLUTTER='/opt/flutter', QOE_UBU_USER='tester')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        calls = r.calls_of('prlctl')
        self.assertEqual({c.split(' ')[1:3] == ['Another', 'VM'] for c in calls}, {True})
        self.assertFalse([c for c in calls if '/home/' in c and '/home/tester' not in c])
        self.assertEqual(r.calls_of('prl_disk_tool'), ['compact --hdd /vms/another.hdd'])
        run = r.served_run()
        self.assertIn('T=/home/tester/skyqoe', run)
        self.assertIn('export PATH=/opt/flutter/bin:$PATH', run)

    def test_no_password_no_round(self):
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin='')
        self.assertEqual(done.returncode, 2)
        self.assertIn('pipe the Ubuntu keyring password in', done.stderr)
        self.assertEqual(r.calls_of('prlctl'), [])

    def test_an_app_id_that_is_no_test_name_is_refused_before_anything_starts(self):
        # Ruling 2K-42, I1: the run's clear deletes "$T/xdg/APPID", and the setup's sed writes the id into
        # linux/CMakeLists.txt. An id that is no test name could leave $T there ("..", "$(...)"), or be the owner's own,
        # so the round refuses one, on the Mac and before anything starts.
        pattern = '^dev\\.akash\\.skystream\\.[a-z0-9]+$'
        for app_id in ('dev.akash.skystream', 'dev.akash.skystream.x/../../..', 'dev.akash.skystream.$(id)',
                       'dev.akash.skystream.a b', 'dev.akash.skystream.CS3MVP', 'com.example.app'):
            r = Round(self)
            done = r.run('ubuntu-round.sh', 'p2k-ubu', 'main', stdin=SECRET + '\n', QOE_UBU_APP_ID=app_id)
            self.assertEqual(done.returncode, 2, (app_id, done.stdout + done.stderr))
            for part in (f'QOE_UBU_APP_ID={app_id}', pattern, 'nothing was started'):
                self.assertIn(part, done.stderr, app_id)
            self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []), app_id)
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2k-ubu-round.txt')), app_id)

    def test_a_clears_read_that_comes_back_short_is_read_again_and_one_still_short_says_how_many_came(self):
        # As Windows' round does (Ruling 2K-42, m2).
        read = 'cat /home/parallels/skyqoe/clears.txt'

        def round_of(clears, spec='coreloop,smoke', **env):
            r = Round(self)
            r.add_fixture()
            with open(os.path.join(r.stub, 'clears.txt'), 'w') as f:
                f.write(clears)
            done = r.run('ubuntu-round.sh', 'p2k-ubu', spec, stdin=SECRET + '\n', **env)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.out, 'p2k-ubu-round.txt')) as f:
                return sum(1 for c in r.calls_of('prlctl') if c.endswith(read)), f.read()

        reads, text = round_of('before coreloop: gone\nbefore smoke: left\n', STUB_CLEARS_EMPTY_ONCE='1')
        self.assertEqual(reads, 2)
        self.assertIn(' clear before coreloop: gone\n', text)
        self.assertIn(' the clear before smoke left its folder\n', text)
        self.assertNotIn('clears.txt:', text)
        reads, text = round_of('')
        self.assertEqual(reads, 3)
        self.assertIn(' clears.txt: 0 of 2 lines read\n', text)
        reads, text = round_of('', spec='main')
        self.assertEqual(reads, 0)
        self.assertFalse([x for x in text.splitlines() if x.split(' ', 1)[-1].startswith(('clear', 'the clear'))])

    def test_a_run_that_stops_at_its_guard_ends_the_launches_at_once_and_says_so(self):
        # As Windows' round does (Ruling 2K-42, m4): Ubuntu's run already wrote "started" after its guard, and the
        # round launched it three times all the same.
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p2k-ubu', 'main', stdin=SECRET + '\n', STUB_NOT_IDENTITY='1')
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        calls = r.calls_of('prlctl')
        self.assertEqual(sum(1 for c in calls if c.endswith('/launch.sh') and ' bash ' in c), 1)
        self.assertFalse(any('done.txt' in c for c in calls))
        self.assertTrue(any(c.startswith('stop Ubuntu 26.04 ARM64') for c in calls))
        with open(os.path.join(r.out, 'p2k-ubu-round.txt')) as f:
            text = f.read()
        self.assertIn(' the run stopped at its guard: not the test identity\n', text)
        self.assertNotIn('launching again', text)
        self.assertNotIn('the run never started', text)

    def test_a_cloudstream_round_serves_the_fixture_with_the_guests_files(self):
        # As Windows' round does (plan 2F-12, Ruling 2F-80); a tree without the fixture starts nothing.
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p2f-ubu', 'cloudstream', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 1)
        self.assertIn(FIXTURE, done.stderr)
        self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []))
        r.add_fixture()
        done = r.run('ubuntu-round.sh', 'p2f-ubu', 'cloudstream', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn('SkyStreamTest.cs3', r.served())
        self.assertIn('run.sh', r.served())
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p2f-ubu-serve')))

    def test_a_goldens_round_brings_the_images_back_under_build_qoe_name_goldens_and_writes_nothing_in_the_tree(self):
        # 2J's golden images (Ruling 2J-22 (6); 2J-23, M8): the guest's run packs them, a tar in base64, since prlctl's
        # cat is a text path, and the round unpacks them on the Mac under build/qoe/NAME-goldens/, each at its path below
        # the repository root, for review. git ignores build/, and nothing goes into the tree.
        r = Round(self)
        images = {'test/features/search/goldens/search_phonePortrait_ltr.png': PNG + b'search',
                  'test/features/title/goldens/title_film_tv_rtl.png': PNG + b'title',
                  'test/features/developer/goldens/dev_play_desktop_ltr.png': PNG + b'developer'}
        r.add_goldens(images)
        # An earlier round's images under the same name: none of them may mix with this round's.
        back = os.path.join(r.out, 'p2j-ubu-goldens')
        stale = os.path.join(back, 'test/features/search/goldens/search_from_an_earlier_round.png')
        os.makedirs(os.path.dirname(stale))
        with open(stale, 'wb') as f:
            f.write(PNG + b'earlier')
        before = tree_files(r.root)
        done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        for path, data in images.items():
            with open(os.path.join(back, path), 'rb') as f:
                self.assertEqual(f.read(), data, path)
        self.assertFalse(os.path.exists(stale), "an earlier round's image is cleared before the transfer")
        self.assertEqual(tree_files(r.root) - before, set())
        for path in images:
            self.assertFalse(os.path.exists(os.path.join(r.root, os.path.dirname(path))), path)
        with open(os.path.join(r.out, 'p2j-ubu-round.txt')) as f:
            self.assertIn('goldens: 3 images in build/qoe/p2j-ubu-goldens', f.read())
        # Read once, with its count and its size and sha256, while the test copy is there: before the cleanup deletes
        # it.
        T, H = '/home/parallels/skyqoe', '/home/parallels/skyqoe-tools'
        calls = r.calls_of('prlctl')
        for name in ('goldens.b64', 'goldens.count', 'goldens.sum'):
            self.assertEqual([c for c in calls if name in c], [f'exec Ubuntu 26.04 ARM64 cat {T}/{name}'], name)
        read, removed = positions(calls, f'cat {T}/goldens.b64', f'rm -rf {T} {H}')
        self.assertLess(read, removed)
        # The step's own log comes back as any host step's.
        with open(os.path.join(r.out, 'p2j-ubu-manifest.json')) as f:
            self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']], [('goldens', 'p2j-ubu-goldens.log')])
        self.assertFalse(any(name.endswith(('.b64', '.tar')) for name in os.listdir(r.out)),
                         'the transfer itself is not kept, nor its decoded tar')
        # A round whose set names no goldens step reads none.
        u = Round(self)
        u.add_goldens(images)
        done = u.run('ubuntu-round.sh', 'p2j-ubu', 'main', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual([c for c in u.calls_of('prlctl') if 'goldens' in c], [])
        self.assertFalse(os.path.exists(os.path.join(u.out, 'p2j-ubu-goldens')))

    def test_a_goldens_transfer_that_comes_back_short_is_read_again_and_one_still_short_stops_the_rounds_goldens_with_a_count_line(self):
        # prlctl's cat has come back short before (vm_read_log reads a step's log again for it): the round reads the
        # transfer again, three reads at most, until its tar holds the guest's count of PNGs.
        images = {'test/features/extensions/goldens/extension_page_tv_ltr.png': PNG + b'page',
                  'test/features/placeholders/goldens/settings_placeholder_tv_rtl.png': PNG + b'settings'}
        T = '/home/parallels/skyqoe'

        def reads(r):
            return sum(1 for c in r.calls_of('prlctl') if c.endswith(f'cat {T}/goldens.b64'))

        # The first read gives the transfer's first 64 characters: no tar header whole.
        r = Round(self)
        r.add_goldens(images)
        done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n', STUB_GOLDENS_SHORT_ONCE='64')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(reads(r), 2)
        for path, data in images.items():
            with open(os.path.join(r.out, 'p2j-ubu-goldens', path), 'rb') as f:
                self.assertEqual(f.read(), data, path)
        with open(os.path.join(r.out, 'p2j-ubu-round.txt')) as f:
            self.assertIn('goldens: 2 images in build/qoe/p2j-ubu-goldens', f.read())
        # Short at every read: no image is kept, the round says how many came back of how many, and how many bytes,
        # and fails; the cleanup runs all the same.
        s = Round(self)
        raw = s.add_goldens(images)
        done = s.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n', STUB_GOLDENS_SHORT='64')
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        self.assertEqual(reads(s), 3)
        self.assertFalse(os.path.exists(os.path.join(s.out, 'p2j-ubu-goldens')))
        with open(os.path.join(s.out, 'p2j-ubu-round.txt')) as f:
            text = f.read()
        self.assertIn(f"goldens: after 3 reads the transfer is not the guest's: 0 of 2 images, 48 of {len(raw)} bytes, "
                      'sha256 differs, tar failed; none kept', text)
        self.assertIn('left: 0', text)
        self.assertTrue(any(c.startswith('stop Ubuntu 26.04 ARM64') for c in s.calls_of('prlctl')))

    def test_a_goldens_transfer_cut_inside_its_last_image_is_read_again_and_one_still_cut_fails_with_nothing_kept(self):
        # tar lists a member from its header, before it reads its data, so a transfer cut inside its last image still
        # names every image (the 2J-10 review's I1). The guest records the tar's byte size and sha256 beside the count,
        # and the round checks both and tar's own exit: such a read is read again, and one still cut fails the round's
        # goldens with nothing kept.
        images = {f'test/features/{folder}/goldens/{name}.png': PNG + bytes([65 + n]) * 3000
                  for n, (folder, name) in enumerate([('search', 'a'), ('title', 'b'), ('developer', 'c')])}
        T = '/home/parallels/skyqoe'

        def reads(r):
            return sum(1 for c in r.calls_of('prlctl') if c.endswith(f'cat {T}/goldens.b64'))

        r = Round(self)
        raw = r.add_goldens(images)
        last = tarfile.open(fileobj=io.BytesIO(raw)).getmembers()[-1]
        cut = (last.offset_data + last.size // 2) // 3 * 4
        # The cut's shape: tar names every image from it, and fails.
        part = base64.b64decode(base64.b64encode(raw)[:cut])
        listed = subprocess.run(['tar', '-tf', '-'], input=part, capture_output=True)
        self.assertEqual(listed.stdout.decode().split(), list(images))
        self.assertNotEqual(listed.returncode, 0)

        done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n', STUB_GOLDENS_SHORT_ONCE=str(cut))
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(reads(r), 2, 'read again')
        for path, data in images.items():
            with open(os.path.join(r.out, 'p2j-ubu-goldens', path), 'rb') as f:
                self.assertEqual(f.read(), data, path)

        s = Round(self)
        s.add_goldens(images)
        done = s.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n', STUB_GOLDENS_SHORT=str(cut))
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        self.assertEqual(reads(s), 3)
        self.assertFalse(os.path.exists(os.path.join(s.out, 'p2j-ubu-goldens')))
        with open(os.path.join(s.out, 'p2j-ubu-round.txt')) as f:
            self.assertIn(f"goldens: after 3 reads the transfer is not the guest's: 3 of 3 images, {len(part)} of "
                          f'{len(raw)} bytes, sha256 differs, tar failed; none kept', f.read())

    def test_a_goldens_transfer_that_is_not_the_guests_by_its_size_sha256_listing_or_count_fails_with_nothing_kept(self):
        # Each of the round's checks against the guest's record, each shape caught by its own: the tar's byte size (a
        # read that lost the archive's end padding, which tar lists whole), its sha256 (a byte changed inside an
        # image, the size the same), tar's listing (the guest's own tar cut short, its record matching it), and the
        # PNG count (a count the tar doesn't hold). Each is read three times, and fails with nothing kept.
        images = {f'test/features/{folder}/goldens/{name}.png': PNG + bytes([65 + n]) * 3000
                  for n, (folder, name) in enumerate([('search', 'a'), ('title', 'b'), ('developer', 'c')])}
        T = '/home/parallels/skyqoe'

        def put(r, transfer, record, count=len(images)):
            """The guest's files: TRANSFER, the tar the base64 carries; RECORD, the tar its size and sha256 are of."""
            with open(os.path.join(r.stub, 'goldens.b64'), 'w') as f:
                f.write(base64.b64encode(transfer).decode())
            with open(os.path.join(r.stub, 'goldens.sum'), 'w') as f:
                f.write(f'{len(record)} {hashlib.sha256(record).hexdigest()}\n')
            with open(os.path.join(r.stub, 'goldens.count'), 'w') as f:
                f.write(f'{count}\n')

        probe = Round(self)
        raw = probe.add_goldens(images)
        members = tarfile.open(fileobj=io.BytesIO(raw)).getmembers()
        changed = bytearray(raw)
        changed[members[0].offset_data + 1500] ^= 0xFF
        cut = raw[:members[-1].offset_data + members[-1].size // 2]
        shapes = {
            # The end padding only: every image whole, but not the guest's bytes.
            'size': (lambda r: put(r, raw, raw), {'STUB_GOLDENS_SHORT': str((len(raw) - 600) // 3 * 4)},
                     f'3 of 3 images, {(len(raw) - 600) // 3 * 3} of {len(raw)} bytes, sha256 differs, tar ok'),
            'sha256': (lambda r: put(r, bytes(changed), raw), {},
                       f'3 of 3 images, {len(raw)} of {len(raw)} bytes, sha256 differs, tar ok'),
            'listing': (lambda r: put(r, cut, cut), {},
                        f'3 of 3 images, {len(cut)} of {len(cut)} bytes, sha256 matches, tar failed'),
            'count': (lambda r: put(r, raw, raw, count=4), {},
                      f'3 of 4 images, {len(raw)} of {len(raw)} bytes, sha256 matches, tar ok'),
        }
        for shape, (prepare, env, line) in shapes.items():
            r = Round(self)
            prepare(r)
            done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n', **env)
            self.assertEqual(done.returncode, 1, (shape, done.stdout + done.stderr))
            self.assertEqual(sum(1 for c in r.calls_of('prlctl') if c.endswith(f'cat {T}/goldens.b64')), 3, shape)
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2j-ubu-goldens')), shape)
            with open(os.path.join(r.out, 'p2j-ubu-round.txt')) as f:
                self.assertIn(f"goldens: after 3 reads the transfer is not the guest's: {line}; none kept", f.read(),
                              shape)

    def test_a_goldens_record_whose_lines_end_crlf_is_taken_whole_at_the_first_read(self):
        # prlctl's cat is a text path, so the guest's record can come back with its lines ended CRLF (Ruling 2J-59). The
        # round reads its size and sha256 with the whitespace normalised (ubuntu-round.sh, the read of goldens.sum), so
        # such a record matches the transfer at the first read, and every image is kept. Without that normalising the
        # carriage return stays on the sha256, and every read fails as a mismatch.
        images = {f'test/features/{folder}/goldens/{name}.png': PNG + bytes([65 + n]) * 300
                  for n, (folder, name) in enumerate([('search', 'a'), ('title', 'b')])}
        T = '/home/parallels/skyqoe'
        r = Round(self)
        raw = r.add_goldens(images)
        for name in ('goldens.sum', 'goldens.count'):
            path = os.path.join(r.stub, name)
            with open(path) as f:
                line = f.read()
            with open(path, 'w', newline='') as f:
                f.write(line.replace('\n', '\r\n'))
        with open(os.path.join(r.stub, 'goldens.sum'), 'rb') as f:
            self.assertEqual(f.read(), f'{len(raw)} {hashlib.sha256(raw).hexdigest()}\r\n'.encode(), 'CRLF-ended')
        with open(os.path.join(r.stub, 'goldens.count'), 'rb') as f:
            self.assertEqual(f.read(), b'2\r\n')
        done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(sum(1 for c in r.calls_of('prlctl') if c.endswith(f'cat {T}/goldens.b64')), 1,
                         'taken at the first read')
        for path, data in images.items():
            with open(os.path.join(r.out, 'p2j-ubu-goldens', path), 'rb') as f:
                self.assertEqual(f.read(), data, path)
        with open(os.path.join(r.out, 'p2j-ubu-round.txt')) as f:
            self.assertIn('goldens: 2 images in build/qoe/p2j-ubu-goldens', f.read())

    def test_a_goldens_transfer_that_tar_cannot_unpack_fails_with_nothing_kept(self):
        # A transfer that checks out but that tar fails to unpack, as on a full disk, keeps nothing, says so, and fails
        # the round: the unpack's exit is read too.
        r = Round(self)
        r.add_goldens({'test/features/title/goldens/sources_panel_tv_ltr.png': PNG + b'panel'})
        with open(os.path.join(r.bin, 'tar'), 'w') as f:
            f.write('#!/bin/bash\n[ "$1" != -xf ] || { mkdir -p "$4/half"; echo "tar: write error" >&2; exit 1; }\n'
                    'exec /usr/bin/tar "$@"\n')
        os.chmod(os.path.join(r.bin, 'tar'), 0o755)
        done = r.run('ubuntu-round.sh', 'p2j-ubu', 'goldens', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 1, done.stdout + done.stderr)
        self.assertFalse(os.path.exists(os.path.join(r.out, 'p2j-ubu-goldens')), 'what it began to unpack goes')
        with open(os.path.join(r.out, 'p2j-ubu-round.txt')) as f:
            self.assertIn('goldens: tar could not unpack the transfer; none kept', f.read())

    def test_a_round_signs_in_runs_and_puts_gdm_back_before_the_stop(self):
        r = Round(self)
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main,fresh', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        # With a window on the Mac's screen: prlctl alone starts a VM that nobody sees.
        self.assertLess(r.tools().index('open -ga'), r.tools().index('prlctl start'))
        calls = r.calls_of('prlctl')
        H, T = '/home/parallels/skyqoe-tools', '/home/parallels/skyqoe'
        order = positions(calls, 'start Ubuntu 26.04 ARM64', 'systemctl stop apt-daily.timer apt-daily-upgrade.timer',
                          f'curl -s -o {H}/setup.sh', f'bash {H}/gdm-autologin.sh',
                          f'python3 {H}/unlock-keyring.py', f'bash {H}/setup.sh', f'bash {H}/launch.sh', f'{T}/done.txt',
                          f'cat {T}/main.log', f'cat {T}/fresh-memory-4k.log', 'resume Ubuntu', f'bash {H}/gdm-restore.sh',
                          f'rm -rf {T} {H}', 'fstrim -Av', 'pkill -KILL -x prldnd', 'stop Ubuntu 26.04 ARM64')
        self.assertEqual(order, sorted(order))
        self.assertIn('DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus', ' '.join(calls))
        self.assertIn('export PATH=/home/parallels/flutter/bin:$PATH', r.served_run())
        self.assertEqual(r.calls_of('prl_disk_tool'),
                         [f'compact --hdd {r.home}/Parallels/Ubuntu 26.04 ARM64.pvm/harddisk1.hdd'])
        with open(os.path.join(r.out, 'p5-ubu-manifest.json')) as f:
            self.assertEqual([x['role'] for x in json.load(f)['runs']], ['main', 'fresh', 'fresh'])
        with open(os.path.join(r.out, 'p5-ubu-round.txt')) as f:
            text = f.read()
        self.assertIn('gdm-restore: 0', text)
        self.assertIn('left: 0', text)
        self.assertIn('keyring: login keyring locked: False', text)

    def test_a_signed_in_owner_keeps_gdm_as_it_is(self):
        r = Round(self)
        open(os.path.join(r.stub, 'session'), 'w').close()
        done = r.run('ubuntu-round.sh', 'p5-ubu', 'main', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stderr)
        calls = ' '.join(r.calls_of('prlctl'))
        self.assertNotIn('bash /home/parallels/skyqoe-tools/gdm-autologin.sh', calls)
        self.assertNotIn('bash /home/parallels/skyqoe-tools/gdm-restore.sh', calls)


class Steps(unittest.TestCase):
    def setUp(self):
        sys.path.insert(0, os.path.join(HERE, 'vm'))
        self.addCleanup(sys.path.remove, os.path.join(HERE, 'vm'))
        self.vm = importlib.import_module('vm_steps')

    def test_every_step_of_all(self):
        self.assertEqual([s.name for s in self.vm.steps('all', ROWS)], [
            'main', 'fresh-memory-mp4-30M', 'fresh-memory-4k', 'rep1', 'rep2', 'torrent', 'smoke', 'triggers',
            'profile'])
        [rows] = self.vm.steps('rows:drop60-hls+live-drop20', ROWS)
        self.assertEqual((rows.name, rows.only), ('rows', 'drop60-hls,live-drop20'))
        # Row names carry capitals: start-hls-8M, seeks-mp4-30M.
        [rows] = self.vm.steps('rows:start-hls-8M+seeks-mp4-30M', ROWS)
        self.assertEqual(rows.only, 'start-hls-8M,seeks-mp4-30M')
        # The same rows again in one round: more readings from one boot, each step's log its own.
        steps = self.vm.steps('rows:live-ts-start,rows:live-ts-start,rows:live-ts-start', ROWS)
        self.assertEqual([s.name for s in steps], ['rows', 'rows2', 'rows3'])
        with self.assertRaises(SystemExit):
            self.vm.steps('everything', ROWS)
        with self.assertRaises(SystemExit):
            self.vm.steps('rows:drop60 & del', ROWS)

    def test_the_steps_that_a_round_missed_can_be_named_alone(self):
        # The Windows VM's proof round of 2026-12-22 was stopped in the second step of a part: the ones it missed run
        # again by their names, without those that passed.
        mpv = self.vm.steps('mpv', ROWS)
        for s in mpv:
            self.assertEqual(self.vm.steps(s.name, ROWS), [s])
        missed = ','.join(s.name for s in mpv[5:])
        self.assertEqual(missed, 'mpv-outage,mpv-lists,mpv-films,mpv-system')
        self.assertEqual(self.vm.steps(missed, ROWS), mpv[5:])
        # Beside mpv, one of its steps is a repeat, numbered as any other.
        self.assertEqual([s.name for s in self.vm.steps('mpv,mpv-system', ROWS)][-2:], ['mpv-system', 'mpv-system2'])
        # A name that is none of them is refused, with those that are.
        for wrong in ('mpv-', 'mpv-system2', 'mpv-films_test.dart'):
            with self.assertRaises(SystemExit) as stop:
                self.vm.steps(wrong, ROWS)
            self.assertEqual(str(stop.exception), f'unknown step {wrong!r}: '
                             + ', '.join([s.name for s in mpv] + ['mpv-endurance', 'mpv-memory', 'mpv-hosts']))
        # The round runs those alone, and its manifest names them as mpv's own.
        r = Round(self)
        done = r.run('windows-round.sh', 'p5-win', missed)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.out, 'p5-win-manifest.json')) as f:
            runs = json.load(f)['runs']
        self.assertEqual([(x['role'], x['log']) for x in runs], [
            ('mpv', 'p5-win-mpv-outage.log'), ('mpv', 'p5-win-mpv-lists.log'), ('mpv', 'p5-win-mpv-films.log'),
            ('mpv', 'p5-win-mpv-system.log')])

    def test_the_mpv_steps_run_the_desktop_engines_tests_and_all_leaves_them_out(self):
        # The desktop engine's device tests (plan NP-04): in its package's example, against the round's own server.
        steps = self.vm.steps('mpv', ROWS)
        self.assertEqual([(s.name, s.dir, s.file, s.kind) for s in steps], [
            ('mpv-dev_mode', 'mpv', 'integration_test/dev_mode_test.dart', 'test'),
            ('mpv-window', 'mpv', 'integration_test/window_test.dart', 'test'),
            ('mpv-two_windows', 'mpv', 'integration_test/two_windows_test.dart', 'test'),
            ('mpv-rules', 'mpv', 'integration_test/rules_test.dart', 'test'),
            ('mpv-acceptance', 'mpv', 'integration_test/acceptance_test.dart', 'test'),
            ('mpv-outage', 'mpv', 'integration_test/outage_test.dart', 'test'),
            ('mpv-lists', 'mpv', 'integration_test/lists_test.dart', 'test'),
            ('mpv-films', 'mpv', 'integration_test/films_test.dart', 'test'),
            ('mpv-system', 'mpv-own', 'test/window/user32_window_test.dart test/osd_host/win32_keyboard_test.dart',
             'host')])
        # The long ones: only by their names.
        long = self.vm.steps('mpv-endurance,mpv-memory,mpv-hosts', ROWS)
        self.assertEqual([(s.name, s.dir, s.file, s.kind) for s in long], [
            ('mpv-endurance', 'mpv', 'integration_test/endurance_test.dart', 'test'),
            ('mpv-memory', 'mpv', 'integration_test/memory_test.dart', 'test'),
            ('mpv-hosts', 'mpv', 'integration_test/hosts_test.dart', 'test')])
        repo = os.path.join(HERE, '..', '..')
        for s in steps + long:
            for file in s.file.split():
                self.assertTrue(os.path.isfile(os.path.join(repo, *self.vm._DIRS[s.dir], file)), file)
            self.assertEqual(self.vm.steps(s.name, ROWS), [s])
        self.assertEqual([s.name for s in self.vm.steps('all', ROWS) if s.dir.startswith('mpv')], [])
        self.assertEqual(self.vm.served('mpv', ROWS), [])
        with self.assertRaises(SystemExit) as stop:
            self.vm.steps('mpv-windows', ROWS)
        self.assertEqual(str(stop.exception), "unknown step 'mpv-windows': mpv-dev_mode, mpv-window, mpv-two_windows, "
                                              'mpv-rules, mpv-acceptance, mpv-outage, mpv-lists, mpv-films, mpv-system, '
                                              'mpv-endurance, mpv-memory, mpv-hosts')
        defines = f'--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT={self.vm.PORT}'
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run(steps, p).split('\r\n')
        at = lines.index('echo mpv-window > %T%\\progress.txt')
        self.assertEqual(lines[at + 1:at + 4], [
            'cd /d %T%\\skystream\\packages\\sky_player_mpv\\example',
            f'call flutter test integration_test\\window_test.dart -d windows {defines} > %T%\\mpv-window.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\mpv-window.log'])
        self.assertIn('cd /d %T%\\skystream\\packages\\sky_player_mpv', lines)
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run(steps, u)
        self.assertIn('echo mpv-window > $T/progress.txt\ncd $T/skystream/packages/sky_player_mpv/example\n'
                      f'run mpv-window.log -t integration_test/window_test.dart {defines}\n', text)
        done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)

    def test_the_extensions_step_runs_the_js_pool_test_and_all_leaves_it_out(self):
        # The JS pool's device test (plan 2D-14): a step named alone, so all stays the player's set.
        [step] = self.vm.steps('extensions', ROWS)
        self.assertEqual(step, self.vm.Step('extensions', 'app', 'integration_test/extensions/js_pool_test.dart',
                                            'test', '', ''))
        self.assertNotIn('extensions', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual([s.name for s in self.vm.steps('main,extensions', ROWS)], ['main', 'extensions'])
        # Each guest runs it as it runs the player's steps, on the preview channel: flutter test on Windows, flutter
        # run on Ubuntu, its log ending with its EXIT.
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run([step], p).split('\r\n')
        self.assertIn('call flutter test integration_test\\extensions\\js_pool_test.dart -d windows '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      '--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm > %T%\\extensions.log 2>&1',
                      lines)
        self.assertIn('echo EXIT %ERRORLEVEL% >> %T%\\extensions.log', lines)
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        self.assertIn('run extensions.log -t integration_test/extensions/js_pool_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview ', self.vm.ubuntu_run([step], u))

    def test_the_cloudstream_step_runs_the_runtime_suite_on_the_macs_fixture_and_all_leaves_it_out(self):
        # The CloudStream runtime's device suite (plan 2F-12): a step named alone, as extensions is, its suite told
        # to run and where SkyStream's own test plugin is: the round's file server, on the Mac's Parallels address
        # (Ruling 2F-80).
        [step] = self.vm.steps('cloudstream', ROWS)
        self.assertEqual(step, self.vm.Step('cloudstream', 'app',
                                            'integration_test/cloudstream/cloudstream_runtime_test.dart', 'test', '', ''))
        self.assertNotIn('cloudstream', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual([s.name for s in self.vm.steps('main,extensions,cloudstream', ROWS)],
                         ['main', 'extensions', 'cloudstream'])
        # The fixture on the round's file server, HOST's port 8765.
        self.assertEqual((self.vm.HOST, self.vm.FIXTURE_ADDRESS),
                         ('10.211.55.2', 'http://10.211.55.2:8765/SkyStreamTest.cs3'))
        cs3 = '--dart-define=CS3_E2E=true --dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3'
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run(self.vm.steps('main,extensions,cloudstream', ROWS), p).split('\r\n')
        self.assertIn('call flutter test integration_test\\cloudstream\\cloudstream_runtime_test.dart -d windows '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      f'--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm {cs3} > '
                      '%T%\\cloudstream.log 2>&1', lines)
        self.assertIn('echo EXIT %ERRORLEVEL% >> %T%\\cloudstream.log', lines)
        # Only its own step gets the plugin's defines.
        self.assertEqual([x for x in lines if 'CS3_' in x and 'cloudstream_runtime_test.dart' not in x], [])
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run([step], u)
        self.assertIn('run cloudstream.log -t integration_test/cloudstream/cloudstream_runtime_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      f'--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm {cs3}\n', text)
        # An unknown step's message lists the known ones, this one among them.
        with self.assertRaises(SystemExit) as stop:
            self.vm.steps('cloud', ROWS)
        self.assertIn('extensions, cloudstream, catalog, coreloop, library, goldens, goldencheck, compat, downloads, apptests, '
                      'takeover, mpv, player-window, or rows:ROW+ROW', str(stop.exception))

    def test_the_rows_with_an_extension_are_told_where_the_scenario_server_has_it(self):
        # Plan NP-05: only the two rows that install the test extension, and only from the server that they run against.
        address = '--dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:18081/_fixture/SkyStreamTest.cs3'
        for rows, told in (('rows:proxy-doh-hls+engine-dns', True), ('rows:proxy-interceptor-hls', True),
                           ('rows:proxy-doh-hls+proxy-headers-hls', False), ('main', False)):
            [step] = self.vm.steps(rows, ROWS)
            self.assertEqual(address in self.vm.defines(step, ''), told, rows)
        # The Windows round has ports of its own (windows-round.sh), and its server is on those.
        with mock.patch.dict(os.environ, QOE_VM_PORTS='8767 18083 18084 18444'):
            vm = importlib.reload(self.vm)
        self.addCleanup(importlib.reload, self.vm)
        [step] = vm.steps('rows:engine-dns', ROWS)
        self.assertIn(address.replace('18081', '18083'), vm.defines(step, ''))

    def test_the_catalog_step_runs_the_catalogs_host_tests_with_no_device_and_all_leaves_it_out(self):
        # The catalogs' host tests (Ruling 2H-62): a step named alone, run in packages/sky_extensions with flutter
        # test and no device, on the guest's own file system, so the commit's renames and the sweeps meet NTFS and
        # ext4. It serves nothing and takes no defines.
        files = ('test/catalog/catalog_batch_test.dart test/catalog/sky_archive_test.dart '
                 'test/catalog/skystream_catalog_test.dart test/catalog/cloudstream_catalog_test.dart')
        [step] = self.vm.steps('catalog', ROWS)
        self.assertEqual(step, self.vm.Step('catalog', 'extensions', files, 'host', '', ''))
        self.assertNotIn('catalog', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual([s.name for s in self.vm.steps('extensions,catalog', ROWS)], ['extensions', 'catalog'])
        self.assertEqual(self.vm.served('extensions,catalog', ROWS), [])
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run([step], p).split('\r\n')
        at = lines.index('echo catalog > %T%\\progress.txt')
        self.assertEqual(lines[at + 1:at + 4], [
            'cd /d %T%\\skystream\\packages\\sky_extensions',
            'call flutter test test\\catalog\\catalog_batch_test.dart test\\catalog\\sky_archive_test.dart '
            'test\\catalog\\skystream_catalog_test.dart test\\catalog\\cloudstream_catalog_test.dart > '
            '%T%\\catalog.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\catalog.log'])
        self.assertEqual([x for x in lines if re.search(r'[^ ]\d>', x)], [])
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run([step], u)
        self.assertIn('echo catalog > $T/progress.txt\ncd $T/skystream/packages/sky_extensions\n'
                      f'flutter test {files} > $T/catalog.log 2>&1 < /dev/null; echo "EXIT $?" >> $T/catalog.log\n',
                      text)
        self.assertNotIn('run catalog.log', text, 'no device, so not under flutter run')
        done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)

    def test_the_apptests_step_runs_the_apps_host_tests_with_no_device_and_all_leaves_it_out(self):
        # The app's tests that need the guest's own system (plan 6E-5a): a step named alone, run in the app's folder with
        # flutter test and no device. It serves nothing, takes no defines, draws no goldens and clears nothing, since no
        # app runs.
        files = ('test/app/bootstrap/settings_folder_test.dart test/app/discord/discord_line_test.dart '
                 'test/app/discord/windows_pipe_real_test.dart')
        for file in files.split(' '):
            self.assertTrue(os.path.isfile(os.path.join(HERE, '..', '..', *file.split('/'))), file)
        [step] = self.vm.steps('apptests', ROWS)
        self.assertEqual(step, self.vm.Step('apptests', 'app', files, 'host', '', ''))
        self.assertNotIn('apptests', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual(self.vm.served('apptests', ROWS), [])
        self.assertEqual(self.vm.clears(self.vm.steps('coreloop,apptests', ROWS)), {0: None})
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run([step], p).split('\r\n')
        at = lines.index('echo apptests > %T%\\progress.txt')
        self.assertEqual(lines[at + 1:at + 4], [
            'cd /d %T%\\skystream',
            'call flutter test test\\app\\bootstrap\\settings_folder_test.dart '
            'test\\app\\discord\\discord_line_test.dart test\\app\\discord\\windows_pipe_real_test.dart '
            '> %T%\\apptests.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\apptests.log'])
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run([step], u)
        self.assertIn('echo apptests > $T/progress.txt\ncd $T/skystream\n'
                      f'flutter test {files} > $T/apptests.log 2>&1 < /dev/null; echo "EXIT $?" >> $T/apptests.log\n'
                      'echo done > $T/done.txt\n', text)
        self.assertNotIn('run apptests.log', text, 'no device, so not under flutter run')

    def test_the_downloads_step_tests_the_real_app_from_beside_it_on_a_fresh_install_and_all_leaves_it_out(self):
        # The real app's downloads (plan 5B, section 8): flutter test with no device builds the app, starts it and kills it.
        # So it is a host step that runs the app all the same: the identity is cleared before it, and before the next app
        # step, and what the app before it wrote is kept once.
        file = 'tool/library/desktop_round_test.dart'
        [step] = self.vm.steps('downloads', ROWS)
        self.assertEqual(step, self.vm.Step('downloads', 'app', file, 'host', '', ''))
        self.assertNotIn('downloads', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual(self.vm.served('downloads', ROWS), [])
        steps = self.vm.steps('smoke,downloads,library,apptests,smoke', ROWS)
        self.assertEqual(self.vm.clears(steps), {1: '1-smoke', 2: '2-downloads'})
        self.assertEqual(self.vm.clears(self.vm.steps('downloads,apptests,smoke', ROWS)), {0: None, 2: '1-downloads'})
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c', 'HOME': 'C:\\h'}
        lines = self.vm.windows_run([step], p).split('\r\n')
        at = lines.index('cd /d %T%\\skystream', lines.index('echo downloads > %T%\\progress.txt'))
        self.assertEqual(lines[at + 1:at + 3], [
            'call flutter test tool\\library\\desktop_round_test.dart > %T%\\downloads.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\downloads.log'])
        self.assertIn('(echo before downloads: gone>> %T%\\clears.txt)', '\n'.join(lines[:at]))
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run([step], u)
        self.assertIn('cd $T/skystream\n'
                      f'flutter test {file} > $T/downloads.log 2>&1 < /dev/null; echo "EXIT $?" >> $T/downloads.log\n', text)
        self.assertNotIn('run downloads.log', text, 'the test starts the app itself, so not under flutter run')
        done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)

    def test_the_takeover_step_starts_the_app_over_released_files_on_a_fresh_install_and_all_leaves_it_out(self):
        # What version 2 left on the guest's system, taken over (plan 7E-1): the importer's own test over the released
        # files, with no device, then the app itself over the newest's. Both read the files in the test copy, so nothing
        # is served; the app is told where. It needs a fresh install and leaves one with version 2's files in it, so the
        # folder is cleared before it and before the next app step, as with the core loop.
        root = os.path.join(HERE, '..', '..')
        for path in ('packages/sky_data/test/import/released_test.dart',
                     'integration_test/import/released_install_test.dart',
                     'packages/sky_data/test/import/released/v2.9.0/support/settings_box.hive',
                     'packages/sky_data/test/import/released/v2.9.0/prefs.json'):
            self.assertTrue(os.path.isfile(os.path.join(root, *path.split('/'))), path)
        steps = self.vm.steps('takeover', ROWS)
        self.assertEqual(steps, [
            self.vm.Step('takeover-files', 'data', 'test/import/released_test.dart', 'host', '', ''),
            self.vm.Step('takeover', 'app', 'integration_test/import/released_install_test.dart', 'test', '', '')])
        self.assertFalse({'takeover', 'takeover-files'} & {s.name for s in self.vm.steps('all', ROWS)})
        self.assertEqual(self.vm.served('takeover', ROWS), [])
        self.assertEqual(self.vm.clears(steps), {1: None})
        self.assertEqual(self.vm.clears(self.vm.steps('smoke,takeover,smoke', ROWS)), {2: '1-smoke', 3: '3-takeover'})
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c', 'HOME': 'C:\\h'}
        lines = self.vm.windows_run(steps, p).split('\r\n')
        at = lines.index('echo takeover-files > %T%\\progress.txt')
        self.assertEqual(lines[at + 1:at + 4], [
            'cd /d %T%\\skystream\\packages\\sky_data',
            'call flutter test test\\import\\released_test.dart > %T%\\takeover-files.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\takeover-files.log'])
        [line] = [x for x in lines if 'released_install_test.dart' in x]
        self.assertTrue(line.startswith('call flutter test integration_test\\import\\released_install_test.dart -d windows '
                                        '--dart-define=SKYSTREAM_CHANNEL=preview '), line)
        self.assertTrue(line.endswith(' --dart-define=RELEASED_FILES=%T%\\skystream\\packages\\sky_data\\test\\import\\'
                                      'released > %T%\\takeover.log 2>&1'), line)
        text = self.vm.ubuntu_run(steps, UBU)
        self.assertIn('cd $T/skystream/packages/sky_data\n'
                      'flutter test test/import/released_test.dart > $T/takeover-files.log 2>&1 < /dev/null; ', text)
        self.assertIn('run takeover.log -t integration_test/import/released_install_test.dart ', text)
        self.assertIn(' --dart-define=RELEASED_FILES=$T/skystream/packages/sky_data/test/import/released\n', text)
        self.assertEqual(subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True).returncode, 0)
        # Only the app's own step is told where they are.
        self.assertEqual([x for x in lines + text.split('\n')
                          if 'RELEASED_FILES' in x and 'released_install_test.dart' not in x], [])

    # Without the fetched set, as a round finds no build/compat/fetched.json (Task 2K-16): the case with it is
    # test_the_coreloop_step_serves_the_set_and_defines_its_address_only_when_the_fetched_set_is_there.
    @mock.patch.dict(os.environ, {'QOE_COMPAT_SET': ''})
    def test_the_coreloop_step_runs_the_suite_with_the_fixture_served_and_its_address_defined_and_all_leaves_it_out(self):
        # The core loop's device test (plan 2J-10): a step named alone, as extensions is, so all stays the player's set.
        # Its CloudStream cases install SkyStream's own test plugin from the round's file server, on the Mac's Parallels
        # address (Ruling 2F-80): the round serves the fixture, and the suite is told where, with no CS3_E2E, which the
        # runtime suite alone reads.
        [step] = self.vm.steps('coreloop', ROWS)
        self.assertEqual(step, self.vm.Step('coreloop', 'app', 'integration_test/core_loop/core_loop_test.dart', 'test',
                                            '', ''))
        self.assertNotIn('coreloop', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual([s.name for s in self.vm.steps('coreloop,catalog', ROWS)], ['coreloop', 'catalog'])
        self.assertEqual(self.vm.served('coreloop', ROWS), [FIXTURE])
        self.assertEqual(self.vm.served('cloudstream,coreloop,catalog', ROWS), [FIXTURE])
        cs3 = '--dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3'
        # The identity's home and company too: the run clears its support folder before the core loop.
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'HOME': 'C:\\h', 'COMPANY': 'c'}
        lines = self.vm.windows_run(self.vm.steps('main,coreloop,catalog', ROWS), p).split('\r\n')
        self.assertIn('call flutter drive -d windows --driver test_driver\\integration_test.dart '
                      '--target integration_test\\core_loop\\core_loop_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      f'--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm {cs3} > %T%\\coreloop.log 2>&1',
                      lines)
        self.assertIn('echo EXIT %ERRORLEVEL% >> %T%\\coreloop.log', lines)
        # Only its own step is told where the fixture is.
        self.assertEqual([x for x in lines if 'CS3_' in x and 'core_loop_test.dart' not in x], [])
        self.assertFalse(any('CS3_E2E' in x for x in lines))
        u = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run([step], u)
        self.assertIn('run coreloop.log -t integration_test/core_loop/core_loop_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      f'--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm {cs3}\n', text)
        # A round of it serves the fixture beside the guest's files, from where the tree keeps it.
        r = Round(self)
        r.add_fixture()
        done = r.run('windows-round.sh', 'p2j-win', 'coreloop')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn('SkyStreamTest.cs3', r.served())
        with open(os.path.join(r.out, 'p2j-win-manifest.json')) as f:
            self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']], [('coreloop', 'p2j-win-coreloop.log')])

    def test_the_library_step_runs_the_suite_on_a_cleared_app_with_nothing_served_and_all_leaves_it_out(self):
        # Library's device test (plan 5A-11): a step named alone, as coreloop is. It brings the app's own binding along, for
        # the film has a window of its own, so Windows drives it; it needs an app without a library and takes its own off
        # again, so the run clears before it and not after; and it refuses every connection that leaves the guest.
        library = 'integration_test/library/library_core_test.dart'
        [step] = self.vm.steps('library', ROWS)
        self.assertEqual(step, self.vm.Step('library', 'app', library, 'test', '', ''))
        self.assertNotIn('library', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual(self.vm.served('library', ROWS), [])
        self.assertTrue(os.path.isfile(os.path.join(HERE, '..', '..', library)))
        defines = ('--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true --dart-define=QOE_HOST=10.211.55.2 '
                   '--dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                   '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                   '--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm')
        self.assertIn('call flutter drive -d windows --driver test_driver\\integration_test.dart '
                      f'--target integration_test\\library\\library_core_test.dart {defines} > %T%\\library.log 2>&1',
                      self.vm.windows_run([step], WIN).split('\r\n'))
        self.assertIn(f'run library.log -t {library} {defines}\n', self.vm.ubuntu_run([step], UBU))
        for spec, want in (('library', {0: None}), ('smoke,library,smoke', {1: '1-smoke'}),
                           ('coreloop,library,smoke', {0: None, 1: '1-coreloop'}),
                           ('library,coreloop,smoke', {0: None, 1: '1-library', 2: '2-coreloop'})):
            self.assertEqual(self.vm.clears(self.vm.steps(spec, ROWS)), want, spec)

    def test_the_coreloop_step_serves_the_set_and_defines_its_address_only_when_the_fetched_set_is_there(self):
        # The core loop's seventh case plays the fetched set's real title (plan 2K, Task 2K-16; Ruling 2K-21). The round
        # serves build/compat for a coreloop step, after the fixture, and tells the core loop where it is, the compat
        # step's address, only when QOE_COMPAT_SET=1, which vm_lib.sh's vm_compat_set exports when the tree holds
        # build/compat/fetched.json. Without it the core loop runs as before, and prints its real skip. Both are keyed
        # on the step's file, never its name (Ruling 2K-42, m6), so a repeated coreloop serves and defines the set for
        # both, and the compat step serves the set whatever QOE_COMPAT_SET says.
        app = ('--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true --dart-define=QOE_HOST=10.211.55.2 '
               '--dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
               '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true --dart-define=QOE_TLS_PORT=18443 '
               '--dart-define=QOE_TLS_TRUST=vm')
        cs3 = '--dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3'
        compat = '--dart-define=COMPAT_SET=http://10.211.55.2:8765/compat'
        steps = self.vm.steps('main,coreloop,catalog,coreloop', ROWS)
        self.assertEqual([s.name for s in steps], ['main', 'coreloop', 'catalog', 'coreloop2'])

        def check(served, defines):
            """served('coreloop') and the CLI's, as the round asks; and each core loop's line, the define last."""
            self.assertEqual(self.vm.served('coreloop'), served)
            self.assertEqual(self.vm.served('coreloop,coreloop'), served)
            self.assertEqual(self.vm.served('cloudstream,coreloop,compat'), [FIXTURE, FETCHED])
            cli = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'served',
                                  'coreloop'], env={**os.environ, **ROWS}, capture_output=True, text=True)
            self.assertEqual((cli.returncode, cli.stdout), (0, ''.join(f'{f}\n' for f in served)), cli.stderr)
            win = self.vm.windows_run(steps, WIN).split('\r\n')
            ubu = self.vm.ubuntu_run(steps, UBU).split('\n')
            for n in ('coreloop', 'coreloop2'):
                self.assertIn('call flutter drive -d windows --driver test_driver\\integration_test.dart '
                              f'--target integration_test\\core_loop\\core_loop_test.dart {app} '
                              f'{defines} > %T%\\{n}.log 2>&1', win, n)
                self.assertIn(f'run {n}.log -t integration_test/core_loop/core_loop_test.dart {app} {defines}', ubu, n)
            return [x for x in win + ubu if 'COMPAT_SET' in x]

        with mock.patch.dict(os.environ, {'QOE_COMPAT_SET': '1'}):
            told = check([FIXTURE, FETCHED], f'{cs3} {compat}')
            self.assertEqual(len(told), 4, 'both core loops, on each guest')
            self.assertTrue(all('core_loop_test.dart' in x for x in told), 'no other step')
        # Without the set: QOE_COMPAT_SET empty, and unset, as vm_compat_set leaves it.
        for unset in (False, True):
            with mock.patch.dict(os.environ, {'QOE_COMPAT_SET': ''}):
                if unset:
                    del os.environ['QOE_COMPAT_SET']
                self.assertEqual(check([FIXTURE], cs3), [], f'no COMPAT_SET on any line, unset={unset}')

    def test_the_compat_step_runs_the_suite_with_the_fixture_and_the_set_served_and_its_defines_and_all_leaves_it_out(
            self):
        # The compatibility suite's device run (plan 2K, Task 2K-8; Ruling 2K-21): a step named alone, as coreloop is,
        # so all stays the player's set. The round serves SkyStream's own test fixture and the fetched set,
        # build/compat, and the suite is told to run and where both are: the round's file server, on the Mac's
        # Parallels address. Its container is its own, over a temporary support folder, so it clears nothing itself:
        # after a coreloop step it is the app step the run's clear comes before, as any other.
        [step] = self.vm.steps('compat', ROWS)
        self.assertEqual(step, self.vm.Step('compat', 'app', 'integration_test/compat/compat_test.dart', 'test', '',
                                            ''))
        self.assertEqual(self.vm.COMPAT, 'integration_test/compat/compat_test.dart')
        self.assertNotIn('compat', [s.name for s in self.vm.steps('all', ROWS)])
        self.assertEqual([s.name for s in self.vm.steps('coreloop,catalog,compat', ROWS)],
                         ['coreloop', 'catalog', 'compat'])
        self.assertEqual(self.vm.served('compat', ROWS), [FIXTURE, FETCHED])
        # The fixture once, with the other steps' that serve it.
        self.assertEqual(self.vm.served('cloudstream,compat,coreloop', ROWS), [FIXTURE, FETCHED])
        cli = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'served',
                              'main,compat'], env={**os.environ, **ROWS}, capture_output=True, text=True)
        self.assertEqual((cli.returncode, cli.stdout), (0, f'{FIXTURE}\n{FETCHED}\n'), cli.stderr)
        # The app step's defines, then the suite's: it runs, and where the fixture and the set are.
        app = ('--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true --dart-define=QOE_HOST=10.211.55.2 '
               '--dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
               '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true --dart-define=QOE_TLS_PORT=18443 '
               '--dart-define=QOE_TLS_TRUST=vm')
        compat = ('--dart-define=COMPAT_E2E=true '
                  '--dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3 '
                  '--dart-define=COMPAT_SET=http://10.211.55.2:8765/compat')
        steps = self.vm.steps('main,compat,catalog', ROWS)
        lines = self.vm.windows_run(steps, WIN).split('\r\n')
        at = lines.index('echo compat > %T%\\progress.txt')
        self.assertEqual(lines[at + 1:at + 4], [
            'cd /d %T%\\skystream',
            f'call flutter test integration_test\\compat\\compat_test.dart -d windows {app} {compat} > '
            '%T%\\compat.log 2>&1',
            'echo EXIT %ERRORLEVEL% >> %T%\\compat.log'])
        text = self.vm.ubuntu_run(steps, UBU)
        self.assertIn('echo compat > $T/progress.txt\ncd $T/skystream\n'
                      f'run compat.log -t integration_test/compat/compat_test.dart {app} {compat}\n', text)
        self.assertEqual(subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True).returncode, 0)
        # Only its own step is told to run or where the set is; and no step CS3_E2E, which the runtime suite reads.
        for os_name, every in (('windows', lines), ('ubuntu', text.split('\n'))):
            self.assertEqual([x for x in every if 'COMPAT_' in x and 'compat_test.dart' not in x], [], os_name)
            self.assertFalse(any('CS3_E2E' in x for x in every), os_name)
        # It clears nothing itself.
        for spec in ('compat', 'main,compat', 'catalog,compat,smoke'):
            self.assertEqual(self.vm.clears(self.vm.steps(spec, ROWS)), {}, spec)
        self.assertEqual(self.vm.clears(self.vm.steps('coreloop,catalog,compat', ROWS)), {0: None, 2: '1-coreloop'})
        # An unknown step's message names it.
        with self.assertRaises(SystemExit) as stop:
            self.vm.steps('compatibility', ROWS)
        self.assertIn('goldencheck, compat, downloads, apptests, takeover, mpv, player-window, or rows:ROW+ROW', str(stop.exception))

    def test_a_compat_round_serves_the_set_under_compat_and_drops_it_after(self):
        # The round's file server serves build/compat whole, as compat/, beside the fixture and the guest's files, so
        # the suite reads its compat/fetched.json and the files that names. The served copy goes with
        # the round's serve folder, and the tree's own set stays as it was. A set naming no compat step serves no set.
        for script, stdin, guest, ports in (('windows-round.sh', '', 'qoe-run.cmd', '8767/18083/18084/18444'),
                                            ('ubuntu-round.sh', SECRET + '\n', 'run.sh', '8765/18081/18082/18443')):
            r = Round(self)
            r.add_fixture()
            r.add_set()
            done = r.run(script, 'p2k', 'compat', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            served = r.served_files()
            self.assertEqual({f for f in served if f.startswith('compat')}, {f'compat/{n}' for n in FETCHED_FILES},
                             script)
            self.assertIn('SkyStreamTest.cs3', served, script)
            self.assertIn(guest, served, script)
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2k-serve')), script)
            self.assertEqual(sorted(os.listdir(os.path.join(r.root, FETCHED))), sorted(FETCHED_FILES), script)
            for name, text in FETCHED_FILES.items():
                with open(os.path.join(r.root, FETCHED, name)) as f:
                    self.assertEqual(f.read(), text, (script, name))
            with open(os.path.join(r.out, 'p2k-manifest.json')) as f:
                self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']], [('compat', 'p2k-compat.log')],
                                 script)
            with open(os.path.join(r.out, 'p2k-round.txt')) as f:
                self.assertIn(f'listening on {ports}: 0', f.read(), script)
            done = r.run(script, 'p2k', 'cloudstream', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            self.assertIn('SkyStreamTest.cs3', r.served_files(), script)
            self.assertFalse(any(f.startswith('compat') for f in r.served_files()), script)

    def test_a_compat_round_without_a_fetched_set_starts_nothing_naming_the_fetch_tool(self):
        # The suite reads the set's fetched.json, which a fetch writes last: a tree with no build/compat, or one a fetch
        # left in part, without its fetched.json, starts no compat round, and the round says how to fetch the set.
        # Nothing is started, served or left behind. The refusal is the compat step's alone: without it, a round starts
        # as before.
        for script, stdin in (('windows-round.sh', ''), ('ubuntu-round.sh', SECRET + '\n')):
            for shape in ('no set', 'a set in part'):
                r = Round(self)
                r.add_fixture()
                if shape == 'a set in part':
                    r.add_set('fetched.json')
                done = r.run(script, 'p2k', 'main,compat', stdin=stdin)
                self.assertEqual(done.returncode, 1, (script, shape, done.stdout + done.stderr))
                self.assertIn('build/compat/fetched.json', done.stderr, (script, shape))
                self.assertIn('dart run tool/compat/fetch.dart fetch', done.stderr, (script, shape))
                self.assertEqual((r.calls_of('prlctl'), r.calls_of('server')), ([], []), (script, shape))
                self.assertFalse(os.path.exists(os.path.join(r.out, 'p2k-serve')), (script, shape))
            done = r.run(script, 'p2k', 'main,cloudstream', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_a_coreloop_round_serves_the_set_under_compat_when_fetched_json_is_there_and_runs_without_it_otherwise(self):
        # vm_lib.sh's vm_compat_set, which each round calls before it asks the steps (plan 2K, Task 2K-16; Ruling
        # 2K-21): with build/compat/fetched.json in the tree, a coreloop round serves the set whole, as compat/, beside
        # the fixture, and its guest's run tells the core loop where the set is. Without it the round serves the
        # fixture alone, and its run passes no COMPAT_SET, so the core loop prints its real skip, and the round runs
        # all the same: a QOE_COMPAT_SET=1 left in the round's environment is unset, and the refusal of a set with no
        # fetched.json stays the compat step's alone. The round without it holds a set in part, as a fetch that
        # stopped short leaves one, its folder there but no fetched.json, which a check of the folder alone would take
        # for a set, and whose refusal would stop the round (Ruling 2K-56, M1).
        part = sorted(n for n in FETCHED_FILES if n != 'fetched.json')
        for script, stdin, guest, with_set, env in (('windows-round.sh', '', 'qoe-run.cmd', True, {}),
                                                    ('windows-round.sh', '', 'qoe-run.cmd', False,
                                                     {'QOE_COMPAT_SET': '1'}),
                                                    ('ubuntu-round.sh', SECRET + '\n', 'run.sh', True, {})):
            case = (script, 'with the set' if with_set else 'with a set in part')
            r = Round(self)
            r.add_fixture()
            if with_set:
                r.add_set()
            else:
                r.add_set('fetched.json')
            done = r.run(script, 'p2k', 'coreloop', stdin=stdin, **env)
            self.assertEqual(done.returncode, 0, (case, done.stdout + done.stderr))
            served = r.served_files()
            self.assertIn('SkyStreamTest.cs3', served, case)
            self.assertIn(guest, served, case)
            run = r.served_run()
            [line] = [x for x in run if 'core_loop_test.dart' in x]
            if with_set:
                self.assertEqual({f for f in served if f.startswith('compat')}, {f'compat/{n}' for n in FETCHED_FILES},
                                 case)
                files = '8767' if script == 'windows-round.sh' else '8765'
                self.assertIn(f'--dart-define=COMPAT_SET=http://10.211.55.2:{files}/compat', line, case)
                self.assertEqual(sorted(os.listdir(os.path.join(r.root, FETCHED))), sorted(FETCHED_FILES), case)
            else:
                self.assertFalse(any(f.startswith('compat') for f in served), case)
                self.assertFalse(any('COMPAT_SET' in x for x in run), case)
                self.assertEqual(sorted(os.listdir(os.path.join(r.root, FETCHED))), part, case)
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2k-serve')), case)
            with open(os.path.join(r.out, 'p2k-manifest.json')) as f:
                self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']],
                                 [('coreloop', 'p2k-coreloop.log')], case)

    def test_the_run_clears_the_identity_before_the_core_loop_and_the_next_app_step_after_it_and_no_other(self):
        # Ruling 2I-52 (2): a round's steps share one identity. The core loop needs a fresh install by its own contract,
        # and cleans nothing up: on the Windows round of 2026-11-21 it left SkyStream's template installed, serving its
        # own WAV's address, and the smoke's recipe found it and played that dead address. So each script clears the
        # identity's support folder before every coreloop step and before the first app step after one, keeping the
        # diagnostics there first, under the round's folder by the last app step that wrote them, as POSITION-STEP:
        # its 1-based place among SET's steps, each step that all, fresh, repeats or mpv expands to counted (Ruling
        # 2K-21, M5). Windows deletes the folder once more after a wait if it is still there (Ruling 2K-42, m1). Then
        # each records whether the folder went, in the round's clears.txt (Ruling 2K-21, M1). A host step runs no app,
        # and mpv's tests run their example's own, so neither clears nor counts as the next app step.
        cases = {
            'extensions,catalog,coreloop,smoke,rows:start-hls-8M': {'coreloop': '1-extensions', 'smoke': '3-coreloop'},
            'coreloop,smoke': {'coreloop': None, 'smoke': '1-coreloop'},
            'smoke,coreloop': {'coreloop': '1-smoke'},
            'coreloop,catalog,mpv,smoke': {'coreloop': None, 'smoke': '1-coreloop'},
        }
        scripts = (
            ('windows', lambda s: self.vm.windows_run(s, WIN).split('\r\n'), r'echo (\S+) > %T%\\progress\.txt',
             f'rmdir /s /q "{WIN_SUPPORT}"', f'move "{WIN_SUPPORT}\\diagnostics" ',
             lambda k: f'move "{WIN_SUPPORT}\\diagnostics" "%T%\\diag\\{k}" > nul',
             lambda n: [WIN_RETRY, win_record(n)]),
            ('ubuntu', lambda s: self.vm.ubuntu_run(s, UBU).split('\n'), r'echo (\S+) > \$T/progress\.txt',
             f'rm -rf "{UBU_SUPPORT}"', f'mv "{UBU_SUPPORT}/diagnostics" ',
             lambda k: f'mv "{UBU_SUPPORT}/diagnostics" "$T/diag/{k}"', lambda n: [ubu_record(n)]),
        )
        for spec, want in cases.items():
            steps = self.vm.steps(spec, ROWS)
            for os_name, lines_of, progress, clear, moves, keep, after in scripts:
                blocks = step_blocks(lines_of(steps), progress)
                self.assertEqual(list(blocks), [s.name for s in steps], (spec, os_name))
                cleared = [n for n, block in blocks.items() if any(clear in line for line in block)]
                self.assertEqual(cleared, list(want), (spec, os_name))
                # Only a clear writes to clears.txt.
                recorded = [n for n, block in blocks.items() if any('clears.txt' in line for line in block)]
                self.assertEqual(recorded, list(want), (spec, os_name))
                for n, kept in want.items():
                    block = blocks[n]
                    at_clear = next(i for i, line in enumerate(block) if clear in line)
                    # Windows' retry, then whether the folder went, recorded at once by the step it came before.
                    self.assertEqual(block[at_clear + 1:at_clear + 1 + len(after(n))], after(n), (spec, os_name, n))
                    keeps = [i for i, line in enumerate(block) if moves in line]
                    if kept is None:
                        self.assertEqual(keeps, [], (spec, os_name, n))
                    else:
                        [at] = keeps
                        self.assertIn(keep(kept), block[at], (spec, os_name, n))
                        # Kept before the clear, which would take it along.
                        self.assertLess(at, at_clear, (spec, os_name, n))
            done = subprocess.run(['bash', '-n'], input=self.vm.ubuntu_run(steps, UBU), capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stderr)
        # Neither the built app nor the run's XDG cache goes.
        for spec in cases:
            steps = self.vm.steps(spec, ROWS)
            self.assertFalse(any('build' in line and ('rmdir' in line or 'rm -rf' in line)
                                 for line in self.vm.windows_run(steps, WIN).split('\r\n')
                                 + self.vm.ubuntu_run(steps, UBU).split('\n')), spec)
            self.assertNotIn('rm -rf "$T/cache', self.vm.ubuntu_run(steps, UBU))

    def test_a_cleared_steps_diagnostics_are_kept_and_the_round_fetches_them_beside_the_final_ones(self):
        # Ruling 2I-52 (2): what a clear would take along of the app's diagnostics is kept under the round's folder, by
        # the last app step that wrote it, as POSITION-STEP (Ruling 2K-21, M5), and fetched with the final ones as
        # NAME-POSITION-STEP-diag-FILE. The round reads the run's clears.txt too, before the round's folder goes.
        self.assertEqual(self.vm.kept(self.vm.steps('extensions,catalog,coreloop,smoke,rows:start-hls-8M', ROWS)),
                         ['1-extensions', '3-coreloop'])
        self.assertEqual(self.vm.kept(self.vm.steps('coreloop,smoke', ROWS)), ['1-coreloop'])
        self.assertEqual(self.vm.kept(self.vm.steps('smoke,coreloop', ROWS)), ['1-smoke'])
        self.assertEqual(self.vm.kept(self.vm.steps('main,smoke', ROWS)), [])
        cli = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'kept',
                              'smoke,coreloop,rows:start-hls-8M'], env={**os.environ, **ROWS}, capture_output=True,
                             text=True)
        self.assertEqual((cli.returncode, cli.stdout), (0, '1-smoke\n2-coreloop\n'), cli.stderr)
        W, T = 'C:\\Users\\akash', '/home/parallels/skyqoe'
        for script, stdin, read, clears in (
                ('windows-round.sh', '', f'type {W}\\skyqoe\\diag\\1-coreloop\\', f'type {W}\\skyqoe\\clears.txt'),
                ('ubuntu-round.sh', SECRET + '\n', f'cat {T}/diag/1-coreloop/', f'cat {T}/clears.txt')):
            r = Round(self)
            r.add_fixture()
            done = r.run(script, 'p2i', 'coreloop,smoke', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            calls = r.calls_of('prlctl')
            # Where the round's folder goes: Windows' cleanup script's run (not its download), Ubuntu's rm.
            gone = f'--current-user cmd /c {W}\\qoe-cleanup.cmd' if script == 'windows-round.sh' else f'rm -rf {T} '
            final = 'diagnostics\\app.log' if script == 'windows-round.sh' else 'diagnostics/app.log'
            kept_at, final_at, clears_at, gone_at = positions(calls, read + 'app.log', final, clears, gone)
            # Fetched before the round's folder goes, beside the final ones.
            self.assertLess(kept_at, gone_at, script)
            self.assertLess(final_at, gone_at, script)
            self.assertLess(clears_at, gone_at, script)
            self.assertTrue(os.path.getsize(os.path.join(r.out, 'p2i-1-coreloop-diag-app.log')), script)
            self.assertTrue(os.path.exists(os.path.join(r.out, 'p2i-diag-app.log')), script)
            # A file the step never wrote is no file.
            self.assertFalse(os.path.exists(os.path.join(r.out, 'p2i-1-coreloop-diag-crashes.jsonl')), script)
            self.assertFalse(any(name.startswith('p2i-coreloop-diag-') for name in os.listdir(r.out)), script)

    def test_each_clear_records_whether_the_folder_went_and_the_round_says_a_folder_left(self):
        # Ruling 2I-53, M1 (Ruling 2K-21; Review Focus 5): a clear that failed said nothing. A file held open survives
        # Windows' rmdir, and CloudStream's sidecar java.exe is a child of the app, not the exe the clear stops. So
        # after each clear the run appends "before STEP: gone" or "before STEP: left" to clears.txt in the round's
        # folder, and runs on, as it would have. The round says each line, a left one as "the clear before STEP left
        # its folder".
        steps = self.vm.steps('coreloop,smoke', ROWS)
        win = step_blocks(self.vm.windows_run(steps, WIN).split('\r\n'), r'echo (\S+) > %T%\\progress\.txt')
        ubu = step_blocks(self.vm.ubuntu_run(steps, UBU).split('\n'), r'echo (\S+) > \$T/progress\.txt')
        for n in ('coreloop', 'smoke'):
            at = win[n].index(f'if exist "{WIN_SUPPORT}" rmdir /s /q "{WIN_SUPPORT}"')
            # Windows' one retry first (Ruling 2K-42, m1), then the record.
            self.assertEqual(win[n][at + 1:at + 4], [WIN_RETRY, win_record(n), 'cd /d %T%\\skystream'], n)
            # Nothing in the clear ends the run.
            self.assertFalse(any(re.search(r'(?i)\b(exit|goto)\b', x) for x in win[n][:at + 3]), n)
            at = ubu[n].index(f'rm -rf "{UBU_SUPPORT}"')
            self.assertEqual(ubu[n][at + 1:at + 3], [ubu_record(n), 'cd $T/skystream'], n)
            self.assertFalse(any(re.search(r'\b(exit|return)\b', x) for x in ubu[n][:at + 2]), n)
        # Run here, Ubuntu's clear records what came of it: a folder that went, gone; one that stayed, left, with an rm
        # that removes nothing standing in for a delete a held file defeats. Either way the diagnostics were kept first,
        # and the lines after it run.
        clear = ubu['smoke'][1:ubu['smoke'].index('cd $T/skystream')]
        for held, said in ((False, 'gone'), (True, 'left')):
            with tempfile.TemporaryDirectory() as d:
                support = os.path.join(d, 'xdg', 'dev.akash.skystream.cs3mvp')
                os.makedirs(os.path.join(support, 'diagnostics'))
                for path in ('diagnostics/app.log', 'app.db'):
                    with open(os.path.join(support, path), 'w') as f:
                        f.write(path)
                env = dict(os.environ)
                if held:
                    stub = os.path.join(d, 'bin')
                    os.makedirs(stub)
                    with open(os.path.join(stub, 'rm'), 'w') as f:
                        f.write('#!/bin/bash\necho "rm: cannot remove $2: Device or resource busy" >&2\nexit 1\n')
                    os.chmod(os.path.join(stub, 'rm'), 0o755)
                    env['PATH'] = stub + os.pathsep + env['PATH']
                done = subprocess.run(['bash', '-c', '\n'.join([f'T={d}', *clear, 'echo ran on'])], env=env,
                                      capture_output=True, text=True)
                self.assertEqual(done.stdout, 'ran on\n', (said, done.stderr))
                with open(os.path.join(d, 'clears.txt')) as f:
                    self.assertEqual(f.read(), f'before smoke: {said}\n')
                self.assertEqual(os.path.exists(support), held, said)
                with open(os.path.join(d, 'diag', '1-coreloop', 'app.log')) as f:
                    self.assertEqual(f.read(), 'diagnostics/app.log', said)
        # Each round says each line, read once after the run and before the round's folder goes; Windows' lines end
        # CRLF. A folder left fails nothing by itself: the steps' logs come back as always.
        W, T = 'C:\\Users\\akash', '/home/parallels/skyqoe'
        for script, stdin, eol, read, gone in (
                ('windows-round.sh', '', '\r\n', f'type {W}\\skyqoe\\clears.txt',
                 f'--current-user cmd /c {W}\\qoe-cleanup.cmd'),
                ('ubuntu-round.sh', SECRET + '\n', '\n', f'cat {T}/clears.txt', f'rm -rf {T} ')):
            r = Round(self)
            r.add_fixture()
            with open(os.path.join(r.stub, 'clears.txt'), 'w', newline='') as f:
                f.write(f'before coreloop: gone{eol}before smoke: left{eol}')
            done = r.run(script, 'p2k', 'coreloop,smoke', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            with open(os.path.join(r.out, 'p2k-round.txt')) as f:
                said = [line.split(' ', 1)[-1] for line in f.read().splitlines()]
            self.assertEqual([x for x in said if x.startswith(('clear ', 'the clear '))],
                             ['clear before coreloop: gone', 'the clear before smoke left its folder'], script)
            calls = r.calls_of('prlctl')
            self.assertEqual(sum(1 for c in calls if c.endswith(read)), 1, script)
            [read_at, gone_at] = positions(calls, read, gone)
            self.assertLess(max(i for i, c in enumerate(calls) if 'done.txt' in c), read_at, script)
            self.assertLess(read_at, gone_at, script)
            with open(os.path.join(r.out, 'p2k-manifest.json')) as f:
                self.assertEqual([x['role'] for x in json.load(f)['runs']], ['coreloop', 'smoke'], script)

    def test_every_run_line_a_delete_move_or_kill_word_selects_comments_aside_is_one_expected_in_full(self):
        # Ruling 2I-53, M2 (Rulings 2K-21; 2K-42, m3): the clear's tests pinned that the expected delete line was there,
        # not that it was the only one: an extra rm -rf, a dropped taskkill and an unquoted if exist all passed. Then a
        # list of a few words missed cmd's rd and erase, rm -r and rm -fr, and the run's own rm -f and kill lines. Here
        # every line of a run but a comment that holds one of these words (cmd's rmdir, rd, del, erase, move and ren,
        # taskkill and tskill, pkill and kill, rm and mv, PowerShell's Remove-Item and Stop-Process) is one this test
        # expects, in full and in order, in the clear's four cases.
        words = re.compile(r'\b(rmdir|rd|del|erase|move|ren|taskkill|tskill|pkill|kill)\b|\brm\s|\bmv\s|Remove-Item'
                           r'|Stop-Process')
        comment = re.compile(r'\s*(rem\b|#)', re.IGNORECASE)
        S, U = WIN_SUPPORT, UBU_SUPPORT
        win_head = ['if exist %T%\\done.txt del %T%\\done.txt']
        kill = 'taskkill /F /IM skystream_qoetest.exe > nul 2>&1'
        rmdir = f'if exist "{S}" rmdir /s /q "{S}"'
        retry = f'if exist "{S}" (ping -n 11 127.0.0.1 > nul & rmdir /s /q "{S}")'

        def move(k):
            return f'if exist "{S}\\diagnostics" move "{S}\\diagnostics" "%T%\\diag\\{k}" > nul'

        ubu_head = ['rm -f $T/done.txt',
                    '  until grep -q -E \'All tests passed|Some tests failed\' "$T/$log" || '
                    '! kill -0 $pid 2> /dev/null ||',
                    '  kill $pid 2> /dev/null',
                    '  pkill -f "$T/skystream/build/linux/" 2> /dev/null',
                    '  pkill -f "$T/skystream/packages/sky_player_mpv/example/build/linux/" 2> /dev/null',
                    '  for _ in $(seq 30); do kill -0 $pid 2> /dev/null || break; sleep 1; done',
                    '  kill -9 $pid 2> /dev/null']
        rm = f'rm -rf "{U}"'

        def mv(k):
            return f'if [ -d "{U}/diagnostics" ]; then mkdir -p "$T/diag" && mv "{U}/diagnostics" "$T/diag/{k}"; fi'

        cases = {
            'extensions,catalog,coreloop,smoke,rows:start-hls-8M': (
                win_head + [kill, move('1-extensions'), rmdir, retry, kill, move('3-coreloop'), rmdir, retry],
                ubu_head + [mv('1-extensions'), rm, mv('3-coreloop'), rm]),
            'coreloop,smoke': (win_head + [kill, rmdir, retry, kill, move('1-coreloop'), rmdir, retry],
                               ubu_head + [rm, mv('1-coreloop'), rm]),
            'smoke,coreloop': (win_head + [kill, move('1-smoke'), rmdir, retry], ubu_head + [mv('1-smoke'), rm]),
            'coreloop,catalog,mpv,smoke': (win_head + [kill, rmdir, retry, kill, move('1-coreloop'), rmdir, retry],
                                           ubu_head + [rm, mv('1-coreloop'), rm]),
        }
        for spec, (windows, ubuntu) in cases.items():
            steps = self.vm.steps(spec, ROWS)
            for os_name, lines, want in (('windows', self.vm.windows_run(steps, WIN).split('\r\n'), windows),
                                         ('ubuntu', self.vm.ubuntu_run(steps, UBU).split('\n'), ubuntu)):
                self.assertEqual([x for x in lines if not comment.match(x) and words.search(x)], want, (spec, os_name))

    def test_a_set_naming_coreloop_twice_keeps_each_cleared_steps_diagnostics_by_position(self):
        # Ruling 2I-53, M5 (Ruling 2K-21): kept by its step's name, a set naming coreloop twice moved the second clear's
        # diagnostics into the first's folder, nested. A kept folder is POSITION-STEP, POSITION its step's 1-based place
        # among SET's steps, each step that all, fresh, repeats or mpv expands to counted, and the round fetches its
        # files as NAME-POSITION-STEP-diag-FILE: one folder, and one set of files, a clear. A step named again is
        # numbered (Ruling 2K-42, m6), so the third step here is coreloop2.
        steps = self.vm.steps('coreloop,smoke,coreloop,smoke', ROWS)
        folders = ['1-coreloop', '2-smoke', '3-coreloop2']
        self.assertEqual(self.vm.kept(steps), folders)
        self.assertEqual(self.vm.clears(steps), {0: None, 1: '1-coreloop', 2: '2-smoke', 3: '3-coreloop2'})
        cli = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'kept',
                              'coreloop,smoke,coreloop,smoke'], env={**os.environ, **ROWS}, capture_output=True,
                             text=True)
        self.assertEqual((cli.returncode, cli.stdout), (0, '1-coreloop\n2-smoke\n3-coreloop2\n'), cli.stderr)
        # POSITION counts the steps a part expands to: fresh is two steps here.
        self.assertEqual(self.vm.kept(self.vm.steps('fresh,coreloop,smoke', ROWS)), ['2-fresh-memory-4k', '3-coreloop'])
        self.assertEqual([x for x in self.vm.windows_run(steps, WIN).split('\r\n') if ' move ' in x],
                         [f'if exist "{WIN_SUPPORT}\\diagnostics" move "{WIN_SUPPORT}\\diagnostics" "%T%\\diag\\{k}" '
                          '> nul' for k in folders])
        self.assertEqual([x for x in self.vm.ubuntu_run(steps, UBU).split('\n') if ' mv ' in x],
                         [f'if [ -d "{UBU_SUPPORT}/diagnostics" ]; then mkdir -p "$T/diag" && mv "{UBU_SUPPORT}'
                          f'/diagnostics" "$T/diag/{k}"; fi' for k in folders])
        W, T = 'C:\\Users\\akash', '/home/parallels/skyqoe'
        for script, stdin, read in (('windows-round.sh', '', lambda k, f: f'cmd /c type {W}\\skyqoe\\diag\\{k}\\{f}'),
                                    ('ubuntu-round.sh', SECRET + '\n', lambda k, f: f'cat {T}/diag/{k}/{f}')):
            r = Round(self)
            r.add_fixture()
            done = r.run(script, 'p2k', 'coreloop,smoke,coreloop,smoke', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            calls = r.calls_of('prlctl')
            for k in folders:
                for f in ('app.1.log', 'app.log', 'crashes.jsonl'):
                    self.assertEqual(sum(1 for c in calls if c.endswith(read(k, f))), 1, (script, k, f))
                self.assertTrue(os.path.getsize(os.path.join(r.out, f'p2k-{k}-diag-app.log')), (script, k))
            self.assertEqual(sorted(n for n in os.listdir(r.out) if re.fullmatch(r'p2k-.+-diag-app\.log', n)),
                             [f'p2k-{k}-diag-app.log' for k in folders], script)

    def test_a_step_named_twice_is_numbered_and_both_runs_keep_both_core_loops_logs_clears_and_kept_folders(self):
        # Ruling 2K-42, m6: a set naming a step twice ran both under one name, so the second core loop's log overwrote
        # the first's, and the round collected the one log twice. A step named again is numbered by its occurrence, as
        # rows are (coreloop2, smoke2), and a set with no repeat keeps every name it has. What a step's kind decides
        # reads its file, so the numbered core loop is cleared before and told where the fixture is, as the first is.
        steps = self.vm.steps('coreloop,smoke,coreloop,smoke', ROWS)
        self.assertEqual([s.name for s in steps], ['coreloop', 'smoke', 'coreloop2', 'smoke2'])
        self.assertEqual([s.file for s in steps], [self.vm.CORELOOP, self.vm.SUITE] * 2)
        self.assertEqual([s.name for s in self.vm.steps('rows:start-hls-8M,rows:start-hls-8M,main,compat', ROWS)],
                         ['rows', 'rows2', 'main', 'compat'])
        self.assertEqual(self.vm.kept(steps), ['1-coreloop', '2-smoke', '3-coreloop2'])
        cs3 = '--dart-define=CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3'
        win = self.vm.windows_run(steps, WIN).split('\r\n')
        ubu = self.vm.ubuntu_run(steps, UBU).split('\n')
        for n in ('coreloop', 'coreloop2'):
            # Each core loop's own log, and the fixture's address.
            [line] = [x for x in win if x.endswith(f' > %T%\\{n}.log 2>&1')]
            self.assertTrue(line.startswith('call flutter drive '), n)
            self.assertIn(' --target integration_test\\core_loop\\core_loop_test.dart ', line, n)
            self.assertIn(cs3, line, n)
            [line] = [x for x in ubu if x.startswith(f'run {n}.log ')]
            self.assertTrue(line.startswith(f'run {n}.log -t integration_test/core_loop/core_loop_test.dart '), n)
            self.assertIn(cs3, line, n)
        # A clear before each core loop, and before the app step after each.
        for lines, progress, clear in ((win, r'echo (\S+) > %T%\\progress\.txt', f'rmdir /s /q "{WIN_SUPPORT}"'),
                                       (ubu, r'echo (\S+) > \$T/progress\.txt', f'rm -rf "{UBU_SUPPORT}"')):
            blocks = step_blocks(lines, progress)
            self.assertEqual([n for n, block in blocks.items() if any(clear in x for x in block)],
                             ['coreloop', 'smoke', 'coreloop2', 'smoke2'])
        # Each round reads both core loops' logs, and its manifest holds both.
        W, T = 'C:\\Users\\akash', '/home/parallels/skyqoe'
        for script, stdin, read in (('windows-round.sh', '', lambda n: f'cmd /c type {W}\\skyqoe\\{n}.log'),
                                    ('ubuntu-round.sh', SECRET + '\n', lambda n: f'cat {T}/{n}.log')):
            r = Round(self)
            r.add_fixture()
            done = r.run(script, 'p2k', 'coreloop,smoke,coreloop,smoke', stdin=stdin)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
            calls = r.calls_of('prlctl')
            for n in ('coreloop', 'smoke', 'coreloop2', 'smoke2'):
                self.assertEqual(sum(1 for c in calls if c.endswith(read(n))), 1, (script, n))
            with open(os.path.join(r.out, 'p2k-manifest.json')) as f:
                self.assertEqual([x['log'] for x in json.load(f)['runs']],
                                 ['p2k-coreloop.log', 'p2k-smoke.log', 'p2k-coreloop2.log', 'p2k-smoke2.log'], script)
            self.assertTrue(os.path.getsize(os.path.join(r.out, 'p2k-coreloop2.log')), script)
            self.assertTrue(os.path.exists(os.path.join(r.out, 'p2k-3-coreloop2-diag-app.log')), script)

    def test_what_a_steps_kind_decides_reads_its_file_or_kind_never_its_numbered_name(self):
        # Ruling 2K-42, m6: what is served, the defines and the goldens' packing each read the step's file or kind, so a
        # numbered step keeps them.
        self.assertEqual(sorted(self.vm.SERVED), sorted([self.vm.CLOUDSTREAM, self.vm.CORELOOP, self.vm.COMPAT]))
        self.assertEqual(self.vm.served('compat,compat', ROWS), [FIXTURE, FETCHED])
        compat = self.vm.steps('compat,compat', ROWS)
        self.assertEqual([s.name for s in compat], ['compat', 'compat2'])
        for s in compat:
            self.assertIn('--dart-define=COMPAT_E2E=true --dart-define=CS3_TEST_EXTENSION=', self.vm.defines(s, ''))
        # What the golden steps left is packed after each of them.
        for name in ('goldens', 'goldencheck'):
            twice = self.vm.steps(f'{name},{name}', ROWS)
            self.assertEqual([s.name for s in twice], [name, f'{name}2'])
            self.assertEqual(self.vm.ubuntu_run(twice, UBU).count('> $T/goldens.b64'), 2)
        # A repeated step keeps its role in the manifest, and has a log of its own.
        r = Round(self)
        done = r.run('windows-round.sh', 'p2k-win', 'mpv-films,mpv-system,mpv-films,mpv-system')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        with open(os.path.join(r.out, 'p2k-win-manifest.json')) as f:
            runs = json.load(f)['runs']
        self.assertEqual([(x['role'], x['log']) for x in runs], [
            ('mpv', 'p2k-win-mpv-films.log'), ('mpv', 'p2k-win-mpv-system.log'),
            ('mpv', 'p2k-win-mpv-films2.log'), ('mpv', 'p2k-win-mpv-system2.log')])

    def test_the_final_scripts_two_deletes_are_the_test_companys_folders_quoted(self):
        # Ruling 2K-42, I1: the cleanup's final script deletes the test identity's whole company folder, in Roaming and
        # in Local, after every round that started the VM, whatever the run's guard said. Each is quoted, as every other
        # delete of the rounds is, and the round has checked the company is a test name the tree never holds.
        R = 'C:\\Users\\akash\\AppData\\Roaming\\dev.akash.skystream.cs3qoe'
        L = 'C:\\Users\\akash\\AppData\\Local\\dev.akash.skystream.cs3qoe'
        self.assertEqual(self.vm.render(os.path.join(HERE, 'vm', 'windows', 'final.cmd'), WIN, True).split('\r\n'), [
            '@echo off',
            "rem The test identity's app data, with cmd's rmdir. windows-round.sh deletes the fetched scripts after "
            'it, one each.',
            f'if exist "{R}" rmdir /s /q "{R}"',
            f'if exist "{L}" rmdir /s /q "{L}"',
            ''])

    def test_the_clears_command_names_the_step_each_clear_comes_before(self):
        # The count the rounds read clears.txt against (Ruling 2K-42, m2): a line a clear, the step it comes before.
        for spec, want in (('coreloop,smoke', 'coreloop\nsmoke\n'),
                           ('main,coreloop,catalog,smoke,coreloop', 'coreloop\nsmoke\ncoreloop2\n'),
                           ('main,compat,catalog', '')):
            cli = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'clears', spec],
                                 env={**os.environ, **ROWS}, capture_output=True, text=True)
            self.assertEqual((cli.returncode, cli.stdout), (0, want), (spec, cli.stderr))

    def test_the_golden_steps_run_the_goldens_script_on_ubuntu_alone_and_all_leaves_them_out(self):
        # Every golden of the app and the packages, drawn (goldens) or compared with its master (goldencheck). The
        # script finds their tests by itself (test/tooling/goldens_test.dart). They run no app: they serve nothing, and
        # a clear after a core loop waits for the next app step.
        draw, check = self.vm.steps('goldens,goldencheck', ROWS)
        self.assertEqual(draw, self.vm.Step('goldens', 'app', '--update-goldens', 'goldens', '', ''))
        self.assertEqual(check, self.vm.Step('goldencheck', 'app', '', 'goldens', '', ''))
        self.assertFalse({'goldens', 'goldencheck'} & {s.name for s in self.vm.steps('all', ROWS)})
        self.assertEqual(self.vm.served('goldens,goldencheck', ROWS), [])
        self.assertEqual(self.vm.clears(self.vm.steps('coreloop,goldencheck,smoke', ROWS)), {0: None, 2: '1-coreloop'})
        text = self.vm.ubuntu_run([draw, check], UBU)
        for name, line in (('goldens', 'tool/goldens.sh --update-goldens'), ('goldencheck', 'tool/goldens.sh')):
            self.assertIn(f'echo {name} > $T/progress.txt\ncd $T/skystream\n'
                          f'{line} > $T/{name}.log 2>&1 < /dev/null; echo "EXIT $?" >> $T/{name}.log\n', text)
            self.assertNotIn(f'run {name}.log', text, 'no device, so not under flutter run')
        done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertTrue(os.access(GOLDENS_SH, os.X_OK), 'the step runs the script as it is')
        # Goldens skip on Windows, which would look like a pass: its run refuses them, and its round starts nothing.
        for spec in ('goldens', 'catalog,goldencheck'):
            with self.assertRaises(SystemExit) as stop:
                self.vm.windows_run(self.vm.steps(spec, ROWS), WIN)
            self.assertIn('steps of the Ubuntu VM', str(stop.exception))
        r = Round(self)
        done = r.run('windows-round.sh', 'p2j-win', 'goldens')
        self.assertEqual(done.returncode, 2, done.stdout + done.stderr)
        self.assertIn('steps of the Ubuntu VM', done.stderr)
        self.assertEqual([c for c in r.calls_of('prlctl') if c.startswith(('start', 'exec'))], [])

    def test_a_golden_step_packs_what_the_rounds_golden_steps_left_beside_their_tests_and_nothing_else(self):
        # The masters drawn, in goldens/, and the images of the pictures that differed, in failures/: a check alone
        # brings no masters back, and one after a drawing step in the same round loses none of them. Run here with the
        # real script, which names the golden tests, on a small tree of the test's own.
        def packs(spec):
            text = self.vm.ubuntu_run(self.vm.steps(spec, ROWS), UBU)
            blocks = step_blocks(text.split('\n'), r'echo (\S+) > \$T/progress\.txt')
            return {name: '\n'.join(x for x in block[3:] if x not in ('echo done > $T/done.txt', ''))
                    for name, block in blocks.items()}

        both = packs('goldens,catalog,goldencheck')
        self.assertEqual(both['catalog'], '')
        home, kit = 'test/features/home', 'packages/nightfall/test/kit/cards'
        with open(GOLDENS_SH, 'rb') as f:
            script = f.read()
        tree = {'tool/goldens.sh': script, f'{home}/home_screen_test.dart': b"matchesGoldenFile('goldens/home.png')",
                f'{kit}/nf_card_test.dart': b"kitGolden('card')",
                # The player's pictures are drawn for review by eye: no step takes them. Nor any other PNG.
                'test/features/player/panel_test.dart': b"@Tags(['golden'])\nmatchesGoldenFile('goldens/panel.png')",
                'test/features/player/goldens/panel.png': PNG, 'assets/images/logo.png': PNG}
        masters = {f'{home}/goldens/home.png': PNG + b'home', f'{kit}/goldens/card.png': PNG + b'card'}
        failures = {f'{home}/failures/home_testImage.png': PNG + b'test',
                    f'{home}/failures/home_isolatedDiff.png': PNG + b'difference'}
        alone = packs('goldencheck')['goldencheck']
        for case, pack, there, want in (
                ('drawn', packs('goldens')['goldens'], {**masters, **failures}, masters),
                ('drawn, then compared', both['goldencheck'], {**masters, **failures}, {**masters, **failures}),
                ('compared alone', alone, {**masters, **failures}, failures),
                ('compared alone, all the same', alone, masters, {})):
            with self.subTest(case), tempfile.TemporaryDirectory() as d:
                copy = os.path.join(d, 'skystream')
                for path, data in {**tree, **there}.items():
                    os.makedirs(os.path.dirname(os.path.join(copy, path)), exist_ok=True)
                    with open(os.path.join(copy, path), 'wb') as f:
                        f.write(data)
                os.chmod(os.path.join(copy, 'tool/goldens.sh'), 0o755)
                self.assertEqual(golden_packer(self, pack, d, copy)(), (len(want), want))

    def test_a_goldencheck_round_brings_back_the_images_of_the_pictures_that_differed(self):
        # As a goldens round does its masters: ubuntu-round.sh finds a golden step by its kind.
        images = {'test/features/home/failures/home_testImage.png': PNG + b'test',
                  'packages/nightfall/test/kit/cards/failures/card_isolatedDiff.png': PNG + b'difference'}
        r = Round(self)
        r.add_goldens(images)
        done = r.run('ubuntu-round.sh', 'p3i-ubu', 'goldencheck', stdin=SECRET + '\n')
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        for path, data in images.items():
            with open(os.path.join(r.out, 'p3i-ubu-goldens', path), 'rb') as f:
                self.assertEqual(f.read(), data, path)
        with open(os.path.join(r.out, 'p3i-ubu-manifest.json')) as f:
            self.assertEqual([(x['role'], x['log']) for x in json.load(f)['runs']],
                             [('goldencheck', 'p3i-ubu-goldencheck.log')])

    def test_an_unknown_steps_message_names_every_step(self):
        with self.assertRaises(SystemExit) as stop:
            self.vm.steps('kitgoldens', ROWS)
        self.assertEqual(str(stop.exception),
                         "unknown step 'kitgoldens': all, main, fresh, repeats, torrent, smoke, triggers, "
                         'profile, extensions, cloudstream, catalog, coreloop, library, goldens, goldencheck, compat, '
                         'downloads, apptests, takeover, mpv, player-window, or rows:ROW+ROW')

    def test_a_set_with_the_cloudstream_step_has_the_fixture_served(self):
        # What the round serves beside the guest's files for its steps: the cloudstream step's plugin, once, from
        # where the tree keeps it.
        self.assertEqual(self.vm.served('cloudstream', ROWS), [FIXTURE])
        self.assertEqual(self.vm.served('main,cloudstream,extensions,cloudstream', ROWS), [FIXTURE])
        self.assertEqual(self.vm.served('all,extensions', ROWS), [])
        done = subprocess.run([sys.executable, '-I', '-B', os.path.join(HERE, 'vm', 'vm_steps.py'), 'served',
                               'main,cloudstream'], env={**os.environ, **ROWS}, capture_output=True, text=True)
        self.assertEqual((done.returncode, done.stdout), (0, FIXTURE + '\n'), done.stderr)

    def test_the_windows_run_keeps_its_defines_inside_and_a_space_before_each_redirection(self):
        p = {'FLUTTER': 'C:\\Users\\akash\\flutter-x64', 'JAVA': 'C:\\Users\\akash\\jdk21-x64',
             'T': 'C:\\Users\\akash\\skyqoe', 'EXE': 'skystream_qoetest', 'COMPANY': 'dev.akash.skystream.cs3qoe'}
        text = self.vm.windows_run(self.vm.steps('main,repeats,mpv,profile', ROWS), p)
        self.assertTrue(text.endswith('echo done > %T%\\done.txt\r\n'))
        self.assertNotIn('\n', text.replace('\r\n', ''))
        lines = text.split('\r\n')
        self.assertIn('call flutter drive -d windows --driver test_driver\\integration_test.dart '
                      '--target integration_test\\player\\qoe_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview '
                      '--dart-define=QOE_E2E=true --dart-define=QOE_HOST=10.211.55.2 '
                      '--dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true --dart-define=QOE_TLS_PORT=18443 '
                      '--dart-define=QOE_TLS_TRUST=vm '
                      '"--dart-define=QOE_SKIP=memory-mp4-30M,memory-4k" > %T%\\main.log 2>&1', lines)
        self.assertIn('echo rep1 > %T%\\progress.txt', lines)
        self.assertIn('echo EXIT %ERRORLEVEL% >> %T%\\rep2.log', lines)
        self.assertIn('call flutter test integration_test\\films_test.dart -d windows '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 > '
                      '%T%\\mpv-films.log 2>&1', lines)
        self.assertTrue(any(line.startswith('call flutter drive --profile -d windows --driver '
                                            'test_driver\\integration_test.dart --target') for line in lines))
        # No digit runs into a redirection, where cmd would take it for a stream number (2>&1 is one on purpose).
        self.assertEqual([line for line in lines if re.search(r'[^ ]\d>', line)], [])

    def test_the_windows_run_refuses_a_tree_whose_runner_names_another_company(self):
        # Ruling 2I-53's guard (Ruling 2K-21; H§6.3): the run's identity guard checked the exe's rename alone, not the
        # CompanyName rewrite that puts the app's data in the test identity's folder, the one its clears delete. Now it
        # also stops, before any step, unless windows\runner\Runner.rc names the test company. That company extends the
        # tree's own, so only the setup's rewrite can put it there.
        lines = self.vm.windows_run(self.vm.steps('coreloop,smoke', ROWS), WIN).split('\r\n')
        guard = ('findstr /C:"dev.akash.skystream.cs3qoe" windows\\runner\\Runner.rc > nul || '
                 '(echo not the test identity > %T%\\started.txt & exit /b 1)')
        at = lines.index(guard)
        self.assertEqual(lines[at - 2:at], [
            'cd /d %T%\\skystream',
            'findstr /C:"skystream_qoetest" windows\\CMakeLists.txt > nul || '
            '(echo not the test identity > %T%\\started.txt & exit /b 1)'])
        # The run says it started only once both guards let it, as Ubuntu's does (Ruling 2K-42, m4): a round that read
        # started.txt between the two lines took a refused run for a running one.
        self.assertEqual(lines[at + 1:at + 3], ['echo started > %T%\\started.txt', 'echo coreloop > %T%\\progress.txt'])
        self.assertEqual([x for x in lines if 'started' in x and 'not the test identity' not in x],
                         ['echo started > %T%\\started.txt'])
        self.assertEqual([x for x in lines if 'Runner.rc' in x], [guard])
        # What it looks for, as findstr /C: looks: a literal, in any line. The tree's own Runner.rc names the owner's
        # company, so the run stops on it; the setup's rewrite names the test company, so the run starts; a Runner.rc
        # naming another company stops it again.
        company = re.fullmatch(r'findstr /C:"([^"]+)" windows\\runner\\Runner\.rc > nul \|\| .+', guard).group(1)
        with open(os.path.join(HERE, '..', '..', 'windows', 'runner', 'Runner.rc')) as f:
            tree = f.read()
        setup = self.vm.render(os.path.join(HERE, 'vm', 'windows', 'setup.cmd'), {**WIN, 'FILES': '10.211.55.2:8767'}, False)
        [rewrite] = [x for x in setup.splitlines() if 'Runner.rc) -replace ' in x]
        pattern, replacement = (s.replace('\\"', '"')
                                for s in re.search(r"-replace '(.+?)', '(.+?)' \|", rewrite).groups())
        rewritten = re.sub(pattern, replacement, tree)
        self.assertIn('VALUE "CompanyName", "dev.akash.skystream.cs3qoe"', rewritten)
        for name, text, starts in (('the tree', tree, False), ('the setup', rewritten, True),
                                   ('another', rewritten.replace(company, 'dev.akash.skystream.other'), False)):
            self.assertEqual(any(company in line for line in text.splitlines()), starts, name)

    def test_every_app_step_gets_the_tls_port(self):
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'COMPANY': 'c'}
        lines = self.vm.windows_run(self.vm.steps('main,mpv', ROWS), p).split('\r\n')
        app = [x for x in lines if 'qoe_test.dart' in x]
        mpv = [x for x in lines if 'films_test.dart' in x]
        self.assertTrue(app and all('--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm' in x for x in app))
        self.assertTrue(mpv and not any('QOE_TLS' in x for x in mpv))

    def test_the_window_step_brings_the_apps_own_binding(self):
        p = {'FLUTTER': 'C:\\f', 'JAVA': 'C:\\j', 'T': 'C:\\t', 'EXE': 'x', 'HOME': 'C:\\h', 'COMPANY': 'c'}
        spec = 'player-window,main,fresh,repeats,torrent,smoke,triggers,rows:uhd-film,coreloop,library'
        lines = self.vm.windows_run(self.vm.steps(spec, ROWS), p).split('\r\n')
        own = [x for x in lines if 'integration_test\\' in x]
        # flutter test makes a binding of its own first, and these bring the app's: with it not one row ran.
        self.assertEqual(len(own), len(self.vm.steps(spec, ROWS)))
        self.assertEqual({x.startswith('call flutter drive -d windows --driver '
                                       'test_driver\\integration_test.dart --target ') for x in own}, {True})
        self.assertEqual([s.name for s in self.vm.steps('all', ROWS) if s.name == 'player-window'], [])
        self.assertTrue(os.path.isfile(os.path.join(HERE, '..', '..', self.vm.PLAYER_WINDOW)))

    def test_the_pictures_a_step_prints_are_put_together_again(self):
        spec = importlib.util.spec_from_file_location('shots', os.path.join(HERE, 'vm', 'shots.py'))
        shots = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(shots)
        text = base64.b64encode(bytes(range(256))).decode()
        lines = [f'flutter: SHOT 01-whole 1/2 {text[:200]}\r\n', 'something between\n',
                 f'flutter: SHOT 01-whole 2/2 {text[200:]}\r\n', f'SHOT 02-short 1/2 {text[:200]}\n']
        self.assertEqual(shots.pictures(lines), {'01-whole': bytes(range(256)), '02-short': None})

    def test_the_ubuntu_run_runs_each_step_under_flutter_run(self):
        p = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run(self.vm.steps('main,profile', ROWS), p)
        self.assertIn('run main.log -t integration_test/player/qoe_test.dart '
                      '--dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true '
                      '--dart-define=QOE_HOST=10.211.55.2 --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 '
                      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
                      '--dart-define=QOE_TLS_PORT=18443 --dart-define=QOE_TLS_TRUST=vm '
                      '--dart-define=QOE_SKIP=memory-mp4-30M,memory-4k\n', text)
        self.assertIn('run profile.log --profile -t integration_test/player/qoe_test.dart', text)
        self.assertIn('set(APPLICATION_ID "dev.akash.skystream.cs3mvp")', text)
        done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)

    def test_an_ubuntu_round_can_be_asked_for_through_xwayland(self):
        p = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        for value, asked in (('1', True), ('', False), ('0', False)):
            with self.subTest(value), mock.patch.dict(os.environ, {'QOE_X11': value}):
                text = self.vm.ubuntu_run(self.vm.steps('mpv-window', ROWS), p)
                self.assertEqual('\nexport GDK_BACKEND=x11\nunset WAYLAND_DISPLAY\n' in text, asked)
                self.assertEqual('GDK_BACKEND' in text, asked)
                done = subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True)
                self.assertEqual(done.returncode, 0, done.stderr)

    def test_the_ubuntu_setup_names_the_test_identity_for_both_of_the_owners_ids(self):
        # The round builds the preview channel (plan 2A): the setup's rewrites, run on the tree's own
        # linux/CMakeLists.txt, leave no line naming the owner's production or preview app.
        with open(os.path.join(HERE, 'vm', 'ubuntu', 'setup.sh')) as f:
            setup = f.read().replace('@APPID@', 'dev.akash.skystream.cs3mvp')
        seds = [line for line in setup.splitlines() if line.startswith("sed -i 's/set(APPLICATION_ID")]
        self.assertEqual(len(seds), 2, setup)
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(os.path.join(d, 'linux'))
            shutil.copy(os.path.join(HERE, '..', '..', 'linux', 'CMakeLists.txt'), os.path.join(d, 'linux'))
            for line in seds:
                cmd = line.replace('sed -i ', "sed -i '' ", 1) if sys.platform == 'darwin' else line
                done = subprocess.run(['bash', '-c', cmd], cwd=d, capture_output=True, text=True)
                self.assertEqual(done.returncode, 0, done.stderr)
            with open(os.path.join(d, 'linux', 'CMakeLists.txt')) as f:
                ids = re.findall(r'set\(APPLICATION_ID "([^"]+)"\)', f.read())
        self.assertEqual(ids, ['dev.akash.skystream.cs3mvp', 'dev.akash.skystream.cs3mvp'])

    def test_the_ubuntu_run_refuses_a_tree_where_any_application_id_is_not_the_test_identity(self):
        # The preview channel builds from the second APPLICATION_ID line (plan 2A, the final review's M-4), so the
        # guard asks every line to name the test identity: one rewritten line alone must not let the run start.
        p = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run(self.vm.steps('main', ROWS), p)
        guard = next(line for line in text.splitlines() if line.startswith("grep -q 'set(APPLICATION_ID"))
        test_id = 'set(APPLICATION_ID "dev.akash.skystream.cs3mvp")'
        for lines, starts in [
            ([test_id, test_id], True),
            ([test_id, 'set(APPLICATION_ID "dev.akash.skystream.preview")'], False),
            (['set(APPLICATION_ID "dev.akash.skystream")', test_id], False),
            (['set(APPLICATION_ID "dev.akash.skystream")'], False),
        ]:
            with tempfile.TemporaryDirectory() as d:
                os.makedirs(os.path.join(d, 'linux'))
                with open(os.path.join(d, 'linux', 'CMakeLists.txt'), 'w') as f:
                    f.write('\n'.join(lines) + '\n')
                done = subprocess.run(['bash', '-c', guard + '\necho started'], cwd=d, capture_output=True,
                                      text=True, env={**os.environ, 'T': d})
                self.assertEqual('started' in done.stdout, starts, (lines, done.stdout, done.stderr))
                if not starts:
                    with open(os.path.join(d, 'started.txt')) as f:
                        self.assertEqual(f.read().strip(), 'not the test identity')

    def test_the_ubuntu_runs_guard_takes_the_real_cmake_file_once_the_setup_has_rewritten_it(self):
        # The real file has comments that name set(APPLICATION_ID ...) (the scoped re-review of M-4): the guard
        # passes it once both lines are rewritten, and refuses it with one line left, or none.
        p = {'T': '/home/parallels/skyqoe', 'FLUTTER': '/home/parallels/flutter',
             'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run(self.vm.steps('main', ROWS), p)
        guard = next(line for line in text.splitlines() if line.startswith("grep -q 'set(APPLICATION_ID"))
        with open(os.path.join(HERE, 'vm', 'ubuntu', 'setup.sh')) as f:
            setup = f.read().replace('@APPID@', 'dev.akash.skystream.cs3mvp')
        seds = [line for line in setup.splitlines() if line.startswith("sed -i 's/set(APPLICATION_ID")]
        self.assertEqual(len(seds), 2, setup)
        for applied, starts in [(seds, True), (seds[:1], False), (seds[1:], False), ([], False)]:
            with tempfile.TemporaryDirectory() as d:
                os.makedirs(os.path.join(d, 'linux'))
                shutil.copy(os.path.join(HERE, '..', '..', 'linux', 'CMakeLists.txt'), os.path.join(d, 'linux'))
                for line in applied:
                    cmd = line.replace('sed -i ', "sed -i '' ", 1) if sys.platform == 'darwin' else line
                    done = subprocess.run(['bash', '-c', cmd], cwd=d, capture_output=True, text=True)
                    self.assertEqual(done.returncode, 0, done.stderr)
                done = subprocess.run(['bash', '-c', guard + '\necho started'], cwd=d, capture_output=True,
                                      text=True, env={**os.environ, 'T': d})
                self.assertEqual('started' in done.stdout, starts, (len(applied), done.stdout, done.stderr))

    def test_a_steps_exit_line_survives_flutter_runs_last_words(self):
        # flutter run writes the log at its own offset: killed once the tests report, its "Lost connection to device."
        # landed on the EXIT line run() had just appended, and the Ubuntu round counted P1 Part 5's main step failed
        # though every test passed.
        p = {'T': 'T', 'FLUTTER': 'F', 'APPID': 'dev.akash.skystream.cs3mvp', 'USER': 'parallels'}
        text = self.vm.ubuntu_run(self.vm.steps('main', ROWS), p)
        start = text.index('run() {')
        func = text[start:text.index('\n}\n', start) + 3]
        with tempfile.TemporaryDirectory() as d:
            stub = os.path.join(d, 'bin')
            os.makedirs(stub)
            with open(os.path.join(stub, 'flutter'), 'w') as f:
                f.write('#!/bin/bash\n'
                        'trap \'sleep 0.5; echo "Lost connection to device."; touch "${0%/*}/gone"; exit 1\' TERM\n'
                        'echo "00:01 +1: All tests passed!"\nwhile :; do sleep 0.1; done\n')
            os.chmod(os.path.join(stub, 'flutter'), 0o755)
            done = subprocess.run(['bash', '-c', f'T={d}\n{func}\nrun main.log -t x.dart\n'],
                                  env={**os.environ, 'PATH': stub + os.pathsep + os.environ['PATH']},
                                  capture_output=True, text=True, timeout=60)
            self.assertEqual(done.returncode, 0, done.stderr)
            # The stand-in's last words, whenever they come.
            for _ in range(100):
                if os.path.exists(os.path.join(stub, 'gone')):
                    break
                time.sleep(0.1)
            with open(os.path.join(d, 'main.log')) as f:
                lines = f.read().splitlines()
        self.assertEqual(lines[-1], 'EXIT 0', lines)

    def test_a_template_takes_every_value_or_says_which_is_missing(self):
        with tempfile.TemporaryDirectory() as d:
            template = os.path.join(d, 't.cmd')
            with open(template, 'w') as f:
                f.write('@echo off\nset T=@T@\ndir @HOME@\n')
            self.assertEqual(self.vm.render(template, {'T': 'C:\\x', 'HOME': 'C:\\h'}, True),
                             '@echo off\r\nset T=C:\\x\r\ndir C:\\h\r\n')
            with self.assertRaises(SystemExit) as stop:
                self.vm.render(template, {'T': 'C:\\x'}, False)
            self.assertIn('@HOME@', str(stop.exception))

    def test_the_ubuntu_launch_keeps_the_session_from_going_idle_while_the_run_runs(self):
        # Ubuntu 26.04's GNOME blanked and locked the round's session after five idle minutes (2026-12-21), and on the
        # Mac's battery it suspends the VM after fifteen: the run is the inhibitor's own command, so it ends with it.
        text = self.vm.render(os.path.join(HERE, 'vm', 'ubuntu', 'launch.sh'),
                              {'USER': 'parallels', 'H': '/home/parallels/skyqoe-tools'}, False)
        command = next(x for x in text.replace('\\\n', ' ').splitlines() if x.startswith('sudo '))
        words = shlex.split(command.split(' > ')[0])
        launch = words[words.index('setsid'):]
        self.assertEqual(launch, ['setsid', '-f', 'gnome-session-inhibit', '--inhibit', 'idle:suspend', '--reason',
                                  'a test round runs', '/home/parallels/skyqoe-tools/run.sh'])

    def test_the_ubuntu_launch_makes_the_screen_large_enough_for_every_quality(self):
        # With the VM's window untouched it was 1024 x 768, and six checks that wait for 1080 lines failed (2026-12-27).
        with tempfile.TemporaryDirectory() as d:
            said = os.path.join(d, 'said')
            for name, body in (('sudo', 'shift 3; "$@"'), ('pkill', f'echo pkill "$@" >> {said}'),
                               ('setsid', f'echo setsid "$@" >> {said}'), ('gdctl', f"""echo gdctl "$@" >> {said}
[ "$1" = show ] && printf '%s\\n' 'Monitors:' '└──Monitor Virtual-1 (Unknown Display)' '  ├──2560x1600@59.987' \\
  '  ├──1920x1200@59.950' '  ├──1920x1200@59.885' || true"""), ('in-session.sh', '"$@"')):
                with open(os.path.join(d, name), 'w') as f:
                    f.write(f'#!/bin/bash\n{body}\n')
                os.chmod(os.path.join(d, name), 0o755)
            text = self.vm.render(os.path.join(HERE, 'vm', 'ubuntu', 'launch.sh'), {'USER': 'parallels', 'H': d}, False)
            env = {**os.environ, 'PATH': f'{d}:{os.environ["PATH"]}'}
            done = subprocess.run(['bash'], input=text, capture_output=True, text=True, env=env)
            self.assertEqual(done.stdout, 'launched, screen 1920x1200@59.950\n', done.stderr)
            with open(said) as f:
                steps = f.read().splitlines()
        self.assertEqual(steps[:3], ['pkill -u parallels -x prlcc', 'gdctl show --modes',
                                     'gdctl set --logical-monitor --primary --monitor Virtual-1 --mode 1920x1200@59.950'])
        self.assertTrue(steps[3].startswith('setsid -f gnome-session-inhibit'), steps)

    def test_the_guest_scripts_render_whole(self):
        p = {'T': 'C:\\Users\\akash\\skyqoe', 'HOME': 'C:\\Users\\akash', 'FLUTTER': 'f', 'JAVA': 'j',
             'EXE': 'skystream_qoetest', 'COMPANY': 'dev.akash.skystream.cs3qoe', 'FILES': '10.211.55.2:8767',
             'H': '/home/parallels/skyqoe-tools', 'USER': 'parallels', 'APPID': 'a'}
        for name in ('windows/setup.cmd', 'windows/cleanup.cmd', 'windows/final.cmd', 'windows/cache-scan.ps1',
                     'ubuntu/setup.sh', 'ubuntu/launch.sh', 'ubuntu/in-session.sh', 'ubuntu/gdm-autologin.sh',
                     'ubuntu/gdm-restore.sh'):
            text = self.vm.render(os.path.join(HERE, 'vm', name), p, name.startswith('windows'))
            self.assertNotRegex(text, r'@[A-Z_]+@', name)
            if name.endswith('.sh'):
                self.assertEqual(subprocess.run(['bash', '-n'], input=text, capture_output=True, text=True).returncode,
                                 0, name)
        cleanup = self.vm.render(os.path.join(HERE, 'vm', 'windows', 'cleanup.cmd'), p, True)
        commands = [line for line in cleanup.split('\r\n') if line and not line.startswith('rem ')]
        self.assertIn('if exist %T% rmdir /s /q %T%', commands)
        self.assertFalse(any('Remove-Item' in line for line in commands))


if __name__ == '__main__':
    unittest.main()

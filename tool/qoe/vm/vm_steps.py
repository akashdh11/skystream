"""vm_steps.py: a VM round's steps, and the guest scripts that run them, for windows-round.sh and ubuntu-round.sh.

  python3 -I -B vm_steps.py steps SET                              one step a line: NAME|DIR|FILE|KIND|ONLY|SKIP
  python3 -I -B vm_steps.py served SET                             what the round serves for them, a path a line
  python3 -I -B vm_steps.py kept SET                               each clear's kept folder, POSITION-STEP, a line each
  python3 -I -B vm_steps.py clears SET                             the step each clear comes before, a line each
  python3 -I -B vm_steps.py windows-run SET OUT KEY=VALUE...       the Windows guest's qoe-run.cmd (CRLF)
  python3 -I -B vm_steps.py ubuntu-run SET OUT KEY=VALUE...        the Ubuntu guest's run.sh
  python3 -I -B vm_steps.py render TEMPLATE OUT lf|crlf KEY=VALUE...   a guest script from its template (@KEY@)

SET is all, or steps joined with commas: main, fresh, repeats, torrent, smoke, triggers, profile, extensions
(the JS pool's device test, plan 2D-14, which all leaves out), cloudstream (the CloudStream runtime's device suite, plan
2F-12, which all leaves out too), catalog (the catalogs' host tests, Ruling 2H-62, which all leaves out too), coreloop
(the core loop's device test, plan 2J-10, which all leaves out too), library (Library's device test with no network,
plan 5A-11, which all leaves out too), goldens and goldencheck (every golden picture drawn,
or compared with its master, on Ubuntu alone, which all leaves out too), compat (the compatibility suite's device run,
plan 2K-8, which all leaves out too), downloads (the real app's downloads, started and killed by a test beside it, plan
5B, which all leaves out too), apptests (the app's host tests that need the guest's own system, plan 6E-5a, which
all leaves out too), takeover (what version 2 left on this system, taken over by the running app, and the importer's own
test over the same files, plan 7E-1, which all leaves out too), mpv (the desktop engine's device tests, plan NP-04, which
all leaves out too; mpv-endurance, mpv-memory and mpv-hosts take long and are only named alone), or
rows:ROW+ROW (those rows once more: a rerun; each further rows: in one SET is a repeat, rows2, rows3). One of mpv's
steps can be named alone, for those a round missed: mpv-films, mpv-window. The row lists come from qoe_lib.sh
through the environment: QOE_NOISY, QOE_FRESH, QOE_TORRENT, QOE_STARTS, QOE_TRIGGERS_VM. Any other step
named again in SET is numbered by its occurrence
too, so each keeps its own log: coreloop,smoke,coreloop runs coreloop, smoke and coreloop2 (Ruling 2K-42, m6). Every
app step is built for the preview channel, with
SKYSTREAM_NO_BACKGROUND_UPDATES, and
plays from the Mac's servers on 10.211.55.2; Windows' defines stay inside the .cmd, since cmd splits a batch
argument at '='.

The steps share one identity, so the guest scripts clear its support folder (its database, preferences and extension
files) before every coreloop, takeover, downloads and library step and before the first app step after a coreloop, a
takeover or a downloads step (Ruling 2I-52 (2)). The diagnostics there are kept first, under the round's folder as diag/POSITION-STEP, by the last app step that wrote them, POSITION being its
1-based place among SET's steps, each step that all, fresh, repeats or mpv expands to counted (Ruling 2K-21, M5);
the round fetches them beside the final ones. On Windows a folder still there after the rmdir is deleted once more 10 s
later (Ruling 2K-42, m1). After each clear the run appends whether the folder went to clears.txt in the round's folder,
"before STEP: gone" or "before STEP: left", and the round says each line, and how many came when fewer than SET's
clears (Rulings 2K-21, M1; 2K-42, m2).
"""
import os, re, sys
from collections import namedtuple

HOST = '10.211.55.2'
# The round's ports on HOST, as its script says (vm_lib.sh's vm_ports; Ubuntu's when nothing does): its file server's,
# the two scenario servers', and the first one's TLS 1.3 port, the tls13-only row's (P2 Part 1), for which the round
# puts the run's test CA into the guest's trust store (QOE_TLS_TRUST=vm).
FILES, PORT, PORT2, TLS_PORT = os.environ.get('QOE_VM_PORTS', '8765 18081 18082 18443').split()
SUITE = 'integration_test/player/qoe_test.dart'
# The rows that install SkyStream's own test extension (plan NP-05), and where: the scenario server has it.
EXTENSION_ROWS = {'proxy-interceptor-hls', 'engine-dns'}
ROWS_FIXTURE_ADDRESS = f'http://{HOST}:{PORT}/_fixture/SkyStreamTest.cs3'
ALL = ('main', 'fresh', 'repeats', 'torrent', 'smoke', 'triggers', 'profile')
# The JS pool's device test (plan 2D-14): its own step, named alone, so all stays the player's set. It prints the pool's
# memory baselines and its runaway's figures (JS_POOL_BASELINE, JS_POOL_RUNAWAY), and no QOE line.
EXTENSIONS = 'integration_test/extensions/js_pool_test.dart'
# The CloudStream runtime's device suite (plan 2F-12): a step named alone too. It prints its timings and the engine's
# heap (CS3_RUNTIME), and no QOE line. Its plugin is SkyStream's own test fixture, which the round serves beside the
# guest's files (SERVED), so it starts and stops with the round's other servers (Ruling 2F-80).
CLOUDSTREAM = 'integration_test/cloudstream/cloudstream_runtime_test.dart'
FIXTURE = 'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3'
# Where the suite fetches it: the round's file server.
FIXTURE_ADDRESS = f'http://{HOST}:{FILES}/SkyStreamTest.cs3'
# The core loop's device test (plan 2J-10): a step named alone too. From a fresh install of the test copy's app it adds
# each system's extensions, searches, opens a title and plays, and prints its CORE_LOOP line, and no QOE line. Its
# CloudStream cases install SkyStream's own test fixture from the round's file server, as the cloudstream step's
# suite does, so the round serves the fixture for it too (SERVED). Its seventh case plays a real title from the fetched
# set (plan 2K-16; Ruling 2K-21): when the tree holds build/compat/fetched.json, vm_lib.sh's vm_compat_set exports
# QOE_COMPAT_SET=1, and the round serves the set for it too, after the fixture (served), and tells it where, the compat
# step's address (defines). Without it the core loop runs as before, and prints its real skip.
CORELOOP = 'integration_test/core_loop/core_loop_test.dart'
# Library's device test (plan 5A-11): a step named alone too. It writes a library of its own, with films on the disk, plays
# two episodes, deletes, undoes and clears, and takes everything off again. It refuses every connection that would leave the
# guest, so the round serves nothing for it. It needs an app without downloads, bookmarks and history: the run clears
# before it, and not after. It prints a LIBRARY-CORE line, and no QOE line.
LIBRARY = 'integration_test/library/library_core_test.dart'
# The compatibility suite's device run (plan 2K-8; Ruling 2K-21): a step named alone too. Its container is its own,
# over a temporary support folder, so it needs no fresh install and clears nothing itself; it is an app step all the
# same, so after a coreloop step the run clears before it, as before any app step. Its rows take SkyStream's own test
# fixture and the fetched set from the round's file server (SERVED). It prints a COMPAT line a row and its
# COMPAT_SUMMARY line, and no QOE line.
COMPAT = 'integration_test/compat/compat_test.dart'
# The fetched set: the folder dart run tool/compat/fetch.dart fetch writes, flat, its fetched.json last; and the address
# the suite reads it at, since the round serves the folder whole by its name. A build/compat with no fetched.json starts
# no round that serves it (vm_lib.sh's vm_serve_files): a fetch that stopped short leaves part of a set without one. A
# coreloop step asks for it only when fetched.json is there (QOE_COMPAT_SET): that refusal is the compat step's alone.
FETCHED = 'build/compat'
FETCHED_ADDRESS = f'http://{HOST}:{FILES}/compat'
# What the round serves for a step besides the guest's files, by the step's file, which a numbered repeat keeps (Ruling
# 2K-42, m6): repository paths, each served by its name, a folder whole. A coreloop step's fixture is followed by the
# fetched set when QOE_COMPAT_SET=1 (served).
SERVED = {CLOUDSTREAM: (FIXTURE,), CORELOOP: (FIXTURE,), COMPAT: (FIXTURE, FETCHED)}
# The catalogs' host tests (Ruling 2H-62): a step named alone too. flutter test with no device, in
# packages/sky_extensions, on the guest's own file system, so the commit's renames, the archive's folders and the
# sweeps meet NTFS and ext4. It prints the test runner's lines, and no QOE line.
CATALOG = ('test/catalog/catalog_batch_test.dart', 'test/catalog/sky_archive_test.dart',
           'test/catalog/skystream_catalog_test.dart', 'test/catalog/cloudstream_catalog_test.dart')
# The app's host tests whose answer depends on the guest's own system (plan 6E-5a): a step named alone too. flutter test
# with no device, in the app's folder. The settings folder's test sets modes with the guest's own chmod on its own file
# system, and asks the settings' own plugins where they write on Linux. The Discord status speaks with a stand-in over the
# guest's own socket or pipe. It prints the test runner's lines, and no QOE line.
APP_TESTS = ('test/app/bootstrap/settings_folder_test.dart', 'test/app/discord/discord_line_test.dart',
             'test/app/discord/windows_pipe_real_test.dart')
# The takeover from version 2 (plan 7E-1): two steps, named alone too. The app starts over the files a released version
# wrote, which the test puts where that version kept them on this system, so it needs a fresh install, as the core loop
# does. The files are in the test copy, and the app is told where (defines). It prints a RELEASED-INSTALL line, and no QOE
# line. Before it, the importer's own test over the same files of all three releases, with no device, in
# packages/sky_data: every field, on the guest's own file system.
TAKEOVER = 'integration_test/import/released_install_test.dart'
RELEASED_TEST = 'test/import/released_test.dart'
RELEASED = ('packages', 'sky_data', 'test', 'import', 'released')
# The real app's downloads (plan 5B, section 8): a step named alone too. flutter test with no device, in the app's folder;
# the test builds the app with its remote control, serves it films from the guest itself, starts it and kills it, and
# asks for each file to the byte. It needs an app without downloads. It prints a ROUND line a step, and no QOE line.
DOWNLOADS = 'tool/library/desktop_round_test.dart'
# The steps whose test needs a fresh install, and leaves one that no other step should meet (clears).
FRESH_INSTALL = (CORELOOP, TAKEOVER, DOWNLOADS)
# The desktop engine's device tests (plan NP-04): steps named alone too, in the example app of packages/sky_player_mpv,
# with the engine's own window on the guest's screen. As the app itself, the bundle takes the libmpv in the package's
# PREBUILT folder, which the tree has to hold: git ignores it, and tool/fetch_libmpv.sh fills it. They play from the
# round's first scenario server and print an NP04 line a check, and no QOE line.
MPV = ('dev_mode', 'window', 'two_windows', 'rules', 'acceptance', 'outage', 'lists', 'films')
# Three more take long, so `mpv` leaves them out and they are named alone: `endurance`, a quarter of an hour, a whole film
# and twenty films in one player with the app's open files counted; `memory`, three minutes, what ten players leave behind;
# `hosts`, half an hour, a film from each of nineteen kinds of servers.
MPV_LONG = ('endurance', 'memory', 'hosts')
# And the package's own tests that ask the guest's system itself, with no device: Windows' windows and its keyboard.
MPV_SYSTEM = ('test/window/user32_window_test.dart', 'test/osd_host/win32_keyboard_test.dart')

# The golden pictures: two steps named alone too, Ubuntu's, since goldens run on ARM Linux only. tool/goldens.sh runs them
# and finds their tests by itself, so no list is kept here; its argument is the step's FILE. `goldens` draws every master
# into the guest's test copy, `goldencheck` compares with the masters the tree holds. The run packs what they leave for
# ubuntu-round.sh to bring back (_goldens_pack). They print the test runner's lines, and no QOE line.
DRAW = '--update-goldens'

# The player in the desktop engine's window (plan NP-08, Task 27): a step named alone too. The app itself plays two
# episodes from the round's first scenario server and is worked by key and mouse. It prints a WINDOW line a check and its
# pictures as text (vm/shots.py makes files of them), and no QOE line.
PLAYER_WINDOW = 'integration_test/player/player_window_test.dart'
# The secure store's file, held by another process (Windows only): named alone.
HELD_SECRETS = 'integration_test/settings/held_secrets_trial.dart'
# Factory Reset, tried and cut off at each of its steps (plan 6F, section 8): named alone. Built under an identity of the
# trial's own (QOE_UBU_APP_ID, QOE_WIN_COMPANY = dev.akash.skystream.resettrial; it refuses any other).
RESET = 'integration_test/settings/factory_reset_trial.dart'
RESET_DRIVER = 'integration_test/settings/reset_trial.dart'
# The sign-ins on an Ubuntu whose secure store takes nothing (plan 6E, section 9): without a secret service, and with
# the login keyring locked, which this session's is afterwards: named alone and last.
PLAIN_COPIES = 'integration_test/settings/plain_copies_trial.dart'

# DIR: app (the tree), mpv (the sky_player_mpv package's example), mpv-own (that package itself), extensions
# (packages/sky_extensions) or data (packages/sky_data); KIND: test, profile, host (flutter test with no device; FILE then names its test files,
# joined with spaces) or goldens (tool/goldens.sh, FILE its argument; Ubuntu alone).
Step = namedtuple('Step', 'name dir file kind only skip')

# What mpv runs, in its order, and the long ones; each can be named alone too.
_MPV_STEPS = tuple(Step(f'mpv-{f}', 'mpv', f'integration_test/{f}_test.dart', 'test', '', '') for f in MPV) + (
    Step('mpv-system', 'mpv-own', ' '.join(MPV_SYSTEM), 'host', '', ''),)
_MPV_LONG_STEPS = tuple(Step(f'mpv-{f}', 'mpv', f'integration_test/{f}_test.dart', 'test', '', '') for f in MPV_LONG)

# Where each DIR is under the test copy, its parts joined with the guest's separator.
_DIRS = {'app': (), 'extensions': ('packages', 'sky_extensions'), 'data': ('packages', 'sky_data'),
         'mpv': ('packages', 'sky_player_mpv', 'example'),
         'mpv-own': ('packages', 'sky_player_mpv')}


def _cd(root, step, sep):
    """The guest's cd to STEP's folder under ROOT."""
    return sep.join((root,) + _DIRS[step.dir])


def steps(spec, env=os.environ):
    """SET's steps, in order. A step named again is numbered by its occurrence, as rows are, so each keeps its own log
    (Ruling 2K-42, m6): coreloop,smoke,coreloop,smoke runs coreloop, smoke, coreloop2 and smoke2. A set with no repeat
    keeps every name. What a step's kind decides reads its file or kind, never its name (clears, served, defines)."""
    seen, out = {}, []
    for s in _steps(spec, env):
        seen[s.name] = seen.get(s.name, 0) + 1
        out.append(s if seen[s.name] == 1 else s._replace(name=f'{s.name}{seen[s.name]}'))
    return out


def _steps(spec, env):
    out = []
    for part in spec.split(','):
        if part == 'all':
            out += _steps(','.join(ALL), env)
        elif part == 'main':
            out.append(Step('main', 'app', SUITE, 'test', '', env['QOE_FRESH']))
        elif part == 'fresh':
            out += [Step(f'fresh-{row}', 'app', SUITE, 'test', row, '') for row in env['QOE_FRESH'].split(',')]
        elif part == 'repeats':
            out += [Step(f'rep{i}', 'app', SUITE, 'test', env['QOE_NOISY'], '') for i in (1, 2)]
        elif part == 'torrent':
            out.append(Step('torrent', 'app', SUITE, 'test', env['QOE_TORRENT'], ''))
        elif part == 'smoke':
            out.append(Step('smoke', 'app', SUITE, 'test', 'smoke', ''))
        elif part == 'triggers':
            out.append(Step('triggers', 'app', SUITE, 'test', env['QOE_TRIGGERS_VM'], ''))
        elif part == 'mpv':
            out += _MPV_STEPS
        elif part.startswith('mpv-'):
            those = _MPV_STEPS + _MPV_LONG_STEPS
            named = [s for s in those if s.name == part]
            if not named:
                raise SystemExit(f'unknown step {part!r}: {", ".join(s.name for s in those)}')
            out += named
        elif part == 'profile':
            out.append(Step('profile', 'app', SUITE, 'profile', env['QOE_STARTS'], ''))
        elif part == 'extensions':
            out.append(Step('extensions', 'app', EXTENSIONS, 'test', '', ''))
        elif part == 'cloudstream':
            out.append(Step('cloudstream', 'app', CLOUDSTREAM, 'test', '', ''))
        elif part == 'catalog':
            out.append(Step('catalog', 'extensions', ' '.join(CATALOG), 'host', '', ''))
        elif part == 'coreloop':
            out.append(Step('coreloop', 'app', CORELOOP, 'test', '', ''))
        elif part == 'library':
            out.append(Step('library', 'app', LIBRARY, 'test', '', ''))
        elif part == 'goldens':
            out.append(Step('goldens', 'app', DRAW, 'goldens', '', ''))
        elif part == 'goldencheck':
            out.append(Step('goldencheck', 'app', '', 'goldens', '', ''))
        elif part == 'compat':
            out.append(Step('compat', 'app', COMPAT, 'test', '', ''))
        elif part == 'downloads':
            out.append(Step('downloads', 'app', DOWNLOADS, 'host', '', ''))
        elif part == 'player-window':
            out.append(Step('player-window', 'app', PLAYER_WINDOW, 'test', '', ''))
        elif part == 'heldsecrets':
            out.append(Step('heldsecrets', 'app', HELD_SECRETS, 'test', '', ''))
        elif part in ('heldcut-write', 'heldcut-delete', 'heldcut-check'):
            out.append(Step(part, 'app', HELD_SECRETS, 'test', part[8:], ''))
        elif part == 'takeover':
            out += [Step('takeover-files', 'data', RELEASED_TEST, 'host', '', ''),
                    Step('takeover', 'app', TAKEOVER, 'test', '', '')]
        elif part == 'apptests':
            out.append(Step('apptests', 'app', ' '.join(APP_TESTS), 'host', '', ''))
        elif part == 'plaincopies':
            out.append(Step('plaincopies', 'app', PLAIN_COPIES, 'copies', '', ''))
        elif part == 'secondstart':
            out.append(Step('secondstart', 'app', 'lib/main.dart', 'second', '', ''))
        elif part == 'resettrial':
            out.append(Step('resettrial', 'app', RESET, 'trial', '', ''))
        elif re.fullmatch(r'resettrial:[a-z-]+(\+[a-z-]+)*', part):
            # Some of its cuts alone, by the names in RESET_DRIVER.
            out.append(Step('resettrial', 'app', RESET, 'trial', part.split(':')[1].replace('+', ' '), ''))
        elif part.startswith('rows:') and re.fullmatch(r'[A-Za-z0-9@-]+(\+[A-Za-z0-9@-]+)*', part[5:]):
            # The same rows again in one round are repeats: rows2, rows3, each with its own log.
            n = sum(1 for s in out if s.name.startswith('rows'))
            out.append(Step('rows' if n == 0 else f'rows{n + 1}', 'app', SUITE, 'test', part[5:].replace('+', ','),
                            ''))
        else:
            raise SystemExit(f'unknown step {part!r}: all, {", ".join(ALL)}, extensions, cloudstream, catalog, coreloop, '
                             'library, goldens, goldencheck, compat, downloads, apptests, takeover, mpv, player-window, '
                             'or rows:ROW+ROW')
    return out


def _runs_app(step):
    """Whether STEP runs the app's own build on the round's identity, and so writes its support folder: a device step
    (test or profile) in the app's folder, and the downloads' test, which starts the app itself. Another host step runs no
    app, and mpv's tests run their example's own."""
    return step.dir == 'app' and (step.kind in ('test', 'profile') or step.file == DOWNLOADS)


def clears(steps):
    """Where a run clears the identity's support folder (Ruling 2I-52 (2)): {index of a step it clears before: the
    folder it keeps the diagnostics in first, POSITION-STEP for the last app step before it, or None when no app step
    ran}. POSITION is that step's 1-based place among SET's steps, each step that all, fresh, repeats, takeover or mpv
    expands to counted, so a set naming a step twice keeps each one's apart: by the name alone, the second core loop's
    diagnostics went into the first's folder, nested (Ruling 2K-21, M5).

    The steps share one identity. The core loop, the takeover and the downloads need a fresh install by their own contract
    (FRESH_INSTALL), so the folder is cleared before each of their steps, and before every library step, which needs an app
    without a library. The core loop cleans nothing up either: on the Windows round of 2026-11-21 it left SkyStream's
    template installed, serving its own WAV's address, and the smoke's recipe found it there and played that dead
    address. So the folder is cleared again before the first app step after one. The run's XDG cache is not the
    identity's support folder."""
    out, last, dirty = {}, None, False
    for i, s in enumerate(steps):
        fresh = s.file in FRESH_INSTALL
        if fresh or s.file == LIBRARY or (dirty and _runs_app(s)):
            out[i] = last
            dirty = fresh
        if _runs_app(s):
            last = f'{i + 1}-{s.name}'
    return out


def kept(steps):
    """The folders a run keeps diagnostics in before its clears, in order, each POSITION-STEP (clears): the round
    fetches each one's files as NAME-POSITION-STEP-diag-FILE."""
    return [keep for keep in clears(steps).values() if keep is not None]


def served(spec, env=os.environ):
    """The repository's paths the round serves for SET's steps besides the guest's files, each once, in step order: a
    file, or a folder it serves whole (SERVED). A coreloop step's fixture is followed by the fetched set when ENV holds
    QOE_COMPAT_SET=1 (_compat_set), as for the compat step."""
    out = []
    for s in steps(spec, env):
        paths = SERVED.get(s.file, ())
        if s.file == CORELOOP and _compat_set(env):
            paths += (FETCHED,)
        out += [f for f in paths if f not in out]
    return out


def _compat_set(env):
    """Whether ENV says the round serves the fetched set to a coreloop step: QOE_COMPAT_SET=1, which vm_lib.sh's
    vm_compat_set exports when the tree holds build/compat/fetched.json, and unsets otherwise (Ruling 2K-21)."""
    return env.get('QOE_COMPAT_SET') == '1'


def defines(step, quote, tree='', sep='/'):
    """STEP's defines, each value that holds a list in QUOTE. TREE is the test copy as the guest's script names it, with
    the guest's SEP between folders: the takeover's app reads its files there."""
    if step.dir == 'mpv':
        return f' --dart-define=QOE_HOST={HOST} --dart-define=QOE_PORT={PORT}'
    if step.dir != 'app':
        return ''
    # The preview channel (plan 2A): a desktop build of this tree names its channel or stops at CMake.
    out = ['--dart-define=SKYSTREAM_CHANNEL=preview', '--dart-define=QOE_E2E=true', f'--dart-define=QOE_HOST={HOST}',
           f'--dart-define=QOE_PORT={PORT}', f'--dart-define=QOE_PORT2={PORT2}',
           '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true', f'--dart-define=QOE_TLS_PORT={TLS_PORT}',
           '--dart-define=QOE_TLS_TRUST=vm']
    if step.file == CLOUDSTREAM:
        # The suite runs, and fetches the fixture from the round's file server on the Mac (Ruling 2F-80).
        out += ['--dart-define=CS3_E2E=true', f'--dart-define=CS3_TEST_EXTENSION={FIXTURE_ADDRESS}']
    elif step.file == CORELOOP:
        # Its CloudStream cases install the fixture from the round's file server on the Mac (Ruling 2F-80), and its
        # seventh case reads the fetched set there when the round serves it, which the round's environment says (served;
        # Ruling 2K-21).
        out.append(f'--dart-define=CS3_TEST_EXTENSION={FIXTURE_ADDRESS}')
        if _compat_set(os.environ):
            out.append(f'--dart-define=COMPAT_SET={FETCHED_ADDRESS}')
    elif step.file == COMPAT:
        # The suite runs, and takes the fixture and the fetched set from the round's file server on the Mac (Ruling
        # 2K-21).
        out += ['--dart-define=COMPAT_E2E=true', f'--dart-define=CS3_TEST_EXTENSION={FIXTURE_ADDRESS}',
                f'--dart-define=COMPAT_SET={FETCHED_ADDRESS}']
    elif step.file == TAKEOVER:
        out.append(f'--dart-define=RELEASED_FILES={sep.join((tree,) + RELEASED)}')
    elif step.file == SUITE and EXTENSION_ROWS & set((step.only or '').split(',')):
        out.append(f'--dart-define=CS3_TEST_EXTENSION={ROWS_FIXTURE_ADDRESS}')
    if step.file == HELD_SECRETS and step.only:
        out.append(f'--dart-define=HELD_SECRETS_CUT={step.only}')
    out += [f'{quote}--dart-define={k}={v}{quote}' for k, v in (('QOE_ONLY', step.only), ('QOE_SKIP', step.skip))
            if v]
    return ' ' + ' '.join(out)


def windows_run(steps, p):
    """The steps as one .cmd, run hidden in the user's session: each step's output in %T%\\STEP.log, ending with its
    EXIT. A space always comes before a redirection: cmd reads a digit just before > as a stream number.

    It runs no step on a test copy that isn't the test identity's: unless windows\\CMakeLists.txt names its exe, and
    windows\\runner\\Runner.rc its company, whose folder the clears delete (Ruling 2K-21). windows-round.sh has already
    refused, on the Mac, an exe or company that is no test name (skystream_..., dev.akash.skystream....) or that the
    tree's own CMakeLists.txt or Runner.rc holds (Ruling 2K-42, I1), so only the setup's rewrites can put them there.
    It says it started only once both guards let it, as Ubuntu's does (Ruling 2K-42, m4)."""
    if any(s.kind == 'goldens' for s in steps):
        raise SystemExit('goldens and goldencheck are steps of the Ubuntu VM: goldens run on ARM Linux only')
    lines = ['@echo off',
             "rem A QoE round's steps on the Windows VM, made by windows-round.sh for this round.",
             f"set PATH={p['FLUTTER']}\\bin;%PATH%", f"set JAVA_HOME={p['JAVA']}", f"set T={p['T']}",
             'if not exist %T%\\tmp mkdir %T%\\tmp', 'set TEMP=%T%\\tmp', 'set TMP=%T%\\tmp',
             'if exist %T%\\done.txt del %T%\\done.txt', 'cd /d %T%\\skystream',
             f"findstr /C:\"{p['EXE']}\" windows\\CMakeLists.txt > nul || "
             "(echo not the test identity > %T%\\started.txt & exit /b 1)",
             f"findstr /C:\"{p['COMPANY']}\" windows\\runner\\Runner.rc > nul || "
             "(echo not the test identity > %T%\\started.txt & exit /b 1)",
             'echo started > %T%\\started.txt']
    cleared = clears(steps)
    for i, s in enumerate(steps):
        log = f'%T%\\{s.name}.log'
        lines.append(f'echo {s.name} > %T%\\progress.txt')
        if i in cleared:
            lines += _windows_clear(s.name, cleared[i], p)
        lines.append('cd /d ' + _cd('%T%\\skystream', s, '\\'))
        target = s.file.replace('/', '\\')
        if s.kind == 'profile':
            lines.append(f'call flutter drive --profile -d windows --driver test_driver\\integration_test.dart '
                         f'--target {target}{defines(s, chr(34))} > {log} 2>&1')
        elif s.kind == 'host':
            lines.append(f'call flutter test {target} > {log} 2>&1')
        elif s.file in (PLAYER_WINDOW, SUITE, CORELOOP, LIBRARY):
            # They bring the app's own binding along, and flutter test would have made one before it: a film in a window
            # of its own hides the app's, and only that binding goes on without it.
            lines.append(f'call flutter drive -d windows --driver test_driver\\integration_test.dart '
                         f'--target {target}{defines(s, chr(34))} > {log} 2>&1')
        elif s.kind == 'second':
            lines += [f'call flutter build windows --profile --dart-define=SKYSTREAM_CHANNEL=preview '
                      f'--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true > {log} 2>&1',
                      f"for /r build\\windows %%f in ({p['EXE']}.exe) do if exist \"%%f\" echo %%f> %T%\\second.txt",
                      'set /p TR=<%T%\\second.txt',
                      'copy /y "%TR%" nul > nul',
                      # A short way for the Run window: Win+R, then this one word.
                      'echo @start "" "%TR%" > %T%\\again.cmd',
                      'start "" "%TR%"',
                      'ping -n 25 127.0.0.1 > nul',
                      'start "" notepad.exe',
                      'ping -n 5 127.0.0.1 > nul',
                      'echo ready > %T%\\ready.txt',
                      'for /l %%i in (1,1,150) do if not exist %T%\\over ping -n 11 127.0.0.1 > nul',
                      f"taskkill /F /IM {p['EXE']}.exe > nul 2>&1",
                      'taskkill /F /IM notepad.exe > nul 2>&1',
                      # 1 when nothing was built: then nothing was there to look at.
                      f'if exist "%TR%" (echo EXIT 0 >> {log}) else (echo EXIT 1 >> {log})']
            continue
        elif s.kind == 'trial':
            driver = RESET_DRIVER.replace('/', '\\')
            lines += [f'call flutter build windows --profile -t {target} --dart-define=SKYSTREAM_CHANNEL=preview '
                      f'> {log} 2>&1',
                      f"for /r build\\windows %%f in ({p['EXE']}.exe) do if exist \"%%f\" echo %%f> %T%\\trialexe.txt",
                      'set /p TR=<%T%\\trialexe.txt',
                      f'call dart {driver} "%TR%" %T%\\trial {s.only} >> {log} 2>&1',
                      'set RC=%ERRORLEVEL%',
                      f'type %T%\\trial\\*.log >> {log} 2>&1',
                      f'echo EXIT %RC% >> {log}']
            continue
        else:
            told = defines(s, chr(34), '%T%\\skystream', '\\')
            lines.append(f'call flutter test {target} -d windows{told} > {log} 2>&1')
        lines.append(f'echo EXIT %ERRORLEVEL% >> {log}')
    lines.append('echo done > %T%\\done.txt')
    return '\r\n'.join(lines) + '\r\n'


def _windows_clear(step, keep, p):
    """The Windows run's lines that clear the identity's support folder before STEP (clears): the round's own build
    stopped if it is still up, since a file it holds open would stay; the diagnostics moved to %T%\\diag\\KEEP when
    an app step wrote them; then the folder gone, with cmd's rmdir, never Remove-Item. A file another process holds
    survives rmdir, and right after a core loop CloudStream's engine, a child of the app, not the exe stopped here, may
    hold files there for up to 5 s: so a folder still there is deleted once more, 10 s later, and nothing else is
    stopped (Ruling 2K-42, m1). Last, whether it went, in %T%\\clears.txt (Ruling 2K-21, M1). The words before each
    record's redirection end in a letter, not a digit, so no space comes before it, and the line holds none at its
    end."""
    support = f"{p['HOME']}\\AppData\\Roaming\\{p['COMPANY']}\\SkyStream Preview"
    out = ["rem The identity's support folder cleared for a fresh install: Ruling 2I-52, part 2.",
           f"taskkill /F /IM {p['EXE']}.exe > nul 2>&1"]
    if keep:
        out += ['if not exist %T%\\diag mkdir %T%\\diag',
                f'if exist "{support}\\diagnostics" move "{support}\\diagnostics" "%T%\\diag\\{keep}" > nul']
    out += [f'if exist "{support}" rmdir /s /q "{support}"',
            f'if exist "{support}" (ping -n 11 127.0.0.1 > nul & rmdir /s /q "{support}")',
            f'if exist "{support}" (echo before {step}: left>> %T%\\clears.txt) '
            f'else (echo before {step}: gone>> %T%\\clears.txt)']
    return out


def _x11():
    """The Ubuntu run's lines that send its apps through XWayland, for QOE_X11=1 in the round's environment: GTK takes
    X11, and mpv, which looks at WAYLAND_DISPLAY, does too."""
    return 'export GDK_BACKEND=x11\nunset WAYLAND_DISPLAY\n' if os.environ.get('QOE_X11') == '1' else ''


def ubuntu_run(steps, p):
    """The steps as one script, run detached in the GNOME session: flutter test dies 5 s in on this VM, so each step
    runs under flutter run, stopped once the tests report; each step's output in $T/STEP.log, ending with its EXIT."""
    head = f'''#!/bin/bash
# A QoE round's steps on the Ubuntu VM, made by ubuntu-round.sh for this round. As {p['USER']} in the GNOME session,
# with data, cache and temp folders of the run's own.
T={p['T']}
export PATH={p['FLUTTER']}/bin:$PATH
unset JAVA_HOME
mkdir -p $T/xdg $T/cache $T/tmp
export XDG_DATA_HOME=$T/xdg XDG_CACHE_HOME=$T/cache TMPDIR=$T/tmp
{_x11()}cd $T/skystream
# Every APPLICATION_ID line, production's and the preview's, names the test identity: the preview channel builds
# from the second, so one line alone would not keep the owner's id off this run. Only lines that set it count: the
# file's comments name the call too.
grep -q 'set(APPLICATION_ID "{p['APPID']}")' linux/CMakeLists.txt && ! grep -E '^[[:space:]]*set\\(APPLICATION_ID' linux/CMakeLists.txt | grep -qv '"{p['APPID']}"' || {{ echo 'not the test identity' > $T/started.txt; exit 1; }}
rm -f $T/done.txt
echo started > $T/started.txt
run() {{
  local log=$1 pid start
  shift
  flutter run -d linux "$@" > "$T/$log" 2>&1 < /dev/null &
  pid=$! start=$(date +%s)
  until grep -q -E 'All tests passed|Some tests failed' "$T/$log" || ! kill -0 $pid 2> /dev/null ||
    [ $(($(date +%s) - start)) -gt 5100 ]; do sleep 3; done
  sleep 3
  kill $pid 2> /dev/null
  pkill -f "$T/skystream/build/linux/" 2> /dev/null
  pkill -f "$T/skystream/packages/sky_player_mpv/example/build/linux/" 2> /dev/null
  # flutter run writes the log at its own offset: its last words after the kill landed on an EXIT line appended at
  # once (P1 Part 5's Ubuntu round), so the EXIT waits for it to end, 30 s at most.
  for _ in $(seq 30); do kill -0 $pid 2> /dev/null || break; sleep 1; done
  kill -9 $pid 2> /dev/null
  wait $pid 2> /dev/null
  if grep -q 'All tests passed' "$T/$log"; then echo 'EXIT 0' >> "$T/$log"; else echo 'EXIT 1' >> "$T/$log"; fi
}}
'''
    body = []
    cleared = clears(steps)
    for i, s in enumerate(steps):
        body.append(f'echo {s.name} > $T/progress.txt')
        if i in cleared:
            body += _ubuntu_clear(s.name, cleared[i], p)
        body.append('cd ' + _cd('$T/skystream', s, '/'))
        if s.kind == 'host':
            # No device, so no flutter run: flutter test itself, its EXIT its own.
            body.append(f'flutter test {s.file} > $T/{s.name}.log 2>&1 < /dev/null; '
                        f'echo "EXIT $?" >> $T/{s.name}.log')
        elif s.kind == 'second':
            apps = '$HOME/.local/share/applications'
            entry = ('[Desktop Entry]\\nType=Application\\nName=Zsecond\\nExec=env XDG_DATA_HOME=%s/xdg XDG_CACHE_HOME=%s/cache '
                     'TMPDIR=%s/tmp %s\\nStartupNotify=true\\n')
            body += [f'flutter build linux --profile --dart-define=SKYSTREAM_CHANNEL=preview '
                     f'--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true > $T/{s.name}.log 2>&1 < /dev/null',
                     'tr=$PWD/$(find build/linux -path "*/profile/bundle/*" -name skystream -type f -perm -u+x | head -1)',
                     f'mkdir -p {apps}',
                     # Not the app's own entry: GNOME would bring a window it knows forward by itself, and start nothing.
                     f"printf '{entry}' \"$T\" \"$T\" \"$T\" \"$tr\" > {apps}/zsecond.desktop",
                     # A slow VM repeats a key that is held, and a word typed into the search comes out wrong.
                     'rep=org.gnome.desktop.peripherals.keyboard; was=$(gsettings get $rep repeat)',
                     'gsettings set $rep repeat false',
                     f'"$tr" >> $T/{s.name}.log 2>&1 < /dev/null &',
                     'first=$!',
                     'sleep 20',
                     '(gnome-text-editor --standalone || gnome-terminal || nautilus --new-window) > /dev/null 2>&1 < /dev/null &',
                     'sleep 5',
                     'echo ready > $T/ready.txt',
                     'for _ in $(seq 150); do [ -e $T/over ] && break; sleep 10; done',
                     f'cat "$T/xdg/{p["APPID"]}/diagnostics/app.log" >> $T/{s.name}.log 2> /dev/null',
                     'kill $first 2> /dev/null; pkill gnome-text-edit 2> /dev/null; gsettings set $rep repeat "$was"',
                     f'rm -f {apps}/zsecond.desktop',
                     # 1 when nothing was built: then nothing was there to look at.
                     f'[ -f "$tr" ]; echo "EXIT $?" >> $T/{s.name}.log']
        elif s.kind == 'copies':
            log, home = f'$T/{s.name}.log', f'$T/xdg/{p["APPID"]}'
            # Each launch is ended once the trial has said its last word: the app doesn't leave by itself.
            body += [f'flutter build linux --profile -t {s.file} --dart-define=SKYSTREAM_CHANNEL=preview '
                     f'--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true > {log} 2>&1 < /dev/null',
                     'tr=$PWD/$(find build/linux -path "*/profile/bundle/*" -name skystream -type f -perm -u+x | head -1)',
                     # A session bus that starts nobody: no org.freedesktop.secrets, however it is installed.
                     "printf '%s' '<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy "
                     'context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/>'
                     "<allow own=\"*\"/></policy></busconfig>' > $T/bus.conf",
                     'launch() { local n=$1; shift',
                     '  COPIES_LAUNCH=${n##*-} COPIES_LOG=$T/copies-$n.txt "$@" "$tr" > $T/copies-$n.out 2>&1 < /dev/null & local pid=$!',
                     '  for _ in $(seq 300); do grep -q "^COPIES end" $T/copies-$n.txt 2> /dev/null && break; '
                     'kill -0 $pid 2> /dev/null || break; sleep 1; done',
                     '  sleep 3; pkill -f "$tr" 2> /dev/null; sleep 2',
                     f'  {{ echo "##### $n"; cat $T/copies-$n.txt; tail -40 $T/copies-$n.out; }} >> {log} 2>&1; }}',
                     f'rm -rf {home}; for n in none-1 none-2; do launch $n dbus-run-session --config-file=$T/bus.conf --; done',
                     f'rm -rf {home}; gdbus call --session --dest org.freedesktop.secrets --object-path '
                     '/org/freedesktop/secrets --method org.freedesktop.Secret.Service.Lock '
                     f'"[objectpath \'/org/freedesktop/secrets/collection/login\']" >> {log} 2>&1',
                     'export COPIES_FEW=1; for n in locked-1 locked-2; do launch $n env; done; unset COPIES_FEW',
                     f'[ "$(cat $T/copies-*.txt | grep -c "^COPIES end 0 wrong")" = 4 ]; echo "EXIT $?" >> {log}']
        elif s.kind == 'trial':
            body += [f'flutter build linux --profile -t {s.file} --dart-define=SKYSTREAM_CHANNEL=preview '
                     f'> $T/{s.name}.log 2>&1 < /dev/null',
                     'tr=$(find build/linux -path "*/profile/bundle/*" -name skystream -type f -perm -u+x | head -1)',
                     f'if [ -n "$tr" ]; then dart {RESET_DRIVER} "$PWD/$tr" $T/trial {s.only} >> $T/{s.name}.log 2>&1 < /dev/null; '
                     f'rc=$?; for f in $T/trial/*.log; do echo "##### $f"; cat "$f"; done >> $T/{s.name}.log; '
                     f'echo "EXIT $rc" >> $T/{s.name}.log; else echo "EXIT 1" >> $T/{s.name}.log; fi']
        elif s.kind == 'goldens':
            body.append(f'{" ".join(filter(None, ("tool/goldens.sh", s.file)))} > $T/{s.name}.log 2>&1 < /dev/null; '
                        f'echo "EXIT $?" >> $T/{s.name}.log')
            ran = {x.file for x in steps[:i + 1] if x.kind == 'goldens'}
            body += _goldens_pack([f for f, by in (('goldens', DRAW), ('failures', '')) if by in ran])
        else:
            mode = ' --profile' if s.kind == 'profile' else ''
            body.append(f'run {s.name}.log{mode} -t {s.file}{defines(s, "", "$T/skystream")}')
    body.append('echo done > $T/done.txt')
    return head + '\n'.join(body) + '\n'


def _ubuntu_clear(step, keep, p):
    """The Ubuntu run's lines that clear the identity's support folder before STEP (clears), the run's
    $XDG_DATA_HOME/APPID: the diagnostics moved to $T/diag/KEEP when an app step wrote them, then the folder gone, then
    whether it went, in $T/clears.txt, as on Windows (Ruling 2K-21, M1). The step before already stopped the app (run's
    pkill)."""
    support = f'$T/xdg/{p["APPID"]}'
    out = ["# The identity's support folder cleared for a fresh install (Ruling 2I-52 (2))."]
    if keep:
        out.append(f'if [ -d "{support}/diagnostics" ]; then mkdir -p "$T/diag" && '
                   f'mv "{support}/diagnostics" "$T/diag/{keep}"; fi')
    out += [f'rm -rf "{support}"',
            f'if [ -e "{support}" ]; then echo "before {step}: left" >> $T/clears.txt; '
            f'else echo "before {step}: gone" >> $T/clears.txt; fi']
    return out


def _goldens_pack(folders):
    """The Ubuntu run's lines after a golden step: what the round's golden steps have left so far, packed for
    ubuntu-round.sh, which reads guest files through prlctl's cat, a text path (2J-23, M8). FOLDERS are the folders beside
    the golden tests that hold it: goldens/ with the masters drawn, failures/ with the images of each picture that
    differed. They go into one tar, $T/goldens.tar, so the round's last pack holds all of it; the tar goes into
    $T/goldens.b64 in base64 on one line; how many PNGs it holds goes into $T/goldens.count; and its byte size and sha256
    into $T/goldens.sum, which the round checks what it reads against (Ruling 2J-55: a read cut inside the last image
    still names every image). With none there, the tar is empty and the count is 0."""
    beside = ' '.join(f'"$d/{f}"' for f in folders)
    return ["# What the golden steps left, for ubuntu-round.sh to bring back: a tar in base64, its PNG count, and its "
            "size and sha256.",
            f"g=$(tool/goldens.sh --list | sed 's|/[^/]*$||' | sort -u | while read -r d; do ls -d {beside} 2> /dev/null; "
            'done | tr "\n" " ")',
            "if [ -n \"$g\" ]; then tar -cf $T/goldens.tar $g; find $g -name '*.png' | wc -l > $T/goldens.count; "
            'else : > $T/goldens.tar; echo 0 > $T/goldens.count; fi',
            'base64 -w0 < $T/goldens.tar > $T/goldens.b64; '
            'echo "$(wc -c < $T/goldens.tar) $(sha256sum < $T/goldens.tar | cut -d \' \' -f 1)" > $T/goldens.sum']


def render(template, params, crlf):
    with open(template) as f:
        text = f.read()
    for key, value in params.items():
        text = text.replace(f'@{key}@', value)
    left = sorted(set(re.findall(r'@[A-Z_]+@', text)))
    if left:
        raise SystemExit(f'{template}: no value for {", ".join(left)}')
    return text.replace('\r\n', '\n').replace('\n', '\r\n') if crlf else text


def main(argv):
    def params(pairs):
        return dict(pair.split('=', 1) for pair in pairs)

    cmd = argv[0]
    if cmd == 'steps':
        for s in steps(argv[1]):
            print('|'.join(s))
        return
    if cmd == 'served':
        for f in served(argv[1]):
            print(f)
        return
    if cmd == 'kept':
        for keep in kept(steps(argv[1])):
            print(keep)
        return
    if cmd == 'clears':
        # How many lines the run's clears.txt should hold, for the round to read it against (Ruling 2K-42, m2).
        listed = steps(argv[1])
        for i in clears(listed):
            print(listed[i].name)
        return
    if cmd in ('windows-run', 'ubuntu-run'):
        text = (windows_run if cmd == 'windows-run' else ubuntu_run)(steps(argv[1]), params(argv[3:]))
    elif cmd == 'render':
        text = render(argv[1], params(argv[4:]), argv[3] == 'crlf')
    else:
        raise SystemExit(__doc__)
    with open(argv[2], 'w', newline='') as f:
        f.write(text)


if __name__ == '__main__':
    main(sys.argv[1:])

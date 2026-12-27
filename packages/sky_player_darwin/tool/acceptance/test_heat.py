#!/usr/bin/env python3
"""python3 -B tool/acceptance/test_heat.py: the run of heat.py with made-up players, and joules.c. Plays nothing."""
import contextlib
import ctypes
import io
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

import heat

HERE = pathlib.Path(__file__).resolve().parent


def reports(*places, state="ready", plays=True, began=0):
    """One every ten seconds."""
    return [(began + 10 * i, {"state": state, "plays": plays, "place": place}) for i, place in enumerate(places)]


class FaultTest(unittest.TestCase):
    """Measured from second 25 to second 55."""

    def fault(self, then, said, decoded=True):
        return heat.fault(then, said, 25, 55, decoded)

    def test_a_film_that_plays_goes_on_with_the_clock(self):
        self.assertIsNone(self.fault("play", reports(0, 9, 19, 29, 39, 49, 59)))
        self.assertIsNone(self.fault("play", reports(0, 7, 17, 28, 38, 47, 57)), "a report says whole seconds")
        self.assertIn("by 20 s in 40 s", self.fault("play", reports(0, 9, 19, 19, 19, 29, 39)), "it stood for half of the time")
        self.assertIn("by 0 s in 40 s", self.fault("play", reports(0, 0, 0, 0, 0, 0, 0)), "it never opened")
        self.assertIn("by 80 s", self.fault("play", reports(0, 9, 19, 29, 39, 49, 99)), "it left something out")

    def test_a_window_that_nobody_can_see_draws_nothing(self):
        said = reports(0, 9, 19, 29, 39, 49, 59)
        for moment, isCovered in ((0, False), (3, True), (6, True)):
            covered = [(at, {**it, "seen": i != moment}) for i, (at, it) in enumerate(said)]
            self.assertEqual(self.fault("play", covered) == "was covered", isCovered, f"at {10 * moment} s")

    def test_a_report_from_both_sides_of_the_measuring_is_needed(self):
        self.assertIn("say", self.fault("play", []))
        self.assertIn("say", self.fault("play", reports(0, 9, 19, 29, 39)), "nothing came behind it")
        self.assertIn("say", self.fault("play", reports(19, 29, 39, 49, 59, began=30)), "nothing came before it")

    def test_a_pause_has_a_picture_and_a_place_that_stands(self):
        self.assertIsNone(self.fault("pause", reports(8, 8, 8, 8, 8, 8, 8, plays=False)))
        for why, said in {
            "it never opened": reports(0, 0, 0, 0, 0, 0, 0, state="opening", plays=False),
            "it stands at its beginning": reports(0, 0, 0, 0, 0, 0, 0, plays=False),
            "it goes on": reports(8, 8, 8, 9, 10, 11, 12, plays=False),
            "it plays": reports(8, 18, 28, 38, 48, 58, 68),
            "it waits for data": reports(8, 8, 8, 8, 8, 8, 8, state="buffering", plays=False),
        }.items():
            self.assertIsNotNone(self.fault("pause", said), why)
        self.assertIn("picture", self.fault("pause", reports(8, 8, 8, 8, 8, 8, 8, plays=False), decoded=False))

    def test_what_is_stopped_had_played(self):
        idle = reports(0, 0, 0, 0, 0, 0, 0, state="idle", plays=False)
        self.assertIsNone(self.fault("stop", idle), "its decoder was at work, and the first report came behind the stop")
        self.assertIn("never played", self.fault("stop", idle, decoded=False))
        self.assertIsNone(self.fault("stop", [*reports(8), *idle[1:]], decoded=False), "it said itself that it played")
        self.assertIsNotNone(self.fault("stop", reports(0, 0, 0, 0, 0, 0, 0, state="failed", plays=False)))
        self.assertIsNotNone(self.fault("stop", reports(0, 9, 19, 29, 39, 49, 59)), "it plays on")


class CompareTest(unittest.TestCase):
    def test_the_middle_values_count_and_the_spread_is_said(self):
        line = heat.compare("film", [100, 110, 400], [50, 60, 55])
        self.assertIn("ours 110 mW (100 to 400)", line)
        self.assertIn("AVPlayer alone 55 mW (50 to 60)", line)
        self.assertIn("+100%", line)
        self.assertNotIn("spread", line)
        self.assertIn("within the spread", heat.compare("film", [100, 120, 110], [90, 110, 100]))

    def test_two_pieces_are_too_few(self):
        line = heat.compare("film", [100, 100], [50, 60, 55, 56])
        self.assertIn("nothing to compare", line)
        self.assertNotIn("%", line)


class Clock:
    """Goes on only where somebody sleeps."""

    def __init__(self):
        self.now, self.strftime = 1000.0, time.strftime

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += max(seconds, 0.01)


class Process:
    pid = 0

    def __init__(self):
        Process.pid += 1
        self.pid = Process.pid

    def poll(self):
        return None

    def kill(self):
        pass

    wait = kill


class RunTest(unittest.TestCase):
    def setUp(self):
        self.clock, self.played, self.ended = Clock(), [], 0
        clock, played, test = self.clock, self.played, self
        self.broken, self.decoders = set(), lambda player: {str(5000 + player.process.pid)}
        # What others take, in percent of a core, by the time; how warm the Mac is; since when somebody is here.
        self.others, self.thermal, self.somebody = (lambda now: 5.0), (lambda now: "nominal"), None
        self.screen = "on"

        class Player(heat.Player):
            """Its film begins at once, and is paused or stopped behind eight seconds, as lib/heat.dart does it."""

            def __init__(self, command, env):
                self.process, self.before, self.decoded = Process(), set(), set()
                self.began, self.then, self.film = clock.now, env["HEAT_DO"], env["HEAT_URL"].split("/", 3)[3]
                self.who = "plain" if len(command) > 1 else "ours"
                played.append((self.who, self.film, self.then))
                test.player = self

            @property
            def said(self):
                return [(self.began + at, self.report(at)) for at in range(10, int(clock.now - self.began) + 1, 10)]

            def report(self, at):
                if (self.who, self.film) in test.broken:
                    return {"state": "opening", "plays": False, "place": 0}
                if self.then == "play":
                    return {"state": "ready", "plays": True, "place": at - 1}
                return {"state": "ready", "plays": False, "place": 8} if self.then == "pause" else {
                    "state": "idle", "plays": False, "place": 0}

            def end(self):
                test.ended += 1

        class Meter:
            """The app and its decoder take 100 mW each, and nothing before they began."""

            def __init__(self, out):
                self.took, self.at = 0.0, clock.now

            def read(self, own):
                used = int((clock.now - (test.player.began if own else 0)) * 1e8)
                return {"at": clock.now, "own": {int(pid): [used, used, 2**20, 0] for pid in own}, "server": 0.0}

            def others(self):
                self.took += (clock.now - self.at) * test.others(clock.now) / 100
                self.at = clock.now
                return {"7": (self.took, "somebody")}

        def output(*command):
            if command[0].endswith("/mac"):
                return f'{{"screen": "{test.screen}", "thermal": "{test.thermal(clock.now)}"}}'
            return ""

        def pids(name):
            return self.decoders(self.player) if (self.player.who, self.player.film) not in self.broken else set()

        def idle():
            return 9999 if test.somebody is None or clock.now < test.somebody else clock.now - test.somebody

        for name, value in {
            "Player": Player, "Meter": Meter, "time": clock, "output": output, "pids": pids, "load": lambda: 9000, "idle": idle,
        }.items():
            patch = mock.patch.object(heat, name, value)
            patch.start()
            self.addCleanup(patch.stop)

    def run_set(self, name="1080p", secs=120):
        with tempfile.TemporaryDirectory() as folder:
            app = pathlib.Path(folder, "app", "example.app")
            app.mkdir(parents=True)
            argv = ["heat.py", folder, "http://origin", str(secs), name]
            with mock.patch("sys.argv", argv), contextlib.redirect_stdout(io.StringIO()), mock.patch("signal.signal"):
                with mock.patch.object(heat.urllib.request, "urlopen") as opened, self.assertRaises(SystemExit) as end:
                    heat.main()
            self.opened = [it.args[0] for it in opened.call_args_list]
            return end.exception.code, pathlib.Path(folder, f"{name}.md").read_text(encoding="utf-8")

    def test_the_two_take_turns(self):
        for name, film in (("1080p", "heat/1080p.mp4"), ("2160p", "heat/2160p_hevc.mp4"), ("channel", "live/index.m3u8")):
            self.played.clear()
            began = self.clock.now
            code, text = self.run_set(name)
            self.assertEqual(code, 0, text)
            self.assertEqual(self.played, [(who, film, "play") for who in ("ours", "plain")] * 4)
            self.assertIn("ours 200 mW (200 to 200), AVPlayer alone 200 mW (200 to 200)", text)
            self.assertLess(self.clock.now - began, 29 * 60, "a script of the quiet window has half an hour")

    def test_a_pause_and_a_stop_have_nothing_beside_them(self):
        code, text = self.run_set("rest")
        self.assertEqual(code, 0, text)
        self.assertEqual(self.played, [("ours", "heat/1080p.mp4", "pause"), ("ours", "heat/1080p.mp4", "stop")])
        self.assertNotIn("compare", text)

    def test_the_channel_outlasts_its_turns(self):
        self.run_set("channel")
        secs = int(self.opened[0].split("secs=")[1])
        self.assertGreater(secs, 12 + 8 * (heat.SETTLE + 120 + 20))

    def test_as_soon_as_somebody_is_here_it_ends_with_what_it_has(self):
        # In the middle of the third film.
        self.somebody = self.clock.now + 550
        code, text = self.run_set()
        self.assertEqual(code, 2)
        self.assertIn("Stopped: somebody is here", text)
        self.assertEqual((len(self.played), self.ended), (3, 3), "its window is closed")
        self.assertLess(self.clock.now - self.somebody, heat.LOOK + 2)
        self.assertEqual(text.count("| 200 |"), 2, "two were through")

    def test_it_begins_only_where_nobody_is_and_the_screen_is_on(self):
        self.somebody = self.clock.now - 30
        self.assertIn("somebody is here", self.run_set()[1])
        self.somebody = None
        for screen in ("off", "locked"):
            self.screen = screen
            self.assertIn(f"Stopped: the screen is {screen}", self.run_set()[1])
        self.assertEqual(self.played, [])

    def test_somebody_who_knows_of_it_may_stay(self):
        self.somebody = self.clock.now - 30
        with mock.patch.dict("os.environ", {"ATTENDED": "1"}):
            self.assertEqual(self.run_set("1080i")[0], 0)

    def test_a_piece_beside_others_counts_for_nothing(self):
        began = self.clock.now
        # The second one of ours. Three are left.
        self.others = lambda now: 30.0 if 450 < now - began < 600 else 5.0
        code, text = self.run_set()
        self.assertEqual(code, 1)
        self.assertEqual(text.count("**wasn't alone**"), 1, text)
        self.assertIn("(somebody 5.0)", text)
        self.assertIn("ours 200 mW", text)

    def test_other_ends_than_beginnings_are_for_information_only(self):
        began = self.clock.now
        self.others = lambda now: 5.0 if now - began < 1400 else 20.0
        self.assertIn("For information only", self.run_set()[1])

    def test_a_warm_mac_cools_down_or_its_piece_counts_for_nothing(self):
        began = self.clock.now
        self.thermal = lambda now: "fair" if 120 < now - began < 150 else "nominal"
        self.assertEqual(self.run_set()[0], 0, "it waited")
        self.thermal = lambda now: "fair"
        text = self.run_set()[1]
        self.assertEqual(text.count("**began on a warm Mac**"), 8)
        self.assertIn("nothing to compare", text)

    def test_a_film_that_never_opened_counts_for_nothing(self):
        self.broken.add(("ours", "heat/1080p.mp4"))
        code, text = self.run_set()
        self.assertEqual(code, 1)
        self.assertIn("- 1080p H.264: nothing to compare", text)

    def test_a_decoder_that_is_replaced_midway_counts(self):
        player = heat.Player([], {"HEAT_DO": "play", "HEAT_URL": "http://origin/film"})
        self.player, began = player, self.clock.now
        self.decoders = lambda _: {"71"} if self.clock.now - began < 85 else {"72"}

        class Meter:
            def read(_, own):
                now, used = self.clock.now - began, {}
                for pid, since, till in ((player.process.pid, 0, 999), (71, 0, 85), (72, 85, 999)):
                    if str(pid) in map(str, own) and since <= now < till:
                        used[pid] = [int((now - since) * 1e8), 0, 0, 0]
                return {"at": self.clock.now, "own": used, "server": 0.0}

            def others(_):
                return {}

        mac = heat.Mac(pathlib.Path("/nowhere"))
        player.settle(mac)
        it = heat.measure(Meter(), mac, player, 120)
        self.assertAlmostEqual(it["app_mw"], 100, delta=1)
        self.assertAlmostEqual(it["decoder_mw"], 100, delta=5, msg="only what it used since it was last looked at is lost")


class Usage(ctypes.Structure):
    """rusage_info_v0, which every later one begins with."""

    _fields_ = [("uuid", ctypes.c_uint8 * 16), *((name, ctypes.c_uint64) for name in (
        "user", "system", "idle_wakeups", "interrupt_wakeups", "pageins", "wired", "resident", "footprint", "start", "exit"))]


def usage(pid):
    it = Usage()
    return it if ctypes.CDLL(None).proc_pid_rusage(int(pid), 0, ctypes.byref(it)) == 0 else Usage()


@unittest.skipUnless(sys.platform == "darwin", "it is for a Mac")
class JoulesTest(unittest.TestCase):
    def test_a_wakeup_is_counted_once(self):
        with tempfile.TemporaryDirectory() as folder:
            tool = f"{folder}/joules"
            subprocess.run(["clang", "-O1", "-o", tool, HERE / "joules.c"], check=True, timeout=60)
            # A new process wakes nothing on a busy Mac, so this asks for the one that woke the most.
            everybody = subprocess.run(["ps", "-axo", "pid="], capture_output=True, text=True).stdout.split()
            pid = max(everybody, key=lambda it: usage(it).idle_wakeups)
            before = usage(pid)
            said = subprocess.run([tool, pid], capture_output=True, text=True, timeout=10).stdout.split()
            after = usage(pid)
        self.assertGreater(before.interrupt_wakeups + before.idle_wakeups, after.interrupt_wakeups, "else this proves nothing")
        self.assertTrue(before.interrupt_wakeups <= int(said[4]) <= after.interrupt_wakeups, said)


if __name__ == "__main__":
    unittest.main()

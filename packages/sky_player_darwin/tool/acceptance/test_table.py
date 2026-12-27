#!/usr/bin/env python3
"""python3 -B tool/acceptance/test_table.py"""
import contextlib
import io
import signal
import tempfile
import unittest
from unittest import mock

import table

LOG = """\
00:00 +0: loading /somewhere/integration_test/suite_test.dart
Building macOS application...
00:00 +0: acceptance: A01 on aether.loopback: a file plays, seeks and ends
flutter: ACCEPT something
00:41 +1: acceptance: A14 on mpv: speed, volume, pause and play
00:52 +1 ~1: recovery: aether.bypass: A16 on aether.bypass: away for 10 seconds
01:20 +1 ~1 -1: recovery: aether.bypass: A16 on aether.bypass: away for 10 seconds [E]
  Expected: true
01:20 +1 ~1 -1: recovery: aether.bypass: A16 on aether.bypass: away for 40 seconds
02:20 +2 ~1 -1: hls: the quality (A03) goes down on a slow line
02:40 +3 ~1 -1: mpv: A06: it plays
02:50 +4 ~1 -1: nothing of the table
02:55 +5 ~1 -1: Some tests failed.
"""


class TableTest(unittest.TestCase):
    def setUp(self):
        self.results = table.Results()
        for line in LOG.splitlines(keepends=True):
            self.results.take(line)

    def test_each_test_has_its_own_result(self):
        self.assertEqual(list(self.results.of.values()), ["passed", "skipped", "failed", "passed", "passed", "passed", "passed"])
        self.assertTrue(self.results.isOver)

    def test_a_cell_is_as_good_as_its_worst_test(self):
        found = table.scenarios(self.results.of)
        self.assertEqual(table.cell(found["A16", "aether.bypass"]), "FAILED (1 of 2)")
        self.assertEqual(table.cell(found["A14", "mpv"]), "skipped")

    def test_a_suite_of_one_route_need_not_name_it(self):
        found = table.scenarios(self.results.of)
        self.assertEqual(found["A03", "aether.bypass"], ["passed"])
        self.assertEqual(found["A06", "mpv"], ["passed"])

    def test_what_nobody_ran_is_missing(self):
        text, missing = table.table(self.results.of, isMac=True)
        self.assertIn("| A01 | passed | n/a | n/a | n/a |", text)
        self.assertIn("| A12 | n/a | n/a | n/a | – |", text)
        self.assertNotIn("A01 on aether.loopback", missing)
        self.assertIn("A14 on mpv", missing, "skipped is not proven")
        self.assertIn("A08 on mpv", missing)
        self.assertNotIn("A01 on aether.software", missing, "never on a Mac")
        self.assertIn("A01 on aether.software", table.table(self.results.of, isMac=False)[1])

    def test_an_app_that_runs_by_itself_says_the_same(self):
        results = table.Results()
        for line in LOG.splitlines(keepends=True):
            results.take("flutter: " + line if line[0].isdigit() else line)
        self.assertEqual(results.of, self.results.of)

    def test_a_simulator_puts_the_time_before_it(self):
        results = table.Results()
        for line in LOG.splitlines(keepends=True):
            results.take("2026-12-22 21:00:00.123 Runner[12:34] flutter: " + line if line[0].isdigit() else line)
        self.assertEqual(results.of, self.results.of)

    def run_app(self, script):
        """What `run_suite` makes of an app that is this script."""
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(table, "command_for", return_value=["bash", "-c", script]):
            with mock.patch.object(table, "ask") as ask, open(f"{folder}/log", "w", encoding="utf-8") as log:
                return *table.run_suite("live", "macos", "/nowhere.app", folder, log), ask

    def test_a_suite_runs_till_its_last_test(self):
        of, why, ask = self.run_app('echo "00:00 +0: $SUITE: one"; echo "HOST leave"; echo "00:01 +1: All tests passed!"; sleep 60')
        self.assertEqual((of, why), ({"live: one": "passed"}, None))
        self.assertEqual(ask.call_args.args[2], "leave")

    def test_an_app_that_dies_says_in_which_test(self):
        of, why, _ = self.run_app('echo "00:00 +0: live: one"; echo "00:01 +1: live: two"')
        self.assertEqual(of, {"live: one": "passed", "live: two": "failed"})
        self.assertEqual(why, "the app ended in: live: two")

    def test_an_app_that_says_nothing_more_is_ended(self):
        with mock.patch.object(table, "SILENCE", 1):
            signal.signal(signal.SIGALRM, table.silent)
            of, why, _ = self.run_app('echo "00:00 +0: live: one"; sleep 60')
        self.assertEqual(of, {"live: one": "failed"})
        self.assertIn("nothing came", why)

    def test_an_app_that_says_nothing_at_all_is_ended_too(self):
        with mock.patch.object(table, "SILENCE", 1):
            signal.signal(signal.SIGALRM, table.silent)
            of, why, _ = self.run_app("sleep 5")
        self.assertEqual(of, {})
        self.assertIn("nothing came", why)
        self.assertIn("its start", why)

    def exit_code(self, of, why=None):
        """What `main` ends with when this is what became of the tests."""
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(table, "run_suite", return_value=(of, why)):
            with mock.patch("sys.argv", ["table.py", "macos", "/nowhere.app", folder, "all"]), contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit) as end:
                    table.main()
        return end.exception.code

    def test_what_is_not_proven_has_an_exit_code_of_its_own(self):
        everything = {f"{scenario} on {route}": "passed" for scenario, routes in table.PLAN.items() for route in routes}
        self.assertEqual(self.exit_code(everything), 0)
        self.assertEqual(self.exit_code({**everything, "A05 on aether.bypass": "skipped"}), 3)
        self.assertEqual(self.exit_code({"A05 on aether.bypass": "failed"}), 1, "a failure is worse")
        self.assertEqual(self.exit_code(everything, "the app ended"), 1)


if __name__ == "__main__":
    unittest.main()

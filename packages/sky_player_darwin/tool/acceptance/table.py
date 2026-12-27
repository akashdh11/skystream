#!/usr/bin/env python3
"""table.py DEVICE APP OUT SUITES: runs the tests, does what they ask of the Mac, and prints a line for each scenario.

APP is the built one, and SUITES are names of example/integration_test/suite_test.dart, with commas between them. Each
has a start of the app for itself, so what a crash takes along is one suite. A test asks with a line of its own: "HOST leave" and "HOST back" (another app comes to the front, and this one again),
"HOST picture NAME" (the simulator's screen, into OUT/NAME.png).

It ends with 1 when a test failed or a suite isn't whole, and with 3 when all went well but a cell of the plan has no
passed test: always so when SUITES leaves some out.
"""
import os
import pathlib
import re
import signal
import subprocess
import sys
import time

APP = "dev.akash.skyPlayerDarwinExample"
ANOTHER_APP = "com.apple.Preferences"
ROUTES = ["aether.loopback", "aether.software", "aether.bypass", "mpv"]
# What plays in a suite whose tests don't say it.
SUITES = {"hls": "aether.bypass", "live": "aether.bypass", "mpv": "mpv", "mpv choices": "mpv"}
# A capability says that the route has no such thing: `backBuffer`, and `byteBudget` where the disk holds the buffer.
NOT_FOR = {("A11", "aether.bypass"), *(("A12", route) for route in ROUTES[:3])}
PLAN = {
    **{a: ROUTES[:2] for a in ("A01", "A02")},
    **{a: ROUTES[2:3] for a in ("A03", "A04", "A05")},
    **{a: ROUTES[3:] for a in ("A06", "A07", "A08", "A09")},
    **{f"A{n}": ROUTES for n in range(10, 17)},
}
# How long a suite may say nothing: longer than the longest test, a channel's ten minutes.
SILENCE = 15 * 60
PROGRESS = re.compile(r"^(?:.*?flutter: )?\d+:\d\d \+(\d+)(?: ~(\d+))?(?: -(\d+))?: (.*)$")
NOT_PROVEN = 3
OVER = re.compile(r"^(All tests passed!|All tests skipped\.|Some tests failed\.|No tests ran\.)$")


class Results:
    """What became of each test, from the lines of Flutter's `expanded` reporter: a test is over when a number rises."""

    def __init__(self):
        self.of = {}
        self.current = None
        self.counts = (0, 0, 0)
        self.isOver = False

    def take(self, line):
        match = PROGRESS.match(line.rstrip())
        if not match:
            return
        _, skipped, failed = counts = tuple(int(it or 0) for it in match.group(1, 2, 3))
        if self.current is not None and counts != self.counts:
            isFailed, isSkipped = failed > self.counts[2], skipped > self.counts[1]
            self.of[self.current] = "failed" if isFailed else "skipped" if isSkipped else "passed"
        self.counts = counts
        name = match.group(4)
        if OVER.match(name):
            self.isOver, self.current = True, None
            return
        if not name.endswith(" [E]") and not name.startswith("loading "):
            self.current = re.sub(r"^\S+_test\.dart: ", "", name)


def scenarios(of):
    """{(scenario, route): [result, …]}"""
    found = {}
    for name, result in of.items():
        said = re.search(r"\bon (" + "|".join(map(re.escape, ROUTES)) + r")\b", name)
        route = said.group(1) if said else SUITES.get(name.split(":")[0])
        for scenario in re.findall(r"\bA(?:0[1-9]|1[0-6])\b", name):
            found.setdefault((scenario, route), []).append(result)
    return found


def cell(results):
    if not results:
        return "–"
    failed, passed = results.count("failed"), results.count("passed")
    if failed:
        return f"FAILED ({failed} of {len(results)})"
    return "passed" if passed == len(results) else "skipped" if not passed else "passed, some skipped"


def table(of, isMac):
    found = scenarios(of)
    lines = ["| | " + " | ".join(ROUTES) + " |", "|---|" + "---|" * len(ROUTES)]
    missing = []
    for scenario, routes in PLAN.items():
        row = []
        for route in ROUTES:
            results = found.get((scenario, route), [])
            isPlanned = route in routes and (scenario, route) not in NOT_FOR and not (isMac and route == ROUTES[1])
            if isPlanned and "passed" not in results:
                missing.append(f"{scenario} on {route}")
            row.append(cell(results) if results or isPlanned else "n/a")
        lines.append(f"| {scenario} | " + " | ".join(row) + " |")
    return "\n".join(lines), missing


def ask(device, out, what):
    """Never stops the run: the test that waits for it says what is missing."""
    if device.startswith("macos"):
        return print(f"   (on a Mac nobody does this: {what})")
    word, *rest = what.split()
    if word == "picture":
        command = ["io", device, "screenshot", str(out / f"{'_'.join(re.findall('[A-Za-z0-9]+', ' '.join(rest)))}.png")]
    else:
        command = ["launch", device, {"leave": ANOTHER_APP, "back": APP}[word]]
    subprocess.run(["xcrun", "simctl", *command], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)


def command_for(device, app):
    if not device.startswith("macos"):
        return ["xcrun", "simctl", "launch", "--console-pty", "--terminate-running-process", device, APP]
    program = f"{app}/Contents/MacOS/{pathlib.Path(app).stem}"
    return ["arch", "-x86_64", program] if device == "macos-intel" else [program]


class Silent(Exception):
    pass


def silent(*_):
    raise Silent


def run_suite(suite, device, app, out, log):
    """What became of its tests, and why it isn't whole, or nothing. The app stays open behind its last test."""
    results, why = Results(), None
    environment = {**os.environ, "SUITE": suite}
    if not device.startswith("macos"):
        # Dart on an iPhone sees no environment, so the name lies in the app's own temporary folder.
        folder = subprocess.run(["xcrun", "simctl", "get_app_container", device, APP, "data"], capture_output=True, text=True, check=True)
        temporary = pathlib.Path(folder.stdout.strip(), "tmp")
        temporary.mkdir(exist_ok=True)
        (temporary / "SUITE").write_text(suite, encoding="utf-8")
    run = subprocess.Popen(
        command_for(device, app), env=environment, text=True, errors="replace",
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    isInFront = False
    try:
        # Already for the first line: an app can hang at its start.
        signal.alarm(SILENCE)
        for line in run.stdout:
            signal.alarm(SILENCE)
            log.write(line)
            log.flush()
            print(line, end="", flush=True)
            results.take(line)
            if not isInFront and results.current is not None:
                isInFront = True
                # An app whose window nobody can see draws nothing.
                if device.startswith("macos"):
                    subprocess.run(["open", app], timeout=30)
            if host := re.search(r"\bHOST (leave|back|picture .+)$", line.rstrip()):
                ask(device, out, host.group(1))
            if results.isOver:
                break
        else:
            why = "the app ended"
    except Silent:
        why = f"nothing came for {SILENCE // 60} minutes"
    finally:
        signal.alarm(0)
        end(run, device)
    if why:
        why += f" in: {results.current or 'its start'}"
        if results.current:
            results.of[results.current] = "failed"
    return results.of, why


def end(run, device):
    if not device.startswith("macos"):
        subprocess.run(["xcrun", "simctl", "terminate", device, APP], stderr=subprocess.DEVNULL, timeout=60)
    run.terminate()
    try:
        run.wait(10)
    except subprocess.TimeoutExpired:
        run.kill()
    run.stdout.close()


def main():
    device, app, out, suites = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3]), sys.argv[4].split(",")
    signal.signal(signal.SIGALRM, silent)
    # So that `finally` gets its turn, and no app stays behind.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    if not device.startswith("macos"):
        subprocess.run(["xcrun", "simctl", "install", device, app], check=True, timeout=300)
    of, broken, began = {}, [], time.monotonic()
    with open(out / "tests.log", "w", encoding="utf-8") as log:
        for suite in suites:
            found, why = run_suite(suite, device, app, out, log)
            if why is None and not found:
                why = "it has no tests"
            of.update(found)
            if why:
                broken.append(f"{suite}: {why}")
    text, missing = table(of, device.startswith("macos"))
    failed = [name for name, result in of.items() if result == "failed"]
    counts = {word: list(of.values()).count(word) for word in ("passed", "skipped", "failed")}
    text += f"\n\n{counts['passed']} tests passed, {counts['skipped']} skipped, {counts['failed']} failed"
    text += f" on {device}, in {(time.monotonic() - began) / 60:.0f} minutes.\n"
    text += "".join(f"- failed: {name}\n" for name in failed)
    text += "".join(f"- not whole: {it}\n" for it in broken)
    if missing:
        text += "Not proven: " + ", ".join(missing) + ".\n"
    (out / "table.md").write_text(text, encoding="utf-8")
    print("\n" + text)
    sys.exit(1 if failed or broken else NOT_PROVEN if missing else 0)


if __name__ == "__main__":
    main()

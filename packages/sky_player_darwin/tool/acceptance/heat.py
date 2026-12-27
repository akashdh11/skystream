#!/usr/bin/env python3
"""heat.py OUT ORIGIN SECONDS SET: heat.sh's run. Each film of SET alone, one after the other, and a table of what it took.

What is compared with AVPlayer is measured in turns (ours, AVPlayer, ours, AVPlayer, …), SECONDS each, and the middle
values count. A row says when its film didn't stand as it should or the Mac wasn't quiet, and then it counts for nothing.

Nobody has to be there. As soon as somebody is, or the screen is off or locked, the run closes its windows and ends with
what it has. ATTENDED=1: somebody is there and knows of it.
"""
import collections
import json
import os
import pathlib
import re
import signal
import statistics
import subprocess
import sys
import threading
import time
import urllib.request

# A film has filled its buffer and the Mac has calmed down when the measuring begins.
SETTLE = 25
# One more than count: a single piece may go wrong.
TURNS, COUNTS = 4, 3
# How often a player's processes and the Mac are looked at. What a process uses behind the last look before it goes is
# lost.
LOOK = 5
# A player says every ten seconds how it stands, and its place in whole ones.
SLACK = 3
# What others may take beside a player, more than they did without one, in percent of one core.
OTHERS = 10
# A Mac that is warm gets this long to cool down before a piece begins.
COOLS = 60
QUIET = "nominal"
DECODER = "VTDecoderXPCService"
CHANNEL = "live/index.m3u8"
# Name, address, what becomes of it, and whether AVPlayer plays it too.
SETS = {
    "1080p": [("1080p H.264", "heat/1080p.mp4", "play", True)],
    "2160p": [("2160p HEVC", "heat/2160p_hevc.mp4", "play", True)],
    "channel": [("channel, HLS 720p", CHANNEL, "play", True)],
    "rest": [("1080p, paused", "heat/1080p.mp4", "pause", False), ("1080p, stopped", "heat/1080p.mp4", "stop", False)],
    "1080i": [("1080i television, on mpv", "heat/1080i.ts", "play", False)],
}


class Stopped(Exception):
    """The run is over before its end, and why."""


def output(*command):
    return subprocess.run(command, capture_output=True, text=True).stdout


def pids(name):
    return set(output("pgrep", "-x", name).split())


def seconds(clock):
    """`ps` says how long a process has had a processor: 638:45.66"""
    total = 0.0
    for part in clock.strip().split(":"):
        total = total * 60 + float(part)
    return total


def load():
    """What the whole Mac takes, in milliwatts. It is new only about once a minute."""
    found = re.search(r'"SystemLoad"=(\d+)', output("ioreg", "-rw0", "-c", "AppleSmartBattery"))
    return int(found.group(1)) if found else None


def idle():
    """For how many seconds nobody has touched the Mac."""
    found = re.search(r'"HIDIdleTime" = (\d+)', output("ioreg", "-rc", "IOHIDSystem", "-d", "1"))
    return int(found.group(1)) / 1e9 if found else 0.0


class Mac:
    """Whether the run may go on."""

    def __init__(self, out):
        self.tool, self.isAttended, self.seen = str(out / "mac"), os.environ.get("ATTENDED") == "1", None

    def look(self):
        """How warm it is. Raises `Stopped` when the run has to end."""
        now = time.monotonic()
        # At first: was somebody here a minute ago? Later: since the last look?
        if not self.isAttended and idle() < (60 if self.seen is None else now - self.seen + 1):
            raise Stopped("somebody is here")
        self.seen = now
        it = json.loads(output(self.tool) or '{"screen": "unknown", "thermal": "unknown"}')
        if it["screen"] != "on":
            raise Stopped(f"the screen is {it['screen']}")
        return it["thermal"]

    def rest(self, secs):
        """Waits, and looks meanwhile."""
        until = time.monotonic() + secs
        while (left := until - time.monotonic()) > 0:
            time.sleep(min(LOOK, left))
            self.look()

    def cool(self, secs):
        until = time.monotonic() + secs
        while (thermal := self.look()) != QUIET and time.monotonic() < until:
            time.sleep(LOOK)
        return thermal


def fault(then, said, start, end, decoded):
    """Why a film didn't stand as it should from `start` to `end`, or nothing. `said` has each report with its time, and
    `decoded` says whether the system has run a decoder for it."""
    ahead = [at <= start for at, _ in said].count(True) - 1
    behind = next((i for i, (at, _) in enumerate(said) if at >= end), None)
    if ahead < 0 or behind is None:
        return "didn't say all the time how it stood"
    reports = [it for _, it in said[ahead:behind + 1]]
    first, last = reports[0], reports[-1]
    # An app whose window nobody can see draws nothing.
    if not all(it.get("seen", True) for it in reports):
        return "was covered"
    if then == "play":
        passed, moved = said[behind][0] - said[ahead][0], last["place"] - first["place"]
        if abs(moved - passed) > SLACK:
            return f"went on by {moved} s in {passed:.0f} s"
        return None if last["plays"] else "didn't play"
    wanted = {"pause": "ready", "stop": "idle"}[then]
    if others := {it["state"] for it in reports} - {wanted}:
        return f"was {' and '.join(sorted(others))}, not {wanted}"
    if any(it["plays"] for it in reports):
        return "went on playing"
    if then == "stop":
        # It may have stopped before its first report.
        played = decoded or any(it["plays"] and it["place"] > 0 for _, it in said[:ahead])
        return None if played else "had never played"
    if not decoded:
        return "had no picture"
    places = {it["place"] for it in reports}
    return None if len(places) == 1 and first["place"] > 0 else f"stood at {' and '.join(map(str, sorted(places)))} s"


class Player:
    """One app, what it says and when, and the decoders that the system runs for it."""

    def __init__(self, command, env):
        self.said = []
        self.before, self.decoded = pids(DECODER), set()
        self.process = subprocess.Popen(command, env={**os.environ, **env}, stdout=subprocess.PIPE,
                                        stderr=subprocess.STDOUT, text=True, errors="replace")
        threading.Thread(target=self._listen, daemon=True).start()

    def _listen(self):
        for line in self.process.stdout:
            if found := re.search(r"HEAT (\{.*\})", line):
                self.said.append((time.monotonic(), json.loads(found.group(1))))

    def decoders(self):
        """All since it began, also those that are gone."""
        self.decoded |= pids(DECODER) - self.before
        return self.decoded

    def settle(self, mac):
        until = time.monotonic() + SETTLE
        while time.monotonic() < until:
            self.decoders()
            mac.rest(1)

    def reports_behind(self, moment, mac):
        """Waits for a report from behind it."""
        until = time.monotonic() + 15
        while time.monotonic() < until and not (self.said and self.said[-1][0] >= moment):
            mac.rest(0.5)

    def end(self):
        self.process.kill()
        self.process.wait()


class Meter:
    def __init__(self, out):
        self.joules, self.server = str(out / "joules"), next(iter(pids("WindowServer")), "")

    def read(self, own):
        lines = [list(map(int, it.split())) for it in output(self.joules, *own).splitlines()]
        return {
            "at": time.monotonic(),
            "own": {line[0]: line[1:] for line in lines},
            "server": seconds(output("ps", "-o", "time=", "-p", self.server) or "0"),
        }

    def others(self):
        """What each process has had of the processors that is no part of this run and not the screen's: its seconds and
        its name. The players, the origin and all tools are in this run's group."""
        group, them = os.getpgrp(), {}
        for line in output("ps", "-axo", "pid=,pgid=,time=,comm=").splitlines():
            pid, its, clock, name = line.split(None, 3)
            if int(its) != group and pid != self.server and not name.endswith(DECODER):
                them[pid] = (seconds(clock), name.rsplit("/", 1)[-1].strip())
        return them


def measure(meter, mac, player, secs):
    """The mean of `secs` seconds."""
    app = player.process.pid if player else 0

    def look():
        return meter.read([str(app), *player.decoders()] if player else [])

    before = meter.others()
    first = last = look()
    # What each process had used when it was seen last. One that began later than the measuring had used nothing before.
    used, loads = dict(first["own"]), []
    while (left := first["at"] + secs - last["at"]) > 0:
        mac.rest(min(LOOK, left))
        last = look()
        used |= last["own"]
        loads.append(load())
    took = last["at"] - first["at"]
    took_by = collections.Counter()
    for pid, (now, name) in meter.others().items():
        took_by[name] += (now - before.get(pid, (0.0, name))[0]) / took * 100

    def rose(pid, index):
        return used[pid][index] - first["own"].get(pid, [0, 0, 0, 0])[index] if pid in used else 0

    helpers = [pid for pid in used if pid != app]
    loads = [it for it in loads if it]
    return {
        "app_mw": rose(app, 0) / took / 1e6,
        "decoder_mw": sum(rose(pid, 0) for pid in helpers) / took / 1e6,
        "cpu": (rose(app, 1) + sum(rose(pid, 1) for pid in helpers)) / took / 1e7,
        "wakeups": rose(app, 3) / took,
        "footprint": used.get(app, [0, 0, 0, 0])[2] / 2**20,
        "server_cpu": (last["server"] - first["server"]) / took * 100,
        "mac_mw": sum(loads) / len(loads) if loads else 0,
        "others": sum(took_by.values()),
        "who": ", ".join(f"{name} {its:.1f}" for name, its in took_by.most_common(3) if its >= 0.1),
    }


def compare(name, ours, alone):
    """The middle values, in milliwatts."""
    if min(len(ours), len(alone)) < COUNTS:
        return f"- {name}: nothing to compare. {len(ours)} pieces of ours count and {len(alone)} of AVPlayer's; it takes {COUNTS} each."
    said = [f"{statistics.median(it):.0f} mW ({min(it):.0f} to {max(it):.0f})" for it in (ours, alone)]
    more = statistics.median(ours) / max(statistics.median(alone), 1e-9) - 1
    isClear = min(ours) > max(alone) or max(ours) < min(alone)
    return f"- {name}: ours {said[0]}, AVPlayer alone {said[1]}, {more:+.0%}{'' if isClear else ', within the spread'}."


HEADS = ["Film", "Player", "App, mW", "Decoder, mW", "Both, mW", "CPU, %", "WindowServer, %", "Wake-ups/s", "MB", "Mac, W",
         "Others, %", "Heat", "How it stood"]


def row(name, who, it, thermal, how):
    cells = [name, who, f"{it['app_mw']:.0f}", f"{it['decoder_mw']:.0f}", f"{it['app_mw'] + it['decoder_mw']:.0f}",
             f"{it['cpu']:.1f}", f"{it['server_cpu']:.1f}", f"{it['wakeups']:.0f}", f"{it['footprint']:.0f}",
             f"{it['mac_mw'] / 1000:.1f}", f"{it['others']:.1f}" + (f" ({it['who']})" if it["who"] else ""), thermal, how]
    return f"| {' | '.join(cells)} |"


class Run:
    def __init__(self, out, origin, secs):
        self.origin, self.secs, self.meter, self.mac = origin, secs, Meter(out), Mac(out)
        app = next((out / "app").glob("*.app"))
        self.ours, self.plain = str(app / "Contents/MacOS" / app.stem), str(out / "plain")
        self.lines = [f"| {' | '.join(HEADS)} |", "|---" * len(HEADS) + "|"]
        self.calm = 0.0
        self.sums, self.wrong, self.notes = collections.defaultdict(list), [], []
        print("\n".join(self.lines), flush=True)

    def tell(self, line):
        self.lines.append(line)
        print(line, flush=True)

    def nothing(self, secs):
        """What the others take when nobody plays."""
        thermal, it = self.mac.look(), measure(self.meter, self.mac, None, min(secs, self.secs))
        self.tell(row("nothing", "–", it, thermal, ""))
        return it["others"]

    def play(self, name, who, path, then):
        thermal, address = self.mac.cool(min(COOLS, self.secs)), f"{self.origin}/{path}"
        player = Player([self.ours] if who == "ours" else [self.plain, address], {"HEAT_URL": address, "HEAT_DO": then})
        try:
            player.settle(self.mac)
            start = time.monotonic()
            it = measure(self.meter, self.mac, player, self.secs)
            end = time.monotonic()
            player.reports_behind(end, self.mac)
            if player.process.poll() is not None:
                why = "ended by itself"
            elif thermal != QUIET:
                why = "began on a warm Mac"
            elif it["others"] > self.calm + OTHERS:
                why = "wasn't alone"
            else:
                why = fault(then, player.said, start, end, bool(player.decoded))
            last = player.said[-1][1] if player.said else {}
            how = ", ".join(f"{key} {last[key]}" for key in ("state", "place", "route", "hardware", "dropped") if key in last)
            if why:
                self.wrong.append(f"{name} ({who}) {why}")
            else:
                self.sums[name, who].append(it["app_mw"] + it["decoder_mw"])
            self.tell(row(name, who, it, thermal, (how or "said nothing") + (f"; **{why}**" if why else "")))
        finally:
            player.end()
        self.mac.rest(3)

    def all(self, films):
        self.calm = self.nothing(120)
        for name, path, then, isCompared in films:
            players = ["ours", "AVPlayer alone"] * TURNS if isCompared else ["ours"]
            if path == CHANNEL:
                # Longer than its turns take, each with its settling, a Mac that cools down and a wait for the last report.
                lasts = len(players) * (self.secs + SETTLE + COOLS + 30) + 60
                urllib.request.urlopen(f"{self.origin}/_control/live?kind=hls&secs={lasts}", timeout=30).read()
                self.mac.rest(12)
            for who in players:
                self.play(name, who, path, then)
        after = self.nothing(60)
        if abs(after - self.calm) > OTHERS:
            self.notes.append(f"**For information only:** without a player the others took {self.calm:.1f} % at the beginning "
                              f"and {after:.1f} % at the end.")

    def text(self, films):
        text = [*self.lines, ""]
        text += [compare(name, self.sums[name, "ours"], self.sums[name, "AVPlayer alone"]) for name, _, _, it in films if it]
        if self.wrong:
            text.append(f"- **Left out: {', '.join(self.wrong)}.** Those rows count for nothing.")
        text += [f"- {it}" for it in self.notes]
        text.append(f"\n{self.secs} s each, {time.strftime('%Y-%m-%d %H:%M')}, "
                    f"macOS {output('sw_vers', '-productVersion').strip()}, "
                    f"{output('sysctl', '-n', 'machdep.cpu.brand_string').strip()}, "
                    f"the app of {os.environ.get('HEAT_COMMIT', 'no known commit')}.")
        return "\n".join(text) + "\n"


def main():
    out, origin, secs, name = pathlib.Path(sys.argv[1]), sys.argv[2], int(sys.argv[3]), sys.argv[4]
    # So that every `finally` gets its turn.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    films, run, code = SETS[name], Run(out, origin, secs), 2
    try:
        run.all(films)
        code = 1 if run.wrong or run.notes else 0
    except Stopped as why:
        run.notes.append(f"**Stopped: {why}.** This is what there was by then.")
    except SystemExit:
        run.notes.append("**Ended from outside.** This is what there was by then.")
        raise
    finally:
        (out / f"{name}.md").write_text(run.text(films), encoding="utf-8")
        print(run.text(films)[len("\n".join(run.lines)) + 1:])
    sys.exit(code)


if __name__ == "__main__":
    main()

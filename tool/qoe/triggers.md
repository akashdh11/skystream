# The real-life triggers

What happens to playback when the device does something a viewer does: Home, a call, the screen off, airplane mode, a
VM paused (spec 7.2, *Real-life triggers*; appendix F of the streaming research; P1 Part 5 research B, sections 2 and
3). The suite's `trigger-<name>` rows drive them through the scenario server, which runs the device commands from the
Mac (`triggers.py`), and `report.py` judges each row in its **Triggers** table (`trigger_rule`).

## How a trigger runs

1. The row plays the HLS ladder (8 Mbit/s; 30 for the outage-like ones) and waits 16 s after the first picture. That
   let the engine of that time step its quality down first (research B, finding 5); none of the port's does.
2. It asks `GET /_control/trigger?name=NAME&secs=AWAY[&drop=SECS]`. The server answers at once,
   `{"ok": true, "delayMs": 1000}`, and acts a second later, so the answer reaches the device first; or it answers
   `{"ok": false, "why": …}` when the run's device can't take the trigger, and the row prints `skipped` with why.
3. While the app is away the row waits on real time (an away app draws no frames, so a pump would wait for ever),
   then reads `GET /_control/triggerlog?since=EPOCH_MS` for the return before it pumps again. A return that never came
   fails the row with what the device said: the trigger log's last steps.

The trigger log's steps, in order: `start`, `state` (`before`: the app's pid), `leave` (the command that sent the app
away or cut the network, at the answer plus a second; for `pip`, `pip-drop` and `minimize` the row does the app's part
then, and the step says `{"by": "app"}`), `drop` (where the server's own link refuses connections),
`state` (`away`), `return` (at the leave plus AWAY; tried three times when it fails), `state` (`back`), `done`
(`ok`, or `why` with the first command that failed). Each step has `atMs` on the Mac's clock; the suite maps it to the
device's with the offset it already keeps. A state step on Android says what the device said: the resumed activity and
whether it is the app, PiP, wakefulness, airplane mode, the default network, the process state and whether the app is
frozen.

The server knows the device from the environment `run.sh` and the VM rounds set: `QOE_ADB_SERIAL` (every Android
emulator), `QOE_ADB_TELEPHONY=1` (the phone), `QOE_SIM_UDID` (the iOS simulator), `QOE_PRL_VM` (the VM's name).

## Every trigger

P is the phone emulator (`SkyStream_SignIn_Phone`), T the TV emulator (`Television_4K`), I the iOS simulator, M macOS,
W and U the Windows and Ubuntu VMs.

| Trigger | Targets | The host's commands | P1 should | Judged by (`trigger_rule`) |
|---|---|---|---|---|
| `home` | P, T | `adb shell input keyevent KEYCODE_HOME`; after AWAY `am start -n dev.akash.skystream.preview/dev.akash.skystream.MainActivity` | pause within 5 s; decode nothing while away; play again within 8 s of the return, at the spot; no recovery; no start-up view | paused ≤ 5 s, no pictures away, moving again ≤ 8 s, the spot ±1.5 s (a segment for HLS), no `error`/`check`/`wait`/`reopen`/`failover`, no start-up view |
| `home-paused` | P, T | as `home`, after the viewer's pause | stay paused through the return | paused at the end, the position within 1 s, no recovery |
| `tv-home` | T | as `home` | as `home` | as `home` |
| `recents` | P | Home; after AWAY the Recents overview (`KEYCODE_APP_SWITCH`) and a tap on its middle card | as `home` | as `home` |
| `frozen` | P (T allowed) | as `recents`, AWAY 120 s: never `am start` | the process survives the freezer; then as `home`, and the video downloads again (finding 12) | the same pid before and after, then as `home`, and no `videoStarved` or `audioStarved` in the 100 s after the return, which the row watches |
| `screen` | P, T | `KEYCODE_SLEEP`; after AWAY `KEYCODE_WAKEUP` and `wm dismiss-keyguard` | as `home` | as `home` |
| `standby` | T | as `screen` | as `home` | as `home` |
| `call` | P | `adb emu gsm call 5551234`; after AWAY `adb emu gsm cancel 5551234` | pause at the ring; play on when it ends, without a reopen (finding 1) | as `home`: no engine says that the phone rang, the film shows it |
| `pip` | P | the suite presses the controls' PiP button; after AWAY `am start` expands it | keep playing in PiP; controls back after | pictures decoded in PiP; in PiP while away and out of it after the return; no `error`, `reopen` or `failover` |
| `pip-home` | P | Home, with the button untouched; after AWAY `am start` expands the window | as `pip`: Android 12 and later opens it by itself, 8 to 11 as the app hears that it is left (`MainActivity`) | as `pip` |
| `pip-drop` | P | as `pip`, the server refusing every connection for DROP s (`&drop=90`, AWAY 150) | recover in PiP: the engine tries by itself for a minute, over the picture; then the app checks every 2 s and reopens once the server answers, with no picture until then | `outage_rule` with a `reconnecting` wait; no status line asked for (PiP draws the video alone) |
| `airplane` | P | `adb shell cmd connectivity airplane-mode enable`; after AWAY `disable` | "Waiting for network…" once the buffer runs out, a check every 10 s, no source used up; the reopen at the spot once the network is back | `outage_rule` as `offline-120`: a `waitingForNetwork` wait, no reopen timing |
| `handover` | P | Wi-Fi on beside mobile data (up to 15 s for it to lead); `svc wifi disable`; after AWAY `enable`; off again at the end | nothing visible: the next connections go over mobile data | no stall of 250 ms or more; no `error`, `reopen` or `failover` |
| `doze-standin` | P | the viewer's pause; `KEYCODE_SLEEP` and the server's drop for AWAY; wake; the suite plays | play on from the spot: the engine replaces the connection that died, or gives up, and one reopen behind the start-up view follows | playing again, at the spot, at most one reopen, no failover |
| `ios-background` | I | `xcrun simctl launch UDID com.apple.Preferences`; after AWAY `simctl launch UDID dev.akash.skystream.preview` | pause on leaving (no background audio); play again on return at the spot, the same process | as `home` |
| `vm-pause` | W, U | `prlctl pause VM`; after AWAY `prlctl resume VM` | play on from the spot, or one reopen there, behind the start-up view; never a false end or a failover | playing again, at the spot, at most one reopen, no failover |
| `vm-pause-drop` | W, U | as `vm-pause`, the server's drop for AWAY | plays on at the resume, the server back by then (a reader that asks again needs no reopen), or the dead connection caught at once: "Reconnecting…", the reopen at the spot within about 2 s | `outage_rule`, a wait not required (the Windows round played on, P1 Part 5) |
| `vm-unplug` | W, U | `prlctl set VM --device-disconnect net0`; after AWAY `--device-connect net0` | as `airplane`, plus the guest's own link-up | `outage_rule` with a `waitingForNetwork` wait, no reopen timing |
| `vm-blackhole` | W, U | `prlctl set VM --network-conditioner on --network-conditioner-profile 100-percent-loss`; after AWAY `--network-conditioner off` (Parallels 27.0.2's help says `--network-condition`, which its prlctl refuses) | "Reconnecting…" (the system still says online), checks every 2 s, the reopen within 2 s of the loss ending | `outage_rule` with a `reconnecting` wait |
| `minimize` | M, W, U | none: the suite minimizes and restores the window (`window_manager`); the trigger keeps the timeline | desktop keeps playing; nothing reopens | pictures decoded while minimized; no `error`, `reopen` or `failover` |

**The small window.** On a phone a film that plays goes along in it when the app is left. Only the three `pip` rows
are about that; the suite switches Settings' "Picture-in-Picture button" off for the other rows, so that the film is
out of sight.

`home`, `home-paused` and `tv-home` refuse an AWAY over 50 s: an app away for about a minute is cached and then frozen,
and `am start` against a frozen app kills it ("Sync transaction while frozen", finding 2). Longer aways return
through Recents, as `frozen` does.

## Running them

```bash
QOE_AVD=SkyStream_SignIn_Phone bash tool/qoe/run.sh android p5-phone-triggers trigger-home,trigger-call,trigger-frozen
QOE_AVD=Television_4K bash tool/qoe/run.sh android p5-tv-triggers trigger-tv-home,trigger-standby,trigger-home-paused
bash tool/qoe/run.sh ios p5-ios-triggers trigger-ios-background
QOE_MIRROR=/path/to/the/mirror bash tool/qoe/run.sh macos p5-macos-triggers trigger-minimize
bash tool/qoe/vm/windows-round.sh p5-windows-triggers triggers
python3 -B tool/qoe/report.py android=build/qoe/p5-phone-triggers.log
```

`matrix.sh` runs each target's set (the phone's twelve, `frozen` last; the TV's three; the simulator's one; `minimize` on
the desktops; the VMs' five in their rounds).

**The emulators' state.** The phone runs on its cellular link, as `run.sh` leaves it; `handover` turns Wi-Fi on for
itself and off again at its end. No PIN lock (`wm dismiss-keyguard` can't pass one). `am start` returns only from
aways under a minute; `frozen` returns through Recents and runs last.

## Checks a person runs

These can't run under `flutter test`, or need hardware or the owner's Mac. Run the app outside the suite with the QoE
log on (Settings, developer options, **QoE log**), then read its `QOE {json}` lines under Logs or in logcat.

- **Doze while paused** (phone; finding 6: Doze ends a `flutter test` run 8 s in). Play the HLS ladder, pause, then
  from the Mac: `adb shell dumpsys battery unplug`, `adb shell input keyevent KEYCODE_SLEEP`,
  `adb shell dumpsys deviceidle force-idle`; after a few minutes `adb shell dumpsys deviceidle unforce`,
  `adb shell dumpsys battery reset`, `adb shell input keyevent KEYCODE_WAKEUP`, `adb shell wm dismiss-keyguard`, and
  play. Expected: it plays on from the spot, after "Reconnecting…" at most, or the engine gives up and the film opens
  again there, behind the start-up view; no `failover`.
- **A real phone's lock screen.** Lock it while playing, unlock after a minute. Expected: as `screen`.
- **A laptop's sleep** (the owner's Mac). `pmset displaysleepnow` keeps the app running: as `minimize`. A lid close is
  a system sleep: as `vm-pause`.
- **A real iPhone:** the lock button, a call or FaceTime, Siri, AirPods out, airplane mode. Expected: the lock as
  `ios-background`; interruptions as `call`: paused while they last, playing on after them (no engine reports them, and
  the log has no event for them); airplane mode as `airplane`.

## Where the expectations come from, and the noise

- Spec sections 2 and 7.2, appendix F, and research B's probes on the phone emulator (2.3), the first figures: paused
  1.8 to 3.3 s after leaving, playing again 2.3 to 4.4 s after the return.
- The emulators: the virtual Wi-Fi's drops, and the Mac's load, which `run.sh` records beside every run
  (`NAME-host.csv`).

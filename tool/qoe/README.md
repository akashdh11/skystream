# The QoE suite's tools

The device suite (`integration_test/player/qoe_test.dart`) plays this folder's media through the real player screen
and prints one `QOE {json}` line per scenario. The spec is `docs/superpowers/specs/2026-10-13-p1-streaming-fixes-design.md`.

## Once: the media (about 10 minutes, on the Mac)

```bash
bash tool/qoe/mkmedia.sh "$PWD/tool/qoe/media"
```

`tool/qoe/media/` is git-ignored. `bash tool/qoe/mkmedia.sh "$PWD/tool/qoe/media" dash` adds only the on-demand DASH
ladder (`dash/manifest.mpd`, copied from the HLS ladder in a few seconds) to media made before it existed, and `inside`
in its place the ladder with its sound inside each height (`inside/master.m3u8`), which
`integration_test/player/hls_quality_test.dart` plays beside `hls/master.m3u8`, whose sound is apart.

## Once: the acceptance media (1 to 3 minutes, after the media above)

The three engines' acceptance suites (plan NP-00, section 7.1) play one set of files beside the media above:

```bash
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media"                      # makes tool/qoe/media/accept/, about 1.5 GB
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" /path/to/test-media  # the same, and accept/samples/ with that folder's files
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" check                # proves the set that is there once more
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" heavy                # adds ass_heavy.mkv to a set made before it was in it
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" cuts                 # the same for cuts/, in seconds
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" captions             # the same for captions/, in seconds
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" containers           # the same for containers/, in a minute
bash tool/qoe/mkaccept.sh "$PWD/tool/qoe/media" old /path/to/vc1     # makes accept-old/, see below; the folder may be left out
```

| File | For | What it is |
|---|---|---|
| `hevc_ac3.mkv` | A02 | 2 min of 720p24 HEVC, 8 bit, about 2 Mbit/s, a key frame every 2 s, with AC-3 5.1; its Cues behind the last Cluster |
| `hevc_eac3.mkv` | A02 | the same picture with E-AC-3 5.1 |
| `seekhead.mkv` | A02 | `hevc_ac3.mkv`, its first SeekHead naming only a second one at the file's end, and only that one the Cues |
| `hls_aes/index.m3u8` | A05 | the first 2 min of `prog.mp4`, AES-128; the key is `key.bin` beside it, by a relative address, the IV is fixed |
| `dash_ck1/manifest.mpd` | A08 | the same 2 min as DASH, picture and sound encrypted (`cenc`) with one ClearKey key |
| `dash_ck2/manifest.mpd` | A09 | the same with a key each |
| `keys.json` | A05, A08, A09 | `{"dash_ck1": {KID: KEY}, "dash_ck2": {KID: KEY, KID: KEY}, "hls_aes": {"key": …, "iv": …}}`, lowercase hex |
| `prog_20m.mp4` | A12 | 3 min of 1080p24 H.264 and AAC stereo, 19 to 23 Mbit/s in every 10 s of it, fast start |
| `dash_20m/manifest.mpd` | A12 | the same, copied into DASH, in segments of 4 s |
| `cut.mp4` | a file cut off | the first minute of `prog.mp4`, of which the end is missing: the header, in front, promises 60 s, and about 36 are there |
| `ass.mkv`, `styled.ass` | subtitles | 1 min of `prog.mp4` with a styled ASS track, and its script: a red line placed at 960,200 from 2 s to 8 s, one in italics at the top left from 10 s to 16 s |
| `ass_heavy.mkv` | the cost of drawing subtitles | 10 min of a light 720p24 film under an ASS track with 24 signs at once throughout, each moving, turning, growing, blurred and fading |
| `pgs.mkv`, `pgs.sup` | subtitles | 14 s of 1080p with a picture track (PGS), and the track: "PGS 1" from 2 s to 5 s, "PGS 2" from 7 s to 10 s |
| `dvb.ts` | subtitles | the beginning of `pgs.mkv` as television has it: "PGS 1" from 2 s on is a DVB subtitle |
| `samples/dvb.ts` | subtitles | 32 s of 720p with the DVB subtitles of the sample `dvbsubtest_filter.ts`, the first words at 17 s; only where that sample is |
| `subs_cp1251.srt` | subtitles | 150 Russian cues in Windows-1251, one every 4 s like those of `subs_eng.srt` |
| `sounds.mkv` | decoders | 1 min of `prog.mp4`'s picture and eight stereo sounds titled by codec: AAC, AC-3, E-AC-3, DTS, TrueHD, FLAC, Opus and MP3, tones of 300, 400 and so on to 1000 Hz |
| `hi10p.mkv` | decoders | 1 min of 720p24 H.264 High 10 (10 bit) with FLAC |
| `flags.mkv` | track choice | 1 min of `prog.mp4`'s picture. Its sounds: an English commentary, flagged as one, then the film in English (default) and in Japanese, tones of 300, 500 and 700 Hz. Its SRT tracks: English forced, two cues (2 s and 30 s), English whole, Spanish whole (default) |
| `sound.m4a` | sound alone | 1 min of AAC stereo and no picture |
| `radio/index.m3u8` | sound alone, as HLS | 1 min of AAC stereo and no picture: a master that names a sound codec and no other, and one playlist of fMP4 segments |
| `hlg.mp4` | HDR | 20 s of 1080p24 HEVC Main 10 (`hvc1`) in HLG with BT.2020 colours, with AAC stereo |
| `tv_1080i.ts` | TV channels | 1 min of 1080i50 H.264 as a channel sends it: really interlaced, the top field first, MP2 stereo, in MPEG-TS |
| `cuts/index.m3u8` | a film with an advertisement | 36 s of 360p24 in parts of 2 s, and behind its first 20 s an advertisement of 8 s between two `#EXT-X-DISCONTINUITY`: a smaller picture, its clock from the beginning again, and its sound with 44,100 Hz and one channel, not 48,000 and two |
| `captions/index.m3u8`, `mp4.m3u8`, `master.m3u8`, `mp4_master.m3u8`, `none.m3u8`, `named.m3u8`, `empty.m3u8`, `empty_master.m3u8` | captions in the picture | 40 s of 360p24 with a tone, in transport stream segments and in fMP4 ones, and none of the playlists says a word of its captions. They lie in the picture (CEA-608): empty at first, in channel 1 a line of 3 s every 4 s from 12 s on ("CC1 at 00:12"), in channel 3 one of 1.5 s every 4 s from 26 s on. `master.m3u8` leads to the first and `mp4_master.m3u8` to the second, and they say nothing either; like every main playlist here they name the codecs. `none.m3u8` is the same with `CLOSED-CAPTIONS=NONE`, `named.m3u8` with channel 1 named as English. `empty.m3u8` is the first 10 s, in which there is room for captions and none, and `empty_master.m3u8` leads there |
| `containers/` | containers | one small film of 20 s (360p24, about 300 kbit/s, a key frame every 2 s, with a tone of 440 Hz) in each container that people have; what they hold is made once and copied where that goes: |
| `containers/film.mov`, `film.3gp` | containers | H.264 and AAC, the index behind them |
| `containers/fragments.mp4`, `indexed.mp4` | containers | the same in fragments, with no length in front and the table of them behind; the second has an index in front of each fragment too |
| `containers/film.flv`, `noindex.flv` | containers | H.264 and AAC, with a list of the key frames in front, and without one, as ffmpeg writes it by itself |
| `containers/vp9_opus.webm`, `vp8_vorbis.webm` | containers | VP9 with Opus, VP8 with Vorbis |
| `containers/stream.mp4` | containers | a transport stream (H.264, AAC) under a wrong name |
| `containers/ac3.m2ts`, `dts.m2ts` | Blu-ray streams | the picture with AC-3 (type 0x81) and with DTS (0x82), in packets of 192 bytes |
| `containers/disc.m2ts` | Blu-ray streams | 12 s with three sounds that only discs have: TrueHD (0x83, without the AC-3 that a disc has in the same packets), LPCM in 16 bits (0x80) and E-AC-3 (0x84) |
| `containers/opus.ogg`, `noindex.mp3`, `tone.flac`, `tone.wav`, `tone.aac`, `tone.mka` | sound alone | the tone as Opus in Ogg, MP3 of 128 kbit/s without a Xing header or a tag, FLAC, 16 bits in one channel, AAC with ADTS headers, and AAC in Matroska |
| `samples/` | HDR, picture subtitles | the video and subtitle files of the folder given, all in one, under their own names |

- The script checks all of the above and prints a line per file. A new set is built beside `accept/` and takes its place
  only when every line is `ok`: a set that is there is whole, and a run that fails or is stopped leaves the old one.
  One run at a time: a second one in the same folder stops and says so.
- Where a Mac's video chip can't be had it encodes in software. Every encoder is tried first, and one sentence names the
  one an ffmpeg lacks.
- `cut.mp4` is as it should be: an engine must neither take its end for the end of the episode nor wait for the missing
  part for ever.
- The keys are made up for tests, which read them from `keys.json`; nothing prints them.
- The samples are other people's work and stay out of git. A file with a name the set has already (test-media's own
  `pgs.mkv`) is left out.

### Old formats

`mkaccept.sh MEDIA_DIR old [VC1_DIR]` makes a set of its own, `accept-old/`, in a minute (about 220 MB), and doesn't touch
`accept/`. `check` proves both. Each film lasts 20 s, has a tone and shows the time and the picture's number in its corner.

| File | What it is |
|---|---|
| `mpeg2_576i.ts`, `mpeg2_1080i.ts` | MPEG-2 with B-frames as TV channels send it: 25 pictures a second, each woven of two moments, the top field first. 576i is wide (its pixels are 64:45) |
| `mpeg2_576p.ts` | the same without fields |
| `mpeg1.ts`, `mpeg1.mpg` | MPEG-1 at 352x288 in a transport stream, and as on a Video CD, in a container of MPEG-1 too |
| `xvid.avi`, `xvid_b.avi` | MPEG-4 part 2 (`XVID`) without B-frames (Simple Profile), and with two in a row (Advanced Simple Profile). An AVI names no times, and its pictures lie in the order they are decoded |
| `xvid_packed.avi` | `xvid_b.avi` with its B-frames packed as DivX 5 and Xvid do it: two pictures in one chunk, and an empty one later |
| `xvid_cut.avi`, `xvid_cut_ac3.avi`, `xvid_cut_mp2.avi`, `xvid_cut_dts.avi` | `xvid.avi` with its sound (MP3, AC-3, MP2 and DTS) cut as VirtualDub cuts it: half a second in front and then a 25th of one beside each picture, in the middle of frames. The header of the first says how many pieces there are where it should say how many bytes. ffmpeg's own AVIs have a whole frame in each piece, and most real ones don't |
| `xvid_untold.avi` | `xvid.avi` with a header that says 0 where it should say how long the film, its picture and its sound are, as a program leaves it that never came back to its beginning. Its index is there |
| `xvid_broken.avi` | `xvid.avi` as a recorder leaves it that dies in the middle of its last piece: without a length, a size or an index, though its header says that there is one |
| `xvid_parts.avi` | `xvid.avi` in three parts of the file, as ffmpeg writes a film of more than a gigabyte (OpenDML): new ones begin after 4 and 10 s. `idx1` has the first part only, and each part ends with indexes of its own, whose places the header names |
| `xvid_adpcm_ms.avi`, `xvid_adpcm_ima_wav.avi`, `xvid_wmav1.avi`, `xvid_wmav2.avi` | `xvid.avi` with sound that no phone and no TV decodes: the two common kinds of ADPCM and the first two of Windows Media Audio. Each piece is a block of it |
| `divx3_div3.avi`, `divx3_mp43.avi`, `divx3_mp42.avi` | Microsoft's MPEG-4, version 3 under its two names (`DIV3` is DivX 3's own) and version 2 |
| `vc1_NAME.mkv` | each raw VC-1 stream `NAME.vc1` of VC1_DIR, again and again, with a tone; its corner shows no time |
| `sizes.ts`, `sizes.avi` | the picture's size changes after ten seconds: 576p and then 1080i, 640x352 and then 320x176 |
| `spoiled/` | most of these films again, with damage in the picture from the second second on: single bytes, and pictures that break off. The same damage each time. A player may show what it can of them, or say that it can't, but it has to live |

ffmpeg can't encode VC-1. `SA20021.vc1` (704x480) and `SA10143.vc1` (720x480, interlaced) from
<https://fate-suite.ffmpeg.org/vc1/>, the samples of FFmpeg's own tests, do. Nobody names a licence for them there, so
they are for tests only and stay out of git.

## Each run: the server, then the suite

| Target | Server bind | `QOE_HOST` |
|---|---|---|
| macOS, iOS simulator | 127.0.0.1 | 127.0.0.1 |
| Android emulators (on their cellular link) | 127.0.0.1 | 10.0.2.2 |
| Windows and Ubuntu VMs | 10.211.55.2 only | 10.211.55.2 |

```bash
python3 tool/qoe/server.py tool/qoe/media 18081 --bind 127.0.0.1 --log /tmp/qoe-server.csv &
python3 tool/qoe/server.py tool/qoe/media 18082 --bind 127.0.0.1 --log /tmp/qoe-server2.csv &
flutter test integration_test/player/qoe_test.dart -d <device> --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true --dart-define=QOE_HOST=127.0.0.1 --no-uninstall > /tmp/qoe.log 2>&1
python3 -B tool/qoe/report.py macos=/tmp/qoe.log --compare tool/qoe/baselines-2026-10-13.json
```

- `--dart-define=QOE_ONLY=name,name` runs some scenarios (the warm-up always runs).
- `--dart-define=QOE_SKIP=name,name` leaves some out, named or not. Each memory row runs in a process of its own:
  the main run skips `memory-mp4-30M` and `memory-4k`, and one more run each names it in `QOE_ONLY`.
- A scenario fails after 8 minutes (a torrent row after 12) instead of hanging the run.
- The live HLS scenarios start their own feed through `/_control/live`; the live TS channel at `/live.ts` needs nothing started.
  The ladder rows' feeds are `live.sh`'s `hls-ladder` and `dash-ladder`: 1080p, 720p and 480p, encoded on the Mac in
  real time. `/_control/live?kind=hls-hevc` is for the engines' acceptance suites: a channel with an HEVC picture, in
  MPEG-TS segments like `hls`.
- The second server (18082, `--dart-define=QOE_PORT2=…`) is the two-source rows' other host. Without it they
  report skipped.
- The first server's TLS 1.3-only port (`--tls-port 18443 --tls-cert leaf.pem --tls-key leaf.key`,
  `--dart-define=QOE_TLS_PORT=18443`) is `tls13-only`'s host, with a certificate from `mkca.sh`'s test CA. The row
  plays only where the device trusts that CA (`--dart-define=QOE_TLS_TRUST=simulator|emulator|vm`); with `none`, the default,
  it reports skipped.
- `links.py PORT` is a server of its own, for the engines' acceptance suites: a channel over RTSP and over plain UDP,
  encoded on the Mac in real time from `/start` to `/stop`. Its head lists the links and the orders, its test is
  `test_links.py`. The Android engine's `accept.sh` starts it with `--emulator`.
- Stop the servers afterwards, and on a VM delete the test tree.

`tool/qoe/run.sh` does all of that for one device, and stops what it started:

```bash
QOE_MIRROR=/path/to/a/scratch/mirror bash tool/qoe/run.sh macos my-run ''   # the whole suite on macOS
bash tool/qoe/run.sh android my-run live-hls-start,live-hls-jitter           # two scenarios on the phone emulator
QOE_AVD=Television_4K bash tool/qoe/run.sh android my-tv-run ''              # the TV emulator
bash tool/qoe/run.sh ios my-run '' --fresh=memory-mp4-30M,memory-4k          # each memory row in a process of its own
```

- Its logs are `build/qoe/<name>.log` (and `<name>-fresh-<row>.log`), each beginning with a `QOE-RUN` line (the tree,
  the target, the rows), beside its servers' request logs (`-server.csv`, `-server2.csv`), the Mac's load
  (`-host.csv`, from `hostwatch.sh`) and on Android the emulator's logcat (`-logcat.txt`, cleared at boot), what
  dropbox kept of an ANR or a native crash (`-anr.txt`) and a bugreport after an ANR, a crash or a watchdog.
  `<name>-summary.txt` has a line per invocation.
- It refuses to start with under 15 GB free or with something serving 18081, 18082 or 18443, then waits (up to 45 minutes)
  until other work on the Mac takes under one core (`--no-wait` skips it). Three watchdogs stop a hung tool and exit
  3: no test started in 15 minutes, the log silent for 10, `(tearDownAll)` for 5. A tool that failed itself (exit 79,
  no tests found, a lost log reader) runs once more. `--test` takes one file: two in one invocation lost the second.
- Every app is built with `SKYSTREAM_NO_BACKGROUND_UPDATES=true`, so no extension update starts in the middle of a row.
- macOS runs in the mirror as `dev.akash.skystream.qoe`, whose data folders are cleared before each invocation; the
  owner's app and the CS3 work's `.cs3mvp` are never touched. `macos_focus_guard.sh` raises the app once the Mac has
  been idle a minute, so Stage Manager can't park its window, and logs a window off the screen.
- iOS uses the booted simulator or boots `QOE_SIM_NAME` (iPhone 17) and shuts it down after; the app is uninstalled
  before each invocation. With `QOE_SIM_NAME` set, no other simulator is taken, booted or not.
- Each run makes a fresh test CA into `build/qoe/tls/` (`mkca.sh`: P-256, name-constrained to 127.0.0.1, 10.0.2.2,
  10.211.55.2 and `qoe.test`, 7 days, readable by the owner only) for the TLS port. The iOS simulator trusts it
  (`xcrun simctl keychain <udid> add-root-cert`, in the simulator's own keychain), and so does an Android emulator up to
  Android 13, until it ends (`qoe_android_trust`: a cover over the system's certificates). macOS, a real phone and newer
  emulators pass `QOE_TLS_TRUST=none`: the first two would need the owner's own trust stores. Old CAs stay in the
  simulator's keychain: each signs for the suite's addresses only and expires in a week.
  On macOS the app itself gets the CA (`--dart-define=QOE_TLS_CA=…`, base64), and the row `inline-dns` tells Dart's TLS
  to trust it, in that process alone.
  A VM's round and Android's make one constrained to `qoe.test` alone (`mkca.sh OUT_DIR vm`), since Dart's TLS on
  Linux refuses a CA that is constrained to addresses, and the VM's takes it out of the guest at its end.
- `test_server.py` needs an `openssl` with `verify -verify_ip`: with macOS's own LibreSSL first in the path one test of
  the CA fails whatever the CA is.
- Android boots `QOE_AVD` for each invocation, with its window unless `QOE_NO_WINDOW=1`, after restarting adb's server
  with mDNS off (a phone on wireless debugging reconnects by hand afterwards). The phone runs on its cellular link; the television's clock is set
  from the Mac's (its snapshot starts it days behind). With `QOE_EMU_PORT` set (a console port of the run's own), the
  emulator boots read-only beside any others and adb's server is left as it is, so several runs can share the Mac.
- `QOE_DEVICE=SERIAL` runs on a real phone instead: nothing boots, adb's server is never ended, and no bugreport is
  taken. The preview app is uninstalled first, as on an emulator. The phone reaches the servers through `adb reverse`, at
  0.0.0.0 and not at 127.0.0.1, since the Android engine gets no next film ready that comes from the device itself: build
  the app of `--app` with `QOE_HOST=0.0.0.0`. Every app on the phone reaches them that way, so there the server gives out
  no smoke sources, and neither rings the phone nor takes it off its network (`QOE_ADB_REAL`): those rows are for the
  emulator. Its controls answer only who sends the run's word (`QOE_WORD`, made anew for each run). An app for `--app` is
  built with a word of your own, `--dart-define=QOE_WORD=…`, and the run gets the same one. The word keeps other apps
  from disturbing a run by chance or on purpose; it is no secret from somebody who takes the test app apart, so put
  nothing behind the controls that would harm the phone or the Mac. Of the phone's log only the preview app's lines are
  kept.
- Port 8090 taken on the Mac moves the app's TorrServer elsewhere, so a macOS torrent run says so.

`tool/qoe/matrix.sh macos|ios|android|androidtv NAME` runs a target's whole set for P1 Part 5's matrix: the main run
with the memory rows each in a fresh process, two repeats of the noisy rows, the real torrent, the smoke and the
target's triggers, and writes `build/qoe/NAME-manifest.json` for `report.py`. On
`ios`, `android` and `androidtv` it also runs `torrent-8090-taken` in a process of its own (`NAME-torrent-8090`, its
log stopped after 2 silent minutes rather than 10: the app may die in it). It stops
after a main run a watchdog stopped or that printed nothing. `--add=repeat ROWS` adds one more reading of some rows
(the escalation to five), `--add=rerun ROWS` runs rows again into the main run.

### The VMs

`tool/qoe/vm/windows-round.sh NAME SET` and `tool/qoe/vm/ubuntu-round.sh NAME SET` run a round on a VM from the Mac.
SET is `all` or steps joined with commas (`main`, `fresh`, `repeats`, `torrent`, `smoke`, `triggers`,
`profile`, and the steps below that `all` leaves out) or `rows:ROW+ROW`. A step named again is numbered, as `rows:`
repeats are, so each keeps its own log: `coreloop,smoke,coreloop` runs `coreloop`, `smoke` and `coreloop2`. One of
`mpv`'s steps can be named alone, for those a round missed: `mpv-outage,mpv-films`. Each tars
the tree (stopping when a
`dart-defines.json` is in it), serves on 10.211.55.2 only, sets up a test copy under its own identity, runs the steps,
collects the logs and a manifest into `build/qoe`, fetches the app's own diagnostics (`NAME-diag-app.1.log`,
`NAME-diag-app.log`, `NAME-diag-crashes.jsonl`, and those a clear kept mid-round, below), and then,
whatever happened: undoes any trigger state, deletes the test copy (on Windows with cmd's `rmdir`, then the pub-cache
scan), stops the VM, stops its servers and compacts the disk. Every row starts the app again in one process, and each
start writes the session's log ring out again, so read a fetched log from its last `Session:` line. Ubuntu's login keyring password comes on the
script's stdin, typed at its prompt or piped in (from the macOS Keychain, say, with `security find-generic-password
-w -s ITEM`), and is never written anywhere:

```bash
bash tool/qoe/vm/windows-round.sh p5-windows all
bash tool/qoe/vm/ubuntu-round.sh p5-ubuntu all     # asks for the keyring password
```

The Ubuntu VM is `Ubuntu 26.04 ARM64`, its user `parallels`, its disk
`~/Parallels/Ubuntu 26.04 ARM64.pvm/harddisk1.hdd`, and its Flutter `/home/parallels/flutter`, a shallow clone of the
tag the repository builds with. `QOE_UBU_VM`, `QOE_UBU_USER`, `QOE_UBU_DISK` and `QOE_UBU_FLUTTER` name others. It holds
the packages CI's Linux job installs (`.github/workflows/ci.yml`), `git` and a JDK 21, and
`libmpv-dev` and `mpv`, which are too old for the app's player. Its GNOME has a Wayland session only, which goes blank and locks
after five idle minutes, so `ubuntu/launch.sh` runs the steps under `gnome-session-inhibit`. It also makes the screen
1920 x 1200, which else is as large as the VM's window on the Mac: on a small one the player takes no better quality than
480 lines, and the rows that wait for one fail. A round stops Ubuntu's
update timers until the next start, and kills Parallels' drag-and-drop helper before the stop, which GNOME would
otherwise hold up for 90 s.

The Windows VM is `Windows 11`, its user `akash`, whom Windows signs in by itself, and its disk
`~/Parallels/Windows 11.pvm/harddisk.hdd`. It is an Arm machine, but what a round uses in it is x64, as most users'
machines are, and runs under Windows' own emulation: Flutter in `C:\Users\akash\flutter-x64`, a shallow clone of the tag
the repository builds with; a JDK 21 in `C:\Users\akash\jdk21-x64`; Git; and Visual Studio 2022's Build Tools (17.14, as
CI's `windows-2022` has) with the C++ workload, the x64/x86 tools, CMake, ATL and the Windows 11 SDK 26100.
`QOE_WIN_VM`, `QOE_WIN_HOME`, `QOE_WIN_DISK`, `QOE_WIN_FLUTTER` and `QOE_WIN_JAVA` name others.

These settings live in that VM alone, so a new one needs them set again:
- The user's variable `FLUTTER_HOST_ARCH=x64`, before Flutter's first run: without it Flutter turns itself into an Arm
  build.
- Developer mode, for the plugins' links: `AllowDevelopmentWithoutDevLicense` = 1 in
  `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock`.
- Never asleep and never locked: every `powercfg` timeout 0, `powercfg /hibernate off`.
- No updates and no maintenance by itself, which could restart the VM or slow a round: `NoAutoUpdate` = 1 in
  `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU` for Windows, `AutoDownload` = 2 in
  `HKLM\SOFTWARE\Policies\Microsoft\WindowsStore` for the Store, Edge's two `MicrosoftEdgeUpdateTaskMachine` tasks and
  its `edgeupdate` and `edgeupdatem` services disabled, and `MaintenanceDisabled` = 1 in
  `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance`. Update it by hand now and then.
- Nothing of its own at the sign-in: Teams and the Office hub off among Task Manager's startup apps, and the Widgets off
  (`AllowNewsAndInterests` = 0 in `HKLM\SOFTWARE\Policies\Microsoft\Dsh`).

A round only looks for the first of the update settings, and names a VM without it in `NAME-round.txt` (`this Windows
updates itself`).

Each VM's rounds have four ports of their own on the Mac, so a round on one never meets the other's: 8765 (the guest's
files), 18081, 18082 and 18443 (the scenario servers and the TLS port) are Ubuntu's, 8767, 18083, 18084 and 18444
Windows'. A round doesn't start while something listens on one of them on 10.211.55.2 or on every address. The
addresses below are Ubuntu's; Windows' have 8767 in place of 8765. On a busy Mac `prlctl exec` fails to
send one command in five, with status 255 and a line such as `PrlJob_GetRetCode: Invalid argument`: a round sends each
again until it goes (`vm_lib.sh`'s `vm_exec`), so that line on its console is no failure of the round.

`extensions`, a step that `all` leaves out, runs the JS pool's device test (`integration_test/extensions/js_pool_test.dart`,
plan 2D-14): its `NAME-extensions.log` holds the `JS_POOL_BASELINE`, `JS_POOL_RUNAWAY`, `JS_POOL_RECURSION`, (plan 2E-8) `NUVIO_POOL` and (plan 2H-10) `CATALOG` lines, and no `QOE` line.
`cloudstream`, which `all` leaves out too, runs the CloudStream runtime's device suite
(`integration_test/cloudstream/cloudstream_runtime_test.dart`, plan 2F-12) with `CS3_E2E=true` and
`CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3`: the round serves SkyStream's own test plugin
(`packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3`) beside the guest's files, so it starts and stops with
the round's other servers, and a tree without it starts no round. The suite's engine is a Java sidecar, so the guest
needs a Java 17 or newer: Windows' run points `JAVA_HOME` at `QOE_WIN_JAVA`, and Ubuntu's unsets it, so `java` must be on
its `PATH` (both VMs have Java 21). Its `NAME-cloudstream.log` holds the `CS3_RUNTIME_PART` lines and the `CS3_RUNTIME`
line, and no `QOE` line.
`catalog`, which `all` leaves out too, runs the catalogs' host tests (Ruling 2H-62): `flutter test
test/catalog/catalog_batch_test.dart test/catalog/sky_archive_test.dart test/catalog/skystream_catalog_test.dart
test/catalog/cloudstream_catalog_test.dart` in `packages/sky_extensions`, with no device, on the guest's own file system,
so the commit's renames, the archive's folders and the sweeps meet NTFS and ext4. Its `NAME-catalog.log` holds the test
runner's lines, and no `QOE` line.
`apptests`, which `all` leaves out too, runs the app's host tests that need the guest's own system (plan 6E-5a;
`vm_steps.py`'s `APP_TESTS`), with no device, in the app's folder: the settings folder's test, which sets modes with the
guest's `chmod` and asks the settings' plugins where they write on Linux (on Windows it skips its cases), and the Discord
status' own, with a stand-in for Discord behind the guest's socket on Ubuntu and its pipe on Windows. Its
`NAME-apptests.log` holds the test runner's lines, and no `QOE` line.
`downloads`, which `all` leaves out too, tries the real app's downloads (plan 5B, section 8): `flutter test
tool/library/desktop_round_test.dart`, with no device, builds the app, serves it films from the guest itself, starts it
and kills it. The identity is cleared before it, and before the next app step. Its `NAME-downloads.log` holds a `ROUND`
line for each step, and no `QOE` line. On Ubuntu the round itself keeps the session awake (`ubuntu/launch.sh`).
`mpv`, which `all` leaves out too, runs the desktop engine's device tests (plan NP-04) in the example app of
`packages/sky_player_mpv`: `mpv-dev_mode`, `mpv-window`, `mpv-two_windows` (the app's own behind it), `mpv-rules`,
`mpv-acceptance`, `mpv-outage`, `mpv-lists` and `mpv-films`; and `mpv-system`, the package's own tests that ask Windows itself (Ubuntu
skips them). Each can be named alone. `mpv-endurance` is only run by its name, since it takes a quarter of an hour: a
film of ten minutes from start to end, and twenty films in one player, with the app's open files (on Windows its handles)
counted. So is `mpv-memory`, three minutes: what ten players, one after the other, leave in the app's memory, on Linux told
apart by kind. And `mpv-hosts`, half an hour: nineteen ways in which a film's server may behave, each with a `HOST` line for
the table that the other engines have, too. The scenarios A are in `acceptance`, E01 and E02 in `outage`, E03 to E06, E08 and E09 in `films`;
those three need `accept/` with its samples on the server. The engine opens its own window on the guest's screen;
`QOE_X11=1` before `ubuntu-round.sh` sends it and the app through XWayland. For every round of the app and of the example
the tree has to hold the guest's libmpv in the package's `linux/prebuilt/` or `windows/prebuilt/`, which git ignores
(`tool/fetch_libmpv.sh`): without it nothing plays, since Windows has none of its own and Ubuntu 26.04's is too old. The
device tests' logs hold an `NP04` line for each check, and no `QOE` line.
`player-window`, which `all` leaves out too, plays two episodes in the app itself with the desktop engine
(`integration_test/player/player_window_test.dart`, plan NP-08) and works every control in mpv's window by key and mouse.
Its log holds a `WINDOW` line for each check, no `QOE` line, and a picture of each state as text:
`python3 tool/qoe/vm/shots.py build/qoe/NAME-player-window.log FOLDER` makes files of them.
`coreloop`, which `all` leaves out too, runs the core loop's device test (`integration_test/core_loop/core_loop_test.dart`,
plan 2J-10) with `CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3`: from a fresh install of the test
copy's app it adds each system's extensions, searches, opens a title and plays. Its CloudStream cases install
SkyStream's own test plugin from the round's file server, which serves it as it does for `cloudstream`, and need the
same Java. Its seventh case plays a real title, Internet Archive's *His Girl Friday*, from the fetched set (plan
2K-16): only when the tree holds `build/compat/fetched.json` does the round serve the set, as for `compat`, and pass
`COMPAT_SET=http://10.211.55.2:8765/compat`. Without it the round runs the core loop as before (the refusal of a
`build/compat` with no `fetched.json` is the `compat` step's alone). Its `NAME-coreloop.log` holds the `CORE_LOOP` line,
with the `real` figure when the set was served, else the `CORE_LOOP_SKIP real` line (which a served set whose Internet
Archive moved on, left the listing or wasn't fetched prints too, naming that), and no `QOE` line.
`library`, which `all` leaves out too, runs Library's device test (`integration_test/library/library_core_test.dart`, plan
5A-11): with no network it plays two saved episodes, deletes, undoes and clears. The run clears the app's data before it.
Its `NAME-library.log` holds the `LIBRARY-CORE` line, and no `QOE` line.
`goldens` and `goldencheck`, which `all` leaves out too, are the golden pictures, with no device: `goldens` draws every
master (`tool/goldens.sh --update-goldens`), `goldencheck` compares with the ones the tree holds (`tool/goldens.sh`).
The script finds the golden tests of the app and of every package by itself. Goldens run on ARM Linux only
(`skipGoldens`), so both are Ubuntu's steps, and a Windows round that names one starts nothing. A golden test that
overflows or throws fails either step; a picture that differs, or has no master, fails `goldencheck`. After each step the
run packs what the golden steps left, a tar in base64, since the round reads guest files through prlctl's `cat`, a text
path, and records beside it their PNG count and the tar's byte size and sha256. `ubuntu-round.sh` reads them back, again
until the decoded tar has the guest's size and sha256, `tar` lists it with no error, and it names as many PNGs as the
guest counted (`tar` names an image from its header before its data, so a read cut inside the last image still names
them all), three reads at most. Then it unpacks them into `build/qoe/NAME-goldens/`, an earlier round's images cleared
first, each at its path below the repository root: the masters in `goldens/` folders, and for each picture that differed
its images in `failures/`. Nothing goes into the tree. Look at the masters that changed, then copy them in
(`rsync -a build/qoe/NAME-goldens/ ./`) and commit them with the code that changed them. A transfer still not the
guest's says what was off in `NAME-round.txt` (`goldens: after 3 reads the transfer is not the guest's: N of M images, B
of S bytes, sha256 differs, tar failed; none kept`), and so does an unpack that fails (`goldens: tar could not unpack
the transfer; none kept`); either fails the round, with nothing kept. The step's own log holds the test runner's lines,
and no `QOE` line.

To change a few pictures, still draw them all: the drawing itself takes about five minutes, and a picture that nothing
changed comes out byte for byte as it was. So, with your change in the tree and its look settled:

1. Run a round with the set `goldens`, then `rsync -a build/qoe/NAME-goldens/ ./`.
2. `git status --short -uall -- '*.png'` names the pictures that changed, and those alone. Look at each. One that you didn't
   mean to change is a finding, not something to commit.
3. Commit them with the code that changed them. Every drawing committed stays in the repository for good, so commit
   once, at the end.

A test that draws with the text font alone shows boxes in place of the icons: load both with `loadAppTestFonts`
(`test/support/app_golden.dart`). The names in a picture are made up, those of extensions, sources and films too. A
large smooth gradient takes ten times the room of plain areas (1 MB for one picture): draw one only where it is what the
picture is about.

`compat`, which `all` leaves out too, runs the compatibility suite (`integration_test/compat/compat_test.dart`, plan
2K-8) with `COMPAT_E2E=true`, `CS3_TEST_EXTENSION=http://10.211.55.2:8765/SkyStreamTest.cs3` and
`COMPAT_SET=http://10.211.55.2:8765/compat`. The round serves SkyStream's own test plugin, as for `cloudstream`, and the
fetched set, `build/compat` (which `dart run tool/compat/fetch.dart fetch` writes), whole, as `compat/`. A tree with no
`build/compat/fetched.json`, which a fetch writes last, starts no round, and the round says how to fetch the set. The
suite's container is its own, over a temporary support folder, so the step clears nothing itself (as the first app
step after a `coreloop`, the run's clear comes before it, below), and its CloudStream rows need the same Java. Its
`NAME-compat.log` holds a `COMPAT` line a row and the `COMPAT_SUMMARY` line, and no `QOE` line.

Every app step is built for the preview channel (`--dart-define=SKYSTREAM_CHANNEL=preview`): a desktop build of this
tree names its channel, or stops at CMake. The test copy keeps an identity of its own all the same:
- On Windows the setup rewrites `CompanyName` (`QOE_WIN_COMPANY`), so the app's data goes under
  `%APPDATA%\<that company>\SkyStream Preview`, never under the owner's.
- On Ubuntu it rewrites both of `linux/CMakeLists.txt`'s `APPLICATION_ID` lines, production's and the preview's, to
  `QOE_UBU_APP_ID`.

Before anything starts, the round itself refuses (exit 2, saying which value and why) a `QOE_WIN_COMPANY` other than
`dev.akash.skystream.` and lowercase letters or digits, or one the tree's `windows/runner/Runner.rc` already holds; a
`QOE_WIN_EXE` other than `skystream_` and lowercase letters or digits, or one the tree's `windows/CMakeLists.txt`
already holds; and a `QOE_UBU_APP_ID` other than `dev.akash.skystream.` and lowercase letters or digits. A tree without
either Windows file starts nothing too. The clears and the cleanup stop that exe and delete that company's folders (the
final script deletes `%APPDATA%\<company>` and `%LOCALAPPDATA%\<company>` whole), so each must be a test-only name.

The run starts no step on a test copy whose rewrites didn't take: it writes `not the test identity` to its
`started.txt` and stops, and writes `started` only after its guards let it. On Windows it asks
`windows\CMakeLists.txt` for the test exe's name and `windows\runner\Runner.rc` for the test company; since the round
has refused one the tree's own file holds, only the setup's rewrite can put it there. On Ubuntu it asks every
`APPLICATION_ID` line for the test app id. A round whose run stopped so says `the run stopped at its guard: not the
test identity` and launches it no more.

The steps share that identity, so the run clears its support folder (its database, preferences and extension files)
before every `coreloop` step, whose contract is a fresh install, before every `library` step, which needs an app without
a library, and before the first app step after a `coreloop`, since the
core loop cleans nothing up (Ruling 2I-52 (2)). On Windows it stops the test exe, then deletes
`%APPDATA%\<that company>\SkyStream Preview` with cmd's `rmdir`, and once more 10 s later if the folder is still there:
a file another process holds survives `rmdir`, and right after a core loop CloudStream's engine, a child of the app,
not the exe the clear stops, may hold files there for up to 5 s. On Ubuntu it deletes the run's own
`$XDG_DATA_HOME/<that app id>`. What the folder's `diagnostics` held is kept first, under the round's folder as
`diag/POSITION-STEP`, by the last app step that wrote it, POSITION being that step's 1-based place among SET's steps,
each step that `all`, `fresh`, `repeats` or `mpv` expands to counted, so a set naming a step twice keeps each one's
apart. The round fetches them beside the final ones, as `NAME-POSITION-STEP-diag-app.1.log`, `-app.log` and
`-crashes.jsonl`: after `coreloop,smoke`, `NAME-1-coreloop-diag-app.log`, say, and after `fresh,coreloop,smoke`,
`NAME-3-coreloop-diag-app.log`. After each clear the run appends `before STEP: gone` or `before STEP: left` to
`clears.txt` in the round's folder, and the round says each line in `NAME-round.txt`, as `clear before STEP: gone`, or
for a folder left, `the clear before STEP left its folder`. It reads the file again, three reads at most, while it
holds fewer lines than SET has clears, and a read still short says so (`clears.txt: N of M lines read`). The steps
after a clear run on, as they would have.

A round also makes the run's test CA, serves its certificate alone to the guest (`qoe-ca.pem`; the keys stay on the
Mac) and the TLS port on 10.211.55.2, puts the CA into the guest's trust store after the setup (`certutil -addstore -f
Root` on Windows, `update-ca-certificates` on Ubuntu) and takes it out again in the cleanup (`certutil -delstore Root
"SkyStream QoE test CA"`, which also takes any a stopped round left; `update-ca-certificates --fresh`). Every app step
gets `QOE_TLS_TRUST=vm`.

### Profile builds

The spec's app part (1.8) is judged on profile builds on the desktops: on macOS
`run.sh macos NAME start-mp4-8M,start-mkv-8M,start-hls-8M,start-mp4-30M,live-ts-start --profile`, and the VM rounds'
`profile` step (`flutter drive --profile` on Windows, `flutter run --profile` on Ubuntu, where
`flutter test` dies). `report.py` takes the app part from the server's log: the push to the row's first media request.
A profile run is a column of its own (`macos-profile=build/qoe/NAME.log`).

### An app built beforehand

On Android `run.sh --app=APK` builds nothing: for a night when nobody is there, or several sets of rows from one build.
The app asks the scenario server which rows to run (`/_control/rows`), and its ports are the ones it was built with:

```
flutter build apk --debug --flavor preview --target-platform android-arm64 \
  --target integration_test/player/qoe_test.dart --dart-define=SKYSTREAM_CHANNEL=preview \
  --dart-define=QOE_E2E=true --dart-define=QOE_ONLY=ask --dart-define=QOE_HOST=10.0.2.2 \
  --dart-define=QOE_PORT=18081 --dart-define=QOE_PORT2=18082 --dart-define=QOE_TLS_PORT=18443 \
  --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true \
  --dart-define=CS3_TEST_EXTENSION=http://10.0.2.2:18081/_fixture/SkyStreamTest.cs3
```

Run it from the commit the app was built from: a log names the folder's commit, not the app's.

A release build (R8) has no VM service, so `run.sh` can't drive it. Start the scenario server and the app by hand and
read `adb logcat -s flutter`. Android cuts long lines there, so a long row comes in pieces too (`QOE-PART 2/3|...|`),
and `report.py` puts them together.

## The real-life triggers and the real-world smoke

`triggers.md` has every trigger: its targets, the commands, what P1 should do and how `report.py` judges it, and the
checks a person runs. The smoke's day sources go in the git-ignored `build/qoe/smoke.json` (`smoke.example.json`
shows the shape), which the scenario server serves at `/_control/smoke`; `report.py` prints hosts only.

## What every row reports

Besides its own fields, each `QOE` line carries:

- `startMs`: the start counted from when the picture began to move, `ttffMs − (firstPosMs − startAtMs)`; HLS time
  moves in whole seconds, so `ttffMs` (the first moving report) reads 0–1 s late. Null for live rows.
- `visibleStalls`, `visibleStalledMs`, `flashes`, `stallIntervals`: the stalls of 250 ms or more and their time,
  the shorter ones, and the first 20 stretches as `[start, ms]`. Over the row's own stretch where it has one (from
  the cut, from a seek storm's first seek, the weak link's 90 s), otherwise the whole open.
  They end when the player takes its waiting sign down. Where it opens the film again in mid-play, that is seconds
  before the next picture: `connrate-4k` counts on to that picture (`waitsForPicture`), other rows don't.
- `serverOffsetMs`: the scenario server's clock minus the device's; `leaveBlockMs`: the longest the UI stopped while
  the row left (`leaveMs` is now read every frame).

The seek rows wait for the player to settle before each step and watch it up to 15 s. Each step gains
`nativeResumeMs` and `nativeLandedOffMs`, read from the native reports through the controller's test tap (null when
they never resumed in 15 s); a row lists in `reopened` the steps it took from the last settled position because the
player was reopening. The memory rows add `growthMb` (peak less at open) and `plan` (`ringMb`, `capMb`,
`bitrateFrom`, `freeMb`). Three rows are new: `pause-180` (three minutes paused, then play), `seeks-hls-30M` (+10,
+60, −10, −60 s) and `pick-during-stall` (a Quality pick during a stall: `pickBlockMs`, the longest the UI stopped).

The ladder rows (`live-hls-ladder`, `live-dash-ladder`, `dash-ladder`; users' reports of v2.9.0, 2026-10-21) play a
1080/720/480 ladder on Auto for 30 s, pick 720p in the Quality tab and play 25 s more. A film on the same line plays for
20 s before it, so that the engine knows how fast that is. Each reports the server's video segments as rendition
heights, before the pick (`autoSegments`, without FFmpeg's look at the same segment of each quality as the stream opens)
and from 5 s after it (`pickedSegments`), with the height Auto should play (`topHeight`, the tallest) and the picture
heights seen (`heights`). `report.py` passes a row whose every Auto segment is at `topHeight` and every picked one at
720p; a ladder with no 720p row in the Quality tab fails the row at the pick.

## The report

`report.py` prints one column per target, then a **Triggers** table, a **Real-world smoke** table (the smoke and the
real torrent: recorded, never compared) and **The spec's targets**, the spec's own numbers apart from the comparison.

```bash
python3 -B tool/qoe/report.py macos=build/qoe/p5-macos.log+build/qoe/p5-macos-fresh-memory-4k.log,build/qoe/p5-macos-rep1.log
python3 -B tool/qoe/report.py macos=build/qoe/p5-macos-manifest.json ios=build/qoe/p5-ios-manifest.json --compare tool/qoe/baselines.json
python3 -B tool/qoe/report.py macos=build/qoe/p5-macos-manifest.json --write-baseline tool/qoe/baselines.json
```

- Logs joined with `+` are one run's (the main run, its memory rows in fresh processes, its torrents, its smoke and
  triggers); a later one's row replaces an earlier one's. Runs joined with `,` are repeats. Every log's warm-up is one
  more reading of the first open. `matrix.sh`'s manifest names all of a target's logs.
- A cell is the median of its readings, its range and their count: `2.0 [1.9–2.3] ×3`. "(1 run)" marks a single reading
  of a cell research A found too noisy to read once on that target.
- Another subtitle or sound (`switch-*`): Android and Apple go on without a stop. On Windows and Linux the film may stand
  for at most one second, since mpv lets go of what it has loaded at a pick (0.1 to 0.5 s measured; `report.py` says more).
- An HLS start counts from motion (the first report less the position it reports: HLS time moves in whole seconds);
  a file's start is its first report, which is steadier there.
- Stalls read "N visible (T s), M flashes": a stall is the flag up for 250 ms or more, a flash is shorter.
- A memory row's growth (its most resident memory less what the app held at the open) is judged against the plan's
  ring plus the target's overhead, and memory-4k's plan must come from the file's size and runtime.
- Rows a frame stall overlapped (the log's `CS3-NO-FRAMES` lines), or that ran while other work took more than two
  cores of the Mac (`NAME-host.csv` and `NAME-server.csv` beside the log), are left out and named in the column's
  header, with the tree, the dates, the Mac's load and the device's clock. Other work is every process but the run's
  own (`hostwatch.sh`'s list: the emulator, the simulator, flutter, the servers); an iOS run's rows count the
  simulator's disk image services (`diskimagesiod`, `simdiskimaged`) as its own too, since its runtime is a
  compressed disk image they decompress, while the gate before a run still waits their boot I/O out; a VM round's
  rows count its own VM's process, the VM being the device, and Parallels' services as theirs, but not another VM.

`--compare` reads a baseline file: `baselines.json` (v3, written by `--write-baseline`: medians, ranges, counts and each
target's allowances, for each engine; libVLC's are from P1 Part 5's matrix) or the archived `baselines-2026-10-13.json`
(v1: the app before P1, one reading per row). A median worse by more than max(200 ms, 10 %, the target's allowance for that kind of figure) prints
REGRESSION and exits 1; on a cell that needs three readings, fewer than three on either side prints NEEDS REPEATS
instead; a REGRESSION from fewer than five readings asks for five before anyone rules on it (`matrix.sh --add=repeat`).
Stalls, memory growth, seek resumes, switches, the UI's pauses and the live delay are compared too. Outage and trigger
rows keep their rules: a FAIL is run once more before it counts (`matrix.sh --add=rerun`).

**Two engines.** Every row says which engine played it (`engine`; a row without it is libVLC's), and a column holds one
engine's rows. A column is compared with its own engine's baseline. `--baseline-engine vlc` holds it against libVLC's
instead, which is how an engine is measured against the one it replaced. `--write-baseline` replaces only the engines
and targets it is given. No build plays through libVLC any more: its saved figures (`baselines.json`) are what the
engines are held against.

```bash
bash tool/qoe/vm/windows-round.sh new main
python3 -B tool/qoe/report.py windows=build/qoe/new-manifest.json --compare tool/qoe/baselines.json --baseline-engine vlc
```

`open-close-10` runs only when it is named: one film is opened, played for three seconds and left ten times, and the row
compares the process's memory after the second time with that after the tenth. Each opening has an address of its own
(`prog.mp4?n=0` to `9`), so none is played out of an engine's film store: it is the same film, but new to the app each time.

## The outage rows

An outage row cuts the link and reports what the viewer saw and what recovery did:

- `pictureFrozenMs`, the longest the decoder went without a new picture from the cut on, `pictureFrozeAfterCutMs`,
  when that began, and `pictureMovingAtEnd`.
  The engine's count of pictures is read once a second (`stats()`), or the position where it has none
  (`renderedFrames`): that can't tell a frozen picture under running sound.
- `statusSeen` ("Reconnecting…" or "Waiting for network…" over the picture or the start-up view).
- From the screen's QoE log: `reopens`, `waits`, `checks`, `failovers`, `gaveUp`, and the failures' `signs`.
- `reopenAfterServerMs`: the reopen's first media request at the server, after the server answered again or
  recovery noticed the failure, whichever came later. A check's first kilobyte (`bytes=0-1023`) and HEADs don't
  count. `spotOffMs`: where the reopen started, against where the picture stopped.

`report.py` prints PASS only when a row keeps every rule of `outage_rule`, and otherwise the first rule it broke.
Each row's own expectations are in its `EXPECT`.

| Row | The cut | A pass shows |
|---|---|---|
| `drop20-mp4`, `drop20-hls` | every connection dropped for 20 s | the reopen within 2.5 s of the server answering again, where the picture stopped, with the picture kept |
| `stall20-hls` | 20 s with nothing sent | the picture back within the stall and 4 s |
| `drop60-mp4`, `drop60-hls` | dropped for 60 s | a wait with "Reconnecting…" over the picture once the buffer runs out |
| `outage120-hls` | dropped for 2 minutes | the same, and no source used up |
| `offline-120` | the phone emulator off its network for 2 minutes | "Waiting for network…", then playback resumes by itself |
| `gone403-2src` | source A answers 403 for 150 s | "Reconnecting…" over the picture, and a failover to B, on the second server, 45–70 s after the picture stood still |
| `busy503-ra` | 503 with `Retry-After: 4` for 55 s | checks at least 4 s apart, no failover, and the film goes on where it stood, with nothing left out |
| `hostdown-2src` | A dropped for 2 minutes while B answers | a failover to B 28–40 s after A's first unanswered check |
| `live-drop20` | a live HLS feed dropped for 20 s | a live reconnect over the kept picture |

`offline-120` runs on the Android phone emulator only. `run.sh` hands the server every emulator's serial
(`QOE_ADB_SERIAL`) and marks the phone (`QOE_ADB_TELEPHONY=1`), and `/_control/offline?secs=S` turns the phone's
mobile data and Wi-Fi off a second after it answers (so the answer gets through), then back on after S. A television
has no cellular link to turn off, and a Mac, a simulator or a VM shares its network with the server: there the row
reports skipped.

## The servers a film meets

How each engine holds against the hosts of the web, by hand or in a row of its own. A link's switches stand in it:
`http://HOST:18081/as/ramp=0-0.4-2-4.5-9.9-13.6MB,cut=20M/prog.mkv` is `prog.mkv` from a host that starts each request
slowly and cuts it after 20 MB. Several go together, with commas between them. `--with SWITCHES` gives them to every link
from the start, and `/_control/host?KEY=VALUE&KEY=VALUE` from now on. A playlist's parts come from the same host as the
playlist. What a host counts it counts for each link with other switches by itself: with another `id=` it is a new link.
`switches.py` has every switch, its test is in `test_server.py`.

Rates are kbit/s, or MB/s with `MB` behind them; sizes are bytes, or `K`, `M`, `G`; times are seconds.

| Situation | Switches |
|---|---|
| A film of an hour, so that ten minutes further on nothing is loaded | `long=6` with `prog.mkv` or `prog.mp4` (4.5 Mbit/s), `long=20` with `big4k.mp4` (4K, 21 Mbit/s). Nothing of it is on the disk. `index=front` or `index=end` moves the index; `index=bare` is an older Matroska file's, which doesn't say how long a line of the subtitles is on |
| Each request starts slowly (as measured on a file host on 27 December 2026) | `ttfb=1000,ramp=0-0.4-2-4.5-9.9-13.6MB`: the first byte after 1000 ms, then the rate in the first, second... second; the last one stays. The first 256 KB come at once |
| Each connection has its speed for life, by lot | `lot=8,fast=35MB,connrate=0.4MB`: one in eight gets 35 MB/s, the others 0.4. `seed=N` sets the order, which is the same in every run: with 7, the usual one, the fourth connection is the first fast one, with 5 the third, with 4 the ninth, with 1 the twelfth. Requests over one connection share its lot |
| One connection gets too little, several get more | `connrate=0.65MB` for each of them; with `onlyfirst=1` only the one that is there first is slow |
| All connections of a line together get so much | `line=2MB`; with `connrate` too, each has its own limit inside that |
| Fast at first, then less than the film needs | `full=200M,then=1MB` for good, `thenfor=120` for two minutes only. All connections of the link count together |
| It refuses for a while after so many requests, then all is as before | `refuseafter=60,refusewithin=30,refusesecs=45`; without `refusewithin` it counts all since the last refusal. `refusestatus=429` or `503`, `retryafter=45` |
| It refuses for the name of who asks | `notagent=Mozilla` refuses every request whose User-Agent has that in it, `onlyagent=Mozilla` every other one; with a 403, or `refusestatus=428` |
| The link runs out for good; a new one works | `expires=90` from the link's first request on (403), `expirescut=1` ends what is under way too; the new link has another `id=` |
| A new address at each request, and the old one is dead after a while | `redirect=1,moves=60`: 302 to a signed address, which answers 403 after 60 seconds, as one does that was never given |
| At most so many connections at once | `maxconns=2`: the next one gets a 503, or `busystatus=429`, `retryafter=5`; with `waits=3000` it is left waiting for 3000 ms first. `lingers=5000`: one that has ended counts for that long still |
| The connection is cut in the middle | `cut=20M` in every answer, `cuts=1` only once, `cutreset=1` with a reset |
| It goes silent and stays open | `silent=20M`, `silents=1` only once; `silent=0` before the first byte of the film |
| It takes connections over IPv6 and never answers there | `silent6=1`. The server listens on `::1` too, at the same port, and all is as on 127.0.0.1 without the switch. The link needs a host name that leads to both: with a number there is no other way. `localhost` is one on a Mac, but the app's proxy leaves that alone |
| It lacks some parts of a playlist's film, or falls silent in one | `parts=5-14` with `errrate=1,errstatus=404`, with `silent=200K` or with `cut=200K`: only the parts with these numbers go wrong, with `partsfor=30` only for so long after the first of them was asked for |
| It gives a web page in the film's place, as a site does whose link has run out | `page=0` from the link's first request on, `page=40` after so long |
| It closes a connection that has rested: nothing was asked for on it for so long, or its client took nothing, as in a pause | `rests=60`; with `restsilent=1` it stays open and is dead, as one is that a router on the way has forgotten |
| It knows no parts of a file | `norange=1`: 200 and the whole film, whatever is asked for; `chunked=1`: the same without a length |
| It hangs up without an answer on a request without an end | `noopenrange=1`: `bytes=0-` gets nothing, `bytes=0-999` and `bytes=-999` do; with `openstatus=400` it says that instead |
| It refuses a request for more than so much | `mostasked=1M`: 403, or `refusestatus`, also for all of the file |
| The length is wrong or missing | `length=+1M` or `length=-1M` in every answer (`%2B1M` in a control call), `length=whole` says the film's length for a part of it, `nolength=1` none |

| The film plays on | Server | `HOST` |
|---|---|---|
| this Mac, the iOS simulator | `python3 tool/qoe/server.py tool/qoe/media 18081` | 127.0.0.1 |
| an Android emulator | the same | 10.0.2.2 |
| the owner's phone | the same with `--closed`, and `adb reverse tcp:18081 tcp:18081` within `phone run` | 0.0.0.0 |
| the Windows or the Ubuntu VM | the same with `--bind 10.211.55.2` | 10.211.55.2 |

`/_control/requests` lists what was asked for, `--log FILE` also how fast it went out.

The rows `host-NAME` (`integration_test/player/qoe_host_rows.dart` has them all) play the same film from such hosts on
any engine: three jumps of 10 s as soon as it plays, a minute, a jump of 10 minutes, one of 5 back. `report.py` puts the
runs of several devices beside each other under "Hosts": the first picture, the stalls, the jumps, and whether the film
was lost. `host-page`, `host-noname` and `host-nobody` are films that aren't there: how long the player takes to say so
(where the device trusts the test's CA it can tell that its own line works). `host-hls-silent`, `host-hls-late` and
`host-hls-lacks` play a playlist's film for two minutes of which some parts go wrong, and say how much of it was left out.
`rested-4k` and `resteddead-4k` pause a film for longer than its host keeps a connection. All of them run only
when `QOE_ONLY` names them, best each in a process of its own: what the player has learned of one host holds for its
address.

## P2 Part 1's rows

Sources that ask for more than a plain address does (P2 spec, section 7). `qoe_lib.sh`'s `QOE_P2_PART1` names them
with four of P1's outage rows:

```bash
. tool/qoe/qoe_lib.sh
QOE_MIRROR=/path/to/a/scratch/mirror bash tool/qoe/run.sh macos my-p2-run "$QOE_P2_PART1"
```

| Row | What it plays | Judged on (`report.py`) |
|---|---|---|
| `header-cookie-hls`, `header-dash`, `php-playlist` | the HLS ladder, the DASH ladder and the HLS master as `hls/master.php` (a playlist known by its content alone), handed in with `Cookie: qoe=1` and `Origin: http://qoe.test`, from a host that refuses requests without them (`require`), sets a cookie of its own on each playlist and wants it back on every segment (`cookie`), and sends each request to a signed address first (`host?redirect=1`); 30 s, a jump to 80 % and 10 s more | it played, no request refused for a header or a cookie, one User-Agent, media served, the jump landed. An engine that doesn't send the host's cookie back is refused first and gets the source through the app's proxy: then `refused` counts from the picture on, `refusedFirst` holds the rest, and `proxyReason` says why |
| `login-hls` | the HLS ladder from a host that wants an `Authorization` on every request, and the same steps | as above; an engine that might show the login to another server gets it through the app's proxy from the start |
| `norange-mp4`, `chunked-mp4` | the 10-minute film from a host that sends it only as a whole, plainly and in chunks (`host`); after 40 s of play seeks +60, -30, +120 s and to 590 s, with 4 s of play behind each | the player goes to what it holds, above all 30 s back; to any other place, and always near the end, the app says no in words; the film plays on after each, nothing reopened or failed over. Its end isn't waited for |
| `onecon-mp4`, `etagflip-mp4` | the 10-minute film from a host with one connection at a time, and with an ETag that changes (`host`); seeks +60, -30, +120 s and to 590 s, then the end | played to the end with every seek resumed, nothing reopened or failed over |
| `resume-norange-mp4` | a film that was left at 3 minutes, on a host that ignores `Range` from then on: it plays from its start | it opened, and within 10 s of the film's start; how long that took is told, not judged |
| `burst503-hls` | the HLS ladder with 20 % of its segments answered 503 | as above, and no segment lost |
| `lostpart-hls` | the HLS ladder with the video's part at 5 minutes answered 404 for good, at every quality; a seek to 15 s before it, over it, a seek to 590 s, then the end | played to the end at the same source, with every seek resumed and no other segment lost. Opening it again behind the part is no fault here (`reopens` says `past-hole`); `overLostPartMs` is how long the way from the seek to 20 s behind the part's start took, 35 s of film less what was left out |
| `tls13-only` | the film from the TLS 1.3-only port, 20 s, and a jump to 5 minutes | played over TLS 1.3, and the jump landed; `proxyReason` says whether the engine did it by itself (null) or through the app's proxy (`tls`, Android 7 to 9); a refusal says whether the client offered too old a protocol or didn't trust the test CA |
| `torrent-8090-taken` | 127.0.0.1:8090 held by the test (answering as another app's TorrServer) before Sintel plays; Android and iOS, only when named | the app lived, its server is on another port, it never sent its token to the holder, and it played |

`report.py` prints a "P2 targets (Part 1)" table after the P1 ones. It still reads runs saved from builds that had the
loader, an earlier part of the player: their lines carry `loader`, and a "Loader" table comes after that one.

## The new engines' rows

What an engine has to do before a platform plays with it. They go by the rules in `report.py`, with no baseline, and most
play the acceptance media: a row whose file the server doesn't have is skipped and says so. `qoe_lib.sh`'s
`QOE_NEW_ENGINE` names them:

```bash
. tool/qoe/qoe_lib.sh
bash tool/qoe/run.sh android my-engine-run "$QOE_NEW_ENGINE"     # about 20 minutes
python3 -B tool/qoe/report.py android=build/qoe/my-engine-run.log
```

Where two engines played a run, as on an iPhone, whose encrypted films are mpv's, `@ENGINE` gives each its column:
`ios=LOG@aether ios-mpv=LOG@mpv`.

| Row | What it plays | Judged on (`report.py`) |
|---|---|---|
| `back-seek-2s`, `back-seek` | a film for 40 s, then 25 s back, inside the 30 s the player asks an engine to keep: one with a key frame every 2 s (`accept/prog_20m.mp4`), and `prog.mp4` with one every 10 s, from which a decoder has to work its way to the place | playing again within 500 ms, or 750 with the long distance between key frames, with no stall and a moving picture after it, and no more than 1 MB fetched again where the engine keeps a back buffer (`backBuffer`) |
| `budget-20m` | a 20 Mbit/s film for three minutes on a link three times as fast, with the viewer's buffer size at its smallest, 64 MB; what the engine holds, asked once a second | never more than its budget (`budgetMb`, from the QoE log's `engine` event) and 16 MB, at least half of it, no stall, 90 readings; skipped where the engine takes no budget in bytes |
| `live-hls-throttle` | the live 1080/720/480 ladder for 20 s, then on a link under what plays (4 Mbit/s, or 2 when 720p plays) for a minute | the height of the segments it loads goes down, the picture never stands still over 3 s, no wait for data over 3 s, playing at the end; the size the engine reports is in the row too (`sizeBefore`, `sizeAfter`), but a decoder can keep its first one |
| `uhd-film` | a film in 4K and 1080p (`mkmedia.sh MEDIA_DIR uhd` makes it from media made before, in seconds) in automatic quality, for 40 s or until the player goes down, and 15 s more | where the device drops 30 % of the 4K pictures: down to 1080p, said in words, with no start-up view, no reopen and no stop over 3 s; a device that keeps up stays at 4K; one whose automatic quality never goes over 1080p isn't judged. On Windows and Linux the engine is told of a 4K screen here, and of one with 1080 lines in every other row, since it takes nothing larger than the screen needs and a VM's can be 1024 x 768 |
| `clearkey-1`, `clearkey-2` | the DASH film under ClearKey, with one key for picture and sound, and with one for each; the keys come from the server's `accept/keys.json` as the row runs and are never printed | the picture moves and a sound track is on; whether the sound's own key opens it is for the engines' own suites |
| `mkv-cues-end` | a Matroska film whose index is at its end, on 6 Mbit/s, sought to 80 % after 5 s; reading straight on would take 39 s | the seek lands within 15 s, and the picture moves after it |
| `ass-heavy` | `ass_heavy.mkv` with the smallest buffer, which is full within the first minute: a minute to settle, three minutes with the signs, half a minute without | at least 90 % of the pictures a second it shows without them, no visible stall, no more than 50 MB gained; a device that can't show the film at 24 a second without them isn't judged |
| `next-ready` | an episode sought to near its end, then "Next"; an extension names the next one's links, from a site that takes 10 s | the picture within 5 s, from links that were asked for before; where the engine can get the episode's start ready too (`mayPreload`), it was told to (`preloaded`), the server had sent some of it by "Next" (`readyMb`), and it didn't send that again (`againMb`) |
| `slow-2src` | a film from an extension that names two sources, the first from a server that gives 60 % of the film's rate (`line=2680`), the second from another one, on the second port, that is quick enough; nobody picks one, and the row waits up to five minutes for the change | the player leaves the first by itself, after three waits (`waitsBefore`) or 30 s of standing (`waitedBeforeMs`) at the earliest, the picture is back within 10 s (`backMs`) at the same place (5 s either way), no wait in the minute after it, and it is said in words |
| `pgs` | the film with picture subtitles, to its end | the track is listed, comes on and stays on; whether it can be read is for the engines' own suites |

- In each of them a reopen, an error or a change of source is a FAIL, but for the change that `slow-2src` is about. A step-down (the emulators' decoders) isn't.
- A cell can also say `not judged:` and what the run lacked. That is no PASS: a platform doesn't switch to an engine on it.
  Where an engine counts no pictures (`renderedFrames`), only the seek rows go by the position, and say so.
- `open-close-10` has a limit for such an engine too: 30 MB over six opens, from the lowest reading after the second to
  fourth to the lowest after the eighth to tenth. Single readings swing by up to 150 MB on Windows with nothing kept.
- An engine behind the port reports only what changes, and shows a seek's target at once. So a seek's resume is the first
  report that says it plays near the target and is not taken back within 0.8 s, in these rows and in all the others.

## The origin's exact headers, its names and its test extension

What the rows through the app's local proxy need from the server (NP-05, Task 21), on its plain and its TLS port alike:

| Address | What it does |
|---|---|
| `/_control/require?header=H&value=V&exact=1` | refuses (403) every request whose header `H` isn't `V` to the letter or comes twice, and every one with a line that is no header, which could hide a second `H`. Without `exact` the value need only be in it. One call per header, and all of them count |
| `/_control/doh?name=N&address=A` | teaches `/dns-query` the name `N`. `A` is an IPv4 address: where the target reaches the Mac, its `QOE_HOST` |
| `/dns-query` | a DNS-over-HTTPS service, in the JSON form (`?name=N&type=A`) and in RFC 8484's (`GET ?dns=` or `POST`). A name it was taught has that address, for 60 s, and an empty answer for IPv6; any other name is NXDOMAIN; what isn't one whole question gets a 400. No outage, slow link or required header holds its answers up |
| `/signed/X` | `X`, logged as `X`; in a row `/r/<tag>/signed/X`, in this order. The folder makes a link of the test extension one with an interceptor, which adds `X-Sky-Signature: signed` to every request |
| `/_fixture/SkyStreamTest.cs3` | SkyStream's own test extension, as the tree has it at that moment. `run.sh` gives the app this address as `CS3_TEST_EXTENSION` |

The rows that use them play through the app's local proxy, wrapped by its gateway as the next player will ask for it.
They run only when named, on every target:
`QOE_ONLY=proxy-headers-hls,proxy-headers-dash,proxy-doh-hls,proxy-interceptor-hls,engine-dns,inline-dns`.
On the simulator and the desktops the server is on the device itself, and the gateway leaves such a source alone. There
the rows call it `qoe.test`, which its own `/dns-query` tells the app.
For `header-cookie-hls` on an iPhone simulator give `--dart-define=QOE_HOST=0.0.0.0`: a playlist that goes through the
proxy for its cookies can't come from 127.0.0.1.

| Row | What it plays | Judged on (`report.py`, `proxy_rule`) |
|---|---|---|
| `proxy-headers-hls` | the live feed for 40 s, from a host that wants an exact `Cookie`, `Referer`, `Origin` and `User-Agent` on everything | it played, never stood still and still played at the end without the start-up view again; no request refused, one User-Agent |
| `proxy-headers-dash` | the DASH ladder with the same headers, and a jump to 80 % | the same, but for the wait after the jump, which has to land |
| `proxy-doh-hls` | the HLS ladder at `qoe.test`, with the app's DNS setting on the server's `/dns-query` | the same as the first, and somebody asked that service |
| `proxy-interceptor-hls` | a link of the test extension, for 60 s, from a host that wants its interceptor's header on everything; then 100 MB of the 4K file as fast as they come. Once more over TLS (`…-tls`) where the target trusts the test CA | the same as the first. The numbers beside it: the engine's processor time for a minute of the film and for a megabyte of the 4K file, which is read once the player has gone, and how fast that came: below 25 Mbit/s the row fails. Windows gives no processor time |
| `engine-dns` | nothing: the test extension reads a page at `qoe.test` with the app's DNS setting on the server's service, off, and on it again | a link, none, and a link, with no restart |
| `inline-dns` | the HLS ladder from a playlist that the app serves itself, as one that an extension wrote, with every address at `qoe.test`: with the app's DNS setting on the server's service, off, and on it again, ten seconds each. The service is the one on the TLS port, since the player goes by an https one only: where nobody trusts the test CA the row is skipped | it plays, doesn't, and plays, and somebody asked that service |

In `/_control/requests` each request has the `host` it named, and one to `/dns-query` has the question as `dns`:
`{"name": "qoe.test", "type": 1}`, where 1 is IPv4 and 28 IPv6. `reset` forgets the headers and the names, never
the log. Choose names that end in `.test`, which no other resolver knows, and teach them before the app first asks:
its resolver keeps "no such name" for 60 s.

## The real torrent

Three rows play WebTorrent's Sintel (Blender Foundation, CC BY 3.0) from its public swarm through the app's
TorrServer. They run only when named, as they need the internet. Each reports the first frame and when the peer
line showed before it, the buffer settings the server's start wrote (`torrent`, from the QoE log) and what
TorrServer reads back (`readBack`, `cacheCapacity`), the peers at the first frame and a minute later, stalls, three
seeks, memory and the leave.

| Row | What it plays | Expected |
|---|---|---|
| `torrent-sintel` | Sintel under a 1080p label | `applied`: 256 MB, 75 % read-ahead (`unchanged` on a test identity whose TorrServer already holds them) |
| `torrent-sintel-again` | the same again: TorrServer kept the settings | `unchanged`, nothing written |
| `torrent-sintel-720p` | under a 720p label | `applied`: 128 MB, 75 % |

```bash
QOE_MIRROR=/path/to/a/scratch/mirror bash tool/qoe/run.sh macos my-torrent-run torrent-sintel,torrent-sintel-again,torrent-sintel-720p
```

## The real-life triggers

The `trigger-<name>` rows run only when named. Each plays the HLS ladder while the scenario server does something to
the device (`/_control/trigger`): adb on the emulators, `xcrun simctl` on the iOS simulator, `prlctl` on the VMs,
whichever backend `run.sh` gives it. A target that can't do a trigger reports the row skipped. `tool/qoe/triggers.md`
has each trigger's steps, preconditions and expected result.

- While the app is away the row waits on real time and never pumps: an app that is away draws no frames. It goes on
  only once the server's trigger log has the trigger's `return` step and the app draws again; otherwise it prints its
  line with `failed` and fails with what the device said.
- Each line carries `trigger`, `steps` (each step's name and time from the cut), `pausedAfterMs`, `movingAgainMs`,
  `spotOffMs`, `picturesAway`, `eventsAfterCut`, what recovery did, and where the device lists them
  the app's `pid` before and after and whether it was in picture-in-picture (`pinned`). A line
  also says where a player that stayed paused ended against where it stood at the return (`endOffMs`), how long the row
  watched after the return (`afterReturnMs`) and, for a row that plays after the return itself (`trigger-doze-standin`),
  when it played (`playedAfterCutMs`). `spotOffMs` is where playback moved from after the return; the first report of a
  source opened again may say 0, which is no place, so the spot is where it landed.
- A return by itself reopens nothing, on any target and with any engine: `report.py` calls a reopen after it a FAIL. Only
  where the connection may have died meanwhile (`trigger-vm-pause`, `trigger-doze-standin` and the outages below) is one
  no fault.
- `trigger-airplane`, `-handover`, `-vm-unplug`, `-vm-blackhole`, `-vm-pause-drop` and `-pip-drop` are outages as
  well: their lines carry the outage rows' fields and are judged as those are. For `-vm-pause-drop`, `-pip-drop` and
  `-doze-standin` the server drops the source itself, and the outage counts from its `drop` step.
- `trigger-minimize` minimizes the window itself (desktop only). `trigger-frozen`, two minutes away and back through
  Recents, runs last, and watches 100 s after the return: a starved video or a silent stream there fails it.

```bash
bash tool/qoe/run.sh android my-triggers trigger-home,trigger-screen,trigger-call,trigger-frozen
```

## The real-world smoke

`smoke` runs only when named. It plays Mux's and Apple's public HLS streams, then the day's sources: each one opened,
sought (+10, +60, −30 s; for a live one 30 s back and LIVE), switched to another audio track when the engine lists two,
and played for two minutes. Each prints one `smoke-<id>` line with the link's host alone, and a `verdict`: `played`,
or `failed:` and the first line of what went wrong, every address in it cut to its host. A failing source never fails
the row. A SkyStream or Stremio recipe whose undo could not take back all it installed prints one more line,
`QOE-UNDO smoke-<id>: not all it installed was taken back (<ErrorType>)`, the error named by its type alone: that
source's undo failed, and what it left stays on the test identity until that is cleared, at the next invocation (on a
VM, at the round's end). The source's `verdict` stands, and no tool reads the line as a row.

The day's sources are a JSON list in the git-ignored `build/qoe/smoke.json` (or `$QOE_SMOKE_FILE`), which the scenario
server serves at `/_control/smoke`; nothing about them is committed or compiled in. `tool/qoe/smoke.example.json`
shows every kind: a link with its headers, a CloudStream extension and a SkyStream plugin (a repository, a plugin and
a search), and a Stremio add-on (a manifest and an IMDb id). Its first two entries are the optional public streams
(Apple's fMP4 twin and Unified Streaming's live demo), and the next two the local sources below; the rest stand for
the day's picks. A recipe runs on the extension runtime as a viewer's play does (plan 2I): it installs through its
system's catalog what the device lacks, waits for the runtime to serve it, searches and loads through the runtime's
own provider, asks the player's registry for the links, and removes what it installed again. It plays the first of
its search's first four results that has links: pick a query that puts a video first. A sound-only result (an
archive's radio show, say) never shows a picture, so it reads as failed. The torrent stays the `torrent-sintel` rows.

Two kinds can be `local`, served by the suite's own process, with nothing of anyone else's. A `skystream` source whose
`repository` is `local` is SkyStream's own template (`integration_test/support/template_repository.dart`), searched
for `example`; a `stremio` source whose `manifest` is `local` is the synthetic add-on's film
(`integration_test/support/synthetic_extensions.dart`). Neither needs another field, and both play the scenario
server's `hls/master.m3u8`. A link or a CloudStream source that says `local` is skipped with why: CloudStream's test
plugin plays nothing, so its play is the core loop's device case.

```bash
cp tool/qoe/smoke.example.json build/qoe/smoke.json   # then put the day's sources in it
QOE_MIRROR=/path/to/a/scratch/mirror bash tool/qoe/run.sh macos my-smoke smoke
```

## Tests

```bash
python3 -B -m unittest discover -s tool/qoe                     # report.py, server.py and its triggers, mkaccept.sh, the runners and the VM rounds, on stand-ins
flutter test test/integration_support/                          # the suite's measures, its server calls, the smoke's sources
```

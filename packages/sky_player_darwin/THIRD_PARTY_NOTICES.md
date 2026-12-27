# Third-party notices

`sky_player_darwin` plays with two libraries: AetherEngine, and mpv's library in
`SkyMpv.xcframework`. This file says what is inside them, in which version, under
which licence, and where the source code is. The licence texts are in
[`LICENSE`](LICENSE), under the names used here.

## AetherEngine

Swift Package Manager fetches it, in the version that
[`Package.swift`](darwin/sky_player_darwin/Package.swift) names. Nothing in it is
changed here. The engine and libdovi are linked into the app. The others are
frameworks beside it, whose names begin with `AetherLib`, so that anybody can put
in one of their own.

| Part | Version | Source | Licence |
| --- | --- | --- | --- |
| AetherEngine | 7.85.0 | https://github.com/superuser404notfound/AetherEngine/tree/7.85.0 | LGPL-3.0, with an exception for app stores |
| Anime4K, in it | `7684e9586f8dcc738af08a1cdceb024cc184f426` | https://github.com/bloc97/Anime4K | MIT |
| Film grain after dav1d, in it | dav1d 1.5.4 | https://code.videolan.org/videolan/dav1d | BSD-2-Clause |
| FFmpeg | 9.1, as FFmpegBuild 4.2.2 changes it | https://github.com/superuser404notfound/FFmpegBuild/tree/4.2.2 | LGPL-2.1-or-later |
| dav1d, zimg, libzvbi | as in FFmpegBuild 4.2.2 | the same | BSD-2-Clause, WTFPL, LGPL-2.0-or-later (`ure.c` MIT) |
| libdovi | as in LibDovi 2.2.0 | https://github.com/superuser404notfound/LibDovi/tree/2.2.0 | MIT |

SMBClient and LibTrueHD, which AetherEngine can use too, are not in the app.

## SkyMpv.xcframework

One file with everything in it, built by
[`tool/libmpv/build.sh`](tool/libmpv/build.sh). mpv and FFmpeg are built with their
parts under GPL-2.0-or-later, and OpenSSL is under Apache-2.0, which goes together
with version 3 of the GPL but not with version 2. Twelve of the changes in FFmpeg are
under version 3 alone. So the file as a whole is **GPL-3.0-only**.

| Part | Version | Commit, or whose build | Source | Licence |
| --- | --- | --- | --- | --- |
| mpv | 0.41.0, changed (see below) | `41f6a645068483470267271e1d09966ca3b9f413` | https://github.com/mpv-player/mpv | GPL-2.0-or-later |
| FFmpeg | 8.1.4, changed (see below) | `b591b1fc0f69af869a2462963b96ef8aeeb456b6` | https://github.com/FFmpeg/FFmpeg | GPL-3.0-or-later as it is configured, GPL-3.0-only with the changes |
| libass | 0.17.5 in development, changed by mpv-build | `5eeb94544c02`, built by mpv-build | https://github.com/edde746/mpv-build | ISC |
| libplacebo, with fast_float and glad in it | 7.351.0 | mpvkit/libplacebo-build 7.351.0-2512 | https://code.videolan.org/videolan/libplacebo | LGPL-2.1-or-later; MIT |
| dav1d | 1.5.3 | edde746/libdav1d-build 1.5.3-neon | https://code.videolan.org/videolan/dav1d | BSD-2-Clause |
| libdovi | 3.3.2 | mpvkit/libdovi-build 3.3.2 | https://github.com/quietvoid/dovi_tool | MIT |
| OpenSSL | 3.3.5 | mpvkit/openssl-build 3.3.5 | https://github.com/openssl/openssl | Apache-2.0 |
| FreeType, FriBidi, HarfBuzz, libunibreak | as in libass-build 0.17.4 | mpvkit/libass-build 0.17.4 | https://github.com/mpvkit/libass-build/tree/0.17.4 | FTL; LGPL-2.1-or-later; MIT in its old wording; Zlib |
| Little CMS | 2.17 | mpvkit/lcms2-build 2.17.0 | https://github.com/mm2/Little-CMS | MIT |
| uchardet | 0.0.8 | mpvkit/libuchardet-build 0.0.8-xcode | https://gitlab.freedesktop.org/uchardet/uchardet | LGPL-2.1-or-later (or MPL-1.1, GPL-2.0-or-later) |
| uavs3d | 1.2.1 | mpvkit/libuavs3d-build 1.2.1-xcode | https://github.com/uavs3/uavs3d | BSD-3-Clause |

### What is changed

- **mpv:** the changes of https://github.com/edde746/mpv-build (GPL-3.0, as its
  README says of the whole repository) at
  `a788e5899c3ca14189d3dadbc3377becc0d0b590`, in its files `series.common` and
  `series.apple`, all but 0241. The picture output for AVFoundation is one of them.
  And seven of ours (LGPL-2.1-or-later), in
  [`tool/libmpv/patches`](tool/libmpv/patches): `mpv-sound-session.patch` leaves
  the app's sound to the app, `mpv-empty-packet-pool.patch` (from mpv 0.42.0) lets
  go of a film's data at its end, `mpv-dolby-vision-base-layer.patch` shows Dolby
  Vision that is decoded in software in the right brightness,
  `mpv-late-change.patch` tells every change of a property,
  `mpv-no-fstatfs-on-ios.patch` asks nothing about an iPhone's disk,
  `mpv-sub-room.patch` keeps subtitles clear of what covers a side of the picture,
  and `mpv-first-line.patch` knows a playlist by its first line.
- **FFmpeg:** the twelve changes of the build program
  https://github.com/edde746/MPVKit (**GPL-3.0-only**, as each of them says) at
  `b9e88e80657ec20ced3993c490d9e08b858d9bff`, in its folder
  `Sources/BuildScripts/patch/FFmpeg`. And 30 more (LGPL-2.1-or-later), in
  `tool/libmpv/patches` too. `ffmpeg-authorization-redirect.patch` keeps
  `Authorization` from another server that a redirect leads to, and from the parts
  that a playlist from there names. `ffmpeg-system-trust.patch` lets the system
  decide whether a server's certificate is good. `ffmpeg-hls-first-line.patch`
  takes a playlist with a byte order mark or empty lines before it,
  `ffmpeg-hls-late-key.patch` one whose later parts alone are encrypted, and
  `ffmpeg-hls-lost-part.patch` reads on where a playlist changes meanwhile.
  `ffmpeg-01-readers-of-9.1.patch` brings the readers for HLS and DASH of FFmpeg
  n9.1, and five later changes of FFmpeg's own to them. 02 to 06, which
  `packages/sky_player_mpv` has as well, make them better at live DASH, at
  another quality or sound, at subtitles in parts, and at an end that is asked
  for. 07 to 12, 14 and 15 are later commits of FFmpeg's own, each with its
  author and its number. 13 is ours, a seek in a DASH film that is one file for
  each track, and so are 16, a whole part behind a byte range, 17, a track that
  ends before its film, 18, the new subtitles of a live channel, 19, subtitles
  that are not there, 20, a segment that is refused, empty or can't be read, 21,
  subtitles in which nobody speaks, 22, a seek in a file that is refused, 23, the
  subtitles of a film whose times begin later, 24, two films opened at once, and
  25, a jump in a film whose times begin later.
- **The build program:** `recipe.patch` there. It changes no library.

### To build it again

    bash tool/libmpv/build.sh WORK_DIR

It fetches the exact sources and libraries by their hashes (`inputs.tsv`), builds
them for iPhone, simulator and Mac, and puts the framework in its place.
`BUILD-INFO.txt` says what the one in this repository was built with, and
`SHA256SUMS` what is in it.

## Code taken over

Nothing is copied from another player. Two ideas come from Plezy
(https://github.com/edde746/plezy, GPL-3.0): how a picture layer leaves the screen
on macOS 27, and how a picture-in-picture window follows mpv's clock.

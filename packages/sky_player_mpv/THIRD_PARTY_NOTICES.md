# Third-party notices

`sky_player_mpv` plays through mpv's library, libmpv. It carries one that is
built here, with other libraries inside: `libmpv.so.2` for Linux and
`libmpv-2.dll` for Windows. This file says what is inside, in which version,
under which licence, and where the source code is. The licence texts are in
`LICENSE`, under the names used here. On Apple's systems the app plays with
`sky_player_darwin`, which has a libmpv of its own and notices of its own.

mpv is built with its parts under GPL-2.0-or-later. Beside it there are parts
under Apache-2.0: OpenSSL on Linux; shaderc, glslang, SPIRV-Tools and
SPIRV-Cross on Windows. Apache-2.0 goes together with version 3 of the GPL but
not with version 2. So each of the two files as a whole is
**GPL-3.0-or-later**.

## What is inside

| Part | In | Version | Commit | Source | Licence |
| --- | --- | --- | --- | --- | --- |
| mpv | both | 0.42.0, changed (see below) | `b0841e8c4d156b8403dc1876c4cbd9011eb583f3` | https://github.com/mpv-player/mpv | GPL-2.0-or-later |
| FFmpeg | both | 9.1, changed (see below) | `74e4393595cf2b5857f0da925c4e0dd74ea306e5` | https://github.com/FFmpeg/FFmpeg | LGPL-2.1-or-later, and GPL-2.0-or-later for a few files in assembler |
| libass | both | 0.17.5 | `4a05d8127f525943ebf45fdc6497c9e665947f0d` | https://github.com/libass/libass | ISC |
| libplacebo | both | 7.387.0 | `275f7dea27924cdd34ab2e6c20e448b6bc4fab65` | https://code.videolan.org/videolan/libplacebo | LGPL-2.1-or-later |
| glad | both | as in libplacebo | `73db193f853e2ee079bf3ca8a64aa2eaf6459043` | https://github.com/Dav1dde/glad | MIT, Apache-2.0 |
| fast_float | both | as in libplacebo | `97b54ca9e75f5303507699d27c6b4f4efe4641a1` | https://github.com/fastfloat/fast_float | MIT (or Apache-2.0, BSL-1.0) |
| dav1d | both | 1.5.5 | `6c7bee685677fd997a431302be4fea8ea4017606` | https://code.videolan.org/videolan/dav1d | BSD-2-Clause |
| curl | both | 8.24.0, changed (see below) | `e84766b621302deca6061aa5687a24e73bfaabbe` | https://github.com/curl/curl | curl |
| nghttp2 | both | 1.71.0 | `80dcb8140af050fac91a7e6af4fc6dd013404bd1` | https://github.com/nghttp2/nghttp2 | MIT; so is sfparse in it |
| libxml2 | both | 2.15.4 | `96498992efa48d52b0e8b83058bd88dbdaf153c1` | https://github.com/GNOME/libxml2 | MIT |
| uchardet | both | 0.0.8 | `ae6302a016088ad07177f86d417b20010053632b` | https://gitlab.freedesktop.org/uchardet/uchardet | LGPL-2.1-or-later (or MPL-1.1, GPL-2.0-or-later) |
| nv-codec-headers | both | 13.1.15.0 | `0a6fba9a2820628b8103464f4c8753ee05838baa` | https://github.com/FFmpeg/nv-codec-headers | MIT |
| OpenSSL | Linux | 4.1.1 | `e6d19b7ea82019f3b12f1dc6c291e4d7bda36e39` | https://github.com/openssl/openssl | Apache-2.0 |
| Wayland | Linux | 1.23.1 | `a9fec8dd65977c57f4039ced34327204d9b9d779` | https://gitlab.freedesktop.org/wayland/wayland | MIT |
| wayland-protocols | Linux | 1.50 | `3eab2dccf4bfdd85c16d312a6c8c8fbc2a6e73a8` | https://gitlab.freedesktop.org/wayland/wayland-protocols | MIT |
| zlib | Windows | 1.3.2 | `da607da739fa6047df13e66a2af6b8bec7c2a498` | https://github.com/madler/zlib | Zlib |
| libiconv | Windows | 1.19.1 | `libiconv-1.19.1.tar.gz` | https://ftp.gnu.org/pub/gnu/libiconv/ | LGPL-2.1-or-later |
| FreeType | Windows | 2.14.3 | `0a0221a1347e2f1e07c395263540026e9a0aa7c7` | https://gitlab.freedesktop.org/freetype/freetype | FTL (or GPL-2.0-only) |
| FriBidi | Windows | 1.0.16 | `68162babff4f39c4e2dc164a5e825af93bda9983` | https://github.com/fribidi/fribidi | LGPL-2.1-or-later |
| HarfBuzz | Windows | 14.2.0 | `b0ffab42d473eb380ad0fcf42730e0f1868cbc97` | https://github.com/harfbuzz/harfbuzz | MIT, in its old wording |
| shaderc | Windows | 2026.5 | `a990be083b48bd2357fe0c2db553ca92ac125494` | https://github.com/google/shaderc | Apache-2.0 |
| glslang | Windows | as shaderc names it | `d1af4663be4afac702c852479b233a93272165b9` | https://github.com/KhronosGroup/glslang | BSD-3-Clause, BSD-2-Clause, MIT, Apache-2.0, GPL-3.0-or-later with Bison's exception |
| SPIRV-Headers | Windows | as shaderc names it | `fb1379425b16e58dcbdda7be0f8604a7f5cdce78` | https://github.com/KhronosGroup/SPIRV-Headers | MIT |
| SPIRV-Tools | Windows | as shaderc names it | `bae21b0eccf2959ae63addd37723403a30eb1070` | https://github.com/KhronosGroup/SPIRV-Tools | Apache-2.0 |
| SPIRV-Cross | Windows | Vulkan SDK 1.4.370.0 | `9386697ee5848b5244ebd39009568822a9d915bb` | https://github.com/KhronosGroup/SPIRV-Cross | Apache-2.0 (or MIT) |
| C++/WinRT | Windows | 2.0.250303.1 | `69c78cfc7920367c4ce9cc024cf8c5b8d217fb1b` | https://github.com/microsoft/cppwinrt | MIT |
| mingw-w64 runtime, winpthreads | Windows | as in llvm-mingw 20261215 | | https://github.com/mstorsjo/llvm-mingw | several free ones |
| LLVM: compiler-rt, libc++, libc++abi, libunwind | Windows | as in llvm-mingw 20261215 | | https://github.com/mstorsjo/llvm-mingw | Apache-2.0 with LLVM's exception |

Of nv-codec-headers there are only declarations, on Linux only on x86_64. On
Linux, Wayland is only linked against: what is inside is code from its headers
and code its scanner writes. X11, Wayland, EGL, VA-API, ALSA, PulseAudio,
fontconfig, FreeType, HarfBuzz, FriBidi, zlib and the C and C++ libraries are the
system's there. On Windows only what belongs to Windows 10 itself is not inside.

## What we changed

Three parts are changed for this app, from 2026-12-22 to 2026-12-28 and the same for
both systems; the others are not. The patches are in `tool/patches/`, each under the
licence of the file it changes. We wrote them, but for those that name a commit of
FFmpeg's: these are FFmpeg's own, made after 9.1, by Kacper Michajłow.

| Patch | Changed file | Its licence | What is different |
| --- | --- | --- | --- |
| `curl-cookie-redirect.patch` | curl's `lib/http.c` | curl | A `Cookie` header that the app gives also goes along when the server redirects a request to another host. `Authorization` still does not. |
| `ffmpeg-dash-interrupt.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | Reading a DASH stream returns an error when it is interrupted. It returned 0 without a packet, which could hang a player for good. |
| `ffmpeg-hls-picture.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | An HLS stream whose parts begin with a picture plays: what follows the picture is read as MPEG-TS. FFmpeg took the first part for a picture, and the film was over at once. |
| `ffmpeg-dash-live-start.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A live DASH stream begins three parts before its end, or further back when its manifest says so, with picture and sound at the same time, and does so again when it fell too far behind. It began with the oldest part, or, counted from the clock, with one that wasn't there yet, and then never played. A part that is late is waited for, and one that never comes is left out. |
| `ffmpeg-unwanted-qualities.patch` | FFmpeg's `libavformat/dashdec.c` and `libavformat/hls.c` | LGPL-2.1-or-later | HLS and DASH stop loading the qualities nobody has chosen as soon as the player has chosen one. They went on beside the film, to the end of their part, and in DASH every seek asked for all of them again. A film also begins at the place that was asked for when the quality changes with the seek; it began at the next key frame, up to a part later. |
| `ffmpeg-hls-subtitles.patch` | FFmpeg's `libavformat/hls.c` and `libavformat/webvttdec.c` | LGPL-2.1-or-later | The lines of an HLS stream's own subtitles come when they are due: FFmpeg left out the clock that each part of them names. A jump no longer loses them where the first line of a film comes late, and a passage without a line no longer holds the film up. |
| `ffmpeg-dash-seek-after-end.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A DASH film that has been read to its end goes on after a jump back. It lost its sound there, or was over. FFmpeg's `48472ef18bfc9c165c83154069c902504fb92907`. |
| `ffmpeg-hls-next-segment.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | An HLS stream that is left while its next part opens no longer ends the app. FFmpeg's `d7c5c6b82d3f5e991fbd6de82be712a366cd95e9`. |
| `ffmpeg-hls-kept-connection.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | Nor does one whose next part comes over another protocol. FFmpeg's `208ed9d0d448389a8c0a43cb0fa590888b1c4740`. |
| `ffmpeg-hls-empty-playlist.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | Nor does one with a list for the sound that has no part in it. FFmpeg's `14633073af786b2aebf091ff8b078c0039e6464b`. |
| `ffmpeg-hls-key-address.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | Memory is no longer freed twice when the address of a key makes no sense. FFmpeg's `43e82f6e35bafd5cd5da9cf47ee98358d6437019`. |
| `ffmpeg-dash-switched-on.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A sound that is switched on in a DASH film with one file for each track begins where the film is, not at its beginning. FFmpeg's `86fa0d1a6c863fc1d7162ef15879c37a50deda15`, with our name for one function. |
| `ffmpeg-dash-one-file-seek.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A jump in such a film loads what is there, not all that lies before it. |
| `ffmpeg-dash-track-ends.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A DASH film goes on where its subtitles end before it does, and plays where they are not there at all. It stopped there, or did not open. The end of a live stream is no longer an error. |
| `ffmpeg-dash-live-subtitles.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | The subtitles of a live DASH stream go on with each new manifest. They stopped after the first one's. |
| `ffmpeg-dash-absent-subtitles.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | Parts of a DASH film's subtitles that the server does not have hold nothing up: each is asked for when the film gets there. Up to a hundred were asked for in a row. |
| `ffmpeg-dash-refused-segment.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | One empty part of its subtitles, or a page in its place, costs a DASH stream no more than that part, and a language that was refused once can be chosen again. A picture that breaks off for good is still an error, but it is asked for no more, and a jump to such a place goes on with the sound. |
| `ffmpeg-http-refused-seek.patch` | FFmpeg's `libavformat/http.c` | LGPL-2.1-or-later | A file keeps its length when the server refuses a jump in it. It got the length of the refusal, and every later jump ended there. |
| `ffmpeg-dash-silent-subtitles.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | Parts of a DASH film's subtitles in which nobody speaks do not hold the picture up. All of them in a row were asked for first. |
| `ffmpeg-hls-first-line.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | A playlist plays though a byte order mark or empty lines stand before its first line. It was taken for none. |
| `ffmpeg-hls-list.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | The player learns what an HLS playlist says of itself: which one it is, its first part, its length, whether it is complete or drops its first parts, and when the last one is read. So a channel shows as live with its next part, and a film whose playlist lacks its last line soon has its length. |
| `ffmpeg-hls-side-by-side.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | The playlists of all qualities, sounds and subtitles are fetched side by side, six at a time. One after the other they held a film up for seconds. Whoever a server refuses among so many is asked for once more, alone. |
| `ffmpeg-hls-refused-first.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | A film has its length, and can be sought in, though the server refuses the playlist of its first quality. |
| `ffmpeg-dash-xml-cleanup.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | The XML library stays as it is behind a DASH list. FFmpeg took it down for the whole process, and a second list read at that moment ended the app. |
| `ffmpeg-dash-time-offset.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | The subtitles of a DASH film whose tracks are one file each go on, though the times in that file begin later. They ended at the first silence, or at the first part that was missing. |
| `ffmpeg-dash-early.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | The player learns whether the next part of a live DASH stream is there by its manifest or only by the clock. `mpv-waiting.patch` needs it. |
| `ffmpeg-two-servers.patch` | FFmpeg's `libavformat/avio_internal.h`, `libavformat/aviobuf.c`, `libavformat/dashdec.c`, `libavformat/hls.c`, `libavformat/url.c` and `libavformat/url.h` | LGPL-2.1-or-later | A film whose qualities are on two servers opens though one of them is gone or silent, and a quality whose first parts are refused is left out. The player learns which server a track is on. The first file that failed ended the open. `mpv-two-servers.patch` needs it. |
| `ffmpeg-hls-late-key.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | A playlist may have a key of the kind SAMPLE-AES that only later parts are for, as behind a trailer or an advertisement. It ended the app. |
| `ffmpeg-hls-lost-part.patch` | FFmpeg's `libavformat/hls.c` | LGPL-2.1-or-later | A channel reads on where its playlist has changed under the reader and lacks the part that was being read, as behind a jump that failed. FFmpeg read memory that wasn't the playlist's. |
| `ffmpeg-dash-offset-seek.patch` | FFmpeg's `libavformat/dashdec.c` | LGPL-2.1-or-later | A DASH film that was a piece of something longer goes where it is sent to. Its times begin later, and each jump went beyond its place by as much. |
| `mpv-wayland-queue.patch` | mpv's `video/out/wayland_common.c` | LGPL-2.1-or-later | Two event queues have no names any more. The names only served libwayland's own messages, and to give them takes libwayland 1.23, which Ubuntu 22.04 and 24.04 lack. |
| `mpv-revocation.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | On Windows a connection goes on when nobody answers whether its certificate was revoked. It failed then. A revoked one is still refused. |
| `mpv-patience.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | With `--curl-patience` a request that lost its server is sent again, for the bytes that are missing, until the server is back. With `--curl-silence-timeout` a server that says nothing for that long counts as lost. Both are off unless they are set. |
| `mpv-ffmpeg-log.patch` | mpv's `common/av_log.c` | LGPL-2.1-or-later | When a second mpv starts in the app, FFmpeg's messages go to that one. The first one kept them, and the second never heard why a film failed. |
| `mpv-gl-fences.patch` | mpv's `video/out/gpu_next/context.c` | LGPL-2.1-or-later | With OpenGL a film no longer leaves a fence behind for every frame. They were only freed with the window, and in some virtual machines each is an open file, so the app had none left after a minute. |
| `mpv-late-change.patch` | mpv's `player/client.c` | LGPL-2.1-or-later | A property that changes in the moment its last change is told is told again. That second change was lost, and the app now and then kept the size the window had before. |
| `mpv-x11-enter.patch` | mpv's `video/out/x11_common.c` | LGPL-2.1-or-later | On X11 mpv knows where the pointer is as soon as it comes into the window. In a new window under a pointer that rests, it went on with the place of the window before, and a click landed there. |
| `mpv-stale-vsync.patch` | mpv's `video/out/vo.c` | LGPL-2.1-or-later | A film that has stood for lack of data goes on with its picture at once. The time the last frame before was shown at counted as new, and for almost a second the picture stood while the sound went on. |
| `mpv-new-output.patch` | mpv's `player/audio.c` | LGPL-2.1-or-later | A film goes on where its sound changes to another rate or number of channels and its clock begins anew, as at an advertisement. It stood still there for good: the new output was started with nothing in it and never said that it had run dry. |
| `mpv-controls-seek.patch` | mpv's `osdep/win32/smtc.cpp` | LGPL-2.1-or-later | The media controls of Windows offer a jump only where the film can do one, or where the app says so in `user-data/media-controls/can-seek`. A film that is over counts as stopped, where the app says so in `user-data/media-controls/is-over`. |
| `mpv-last-address.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | The address a redirect led to, and the type of an answer, are read on the thread they belong to. Now and then they were missing, and a redirected playlist looked for its parts on the wrong server. |
| `mpv-side-by-side.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | FFmpeg can ask for several playlists before the first answer is there. `ffmpeg-hls-side-by-side.patch` needs it. |
| `mpv-hls-list.patch` | mpv's `demux/demux.c`, `demux/demux.h` and `demux/demux_lavf.c` | LGPL-2.1-or-later | What an HLS playlist says of itself (`ffmpeg-hls-list.patch`) reaches the player at once. It came when playback was where the playlist had been fetched, a whole buffer later. |
| `mpv-margin-right.patch` | mpv's `sub/osd.h`, `sub/osd.c`, `sub/ass_mp.c` and `DOCS/man/options.rst` | LGPL-2.1-or-later | `sub-margin-right`: lines keep clear of a panel at the right without losing as much at the left. |
| `mpv-refresh-place.patch` | mpv's `demux/demux.c`, `demux/demux.h`, `demux/demux_lavf.c`, `demux/demux_mkv.c`, `player/playloop.c` and `player/sub.c` | LGPL-2.1-or-later | Another sound or subtitle of the same file is read from the film's place on. mpv went back to the key picture before it, and the film stood for as long as that took to come again. |
| `mpv-refusal.patch` | mpv's `stream/stream_curl.c`, `stream/stream_curl.h` and `player/command.c` | LGPL-2.1-or-later | With `--curl-patience` a server that refuses a film with 403 is asked again for up to a minute and longer, and one that refuses a part of it is asked twice more. The command `curl-ask` has mpv ask at once, ask on new connections, or wait. A film was lost at the first refusal. |
| `mpv-ahead.patch` | mpv's `common/av_log.c`, `common/av_log.h`, `common/global.h`, `demux/demux.c`, `options/m_config_frontend.c`, `options/m_config_frontend.h`, `options/options.c`, `options/options.h`, `player/command.c`, `player/core.h`, `player/loadfile.c`, `player/main.c`, `player/playloop.c`, `stream/stream_curl.c` and `stream/stream_curl.h` | LGPL-2.1-or-later | The command `prefetch` opens the next film while one plays, with options, connections and a name in the log of its own, and the file option `open-ahead` goes on with it. mpv's own `prefetch-playlist` waits for the end of the film that plays, and sends the next one's server its headers. |
| `mpv-silence.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | After a third of `--curl-silence-timeout` without a byte, the same is asked for once more beside the request, on a connection of its own. Only if that is answered first is the request sent again, so a server that is slow or sends in bursts loses nothing. mpv would wait for all of that time and some seconds more, and for ever while a file is being opened. |
| `mpv-busy.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | With `--curl-patience` a segment of a film is given up only if its server has time for another one: before that, a byte of the last one that came is asked for. An outage that is over costs nothing then. The segment behind one that was given up gets more time, once. Not for live streams and subtitles |
| `mpv-waiting.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | With `--curl-patience` the machine that a server sends a request on to is no longer waited for when it is down, but the server itself is asked again. A part that a live DASH manifest names is asked for again. A server that says for how long it is busy is left alone for that long. |
| `mpv-parts.patch` | mpv's `player/command.c`, `stream/stream_curl.c` and `stream/stream_curl.h` | LGPL-2.1-or-later | `curl-ask part` finds out whether a server sends parts of a file though it does not say so. The film can be sought in then. |
| `mpv-line-rate.patch` | mpv's `player/command.c`, `stream/stream_curl.c` and `stream/stream_curl.h` | LGPL-2.1-or-later | `demuxer-cache-state` tells how fast the line is while something comes, and not only how much came in a second. |
| `mpv-two-servers.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | FFmpeg learns why a part cannot be had, and can say how long to wait for it. `ffmpeg-two-servers.patch` needs it. |
| `mpv-first-line.patch` | mpv's `demux/demux_lavf.c` | LGPL-2.1-or-later | A playlist from the network is known by its first line, whatever its address and its type say. It was asked for a second time, and a link that works only once was used up by that. |
| `mpv-late-clock.patch` | mpv's `demux/demux_mkv.c` | LGPL-2.1-or-later | A Matroska file whose times begin an hour late is no longer an hour too long. |
| `mpv-first-quality.patch` | mpv's `options/options.c`, `options/options.h` and `player/loadfile.c` | LGPL-2.1-or-later | `vid-max-height` and `vid-enough`: a film begins in the largest quality that the viewer allows and a screen has a use for. |
| `mpv-first-picture.patch` | mpv's `video/out/vo.c`, `video/out/vo.h` and `video/out/w32_common.c` | LGPL-2.1-or-later | On Windows the player's window shows with its first picture. It was black until then. |
| `mpv-sub-room.patch` | mpv's `DOCS/man/options.rst`, `options/options.c`, `options/options.h`, `sub/osd.c`, `sub/osd.h`, `sub/sd_ass.c` and `sub/sd_lavc.c` | LGPL-2.1-or-later | `sub-room-left` and `sub-room-right`: subtitles that are pictures, and the lines of an ASS file, are laid beside a panel. They went on below it. |
| `mpv-reads-on.patch` | mpv's `common/av_log.c`, `common/av_log.h`, `demux/demux.c`, `stream/stream.c`, `stream/stream.h` and `stream/stream_curl.c` | LGPL-2.1-or-later | A jump just beyond what is loaded waits for it on the connection there is, if that is quicker than a new one. A server that is slow to answer was asked anew for each. |
| `mpv-change-ahead.patch` | mpv's `demux/demux.c`, `demux/demux.h`, `filters/f_decoder_wrapper.c`, `filters/f_decoder_wrapper.h`, `filters/f_demux_in.c`, `filters/f_demux_in.h`, `options/options.c`, `options/options.h`, `player/command.c` and `player/loadfile.c` | LGPL-2.1-or-later | `track-change-ahead`: another quality comes without a stop. The old one plays until the new one is there. |
| `mpv-still-reads.patch` | mpv's `demux/demux.c`, `demux/demux.h` and `demux/demux_mkv.c` | LGPL-2.1-or-later | How fast the line is stays known while a Matroska file without an index is read through to a place. It looked like a dead server. |
| `mpv-one-connection.patch` | mpv's `stream/stream_curl.c` | LGPL-2.1-or-later | A server that takes one connection refuses what is asked for beside a silent request. That request ends now, and the rest is asked for again. The film stood until curl gave the silent one up. |

FFmpeg also has five later commits of its own, which live DASH streams need.
They come before our patches, in this order:

1. `8b46bd648737d9fcd6abd7f866bb2677e78af8d1`
2. `b9fada3b794978e287fec371c1db235081fefba5`
3. `44178a53618ee33c2931b54b870ebc4e444efd6a`
4. `0e164cf74ada548b7e3b3359dcffe2024a989edf`
5. `3b795725efe7af9f6be3cb19adf2219ea22dfe6f`

It calls itself `n9.1-dashfix`. With their changes the sources are these git
trees: curl `31f07e3899505c2ec4e6d58d182f73d6e6ac8ee6`, FFmpeg
`5b14cec5f1419486d33b3f494840d0c738b1b8a5`, mpv
`ec9c47a2ff45fe1506ddf472575f515f803a5518`.

## What only the builds use

Nothing of these is inside:

| Part | For | Version | Commit | Source | Used for |
| --- | --- | --- | --- | --- | --- |
| Meson | both | 1.13.0 | `meson-1.13.0-py3-none-any.whl` | https://pypi.org/project/meson/ | builds most parts |
| Jinja | both | as in libplacebo | `15206881c006c79667fe5154fe80c01c65410679` | https://github.com/pallets/jinja | runs while libplacebo is built |
| MarkupSafe | both | as in libplacebo | `297fc8e356e6836a62087949245d09a28e9f1b13` | https://github.com/pallets/markupsafe | runs while libplacebo is built |
| Vulkan-Headers | both | as in libplacebo | `74d8a6cb930c68ef617b202c3ff3c59d919e086b` | https://github.com/KhronosGroup/Vulkan-Headers | read while libplacebo is built; Vulkan is off |
| libdrm | Linux | 2.4.134 | `e984d448b8b17aab853369e6c203e53719f46de1` | https://gitlab.freedesktop.org/mesa/drm | its headers, while mpv is compiled |
| winmd | Windows | as C++/WinRT names it | `0f1eae3bfa63fa2ba3c2912cbfe72a01db94cc5a` | https://github.com/microsoft/winmd | C++/WinRT is compiled with it |
| Windows' own description of its interfaces | Windows | as in windows-rs, tag 73 | `Windows.winmd` | https://github.com/microsoft/windows-rs | C++/WinRT writes its headers from it |
| llvm-mingw | Windows | 20261215, UCRT | | https://github.com/mstorsjo/llvm-mingw | the compiler; its runtime is inside, see above |

## Building them again

`tool/build_libmpv_linux.sh` builds `libmpv.so.2`, in Ubuntu 22.04.
`tool/build_libmpv_windows.sh` builds `libmpv-2.dll`, on Linux or on a Mac. They
fetch exactly these commits and files, apply the patches, and have every option.
With `PACK_SOURCES=1` they also pack all these sources, with the changes, into
one archive, which can be built from without fetching any of them.

# What this package takes from CloudStream and Media3

CloudStream is <https://github.com/recloudstream/cloudstream>, read at commit
`a28e6468f54cfe420feebd205d3d21d08ed0cde8`. Paths without a folder are in its
`app/src/main/java/com/lagradost/cloudstream3/ui/player/`. It is GPL-3.0, as this app is. Media3 is
1.11.1, Apache-2.0.

Two files are copies, and both were changed in December 2026: `DynamicRangeCompressor.kt` from
CloudStream and `SkyMatroskaExtractor.java` from Media3. Each says so in its head, as section 5(a) of
the GPL and section 4(b) of the Apache licence ask.

## Sources and network (Task 3)

No file is copied. The rules are CloudStream's, the code in `net/` is ours. The one text taken as it is, is the default user agent (`library/src/commonMain/kotlin/com/lagradost/cloudstream3/MainAPI.kt:93-94`, in `SkySource.kt`).

| Rule | In CloudStream | Here |
|---|---|---|
| Which stack | `CS3IPlayer.kt:801-830`: OkHttp for an interceptor, else Cronet, else OkHttp | The same, and OkHttp in three more cases: with a DNS-over-HTTPS service, since Cronet takes no resolver, for a `Host` of the source's own, since Cronet takes the host from the address over HTTP/2, and for a `Referer` that is no web address, since Cronet leaves that out without a word |
| Cronet's engine | `:767-799`: Brotli, HTTP/2, QUIC, a disk cache | The same without its cache. There is one disk cache, and only for media of finished streams |
| One engine, kept for a minute after the last player | `:674-725`, on the main thread | The same minute, on a worker thread. The disk cache goes with it. An engine that won't shut down yet is kept instead of dropped |
| Time limits | `:672, 818-820`: 15 s to connect, 15 s between reads, anew after a redirect, Cronet only | The same, on OkHttp too |
| Cronet's callbacks | `:816`: a new thread for every source, which never ends | One thread for all, which ends when it has nothing to do |
| Cookies of a redirect | `:821`: `setHandleSetCookieRequests(true)` | Off. Media3 then sends the redirect's cookies in place of the source's own (`CronetDataSource.java:1201-1207`). `CronetWithCookies` makes every hop a request of its own, with both |
| Cookies of other answers | Kept nowhere | They go back where their domain and path fit, for one open (`SkyCookies`): playlists that set a cookie for their segments need it |
| Headers | `:806-808, 830-842`: the user agent is found whatever its case, everything goes along with every request | The same. The user agent goes only once (CloudStream sends it twice over OkHttp). What the engine sets itself is left out, a `Range` first of all. What a header can't carry is written so that it can: both stacks refuse the whole request otherwise. A `Host` goes only to the source's own scheme, host and port, which may need it: any other server may refuse it |
| `Authorization` after a redirect | OkHttp drops it for good at another scheme, host or port. Cronet takes it along | Dropped there on both stacks. It is for the server it was sent to, and some refuse one beside a signed address. Nor do the parts get it that a playlist names behind such a redirect (`Login.kt`) |
| Interceptor | `:747-765, 822-828`: an application interceptor on the app's client | The same. What it throws beside an `IOException` fails the request and not the app. Its requests don't wait for places that the player's take. If nobody knows the handle, the source is `expired` |
| The app's client | `network/RequestsHelper.kt:40-55`: redirects also between HTTP and HTTPS, 50 MB of cache | The same redirects, no cache |
| DNS over HTTPS | `network/DohProviders.kt:12-23`: the service's own address as a literal | The same. It has five seconds at most, then the system answers, and a dead service isn't waited for again until it answers, for as long as the app runs. A connection that died without a word is given up |
| Disk cache | `:852-866, 1310-1322`: a `SimpleCache` in front of everything, live and keys too. The folder is deleted when the main screen goes (`MainActivity.kt:716-724`), its index in the database never | Media of finished streams only. Both are deleted once in each run, at the first open: Android may end an app without a word, and clears only the files by itself. Zero bytes means none. What turns out to be no media is let go of (`SourceNetwork.forget`). Two thin layers around it (`MediaDataSource.kt`) keep it from noting a wrong length |
| An answer with less than the range asked for | The film ends there | The next range is asked for, as this app has always done |
| Subtitle files | `:747-765, 1802`: OkHttp, the interceptor, the file's own headers, no cache | The same, and local files too |
| Files on the device | `:845-850`: `DefaultDataSource` | The same |
| Licence requests | `:1361-1362`: over the source's client with its headers | Always over OkHttp, with the licence's own headers over the source's. Media3 fails one that Cronet sees redirected with 307 or 308 |
| Certificates | `:1956-1965`: every certificate is trusted | Not taken: they are checked (decision 12) |

## Extractors (Task 4)

### `androidx/media3/extractor/mkv/SkyMatroskaExtractor.java`

This is Media3's `MatroskaExtractor.java` with its licence header, the class renamed, and our
changes, each marked "Ours". It stands in Media3's package because it needs readers that are private
to it. None of CloudStream's lines are in it, but the idea is CloudStream's: a file may name its
index (the Cues) only in a second SeekHead, which the first one names. Media3 doesn't look there and
can't seek in such a film.

Every jump for the index is made on one trip of ours (`readIndexTrip()`), also where the first
SeekHead names it, as in most films. Media3 has a jump of its own for those (`maybeSeekForCues()`),
and with it a film whose index can't be had doesn't play at all (`BrokenConnectionsTest`,
`SkyMatroskaExtractorTest`):

- The film is cut off before its index, or that place can't be read or opened: with Media3's own
  extractor it never gets ready. Ours plays it without an index.
- The way back is refused once, as by hosts that allow one connection: Media3 forgets it, reads on
  behind the index, and is at the end without a picture. Ours asks again.
- The SeekHead names the index at a Cluster: Media3 jumps there again and again, without an end or
  an error. Ours jumps once.

Where the place named lies a little in front of the index, both read on from there and find it.

A film in Dolby Vision 7, the format of UHD discs, is named as the HEVC picture at its base where no
decoder of the device takes the profile (`extract/DolbyVision.kt`). Media3 gives it up, since the profile
doesn't promise a plain base; the films of discs have one, in HDR10. An HEVC decoder passes over the
second picture and the metadata, which are NAL units of types 63 and 62. CloudStream does nothing here.

| `UpdatedMatroskaExtractor.kt` | Ours | Why |
| --- | --- | --- |
| 153-156, 465-484: a set of the SeekHeads seen and a stack of those to come | the place of one | The format allows two, and the first names the second (RFC 9559, 6.3). One trip can't go round in circles, whatever a file says. |
| 393-408: the trip begins at the first Cluster | the same, if the place lies ahead and inside the file, and the tracks are known | All that lies behind has been read. A server answers a place outside the file with an error, and that would stop a film that Media3 plays. Where the length isn't known, no trip is made to a second SeekHead, but one to an index that the first names, as with Media3. |
| 477-482: from the entry for the Cues straight on to them | first to the SeekHead's end | Then "the element has ended" is all there is to know, for the SeekHead as for the Cues. |
| 446-463: at the Segment's end the next SeekHead, or no index | left out | CloudStream reads on from a SeekHead to the Segment's end. Ours stops at the SeekHead's end, or at a Cluster. |
| 301: asks for a jump at the end of the input too | left out | Ours asks before it reads on. |
| 1654-1695: after the Cues back to the second SeekHead, and from there to the Cluster | straight back to the Cluster | A request less. That one may be for the very end of the file, which some servers refuse. |
| (nothing) | at a place that only a second SeekHead leads to, the element's id is looked at on arrival; a wrong or broken element, or a place that can't be opened, means that there is no index | In CloudStream such an error stops the film. Media3 never went there, so it plays. |
| (nothing) | a connection that breaks three times at the same place on the trip means that there is no index | Media3's loader tries the place again until it gives up, and the film with it. A torrent may lack just its last pieces. The rules for errors have to allow three tries at each place, as long as nothing plays (`BrokenConnectionsTest`). |
| (nothing) | a `seek()` ends the trip, and after two that it cut short none is made | The player may seek as soon as the index is out, before the way back is made. Where a server names no length, Media3 begins at the start again after each error, with a `seek()`: a film whose index can't be had would never start. |
| (nothing) | no trip where a server's answer doesn't say that it can begin in the middle of a file (`SkyExtractors.kt`) | One that can't sends the whole film again, and Media3 reads through it to the place it wants. Without the trip the film starts at once, as with Media3's own extractor. |

Not from CloudStream: the `DefaultDuration` of a picture track becomes `Format.frameRate`
(`FrameRates.kt`). Media3 uses that number only to tell the times of several pictures in one block.
Nor are the two marks `FlagCommentary` and `FlagHearingImpaired`, which become role flags of the
format: Media3 reads only "default" and "forced", and the choice of tracks (`tracks/`) needs them.

Nor is a track's `LanguageBCP47`, the whole language tag, which today's mkvtoolnix writes beside the
old three letters. Where it is there, it is the one that counts (RFC 9559, 5.1.4.1.20), and either may
come first. Media3 reads only the old one, and `por` is no answer for who wants `pt-BR`.

Nor is what it says of old and unknown pictures (`extract/OldPicture.kt`). Of the names that a film
from an AVI brings along, Media3 knows three (`parseFourCcPrivate()`, which is gone here), and a
picture whose codec it doesn't know gets no track at all: the film played as sound alone, and nobody
said why. Ours knows all names of the formats that we have decoders for, and any other picture is a
track of an unknown type, so that the film fails with an error. It is one only where the file has no
other picture (`addUnknownPicture()`): Media3 seeks by the index of the last picture track, and an
unknown one may have none.

Music has its cover as such a track too, when FFmpeg has copied it from an MP3: `V_MJPEG`, or `MPNG`
by Windows' name. Beside sound that is no track, as in Media3, but its blocks are counted by their
times (`extract/Covers.kt`). At the fourth picture of a row it is a film, and the load ends with "the
engine can't play this kind of source".

Nor is this: a film that has its tracks behind the pictures names them in front, and if there are
none at that place, Media3 jumps there for ever. Ours ends in an error at the fourth time
(`maybeSeekForTracks()`), so that the app can try another source.

Nor is this: a film that says how long it is, but whose index isn't there or can't be had, can be
sought in all the same. In both places where Media3 answers `SeekMap.Unseekable`, ours answers with
what it has read of the film so far (`extract/ReadIndex.kt`). A jump beyond that reads on from the
last key frame it knows, and throws the blocks on the way away without giving them to anybody
(`BLOCK_STATE_SKIP`). The extractor tells it where each element and each cluster begins, and of each
key frame of the track that Media3 seeks by, which in a group only the group's end shows.

And one fault of Media3's is mended: of a block that isn't taken, because nobody knows its track, it
returns from `ID_BLOCK_ADDITIONAL` without having read it, and reads on in the middle of what lies
beside the picture. Whatever looks like a block there is played. Ours skips it
(`SkyMatroskaExtractorTest`).

**With the next Media3** (a test fails as soon as its version is another):

1. Copy its `MatroskaExtractor.java` over ours and rename the class, nothing else:
   `perl -pi -e 's/\bMatroskaExtractor\b/SkyMatroskaExtractor/g' SkyMatroskaExtractor.java`
2. `git diff` now shows our places taken out, besides what Media3 has changed. Put them back: the
   notice at the top, two imports, the flag with its field and its line in the constructor, the
   fields of the trip and `seeksForTracks`, `seek()`, `read()`, the ends of `ID_SEEK`,
   `ID_SEEK_HEAD` and `ID_TRACKS`, `ID_DEFAULT_DURATION`, `maybeSeekForTracks()`,
   `maybePrepareSeekMap()` with the two methods behind it, the frame rate in `Track` and in its
   video format, the two marks: their ids, in `getElementType()` and `integerElement()`, in
   `Track`, and as `roleFlags` in its format, and the language's tag: its id, in `getElementType()`
   and `stringElement()`, in `Track`, and at `setLanguage()` in its format, and the pictures: the
   condition at `isCodecSupported()`, `CODEC_ID_FOURCC` and the `default` in `initializeFormat()`, and
   the index of what has been read: the two constructors, `readThrough` in `seek()`, `read()`, at the
   start of `ID_CLUSTER`, at the end of `ID_BLOCK_GROUP` and behind a block's header, both places of
   `Unseekable`, and the line in `ID_BLOCK_ADDITIONAL`.
   Take out what the trip replaces: `maybeSeekForCues()`, `seekForCues` and
   `seekPositionAfterBuildingCues`, and `parseFourCcPrivate()` with its three constants.
3. Change the version in the notice and in `SkyMatroskaExtractorTest`, and run the tests.

The tests also say what Media3's own extractor does with these films. If one of them fails with the
next version, Media3 has learned it. Once it has learned them all, our copy can go.

### `SkyExtractors.kt`

| CloudStream | Ours | Why |
| --- | --- | --- |
| `UpdatedDefaultExtractorsFactory.kt`: a copy of Media3's factory, 678 lines, with its own Matroska extractor in it (469-475) | a wrapper that swaps that one in what Media3's factory makes, and online one for MP4 too | The order, the guess by name and type and all settings stay Media3's own, also in the next version. Only the online MP4 has to be set up by hand (last paragraph but one). |
| `CS3IPlayer.kt` 1307-1308: `FLAG_MERGE_FRAGMENTED_SIDX` for every source | only for a film on the device | Where a fragmented MP4 has an index per fragment, Media3 with this flag reads the whole rest of the file at the second one, before it plays on (`FragmentedMp4Extractor.java:651-668`). Tried with two minutes of film, 302,473,995 bytes: the first two seconds came after 5 MB, the third only after all 302. On the device that takes a moment, over a network as long as the whole download. So `FragmentedFilm.kt` asks for the table at the film's end first (`mfra`): online once the film has begun, one request for 64 KB, on the device at once, and then nothing is gathered there either. Without that table only what has come can be sought in online. |
| (nothing) | `FLAG_READ_MFRA_FOR_SEEK_MAP` left out where a server's answer doesn't say that it can begin in the middle of a file | Media3's own flag, which CloudStream doesn't know: where a fragmented MP4 has no index in front, the one at its end is read (`FragmentedMp4Extractor.java:664-690, 2068-2245`). Without it such a film can't be sought in, and a start further on begins at 0. That is worth two or three more requests before the first picture, but a server that ignores ranges sends the whole film for each. Media3's factory sets the flag for every source and has no setter against it (`DefaultExtractorsFactory.java:556`), so for an online film ours makes that extractor itself, set up alike but for the flag. |

One of Media3's own settings stays off: `FLAG_ENABLE_CONSTANT_BITRATE_SEEKING` for `AdtsExtractor`. With it a bare AAC file
could be sought in, but Media3 looks through the first 1000 frames, some 20 s of sound, before the first one plays
(`AdtsExtractor.java:279-295`). A radio station whose server names a length began 23 to 46 s late with it, and a file with a
quiet beginning ended as a broken one.

What an online film with several indexes loses without `FLAG_MERGE_FRAGMENTED_SIDX`, as it does
with Media3's own factory: only what has been loaded can be sought in, and a start or a seek beyond
lands at the end of it. The length told is that of what has been loaded, two seconds at first and
more with each index, so it is right only once all has come. That is why CloudStream sets that flag
for every source (its #2352).

Its #2690 (1478-1493), a second seek at the first `ready`, is for files on the device. Ours needs it
there too (Task 5): told to begin further on, Media3 begins at the end of the first fragment.

The test "every setting reaches ours, and through it Media3's others" takes the settings from
Media3's interface, and compares what the extractors are made with. With the next Media3 it fails if
there is a setting that `SkyExtractors.kt` doesn't pass on, or if Media3 sets up its Matroska or
fragmented MP4 extractor in another way: `ours()` and `onlineMp4()` have to follow.

`MediaSniffer.kt`, `MediaKind.kt` and `FrameRates.kt` take nothing from CloudStream. Nor does
`SkyAviExtractor.kt`, a wrapper around Media3's own `AviExtractor`, which knows few names of pictures
and leaves out the track of any other. The wrapper gives it a name that it knows, and puts the right
type, the file's own name and what stands behind the header back on the track.

Three more extractors are ours for the same reason: a film with a picture never plays as sound alone
without a word. No line of Media3's is copied, but they lean on how it works inside, so with the next
Media3 look at these places, even if the tests are green:

- `SkyTsExtractor.kt` sets up `TsExtractor` as `DefaultExtractorsFactory` does, but for the MPEG-1
  pictures (stream type 0x01), which get the reader for MPEG-2. A type in its list that Media3 has a
  reader for by then can go.
- `SkyMp4Extractor.kt` looks on while Media3 reads the list of tracks: each box's first eight bytes
  into the front of a buffer, then the rest of a box behind them, in one piece (`Mp4Extractor.java:468,
  527, 551`, `FragmentedMp4Extractor.java:613, 726, 753`). If Media3 reads them in another way, a lost
  picture stays lost, and nothing else changes.
- `FragmentedFilm.kt` knows that `FragmentedMp4Extractor.read` comes back after each whole sample, and that nothing of it
  hangs on the connection then. From `MfraSeekMap` it takes the film's length: that is asked for a time and answers with the
  last fragment before it, and says no length of its own (`FragmentedMp4Extractor.java:2249-2313`). Once Media3 says one,
  ours is out of the way by itself.
  It renames the headers of indexes that say nothing new: Media3 reads these 8 bytes into the front of a buffer, as above.
- `Mpeg1Extractor.kt` reads the program streams of Video CDs, whose pictures Media3's `PsExtractor`
  never gives a track. It stands behind that one, which asks for the pack header of MPEG-2, and takes
  the header of MPEG-1 only.

### Blu-ray discs: `LongPacketExtractor.kt`, `DiscStreams.kt`, `LpcmReader.kt`, `TrueHdReader.kt`, `WholeSound.kt`, `PgsReader.kt`

Media3 reads packets of 188 bytes, and knows none of a disc's own types of sound but DTS. No line is copied from
FFmpeg. What was looked up there, since the discs' own books aren't public:

| FFmpeg | Ours | Why |
| --- | --- | --- |
| `libavformat/mpegts.c`: the types of a programme that says `HDMV` (`HDMV_types`), and that a packet's extension 0x76 marks the AC-3 beside TrueHD | `discReader`, for the sounds and the subtitles, with the same sign, or in packets of 192 bytes without any other | Without a sign these types are anybody's: 0x82 is a cable network's subtitles. |
| the same: 0x83 is two tracks, TrueHD and its AC-3 | one, TrueHD; the AC-3 is known by its first bytes | FFmpeg's own `.m2ts` files have no AC-3 there, and Media3 waits for each track before it starts. |
| (`Ac3Util`, Media3's own, knows how long a frame is) | `WholeSound` leaves out the frames of E-AC-3 that only add loudspeakers to the one before | Media3's reader takes each for a sound of its own, with another format, and the decoder would be made anew at each. |
| `libavcodec/pcm-bluray.c`: the header's four bytes, the rates, and the order of the channels | `LpcmReader`, in Android's order | |
| `libavcodec/mlp_parse.c`, `mlp_parse.h`: the head of TrueHD, and what its channel bits stand for | `TrueHdReader` | Media3's `Ac3Util` finds the head in Matroska's packets, but tells no channels. |
| `libavcodec/bsf/pgs_frame_merge.c`: a subtitle is all pieces from 0x16 to 0x80, at the time of the first | `PgsReader` | Media3's `PgsParser` wants them in one sample, and a disc has a packet for each. |

`SkyTsExtractor` takes Media3's own readers for 0x84 to 0x86 and 0xA1, 0xA2. With the next Media3 look at whether it knows
these types itself, and at `ExtractorInput`: a new method of it has to be turned round in `LongPacketExtractor` too.

## The player's core (Task 5)

No file is copied. `Playback.kt` builds and drives the ExoPlayer, `PlaybackThread.kt` lets go of it.

| Rule | In CloudStream (`CS3IPlayer.kt`) | Here |
|---|---|---|
| Letting go | 602-634: the listener off, `pause`, `stop`, `release`, in this order, since some TV boxes play on otherwise | The same order. CloudStream's main thread waits for the decoder, half a second for each player and more. Ours never does: the next ExoPlayer is built when the last one has let go, and a decoder that takes five seconds for it is given up together with its thread |
| Seeks | 129-137, 1279: up to 0.3 s before or behind the target, if a keyframe is there | The same. A seek of Dart's that asks for a keyframe goes to the nearest one |
| A second seek at the first `ready` | 1478-1493: in a file on the device, whenever a start was given (the length it compares with isn't known at that moment) | Only where the film began more than a second before that start, and not if the viewer has sought meanwhile. After each new ExoPlayer, since a rebuild begins too early in the same way |
| Sound focus | `PlayerView.kt:629`, `AppContextUtils.kt:769-801, 890`: asked for by the player's page | Media3's own, for a film: a short sound of another app makes it quieter, a call holds it back, and another player pauses it for good. The pause then holds for the next ExoPlayer of the same open too |
| Headphones pulled out | 1427: paused | The same |

## What Dart is told, and the live clock (Task 6)

No line of CloudStream's is in `Reports.kt`, `StateRules.kt`, `LiveClock.kt` or `Stats.kt`. It
gives its page Media3's position as it is (`CS3IPlayer.kt:209`), which in a channel counts from where
the window starts now, and so jumps back each time that moves on. Here they count from one point for the
whole open. Going live is Media3's `seekToDefaultPosition()` in both (`CS3IPlayer.kt:1613, 1630`).

## Decoders and sound (Task 7)

NextLib, whose FFmpeg renderers both use, is a library here (1.11.1-0.19.0, GPL-3.0; CloudStream has
1.9.3-0.12.0). One small piece of it is copied, see "Old formats".

### Who decodes: `decode/DecoderPlan.kt`, `decode/SkyRenderersFactory.kt`

The modes are CloudStream's, the code and what isn't in its column are ours.

| CloudStream | Ours | Why |
| --- | --- | --- |
| `CS3IPlayer.kt` 1115-1125: five modes, and Auto, which has FFmpeg on a phone and none on a TV | the same five; Auto on a TV has FFmpeg for sound | The owner's choice. CloudStream leaves it out "because of crashes". Sound alone asks little of a box, and one without a decoder for AC-3 or DTS would play the film silent. |
| 1137-1157, and in NextLib `NextRenderersFactory.kt` 90-99, 129-143: FFmpeg's renderers right behind the device's, or right before them | the same places | |
| 1140, 1150: `setEnableDecoderFallback(true)`, but not with hardware only (1158-1178) | in every mode | It is about the device's next decoder, not about FFmpeg. |
| (nothing): FFmpeg gets every picture that it has a decoder for and the device's calls "too much" | by itself it takes no HDR and no Dolby Vision, and beyond 1080p (on a TV beyond 1080p at 30 pictures a second) only what the device has no decoder for | FFmpeg's renderer paints in the colours of ordinary video, so HDR comes out pale, and a weak box shows a slide show. With "software first" it takes everything, as in CloudStream: the viewer chose it. |
| 1636-1638: when a decoder fails, the source has failed | one more try with FFmpeg first, where it can do better (`DecoderPlan.after`) | The next source is often the same film in the same format. |
| 1127-1135, 1164-1177: with a compressor the sound may still leave as it is in the file, and nothing is compressed | a compressor means decoded sound | Else the setting does nothing with an amplifier, and nobody says so. |

What the player makes of it is in `Decoding.kt`, which has no counterpart there: CloudStream builds its
player once per source, and a decoder that fails ends the source.

| CloudStream | Ours | Why |
| --- | --- | --- |
| (nothing): the device's next decoder takes over when the first can't be opened | the hardware one is asked for once more after half a second, when a software one has stepped in | Another app often holds it for a moment only, and a 4K film would be a slide show to its end. |
| (nothing): Media3 sets the speed back to 1.0 where the sound leaves as it is | the player is built again with decoded sound, if anybody here can decode it | Else the button for the speed does nothing. |

### Old formats: `decode/OldFormats.kt`, `tool/old_formats/`

FFmpeg's decoders for what was in use before H.264, built by us from FFmpeg's own release. CloudStream
has nothing for these films. The renderer is Media3's `DecoderVideoRenderer`, and for the sound beside
such pictures (ADPCM, Windows Media Audio) its `DecoderAudioRenderer`. The C code between them and
FFmpeg is ours, but for one piece:

| NextLib, `media3ext/src/main/cpp/ffvideo.cpp` | Ours, `tool/old_formats/jni.c` | Why |
| --- | --- | --- |
| 38-66: the surface is let go of by a call that Android has without a header for it, through a copy of the window's first fields | the same call and the same fields, in C | Whoever has painted on a surface holds it, and the device's decoder can't have it for the next film. |
| 251-257, 316-319: at another surface, at the end, and to throw away a buffer that nothing can be painted in | the same | |

### `FixedNextRenderersFactory.kt`: not needed

It mends two things in NextLib's factory. NextLib adds text renderers of its own, with which the
player stopped with `ERROR_CODE_FAILED_RUNTIME_CHECK` (28-42, 77-91; NextLib's pull request 158), so
it puts Media3's `TextRenderer` back. And it builds the sink with the compressor (44-68, 92-116).

NextLib 1.11.1-0.19.0 still adds text renderers of its own (`NextRenderersFactory.kt` 151-160). Ours
extends Media3's `DefaultRenderersFactory` and takes nothing but the two FFmpeg renderers from
NextLib, so the text renderer is Media3's without any mending. Whether NextLib's work by now hasn't
been tried.

### `DynamicRangeCompressor.kt`

Copied, with its comments. It sounds the same, without the crackle in the third line.

| CloudStream | Ours | Why |
| --- | --- | --- |
| 42-52, 97-104, 150: settings and a switch from the app's store, which may change while it plays | from `CompressorMessage`, for one build of the player; without one there is no compressor | The engine has no store, and these settings count from the next open. |
| 50, 106-144, 201-230, 243-250: `AudioProcessor` from the ground up | on Media3's `BaseAudioProcessor` | Two bugs go with it. `getOutput()` gives its buffer away for good, so every input makes a new one outside the heap (205, 244-245). And `configure()` changes to the next format at once, while sound of the old one is still to come (131-135). |
| 191: 16-bit samples are limited to 1.0 and then multiplied by 32,768 | limited after that | 32,768 is one more than there is, and becomes -32,768: a loud crackle wherever the makeup lifts a peak to full scale. |
| 239, 259-260: a ratio of 0 divides by zero, and with a time below 0 the envelope runs away | a ratio below 1 counts as 1, a time below 0 as 0 | The app may send anything. |
| 106-144: what is no whole frame stays unread | it is skipped | A damaged film can end within a frame. Media3 would then ask for ever, on the playback thread. |

Left as it is: float samples have no limit (173). Our sink has float output off, so its processors
get 16-bit samples only. With float output on, Media3 would leave them out altogether
(`DefaultAudioSink.java` 753-760).

### Louder than 100 %: `decode/BoostProcessor.kt`

Not from CloudStream, which uses Android's `LoudnessEnhancer` (`PlayerGestureHelper.kt` 373-390):
an effect of the device, which fails on some, with up to 10 dB at 200 %. Ours works on the samples,
behind the compressor and before Media3's own steps (silence, speed), and is the same everywhere.
200 % is twice the amplitude, 6 dB, and from 70 % of full scale on it bends instead of cutting off.

## Buffers (Task 8)

None of their lines are copied: `buffer/` is ours, around Media3's own `DefaultLoadControl`. The idea
to keep what was played, from a keyframe on, is CloudStream's.

| `CS3IPlayer.kt` | Ours | Why |
| --- | --- | --- |
| 1289-1292: 30 s of what was played stay | as long as the app asks for, and a third of the bytes at the most. Where ten seconds don't fit into that, only the group of pictures that plays | Of a loud film 30 s are more than the whole budget. Media3 then loads only when less than half a second lies ahead (`ExoPlayerImplInternal.java:3555-3565`), and each hiccup of the network stops the picture. A step back is ten seconds, so less is of no use, but for a picture that was switched off: it comes back with its group. |
| 1282-1288: the user's cache size is the target, or Media3's own | the app's budget, but a third of the heap limit and an eighth of the device's memory at the most, and half of it when memory runs low | Media3 keeps all of it on the Java heap. |
| (nothing): a full buffer loads nothing | with less than three seconds ahead, or a player that waits at one place for a second, something loads all the same, up to 16 MiB over the budget | In HLS and DASH the picture may fill the buffer while the sound, which has a playlist and segments of its own, has nothing. Each would wait for the other for ever. |
| (nothing): with a film on the device Media3 lets the time win over the size | the size wins | The heap is no larger for it. |
| 1293-1302: at least 50 s, at most what the user chose, 1 s to start, 2 s after a stall | the app's four times in an order that Media3 accepts, the least 20 s below the most | Between these two nothing is loaded, and a server hangs up after about a minute. |

## Tracks and quality (Task 12)

No line of CloudStream's is in `tracks/`. These are its rules, and where ours are others.

| CloudStream (`ui/player/`) | There | Ours | Why |
| --- | --- | --- | --- |
| `CS3IPlayer.kt:392-424, 1733`; `GeneratorPlayer.kt:1797-1812` | the sound by a preferred language for the next film, the subtitle when the first picture is there | both chosen inside Media3's selector, before anything is loaded | Whoever chooses later has fetched the wrong one first, and a file goes back for the right one. |
| `CS3IPlayer.kt:364-390, 883-892` | `setMaxVideoSize` for the limit, an override for a pick, and no way back from it | Media3 only sees the qualities that fit; `auto` ends a pick | In Media3 a quality that names its frame rate goes before one that doesn't, and only then the limit counts. |
| `CS3IPlayer.kt:1442-1445` | two limits, for Wi-Fi and for mobile data | the same idea; Dart knows the network and gives `maxVideoHeight` | |
| `CS3IPlayer.kt:392-424, 474-506` | tracks are known by `Format.id` | by their place in the source | Merged sources rewrite those ids, and a file may have none. |
| `CS3IPlayer.kt:1510-1549` | a subtitle without a language isn't listed | it is, by its title or as "Track 3" | Many files name no language. |
| `GeneratorPlayer.kt:1484-1518` | a sound is called by language, channels and codec, by its title only without a language | by its title, then its language; the rest is told beside it | "English" twice doesn't tell the film from the director's commentary. |
| `PlayerSubtitleHelper.kt:57-66` | a language matches where the tags are equal | also with another region, the nearest first (`Languages.kt`) | Who wishes `pt` can read `pt-BR`. |
| (nothing) | commentaries and sounds for the blind are chosen like others | passed over where there is another | They often stand first, or are the only ones in the wished language. |

The names of languages (`Languages.kt`) and the words for a commentary (`TitleWords.kt`) come from
today's app, `track_language.dart` and `track_memory.dart`, not from CloudStream's `SubtitleHelper.kt`.

What isn't for a viewer to choose, so that it is neither listed nor ever chosen by itself:

| | CloudStream |
| --- | --- |
| Pictures for fast winding (trick play), which DASH and HLS put among the qualities. | Listed as one more quality of that height. |
| What no decoder takes. Where one only says that it is too big, it stays in the list, because cheap devices declare less than they do; by itself it is taken only where nothing else is there. | Listed as soon as anything else in its group plays (`CS3IPlayer.kt:435-442`). |
| The captions that Media3 adds to every HLS channel that declares none (`exposeCea608WhenMissingDeclarations`). Declared ones are listed. | Not listed, because they have no language. |
| Covers and small pictures for a seek bar: image tracks, and motion JPEG beside another picture. | Image tracks aren't listed, but Media3 may show one where there is no film; motion JPEG is listed. |
| What belongs to another picture in an MP4, its depth for example (`ROLE_FLAG_AUXILIARY`). | Listed. |

## Subtitle files and the look of all subtitles (Task 13)

CloudStream merges a subtitle file into the film (`CS3IPlayer.kt:1792-1806`), so adding one loads the film
again, and one that can't be had may stop it. Here the engine fetches, reads and times the files itself.

### The reader: `SubtitleReader.kt`, `SubtitleCharset.kt`, `CueBlocks.kt`, `SubripText.kt`

From `CustomSubtitleDecoderFactory.kt` and `CustomSubripParser.kt`. The latter is CloudStream's copy of
Media3's `SubripParser`; what is left of it is in `SubripText.kt`, with its Apache notice.

| CloudStream | Ours | Why |
| --- | --- | --- |
| `:41-52, 69`: the encoding is a setting that all players share | a parameter | |
| `:66, 307-313`: the delay is taken off the times while they are read | the clock knows it (`SubtitleClock`) | It counts at once. `+` is later here, as the port says; there it is earlier. |
| `:70, 328-337`: the look, capitals and advertising come from a shared setting | advertising is a parameter, and is left out by default as there; no capitals, and no hiding of `[sounds]` | The port has no fields for those two. |
| `:72-90`: `at\s+.*\s+Help` in the pattern of an advertisement | at most 200 letters between the two words | It runs on the main thread, and takes minutes for a line full of blanks, which anybody can put into a file. |
| `:198-228`: the encoding that is set, else the detector's guess, else UTF-8 | a byte order mark; the one that is set or that the source names; zeros, for UTF-16; good UTF-8; the file's language, for Arabic, Persian, Urdu, Turkish, Vietnamese and those of Central Europe and the Baltic; the detector, with Windows' Greek for the ISO one; Windows-1252 | The detector takes short UTF-8 files for something else, and doesn't know the encodings of those languages. A setting that is there for one old file mustn't garble all others. |
| the detector's "MacCyrillic" isn't known to Java by that name, so it becomes UTF-8 | Windows-1251 | It can't tell the two apart in a short file, and nobody writes the other. |
| `:320`: a preview in the log ends in an error for a file of less than 30 letters | none | Such a file showed nothing. |
| `:339-346`: the text goes on in UTF-8, but only as many bytes of it as the file had | all of it | An old Russian file lost half of its lines. |
| `:230-282`: SRT is known by a first "1", TTML by `<?xml version="` | also by its times, by `<tt`, by `[Events]`; a web page is none | A first cue without a number, or with another one, is common. |
| `CustomSubripParser.kt:72-119`: a cue has a number, then its times, then lines up to a blank one | only the times count (`timedBlocks`), for VTT too | Missing numbers and blank lines lose no cue; nor do coordinates behind the times, or `\r\r\n`. |
| `:130-145`: a cue may end before it begins | it shows until the next one, 5 s at most | As a cue without an end does, which shows until the next one. |
| VTT, ASS and TTML go to Media3's parsers whole | VTT and ASS cue by cue, when they are shown; TTML is asked for the moment | Theirs look at every cue, or copy it, for each that begins or ends: a file with thousands at one time takes minutes, or all memory. Styles in a VTT file aren't read: nothing of them would be left (below). |
| what `{\p1}` draws in an ASS file shows as text, `m 0 0 l 100 0` | left out | |
| TTML may bring pictures | text only | One of a few bytes may fill the memory once it is unpacked. |
| the text is made while the file is read | when it is shown | 5,000 cues are read for their times only. |
| no limits | 10 MB, 100,000 cues, 4,000 letters in one, 30 cues at a time | A TV box has 1 GB. |

Not read, there and here: MicroDVD (`{25}{50}Hello`) and VobSub files (`.idx`, `.sub`).

### The look: `SubtitleLook.kt`, `OutlineSpan.kt`, `RoundedBackgroundColorSpan.kt`

From `CS3IPlayer.kt:1183-1240`, `SubtitlesFragment.kt:153-264` and `CustomSubtitleDecoderFactory.kt:144-194`,
for side-loaded text and the film's own. Who decides about what is a table at the top of `SubtitleLook`.
As there, the lines at one place become one text, each once. A file's letters and colours go, and its places
stay.

| CloudStream | Ours | Why |
| --- | --- | --- |
| `SubtitlesFragment.kt:178`: 25 sp in every window | smaller where the window is smaller than any phone | It fills a picture-in-picture window (table at `smallWindowScale`). The edge shrinks with it. |
| `:133, 143, 189, 210-250`: the edge and the round corners in pixels | in logical pixels | They are half as thick on a better screen. |
| an edge of size 0 is Media3's own, 2 dp | none | |
| `:168-172, 180`: raised by a padding at the top, and by the controls' height | the viewer's gap and the controls' add up as the padding at the bottom; places that are a share of the height are worked out again | A sign at the top stays where it is. |
| `CS3IPlayer.kt:1202-1205`: lines are joined where they have the same anchor and the same place sideways | and stand in the same third of the screen | In VTT a sign above and a line below have the same anchor, and became one text at the sign's place. |
| `:1228-1234`: `{\an8}` is looked for after that | before | For the same reason. |
| `SubtitlesFragment.kt:263`: the viewer's alignment is one of nine places | left, centre or right | The port has only these. Left stays left for Arabic. |
| bold and italic are spans on each cue | in the one `Typeface` | |
| `CS3IPlayer.kt:1224`: a file's italics go, too, since the lines are joined as plain text | they stay, each within its line | They mark a voice from off the screen, or a song. Over a line's end they can crash Media3's `BidiUtils`. |
| `CS3IPlayer.kt:1188-1194`: the alignment and the spans for pictures too, which take their place from the whole window | pictures keep their place in the film, their size and their shape, also in a wide film whose bars were cut off: a disc's plane stays 16:9 around it | In a window of another shape they were stretched. |
| `RoundedBackgroundColorSpan.kt`: a `Paint` for each cue, a second layout of each line each time it is drawn | one `Paint` for each look, and the line's own place | The main thread of a weak box draws this. |
| the same box is drawn by Media3 too, with square corners, and again over the edge | once, behind the edge | A see-through box was darker, and hid the edge. |
| Arabic and Hebrew ("not tested on RTL") | the box is where the line is | |
| no limit | 1,500 letters at a time | |

## Errors and recovery (Task 9)

`LiveManager.kt` here is their `ui/player/live/LiveManager.kt` and `LiveHelper.kt`, with their numbers. The
rest is ours: `errors/` decides, and asks these rules only where a live stream has run away from the player.

| CloudStream (`ui/player/`) | There | Ours | Why |
| --- | --- | --- | --- |
| `live/LiveHelper.kt` | a map from players to their `LiveManager`s and listeners | the `LiveManager` is the listener, and its owner has one for each ExoPlayer | We know when a player goes. |
| `live/LiveManager.kt`: `WeakReference<Player>` | the same | a plain one | It ends with the player that it listens to. |
| `live/LiveManager.kt`: `System.currentTimeMillis()` | the time that a window came | the time since the device was started | The clock of a TV box jumps when it hears the right time. |
| `live/LiveManager.kt`: `onPositionDiscontinuity` | each seek beyond the live point is taken back to it | left out | Without times it takes the middle of the window for the live point. A viewer who goes live would land there, and Dart is promised the place that was asked for. |
| `live/LiveHelper.kt`: every window that moves | taken as a chunk | only one whose length is known, and none of an empty timeline | An unknown length is a large negative number, and an empty timeline throws. |
| `live/LiveManager.kt`: `offset - position + target` | how far another place is from the live point, for the current place only | `offset + position - target` | The offset gets smaller towards the live point. For the current place, the only one that CloudStream asks about, both are the same. |
| `CS3IPlayer.kt:1601-1645` | a lost connection is prepared again at once, as often as it fails, when the length is known | Media3 tries the load again with longer and longer waits, and the player stands still for a minute at most (`Outage`) | Each `prepare()` throws the buffer away. A stream without a length failed at the first hiccup. |
| the same: behind the live window | to the default position, for ever | the same, for as long as there was a picture in the last minute | A window that is too short for the device leads there again and again. |
| the same: `PlaylistStuckException` | back to the live point, or to the default position | the same rule and numbers | |
| (nothing) | an expired link, a web page instead of media, a file that is a playlist, an end that is none | `Recovery`, `SourceEnd`, `PatientSource` | |

## The picture (Task 15)

`screen/VideoGeometry.kt` does what `PlayerView.kt:742-752` (fill, fit and zoom) and
`PlayerGestureHelper.kt:551-650` (the pinch) do, written anew. As there, the frame around the surface takes the
fit, and the surface alone the scale and the move.

| CloudStream | Ours | Why |
| --- | --- | --- |
| the player's view listens to the fingers, and snaps to a scale | the app does, and tells the player scale and pan | The port says so. It is one behaviour on all systems. |
| `:591-593, 605-608`: a pinch turns fit into zoom, and the scale is worked back from it | a pinch leaves the fit as it is | The scale is that of what one sees. |
| `:610-616`: the picture moves only as far as it is larger than the screen | until a quarter of it is left | The app decides how far. This is only against losing it. |
| edges between two pixels | on whole pixels | There a hair of the window's background can show. |
| a new view starts without zoom | every view gets it | Ours is made anew when the page is. |

CloudStream doesn't fit the display to the film, and has no scrubbing mode. `screen/DisplayModes.kt`,
`MeasuredRate.kt`, `PictureTimes.kt`, `FrameRateMatcher.kt`, `OpenFrameRate.kt` and `Scrubbing.kt` are our own.

## Subtitles in the player (Task 13, second part)

No code is copied. `ShiftedText.kt` has its idea, a renderer that is shown a shifted time, from NextLib's
`NextTextRenderer.kt:16-48` (`media3ext/src/main/java/io/github/anilbeesetti/nextlib/media3ext/renderer/`).

| There | Ours | Why |
| --- | --- | --- |
| CloudStream `CS3IPlayer.kt:553-563` and `CustomSubtitleDecoderFactory.kt:308-315`: the delay is taken off while a cue is decoded, and the renderer is reset from the main thread | the renderer's time is shifted, and it hears of a delay by a message | Media3 decodes text when it loads it, so what is loaded would keep the old delay. Renderers belong to the playback thread. |
| NextLib `:24-27`: a new delay counts from the next turn, for what the renderer still has | the text of the last minute is kept, and given once more | A line that is gone in the renderer never came back, and the one on screen stayed until its old end. |
| `NextTextRenderer.kt:22`: the end of the text is that of the shifted time | the renderer is always ready and always ended | With a delay of 10 s the film ended nine seconds late; text whose playlist is dead stopped the film. |
| `:22`: all of a part of the film has been read when its last text has | with a delay above zero: at once | The next part of the film waited for it. What it costs: its last lines are lost. |
| one cue a turn (Media3's `TextRenderer`) | as many as are due, 100 at most | After a jump over signs that move, 25 a second each, it would be seconds behind. |
| `:102-108`: set from any thread, for each text renderer | a message, also while paused | |
| CloudStream merges a file into the film, so one renderer shows both | `OpenSubtitles` decides: a file by our clock, or `onCues`, never both | |
| the subtitle view belongs to the activity (`CS3IPlayer.kt:1183-1240`) | `SubtitleScreen` keeps look, insets and text for every view | A surface that goes and comes back shows the same, also while paused. |

## Keys (Task 11)

`keys/` does what `CS3IPlayer.kt:1330-1385` does, written anew. From there: Android's own `MediaDrm` through
Media3's `DefaultDrmSessionManager`, one session for ClearKey with the answer made on the device, several for
Widevine, and clear parts that play without a key.

| CloudStream (`CS3IPlayer.kt`) | Ours | Why |
| --- | --- | --- |
| `:1340`: one key, its text put into the answer as the extension wrote it | all keys of the source in one answer, each looked at first; what is no key is left out | A channel may have a key each for picture and sound. One session has them all, so `setMultiSession(true)` isn't needed. |
| the stream has to name the key's ID, or a ClearKey box | any encrypted track gets the session with our keys | Many manifests name Widevine and PlayReady only, or no ID. Media3 then plays the track black, or takes it for a clear one. |
| (nothing) | a single key also stands for the ID of zeros | A stream with that names none. |
| DASH only | DASH, HLS and files | |
| `:1361`: the address that the manifest names comes before the source's | the source's comes first | Its headers, which may hold a login, are meant for that server. |
| ClearKey always from the source's keys | from a licence server, where the source has an address and no keys | |
| `:1363`: PlayReady | not | The port has no such scheme. |
| `:1337, 1359`: the headers and the interceptor with every request | not with the one for a device's first certificate | That goes to the maker of the device's DRM. |
| three more tries for a licence, whatever the server says | one more, and none after a clear no | The app has another mirror. |
| (nothing) | an HLS key that the playlist holds itself, as a `data:` address | Today's app plays those. |

## Live, and a quality that changes by itself (Task 10)

No code is copied. The two speeds are CloudStream's.

| CloudStream (`ui/player/`) | Ours | Why |
| --- | --- | --- |
| `CS3IPlayer.kt:1097-1102`, `live/LiveManager.kt:13`: every channel plays 5 s behind its end | as far behind as the stream asks for, which is three segments where it says nothing; another distance only when the app names one (`liveTargetOffsetMs`) | Five seconds are less than one segment of many channels. The player then waits for each new one. |
| `CS3IPlayer.kt:1103-1108`: 0.97 and 1.03 are the speeds to get there, as the player's fallback | the same two speeds, but on the item, and only beside an app's distance (`net/SourceFactory.kt`) | Media3 asks the fallback only when neither the item nor the stream settles it, and for HLS without server control it settles on 1 itself (`HlsMediaSource.java`, `updateLiveConfiguration`). There CloudStream's speeds do nothing. |
| `live/LiveManager.kt:54-95`: its own measure of whether one is at the end | left out, for `LiveClock.kt` (Task 6) | |
| (nothing): a playlist that doesn't say `EXT-X-INDEPENDENT-SEGMENTS` keeps its quality until the whole buffer has played | the quality changes at the next segment (`net/IndependentSegments.kt`) | On a link that got slow the buffer runs dry first. |
| (nothing): what the new quality can't show without an earlier picture is given to the decoder | left out, as is what the queue has already (`extract/HlsExtractors.kt`) | It is what makes the line above safe where a segment does start in the middle of a group of pictures. |
| (nothing): the size is what the decoder says | what the stream says, where the decoder still names the size before (`decode/PictureSizes.kt`) | The phone emulator's decoder (`c2.goldfish.h264.decoder`) named one size for a whole open while the quality changed. |

The last three have no model in CloudStream or NextLib. They are ours, over Media3's own `HlsMediaSource`,
`SampleQueue` and `MediaCodecVideoRenderer`.

## On the screen and off it (Task 14)

No code is copied. CloudStream's rules are in `CS3IPlayer.kt:636-660` (`onStop`, `onPause`, `onResume`) and
`:601-634` (`saveData`, `releasePlayer`), ours in `Presence.kt`, `AppSigns.kt` and `Playback.kt`.

| CloudStream | Ours | Why |
| --- | --- | --- |
| `:646-653`: `onPause` pauses | only `onStop` counts, a dark screen, and an activity that is gone | A paused activity can still be seen: in a small window, beside another app, under a question of Android's. |
| `:636-644`: it pauses, and nobody plays it on | the viewer's wish stays, and is held (`Wishes.isHeld`): what played goes on at the return | It doesn't know who paused, so whoever comes back has to press play. |
| `:643, 652`: `releasePlayer()` is commented out, the ExoPlayer stays | it goes after 30 s, or at once when Android is short of memory | It keeps a decoder, the buffer and the connections. A device with one decoder has none left for the next app. |
| `:655-659`: at the return a new ExoPlayer only if there is none | also if the old one has broken meanwhile, within ten seconds and before its first picture | Android cuts off the network 5 s after one leaves, and may take the decoder. Theirs shows that as an error. |
| the position is a number of the window (`:607`) | the place in the stream, and the live edge once the window has moved past it | |
| `isAudioOnlyBackground` is set by the button for it, and unset by `onResume` (`:656`) | `setBackgroundPlayback` stays as the app sets it | The port says so. |
| a pause while a call holds the sound back is one more pause | the call becomes the viewer's pause when the ExoPlayer goes or the app leaves the screen | A new ExoPlayer would ask for the sound during the call, and play over it. |

## The media session and playback in the background (Task 16)

`session/` takes no code from CloudStream, only the fact that there is a session with an ID of its own for
each player.

| CloudStream (`PlayerView.kt:636-643`) | Ours | Why |
| --- | --- | --- |
| a session around the ExoPlayer, and a new one for each | one session over every ExoPlayer and every open, with a player of ours that says what Dart is told (`SystemPlayer`) | The lock screen and a watch lose one that goes. ExoPlayer alone also says "idle" while we wait for the connection, and hasn't heard of a wrong length. |
| every player has one | only one with a title, and of two the one that was started last | A preview would take the headset's buttons from the film, or from another app's music. |
| (it stays when the app leaves the screen) | off the screen only while the service is there: for ten minutes after a pause or without a connection, one after an end with a next episode | Android 15 gives an app without a service in front no sound, so its Play would do nothing, and no other app would get the key. |
| title and picture from the stream, and Media3 fetches the picture itself | from the app; `Artwork` fetches it, small, and hands on no address | The system's log and other apps can read a session. |
| (no service: it stops in the background, or plays on until Android ends it) | `SkyPlaybackService` with Media3's notification | |

Media3's `MediaSessionService` as it is, but for three things: it is bound and not started, since that is
allowed at any time; it ends when the app is swiped away (`onTaskRemoved` would play on); and it doesn't come
back by itself after Android has ended the process (`START_STICKY`), since there is no player any more.

### `androidx/media3/exoplayer/hls/SkyHls.java`

It lies in Media3's package, for what that keeps to itself, and has none of its code: a film that is only heard loads no
picture, and on the way back the picture's loader goes to the place alone. With the next Media3 look at
`HlsSampleStreamWrapper.seekToUs`, and that `HlsMediaPeriod` still has `TimestampAdjusterProvider.reset()` apart from it:
the clock that the picture shares with the sound has to stay. `HlsPictureLoadsTest` tells.

## Links that aren't `http` (Task 20)

No code is copied, and CloudStream has no model for this: `udp:` and `rtsp:` play over Media3's own TS and RTSP
readers. What is ours lies between those and the network, for gaps that a player can't have.

| Media3 1.11.1 | Ours | Why |
| --- | --- | --- |
| `DefaultDataSource` takes `udp:` and `rtmp:` from whoever names them | the way is chosen by the app's own link and nowhere else (`net/Transport.kt`), and what lies on the device leads only there and to the web (`OnDevice`) | A page on the web must not have the device listen on a port, or talk to a camera in the viewer's home. |
| `UdpDataSource` keeps its thread and its port for up to 8 s after a stop, listens to a device's own address only, throws at a link without a port, and joins a group without saying by which network | `net/UdpSource.kt` | The next ExoPlayer couldn't have the port. `udp://@239.1.1.1:5000` is how VLC and IPTV lists write it. |
| `RtspClient`, `RtspMessageChannel`: resolves and connects on the playback thread without a limit, and never notices a broken line or a server that says nothing | `net/RtspLine.kt`, a socket whose reader connects it, with a time for each answer | It would hold up everything, or wait for ever. |
| An answer that isn't as it should be (no `CSeq`, an unknown method, a track without `rtpmap`) throws outside of its loader, and so do some questions of a server's own | every answer is read and written anew first (`RtspLine.kt`), by Media3's own parsers where only those know (`SkyRtsp.java`); a server's question never gets to Media3 | It ends the app, and any server could. |
| It takes the address of a redirect for its own, and its next line leads there | refused (`UnsupportedAddress`) | The first row's reason. |
| UDP first, and TCP after eight silent seconds | TCP first, UDP for a server that refuses it (461) | TCP gets through every router. |
| A server that falls silent is the end of the film; the end of the line is none | an end only near the end (`net/RtspSource.kt`), by the rule of `errors/SourceEnd.kt` | |
| It reads on whatever the buffer holds | a gate after each 256 KB, as `ProgressiveMediaPeriod` has one (`net/RtspSession.kt`) | A pause would fill the memory. |
| A seek within the buffer never says how much is there again; one before the first packet is forgotten | the server is asked each time, as soon as Media3 can (`RtspPeriod`) | The player would wait for ever. |

`androidx/media3/exoplayer/rtsp/SkyRtsp.java` lies in Media3's package, for what that keeps to itself. It has none of
its code. Lint warns of it (`VisibleForTests`): Media3's own builder takes no other reader of packets. `rtmp:` isn't
there: the library behind Media3's `media3-datasource-rtmp` isn't aligned for pages of 16 KB.

## Pictures on the seek bar (Task 19)

`previews/` takes no code from CloudStream, only its rules for who has some and how many. All lines are of
`ui/player/PreviewGenerator.kt`.

| CloudStream | Ours | Why |
| --- | --- | --- |
| none on a TV, for its memory (`:73-74`), and none for an encrypted playlist (`:339`) | the same, and none for DASH, torrents, a source with an interceptor, or one on this device's own servers | Each picture is a read somewhere else in the film, and these answer such a read slowly or not at all. |
| any picture that Android's reader opens | none of one larger than 1920 x 1088, none in HDR, none beside a film that is decoded in software, and none once the film's buffer had to shrink | A second decoder costs memory and processor time that the film may need, and nobody has seen yet that HDR comes out right. |
| a playlist of ten seconds or less has none (`:352`) | less than a minute | Nobody needs one to find a place in that. |
| coarse first, in rounds of 1, 2, 4 … 32 places over the whole film (`:31-32`, `:371`, `:522`), whether anybody asks or not | twelve over the whole film, and before what is left of them always the place where the finger is; then only what lies beside it | 63 pictures of a file are a lot of traffic that nobody has asked for. |
| begins with the film, and goes on while that stalls | begins once the film has 30 s ahead or a full buffer, goes on only while the film loads nothing, and ends in the middle of a picture when the film waits | The pictures must never cost the film its link. |
| `MediaMetadataRetriever`, and for a playlist each segment through one of its own; it reads with Android's own network stack | Media3's `FrameExtractor` over the open's own `SourceNetwork` (`FrameTaker.kt`, `PreviewSource.kt`) | The film's headers, cookies, DNS and proxy hold for the pictures too, and a read can be broken off. |
| tries on after an error (`:392`, `:534`) | the first error of the network ends them for the open; so do three places in a row without a picture | A host that allows one connection may throw the viewer out. |
| the nearest picture, however far away it is (`:271`) | at most a minute away, or a twentieth of the film | The port promises that. |
| keeps bitmaps, up to 63 | keeps JPEGs, 8 MB together | |

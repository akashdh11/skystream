#!/bin/bash
# mkaccept.sh MEDIA_DIR [SAMPLES_DIR] — the media the engines' acceptance suites (plan NP-00, section 7.1) play beside
#   mkmedia.sh's, made after it (much is copied from its prog.mp4) into MEDIA_DIR/accept: about 1.5 GB in one to three
#   minutes. README.md says what each file is. The video and subtitle files in SAMPLES_DIR, other people's work, are
#   copied into accept/samples.
# mkaccept.sh MEDIA_DIR check — proves the set that is there once more, a line for each file.
# mkaccept.sh MEDIA_DIR heavy | cuts | captions | containers — adds ass_heavy.mkv, about 100 MB in a minute, or cuts/ or
#   captions/, a few MB in seconds, or containers/, 19 MB in a minute, to a set made before it was in it.
# mkaccept.sh MEDIA_DIR old [VC1_DIR] — makes the set of old formats, MEDIA_DIR/accept-old, and leaves accept/
#   alone: about 220 MB in a minute. Each raw VC-1 stream in VC1_DIR (*.vc1, other people's work) goes into it as a
#   Matroska film: ffmpeg can't encode VC-1.
#
# A new set is built beside accept/, proven by accept.py, and only then put in its place: a set that is there is whole,
# and a run that fails or is stopped leaves the old one as it was.
set -euo pipefail
stop() { echo "mkaccept.sh: $1" >&2; exit 1; }
# Without this a Ctrl-C ends only the ffmpeg that is at work: it exits as if it had failed, and the script goes on.
trap 'exit 130' INT
HERE="$(cd "$(dirname "$0")" && pwd)"
[ $# = 1 ] || [ $# = 2 ] || { [ $# = 3 ] && [ "$2" = old ]; } ||
  { echo "usage: mkaccept.sh MEDIA_DIR [SAMPLES_DIR | check | heavy | cuts | captions | containers | old [VC1_DIR]]" >&2; exit 2; }
[ -d "$1" ] || stop "there is no folder $1"
M="$(cd "$1" && pwd)"; SAMPLES="${2:-}"
for tool in python3 ffmpeg ffprobe; do
  command -v $tool > /dev/null || stop "it needs $tool, which is not on the PATH"
done
for file in prog.mp4 subs_eng.srt subs_spa.srt; do
  [ -s "$M/$file" ] || stop "it needs $M/$file, which mkmedia.sh makes"
done
# What can be asked for by its name, and isn't somebody's folder.
PART=; case "$SAMPLES" in heavy | cuts | captions | containers) PART="$SAMPLES";; esac
if [ "$SAMPLES" = check ] || [ -n "$PART" ]; then
  [ -d "$M/accept" ] || stop "there is no set in $M/accept"
fi
if [ "$SAMPLES" = check ]; then
  right=0
  python3 -B "$HERE/accept.py" check "$M/accept" "$M/prog.mp4" || right=1
  [ ! -d "$M/accept-old" ] || python3 -B "$HERE/accept.py" check-old "$M/accept-old" || right=1
  exit $right
fi
SET=accept VC1=
if [ "$SAMPLES" = old ]; then
  SET=accept-old VC1="${3:-}"
  [ -z "$VC1" ] || { [ -d "$VC1" ] && VC1="$(cd "$VC1" && pwd)"; } || stop "there is no folder $VC1"
elif [ -n "$SAMPLES" ] && [ -z "$PART" ]; then
  [ -d "$SAMPLES" ] || stop "there is no folder $SAMPLES"
  SAMPLES="$(cd "$SAMPLES" && pwd)"
fi

# One run at a time. The lock is on the media folder itself: it leaves no file, and it is gone when the run and its
# last ffmpeg are, whatever ended them. A file system without locks does without.
exec 9< "$M"
python3 -c 'import fcntl, sys
try: fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)
except BlockingIOError: sys.exit("mkaccept.sh: another run is making a set in " + sys.argv[1])
except OSError: pass' "$M"
# At the end of every run, and at the start for one that was killed: the old set goes back if the run ended between the
# two renames at the bottom, and what is half made goes. OLD is a name that nobody gives to a copy of their own.
OUT="$M/$SET.building" OLD="$M/$SET.mkaccept-old"
tidy() { { [ -e "$M/$SET" ] || [ ! -e "$OLD" ] || mv "$OLD" "$M/$SET"; } && rm -rf "$OUT" "$OLD"; }
tidy
trap tidy EXIT

# An encoder is there when it encodes: a virtual Mac, say, lists VideoToolbox's and can't open them.
PICTURE="testsrc2=size=1280x720:rate=24" TONE="sine=sample_rate=48000"
encodes() { ffmpeg -nostdin -f lavfi -i "$1" -t 1 -c "${@:2}" -strict -2 -f null - > /dev/null 2>&1; }
need() { encodes "${@:2}" || stop "it needs an ffmpeg that can encode with $1"; }
# VideoToolbox where it works, the software encoders elsewhere. prog_20m.mp4 has to come out at 20 Mbit/s all the way:
# VideoToolbox falls far short of that under a ceiling, and x264 begins far above it without one.
if encodes "$PICTURE" h264_videotoolbox -b:v 2M; then
  H264="h264_videotoolbox" RATE_20M="-b:v 20M"
else
  need libx264 "$PICTURE" libx264
  H264="libx264 -preset veryfast -sc_threshold 0" RATE_20M="-b:v 22M -maxrate 22M -bufsize 22M"
fi
ff() { ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }
# The sets change places, and no signal stops the run any more: tidy would find a set on its way from one name to the
# other, take it for gone, and remove both.
swap() {
  trap '' INT TERM HUP
  [ ! -e "$M/$SET" ] || mv "$M/$SET" "$OLD"
  mv "$OUT" "$M/$SET"
  echo "done in $SECONDS s: $M/$SET, $(du -sh "$M/$SET" | cut -f1 | tr -d ' ')"
}
# What today's encoders no longer make for anybody, and old films and TV channels still are: 20 s each.
if [ "$SET" = accept-old ]; then
  for codec in mpeg1video mpeg2video mpeg4 msmpeg4 msmpeg4v2; do need $codec "$PICTURE" $codec -b:v 2M; done
  for codec in mp2 libmp3lame aac ac3; do need $codec "$TONE" $codec -b:a 192k -ac 2; done
  need dca "$TONE" dca -b:a 768k -ac 2
  for codec in adpcm_ms adpcm_ima_wav wmav1 wmav2; do need $codec "$TONE" $codec -b:a 128k -ac 2; done
  free=$(df -Pk "$M" | awk 'NR == 2 { print int($4 / 1048576) }')
  [ "$free" -ge 1 ] || stop "it needs 1 GB of free disk for $M, and there are $free"
  mkdir "$OUT"; cd "$OUT"
  # film SIZE RATE FILTERS CODEC ... FILE: testsrc2 has the time and the picture's number in its corner.
  film() {
    ff -f lavfi -i "testsrc2=size=$1:rate=$2:duration=20" -f lavfi -i "$TONE:frequency=440:duration=20" \
      -vf "${3}format=yuv420p" -ac 2 -c:v "${@:4}"
  }
  # As a TV channel sends them. 50 pictures a second become 25, woven of two moments each, the top lines first.
  TV="-g 12 -bf 2 -c:a mp2 -b:a 192k" WOVEN="interlace=scan=tff," FIELDS="-flags +ildct+ilme" WIDE="setsar=64/45,"
  film 720x576 50 "$WOVEN$WIDE" mpeg2video $FIELDS -b:v 6M -maxrate 8M -bufsize 1835k $TV mpeg2_576i.ts
  # An HD channel's colours are BT.709. The test picture is made in BT.601, so its numbers are calculated anew.
  HD="format=gbrp,scale=out_color_matrix=bt709,format=yuv420p,setparams=color_primaries=bt709:color_trc=bt709,"
  film 1920x1080 50 "$HD$WOVEN" mpeg2video $FIELDS -b:v 15M -maxrate 18M -bufsize 7M $TV mpeg2_1080i.ts
  film 720x576 25 "$WIDE" mpeg2video -b:v 5M -maxrate 8M -bufsize 1835k $TV mpeg2_576p.ts
  film 352x288 25 "" mpeg1video -b:v 1150k -maxrate 1150k -bufsize 320k $TV mpeg1.ts
  # As on a Video CD: not only the picture is MPEG-1, what holds it is too.
  ff -i mpeg1.ts -map 0 -c copy -f mpeg mpeg1.mpg
  # Films of the early 2000s. An AVI has no times, so a player has to count, B-frames or not.
  AVI="-b:v 1500k -g 100 -c:a libmp3lame -b:a 128k"
  film 640x352 25 "" mpeg4 -vtag XVID $AVI xvid.avi
  film 640x352 25 "" mpeg4 -vtag XVID -bf 2 $AVI xvid_b.avi
  python3 -B "$HERE/accept.py" pack xvid_b.avi xvid_packed.avi
  # Most tools of that time cut the sound anywhere, by its bytes.
  python3 -B "$HERE/accept.py" recut xvid.avi xvid_cut.avi 16000 miscounted
  for sound in "ac3 192 ac3" "mp2 192 mp2" "dca 768 dts"; do
    read -r encoder rate name <<< "$sound"
    ff -i xvid.avi -map 0 -c:v copy -vtag XVID -c:a $encoder -strict -2 -b:a ${rate}k one.avi
    python3 -B "$HERE/accept.py" recut one.avi xvid_cut_$name.avi $((rate * 125))
  done
  rm one.avi
  python3 -B "$HERE/accept.py" untold xvid.avi xvid_untold.avi
  python3 -B "$HERE/accept.py" broken xvid.avi xvid_broken.avi
  python3 -B "$HERE/accept.py" parts xvid.avi xvid_parts.avi 100 250
  # Sound of the 1990s and of Windows Media, which no phone and no TV decodes. Each piece is a block of it.
  for sound in adpcm_ms adpcm_ima_wav wmav1 wmav2; do
    ff -i xvid.avi -map 0 -c:v copy -vtag XVID -c:a $sound -b:a 128k xvid_$sound.avi
  done
  film 640x352 25 "" msmpeg4 -vtag DIV3 $AVI divx3_div3.avi
  film 640x352 25 "" msmpeg4 -vtag MP43 $AVI divx3_mp43.avi
  film 640x352 25 "" msmpeg4v2 -vtag MP42 $AVI divx3_mp42.avi
  # A raw stream has no times and is over in a second or two. So it comes again and again, 25 pictures a second.
  for raw in ${VC1:+"$VC1"/*.vc1}; do
    [ -f "$raw" ] || stop "$VC1 has no .vc1 file"
    name="${raw##*/}" again=""
    for _ in $(seq 40); do again="$again|$raw"; done
    ff -r 25 -i "concat:${again#|}" -f lavfi -i "$TONE:frequency=440:duration=20" -map 0:v -map 1:a -c:v copy \
      -c:a aac -b:a 128k -ac 2 -t 20 "vc1_${name%.vc1}.mkv"
  done
  # The size changes in the middle: 576p and then 1080i, as a channel's programmes do, and an AVI out of raw streams.
  ff -t 10 -i mpeg2_576p.ts -map 0 -c copy one.ts
  ff -t 10 -i mpeg2_1080i.ts -map 0 -c copy -output_ts_offset 10 two.ts
  cat one.ts two.ts > sizes.ts
  ff -t 10 -i xvid_b.avi -map 0:v -c copy -f m4v one.raw
  ff -f lavfi -i testsrc2=size=320x176:rate=25:duration=10 -c:v mpeg4 -bf 2 -b:v 800k -g 100 -f m4v two.raw
  ff -r 25 -f m4v -i "concat:one.raw|two.raw" -i xvid_b.avi -map 0:v -map 1:a -c copy -vtag XVID sizes.avi
  rm one.ts two.ts one.raw two.raw
  # And what a bad line or disc leaves of a film.
  mkdir spoiled
  for name in mpeg2_576i.ts mpeg1.ts mpeg1.mpg xvid_b.avi xvid_packed.avi divx3_*.avi vc1_*.mkv; do
    [ ! -f "$name" ] || python3 -B "$HERE/accept.py" spoil "$name" "spoiled/$name"
  done
  python3 -B "$HERE/accept.py" check-old "$OUT" || stop "the new set is wrong, so it is not put in place"
  swap
  exit
fi
# Ten minutes of a light film under many moving signs, for what drawing them costs.
heavy() {
  python3 -B "$HERE/accept.py" heavy heavy.ass
  ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=600" -f lavfi -i "$TONE:frequency=440:duration=600" \
    -i heavy.ass -map 0:v -map 1:a -map 2:s -c:v $H264 -b:v 1M -g 48 -profile:v high -pix_fmt yuv420p \
    -c:a aac -b:a 128k -ac 2 -c:s copy -metadata:s:s:0 language=eng ass_heavy.mkv
  rm heavy.ass
}
if [ "$SAMPLES" = heavy ]; then
  need aac "$TONE" aac -b:a 128k -ac 2
  mkdir "$OUT"; cd "$OUT"
  heavy
  python3 -B "$HERE/accept.py" check "$OUT" "$M/prog.mp4" ass_heavy.mkv ||
    stop "the film is wrong, so it is not put in place"
  mv ass_heavy.mkv "$M/accept/ass_heavy.mkv"
  echo "done in $SECONDS s: $M/accept/ass_heavy.mkv"
  exit
fi
# A film with an advertisement in it, as a site puts one there: on a clock of its own, and with another sound.
cuts() {
  local name size rate channels seconds
  mkdir cuts
  while read -r name size rate channels seconds; do
    ff -f lavfi -i "testsrc2=size=$size:rate=24:duration=$seconds" \
      -f lavfi -i "sine=sample_rate=$rate:frequency=440:duration=$seconds" -c:v $H264 -b:v 400k -g 48 \
      -force_key_frames "expr:gte(t,n_forced*2)" -pix_fmt yuv420p -c:a aac -b:a 96k -ac "$channels" \
      -f hls -hls_time 2 -hls_playlist_type vod -hls_segment_filename "cuts/$name%02d.ts" "cuts/$name.m3u8"
  done <<< $'film 640x360 48000 2 36\nadvert 320x180 44100 1 8'
  python3 -B "$HERE/accept.py" cuts cuts/film.m3u8 cuts/advert.m3u8 cuts/index.m3u8
  rm cuts/film.m3u8 cuts/advert.m3u8
}
if [ "$SAMPLES" = cuts ]; then
  need aac "$TONE" aac -b:a 128k -ac 2
  mkdir "$OUT"; cd "$OUT"
  cuts
  python3 -B "$HERE/accept.py" check "$OUT" "$M/prog.mp4" cuts/index.m3u8 ||
    stop "the film is wrong, so it is not put in place"
  rm -rf "$M/accept/cuts"
  mv cuts "$M/accept/cuts"
  echo "done in $SECONDS s: $M/accept/cuts"
  exit
fi
# A film with captions in its picture, as American television has them, once in each kind of segment, and neither playlist
# says a word of them, nor do the main ones over them, master.m3u8 and mp4_master.m3u8. named.m3u8 names one channel,
# none.m3u8 says that there are none, and empty.m3u8 ends before the first of them. ffmpeg can't write them, so accept.py
# puts them in. The main playlists name the codecs, as most do: a player may list its tracks by that alone.
captions() {
  local kind quality='#EXT-X-STREAM-INF:BANDWIDTH=600000,CODECS="avc1.64001e,mp4a.40.2"'
  mkdir captions
  ff -f lavfi -i "testsrc2=size=640x360:rate=24:duration=40" -c:v $H264 -b:v 400k -g 48 -bf 0 -pix_fmt yuv420p \
    -f h264 captions/plain.h264
  python3 -B "$HERE/accept.py" captions captions/plain.h264 captions/film.h264
  # A raw stream knows no times, and ffmpeg's guess is wrong from the second picture group on. They are set in a file of
  # their own: together with the sound, ffmpeg sometimes writes the segments without any.
  ff -i captions/film.h264 -c copy -bsf:v setts=ts=N/24/TB:duration=1/24/TB captions/film.mkv
  for kind in index:mpegts:ts mp4:fmp4:m4s; do
    ff -i captions/film.mkv -f lavfi -i "$TONE:frequency=440:duration=40" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 96k -ac 2 \
      -f hls -hls_time 2 -hls_playlist_type vod -hls_segment_type "$(cut -d: -f2 <<< $kind)" \
      -hls_segment_filename "captions/%02d.${kind##*:}" "captions/${kind%%:*}.m3u8"
  done
  printf '#EXTM3U\n%s,CLOSED-CAPTIONS=NONE\nindex.m3u8\n' "$quality" > captions/none.m3u8
  { printf '#EXTM3U\n#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,GROUP-ID="cc",NAME="English",LANGUAGE="en",INSTREAM-ID="CC1"\n'
    printf '%s,CLOSED-CAPTIONS="cc"\nindex.m3u8\n' "$quality"; } > captions/named.m3u8
  printf '#EXTM3U\n%s\nindex.m3u8\n' "$quality" > captions/master.m3u8
  for kind in mp4 empty; do sed "s/index/$kind/" captions/master.m3u8 > captions/${kind}_master.m3u8; done
  { sed '/05\.ts/,$d' captions/index.m3u8 | sed '$d'; echo '#EXT-X-ENDLIST'; } > captions/empty.m3u8
  rm captions/plain.h264 captions/film.{h264,mkv}
}
if [ "$SAMPLES" = captions ]; then
  need aac "$TONE" aac -b:a 128k -ac 2
  mkdir "$OUT"; cd "$OUT"
  captions
  python3 -B "$HERE/accept.py" check "$OUT" "$M/prog.mp4" captions/{index,mp4,master,mp4_master,named,none,empty,empty_master}.m3u8 ||
    stop "the film is wrong, so it is not put in place"
  rm -rf "$M/accept/captions"
  mv captions "$M/accept/captions"
  echo "done in $SECONDS s: $M/accept/captions"
  exit
fi
OPUS=libopus; encodes "$TONE" $OPUS || OPUS=opus
# One film in every container that people have, 20 s each (disc.m2ts 12 s), and its sound alone in those for sound. The
# picture is made once and small, and copied where that goes. A tone has the same pitch all the way, so the files stay
# small too.
CONTAINER_NEEDS=("AAC aac" "AC-3 ac3" "E-AC-3 eac3" "DTS dca" "TrueHD truehd" "LPCM pcm_bluray" "FLAC flac" "MP3 libmp3lame"
                 "Vorbis vorbis" "Opus $OPUS")
containers_need() {
  local name codec
  for codec in libvpx libvpx-vp9; do need $codec "$PICTURE" $codec -b:v 300k; done
  for name in "${CONTAINER_NEEDS[@]}"; do need "${name% *}" "$TONE" ${name##* } -ac 2; done
}

containers() {
  local name codec
  containers_need
  mkdir containers
  ff -f lavfi -i "testsrc2=size=640x360:rate=24:duration=20" -f lavfi -i "$TONE:frequency=440:duration=20" \
    -c:v $H264 -b:v 300k -g 48 -pix_fmt yuv420p -c:a aac -b:a 96k -ac 2 small.mp4
  # What a phone, a camera or a site made. ffmpeg puts an index into an FLV only when told to, and many have none.
  ff -i small.mp4 -c copy containers/film.mov
  ff -i small.mp4 -c copy containers/film.3gp
  # In fragments, as ffmpeg records a stream: no length in front. The second has an index in front of each fragment as well.
  ff -i small.mp4 -c copy -movflags frag_keyframe+empty_moov containers/fragments.mp4
  ff -i small.mp4 -c copy -movflags frag_keyframe+empty_moov+dash containers/indexed.mp4
  ff -i small.mp4 -c copy -flvflags add_keyframe_index containers/film.flv
  ff -i small.mp4 -c copy containers/noindex.flv
  ff -i small.mp4 -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 300k -g 48 -c:a $OPUS -b:a 96k -strict -2 \
    containers/vp9_opus.webm
  ff -i small.mp4 -c:v libvpx -deadline realtime -cpu-used 8 -b:v 300k -g 48 -c:a vorbis -b:a 96k -strict -2 \
    containers/vp8_vorbis.webm
  # A transport stream under another name, and those of a Blu-ray: packets of 192 bytes. disc.m2ts has the sounds that
  # only discs have.
  ff -i small.mp4 -c copy -f mpegts containers/stream.mp4
  M2TS="-f mpegts -mpegts_m2ts_mode 1"
  ff -i small.mp4 -c:v copy -c:a ac3 -b:a 192k $M2TS containers/ac3.m2ts
  ff -i small.mp4 -c:v copy -c:a dca -b:a 384k -strict -2 $M2TS containers/dts.m2ts
  ff -t 12 -i small.mp4 -map 0:v -map 0:a -map 0:a -map 0:a -c:v copy -c:a:0 truehd -c:a:1 pcm_bluray -sample_fmt:a:1 s16 \
    -c:a:2 eac3 -b:a:2 192k -strict -2 $M2TS containers/disc.m2ts
  ff -i small.mp4 -vn -c:a $OPUS -b:a 96k -strict -2 containers/opus.ogg
  ff -i small.mp4 -vn -c:a libmp3lame -b:a 128k -write_xing 0 -id3v2_version 0 containers/noindex.mp3
  ff -i small.mp4 -vn -c:a flac containers/tone.flac
  ff -i small.mp4 -vn -ac 1 containers/tone.wav
  ff -i small.mp4 -vn -c copy containers/tone.aac
  ff -i small.mp4 -vn -c copy containers/tone.mka
  rm small.mp4
}
if [ "$SAMPLES" = containers ]; then
  mkdir "$OUT"; cd "$OUT"
  containers
  python3 -B "$HERE/accept.py" check "$OUT" "$M/prog.mp4" containers/* || stop "a file is wrong, so none is put in place"
  rm -rf "$M/accept/containers"
  mv containers "$M/accept/containers"
  echo "done in $SECONDS s: $M/accept/containers"
  exit
fi
if encodes "$PICTURE" hevc_videotoolbox -b:v 2M; then
  HEVC="hevc_videotoolbox"
else
  need libx265 "$PICTURE" libx265
  HEVC="libx265 -x265-params log-level=error:open-gop=0:scenecut=0:min-keyint=48"
fi
if encodes "$PICTURE" hevc_videotoolbox -profile:v main10 -pix_fmt p010le -b:v 2M; then
  HEVC_10="hevc_videotoolbox -profile:v main10 -pix_fmt p010le"
else
  need "libx265 in 10 bits" "$PICTURE" libx265 -pix_fmt yuv420p10le
  HEVC_10="libx265 -preset veryfast -x265-params log-level=error -pix_fmt yuv420p10le"
fi
need "libx264 in 10 bits" "$PICTURE" libx264 -profile:v high10 -pix_fmt yuv420p10le
# sounds.mkv's tracks: title, encoder, kbit/s (none for the lossless ones).
SOUNDS=("AAC aac 192" "AC-3 ac3 192" "E-AC-3 eac3 192" "DTS dca 768" "TrueHD truehd" "FLAC flac" "Opus $OPUS 192"
        "MP3 libmp3lame 192")
for sound in "${SOUNDS[@]}"; do
  read -r _ codec rate <<< "$sound"
  need $codec "$TONE" $codec ${rate:+-b:a ${rate}k} -ac 2
done
need mp2 "$TONE" mp2 -b:a 192k -ac 2
containers_need
[[ "$(ffmpeg -hide_banner -h muxer=dash 2> /dev/null)" == *-format_options* ]] ||
  stop "it needs a newer ffmpeg: this one cannot encrypt DASH"
free=$(df -Pk "$M" | awk 'NR == 2 { print int($4 / 1048576) }')
[ "$free" -ge 3 ] || stop "it needs 3 GB of free disk for $M, and there are $free"

mkdir "$OUT" "$OUT/hls_aes" "$OUT/dash_ck1" "$OUT/dash_ck2" "$OUT/dash_20m" "$OUT/radio"; cd "$OUT"
# An APFS clone takes no room; where there are none, a copy.
clone() { cp -c "$@" 2> /dev/null || cp "$@"; }

# Made-up test keys, NP-03's two pairs and a pair for HLS. The tests read them from keys.json.
KID1=00112233445566778899aabbccddeeff KEY1=0123456789abcdef0123456789abcdef
KID2=ffeeddccbbaa99887766554433221100 KEY2=fedcba9876543210fedcba9876543210
HLS_KEY=a0a1a2a3a4a5a6a7a8a9aaabacadaeaf HLS_IV=101112131415161718191a1b1c1d1e1f
cat > keys.json <<JSON
{
  "dash_ck1": {"$KID1": "$KEY1"},
  "dash_ck2": {"$KID1": "$KEY1", "$KID2": "$KEY2"},
  "hls_aes": {"key": "$HLS_KEY", "iv": "$HLS_IV"}
}
JSON

# HEVC with 5.1 sound, a tone of its own in each channel, 60 Hz in the deep one. ffmpeg writes a Matroska file's Cues
# at its end unless told otherwise.
ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=120" \
  -f lavfi -i "aevalsrc=0.1*sin(2*PI*440*t)|0.1*sin(2*PI*550*t)|0.1*sin(2*PI*330*t)|0.1*sin(2*PI*60*t)|0.1*sin(2*PI*660*t)|0.1*sin(2*PI*880*t):c=5.1(side):s=48000:d=120" \
  -map 0:v -map 1:a -vf "noise=alls=8:allf=t+u" -c:v $HEVC -b:v 2M -maxrate 3M -bufsize 4M -g 48 -pix_fmt yuv420p \
  -c:a ac3 -b:a 448k -default_mode infer_no_subs hevc_ac3.mkv
ff -i hevc_ac3.mkv -map 0 -c:v copy -c:a eac3 -b:a 448k hevc_eac3.mkv
python3 -B "$HERE/accept.py" seekhead hevc_ac3.mkv seekhead.mkv

# prog.mp4 has a key frame every 10 s, so its copies have segments of 10 s whatever is asked for.
printf "$(sed 's/../\\x&/g' <<< "$HLS_KEY")" > hls_aes/key.bin
printf 'key.bin\nhls_aes/key.bin\n%s\n' "$HLS_IV" > keyinfo
ff -i "$M/prog.mp4" -t 120 -map 0:v:0 -map 0:a:0 -c copy -f hls -hls_time 10 -hls_playlist_type vod \
  -hls_key_info_file keyinfo -hls_segment_filename 'hls_aes/seg%03d.ts' hls_aes/index.m3u8
rm keyinfo

# ffmpeg takes one key a run, so the picture (v) and the sound (a) are packed apart, each with a manifest that
# accept.py then joins. Its words pass through a mask: a complaint about an option repeats the key.
encrypt() { # encrypt v|a KID KEY FOLDER
  ff -i "$M/prog.mp4" -t 120 -map "0:$1:0" -c copy -f dash -seg_duration 10 -use_template 1 -use_timeline 1 \
    -init_seg_name "$1-init.m4s" -media_seg_name "$1-\$Number%05d\$.m4s" \
    -format_options "encryption_scheme=cenc-aes-ctr:encryption_kid=${2}:encryption_key=${3}" "$4/$1.mpd" 2>&1 |
    sed -E 's/[0-9a-fA-F]{32}/(key)/g' >&2
}
encrypt v $KID1 $KEY1 dash_ck1
encrypt a $KID1 $KEY1 dash_ck1
clone dash_ck1/v* dash_ck2
encrypt a $KID2 $KEY2 dash_ck2
python3 -B "$HERE/accept.py" join dash_ck1/v.mpd dash_ck1/a.mpd dash_ck1/manifest.mpd $KID1 $KID1
python3 -B "$HERE/accept.py" join dash_ck2/v.mpd dash_ck2/a.mpd dash_ck2/manifest.mpd $KID1 $KID2
rm dash_ck?/[va].mpd

# 20 Mbit/s, for the buffer's budget. Segments of 4 s, 10 MB: a player that finishes the segment it is loading stays
# inside the 16 MiB that A12 allows it.
ff -f lavfi -i "testsrc2=size=1920x1080:rate=24:duration=180" -f lavfi -i "$TONE:frequency=440:duration=180" \
  -vf "noise=alls=14:allf=t+u" -c:v $H264 $RATE_20M -g 48 -profile:v high -pix_fmt yuv420p \
  -c:a aac -b:a 128k -ac 2 -movflags +faststart prog_20m.mp4
ff -i prog_20m.mp4 -map 0 -c copy -f dash -seg_duration 4 -use_template 1 -use_timeline 1 \
  -adaptation_sets "id=0,streams=v id=1,streams=a" dash_20m/manifest.mpd

# A file that was cut off: its index, in front, promises a minute, and of its bytes only the first 60 % are there.
ff -i "$M/prog.mp4" -t 60 -map 0:v:0 -map 0:a:0 -c copy -movflags +faststart whole.mp4
head -c $(($(wc -c < whole.mp4) * 6 / 10)) whole.mp4 > cut.mp4
rm whole.mp4

cat > styled.ass <<'ASS'
[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,64,&H0000FFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,3,0,2,40,40,40,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:02.00,0:00:08.00,Default,,0,0,0,,{\pos(960,200)\c&H0000FF&}Styled line one
Dialogue: 0,0:00:10.00,0:00:16.00,Default,,0,0,0,,{\an7\i1}Styled line two
ASS
ff -i "$M/prog.mp4" -i styled.ass -t 60 -map 0:v:0 -map 0:a:0 -map 1 -c copy -metadata:s:s:0 language=eng ass.mkv

heavy
cuts
captions
containers

# ffmpeg moves a .sup file's first time to 0, so it is moved back to its 2 s.
python3 -B "$HERE/accept.py" pgs pgs.sup
ff -f lavfi -i "testsrc2=size=1920x1080:rate=24:duration=14" -f lavfi -i "$TONE:frequency=440:duration=14" \
  -itsoffset 2 -i pgs.sup -map 0:v -map 1:a -map 2:s -c:v $H264 -b:v 4M -g 48 -profile:v high -pix_fmt yuv420p \
  -c:a aac -b:a 128k -ac 2 -c:s copy -metadata:s:s:0 language=eng -default_mode infer_no_subs pgs.mkv
# Its first picture as television has it. ffmpeg spoils the times of what follows, so the film ends soon.
ff -t 4.5 -i pgs.mkv -map 0 -c:v copy -c:a copy -c:s dvbsub -metadata:s:s:0 language=eng dvb.ts
python3 -B "$HERE/accept.py" srt subs_cp1251.srt

from=(-t 60 -i "$M/prog.mp4"); to=(-map 0:v:0 -c:v copy); n=0
for sound in "${SOUNDS[@]}"; do
  read -r title codec rate <<< "$sound"
  from+=(-f lavfi -i "$TONE:frequency=$((300 + n * 100)):duration=60"); n=$((n + 1))
  to+=(-map $n:a -c:a:$((n - 1)) $codec ${rate:+-b:a:$((n - 1)) ${rate}k} -metadata:s:a:$((n - 1)) title=$title)
done
ff "${from[@]}" "${to[@]}" -ac 2 -strict -2 sounds.mkv
ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=60" -f lavfi -i "$TONE:frequency=440:duration=60" \
  -vf "noise=alls=8:allf=t+u" -c:v libx264 -preset veryfast -b:v 2M -maxrate 3M -bufsize 4M -g 48 \
  -profile:v high10 -pix_fmt yuv420p10le -c:a flac -ac 2 -default_mode infer_no_subs hi10p.mkv

# The film's sound is not the first one, and of its subtitles one is forced and another the default.
printf '1\n00:00:02,000 --> 00:00:05,000\nFORCED cue 1\n\n2\n00:00:30,000 --> 00:00:33,000\nFORCED cue 2\n' > forced.srt
ff -i "$M/prog.mp4" -f lavfi -i "$TONE:frequency=300" -f lavfi -i "$TONE:frequency=500" \
  -f lavfi -i "$TONE:frequency=700" -i forced.srt -i "$M/subs_eng.srt" -i "$M/subs_spa.srt" -t 60 \
  -map 0:v:0 -map 1 -map 2 -map 3 -map 4 -map 5 -map 6 -c:v copy -c:a aac -b:a 128k -ac 2 -c:s srt \
  -metadata:s:a:0 language=eng -metadata:s:a:0 title=Commentary -disposition:a:0 comment \
  -metadata:s:a:1 language=eng -metadata:s:a:1 title=Film -disposition:a:1 default \
  -metadata:s:a:2 language=jpn -metadata:s:a:2 title=Film -disposition:a:2 0 \
  -metadata:s:s:0 language=eng -disposition:s:0 forced -metadata:s:s:1 language=eng -disposition:s:1 0 \
  -metadata:s:s:2 language=spa -disposition:s:2 default flags.mkv
rm forced.srt
ff -f lavfi -i "$TONE:frequency=440:duration=60" -c:a aac -b:a 128k -ac 2 -movflags +faststart sound.m4a
# The same tone as HLS. Its master names a sound codec and no other: by that a player knows that no picture will come.
ff -f lavfi -i "$TONE:frequency=440:duration=60" -c:a aac -b:a 128k -ac 2 -f hls -hls_time 6 -hls_playlist_type vod \
  -hls_segment_type fmp4 -hls_segment_filename radio/seg%03d.m4s -master_pl_name index.m3u8 radio/sound.m3u8
# ffmpeg 9 goes by the colours named on the pictures, older ones went by the options. VideoToolbox also writes Dolby
# Vision's metadata into every picture (NAL units of type 62), and players take the film for that; without it, it is
# plain HLG from either encoder.
ff -f lavfi -i "testsrc2=size=1920x1080:rate=24:duration=20" -f lavfi -i "$TONE:frequency=440:duration=20" \
  -vf "format=yuv420p10le,setparams=color_primaries=bt2020:color_trc=arib-std-b67:colorspace=bt2020nc:range=tv" \
  -c:v $HEVC_10 -b:v 8M -g 48 -tag:v hvc1 -color_primaries bt2020 -color_trc arib-std-b67 -colorspace bt2020nc \
  -color_range tv -bsf:v filter_units=remove_types=62 -c:a aac -b:a 128k -ac 2 -movflags +faststart hlg.mp4
# 50 pictures a second become 25, each woven from the top lines of one and the bottom lines of the next.
ff -f lavfi -i "testsrc2=size=1920x1080:rate=50:duration=60" -f lavfi -i "$TONE:frequency=440:duration=60" \
  -vf "noise=alls=6:allf=t,interlace=scan=tff,format=yuv420p" -c:v libx264 -preset veryfast -flags +ildct+ilme \
  -x264-params tff=1 -b:v 8M -maxrate 10M -bufsize 10M -g 25 -c:a mp2 -b:a 192k -ac 2 tv_1080i.ts

if [ -n "$SAMPLES" ]; then
  mkdir samples
  while IFS= read -r file; do
    name="${file##*/}"
    [ ! -e "$name" ] || continue # Our own pgs.mkv and pgs.sup, which are in the set already.
    [ ! -e "samples/$name" ] || stop "$SAMPLES has two files called $name"
    clone "$file" "samples/$name"
  done < <(find -L "$SAMPLES" -type f ! -name '.*' |
    grep -Ei '\.(mp4|mkv|webm|mov|ts|m2ts|srt|ass|ssa|vtt|sup|sub|idx)$')
  [ -n "$(ls samples)" ] || stop "$SAMPLES has no video or subtitle files"
  # The sample of DVB subtitles has neither picture nor sound, so nothing plays it: it goes under prog.mp4's.
  [ ! -e samples/dvbsubtest_filter.ts ] || ff -t 32 -i "$M/prog.mp4" -i samples/dvbsubtest_filter.ts \
    -map 0:v:0 -map 0:a:0 -map 1:s -c copy samples/dvb.ts
fi

python3 -B "$HERE/accept.py" check "$OUT" "$M/prog.mp4" || stop "the new set is wrong, so it is not put in place"
swap

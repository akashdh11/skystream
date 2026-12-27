#!/usr/bin/env bash
# broken.sh ARCHIVE WORK_DIR FILMS_DIR SECONDS: tries the decoders of build.sh with broken films, on this computer.
#
# It builds FFmpeg and our code with AddressSanitizer and UndefinedBehaviorSanitizer, once with the fast code for this
# processor and once without any, as x86_64 gets it. FILMS_DIR is what `mkaccept.sh MEDIA_DIR old` has made. Small films
# of other sizes and kinds are made here with the ffmpeg of the PATH. First each film is decoded as it is, and every
# picture has to be the one that that ffmpeg makes, the interlaced ones made whole with its "bwdif" (but for the last
# one, which has no neighbour). Every sample of the sound that is ours has to be as that ffmpeg's, or one beside it.
# Then broken.c does damage to them, for SECONDS in each of JOBS (else 6) processes for each of the two builds. What a
# sanitizer has to say is in WORK_DIR/*/said-*.txt.
set -euo pipefail

VERSION=9.1
SHA256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
JOBS=${JOBS:-6}

die() {
  echo "error: $*" >&2
  exit 1
}

[ $# = 4 ] || die "usage: $0 ARCHIVE WORK_DIR FILMS_DIR SECONDS"
here=$(cd "$(dirname "$0")" && pwd -P)
films=$(cd "$3" && pwd -P)
seconds=$4
decoders=$(sed -n 's/^DECODERS=//p' "$here/build.sh")
[ "$(shasum -a 256 "$1" | cut -d ' ' -f 1)" = "$SHA256" ] || die "$1 is not FFmpeg $VERSION as it was released"
mkdir -p "$2"
work=$(cd "$2" && pwd -P)
[ -d "$work/ffmpeg-$VERSION" ] || tar -xJf "$1" -C "$work"

if [ ! -f "$work/small/done" ]; then
  mkdir -p "$work/small"
  small() { # NAME SIZE ENCODER...
    ffmpeg -nostdin -loglevel error -y -f lavfi -i "testsrc2=size=$2:rate=25:duration=3,format=${FORMAT:-yuv420p}" \
      -c:v "${@:3}" "$work/small/$1"
  }
  small mpeg4_qpel.avi 352x288 mpeg4 -vtag XVID -b:v 700k -bf 2 -flags +qpel -g 12
  small mpeg4_laced.avi 720x576 mpeg4 -vtag DX50 -b:v 2M -bf 1 -flags +ildct+ilme -g 12
  small mpeg4_parts.avi 640x360 mpeg4 -vtag DIVX -b:v 1M -data_partitioning 1 -ps 400 -g 12
  small mpeg4_plain.mkv 176x144 mpeg4 -b:v 200k -g 12
  small mpeg4_hd.avi 1280x720 mpeg4 -vtag XVID -b:v 3M -bf 2 -g 12
  small msmpeg4v2.avi 352x240 msmpeg4v2 -b:v 700k -g 12
  small msmpeg4v3.avi 512x384 msmpeg4 -b:v 900k -g 12
  small wmv1.avi 320x240 wmv1 -b:v 600k -g 12
  small wmv2.avi 640x480 wmv2 -b:v 900k -g 12
  small h263.avi 352x288 h263 -b:v 500k -g 12
  small mpeg1.mpg 352x240 mpeg1video -b:v 1150k -bf 2 -g 12
  small mpeg2_laced.ts 720x480 mpeg2video -b:v 4M -bf 2 -flags +ildct+ilme -g 12
  FORMAT=yuv422p small mpeg2_422.ts 720x576 mpeg2video -b:v 8M -bf 2 -g 12
  heard() { # NAME RATE CHANNELS ENCODER...
    ffmpeg -nostdin -loglevel error -y -f lavfi -i "testsrc2=size=176x144:rate=25:duration=5" \
      -f lavfi -i "sine=frequency=440:sample_rate=$2:duration=5" -f lavfi -i "anoisesrc=sample_rate=$2:duration=5:amplitude=0.2:seed=1" \
      -filter_complex "[1][2]amix,aformat=channel_layouts=$3[a]" -map 0:v -map '[a]' -c:v mpeg4 -vtag XVID -b:v 100k \
      -c:a "${@:4}" "$work/small/$1"
  }
  heard sound_adpcm_ms.avi 44100 stereo adpcm_ms
  heard sound_adpcm_ms_mono.avi 22050 mono adpcm_ms -block_size 512
  heard sound_adpcm_ima.avi 48000 stereo adpcm_ima_wav
  heard sound_adpcm_ima_mono.avi 11025 mono adpcm_ima_wav -block_size 256
  heard sound_wma1.avi 44100 stereo wmav1 -b:a 128k
  heard sound_wma2.avi 44100 stereo wmav2 -b:a 160k
  heard sound_wma2_low.avi 22050 mono wmav2 -b:a 32k
  touch "$work/small/done"
fi

all=("$films"/*.avi "$films"/*.ts "$films"/*.mpg "$films"/*.mkv "$work"/small/*.*)
sanitize='-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1'
for kind in fast plain; do
  mkdir -p "$work/$kind"
  cd "$work/$kind"
  if [ ! -f configured ]; then
    own=()
    [ $kind = fast ] || own=(--disable-asm)
    "../ffmpeg-$VERSION/configure" --cc=/usr/bin/clang --disable-everything --enable-decoder="$decoders" \
      --enable-demuxer=avi,mpegts,mpegps,mpegvideo,matroska --enable-parser=mpegvideo,mpeg4video,vc1,h263 \
      --enable-protocol=file \
      --disable-autodetect --enable-pthreads --disable-programs --disable-doc --disable-avdevice --disable-avfilter \
      --disable-swresample --disable-swscale --disable-network --disable-stripping --extra-cflags="$sanitize" \
      --extra-ldflags="$sanitize" ${own[@]+"${own[@]}"} > configure.txt || { tail -20 configure.txt; die "$kind: configure"; }
    touch configured
  fi
  smooth=(libavfilter/bwdifdsp.o)
  if [ $kind = fast ] && [ "$(uname -m)" = arm64 ]; then
    smooth+=(libavfilter/aarch64/vf_bwdif_init_aarch64.o libavfilter/aarch64/vf_bwdif_neon.o)
  fi
  mkdir -p libavfilter/aarch64
  make -j "$JOBS" all "${smooth[@]}" > make.txt 2>&1 || { tail -30 make.txt; die "$kind: make"; }
  # shellcheck disable=SC2086 # The flags are several words.
  /usr/bin/clang -std=gnu17 -Wall -Wextra -Werror $sanitize -I. "-I../ffmpeg-$VERSION" -o broken "$here/broken.c" \
    "$here/sound.c" "$here/decoder.c" "$here/deinterlace.c" "$here/paint.c" "${smooth[@]}" libavformat/libavformat.a libavcodec/libavcodec.a libavutil/libavutil.a -lm
  # shellcheck disable=SC2086
  /usr/bin/clang -std=gnu17 -Wall -Wextra -Werror $sanitize -I. "-I../ffmpeg-$VERSION" -o colours "$here/colours.c" \
    "$here/paint.c" libavutil/libavutil.a -lm
  ./colours > colours.txt 2>> said-colours.txt || { sed "s/^/$kind: /" colours.txt said-colours.txt; die "$kind: the colours"; }

  : > plain.txt
  for film in "${all[@]}"; do
    case "$film" in "$films"/sizes.*) continue ;; esac # That ffmpeg makes them one size.
    # The sums of up to 400 packets, less the last pictures, which the other decoder still holds then.
    ./broken plain "$film" 2>> said-plain.txt | awk '{print $NF}' > ours.txt
    # One thread: with more, FFmpeg shows some B-frames of interlaced MPEG-4 a little wrong. And the fast code for ARM
    # rounds a few of these formats differently, so each build has its like.
    like=(-threads 1)
    [ $kind = fast ] || like+=(-cpuflags 0)
    ffmpeg -nostdin -loglevel error "${like[@]}" -i "$film" -map 0:v:0 -vf bwdif=send_frame:auto:interlaced -c:v rawvideo \
      -fps_mode passthrough -frames:v 380 -f framecrc - |
      awk '!/^#/ {print $NF}' > theirs.txt
    same=$(paste ours.txt theirs.txt | awk 'NF == 2 && $1 == $2 {n++} END {print n + 0}')
    echo "$same of $(wc -l < theirs.txt | tr -d ' ') the same: ${film##*/}" >> plain.txt
  done
  for film in "$work"/small/sound_*.avi; do
    ./broken sound "$film" 2>> said-plain.txt > ours.pcm
    like=()
    [ $kind = fast ] || like+=(-cpuflags 0)
    ffmpeg -nostdin -loglevel error ${like[@]+"${like[@]}"} -y -i "$film" -map 0:a:0 -f s16le theirs.pcm
    # That ffmpeg cuts off what is less than a sample where ours rounds. And it asks WMA for what it holds at the end,
    # which is a 20th of a second.
    python3 -I - "${film##*/}" >> plain.txt << 'EOF'
import array, sys
ours, theirs = (array.array('h', open(name, 'rb').read()) for name in ('ours.pcm', 'theirs.pcm'))
off = [abs(a - b) for a, b in zip(ours, theirs)]
print(f'{len(off)} samples, {sum(map(bool, off))} of them off by up to {max(off, default=0)}, '
      f'{len(theirs) - len(ours)} missing at the end: {sys.argv[1]}')
EOF
  done
  sed "s/^/$kind: /" plain.txt
done

[ "$seconds" -gt 0 ] || exit 0
running=() code=0
for kind in fast plain; do
  for ((n = 1; n <= JOBS; n++)); do
    # Half of them at a time: never more than JOBS at once.
    (cd "$work/$kind" && ./broken try "$((n + ${SEED:-0}))" "$seconds" "${all[@]}" > "tried-$n.txt" 2> "said-$n.txt") &
    running+=($!)
  done
  for process in "${running[@]}"; do wait "$process" || { echo "$kind: one of them has stopped"; code=1; }; done
  running=()
  sed "s/^/$kind: /" "$work/$kind"/tried-*.txt
done
said=$(cat "$work"/fast/said-*.txt "$work"/plain/said-*.txt | { grep -E 'runtime error|ERROR: AddressSanitizer|SUMMARY|^seed ' || true; } |
  sed -e "s#$work/##" -e 's/0x[0-9a-f]*/0x…/g' | sort | uniq -c | sort -rn | head -60)
[ -n "$said" ] || { echo 'The sanitizers said nothing.'; exit $code; }
echo 'What the sanitizers said, each place once:'
echo "$said"
exit 1

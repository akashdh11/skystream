#!/bin/bash
# mkparty.sh MEDIA: the films of the watch party's rows, into MEDIA/party, two minutes each.
#
#   24.mkv, 60.mkv   24 and 60 pictures a second, a key frame every 2 s
#   far.mkv          24 pictures a second, a key frame every 10 s
#   24/, 60/, far/   the same as HLS, index.m3u8
#
# At the bottom of each picture stands its number: 16 blocks from left to right, a white one, a black one, and then the
# number's 14 bits, the lowest first, white for 1. So whoever sees a picture knows its place: number / pictures a second.
set -e; mkdir -p "$1/party"; cd "$1/party"
number="drawbox=x=0:y=ih-80:w=iw:h=80:color=black:t=fill,drawbox=x=0:y=ih-80:w=80:h=80:color=white:t=fill"
for bit in {0..13}; do
  number+=",drawbox=x=$((160 + 80 * bit)):y=ih-80:w=80:h=80:color=white:t=fill:enable='bitand(n,$((1 << bit)))'"
done
film() { # NAME PICTURES-A-SECOND KEY-EVERY
  ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=1280x720:rate=$2:duration=120" \
    -f lavfi -i "sine=frequency=440:beep_factor=4:sample_rate=48000:duration=120" \
    -vf "$number,format=yuv420p" -c:v libx264 -preset veryfast -b:v 3M -maxrate 4M -bufsize 6M \
    -g $(($2 * $3)) -keyint_min $(($2 * $3)) -sc_threshold 0 -c:a aac -b:a 128k -ac 2 "$1.mkv"
  mkdir -p "$1"
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$1.mkv" -c copy -f hls -hls_time $(($3 > 6 ? $3 : 6)) \
    -hls_playlist_type vod -hls_segment_filename "$1/%03d.ts" "$1/index.m3u8"
}
film 24 24 2 & film 60 60 2 & film far 24 10 & wait

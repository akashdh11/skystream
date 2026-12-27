#!/bin/bash
# live.sh KIND SECONDS MEDIA_DIR — a real-time live HLS or DASH feed for the QoE suite; the caller stops it.
#   hls         -> MEDIA_DIR/live/index.m3u8, 4 s segments, a 24 s sliding window, with program dates
#   hls-long    -> the same with a 2-minute window
#   hls-hevc    -> hls with an HEVC picture, in MPEG-TS as well, as some channels send it; Apple's rules ask for fMP4
#   hls-ladder  -> MEDIA_DIR/live/master.m3u8: 1080p 6M, 720p 3M and 480p 1.2M in live/<height>/index.m3u8, each with
#                  its audio; 4 s segments, a 24 s window
#   dash-ladder -> MEDIA_DIR/live/manifest.mpd: the same ladder as DASH (Representations 0-2, audio 3), a timeline
# (The live TS channel needs no feed: server.py encodes one per connection at /live.ts.)
set -euo pipefail
KIND=$1; SECS=$2; M=$3
cd "$M"
CODEC=h264 SOFTWARE=libx264
[ "$KIND" != hls-hevc ] || CODEC=hevc SOFTWARE="libx265 -preset veryfast -x265-params open-gop=0:log-level=error"
ENC=${CODEC}_videotoolbox
ffmpeg -hide_banner -encoders 2>/dev/null | grep -q $ENC || ENC=$SOFTWARE
SRC=(-re -f lavfi -i "testsrc2=size=1280x720:rate=25,noise=alls=10:allf=t" -re -f lavfi -i "sine=frequency=440:sample_rate=48000")
OUT=(-c:v $ENC -b:v 3M -g 50 -force_key_frames "expr:gte(t,n_forced*2)" -c:a aac -b:a 128k -t "$SECS")
case $KIND in
  hls|hls-long|hls-hevc)
    SIZE=$([ "$KIND" = hls-long ] && echo 30 || echo 6)
    rm -rf live && mkdir -p live
    # temp_file: the playlist is written aside and renamed, so a reader never gets half of one.
    exec ffmpeg -hide_banner -loglevel error "${SRC[@]}" "${OUT[@]}" -f hls -hls_time 4 -hls_list_size "$SIZE" \
      -hls_flags delete_segments+program_date_time+temp_file -hls_segment_filename live/seg%05d.ts live/index.m3u8 ;;
  hls-ladder|dash-ladder)
    rm -rf live && mkdir -p live
    LADDER=(-re -f lavfi -i "testsrc2=size=1920x1080:rate=25,noise=alls=10:allf=t"
      -re -f lavfi -i "sine=frequency=440:sample_rate=48000"
      -filter_complex "[0:v]split=3[a][b][c];[b]scale=1280:720[b2];[c]scale=854:480[c2]")
    RUNGS=(-c:v $ENC -b:v:0 6M -maxrate:v:0 6M -b:v:1 3M -maxrate:v:1 3M -b:v:2 1200k -maxrate:v:2 1200k -g 50
      -force_key_frames "expr:gte(t,n_forced*2)" -c:a aac -b:a 128k -t "$SECS")
    if [ "$KIND" = hls-ladder ]; then
      # ffmpeg's HLS muxer writes into these, and doesn't make them.
      mkdir -p live/1080 live/720 live/480
      exec ffmpeg -hide_banner -loglevel error "${LADDER[@]}" -map "[a]" -map "[b2]" -map "[c2]" -map 1:a -map 1:a \
        -map 1:a "${RUNGS[@]}" -f hls -hls_time 4 -hls_list_size 6 -hls_flags delete_segments+temp_file \
        -master_pl_name master.m3u8 -var_stream_map "v:0,a:0,name:1080 v:1,a:1,name:720 v:2,a:2,name:480" \
        -hls_segment_filename "live/%v/seg%05d.ts" live/%v/index.m3u8
    fi
    exec ffmpeg -hide_banner -loglevel error "${LADDER[@]}" -map "[a]" -map "[b2]" -map "[c2]" -map 1:a "${RUNGS[@]}" \
      -f dash -seg_duration 4 -window_size 6 -extra_window_size 2 -use_template 1 -use_timeline 1 -streaming 0 \
      -adaptation_sets "id=0,streams=v id=1,streams=a" live/manifest.mpd ;;
  *) echo "unknown kind $KIND" >&2; exit 2 ;;
esac

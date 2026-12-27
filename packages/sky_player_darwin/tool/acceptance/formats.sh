#!/usr/bin/env bash
# Makes the short films of integration_test/formats_test.dart, one for each way
# a film may be packed, out of the origin's own prog.mp4, and those of
# pictures_test.dart, and HLS for hls_test.dart and live_test.dart. About 200 MB
# in tool/qoe/media/formats, which git ignores.
# What is there already stays.
set -euo pipefail

media=$(cd "$(dirname "$0")/../../../.." && pwd)/tool/qoe/media
films=$media/formats
mkdir -p "$films"

# make NAME OPTION...
make() {
  local name=$1 part=$films/part.${1##*.}
  shift
  [ ! -s "$films/$name" ] || return 0
  ffmpeg -hide_banner -loglevel error -y -ss 60 -t 30 -i "$media/prog.mp4" -map 0:v:0 -map 0:a:0 \
    -vf scale=1280:720 -g 48 "$@" "$part"
  mv "$part" "$films/$name"
}

h264=(-c:v libx264 -preset veryfast -b:v 2M -pix_fmt yuv420p)
hevc=(-c:v hevc_videotoolbox -b:v 2M)
make h264_aac.mov "${h264[@]}" -c:a aac
make h264_aac.flv "${h264[@]}" -c:a aac
make h264_ac3.ts "${h264[@]}" -c:a ac3
make h264_mp3.avi "${h264[@]}" -bf 0 -c:a libmp3lame
make hevc_hev1.mp4 "${hevc[@]}" -tag:v hev1 -c:a aac
make hevc_main10.mkv "${hevc[@]}" -profile:v main10 -pix_fmt p010le -c:a aac
make vp9_opus.webm -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -row-mt 1 -b:v 2M -pix_fmt yuv420p -c:a libopus
make vp8_opus.webm -c:v libvpx -deadline realtime -cpu-used 8 -b:v 2M -pix_fmt yuv420p -c:a libopus
make av1_opus.mkv -c:v libsvtav1 -preset 12 -b:v 2M -pix_fmt yuv420p10le -c:a libopus
make xvid_mp3.avi -c:v mpeg4 -vtag XVID -b:v 2M -pix_fmt yuv420p -c:a libmp3lame
make mpeg2_mp2.mpg -c:v mpeg2video -b:v 4M -pix_fmt yuv420p -c:a mp2
make wmv2_wma.wmv -c:v wmv2 -b:v 3M -pix_fmt yuv420p -c:a wmav2

# With lines in a style of its own, and the font for them, as a Mac has it.
if [ ! -s "$films/fonts.mkv" ]; then
  printf '%s\n' '[Script Info]' 'ScriptType: v4.00+' 'PlayResX: 1280' 'PlayResY: 720' '' '[V4+ Styles]' \
    'Format: Name, Fontname, Fontsize, Alignment, MarginV' 'Style: Default,Georgia,48,2,40' '' '[Events]' \
    'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text' \
    'Dialogue: 0,0:00:00.00,0:00:30.00,Default,,0,0,0,,With its own font' > "$films/part.ass"
  ffmpeg -hide_banner -loglevel error -y -t 30 -i "$media/prog.mp4" -i "$films/part.ass" \
    -map 0:v:0 -map 0:a:0 -map 1 -c copy -attach /System/Library/Fonts/Supplemental/Georgia.ttf \
    -metadata:s:t mimetype=application/x-truetype-font "$films/part.mkv"
  mv "$films/part.mkv" "$films/fonts.mkv"
  rm "$films/part.ass"
fi

# HLS in MPEG-TS with a picture that AVPlayer doesn't take from there, a minute
# each: index.m3u8 is the bare list of segments, and master.m3u8 names the codecs.
make_hls() {
  local name=$1 part=$films/part.hls
  shift
  [ ! -s "$films/$name/index.m3u8" ] || return 0
  rm -rf "$part"
  mkdir "$part"
  ffmpeg -hide_banner -loglevel error -y -ss 60 -t 60 -i "$media/prog.mp4" -map 0:v:0 -map 0:a:0 \
    -vf scale=1280:720 -g 48 "$@" -c:a aac -b:a 128k -ac 2 -f hls -hls_time 6 -hls_playlist_type vod \
    -hls_segment_filename "$part/seg%03d.ts" "$part/index.m3u8"
  printf '%s\n' '#EXTM3U' "#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1280x720,CODECS=\"$codec,mp4a.40.2\"" \
    index.m3u8 > "$part/master.m3u8"
  mv "$part" "$films/$name"
}
codec=hvc1.1.6.L93.B0 make_hls hevc_ts "${hevc[@]}"
codec=mp2v.61 make_hls mpeg2_ts -c:v mpeg2video -b:v 4M -pix_fmt yuv420p

# The first of them with lines in parts. Its own clock begins at 1.4 s, and each part of the lines says so. Line i is
# due i * 1.5 s behind the film's beginning, for a second.
if [ ! -s "$films/hevc_lines/master.m3u8" ]; then
  rm -rf "$films/part.lines"
  mkdir "$films/part.lines"
  python3 -I - "$films/part.lines" <<'PY'
import pathlib, sys

folder = pathlib.Path(sys.argv[1])


def at(ms):
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02}.{ms % 1000:03}"


playlist = ["#EXTM3U", "#EXT-X-VERSION:3", "#EXT-X-TARGETDURATION:6", "#EXT-X-PLAYLIST-TYPE:VOD"]
lines = [(begin, begin + 1000, i) for i, begin in enumerate(range(0, 60000, 1500))]
for part in range(10):
    first, last = part * 6000, part * 6000 + 6000
    cues = [f"{at(a)} --> {at(b)}\nLine {i}\n" for a, b, i in lines if a < last and b > first]
    text = "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:126000,LOCAL:00:00:00.000\n\n" + "\n".join(cues)
    (folder / f"es{part}.vtt").write_text(text)
    playlist += ["#EXTINF:6.0,", f"es{part}.vtt"]
(folder / "es.m3u8").write_text("\n".join([*playlist, "#EXT-X-ENDLIST", ""]))
(folder / "master.m3u8").write_text(
    "#EXTM3U\n"
    '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="Lines",LANGUAGE="es",AUTOSELECT=YES,URI="es.m3u8"\n'
    '#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1280x720,CODECS="hvc1.1.6.L93.B0,mp4a.40.2",SUBTITLES="s"\n'
    "../hevc_ts/index.m3u8\n"
)
PY
  mv "$films/part.lines" "$films/hevc_lines"
fi

# Two minutes that change their colour every ten seconds, with a white band along
# the top: a picture of it says from where it is, and whether it is upright.
if [ ! -s "$films/colours.mp4" ]; then
  colours=(0xff0000 0x00c000 0x0000ff 0xffff00 0xff00ff 0x00ffff 0x000000 0x808080 0xff8000 0x8000ff 0x005000 0xffa0c0)
  parts='' names=''
  for i in "${!colours[@]}"; do
    parts+="color=c=${colours[i]}:s=640x360:r=24:d=10[c$i];" names+="[c$i]"
  done
  ffmpeg -hide_banner -loglevel error -y -f lavfi \
    -i "$parts$names concat=n=${#colours[@]},drawbox=h=60:color=white:t=fill,format=yuv420p" \
    -f lavfi -i "sine=frequency=330:duration=$((${#colours[@]} * 10))" \
    -c:v libx264 -preset veryfast -g 48 -c:a aac -shortest "$films/part.mp4"
  mv "$films/part.mp4" "$films/colours.mp4"
fi
# As a phone films it that is held upright: the file says how to turn it.
if [ ! -s "$films/turned.mp4" ]; then
  ffmpeg -hide_banner -loglevel error -y -display_rotation 90 -i "$films/colours.mp4" -c copy "$films/part.mp4"
  mv "$films/part.mp4" "$films/turned.mp4"
fi
# Seventy minutes in 42 MB: from a server without ranges AetherEngine reads a
# film piece by piece only above 32 MB, and this one comes faster than AVPlayer
# opens.
if [ ! -s "$films/light.mp4" ]; then
  ffmpeg -hide_banner -loglevel error -y -stream_loop 34 -i "$films/colours.mp4" -c copy -movflags +faststart \
    "$films/part.mp4"
  mv "$films/part.mp4" "$films/light.mp4"
fi
# The origin's DASH film with subtitles in two languages, in parts of six seconds.
# Their lines overlap, and one that lasts from a part into the next is in both, as
# packagers write it.
if [ ! -s "$films/lines/manifest.mpd" ]; then
  rm -rf "$films/part.lines"
  mkdir "$films/part.lines"
  python3 -I - "$media/dash/manifest.mpd" "$films/part.lines" <<'PY'
import pathlib, re, sys

manifest, folder = map(pathlib.Path, sys.argv[1:])


def at(ms):
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02}.{ms % 1000:03}"


text = re.sub(r'(initialization|media)="', r'\1="../../dash/', manifest.read_text())
own = ""
for language, word in (("es", "Line"), ("fr", "Ligne")):
    lines = [(begin, begin + 3000, f"{word} {i}") for i, begin in enumerate(range(0, 600000, 1500))]
    for part in range(100):
        begin, end = part * 6000, part * 6000 + 6000
        cues = [f"{at(a)} --> {at(b)}\n{line}\n" for a, b, line in lines if a < end and b > begin]
        (folder / f"{language}{part + 1:05}.vtt").write_text("WEBVTT\n\n" + "\n".join(cues))
    own += (
        f'<AdaptationSet id="{language}" contentType="text" mimeType="text/vtt" lang="{language}">'
        f'<Representation id="{language}" bandwidth="400"><SegmentTemplate timescale="1000" duration="6000"'
        f' media="{language}$Number%05d$.vtt" startNumber="1"/></Representation></AdaptationSet>'
    )
(folder / "manifest.mpd").write_text(text.replace("</Period>", own + "</Period>"))
PY
  mv "$films/part.lines" "$films/lines"
fi
# Forty seconds of DASH that were a piece of something longer: all their times
# begin at 100 s, and the manifest says so. The picture and the sound are a file
# each, line i is in a part of its own at i * 2 s, and nobody speaks from 8 to 18 s.
if [ ! -s "$films/later/manifest.mpd" ]; then
  rm -rf "$films/part.later"
  mkdir "$films/part.later"
  for kind in v a; do
    ffmpeg -hide_banner -loglevel error -y -t 40 -i "$films/colours.mp4" -map "0:$kind:0" -c copy \
      -output_ts_offset 100 -avoid_negative_ts disabled -frag_duration 2000000 \
      -movflags +frag_keyframe+empty_moov+default_base_moof+frag_discont "$films/part.later/$kind.mp4"
  done
  python3 -I - "$films/part.later" <<'PY'
import pathlib, sys

folder = pathlib.Path(sys.argv[1])


def at(s):
    return f"00:{s // 60:02}:{s % 60:02}.000"


def track(kind, what, codecs):
    return (
        f'<AdaptationSet contentType="{what.split("/")[0]}" mimeType="{what}"><Representation id="{kind}" '
        f'bandwidth="200000" codecs="{codecs}"><BaseURL>{kind}.mp4</BaseURL>'
        '<SegmentBase timescale="1000" presentationTimeOffset="100000"/></Representation></AdaptationSet>'
    )


for i in range(20):
    line = "" if 4 <= i < 9 else f"{at(100 + 2 * i)} --> {at(102 + 2 * i)}\nLine {i}\n"
    (folder / f"es{i}.vtt").write_text("WEBVTT\n\n" + line)
(folder / "manifest.mpd").write_text(
    '<?xml version="1.0"?>\n<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" minBufferTime="PT2S" '
    'mediaPresentationDuration="PT40S" profiles="urn:mpeg:dash:profile:full:2011"><Period>'
    + track("v", "video/mp4", "avc1.64001e")
    + track("a", "audio/mp4", "mp4a.40.2")
    + '<AdaptationSet contentType="text" mimeType="text/vtt" lang="es"><Representation id="es" bandwidth="100">'
    '<SegmentTemplate timescale="1" duration="2" startNumber="0" presentationTimeOffset="100" '
    'media="es$Number$.vtt"/></Representation></AdaptationSet></Period></MPD>\n'
)
PY
  mv "$films/part.later" "$films/later"
fi

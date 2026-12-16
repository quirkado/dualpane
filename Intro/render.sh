#!/bin/bash
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

if [[ $# != 1 || "$1" != /*.mp4 ]]; then
    echo 'Usage: ./render.sh /absolute/path/DualPane-Intro.mp4' >&2
    exit 2
fi
output="$1"
if [[ -e "$output" ]]; then
    echo "Choose a new filename. File already exists: $output" >&2
    exit 2
fi
cd "$(dirname "$0")"
scratch="$(mktemp -d "$(dirname "$output")/.dualpane-render.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

swiftc -O Interface.swift Renderer.swift main.swift -o "$scratch/render"
python3 music.py "$scratch/music.wav"
"$scratch/render" | ffmpeg -hide_banner -loglevel warning -stats \
    -f rawvideo -pixel_format bgra -video_size 1920x1080 -framerate 30 -i pipe:0 \
    -i "$scratch/music.wav" -map 0:v:0 -map 1:a:0 \
    -vf 'scale=out_color_matrix=bt709,format=yuv420p' \
    -c:v libx264 -preset veryfast -crf 17 -colorspace bt709 -color_trc bt709 -color_primaries bt709 \
    -af volume=4dB -c:a aac -b:a 256k -movflags +faststart "$scratch/intro.mp4"

ffprobe -v error -show_streams -show_format -of json "$scratch/intro.mp4" | python3 -c '
import json, sys
m = json.load(sys.stdin)
v, a = m["streams"]
assert (v["width"], v["height"], v["r_frame_rate"], int(v["nb_frames"])) == (1920, 1080, "30/1", 900)
assert a["codec_name"] == "aac" and a["channels"] == 2
assert abs(float(m["format"]["duration"]) - 30.0) < 0.001
'
mv -n "$scratch/intro.mp4" "$output"
if [[ -e "$scratch/intro.mp4" ]]; then
    echo "Output appeared while rendering. Existing file preserved: $output" >&2
    exit 1
fi

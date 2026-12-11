#!/bin/bash
# Run build.sh first. This offline export never launches or stops the desktop app.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p dist
clang -O3 script/x/Cue.c -o .build/x/cue
.build/x/cue > .build/x/score.f32
.build/x/film | ffmpeg -nostdin -loglevel error -stats_period 5 -stats -y \
  -f rawvideo -pixel_format bgra -video_size 2880x1620 -framerate 30 -i pipe:0 \
  -f f32le -ar 48000 -ac 2 -i .build/x/score.f32 \
  -map 0:v -map 1:a \
  -vf 'scale=1920:1080:out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd+full_chroma_int,setsar=1,format=yuv420p' \
  -c:v libx264 -preset medium -crf 15 -maxrate 16M -bufsize 16M -profile:v high -level:v 4.1 \
  -g 60 -keyint_min 30 -colorspace bt709 -color_trc bt709 -color_primaries bt709 \
  -af volume=1.7dB -c:a aac -b:a 224k -ar 48000 -ac 2 \
  -metadata title="Aetheria — An interactive wallpaper for Mac" \
  -movflags +faststart .build/x/final.mp4
test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 .build/x/final.mp4)" = 768
cp .build/x/final.mp4 dist/Aetheria-X.mp4

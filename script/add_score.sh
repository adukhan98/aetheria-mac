#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
clang -O3 script/Score.c -o .build/score
.build/score > .build/score.raw
ffmpeg -n -v error -i dist/Aetheria.mp4 -f f32le -ar 48000 -ac 2 -i .build/score.raw \
  -map 0:v -map 1:a -c:v copy -c:a aac -b:a 256k -movflags +faststart \
  -metadata title="Aetheria — A Flight at Dusk" "dist/Aetheria - Showcase.mp4"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/x
cp Art/Lake.png Art/Day.png Art/Dusk.png Art/World.metal .build/x/
swiftc -module-cache-path "$PWD/.swift-cache" -O Sources/Aetheria/{Scene,Flock,Murmuration,Light,Renderer}.swift script/x/main.swift -o .build/x/film

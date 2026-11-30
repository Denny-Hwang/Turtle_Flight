#!/usr/bin/env bash
# Render the bundled detail textures into TurtleFlight/Textures/
# (benchmark/PLAN.md B5, loaded by `TerrainDetail`).
#
#   bash scripts/textures/build_textures.sh
#
# Pure noise maths in scripts/textures/render_textures.swift — no source
# images — so it is safe to regenerate anywhere (CI, agents), like
# scripts/audio/build_audio.sh.
set -euo pipefail
cd "$(dirname "$0")/../.."

WORK=build/textures
OUT=TurtleFlight/Textures
mkdir -p "$WORK" "$OUT"
swiftc -O scripts/textures/render_textures.swift -o "$WORK/render"
rm -f "$OUT"/*.png
"$WORK/render" "$OUT"
du -sh "$OUT"

#!/usr/bin/env bash
# Render every drink at six fill levels, detached. Log and PNGs in ~/beerwithme-renders.
set -u
OUT="$HOME/beerwithme-renders"; mkdir -p "$OUT"
cd "$(dirname "$0")/../.."
exec "$HOME/.venvs/blender/bin/python" tools/render/glasses.py "$OUT" --samples 40 --size 600x800 >> "$OUT/render.log" 2>&1

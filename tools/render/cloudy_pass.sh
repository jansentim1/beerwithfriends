#!/usr/bin/env bash
# After the real batch: the pale cloudy drinks again (translucent now), then export.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE" ]; do sleep 60; done
rm -f "$OUT"/witbier_*.png "$OUT"/babymilk_*.png
export GLASS_REAL=1 GLASS_LIGHT=1.2
"$PY" tools/render/glasses.py "$OUT" --drinks witbier,babymilk --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks witbier --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE2"
tools/notify.sh -t "Renders" "Witbier en babymelk opnieuw; echte set compleet en geexporteerd."

#!/usr/bin/env bash
# After the cloudy pass: the wines again (lighter red, see-through rosé), then export.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE2" ]; do sleep 60; done
rm -f "$OUT"/red_*.png "$OUT"/rose_*.png "$OUT"/wine_*.png
export GLASS_REAL=1 GLASS_LIGHT=1.2
"$PY" tools/render/glasses.py "$OUT" --drinks red,rose,wine --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE3"
tools/notify.sh -t "Renders" "Wijnen opnieuw; echte set compleet en geexporteerd (DONE3)."

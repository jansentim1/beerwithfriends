#!/usr/bin/env bash
# After the final pass: rum and Jägermeister again without bubbles, export, DONE2.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE" ]; do sleep 30; done
export GLASS_REAL=1 GLASS_LIGHT=1.2
rm -f "$OUT"/rum_*.png "$OUT"/jagermeister_*.png
"$PY" tools/render/glasses.py "$OUT" --drinks rum,jagermeister --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE2"
tools/notify.sh -t "Renders" "Rum en Jägermeister zonder bubbels; set geexporteerd (DONE2)."

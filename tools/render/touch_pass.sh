#!/usr/bin/env bash
# After the final pass: the dark drinks again (hue-true absorption, no bubbles in rum and Jägermeister), export, DONE2.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE" ]; do sleep 30; done
export GLASS_REAL=1 GLASS_LIGHT=1.2
rm -f "$OUT"/rum_*.png "$OUT"/jagermeister_*.png "$OUT"/cola_*.png "$OUT"/salmari_*.png
"$PY" tools/render/glasses.py "$OUT" --drinks rum,jagermeister,cola,salmari --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE2"
tools/notify.sh -t "Renders" "Donkere drankjes opnieuw; set geexporteerd (DONE2)."

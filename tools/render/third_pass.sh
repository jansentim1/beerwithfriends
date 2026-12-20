#!/usr/bin/env bash
# Third pass after the pale pass: the stein (its body was off-axis) and the
# brown liquids that came out reddish. Then export again and ping.
set -u
OUT="$HOME/beerwithme-renders"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE2" ]; do sleep 60; done
FIX="stein,whisky,pint,ipa,special,cognac"
for d in ${FIX//,/ }; do rm -f "$OUT/${d}_"*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks "$FIX" --samples 40 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 360 > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE3"
tools/notify.sh -t "Renders" "Derde pas klaar (stein en bruine dranken). Alles geëxporteerd."

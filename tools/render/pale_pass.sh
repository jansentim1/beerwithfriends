#!/usr/bin/env bash
# Second pass for the pale drinks: the dark studio (right for stout and red)
# turns white wine and witbier olive. Re-render them in a lighter studio once
# the main batch and its export are done, then export again.
set -u
OUT="$HOME/beerwithme-renders"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE" ]; do sleep 60; done
PALE="witbier,blond,tripel,white,rose,bubbles,gin,jenever,gintonic,margarita,tequila,sambuca,vodka,limoncello,water,cocktail,mojito,babymilk"
for d in ${PALE//,/ }; do rm -f "$OUT/${d}_"*.png; done
GLASS_WORLD=0.55 GLASS_LIGHT=1.4 "$PY" tools/render/glasses.py "$OUT" --drinks "$PALE" --samples 40 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 360 > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE2"
tools/notify.sh -t "Renders" "Lichte drankjes opnieuw gerenderd en geëxporteerd. Alles klaar voor commit en build."

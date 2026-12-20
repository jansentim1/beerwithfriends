#!/usr/bin/env bash
# Last stretch of the photo-real set: the drinks still missing plus the ones
# re-tuned while reviewing (clear spirits tinted, rum and cognac clear amber,
# cola dense see-through), then the witbier head frame, then export.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
export GLASS_REAL=1 GLASS_LIGHT=1.2
for d in spritz gintonic mojito margarita tequila sambuca vodka jagermeister salmari limoncello water cola babymilk rum cognac gin jenever; do rm -f "$OUT"/${d}_*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks spritz,gintonic,mojito,margarita,tequila,sambuca,vodka,jagermeister,salmari,limoncello,water,cola,babymilk,rum,cognac,gin,jenever --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks witbier --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE"
tools/notify.sh -t "Renders" "Echte set compleet en geexporteerd. Klaar voor commit en build."

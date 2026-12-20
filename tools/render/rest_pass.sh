#!/usr/bin/env bash
# Second half of the photo-real set: everything that is not a beer (white studio
# for light through the glass), plus witbier and baby milk again (translucent
# pale bodies) and the witbier head frame. Then export the whole set ungraded.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
rm -f "$OUT"/DONE "$OUT"/DONE2 "$OUT"/DONE3
export GLASS_REAL=1 GLASS_LIGHT=1.2
rm -f "$OUT"/witbier_*.png "$OUT"/babymilk_*.png
for d in red white rose orange bubbles wine whisky rum gin jenever cognac cocktail spritz gintonic mojito margarita tequila sambuca vodka jagermeister salmari limoncello water cola babymilk; do rm -f "$OUT"/${d}_*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks red,white,rose,orange,bubbles,wine,whisky,rum,gin,jenever,cognac,cocktail,spritz,gintonic,mojito,margarita,tequila,sambuca,vodka,jagermeister,salmari,limoncello,water,cola,babymilk,witbier --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks witbier --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE"
tools/notify.sh -t "Renders" "Echte set compleet en geexporteerd. Klaar voor commit en build."

#!/usr/bin/env bash
# Condensation flattened against the wall and foam clamped inside the rim
# (Tim, 2026-12-21: "die bubbels uit het glas is lelijk"): re-render every
# drink that sweats or carries a head, the thick-head frames, export, ping.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
export GLASS_REAL=1 GLASS_LIGHT=1.2
DRINKS="pils,blond,tripel,ipa,pint,stein,special,stout,witbier,white,rose,bubbles,water,gintonic,mojito,cola,vodka,limoncello,margarita"
for d in ${DRINKS//,/ }; do rm -f "$OUT"/${d}_*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks "$DRINKS" --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks pils,blond,tripel,ipa,stout,special,pint,stein,witbier --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE5"
tools/notify.sh -t "Renders" "Condens plat tegen het glas, schuim binnen de rand: 123 frames opnieuw gerenderd en geexporteerd. Klaar voor commit en build."

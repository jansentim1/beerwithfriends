#!/usr/bin/env bash
# Dutch pils glasses and more foam (Tim, 2026-12-21: "ik wil meer schuim, een
# fluitje en een vaasje, dit lijkt op een plastic stadion bierglas"): every beer
# again (the vaasje replaces the tapered pils cup, the fluitje is new, every
# head is two fingers and domed), the thick-head frames at 1.6, export, ping.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
export GLASS_REAL=1 GLASS_LIGHT=1.2
BEERS="pils,fluitje,witbier,blond,tripel,ipa,stout,special,pint,stein"
for d in ${BEERS//,/ }; do rm -f "$OUT"/${d}_*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks "$BEERS" --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=1.6 "$PY" tools/render/glasses.py "$OUT" --drinks "$BEERS" --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE6"
tools/notify.sh -t "Renders" "Vaasje, fluitje en dikke schuimkragen: 70 bierframes gerenderd en geexporteerd. Klaar voor commit en build."

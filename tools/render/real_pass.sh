#!/usr/bin/env bash
# The photo-real set: HDRI studio, physical liquid colours (BJCP SRM through the
# olfarve spectral model), bubble heads, bubbles, condensation. Renders every
# drink at six levels plus the thick-head frame per beer, exports ungraded.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
mkdir -p "$OUT"; cd "$REPO"
export GLASS_REAL=1 GLASS_LIGHT=1.2
"$PY" tools/render/glasses.py "$OUT" --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks pils,witbier,blond,tripel,ipa,stout,special,pint,stein --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE"
tools/notify.sh -t "Renders" "Echte set klaar en geexporteerd. Klaar voor commit en build."

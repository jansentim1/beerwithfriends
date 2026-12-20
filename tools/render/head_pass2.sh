#!/usr/bin/env bash
# The thick-head frames for the beers in the photo-real style (the first batch
# was stopped before it reached them), then export and DONE3.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
export GLASS_REAL=1 GLASS_LIGHT=1.2
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks pils,blond,tripel,ipa,stout,special,pint,stein --levels 1 --samples 32 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE3"

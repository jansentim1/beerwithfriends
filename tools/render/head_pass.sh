#!/usr/bin/env bash
# The thick-head frame per beer for the pour (foam twice as tall), then export.
set -u
OUT="$HOME/beerwithme-renders"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
GLASS_HEAD=2.0 "$PY" tools/render/glasses.py "$OUT" --drinks pils,witbier,blond,tripel,ipa,stout,special,pint,stein --levels 1 --samples 40 --size 600x800 --suffix h >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE4"

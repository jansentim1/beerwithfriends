#!/usr/bin/env bash
# After the batch: re-render the drinks listed in $OUT/REDO (ids, space separated,
# written while reviewing the batch), then export the whole set again.
set -u
OUT="$HOME/beerwithme-renders/real"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while [ ! -f "$OUT/DONE" ]; do sleep 60; done
LIST=$(tr ' ' '\n' < "$OUT/REDO" | grep -v '^$' | sort -u | paste -sd,)
export GLASS_REAL=1 GLASS_LIGHT=1.2
for d in ${LIST//,/ }; do rm -f "$OUT"/${d}_*.png; done
"$PY" tools/render/glasses.py "$OUT" --drinks "$LIST" --samples 32 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 320 --no-grade > "$OUT/export.log" 2>&1
date -u +%FT%TZ > "$OUT/DONE2"
tools/notify.sh -t "Renders" "Herstelpas klaar ($LIST); set geexporteerd (DONE2)."

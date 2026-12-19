#!/usr/bin/env bash
# After the render batch: render whatever the catalogue gained since it started,
# export everything into App/Resources/Glasses.xcassets and ping Tim. Detached.
set -u
OUT="$HOME/beerwithme-renders"; REPO="$HOME/beerwithme"; PY="$HOME/.venvs/blender/bin/python"
cd "$REPO"
while pgrep -f "glasses.py $OUT" > /dev/null; do sleep 60; done
"$PY" tools/render/glasses.py "$OUT" --samples 40 --size 600x800 >> "$OUT/render.log" 2>&1
"$PY" tools/render/export_assets.py "$OUT" --width 360 > "$OUT/export.log" 2>&1
n=$(ls "$OUT"/*.png 2>/dev/null | wc -l)
sets=$(ls -d App/Resources/Glasses.xcassets/glass-*-*.imageset 2>/dev/null | wc -l)
date -u +%FT%TZ > "$OUT/DONE"
tools/notify.sh -t "Renders" "Glazen gerenderd: $n frames, $sets imagesets in de asset-catalogus. Klaar voor commit en build."

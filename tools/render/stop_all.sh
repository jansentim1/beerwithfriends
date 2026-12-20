#!/usr/bin/env bash
# Stop every render pass and the renderer (kept in a file so the pattern never matches the caller).
pkill -f "render/(real|cloudy|wine|rest|fix|final|touch)_pass.sh"; sleep 0.5
pkill -f "render/glasses.py" && echo stopped || echo "nothing running"

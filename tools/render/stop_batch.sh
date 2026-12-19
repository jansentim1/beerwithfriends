#!/usr/bin/env bash
# Stop a running render batch (kept in a file so the pattern never matches the caller).
pkill -f "render/glasses.py" && echo stopped || echo "nothing running"

#!/bin/sh
# ARTHA one-window launcher (macOS / Linux).
# Run with:  sh start-artha.sh   (or ./start-artha.sh)
cd "$(dirname "$0")/backend" || exit 1

echo "=========================================================="
echo "  ARTHA - Personal Finance App"
echo "  1. Wait for 'Application startup complete.'"
echo "  2. Open your browser at:  http://localhost:8000"
echo "  3. Keep this window OPEN. Press Ctrl+C to stop."
echo "=========================================================="

python3 -m uvicorn app.main:app

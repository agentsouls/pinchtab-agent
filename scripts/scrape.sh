#!/bin/bash
# pinchtab-agent — scrape clean text from any URL
# Usage: ./scripts/scrape.sh https://example.com
# Usage: ./scripts/scrape.sh https://github.com/trending

set -e
URL="${1:?Usage: scrape.sh <url>}"
PORT="${PINCHTAB_PORT:-9867}"
BASE="http://localhost:$PORT"

# Check server
curl -s "$BASE/" | grep -q '"status":"ok"' || { echo "PinchTab not running. Start with: pinchtab serve --port $PORT"; exit 1; }

# Launch instance
INST=$(curl -s -X POST "$BASE/instances/launch" \
  -H "Content-Type: application/json" \
  -d '{"name":"scraper","mode":"headless"}' | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")

# Open tab
TAB_RESP=$(curl -s -X POST "$BASE/instances/$INST/tabs/open" \
  -H "Content-Type: application/json" \
  -d "{\"url\":\"$URL\"}")
TAB=$(echo "$TAB_RESP" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('tabId', d.get('id','')))")

if [ -z "$TAB" ]; then
  echo "Failed to open tab: $TAB_RESP" >&2
  exit 1
fi

# Wait for load
sleep 2

# Extract text
curl -s "$BASE/tabs/$TAB/text"

# Cleanup
curl -s -X DELETE "$BASE/instances/$INST" > /dev/null

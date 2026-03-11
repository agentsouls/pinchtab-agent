#!/bin/bash
# pinchtab-agent — bulk scrape multiple URLs in parallel
# Usage: ./scripts/bulk.sh urls.txt [output_dir]
# urls.txt: one URL per line

URLS_FILE="${1:?Usage: bulk.sh <urls-file> [output-dir]}"
OUT_DIR="${2:-./output}"
PORT="${PINCHTAB_PORT:-9867}"
BASE="http://localhost:$PORT"
MAX_PARALLEL="${MAX_PARALLEL:-5}"

mkdir -p "$OUT_DIR"

# Check server
curl -s "$BASE/" | grep -q '"status":"ok"' || { echo "PinchTab not running."; exit 1; }

TOTAL=$(wc -l < "$URLS_FILE")
echo "Scraping $TOTAL URLs (max $MAX_PARALLEL parallel)"
echo "Output: $OUT_DIR"

# Launch ONE instance, reuse across all tabs
INST=$(curl -s -X POST "$BASE/instances/launch" \
  -H "Content-Type: application/json" \
  -d '{"name":"bulk","mode":"headless"}' | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")

scrape_url() {
  local URL="$1"
  local IDX="$2"
  local SAFE_NAME=$(echo "$URL" | sed 's|https\?://||; s|[^a-zA-Z0-9._-]|_|g' | cut -c1-80)

  TAB_RESP=$(curl -s -X POST "$BASE/instances/$INST/tabs/open" \
    -H "Content-Type: application/json" \
    -d "{\"url\":\"$URL\"}")
  TAB=$(echo "$TAB_RESP" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('tabId', d.get('id','')))" 2>/dev/null)

  if [ -z "$TAB" ]; then
    echo "[$IDX/$TOTAL] FAILED: $URL" >&2
    return
  fi

  sleep 2
  TEXT=$(curl -s "$BASE/tabs/$TAB/text")
  echo "$TEXT" > "$OUT_DIR/${IDX}_${SAFE_NAME}.txt"
  echo "[$IDX/$TOTAL] ✓ $URL → $OUT_DIR/${IDX}_${SAFE_NAME}.txt"

  # Close tab to free memory
  curl -s -X DELETE "$BASE/tabs/$TAB" > /dev/null 2>&1 || true
}

export -f scrape_url
export BASE INST TOTAL OUT_DIR

# Run in parallel with limit
IDX=0
while IFS= read -r URL; do
  [ -z "$URL" ] || [[ "$URL" == "#"* ]] && continue
  IDX=$((IDX + 1))
  scrape_url "$URL" "$IDX" &

  # Throttle to MAX_PARALLEL
  while [ "$(jobs -r | wc -l)" -ge "$MAX_PARALLEL" ]; do
    sleep 0.5
  done
done < "$URLS_FILE"

# Wait for all
wait

# Cleanup
curl -s -X DELETE "$BASE/instances/$INST" > /dev/null
echo ""
echo "Done. $IDX URLs scraped → $OUT_DIR/"

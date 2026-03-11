#!/bin/bash
# pinchtab-agent — monitor a URL for changes every N seconds
# Usage: ./scripts/monitor.sh https://example.com/prices 60
# Usage: ./scripts/monitor.sh https://competitor.com/pricing 300

URL="${1:?Usage: monitor.sh <url> [interval_seconds]}"
INTERVAL="${2:-60}"
PORT="${PINCHTAB_PORT:-9867}"
BASE="http://localhost:$PORT"

echo "Monitoring: $URL"
echo "Interval: ${INTERVAL}s"
echo "Press Ctrl+C to stop"
echo "---"

# Launch instance
INST=$(curl -s -X POST "$BASE/instances/launch" \
  -H "Content-Type: application/json" \
  -d '{"name":"monitor","mode":"headless"}' | python3 -c "import json,sys; print(json.load(sys.stdin)['id'])")

TAB_RESP=$(curl -s -X POST "$BASE/instances/$INST/tabs/open" \
  -H "Content-Type: application/json" \
  -d "{\"url\":\"$URL\"}")
TAB=$(echo "$TAB_RESP" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('tabId', d.get('id','')))")

sleep 2
echo "[$(date '+%H:%M:%S')] Baseline snapshot taken for: $URL"

# Monitor loop
while true; do
  sleep "$INTERVAL"
  DIFF=$(curl -s "$BASE/tabs/$TAB/snapshot?diff=true")
  CHANGED=$(echo "$DIFF" | python3 -c "
import json,sys
d=json.load(sys.stdin)
changed = d.get('changed', d.get('refs', []))
print(len(changed))
" 2>/dev/null || echo "0")

  if [ "$CHANGED" -gt "0" ]; then
    echo "[$(date '+%H:%M:%S')] ⚡ $CHANGED element(s) changed on $URL"
    echo "$DIFF" | python3 -c "
import json,sys
d=json.load(sys.stdin)
changed = d.get('changed', d.get('refs', []))
for el in changed[:10]:
  print('  -', str(el)[:120])
" 2>/dev/null
  else
    echo "[$(date '+%H:%M:%S')] No changes"
  fi
done

# Cleanup on exit
trap "curl -s -X DELETE '$BASE/instances/$INST' > /dev/null; echo 'Cleaned up'" EXIT

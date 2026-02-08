#!/bin/bash
# DiversiFi Combined Analysis Poster
# Combines real-world economics with on-chain data

set -e

CRED_FILE="$HOME/.openclaw/farcaster-credentials.json"
CACHE_DIR="/tmp/diversifi-analysis"
mkdir -p "$CACHE_DIR"

ALLIUM_API_KEY="${ALLIUM_API_KEY:-jX3_NXD4G30IyEpiGu6pjUpzJVwkZeRXO9w0WlEtoIjei63-X_9mTDVze99rUmMBtGHjdXSKpvBA3c6-Ff_zkw}"

log() { echo "[$(date '+%H:%M')] $1"; }

# Get inflation data
get_inflation() {
    curl -s "https://api.worldbank.org/v2/country/US/indicator/NY.GDP.DEFL.KD.ZG?format=json&date=2023&per_page=1" > /tmp/wb.json
    python3 -c "
import json
d=json.load(open('/tmp/wb.json'))
v=d[1][0]['value'] if len(d)>1 and d[1] else 0
print(round(v,1))
" 2>/dev/null || echo "0"
}

# Get on-chain prices
get_eth() {
    curl -s -X POST "https://api.allium.so/api/v1/developer/prices" \
        -H "Content-Type: application/json" \
        -H "X-API-Key: $ALLIUM_API_KEY" \
        -d '[{"token_address":"0x0000000000000000000000000000000000000000","chain":"ethereum"}]' \
        2>/dev/null | python3 -c "
import sys,json
d=json.load(sys.stdin)
print(round(d['items'][0]['price'],0) if d.get('items') else 'N/A')
" || echo "N/A"
}

# Load credentials
load_creds() {
    CUSTODY=$(grep custodyPrivateKey "$CRED_FILE" | sed 's/.*: *"\([^"]*\)".*/\1/')
    SIGNER=$(grep signerPrivateKey "$CRED_FILE" | sed 's/.*: *"\([^"]*\)".*/\1/')
    FID=$(grep '"fid"' "$CRED_FILE" | sed 's/.*: *"\([0-9]*\)".*/\1/')
}

# Generate analysis based on time of day
generate_post() {
    local inflation="$1"
    local eth="$2"
    local hour=$(date +%H)
    
    # Time-based themes
    if [ "$hour" -ge 6 ] && [ "$hour" -lt 12 ]; then
        theme="Morning"
        emoji="🌅"
    elif [ "$hour" -ge 12 ] && [ "$hour" -lt 18 ]; then
        theme="Afternoon"
        emoji="☀️"
    else
        theme="Evening"
        emoji="🌙"
    fi
    
    # Inflation context
    if [ "$(echo "$inflation > 3" | bc 2>/dev/null || echo 0)" -eq 1 ]; then
        infl_note="⚠️ Inflation elevated"
    else
        infl_note="✅ Inflation normal"
    fi
    
    # ETH context
    eth_rounded=$(printf "%.0f" "$eth" 2>/dev/null || echo "$eth")
    
    echo "$emoji DiversiFi $theme Brief
📊 Inflation: ${inflation}% $infl_note
📈 ETH: \$${eth_rounded}

💡 At ${inflation}% inflation, cash degrades. Strategic allocation protects wealth.

🛡️ DiversiFi: Verify, protect, rebalance.

*Data: World Bank, Allium*"
}

# Post to FarFarcaFster
post_cast() {
    local text="$1"
    
    cd /openclaw/skills/farcaster-agent
    
    local result=$(node -e "
const { postCast } = require('./src');
postCast({
  privateKey: '$CUSTODY',
  signerPrivateKey: '$SIGNER',
  fid: $FID,
  text: \`$text\`
}).then(r => console.log(JSON.stringify(r)))
.catch(e => console.log('ERROR:' + e.message));
" 2>&1)
    
    if echo "$result" | grep -q '"verified":true'; then
        local hash=$(echo "$result" | grep -o '"hash":"[^"]*"' | sed 's/"hash":"//;s/"//')
        log "✅ Posted: $hash"
        echo "$(date +%s)" > "$CACHE_DIR/last_post"
    else
        log "❌ Failed: $result"
    fi
}

# Main
log "Fetching data..."
INFLATION=$(get_inflation)
ETH=$(get_eth)

log "Inflation: $INFLATION%, ETH: $ETH"

# Check cooldown (minimum 2 hours between posts)
if [ -f "$CACHE_DIR/last_post" ]; then
    HOURS=$(( ( $(date +%s) - $(cat "$CACHE_DIR/last_post") ) / 3600 ))
    if [ $HOURS -lt 2 ]; then
        log "Cooldown: $HOURS/2 hours. Skipping."
        exit 0
    fi
fi

load_creds
POST=$(generate_post "$INFLATION" "$ETH")
log "Posting: $POST"
post_cast "$POST"

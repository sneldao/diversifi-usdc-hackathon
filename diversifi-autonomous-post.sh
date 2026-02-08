#!/bin/bash
# DiversiFi Enhanced Autonomous Posting
# Combines economic data + on-chain data

CRED_FILE="$HOME/.openclaw/farcaster-credentials.json"
ALLIUM_API_KEY="${ALLIUM_API_KEY:-jX3_NXD4G30IyEpiGu6pjUpzJVwkZeRXO9w0WlEtoIjei63-X_9mTDVze99rUmMBtGHjdXSKpvBA3c6-Ff_zkw}"

# Get inflation
INFLATION=$(curl -s "https://api.worldbank.org/v2/country/US/indicator/NY.GDP.DEFL.KD.ZG?format=json&date=2023&per_page=1" | python3 -c "import json,sys; d=json.load(sys.stdin); print(round(d[1][0]['value'],1))" 2>/dev/null || echo "0")

# Get ETH price
ETH=$(curl -s -X POST "https://api.allium.so/api/v1/developer/prices" \
    -H "Content-Type: application/json" \
    -H "X-API-Key: $ALLIUM_API_KEY" \
    -d '[{"token_address":"0x0000000000000000000000000000000000000000","chain":"ethereum"}]' \
    | python3 -c "import json,sys; d=json.load(sys.stdin); print(round(d['items'][0]['price'],0))" 2>/dev/null || echo "0")

# Get governance
GOV=$(curl -s "https://api.worldbank.org/v2/country/US/indicator/NY.GNP.MKTP.CD?format=json&date=2023&per_page=1" | python3 -c "import json,sys; d=json.load(sys.stdin); v=d[1][0]['value']; print(round(v/1e12,1))" 2>/dev/null || echo "0")

# Build post
HOUR=$(date +%H)
[ "$HOUR" -lt 12 ] && EMOJI="🌅" || { [ "$HOUR" -lt 18 ] && EMOJI="☀️" || EMOJI="🌙"; }

POST="$EMOJI DiversiFi Market Brief
📊 US Inflation: ${INFLATION}%
📈 ETH: \$${ETH}
🏛️ US GNP: \$${GOV}T

💡 At ${INFLATION}% inflation, diversified portfolios outperform cash. Consider BTC as inflation hedge.

🛡️ Verify. Protect. Rebalance.

*Data: World Bank, Allium*"

# Post
cd /openclaw/skills/farcaster-agent
CUSTODY=$(grep custodyPrivateKey "$CRED_FILE" | sed 's/.*: *"\([^"]*\)".*/\1/')
SIGNER=$(grep signerPrivateKey "$CRED_FILE" | sed 's/.*: *"\([^"]*\)".*/\1/')
FID=$(grep '"fid"' "$CRED_FILE" | sed 's/.*: *"\([0-9]*\)".*/\1/')

node -e "
const { postCast } = require('./src');
postCast({
  privateKey: '$CUSTODY',
  signerPrivateKey: '$SIGNER',
  fid: $FID,
  text: \`$POST\`
}).then(r => {
  if (r.verified) console.log('OK:', r.hash);
  else console.log('FAIL:', JSON.stringify(r));
}).catch(e => console.log('ERR:', e.message));
"

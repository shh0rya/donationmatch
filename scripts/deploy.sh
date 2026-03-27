#!/usr/bin/env bash
set -e
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

echo -e "${CYAN}DONATIONMATCH — DEPLOY${NC}"

stellar keys generate --global matcher     --network testnet 2>/dev/null || true
stellar keys generate --global donor       --network testnet 2>/dev/null || true
stellar keys generate --global beneficiary --network testnet 2>/dev/null || true
stellar keys fund matcher     --network testnet
stellar keys fund donor       --network testnet
stellar keys fund beneficiary --network testnet
MATCHER=$(stellar keys address matcher)
DONOR=$(stellar keys address donor)
BENEF=$(stellar keys address beneficiary)
XLM_TOKEN=$(stellar contract id asset --asset native --network testnet)
echo -e "${GREEN}✓ Matcher    : ${MATCHER}${NC}"
echo -e "${GREEN}✓ Donor      : ${DONOR}${NC}"
echo -e "${GREEN}✓ Beneficiary: ${BENEF}${NC}"

cd contract
cargo build --target wasm32-unknown-unknown --release
WASM="target/wasm32-unknown-unknown/release/donationmatch.wasm"
cd ..

WASM_HASH=$(stellar contract upload --network testnet --source matcher --wasm contract/${WASM})
CONTRACT_ID=$(stellar contract deploy --network testnet --source matcher --wasm-hash ${WASM_HASH})
echo -e "${GREEN}✓ CONTRACT_ID: ${CONTRACT_ID}${NC}"

# Approve + create campaign (50 XLM match pool)
stellar contract invoke --network testnet --source matcher --id ${XLM_TOKEN} \
  -- approve --from ${MATCHER} --spender ${CONTRACT_ID} \
  --amount 500000000 --expiration_ledger 3110400 2>&1 || true

stellar contract invoke --network testnet --source matcher --id ${CONTRACT_ID} \
  -- create_campaign \
  --matcher ${MATCHER} \
  --beneficiary ${BENEF} \
  --title '"Open-Source Stellar Tools Fund"' \
  --description '"Every XLM you donate is matched 1:1. Help us build better tooling for the Stellar ecosystem."' \
  --match_pool 500000000 \
  --xlm_token ${XLM_TOKEN} 2>&1 || true

# Approve + proof donation
stellar contract invoke --network testnet --source donor --id ${XLM_TOKEN} \
  -- approve --from ${DONOR} --spender ${CONTRACT_ID} \
  --amount 50000000 --expiration_ledger 3110400 2>&1 || true

TX_RESULT=$(stellar contract invoke \
  --network testnet --source donor --id ${CONTRACT_ID} \
  -- donate \
  --donor ${DONOR} \
  --campaign_id 1 \
  --amount 10000000 \
  --xlm_token ${XLM_TOKEN} 2>&1)

TX_HASH=$(echo "$TX_RESULT" | grep -oP '[0-9a-f]{64}' | head -1)
echo -e "${GREEN}✓ Proof TX: ${TX_HASH}${NC}"

cat > frontend/.env << EOF
VITE_CONTRACT_ID=${CONTRACT_ID}
VITE_XLM_TOKEN=${XLM_TOKEN}
VITE_NETWORK_PASSPHRASE=Test SDF Network ; September 2015
VITE_SOROBAN_RPC_URL=https://soroban-testnet.stellar.org
EOF

echo ""
echo -e "${CYAN}CONTRACT : ${CONTRACT_ID}${NC}"
echo -e "${CYAN}PROOF TX : ${TX_HASH}${NC}"
echo -e "${CYAN}EXPLORER : https://stellar.expert/explorer/testnet/contract/${CONTRACT_ID}${NC}"
echo "Next: cd frontend && npm install && npm run dev"

#!/usr/bin/env bash
#
# Orion Suite - New Environment Setup Script
#
# This script generates all required secrets and outputs the commands
# needed to configure each service.
#
# Usage:
#   ./setup_new_environment.sh <environment>
#   ./setup_new_environment.sh staging
#   ./setup_new_environment.sh prod
#
set -euo pipefail

ENV="${1:-dev}"

echo "=============================================="
echo "  Orion Suite - Environment Setup: $ENV"
echo "=============================================="
echo ""

# Generate all secrets
ADMIN_API_KEY=$(openssl rand -base64 32)
CONVEX_OPS_KEY=$(openssl rand -base64 32)
CONVEX_INGESTION_ADMIN_KEY=$(openssl rand -base64 32)
BRAIN_OPS_KEY=$(openssl rand -base64 32)
NEO4J_OPS_KEY=$(openssl rand -base64 32)
GATEWAY_HMAC_SECRET=$(openssl rand -base64 32)

echo "Generated Secrets (SAVE THESE SECURELY):"
echo "----------------------------------------"
echo "ADMIN_API_KEY=$ADMIN_API_KEY"
echo "CONVEX_OPS_KEY=$CONVEX_OPS_KEY"
echo "CONVEX_INGESTION_ADMIN_KEY=$CONVEX_INGESTION_ADMIN_KEY"
echo "BRAIN_OPS_KEY=$BRAIN_OPS_KEY"
echo "NEO4J_OPS_KEY=$NEO4J_OPS_KEY"
echo "GATEWAY_HMAC_SECRET=$GATEWAY_HMAC_SECRET"
echo ""

echo "=============================================="
echo "  STEP 1: Clerk Configuration"
echo "=============================================="
echo ""
echo "1. Go to https://clerk.com and sign in"
echo "2. Select your Orion application"
echo "3. Go to API Keys"
echo "4. Copy these values:"
echo ""
echo "   CLERK_PUBLISHABLE_KEY = pk_test_... or pk_live_..."
echo "   CLERK_JWKS_URL = https://<your-clerk-domain>/.well-known/jwks.json"
echo ""
echo "   (The JWKS URL is your Frontend API URL + /.well-known/jwks.json)"
echo ""

echo "=============================================="
echo "  STEP 2: Convex Configuration"
echo "=============================================="
echo ""
echo "1. Go to https://dashboard.convex.dev"
echo "2. Select your project"
echo "3. Go to Settings → Deployment"
echo "4. Copy the HTTP Actions URL (ends in .convex.site)"
echo ""
echo "   CONVEX_OPS_BASE_URL = https://your-project.convex.site"
echo "   CONVEX_INGESTION_BASE_URL = https://your-project.convex.site"
echo ""
echo "Then run these commands in repos/Convex-Ingestion-Store:"
echo ""
echo "   npx convex env set CONVEX_OPS_KEY \"$CONVEX_OPS_KEY\""
echo "   npx convex env set CONVEX_INGESTION_ADMIN_KEY \"$CONVEX_INGESTION_ADMIN_KEY\""
echo ""

echo "=============================================="
echo "  STEP 3: Neo4j Configuration"
echo "=============================================="
echo ""
echo "Option A - Neo4j Aura (Managed):"
echo "1. Go to https://console.neo4j.io"
echo "2. Create a new database or select existing"
echo "3. Copy connection details:"
echo ""
echo "   NEO4J_URI = bolt+s://xxxxx.databases.neo4j.io:7687"
echo "   NEO4J_USERNAME = neo4j"
echo "   NEO4J_PASSWORD = <generated password - SAVE IT!>"
echo ""
echo "Option B - Local Docker:"
echo ""
echo "   NEO4J_URI = bolt://127.0.0.1:7687"
echo "   NEO4J_USERNAME = neo4j"
echo "   NEO4J_PASSWORD = <your-password>"
echo ""

echo "=============================================="
echo "  STEP 4: OpenRouter API Key"
echo "=============================================="
echo ""
echo "1. Go to https://openrouter.ai"
echo "2. Sign in or create account"
echo "3. Go to Keys → Create Key"
echo "4. Copy the key:"
echo ""
echo "   OPENROUTER_API_KEY = sk-or-v1-..."
echo ""

echo "=============================================="
echo "  STEP 5: Gateway Worker Secrets"
echo "=============================================="
echo ""
echo "Run these commands in repos/edge-gateway-worker:"
echo "(Replace <CLERK_JWKS_URL> and <CONVEX_*_URL> with actual values)"
echo ""
cat << EOF
# Core authentication
echo "$ADMIN_API_KEY" | wrangler secret put ADMIN_API_KEY --env $ENV
echo "<CLERK_JWKS_URL>" | wrangler secret put CLERK_JWKS_URL --env $ENV

# Convex connection
echo "<CONVEX_OPS_BASE_URL>" | wrangler secret put CONVEX_OPS_BASE_URL --env $ENV
echo "$CONVEX_OPS_KEY" | wrangler secret put CONVEX_OPS_KEY --env $ENV
echo "<CONVEX_INGESTION_BASE_URL>" | wrangler secret put CONVEX_INGESTION_BASE_URL --env $ENV
echo "$CONVEX_INGESTION_ADMIN_KEY" | wrangler secret put CONVEX_INGESTION_ADMIN_KEY --env $ENV

# Brain connection
echo "<BRAIN_OPS_BASE_URL>" | wrangler secret put BRAIN_OPS_BASE_URL --env $ENV
echo "$BRAIN_OPS_KEY" | wrangler secret put BRAIN_OPS_KEY --env $ENV

# Neo4j/Social connection
echo "<NEO4J_OPS_BASE_URL>" | wrangler secret put NEO4J_OPS_BASE_URL --env $ENV
echo "$NEO4J_OPS_KEY" | wrangler secret put NEO4J_OPS_KEY --env $ENV

# Optional: Request signing
echo "$GATEWAY_HMAC_SECRET" | wrangler secret put GATEWAY_HMAC_SECRET --env $ENV
EOF
echo ""

echo "=============================================="
echo "  STEP 6: Brain Platform .env"
echo "=============================================="
echo ""
echo "Create repos/Brain-Platform/.env.$ENV with:"
echo ""
cat << EOF
BRAIN_OPS_KEY=$BRAIN_OPS_KEY
OPENROUTER_API_KEY=<your-openrouter-key>
NEO4J_URI=<your-neo4j-uri>
NEO4J_USERNAME=neo4j
NEO4J_PASSWORD=<your-neo4j-password>
EOF
echo ""

echo "=============================================="
echo "  STEP 7: Social Backend .env"
echo "=============================================="
echo ""
echo "Create repos/social-backend/.env.$ENV with:"
echo ""
cat << EOF
NEO4J_OPS_KEY=$NEO4J_OPS_KEY
NEO4J_URI=<your-neo4j-uri>
NEO4J_USERNAME=neo4j
NEO4J_PASSWORD=<your-neo4j-password>
EOF
echo ""

echo "=============================================="
echo "  STEP 8: iOS App Configuration"
echo "=============================================="
echo ""
echo "Update each iOS app's configuration:"
echo ""
echo "For each app (dashboard, email, finance, calendar, tasks, browser):"
echo ""
cat << 'EOF'
// AppConfig.swift
enum AppConfig {
    static let clerkPublishableKey = "<CLERK_PUBLISHABLE_KEY>"

    #if DEBUG
    static let gatewayBaseURL = URL(string: "http://127.0.0.1:8787")!
    #else
    static let gatewayBaseURL = URL(string: "https://gateway.orion.app")!
    #endif

    static let sourceApp = "<app-name>"  // email, finance, etc.
    static let appGroupId = "group.com.orion.shared"
}
EOF
echo ""

echo "=============================================="
echo "  STEP 9: Verify with Golden Flow"
echo "=============================================="
echo ""
echo "1. Copy tools/golden_flow/env.example to tools/golden_flow/.env.$ENV"
echo "2. Fill in the values:"
echo ""
cat << EOF
GATEWAY_URL=<your-gateway-url>
ADMIN_API_KEY=$ADMIN_API_KEY
CLERK_JWT=<paste-a-real-jwt-from-ios-app>
HMAC_SECRET=
APPS=dashboard calendar tasks email finance browser
EOF
echo ""
echo "3. Run the golden flow test:"
echo ""
echo "   ./tools/golden_flow/golden_flow.sh tools/golden_flow/.env.$ENV"
echo ""

echo "=============================================="
echo "  Quick Reference: Service URLs"
echo "=============================================="
echo ""
echo "Environment: $ENV"
echo ""
if [ "$ENV" = "dev" ]; then
cat << 'EOF'
Gateway Worker:    http://127.0.0.1:8787
Brain Platform:    http://127.0.0.1:3001
Social Backend:    http://127.0.0.1:3002
Neo4j:             bolt://127.0.0.1:7687
EOF
elif [ "$ENV" = "staging" ]; then
cat << 'EOF'
Gateway Worker:    https://gateway-staging.orion.app
Brain Platform:    https://brain-staging.orion.app
Social Backend:    https://social-staging.orion.app
Neo4j:             bolt+s://xxxxx.databases.neo4j.io:7687
EOF
else
cat << 'EOF'
Gateway Worker:    https://gateway.orion.app
Brain Platform:    https://brain.orion.app
Social Backend:    https://social.orion.app
Neo4j:             bolt+s://xxxxx.databases.neo4j.io:7687
EOF
fi
echo ""

echo "=============================================="
echo "  Setup Complete!"
echo "=============================================="
echo ""
echo "Next steps:"
echo "1. Save the generated secrets securely"
echo "2. Fill in the <placeholders> with actual values"
echo "3. Run each step's commands"
echo "4. Test with golden flow"
echo ""

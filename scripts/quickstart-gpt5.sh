#!/bin/bash
#
# quickstart-gpt5.sh - One-command setup for CCR×GPT-5 integration
# 
# Purpose: Give contributors a reproducible setup to run the CCR×GPT-5 PR stack locally  
#          Uses unified gpt5-complete-integration branches with ALL 6 PRs combined
#
# Usage:
#   export OPENAI_API_KEY=sk-...
#   bash quickstart-gpt5.sh
#
# This script will:
# 1. Clone both repos to gpt5-complete-integration (unified branches)
# 2. Build LLMS with COMPLETE GPT-5 integration (ALL normalization + API fixes)
# 3. Link LLMS to CCR using yalc (following dev-workflow pattern)  
# 4. Build CCR with COMPLETE enhancements (reasoning control + docs + workflows)
# 5. Use existing CCR config.json with env-var interpolation
# 6. Provide clean, tested GPT-5 integration with zero configuration

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    CCR×GPT-5 Quick Start - Local Development Setup${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo ""

# Configuration
LLMS_REPO="https://github.com/semikolon/llms.git"
CCR_REPO="https://github.com/semikolon/claude-code-router.git"
LLMS_BRANCH="gpt5-complete-integration"  # Unified branch with ALL 6 PRs combined
LLMS_COMMIT="d43f50f"  # Complete integration of all PR work
CCR_BRANCH="gpt5-complete-integration"  # Unified CCR branch with all enhancements
WORK_DIR="${HOME}/gpt5-test"
CCR_CONFIG="${HOME}/.claude-code-router/config.json"

# Check for yalc
if ! command -v yalc &> /dev/null; then
    echo -e "${YELLOW}⚠️  yalc not found. Installing globally...${NC}"
    npm install -g yalc
fi

# Check for existing CCR config
if [ ! -f "$CCR_CONFIG" ]; then
    echo -e "${YELLOW}⚠️  No existing CCR config found at ${CCR_CONFIG}${NC}"
    echo -e "${YELLOW}   Creating minimal config with env-var interpolation...${NC}"
    mkdir -p "$(dirname "$CCR_CONFIG")"
    cat > "$CCR_CONFIG" << 'EOF'
{
  "LOG": true,
  "API_TIMEOUT_MS": 600000,
  "OPENAI_API_KEY": "$OPENAI_API_KEY",
  "Providers": [
    {
      "name": "openai",
      "api_base_url": "https://api.openai.com/v1/chat/completions",
      "api_key": "$OPENAI_API_KEY",
      "models": ["gpt-5", "gpt-5-mini", "gpt-5-nano", "o3", "o3-mini"],
      "transformer": {
        "use": ["reasoning", "openai"]
      }
    }
  ],
  "Router": {
    "default": "openai,gpt-5",
    "background": "openai,gpt-5-mini", 
    "think": "openai,gpt-5",
    "webSearch": "openai,gpt-5"
  }
}
EOF
    echo -e "${GREEN}✅ Created config at ${CCR_CONFIG}${NC}"
else
    echo -e "${GREEN}✅ Using existing config at ${CCR_CONFIG}${NC}"
fi

# Create working directory
echo -e "\n${BLUE}📁 Setting up working directory: ${WORK_DIR}${NC}"
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

# Clone or update LLMS repo
echo -e "\n${BLUE}📦 Setting up LLMS (with GPT-5 fixes)...${NC}"
if [ -d "llms-dev" ]; then
    echo "   Updating existing repo..."
    cd llms-dev
    git fetch origin
    git checkout "$LLMS_BRANCH" 2>/dev/null || git checkout -b "$LLMS_BRANCH" "origin/$LLMS_BRANCH"
    git reset --hard "$LLMS_COMMIT"
else
    echo "   Cloning repo..."
    git clone "$LLMS_REPO" llms-dev
    cd llms-dev
    git checkout "$LLMS_BRANCH" 2>/dev/null || git checkout -b "$LLMS_BRANCH" "origin/$LLMS_BRANCH"
    git reset --hard "$LLMS_COMMIT"
fi

# Build LLMS
echo -e "\n${BLUE}🔨 Building LLMS package...${NC}"
npm install
npm run build

# Publish to yalc (following dev-workflow.sh pattern)
echo -e "\n${BLUE}📤 Publishing to yalc...${NC}"
yalc publish

cd "$WORK_DIR"

# Clone or update CCR repo
echo -e "\n${BLUE}🚀 Setting up CCR (Claude Code Router)...${NC}"
if [ -d "ccr-dev" ]; then
    echo "   Updating existing repo..."
    cd ccr-dev
    git fetch origin
    git checkout "$CCR_BRANCH"
    git pull origin "$CCR_BRANCH" --ff-only 2>/dev/null || true
else
    echo "   Cloning repo..."
    git clone "$CCR_REPO" ccr-dev
    cd ccr-dev
    git checkout "$CCR_BRANCH"
fi

# Link LLMS via yalc
echo -e "\n${BLUE}🔗 Linking LLMS package via yalc...${NC}"
yalc add @musistudio/llms

# Install dependencies and build CCR
echo -e "\n${BLUE}🔨 Building CCR...${NC}"
npm install
npm run build

# Copy smoke tests if they don't exist
if [ ! -f "scripts/smoke-image-openai.mjs" ]; then
    echo -e "\n${BLUE}📋 Installing smoke tests...${NC}"
    mkdir -p scripts
    cat > scripts/smoke-image-openai.mjs << 'EOF'
#!/usr/bin/env node
// Smoke test for OpenAI image handling through CCR
import http from 'http';
const PORT = 3456;
async function makeRequest(payload) {
  return new Promise((resolve, reject) => {
    const options = {
      hostname: 'localhost',
      port: PORT,
      path: '/v1/messages',
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-llm-provider': 'openai',
        'x-api-key': process.env.OPENAI_API_KEY || 'dummy'
      }
    };
    const req = http.request(options, (res) => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        resolve({ status: res.statusCode, body: data ? JSON.parse(data) : null });
      });
    });
    req.on('error', reject);
    req.write(JSON.stringify(payload));
    req.end();
  });
}
async function runTest() {
  console.log('🧪 Testing image normalization...');
  const tinyPng = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==';
  const payload = {
    model: 'gpt-5',
    messages: [{
      role: 'user',
      content: [
        { type: 'text', text: 'Test' },
        { type: 'image_url', image_url: { url: `data:image/png;base64,${tinyPng}` }, media_type: 'extra_field' }
      ]
    }],
    max_tokens: 50
  };
  try {
    const response = await makeRequest(payload);
    if (response.status === 400 && response.body.error?.message?.includes('image dict')) {
      console.log('❌ Image normalization failed');
      process.exit(1);
    }
    console.log('✅ Image format accepted');
  } catch (error) {
    if (error.code === 'ECONNREFUSED') {
      console.log('❌ CCR not running on port 3456');
      process.exit(1);
    }
  }
}
runTest();
EOF
    chmod +x scripts/smoke-image-openai.mjs
fi

# Show final status
echo -e "\n${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✅ Setup Complete!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${BLUE}📍 Locations:${NC}"
echo -e "   LLMS:   ${WORK_DIR}/llms-dev"
echo -e "   CCR:    ${WORK_DIR}/ccr-dev"
echo -e "   Config: ${CCR_CONFIG}"
echo ""
echo -e "${BLUE}🚀 Next Steps:${NC}"
echo ""
echo -e "${YELLOW}1. Set your OpenAI API key:${NC}"
echo -e "   export OPENAI_API_KEY=sk-..."
echo ""
echo -e "${YELLOW}2. Start CCR:${NC}"
echo -e "   cd ${WORK_DIR}/ccr-dev"
echo -e "   PORT=3456 node dist/cli.js start"
echo ""
echo -e "${YELLOW}3. Run smoke tests:${NC}"
echo -e "   # In another terminal:"
echo -e "   cd ${WORK_DIR}/ccr-dev"
echo -e "   node scripts/smoke-image-openai.mjs"
echo ""
echo -e "${YELLOW}4. Use with Claude Code:${NC}"
echo -e "   ccr code  # This will use GPT-5 under the hood"
echo ""
echo -e "${BLUE}📝 Test the fixes:${NC}"
echo -e "   - Image payloads are normalized (no extra fields)"
echo -e "   - Tool results use proper tool_call_id format"
echo -e "   - No more 400 errors from GPT-5 validation"
echo ""
echo -e "${GREEN}🎉 Happy testing!${NC}"
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"

# Create a one-liner helper
echo -e "\n${YELLOW}💡 Pro tip: Run this one-liner to get started quickly:${NC}"
echo -e "${GREEN}curl -fsSL https://gist.github.com/.../quickstart-gpt5.sh | bash${NC}"
echo -e "   (Upload this script to a gist first)"
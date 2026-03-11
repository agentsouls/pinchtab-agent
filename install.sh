#!/bin/bash
# pinchtab-agent — one-line install
# curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/install.sh | bash

set -e

CYAN='\033[0;36m'
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${CYAN}pinchtab-agent — browser control for AI agents${NC}"
echo ""

# Check Node
if ! command -v node &>/dev/null; then
  echo -e "${RED}✗ Node.js not found. Install from https://nodejs.org${NC}"
  exit 1
fi
NODE_VER=$(node -e "process.exit(parseInt(process.version.slice(1)) < 18 ? 1 : 0)" 2>&1 || true)
echo -e "${GREEN}✓ Node.js $(node --version) found${NC}"

# Install pinchtab globally (includes binary)
echo "→ Installing PinchTab server..."
npm install -g --prefix "$HOME/.local" pinchtab 2>/dev/null || \
  npm install -g pinchtab 2>/dev/null || \
  sudo npm install -g pinchtab

echo -e "${GREEN}✓ PinchTab installed${NC}"

# Clone or pull the repo
INSTALL_DIR="$HOME/.openclaw/skills/pinchtab-agent"
if [ -d "$INSTALL_DIR/.git" ]; then
  echo "→ Updating pinchtab-agent..."
  git -C "$INSTALL_DIR" pull --quiet
else
  echo "→ Installing pinchtab-agent..."
  mkdir -p "$(dirname $INSTALL_DIR)"
  if command -v git &>/dev/null; then
    git clone --quiet https://github.com/agentsouls/pinchtab-agent.git "$INSTALL_DIR"
  else
    mkdir -p "$INSTALL_DIR"
    curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/mcp-server.js -o "$INSTALL_DIR/mcp-server.js"
    curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/SKILL.md -o "$INSTALL_DIR/SKILL.md"
    curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/package.json -o "$INSTALL_DIR/package.json"
  fi
fi

echo -e "${GREEN}✓ pinchtab-agent installed to $INSTALL_DIR${NC}"

# Start PinchTab server as background service (macOS)
if [[ "$OSTYPE" == "darwin"* ]]; then
  PLIST="$HOME/Library/LaunchAgents/com.pinchtab.server.plist"
  if [ ! -f "$PLIST" ]; then
    PTBIN=$(which pinchtab 2>/dev/null || echo "$HOME/.local/bin/pinchtab")
    cat > "$PLIST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>com.pinchtab.server</string>
    <key>ProgramArguments</key>
    <array><string>$PTBIN</string><string>serve</string><string>--port</string><string>9867</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>StandardOutPath</key><string>/tmp/pinchtab.log</string>
    <key>StandardErrorPath</key><string>/tmp/pinchtab.err</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>HOME</key><string>$HOME</string>
        <key>PATH</key><string>/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin</string>
    </dict>
</dict>
</plist>
EOF
    launchctl load "$PLIST" 2>/dev/null || true
    echo -e "${GREEN}✓ PinchTab background service installed (starts at login)${NC}"
  else
    echo -e "${GREEN}✓ PinchTab service already configured${NC}"
  fi
fi

# Wait and verify
sleep 2
if curl -s http://localhost:9867/ | grep -q '"status":"ok"'; then
  echo -e "${GREEN}✓ PinchTab running at http://localhost:9867${NC}"
else
  echo "→ Starting PinchTab manually..."
  pinchtab serve --port 9867 &
  sleep 2
fi

# Print MCP config
echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}✓ pinchtab-agent ready${NC}"
echo ""
echo "Add to your Claude Code / Cursor MCP config:"
echo ""
echo '  "pinchtab-agent": {'
echo '    "command": "node",'
echo "    \"args\": [\"$INSTALL_DIR/mcp-server.js\"]"
echo '  }'
echo ""
echo "Or for OpenClaw — skill is auto-loaded from $INSTALL_DIR/SKILL.md"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

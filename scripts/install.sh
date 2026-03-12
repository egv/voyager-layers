#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────
#  voyager-layers installer
# ─────────────────────────────────────────────────

BOLD='\033[1m'
DIM='\033[2m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
RESET='\033[0m'

PREFIX="${PREFIX:-$HOME/.local/}"
CONFIG_DIR="$HOME/.config/voyager-layers"
PLIST_NAME="com.voyager-layers.daemon"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST_PATH="$PLIST_DIR/$PLIST_NAME.plist"
BINARY="$PREFIX/bin/voyager-layers"

info()  { echo -e "  ${CYAN}→${RESET} $1"; }
ok()    { echo -e "  ${GREEN}✓${RESET} $1"; }
warn()  { echo -e "  ${YELLOW}⚠${RESET} $1"; }
fail()  { echo -e "  ${RED}✗${RESET} $1"; exit 1; }

echo ""
echo -e "${BOLD}  voyager-layers installer${RESET}"
echo -e "${DIM}  ─────────────────────────────${RESET}"
echo ""

# ── Check dependencies ──────────────────────────

if ! command -v swift &>/dev/null; then
    fail "Swift not found. Install Xcode Command Line Tools:\n    xcode-select --install"
fi

if ! command -v kontroll &>/dev/null; then
    if [ ! -f "$PREFIX/bin/kontroll" ]; then
        warn "kontroll not found in PATH."
        echo ""
        echo -e "    Download from: ${BOLD}https://github.com/zsa/kontroll/releases${RESET}"
        echo -e "    Then: ${DIM}chmod +x kontroll && sudo mv kontroll $PREFIX/bin/${RESET}"
        echo ""
        read -p "    Continue anyway? [y/N] " -n 1 -r
        echo ""
        [[ $REPLY =~ ^[Yy]$ ]] || exit 0
    fi
fi

# ── Build ────────────────────────────────────────

info "Building..."
swift build -c release 2>&1 | tail -1

BUILT_BINARY=".build/release/voyager-layers"
if [ ! -f "$BUILT_BINARY" ]; then
    fail "Build failed — binary not found."
fi

# ── Install binary ───────────────────────────────

info "Installing binary to $PREFIX/bin/"
install -d "$PREFIX/bin"
install -m 755 "$BUILT_BINARY" "$BINARY"
ok "Binary installed"

# ── Create default config ────────────────────────

if [ ! -f "$CONFIG_DIR/config.json" ]; then
    info "Creating default config..."
    "$BINARY" --init
    ok "Config created at $CONFIG_DIR/config.json"
else
    ok "Config already exists at $CONFIG_DIR/config.json"
fi

# ── Install LaunchAgent ──────────────────────────

info "Installing LaunchAgent..."
mkdir -p "$PLIST_DIR"
cat > "$PLIST_PATH" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${PLIST_NAME}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${BINARY}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>${HOME}/Library/Logs/voyager-layers.log</string>
    <key>StandardErrorPath</key>
    <string>${HOME}/Library/Logs/voyager-layers.log</string>
</dict>
</plist>
PLIST

ok "LaunchAgent installed"

# ── Start the daemon ─────────────────────────────

info "Starting daemon..."
launchctl bootout "gui/$(id -u)/$PLIST_NAME" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"
ok "Daemon started"

echo ""
echo -e "${GREEN}${BOLD}  Done!${RESET}"
echo ""
echo -e "  ${DIM}Config:${RESET}  $CONFIG_DIR/config.json"
echo -e "  ${DIM}Logs:${RESET}    ~/Library/Logs/voyager-layers.log"
echo -e "  ${DIM}Binary:${RESET}  $BINARY"
echo ""
echo -e "  ${DIM}Next steps:${RESET}"
echo -e "    1. Run ${BOLD}voyager-layers --list${RESET} to see your input sources"
echo -e "    2. Edit ${BOLD}$CONFIG_DIR/config.json${RESET} to match your layout"
echo -e "    3. Restart: ${DIM}launchctl kickstart -k gui/$(id -u)/$PLIST_NAME${RESET}"
echo ""

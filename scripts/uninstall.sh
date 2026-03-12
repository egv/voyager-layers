#!/usr/bin/env bash
set -euo pipefail

PREFIX="${PREFIX:-/usr/local}"
PLIST_NAME="com.voyager-layers.daemon"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_NAME.plist"
BINARY="$PREFIX/bin/voyager-layers"
CONFIG_DIR="$HOME/.config/voyager-layers"

BOLD='\033[1m'
DIM='\033[2m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RESET='\033[0m'

ok()   { echo -e "  ${GREEN}✓${RESET} $1"; }
warn() { echo -e "  ${YELLOW}⚠${RESET} $1"; }

echo ""
echo -e "${BOLD}  voyager-layers uninstaller${RESET}"
echo -e "${DIM}  ─────────────────────────────${RESET}"
echo ""

# Stop daemon
launchctl bootout "gui/$(id -u)/$PLIST_NAME" 2>/dev/null && ok "Daemon stopped" || warn "Daemon was not running"

# Remove plist
[ -f "$PLIST_PATH" ] && rm "$PLIST_PATH" && ok "LaunchAgent removed" || warn "LaunchAgent not found"

# Remove binary
if [ -f "$BINARY" ]; then
    sudo rm "$BINARY"
    ok "Binary removed"
else
    warn "Binary not found at $BINARY"
fi

echo ""
read -p "  Remove config at $CONFIG_DIR? [y/N] " -n 1 -r
echo ""
if [[ $REPLY =~ ^[Yy]$ ]]; then
    rm -rf "$CONFIG_DIR"
    ok "Config removed"
else
    ok "Config kept at $CONFIG_DIR"
fi

echo ""
echo -e "  ${GREEN}${BOLD}Done.${RESET}"
echo ""

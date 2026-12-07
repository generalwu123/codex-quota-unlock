#!/bin/zsh
# One-shot installer for the current machine layout (macOS, opencodex already set up).
set -e
ROOT="$HOME/tools/ocx-usage-unlock"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT"
cp "$REPO/scripts/usage-relay.ts" "$REPO/scripts/appserver-filter.ts" "$REPO/scripts/codex-shim.sh" "$REPO/scripts/start-codex.sh" "$ROOT/"
chmod +x "$ROOT/codex-shim.sh" "$ROOT/start-codex.sh"
cp "$REPO/launchagent/com.ocx.usage-unlock.plist" "$HOME/Library/LaunchAgents/"
launchctl bootout "gui/$(id -u)/com.ocx.usage-unlock" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.ocx.usage-unlock.plist"
echo "relay installed; next: make-certs.sh, copy+patch the app, then start-codex.sh"

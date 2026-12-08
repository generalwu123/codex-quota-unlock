#!/bin/zsh
# One-shot installer: relay + LaunchAgent (macOS, opencodex already set up).
#   OCX_OUT_PROXY    local outbound proxy, default http://127.0.0.1:7897
#   OCX_UNLOCK_ROOT  install dir, default ~/tools/ocx-usage-unlock
set -e
ROOT="${OCX_UNLOCK_ROOT:-$HOME/tools/ocx-usage-unlock}"
PROXY="${OCX_OUT_PROXY:-http://127.0.0.1:7897}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BUN="${OCX_BUN:-$HOME/.local/lib/node_modules/@bitkyc08/opencodex/node_modules/bun/bin/bun.exe}"
[ -x "$BUN" ] || BUN="$(command -v bun)"
[ -x "$BUN" ] || { echo "bun not found; install bun or set OCX_BUN"; exit 1; }

mkdir -p "$ROOT/tls"
cp "$REPO/scripts/usage-relay.ts" "$REPO/scripts/appserver-filter.ts" \
   "$REPO/scripts/codex-shim.sh" "$REPO/scripts/start-codex.sh" "$ROOT/"
chmod +x "$ROOT/codex-shim.sh" "$ROOT/start-codex.sh"

sed -e "s|__BUN__|$BUN|g" -e "s|__ROOT__|$ROOT|g" -e "s|__PROXY__|$PROXY|g" \
  "$REPO/launchagent/com.ocx.usage-unlock.plist.template" \
  > "$HOME/Library/LaunchAgents/com.ocx.usage-unlock.plist"
launchctl bootout "gui/$(id -u)/com.ocx.usage-unlock" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.ocx.usage-unlock.plist"
echo "relay installed at $ROOT (proxy: $PROXY)"
echo "next: scripts/make-certs.sh, copy+patch the app (README steps 3-5), then $ROOT/start-codex.sh"

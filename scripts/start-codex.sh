#!/bin/zsh
# Launch the PATCHED app copy so the composer stays usable after quota exhaustion.
# Requires: com.ocx.usage-unlock relay (https://127.0.0.1:10101) + ocx proxy (10100).
#
# Hard-won lessons (2026-12-08, verified end-to-end on a second machine):
# - The env var the app-server actually reads is CODEX_APP_SERVER_CHATGPT_BASE_URL.
#   CODEX_API_BASE_URL is silently ignored -> remote control goes straight to
#   chatgpt.com and the unlock never applies.
# - The stock app and the copy share userData; Chromium's single-instance lock
#   means only one can run. If the stock app is running, launching the copy just
#   prints "Opening in existing browser session." and exits. Quit the stock app
#   first (this script does it for you).
# - A separate userData dir (CODEX_ELECTRON_USER_DATA_PATH / --user-data-dir)
#   does split the lock, but the main process strips that env before spawning
#   the app-server and resets CODEX_HOME, breaking the shim chain. Don't bother.
# - BUILD_FLAVOR=prod must be set; without it the app runs the dev flavor
#   (codex-dev.db, different update channel) and dies ~30s after launch.
# - ocx's own launcher refuses ad-hoc-signed bundles (OpenAI team 2DC432GLL2
#   check), so codex-shim.sh points straight at the copy's app-server binary.
set -e
ROOT="${OCX_UNLOCK_ROOT:-$HOME/tools/ocx-usage-unlock}"
COPY="${OCX_APP_COPY:-$HOME/Applications/ChatGPT.app}"
STOCK='/Applications/ChatGPT.app/Contents/MacOS/ChatGPT'

if pgrep -f "^$STOCK" >/dev/null; then
  osascript -e 'tell application "ChatGPT" to quit' 2>/dev/null || true
  for i in 1 2 3 4 5 6 7 8; do
    pgrep -f "^$STOCK" >/dev/null || break
    sleep 1
  done
  pkill -TERM -f "^$STOCK" 2>/dev/null || true
  sleep 2
fi

exec env CODEX_CLI_PATH="$ROOT/codex-shim.sh" \
     CODEX_APP_SERVER_CHATGPT_BASE_URL=https://127.0.0.1:10101/backend-api \
     CODEX_HOME="$HOME/.codex" \
     CODEX_CA_CERTIFICATE="$ROOT/tls/ca.pem" \
     NODE_EXTRA_CA_CERTS="$ROOT/tls/ca.pem" \
     SSL_CERT_FILE="$ROOT/tls/ca.pem" \
     BUILD_FLAVOR=prod \
     HTTPS_PROXY="${OCX_OUT_PROXY:-http://127.0.0.1:7897}" \
     HTTP_PROXY="${OCX_OUT_PROXY:-http://127.0.0.1:7897}" \
     NO_PROXY=localhost,127.0.0.1 \
     "$COPY/Contents/MacOS/ChatGPT"

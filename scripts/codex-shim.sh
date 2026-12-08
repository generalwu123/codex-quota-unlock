#!/bin/bash
# CODEX_CLI_PATH wrapper for the patched app copy's app-server.
# Runs the copy's own bundled binary directly: the copy is ad-hoc re-signed for
# the asar patch, so ocx's launcher (which requires the OpenAI signature, team
# 2DC432GLL2) would refuse it. Stdout passes through a second filter that drops
# the application network requirement so the loopback relay is allowed.
ROOT="${OCX_UNLOCK_ROOT:-$HOME/tools/ocx-usage-unlock}"
COPY="${OCX_APP_COPY:-$HOME/Applications/ChatGPT.app}"
REAL_LAUNCHER="$COPY/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
BUN="${OCX_BUN:-$HOME/.local/lib/node_modules/@bitkyc08/opencodex/node_modules/bun/bin/bun.exe}"
[ -x "$BUN" ] || BUN="$(command -v bun || true)"
FILTER="$ROOT/appserver-filter.ts"
if [ -n "$BUN" ] && [ -x "$BUN" ] && [ -f "$FILTER" ]; then
  exec "$REAL_LAUNCHER" "$@" > >(exec "$BUN" "$FILTER")
fi
exec "$REAL_LAUNCHER" "$@"

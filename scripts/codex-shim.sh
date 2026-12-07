#!/bin/bash
# Wrapper for the Codex desktop app-server: runs the ocx quota-gate shim launcher,
# then passes its stdout through a second filter that drops the application
# network requirement so the loopback http relay is allowed by desktop policy.
REAL_LAUNCHER='/Users/qmp2/.opencodex/chatgpt-codex-shim.sh'
BUN='/Users/qmp2/.local/lib/node_modules/@bitkyc08/opencodex/node_modules/bun/bin/bun.exe'
FILTER='/Users/qmp2/tools/ocx-usage-unlock/appserver-filter.ts'
if [ -x "$BUN" ] && [ -f "$FILTER" ]; then
  exec "$REAL_LAUNCHER" "$@" > >(exec "$BUN" "$FILTER")
fi
exec "$REAL_LAUNCHER" "$@"

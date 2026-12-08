# codex-quota-unlock

Keep the Codex / ChatGPT desktop app usable after the ChatGPT plan quota is
exhausted, while model traffic goes through a local provider proxy
(opencodex / ocx).

**Verified on two machines**: macOS 26 / ChatGPT desktop 26.1120.50957
(bundled Codex CLI 0.171.0-alpha.13.2) on 2026-12-07, and macOS / ChatGPT
desktop 26.1201.41126 (Codex CLI 0.174.0-alpha.17) on 2026-12-08 — end to end:
composer unlocked with quota exhausted, message sent and answered through the
ocx-routed model, remote control connected.

## What actually blocks sending

Three independent client-side gates:

1. Task-channel quota gate: the app-server account/rateLimits snapshot.
   opencodex's experimental chatgptDesktop.appServerShim already rewrites it.
2. UI account/workspace gate: the renderer queries /accounts/<id>/settings,
   /accounts/check and /wham/usage through the main process. On a free personal
   account the workspace lookup 401s, the workspace-policy atom goes to
   account-error and the composer is disabled. The main process also refuses to
   attach the ChatGPT token to non-OpenAI URLs, so a plain local relay gets
   432 'Workspace routing is unavailable' and the gate never clears.
3. Remote-control channel: wss://.../wham/remote/control/server must stay
   connected for phone/remote access; it follows chatgpt_base_url.

## How this repo clears them

- scripts/usage-relay.ts: local HTTPS relay on 127.0.0.1:10101 (Bun). Forwards
  chatgpt.com/backend-api (also /api/codex/* and /api/* prefixes used by the rust
  app-server), rewrites the plain quota lock in /wham/usage to allowed, answers
  personal-account workspace-settings 401 with an empty settings object, maps
  /accounts/check to /wham/accounts/check, and tunnels WebSockets upstream.
  Outbound goes through the user's local proxy (OCX_OUT_PROXY, default
  http://127.0.0.1:7897; set it to an empty string to go direct).
- scripts/appserver-filter.ts: second stdout filter on the app-server; drops
  requirements.application from configRequirements/read so the desktop network
  policy stays unrestricted and allows the loopback relay.
- scripts/codex-shim.sh: CODEX_CLI_PATH wrapper = the copy's own bundled
  app-server binary + filter. (ocx's launcher requires the original OpenAI
  signature, team 2DC432GLL2; any patched copy is ad-hoc re-signed and will be
  refused, so the shim must bypass it and point at the copy directly.)
- scripts/patch-asar.py: four equal-length patches to a COPY of app.asar:
  workspace-policy error states never lock the composer, and
  isDesktopAuthAllowedUrl accepts 127.0.0.1:10101 so the login token is attached
  to relayed requests.
- scripts/disable-asar-fuse.py: flips Electron's EmbeddedAsarIntegrityValidation
  fuse off in the copied framework binary so the patched asar passes integrity;
  then ad-hoc re-sign the copy.
- scripts/make-certs.sh: local CA + leaf for chatgpt.com/127.0.0.1. A self-signed
  leaf used as its own CA fails rust webpki (CaUsedAsEndEntity); a real CA chain
  fixes it. Trust the CA in the login keychain and pass it via
  CODEX_CA_CERTIFICATE, NODE_EXTRA_CA_CERTS, SSL_CERT_FILE.
- ~/.codex/config.toml: chatgpt_base_url = "https://127.0.0.1:10101/" so the rust
  app-server (remote control, accounts check) uses the relay too.
- ~/.codex/sqlite/codex.db: local_app_server_feature_enablement row
  remote_control=1 (prod build flavor reads codex.db, dev reads codex-dev.db).
- Launch env (scripts/start-codex.sh sets all of this):
  CODEX_CLI_PATH=.../codex-shim.sh,
  **CODEX_APP_SERVER_CHATGPT_BASE_URL=https://127.0.0.1:10101/backend-api**
  (this is the variable the app-server actually reads; CODEX_API_BASE_URL is
  silently ignored and remote control then goes straight to chatgpt.com),
  CODEX_HOME=~/.codex, BUILD_FLAVOR=prod, proxy env for outbound, CA env vars
  above. No system keychain trust needed: NODE_EXTRA_CA_CERTS is enough for
  the Node layer, CODEX_CA_CERTIFICATE for the rust layer.
- launchagent/com.ocx.usage-unlock.plist.template: keeps the relay alive;
  install.sh fills in your bun path, install root and proxy.

## Gotchas that cost us hours (read before debugging)

- **"Opening in existing browser session." and the copy exits**: the stock app
  is still running. Stock app and copy share userData and Chromium's
  single-instance lock lets only one live. start-codex.sh quits the stock app
  first. Trying to split them with CODEX_ELECTRON_USER_DATA_PATH /
  --user-data-dir does not work: the main process strips that env before
  spawning the app-server and resets CODEX_HOME, breaking the shim chain.
- **Copy dies ~30s after launch**: BUILD_FLAVOR=prod missing from the launch
  env; the app runs the dev flavor (codex-dev.db, different update channel).
- **"Couldn't load workspace settings" / greyed-out send button on the STOCK
  app**: config.toml points chatgpt_base_url at the relay, but the stock app
  has none of the CA env vars, so every request fails TLS. Either launch via
  start-codex.sh (the copy), or remove chatgpt_base_url for stock usage.
- **401 from the relay is normal without a login token** — it means TLS and
  routing work; the desktop app attaches its real token itself.

## Install

1. Install opencodex and run ocx sync. (The appServerShim config is optional
   here: this repo's shim talks to the copy's app-server directly and does
   not go through ocx's launcher.)
2. scripts/install.sh (relay + LaunchAgent). Set OCX_OUT_PROXY if your local
   proxy is not http://127.0.0.1:7897.
3. scripts/make-certs.sh. Keychain trust is optional — start-codex.sh passes
   the CA via env vars, which is sufficient (verified without keychain trust).
4. Copy /Applications/ChatGPT.app to ~/Applications/ChatGPT.app; then
   python3 scripts/patch-asar.py ~/Applications/ChatGPT.app/Contents/Resources/app.asar
   python3 scripts/disable-asar-fuse.py ~/Applications/ChatGPT.app
   codesign --force --deep --sign - ~/Applications/ChatGPT.app
5. Add chatgpt_base_url to ~/.codex/config.toml; insert the remote_control=1
   enablement row into ~/.codex/sqlite/codex.db.
6. ~/tools/ocx-usage-unlock/start-codex.sh — it quits the stock app if needed
   and launches the copy with the full env. Paths are portable ($HOME-based);
   override with OCX_UNLOCK_ROOT / OCX_APP_COPY / OCX_BUN if your layout differs.

## Verification

Machine 1 (2026-12-07, desktop 26.1120.50957):
- Send button enabled with quota exhausted; test message sent and answered by
  bailian/qwen4-max via ocx (turn/completed in the app-server log).
- /wham/usage through the relay returns allowed:true, limit_reached:false.
- Remote control: 'remote control enable requested ... current_status=Connected'.

Machine 2 (2026-12-08, desktop 26.1201.41126):
- Same three checks pass; additionally verified the failure modes documented
  in Gotchas above (wrong env var name, single-instance lock, dev-flavor death,
  stock-app TLS wall) and fixed the scripts accordingly.
- No keychain trust and no password prompt needed on this machine.

## Related work

- tempest2023/codex-clean: hides the usage banner and unblocks the composer via
  CDP renderer injection, no bundle modification. Complementary: it does not fix
  the workspace-policy / token-attachment gates or remote control; this repo
  does, at the cost of patching an app copy.
- lidge-jun/opencodex: provider proxy and the app-server quota-gate shim this
  builds on.
- RyensX/OpenCodex: browser-based remote access middleware (different approach
  to phone access).

## Caveats

- App auto-update replaces the copy/config; re-run patches after updates.
- ocx sync may rewrite config.toml; re-add chatgpt_base_url if dropped.
- Only the plain quota lock is lifted; spend-control / credit blocks stay.
- This does not grant quota; the backend that receives the request decides.

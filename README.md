# codex-quota-unlock

Keep the Codex / ChatGPT desktop app usable after the ChatGPT plan quota is
exhausted, while model traffic goes through a local provider proxy
(opencodex / ocx).

**Status: private draft.** Verified on macOS 26 / ChatGPT desktop 26.1120.50957
(bundled Codex CLI 0.171.0-alpha.13.2) on 2026-12-07. Test on a second machine
before making public.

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
  http://127.0.0.1:1082).
- scripts/appserver-filter.ts: second stdout filter on the app-server; drops
  requirements.application from configRequirements/read so the desktop network
  policy stays unrestricted and allows the loopback relay.
- scripts/codex-shim.sh: CODEX_CLI_PATH wrapper = ocx shim launcher + filter.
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
- Launch env: CODEX_CLI_PATH=.../codex-shim.sh,
  CODEX_API_BASE_URL=https://127.0.0.1:10101, BUILD_FLAVOR=prod, proxy env for
  outbound, CA env vars above.
- launchagent/com.ocx.usage-unlock.plist: keeps the relay alive.

## Install (second machine)

1. Install opencodex, run ocx sync, enable the shim:
   ocx config set chatgptDesktop '{"appServerShim":true}'
2. scripts/install.sh (relay + LaunchAgent).
3. scripts/make-certs.sh; trust tls/ca.pem in Keychain Access.
4. Copy /Applications/ChatGPT.app to ~/Applications/ChatGPT.app; then
   python3 scripts/patch-asar.py ~/Applications/ChatGPT.app/Contents/Resources/app.asar
   python3 scripts/disable-asar-fuse.py ~/Applications/ChatGPT.app
   codesign --force --deep --sign - ~/Applications/ChatGPT.app
5. Add chatgpt_base_url to ~/.codex/config.toml; insert the remote_control=1
   enablement row into ~/.codex/sqlite/codex.db.
6. scripts/start-codex.sh (edit paths/CA env to match).

## Verification done on machine 1

- Send button enabled with quota exhausted; test message sent and answered by
  bailian/qwen4-max via ocx (turn/completed in the app-server log).
- /wham/usage through the relay returns allowed:true, limit_reached:false.
- Remote control: 'remote control enable requested ... current_status=Connected'.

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

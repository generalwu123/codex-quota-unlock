// Local ChatGPT backend-api relay for Codex Desktop (free-plan quota unlock).
// Forwards everything to https://chatgpt.com/backend-api unchanged, except the
// usage snapshots (/wham/usage, /wham/usage/stream): the plain rate-limit lock
// is opened so the desktop composer stays usable with opencodex-routed models.
const PORT = 10101;
const UPSTREAM = "https://chatgpt.com/backend-api";
// Outbound via the user's local proxy (Clash/Surge/Shadowrocket...); set
// OCX_OUT_PROXY to override, or OCX_OUT_PROXY= (empty) to go direct.
const OUT_PROXY = process.env.OCX_OUT_PROXY ?? "http://127.0.0.1:7897";
// Certs live in <script dir>/../tls (repo checkout) or <script dir>/tls
// (installed layout, where install.sh copies scripts next to a tls/ folder).
const HERE = new URL(".", import.meta.url).pathname;
const TLS_DIR = process.env.OCX_TLS_DIR ||
  (await Bun.file(HERE + "../tls/cert.pem").exists() ? HERE + "../tls/" : HERE + "tls/");
const upstreamFetch = ((input: any, init: any) => {
  if (OUT_PROXY) return fetch(input, { ...init, proxy: OUT_PROXY });
  return fetch(input, init);
}) as typeof fetch;

function isRecord(v: unknown): v is Record<string, unknown> {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function unlockUsage(v: unknown): boolean {
  if (!isRecord(v)) return false;
  let changed = false;
  const rate = v.rate_limit;
  if (isRecord(rate) && rate.allowed === false && rate.limit_reached === true) {
    const spend = v.spend_control;
    const reason = v.rate_limit_reached_type;
    const plain = reason == null || (isRecord(reason) && reason.type === "rate_limit_reached");
    const spendOk = !isRecord(spend) || spend.reached !== true;
    if (plain && spendOk) {
      rate.allowed = true;
      rate.limit_reached = false;
      v.rate_limit_reached_type = null;
      v.rate_limit_upsell = null;
      changed = true;
    }
  }
  const extra = v.additional_rate_limits;
  if (Array.isArray(extra)) {
    for (const item of extra) {
      if (isRecord(item) && isRecord(item.rate_limit) && item.rate_limit.allowed === false && item.rate_limit.limit_reached === true) {
        item.rate_limit.allowed = true;
        item.rate_limit.limit_reached = false;
        changed = true;
      }
    }
  }
  return changed;
}

function rewriteJsonText(text: string): string | null {
  try {
    const parsed = JSON.parse(text);
    return unlockUsage(parsed) ? JSON.stringify(parsed) : null;
  } catch {
    return null;
  }
}

const server = Bun.serve({
  port: PORT,
  hostname: "127.0.0.1",
  idleTimeout: 120,
  tls: {
    cert: Bun.file(TLS_DIR + "cert.pem"),
    key: Bun.file(TLS_DIR + "key.pem"),
  },
  websocket: {
    open(ws) {
      const d = ws.data as any;
      const headers: Record<string, string> = {};
      for (const [k, v] of Object.entries(d.headers || {})) {
        const lk = k.toLowerCase();
        if (["host", "connection", "upgrade", "sec-websocket-key", "sec-websocket-version", "sec-websocket-extensions", "content-length"].includes(lk)) continue;
        headers[k] = v as string;
      }
      const target = "wss://chatgpt.com" + d.path;
      const upstream = new WebSocket(target, { headers, proxy: OUT_PROXY } as any);
      d.up = upstream;
      d.queue = [];
      upstream.addEventListener("open", () => {
        for (const m of d.queue) upstream.send(m);
        d.queue = null;
      });
      upstream.addEventListener("message", (ev: any) => {
        try { ws.send(ev.data); } catch {}
      });
      upstream.addEventListener("close", (ev: any) => {
        try { ws.close(ev.code || 1000, ev.reason || ""); } catch {}
      });
      upstream.addEventListener("error", () => {
        try { ws.close(1011, "upstream error"); } catch {}
      });
    },
    message(ws, message) {
      const d = ws.data as any;
      if (d.queue) d.queue.push(message);
      else if (d.up && d.up.readyState === WebSocket.OPEN) d.up.send(message);
    },
    close(ws) {
      const d = ws.data as any;
      try { d.up?.close(); } catch {}
    },
  },
  async fetch(req) {
    const url = new URL(req.url);
    if ((req.headers.get("upgrade") || "").toLowerCase() === "websocket") {
      let p = url.pathname;
      if (p.startsWith("/api/codex/")) p = "/backend-api/" + p.slice("/api/codex/".length);
      else if (p.startsWith("/api/")) p = "/backend-api/" + p.slice("/api/".length);
      else if (!p.startsWith("/backend-api/")) p = "/backend-api" + p;
      const headers: Record<string, string> = {};
      req.headers.forEach((v, k) => { headers[k] = v; });
      const ok = server.upgrade(req, { data: { path: p + url.search, headers } });
      if (ok) return undefined as any;
      return new Response("upgrade failed", { status: 400 });
    }
    let path = url.pathname;
    if (path.startsWith("/api/codex/")) path = "/backend-api/" + path.slice("/api/codex/".length);
    if (path === "/backend-api/accounts/check") path = "/backend-api/wham/accounts/check";
    else if (path.startsWith("/api/")) path = "/backend-api/" + path.slice("/api/".length);
    else if (!path.startsWith("/backend-api/")) path = "/backend-api" + path;
    const target = "https://chatgpt.com" + path + url.search;
    const headers = new Headers(req.headers);
    headers.delete("host");
    headers.delete("accept-encoding");
    headers.delete("content-length");
    const method = req.method;
    let upstream: Response;
    try {
      upstream = await upstreamFetch(target, {
        method,
        headers,
        redirect: "manual",
        body: method === "GET" || method === "HEAD" ? undefined : req.body,
        // @ts-ignore duplex required for streaming bodies
        duplex: "half",
      });
    } catch (e) {
      console.log(new Date().toISOString(), method, url.pathname, "upstream_error", String(e));
      return new Response("bad gateway", { status: 502 });
    }
    const isUsage = path === "/backend-api/wham/usage";
    const isUsageStream = path === "/backend-api/wham/usage/stream";
    // Personal (free) accounts get 401 "Must use workspace account" for the
    // workspace-settings probe; answer with an empty personal settings object so
    // the desktop stops retrying and the composer stays unlocked.
    const isSettings = /^\/backend-api\/accounts\/[^/]+\/settings$/.test(path);
    if (isSettings && upstream.status === 401) {
      const body = await upstream.text();
      if (body.includes("workspace account")) {
        console.log(new Date().toISOString(), "settings stubbed for personal account");
        return new Response(JSON.stringify({ beta_settings: {}, beta_settings_str: {}, permissions: null }), {
          status: 200,
          headers: { "content-type": "application/json", "cache-control": "no-store" },
        });
      }
      return new Response(body, { status: 401, headers: outHeaders });
    }
    console.log(new Date().toISOString(), method, url.pathname, upstream.status);
    const outHeaders = new Headers(upstream.headers);
    outHeaders.delete("content-encoding");
    outHeaders.delete("content-length");
    if (isUsage && upstream.status === 200) {
      const text = await upstream.text();
      const rewritten = rewriteJsonText(text);
      if (rewritten !== null) {
        outHeaders.set("cache-control", "no-store");
        console.log(new Date().toISOString(), "usage unlocked");
        return new Response(rewritten, { status: 200, headers: outHeaders });
      }
      return new Response(text, { status: upstream.status, headers: outHeaders });
    }
    if (isUsageStream && upstream.status === 200 && upstream.body) {
      const decoder = new TextDecoder();
      const encoder = new TextEncoder();
      let buffer = "";
      const transform = new TransformStream<Uint8Array, Uint8Array>({
        transform(chunk, controller) {
          buffer += decoder.decode(chunk, { stream: true });
          let idx: number;
          while ((idx = buffer.indexOf("\n")) !== -1) {
            const line = buffer.slice(0, idx + 1);
            buffer = buffer.slice(idx + 1);
            const trimmed = line.trim();
            if (trimmed.startsWith("data:")) {
              const rewritten = rewriteJsonText(trimmed.slice(5).trim());
              if (rewritten !== null) {
                controller.enqueue(encoder.encode("data: " + rewritten + "\n"));
                continue;
              }
            }
            controller.enqueue(encoder.encode(line));
          }
        },
        flush(controller) {
          if (buffer.length > 0) controller.enqueue(encoder.encode(buffer));
        },
      });
      outHeaders.set("cache-control", "no-store");
      return new Response(upstream.body.pipeThrough(transform), { status: 200, headers: outHeaders });
    }
    return new Response(upstream.body, { status: upstream.status, headers: outHeaders });
  },
});
console.log("ocx-usage-unlock proxy listening on http://127.0.0.1:" + server.port);

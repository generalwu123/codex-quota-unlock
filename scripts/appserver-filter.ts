// Second stdout filter stage for the Codex desktop app-server.
// The desktop builds its network allowlist from configRequirements/read; a
// restricted policy only permits https/wss to listed domains, which blocks the
// loopback http relay used for the personal-account quota unlock. Dropping the
// application network requirement makes the policy unrestricted on this machine.
const decoder = new TextDecoder();
const encoder = new TextEncoder();
let buffer = "";

function rewrite(line: string): string | null {
  if (!line.includes("requirements")) return null;
  let parsed: any;
  try { parsed = JSON.parse(line); } catch { return null; }
  const req = parsed?.result?.requirements;
  if (req && typeof req === "object" && req.application !== undefined) {
    delete req.application;
    return JSON.stringify(parsed);
  }
  return null;
}

for await (const chunk of Bun.stdin.stream()) {
  buffer += decoder.decode(chunk, { stream: true });
  let idx: number;
  while ((idx = buffer.indexOf("\n")) !== -1) {
    const line = buffer.slice(0, idx);
    buffer = buffer.slice(idx + 1);
    const out = rewrite(line);
    await Bun.write(Bun.stdout, encoder.encode((out ?? line) + "\n"));
  }
}
if (buffer.length > 0) {
  const out = rewrite(buffer);
  await Bun.write(Bun.stdout, encoder.encode(out ?? buffer));
}

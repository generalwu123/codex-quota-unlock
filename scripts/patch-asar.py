#!/usr/bin/env python3
"""Equal-length patches to a Codex/ChatGPT desktop app.asar copy.

Usage: python3 patch-asar.py /path/to/app.asar
Keeps byte length identical so the asar header offsets stay valid.
Patches:
  1. workspace-policy "account-error" -> "hidden" (free personal accounts have no
     workspace; the failed workspace lookup must not lock the composer).
  2. workspace-policy settings/policy query error states -> never error.
  3. isDesktopAuthAllowedUrl: allow attaching the ChatGPT login token to the
     local relay host 127.0.0.1:10101 (otherwise every relayed request 432s).
"""
import sys

def sub(data, old, new):
    assert len(new) <= len(old), (len(old), len(new))
    new = new + b" " * (len(old) - len(new))
    n = data.count(old)
    if n != 1:
        raise SystemExit(f"pattern found {n} times (expected 1): {old[:60]!r}")
    return data.replace(old, new)

def main(path):
    data = open(path, "rb").read()
    data = sub(data,
        b'if("unavailable"===n.status)return{status:"account-error"}',
        b'if("unavailable"===n.status)return{status:"hidden"}')
    data = sub(data,
        b'if(o.isError||o.isPending&&o.isFetched)return{status:"error",accountId:r,isFetching:o.isFetching}',
        b'if(!1)return{status:"error",accountId:r,isFetching:o.isFetching}')
    data = sub(data,
        b'if(d||c&&m)return{status:"error",accountId:r,identity:l,isFetching:v}',
        b'if(!1)return{status:"error",accountId:r,identity:l,isFetching:v}')
    data = sub(data,
        b'if("localhost"===r||"localhost:8000"===r)return!0;',
        b'if(["localhost","127.0.0.1:10101"].includes(r))return!0;')
    open(path, "wb").write(data)
    print("patched", path)

if __name__ == "__main__":
    main(sys.argv[1])

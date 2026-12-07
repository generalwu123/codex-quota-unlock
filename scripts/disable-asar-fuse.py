#!/usr/bin/env python3
"""Turn off Electron's EmbeddedAsarIntegrityValidation fuse in the Codex Framework
binary of an app COPY, so a patched app.asar passes the integrity check.

Usage: python3 disable-asar-fuse.py '/path/to/ChatGPT.app'
After running, re-sign: codesign --force --deep --sign - '/path/to/ChatGPT.app'
"""
import sys, os

SENTINEL = b"dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX"

def main(app):
    fw = os.path.join(app, "Contents/Frameworks/Codex Framework.framework/Versions/Current/Codex Framework")
    if not os.path.exists(fw):
        fw = os.path.join(app, "Contents/Frameworks/Electron Framework.framework/Versions/Current/Electron Framework")
    data = bytearray(open(fw, "rb").read())
    i = data.find(SENTINEL)
    if i < 0:
        raise SystemExit("fuse sentinel not found")
    base = i + len(SENTINEL)
    assert data[base] == 1, "unexpected fuse wire version"
    length = data[base + 1]
    # fuse order: RunAsNode, CookieEncryption, NodeOptions, NodeCliInspect,
    # EmbeddedAsarIntegrityValidation, ...
    idx = base + 2 + 4
    if data[idx] != 0x31:
        raise SystemExit("EmbeddedAsarIntegrityValidation fuse not enabled; nothing to do")
    data[idx] = 0x30
    open(fw, "wb").write(bytes(data))
    print("fuse disabled in", fw)

if __name__ == "__main__":
    main(sys.argv[1])

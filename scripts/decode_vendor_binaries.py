#!/usr/bin/env python3
"""Decode base64-stored binary payloads before building.

The repo keeps binary files (.hwx ANE templates, libxpf.dylib, AppIcon PNG)
as `.b64` text so the whole tree stays text-only. Run this once after
checkout; build_ipa.sh does it automatically.
"""
import base64
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def main() -> None:
    count = 0
    for b64 in sorted(ROOT.rglob("*.b64")):
        if ".git" in b64.parts or "build" in b64.parts:
            continue
        out = b64.with_suffix("")
        out.write_bytes(base64.b64decode(b64.read_text()))
        count += 1
    print(f"Decoded {count} binary payloads")

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Prints the reason of a crash report (.ips) and the stack of the thread that failed."""
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    f.readline()
    r = json.load(f)
print("CRASH", r.get("captureTime"), r.get("exception"), r.get("termination"))
for name, lines in (r.get("asi") or {}).items():
    print("  ", name, lines)
images = r.get("usedImages", [])
thread = next((t for t in r.get("threads", []) if t.get("triggered")), {"frames": []})
print("  thread", thread.get("name") or thread.get("queue"))
for frame in (r.get("lastExceptionBacktrace") or [])[:25] + thread["frames"][:45]:
    at = frame.get("imageIndex", -1)
    image = images[at].get("name", "?") if 0 <= at < len(images) else "?"
    place = f"{frame['sourceFile']}:{frame.get('sourceLine', '')}" if "sourceFile" in frame else ""
    print(f"    {image:28} {frame.get('symbol', hex(frame.get('imageOffset', 0)))} {place}")

"""Prints where the app stood still during the interface tests: python3 stalls.py trace.txt

The trace has lines of the app (App/Trace.swift) and of the tests (mark in ScreensTests.swift):
a time, who wrote it and the text. The stack of the main thread stands right before its "stall".
"""
import re
import subprocess
import sys

LINE = re.compile(r"^(\d+\.\d+) (app|test) (.*)$")
FRAME = re.compile(r"^\d+\s+(\S+)\s+0x[0-9a-f]+\s+(.*?)\s*(?:\+ \d+)?$")


def demangle(names):
    try:
        out = subprocess.run(["xcrun", "swift-demangle", "--simplified"], input="\n".join(names), capture_output=True, text=True, timeout=60)
        lines = out.stdout.split("\n")
        return dict(zip(names, lines)) if len(lines) >= len(names) else {}
    except (OSError, subprocess.SubprocessError):
        return {}


stalls, frames, doing = [], [], []
for raw in open(sys.argv[1], encoding="utf-8", errors="replace"):
    line = raw.rstrip("\n")
    m = LINE.match(line)
    if not m:
        f = FRAME.match(line)
        if f:
            frames.append((f.group(1), f.group(2)))
        continue
    time, who, text = float(m.group(1)), m.group(2), m.group(3)
    if who == "test" or text == "start":
        doing.append((time, text))
    elif text.startswith("stall"):
        # A stall is noted after it ended, with the time it began.
        during = [t for at, t in doing if at <= time + 0.05]
        stalls.append((float(text.split()[1]), during[-1] if during else "", frames))
        frames = []

names = demangle(sorted({name for _, _, f in stalls for _, name in f})) if stalls else {}
print(f"Stalls: {len(stalls)}, together {sum(s for s, _, _ in stalls):.1f} s")
for seconds, during, stack in sorted(stalls, key=lambda s: -s[0])[:12]:
    print(f"  {seconds:.2f} s  after: {during}")
    shown = 0
    # The first frames belong to the signal itself. Own code says most, the top of the stack the rest.
    useful = [(lib, names.get(name, name)) for lib, name in stack if "Trace" not in names.get(name, name) and name != "_sigtramp"]
    top = useful[:3]
    own = [x for x in useful[3:] if x[0].startswith("ProjectA")]
    for lib, name in top + own[:5]:
        print(f"      {lib[:22]:22} {name[:150]}")
        shown += 1
    if not shown:
        print("      (no stack)")

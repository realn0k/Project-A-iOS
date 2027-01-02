"""Prints where the app stood still during the interface tests: python3 stalls.py trace.txt

The trace has lines of the app (App/Trace.swift) and of the tests (mark in ScreensTests.swift):
a time, who wrote it and the text. Stacks of the main thread, one for every look at it, stand right
before their "stall".
"""
import collections
import re
import subprocess
import sys

LINE = re.compile(r"^(\d+\.\d+) (app|test) (.*)$")
FRAME = re.compile(r"^(\d+)\s+(\S+)\s+0x[0-9a-f]+\s+(.*?)\s*(?:\+ \d+)?$")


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
            if f.group(1) == "0" or not frames:
                frames.append([])
            frames[-1].append((f.group(2), f.group(3)))
        continue
    time, who, text = float(m.group(1)), m.group(2), m.group(3)
    if who == "test" or text == "start":
        doing.append((time, text))
    elif text.startswith("stall"):
        # A stall is noted after it ended, with the time it began.
        during = [t for at, t in doing if at <= time + 0.05]
        stalls.append((float(text.split()[1]), during[-1] if during else "", frames))
        frames = []

names = demangle(sorted({name for _, _, looks in stalls for f in looks for _, name in f})) if stalls else {}
print(f"Stalls: {len(stalls)}, together {sum(s for s, _, _ in stalls):.1f} s")
for seconds, during, looks in sorted(stalls, key=lambda s: -s[0])[:12]:
    print(f"  {seconds:.2f} s  after: {during}; looks: {len(looks)}, deepest: {max(map(len, looks), default=0)} calls")
    # The first frames belong to the signal itself. Own code says most, the top of the stack the rest.
    top, own = collections.Counter(), collections.Counter()
    for stack in looks:
        useful = [(lib, names.get(name, name)) for lib, name in stack if "Trace" not in names.get(name, name) and name != "_sigtramp"]
        top.update(useful[:1])
        own.update({x for x in useful if x[0].startswith("ProjectA") and x[1] != "main"})
    for found, most in ((top, 3), (own, 14)):
        for (lib, name), n in found.most_common(most):
            print(f"      {n:3} {lib[:20]:20} {name[:170]}")
    if not looks:
        print("      (no stack)")

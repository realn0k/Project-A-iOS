#!/usr/bin/env python3
"""Follows the app in the simulator: processor time and memory every second, and where it is busy.

An app that lies still has nothing to do. When it works for three seconds without a break, `sample`
writes down its stacks. Ends when the file given as the second argument appears.
"""
import os
import subprocess
import sys
import time

out, stop = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
busy, taken, last = 0, 0, {}
with open(os.path.join(out, "load.txt"), "w") as log:
    while not os.path.exists(stop):
        rows = subprocess.run(["ps", "-axo", "pid=,time=,rss=,args="], capture_output=True, text=True).stdout.splitlines()
        now = time.time()
        for row in rows:
            p = row.split(None, 3)
            if len(p) < 4 or "/ProjectA.app/ProjectA" not in p[3].split(" ")[0]:
                continue
            parts = [float(x) for x in p[1].split(":")]
            used = sum(x * 60 ** i for i, x in enumerate(reversed(parts)))
            before = last.get(p[0])
            last[p[0]] = (now, used)
            if not before:
                continue
            share = (used - before[1]) / max(0.1, now - before[0]) * 100
            log.write(f"{now:.1f} {p[0]} {share:.0f}% {int(p[2]) // 1024} MB\n")
            log.flush()
            busy = busy + 1 if share > 60 else 0
            if busy >= 3 and taken < 6:
                taken += 1
                busy = 0
                target = os.path.join(out, f"busy-{taken}-{int(now)}.txt")
                subprocess.run(["sample", p[0], "2", "-mayDie", "-file", target], capture_output=True)
        time.sleep(1)

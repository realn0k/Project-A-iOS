#!/usr/bin/env python3
"""Finds icons in the code that the oldest supported iOS does not have: there they would be empty.

Needs a Mac, which knows since when every symbol exists. tools/check.sh runs it.
The icon library (Resources/icons.txt) is only counted, the app leaves out what is missing.
"""
import glob
import os
import plistlib
import re
import sys

OLDEST = (17, 0)
LIST = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
with open(LIST, "rb") as f:
    data = plistlib.load(f)
releases = {year: tuple(int(n) for n in r["iOS"].split(".")) for year, r in data["year_to_release"].items() if "iOS" in r}
since = {name: releases.get(year, (99, 0)) for name, year in data["symbols"].items()}

word = r"[a-z0-9]+(?:\.[a-z0-9]+)*"
# In these places the text can only be the name of a symbol.
named = re.compile(r'(?:systemImage|systemName|systemImageName|icon)\s*:\s*"(' + word + r')"|sf:(' + word + r")")
# "systemName: on ? "a" : "b"": both are names.
either = re.compile(r'(?:systemImage|systemName|systemImageName)\s*:[^,"]*\?\s*"(' + word + r')"\s*:\s*"(' + word + r')"')
quoted = re.compile(r'"(' + word + r')"')

bad, others = 0, set()
files = [p for d in ("App", "Core", "Shared", "Widgets") for p in sorted(glob.glob(d + "/*.swift"))]
files += [p for p in sorted(glob.glob("Resources/*.txt")) if not p.endswith("icons.txt")]
for path in files:
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            sure = {a or b for a, b in named.findall(line)} | {n for pair in either.findall(line) for n in pair}
            # Any other text that happens to be a symbol is one as well.
            words = set(quoted.findall(line))
            maybe = {t for t in words if t in since}
            others |= {t for t in words - sure - maybe if "." in t}
            for name in sorted(sure | maybe):
                if name not in since:
                    bad += 1
                    print(f"{path}:{number}: error: no symbol {name}")
                elif since[name] > OLDEST:
                    bad += 1
                    print(f"{path}:{number}: error: {name} needs iOS {'.'.join(map(str, since[name]))}")

with open("Resources/icons.txt", encoding="utf-8") as f:
    icons = [line.split("|")[0].strip() for line in f if "|" in line and not line.startswith("#")]
symbols = [i for i in icons if i.isascii()]
late = [i for i in symbols if since.get(i, (99, 0)) > OLDEST]
print("not icons:", " ".join(sorted(others)))
print(f"-- {bad} wrong icons in the code; library: {len(icons)}, not in iOS {OLDEST[0]}: {len(late)} {' '.join(late)}")
sys.exit(1 if bad else 0)

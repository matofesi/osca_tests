#!/usr/bin/env python3
"""Writes lib/sine.inc: 256 signed words, sin(2*pi*i/256) * 16384."""
import math
print("; made by tools/mksine.py: sin(2*pi*i/256) * 16384, signed words")
v = [round(math.sin(2 * math.pi * i / 256) * 16384) & 0xFFFF for i in range(256)]
for i in range(0, 256, 8):
    print("        dw " + ",".join("$%04x" % x for x in v[i:i + 8]))

#!/usr/bin/env python3
"""Runs the programs in osca_headless and compares screenshots with ref/.

Each program is started from FLOS with a frame number as its argument, so it freezes on
that frame. Two pictures are taken: the frozen frame, and FLOS after a key was pressed
(this proves the clean return, and shows PASS / FAIL of the self-checking programs).

usage: runtests.py [--accept] [program ...]

OSCA_HEADLESS=path/to/osca_headless uses another emulator than the installed Flatpak.
"""
import os, pathlib, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageChops

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD, REF = ROOT / "build", ROOT / "ref"

def freezes(name):
    """Frames to freeze on: $40, or a line '; test frames: 40,140' (hex) in the source."""
    m = re.search(r"^; test frames: *([0-9a-fA-F, ]+)$", (ROOT / "src" / f"{name}.asm").read_text(), re.M)
    return [int(x, 16) for x in (m[1] if m else "40").split(",")]

def pictures(name):
    return [f"run{i + 1 if i else ''}" for i in range(len(freezes(name)))] + ["exit"]

warnings = {}

def run(job):
    name, index, freeze = job
    shot = 700 + 2 * (freeze & 0xfff)   # emulator frames (50 = 1 second), with time to set up
                                    # (MEGADEMO: bits 15:12 of the argument = first part)
    key, end = shot + 10, shot + 100
    prefix = BUILD / f"{name}{index}_"
    emulator = [os.environ["OSCA_HEADLESS"]] if os.environ.get("OSCA_HEADLESS") else [
        "flatpak", "run", f"--filesystem={ROOT}", "--command=osca_headless", "io.github.osca_emu"]
    cmd = emulator + ["--view", "tv",
           "--type", f"rx ! {freeze:x}\\n", "--serial-send", f"{BUILD / name}.flx@200",
           "--type", " ", "--type-after", str(key),
           "--frames", str(end), "--shots", f"{shot},{end}", "--shot-prefix", str(prefix),
           "--out", str(BUILD / f"{name}{index}_final.png")]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
    if r.returncode:
        sys.exit(r.stdout + r.stderr)
    # things that go wrong on real hardware (osca-emu after 0.3.1); PRBCOP does it on purpose
    if name != "prbcop":
        warnings[name] = [l for l in r.stderr.splitlines() if l.startswith("warning: LineCop")]
    todo = [(shot, pictures(name)[index])] + ([(end, "exit")] if index == 0 else [])
    for frame, what in todo:
        img = Image.open(f"{prefix}{frame}.ppm").convert("RGB")
        img.save(BUILD / f"{name}_{what}.png")

def main():
    args = sys.argv[1:]
    accept = "--accept" in args
    names = [a for a in args if a != "--accept"] or sorted(p.stem for p in (ROOT / "src").glob("*.asm"))
    bad = 0
    jobs = [(n, i, f) for n in names for i, f in enumerate(freezes(n))]
    # each program has its own emulator: run some at the same time, but leave a CPU free
    workers = max(1, min(len(jobs), (os.cpu_count() or 2) - 1))
    with ThreadPoolExecutor(workers) as pool:
        list(pool.map(run, jobs))
    for name in names:
        for what in pictures(name):
            new, ref = BUILD / f"{name}_{what}.png", REF / f"{name}_{what}.png"
            if accept:
                REF.mkdir(exist_ok=True)
                ref.write_bytes(new.read_bytes())
                res = "accepted"
            elif not ref.exists():
                res, bad = "NO REFERENCE", bad + 1
            else:
                a, b = Image.open(new), Image.open(ref)
                same = a.size == b.size and ImageChops.difference(a, b).getbbox() is None
                res = "ok" if same else "DIFFERENT"
                bad += not same
            print(f"{name:10} {what:5} {res}", flush=True)
        for line in warnings.get(name, []):
            print(f"{name:10} {line}")
            bad += 1
    sys.exit(1 if bad else 0)

main()

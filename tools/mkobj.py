#!/usr/bin/env python3
"""Makes lib/objects.inc: wireframe objects and dot shapes. Coordinates are signed bytes;
no point is further than 90 from the centre: with perspective 96 pixels, inside the
cleared box of lib/page3d.asm."""
import math, pathlib
out = ["; made by tools/mkobj.py"]
def rows(vals, n=15):
    for i in range(0, len(vals), n):
        out.append("        db " + ",".join(f"0-{-v}" if v < 0 else str(v) for v in vals[i:i+n]))
def norm(pts, r):
    m = max(math.dist(p, (0, 0, 0)) for p in pts)
    return [tuple(round(c * r / m) for c in p) for p in pts]
def wire(name, pts, edges, r=90):
    out.append(f"{name}  db {len(pts)},{len(edges)}       ; points, edges")
    rows([c for p in norm(pts, r) for c in p])
    rows([i for e in edges for i in e], 16)

# OSCA: every letter is strokes, front and back, joined at each point
W, H, D, gap = 38, 26, 11, 11
letters = [([(0,-1),(1,-1),(1,1),(0,1)], [(0,1),(1,2),(2,3),(3,0)]),
           ([(1,-1),(0,-1),(0,0),(1,0),(1,1),(0,1)], [(i,i+1) for i in range(5)]),
           ([(1,-1),(0,-1),(0,1),(1,1)], [(i,i+1) for i in range(3)]),
           ([(0,1),(0,0),(0,-1),(1,-1),(1,0),(1,1)], [(i,i+1) for i in range(5)]+[(1,4)])]
P, E = [], []
x0 = -(4*W + 3*gap)/2
for pts, eds in letters:
    n = len(P)
    P += [(x0+x*W, y*H, -D) for x, y in pts]; k = len(pts)
    P += [(x0+x*W, y*H, D) for x, y in pts]
    E += [(n+a, n+b) for a, b in eds] + [(n+k+a, n+k+b) for a, b in eds] + [(n+i, n+k+i) for i in range(k)]
    x0 += W + gap
wire("obj_logo", P, E)
g = (1+5**.5)/2                                         # icosahedron
P = [p for a in (-1,1) for b in (-g,g) for p in ((0,a,b),(a,b,0),(b,0,a))]
E = [(i,j) for i in range(12) for j in range(i) if abs(math.dist(P[i],P[j])-2) < .01]
wire("obj_ico", P, E)
P = [(x*s,y*s,z*s) for s in (1,.5) for x in (-1,1) for y in (-1,1) for z in (-1,1)]
E = [(i,j) for i in range(16) for j in range(i) if bin(i^j).count("1") == 1]
wire("obj_hyper", P, E)                                 # cube in a cube
N, M = 10, 5
P = [((2.1+math.cos(b*2*math.pi/M))*math.cos(a*2*math.pi/N), (2.1+math.cos(b*2*math.pi/M))*math.sin(a*2*math.pi/N),
      math.sin(b*2*math.pi/M)) for a in range(N) for b in range(M)]
E = [(a*M+b, a*M+(b+1)%M) for a in range(N) for b in range(M)] + [(a*M+b, (a+1)%N*M+b) for a in range(N) for b in range(M)]
wire("obj_torus", P, E)

DOTS = 160
def dots(name, pts):
    assert len(pts) == DOTS
    out.append(name); rows([c for p in norm(pts, 88) for c in p])
t = 2*math.pi
out.append(f"dots_n  equ {DOTS}")
dots("dots_shapes", [((2+math.cos(b*t/10))*math.cos(a*t/16+b*t/160), (2+math.cos(b*t/10))*math.sin(a*t/16+b*t/160), math.sin(b*t/10))
                    for a in range(16) for b in range(10)])
sph = []
for i in range(DOTS):                                   # even spiral on a sphere
    z = 1-(2*i+1)/DOTS; r = math.sqrt(1-z*z); a = i*math.pi*(3-5**.5)
    sph.append((r*math.cos(a), r*math.sin(a), z))
dots("; sphere", sph)
q = [(x,y,z) for x in (-1,1) for y in (-1,1) for z in (-1,1)]
for i in range(1, 13):
    f = i*2/13-1
    q += [p for a in (-1,1) for b in (-1,1) for p in ((f,a,b),(a,f,b),(a,b,f))]
q += [(x*.33,y*.33,z*.33) for x in (-1,1) for y in (-1,1) for z in (-1,1)]
dots("; cube", q)
dots("; trefoil knot", [((2+math.cos(3*a))*math.cos(2*a), (2+math.cos(3*a))*math.sin(2*a), 1.4*math.sin(3*a))
                         for a in (i*t/DOTS for i in range(DOTS))])
(pathlib.Path(__file__).resolve().parent.parent/"lib/objects.inc").write_text("\n".join(out)+"\n")

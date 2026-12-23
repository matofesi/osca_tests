# OSCA graphics tests / tutorial

Small programs for OSCA v676 + FLOS 6.14, each about one part of the video hardware. They are
meant to be read (comments in `src/`), watched, and used as tests on real hardware.
PAL 50 Hz only. All start from FLOS and return to it with any key
(`dualpf` and `prbtile` need FLOS's video memory and restart it).

| Program | Shows | Self-checking |
|---|---|---|
| `window` | display window sizes, modulo, sprite coordinates of the corners | |
| `palette` | all 4096 colours at once (LineCop + two palettes), fading | |
| `chunky` | 256-colour bitmap, modulo, 2D scrolling, page flipping | |
| `expand` | 4 x 4 pixels: horizontal expansion, repeated lines; plasma | |
| `planar` | 3 independent bitplanes, pre-shifted copies, modulo | |
| `hires` | 640 x 200 in 16 colours, palette cycling (TV output only) | |
| `hiresi` | the same with interlace, 640 x 400; the screen rolls on OSCA on Tang with HDMI | |
| `copbars` | LineCop raster bars, double-buffered LineCop programs | |
| `copsplit` | 5 video modes on one screen: chunky, planar, wide pixels, tiles, hi-res | |
| `copwave` | per-line scroll, mirror and colours; clean address switching with two register sets | |
| `copstrch` | a bitmap address per line: twister, flipping card | |
| `coplist` | LineCop programs that start each other: animation without the CPU | |
| `tiles` | legacy tilemap: endless scrolling, map double buffering, palette animation | |
| `dualpf` | dual playfield parallax, priority switch, LineCop gradient behind | |
| `exttiles` | extended 8x8 tiles: 1000-tile picture, mirror and flip per tile | |
| `sprites` | definitions, position, heights, mirror, clipping, 64x64 object | |
| `sprprio` | priorities: sprites behind and in front of the background, matte | |
| `sprmany` | all 127 sprites; double-buffered registers with 2 x 63 | |
| `sprmux` | 400 sprites: registers rewritten by the LineCop 10 times per frame | |
| `blit` | copies, overlapping moves, transparency, fills; scrolling pictures | yes |
| `bobs` | background restore; unlimited bobs | |
| `lines` | line draw in all octants, blitter clear, double buffering | yes |
| `maths` | maths unit: look-up, scaling, sine; registers and ports | yes |
| `flood` | filled polygons: line draw + flood mode, flat-shaded cube | yes |
| `wire3d` | perspective wireframe objects, brightness by distance | |
| `dots3d` | 160 dots in 3D that flow from shape to shape | |
| `megademo` | six effects with fades, a sprite scroller and stars behind the objects | |

Hardware probes: they answer what the emulator could only guess. Run them on a real OSCA, take a
photo and compare it with `ref/`; the source says what each result means.

| Probe | Question |
|---|---|
| `prbtile` | Y scroll direction of tilemaps; where the extended 16x16 maps are; definition swap |
| `prbspr` | which sprite is in front; what happens to sprites 56 and up on a line |
| `prbcop` | how many LineCop writes fit in a line, and does it stop when there are too many |
| `prbfetch` | does the left border change what chunky mode reads; which line does the fine scroll act on |
| `intlace` | interlace in 320 and 640 pixels, on and off; counts the lines of each field |

The assembled programs are in `flx/`: copy them to the SD card and start them from FLOS by name, or send
one to the emulator (Serial menu, or `osca --send-run flx/lines.flx`). To build them yourself:

    make                 assemble to build/*.flx (needs pasmo)
    make flx             copy the built programs to flx/
    make run P=lines     run one in the emulator
    make test            run all in osca_headless, compare with ref/ (needs python3 + Pillow)
    make ref             accept the current pictures as references

Each source starts with what you should see. A hex argument freezes the program on that frame:
`LINES 40`; the pictures in `ref/` are frame $40, or the ones in the source's `test frames` line. The self-checking programs print PASS / FAIL on
return and show a red border on failure.

`lib/`: `osca.inc` equates (from osca-emu), `common.asm` set-up / exit / frame loop / VRAM access,
`line.asm` line draw, `blit.asm` / `blitmac.asm` blits from descriptions,
`rot3d.asm` 3D rotation and perspective, `wire.asm` / `dots.asm` / `solid.asm` 3D objects,
`page3d.asm` their two pages, `objects.inc` shapes (made by `tools/mkobj.py`), `plasmafx.asm`, `stretch.asm`
(twister, card), `scroller.asm` (text in FLOS's font, stars), `balls.asm`, `tile.asm` scrolling over a tile world, `copmac.asm` LineCop macros, `dist2.asm` distances (shaded balls), `cube.inc` tables, `sine.inc` table (made by `tools/mksine.py`).

Things learned the hard way:
- Testing on a TV: switch off its picture processing first. "Dynamic" colours made dark blue much too
  blue, and "MPEG noise reduction" made fine hi-res stripes blink between sharp and blurred.
- Sprite RAM and sprite registers are write-only: an LDIR that fills them by copying onto itself
  writes junk.
- pasmo accepts `ld ixl,l` and `ld l,ixh`, which don't exist, and makes something else of them. And an
  include file must not be called `plasma.asm` (nobody knows why; the same file with another name works).
- The sprite priority masks also count for colour 0: objects that should hide sprites need colours from 16.
- FLOS never writes `blit_src_msb` / `blit_dst_msb` (`$219/$21A`): reset them to 0 before going back.
- pasmo: numbers are 16-bit; `-1-x` means `-(1-x)`; `ld a,(a-b)/2` doesn't assemble.
- LineCop, in picture lines (window top = 40): after "wait L", colours, hi-res and the wide left
  border show from line L-2, a bitmap address and wide pixels (`$201` bit 3) from L-1, mode and address
  restart from L. When
  changing the mode in the picture, blank three lines, see `copsplit`.
- LineCop: swapping the palette shows one line later than writing a colour (seen on the hardware).
- LineCop: never wait for the line you are already on. The real hardware then waits until the next
  frame.
- osca-emu up to 0.3.1 doesn't do these LineCop details like the hardware. With it, `prbcop`, `palette` and
  `copsplit` differ from their reference pictures. Another build: `OSCA_HEADLESS=path/osca_headless make test`.
  Later versions also warn about such lists, and `make test` fails if a program causes a warning.
- LineCop: a line has time for 320 writes, but not for 340 (measured on the hardware with `prbcop`).
- The line draw's offset table may be changed per line: `lut7 = 320+q`, `lut2 = 320+q+1` draws one
  pixel per scanline at any slope (needed for flood fills, see `flood`).

Licence: MIT, see `LICENSE`. The register and system names and values in `lib/osca.inc` come from Phil
Ruston's V6Z80P project (OSCA and FLOS), which "can be freely used (and modified as desired) for
non-profit, non-commercial applications" (https://v6z80p.darkbyte.sk/doku.php?id=disclaimers); the MIT
licence doesn't cover them.

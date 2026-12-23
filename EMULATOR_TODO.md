# osca-emu: differences found on real hardware

Collected while running these programs on a real machine (OSCA on Tang); all of them have been run.

## Done (branch `linecop-timing` in osca-emu, 2026-12-23)

Each has a unit test in `tests/test_video.cpp`; details are in the developer guide, chapter 7.

1. LineCop: limited time per line (`prbcop`)
2. LineCop: the bits of `$201` act at three different times (`prbtile`, `copsplit`)
3. LineCop: a wait for the line it is already on lasts until the next frame (`palette`). Except on
   line 0, where the hardware's counter stays for several lines; that case is assumed, not measured.
4. Palette swap by the LineCop one line later (`palette`)
5. Changing the wide left border while a line is fetched (`copsplit`): only a note in the guide
6. `$243` restarts the tilemap (`copsplit`)
7. Warnings for LineCop lists that go wrong on real hardware (1, 3, and waiting for line 0): menu bar,
   LineCop tab, `osca_headless`. `make test` fails if a program other than `prbcop` causes one.
8. Optional stronger colours: View > Colours, only on the display.

Not needed: an option for the rolling interlaced picture of the Tang with HDMI. OSCA's own timing is the
same there as in the emulator (312 and 313 lines, measured with `intlace`). The rolling is an
error of the Tang version and will be fixed (INTERLACE_REPORT.txt).

## Same as the hardware

- **Y scroll direction of tilemaps** (`prbtile`): a higher value moves the picture up.
- **Map addresses of extended 16 x 16 tiles** (`prbtile`): low bytes at `$70000 + n * $200`, high
  bytes at `$70800 + n * $200`; n = 0 A buffer 0, 1 A buffer 1, 2 B buffer 0, 3 B buffer 1. The
  manual's table has these mixed up.
- **Definition swap** (`prbtile`): tile 0 shows tile 1024.
- **Sprite order** (`prbspr`): the highest register number is in front, wherever the sprites are.
- **Sprites per line** (`prbspr`): 55, and the last ones are dropped, not the first.
- **Colours** (`prbtile`, `prbspr`): blue looked too strong with the TV in "Dynamic" mode; in "Cinema"
  the background is almost grey, as in the emulator. Assumed to be the TV only, not measured.
- **Sprite multiplexing** (`sprmux`): 400 sprites, 160 LineCop writes to sprite registers on one line,
  look the same.
- **Hi-res, palette cycling** (`hires`), **colour changes in the border by the LineCop** (`copwave`).
- **Speed** (`megademo`): all six parts run smoothly and without flicker on the Tang, as in the
  emulator. Judged by eye, no frames counted.
- **Fine scroll by the LineCop** (`prbfetch`): `$200` written after "wait L" acts from line L.
- **Wide left border in chunky mode** (`prbfetch`): covers 16 pixels, the picture stays in place.
- **Hi-res band of `copsplit`**: on the TV the fine stripes change between sharp and blurred while the other
  bands move; frozen (`COPSPLIT 40`) they are steady and sharp. In a slow-motion video, the
  top 5 or so lines change separately from the rest, with a straight boundary, though all 20
  lines have the same data and no register changes there. It was the TV: with its "MPEG noise
  reduction" off (it was on low), nothing blinks.
- **Blitter, line draw, maths unit, flood mode** (`blit`, `lines`, `maths`, `flood`): the self-checks print
  PASS on the Tang, too.
- **All other programs** (`window`, `exttiles`, `coplist`, `tiles`, `dualpf`, `sprprio`, `expand`, `copstrch`,
  `copbars`, `chunky`, `planar`, `sprites`, `sprmany`, `bobs`, `wire3d`, `dots3d`): look the same, by eye.

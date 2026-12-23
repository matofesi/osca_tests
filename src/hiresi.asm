; HIRESI - 640 x 400 pixels in 16 colours: hi-res mode plus interlace. TV output only.
;
; Shows:  - interlace: the TV draws odd and even lines in alternate frames ("fields").
;           Each field shows every second line of the picture: modulo = one line, and the
;           start address depends on the field (status bit 7, see "field" in hires.asm)
;
; You should see: the rings of HIRES, but twice as fine from top to bottom, with the usual
; interlace flicker of thin lines.
;
; For real hardware: - if edges look jagged like saw teeth, the two fields are swapped: the
;           long field (status bit 7 = 1) needs the other half of the lines. The emulator
;           can't tell.
;         - OSCA on Tang with HDMI, 2026-12-23: the whole screen rolls downwards, once in 12.5
;           seconds = half a line per frame. Fields have 312 and 313 lines in turn; the HDMI
;           side seems to expect always 312. (HIRES stands still.)

interlace equ 1
        include "hires.asm"

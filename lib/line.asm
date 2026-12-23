; line.asm - hardware line draw into a 320 pixels wide chunky bitmap.
;
; line_init once, then for each line: set line_x0, line_y0, line_x1, line_y1 (words),
; line_colour, line_msb (VRAM bits 18:16 of the bitmap, which starts at $x0000), then
; call draw_line. Both end points are drawn. No clipping: x 0-319, y 0-199.
;
; The hardware runs Bresenham's algorithm; the CPU only prepares its constants:
;   major = the longer of |dx|, |dy|    minor = the shorter one
;   reg0  = 2 * (minor - major)         reg1  = 2 * minor
;   reg2  = start address, bits 15:0
;   reg3  = bit 14: |dy| >= |dx|, 13: down, 12: left, 11:9: address bits 18:16,
;           8:0: number of pixels. Writing it starts the line.

line_w  equ 320

line_init:
        ld hl,line_offsets              ; address steps for the 8 directions, once per
        ld de,linedraw_lut0             ; bitmap width
        ld bc,16
        ldir
        ret
line_offsets
; (negative numbers as 0-n: pasmo reads "-1-320" as "-(1-320)")
        dw 1-line_w, 0-line_w-1, line_w+1, line_w-1, 1, 0-1, 0-line_w, line_w

draw_line:
        ld c,0                          ; C = high byte of reg3
        ld hl,(line_x1)
        ld de,(line_x0)
        or a
        sbc hl,de                       ; dx
        jp p,dl_1
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        set 4,c                         ; bit 12: left
dl_1:   ld (line_adx),hl
        ld hl,(line_y1)
        ld de,(line_y0)
        or a
        sbc hl,de                       ; dy
        jp m,dl_2
        set 5,c                         ; bit 13: down the screen
        jr dl_3
dl_2:   ex de,hl
        ld hl,0
        or a
        sbc hl,de
dl_3:   ld de,(line_adx)
        or a
        sbc hl,de                       ; |dy| - |dx|
        jr c,dl_flat
        set 6,c                         ; bit 14: steep, |dy| is the major one
        push hl
        add hl,de
        ld (line_len),hl                ; |dy|
        ex de,hl
        add hl,hl
        ld (line_r1),hl                 ; 2 * |dx|
        pop de
        ld hl,0
        or a
        sbc hl,de
        jr dl_4
dl_flat:
        ld (line_len),de                ; |dx|
        push hl
        add hl,de
        add hl,hl
        ld (line_r1),hl                 ; 2 * |dy|
        pop hl
dl_4:   add hl,hl
        ld (line_r0),hl                 ; 2 * (minor - major), 0 or negative

        ld a,(line_y0)                  ; start address = y * 320 + x
        ld h,a
        ld l,0
        srl h
        rr l
        srl h
        rr l                            ; y * 64
        add a,h
        ld h,a                          ; + y * 256
        ld de,(line_x0)
        add hl,de
        ld (line_start),hl

        ld hl,(line_len)
        inc hl                          ; the hardware counts pixels: + 1 for the end point
        ld a,(line_msb)
        add a,a                         ; bits 18:16 -> bits 11:9 (3:1 of the high byte)
        or c
        or h                            ; bit 8 of the length
        ld h,a
        ld (line_r3),hl

; There are two sets of registers. Loading one while the hardware still draws from the
; other means that the CPU only waits if it is faster than the line.
        ld a,(line_set)
        xor 8
        ld (line_set),a
        ld e,a
        ld d,linedraw_reg0/256          ; DE = $220 or $228
        ld hl,line_r0
        ld bc,6                         ; reg0, reg1, reg2
        ldir
        call wait_blit                  ; before the colour and the start: not busy
        ld a,(line_colour)
        ld (linedraw_colour),a
        ld hl,(line_r3)
        bit 3,e
        jr nz,dl_set2                   ; E = $26 or $2E now
        ld (linedraw_reg3),hl           ; go (always written as a word)
        ret
dl_set2:
        ld (linedraw_reg7),hl
        ret

line_set    db linedraw_reg0 and 255
line_x0     dw 0
line_y0     dw 0
line_x1     dw 0
line_y1     dw 0
line_colour db 0
line_msb    db 0
line_adx    dw 0
line_len    dw 0
line_r0     dw 0                        ; r0, r1, start: copied together, keep the order
line_r1     dw 0
line_start  dw 0
line_r3     dw 0

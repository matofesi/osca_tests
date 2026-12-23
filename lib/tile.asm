; tile.asm - scrolling over a big tile world.
;
; tile_view copies the visible part of a world into a hardware map (legacy tile mode:
; 1 byte per tile, 32 bytes per row) and calculates the fine scroll values.
;   world: 64 x 64 tiles of 16 x 16 = 1024 x 1024 pixels, wraps around in all directions,
;          must start at a multiple of 4096
;   in:    tv_x, tv_y = world pixel for the window's top left corner
;          A = high byte of the world, DE = map ($2000 + offset; VRAM page 0 is paged in)
;   out:   tv_fine_x, tv_fine_y = values for vreg_xhws and vreg_yhws
;
; X: the register moves the picture to the RIGHT, so what we want is
;      x = 16 * column - fine   ->   fine = -x AND 15,  column = (x + 15) / 16
;    The first 0-15 pixels come from no tile: use the "wide left border".
; Y: the register moves the picture UP: y = 16 * row + fine.
;    (As in the emulator. PRBTILE shows whether the real hardware agrees.)

view_cols equ 21
view_rows equ 14                        ; 200 lines + 15

tile_view:
        ld (tv_world),a
        ld (tv_map),de
        ld hl,(tv_x)
        ld a,l
        neg
        and 15
        ld (tv_fine_x),a
        ld de,15
        add hl,de
        call div16
        ld (tv_col),a
        ld hl,(tv_y)
        ld a,l
        and 15
        ld (tv_fine_y),a
        call div16                      ; A = row
        ld b,view_rows
tv_row: push bc
        push af
        ld l,0                          ; row * 64: H = row / 4, L = (row AND 3) * 64
        srl a
        rr l
        srl a
        rr l
        ld h,a
        ld a,(tv_world)
        add a,h
        ld h,a
        ld a,(tv_col)
        ld c,a
        ld de,(tv_map)
        ld b,view_cols
tv_tile:
        ld a,l                          ; row start + (column AND 63)
        and %11000000
        or c
        ld l,a
        ld a,(hl)
        ld (de),a
        inc e                           ; a map row never crosses 256 bytes
        inc c
        ld a,c
        and 63
        ld c,a
        djnz tv_tile
        ld hl,(tv_map)
        ld de,32
        add hl,de
        ld (tv_map),hl
        pop af
        inc a
        and 63
        pop bc
        djnz tv_row
        ret

div16:  add hl,hl                       ; A = (HL / 16) AND 63
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        and 63
        ret

tv_x    dw 0
tv_y    dw 0
tv_map  dw 0
tv_world db 0
tv_col  db 0
tv_fine_x db 0
tv_fine_y db 0

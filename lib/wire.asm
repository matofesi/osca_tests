; wire.asm - wireframe objects (see objects.inc). Needs rot3d, line, page3d.
; EQUs: wire_pts (360 bytes), wire_out (240 bytes): 60 points. Colours: 16 (far) - 31 (near)

; wire_select: HL = object
wire_select:
        ld a,(hl)
        ld (wire_np),a
        inc hl
        ld b,a
        ld a,(hl)
        ld (wire_ne),a
        inc hl
        ld de,wire_pts
        call rot3d_words
        ld (wire_edges),hl
        ret

; wire_draw: the object with the current angles, on the next page
wire_draw:
        call page_flip
        ld a,(page_blk+2)
        ld (line_msb),a
        call rot3d_matrix
        ld hl,wire_pts
        ld de,wire_out
        ld a,(wire_np)
        call rot3d_points
        ld hl,(wire_edges)
        ld a,(wire_ne)
        ld b,a
wd_1:   push bc
        ld a,(hl)
        inc hl
        push hl
        call wd_point
        ld (line_x0),hl
        ld (line_y0),de
        pop hl
        push bc                         ; C = z
        ld a,(hl)
        inc hl
        push hl
        call wd_point
        ld (line_x1),hl
        ld (line_y1),de
        pop hl
        pop de
        ld a,c                          ; brightness by the average z
        sra a
        sra e
        add a,e
        cpl                             ; near = big
        add a,128
        rrca
        rrca
        rrca
        rrca
        and 15
        or 16
        ld (line_colour),a
        push hl
        call draw_line
        pop hl
        pop bc
        djnz wd_1
        ret

wd_point:                               ; A = point -> HL = x, DE = y, C = z
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,wire_out
        add hl,de
        ld e,(hl)
        inc hl
        ld a,(hl)
        add a,100
        inc hl
        ld c,(hl)
        ld l,a
        ld a,e
        rlca
        sbc a,a
        ld d,a                          ; sign
        ld a,l
        ld hl,160
        add hl,de
        ld e,a
        ld d,0
        ret

wire_np db 0
wire_ne db 0
wire_edges dw 0

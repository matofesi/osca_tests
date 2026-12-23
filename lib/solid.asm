; solid.asm - a solid, flat-shaded cube: outlines by line draw, filled by flood mode. How it
; works is explained in FLOOD. Needs page3d.asm. EQUs: solid_mul = 1 or 16 (colour of face
; n = n * solid_mul). Call solid_init, then draw_cube once per frame; the brightness of the
; faces 1-6 is in "shades".

cube_lw  equ 320
cube_sz equ 108                         ; edge length of the cube

solid_init:
        ld hl,offsets                   ; line draw table: entries 2 and 7 change per edge
        ld de,linedraw_lut0
        ld bc,16
        ldir
        ret
offsets dw 1-cube_lw, 0-cube_lw-1, cube_lw+1, cube_lw-1, 1, 0-1, 0-cube_lw, cube_lw

;--------------------------------------------------------------------------------------
; draw_cube: clears the hidden page and draws the outlines for the next position.
;--------------------------------------------------------------------------------------
draw_cube:
        call page_flip                  ; clears while the CPU calculates
        ld hl,angle_x
        inc (hl)
        inc (hl)
        inc hl
        inc (hl)
        inc hl
        ld a,(frame)
        and 1
        add a,(hl)
        ld (hl),a
        call rotate
        call find_corners
        ld hl,edge_faces                ; no faces next to any edge yet
        ld b,24
dq_1:   ld (hl),0
        inc hl
        djnz dq_1
        call find_faces
        jp draw_edges

;--------------------------------------------------------------------------------------
; rotate: the cube's three edge directions as seen on the screen. Turned around y (angle
; p), x (q), then z (r); without perspective, z itself is not needed:
;   X axis: ( cos p,  sin p sin q)     Y axis: (0, cos q)     Z axis: (sin p, -cos p sin q)
; and then x' = x cos r - y sin r,  y' = x sin r + y cos r.
; Values are * 128 until the end.
;--------------------------------------------------------------------------------------
rotate: ld a,(angle_y)                  ; p
        ld hl,cube_sz*128
        call sine
        ld (axes+8),hl                  ; Z.x = sin p
        ld a,(angle_x)
        call sine                       ; sin p sin q
        ld (axes+2),hl                  ; X.y
        ld a,(angle_y)
        add a,64
        ld hl,cube_sz*128
        call sine
        ld (axes+0),hl                  ; X.x = cos p
        ld a,(angle_x)
        call sine
        call negate
        ld (axes+10),hl                 ; Z.y = -cos p sin q
        ld hl,0
        ld (axes+4),hl                  ; Y.x
        ld a,(angle_x)
        add a,64
        ld hl,cube_sz*128
        call sine
        ld (axes+6),hl                  ; Y.y = cos q

        ld ix,axes
        ld b,3
ro_1:   push bc
        ld a,(angle_z)
        ld l,(ix+2)
        ld h,(ix+3)
        call sine                       ; y sin r
        push hl
        ld a,(angle_z)
        add a,64
        ld l,(ix+0)
        ld h,(ix+1)
        call sine                       ; x cos r
        pop de
        or a
        sbc hl,de
        push hl
        ld a,(angle_z)
        ld l,(ix+0)
        ld h,(ix+1)
        call sine                       ; x sin r
        push hl
        ld a,(angle_z)
        add a,64
        ld l,(ix+2)
        ld h,(ix+3)
        call sine                       ; y cos r
        pop de
        add hl,de
        call round
        ld (ix+2),l
        ld (ix+3),h
        pop hl
        call round
        ld (ix+0),l
        ld (ix+1),h
        ld de,4
        add ix,de
        pop bc
        djnz ro_1
        ret

round:  ld de,64                        ; (HL + 64) / 128, signed
        add hl,de
        add hl,hl
        ld l,h
        ld a,0
        sbc a,0                         ; the bit shifted out is the sign
        ld h,a
        ret
negate: xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ret

;--------------------------------------------------------------------------------------
; find_corners: corner n = first corner + the axes whose bits are set in n. All in whole
; pixels, so opposite edges stay exactly parallel and no two edges ever cross.
;--------------------------------------------------------------------------------------
find_corners:
        ld hl,160                       ; centre - (X + Y + Z) / 2
        ld ix,axes
        call first
        ld (corners),hl
        ld hl,100
        ld ix,axes+2
        call first
        ld (corners+2),hl
        ld hl,corners                   ; 1 -> 2 -> 4 -> 8 corners: copy + one more axis
        ld de,corners+4
        ld ix,axes
        ld b,2                          ; words to copy
        ld c,3
fc_1:   push bc
        ld hl,corners
fc_2:   push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld l,(ix+0)
        ld h,(ix+1)
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        pop hl
        pop bc
        dec b
        push af
        call swap_xy                    ; x, y, x, y...
        pop af
        jr nz,fc_2
        pop bc
        sla b
        inc ix
        inc ix
        inc ix
        inc ix
        dec c
        jr nz,fc_1
        ret
swap_xy:                                ; IX: axis x <-> axis y (keeps the other registers)
        push af
        ld a,ixl
        xor 2
        ld ixl,a
        pop af
        ret

first:  ex de,hl                        ; DE - (sum of the 3 values) / 2
        ld l,(ix+0)
        ld h,(ix+1)
        ld c,(ix+4)
        ld b,(ix+5)
        add hl,bc
        ld c,(ix+8)
        ld b,(ix+9)
        add hl,bc
        sra h
        rr l
        ex de,hl
        or a
        sbc hl,de
        ret

;--------------------------------------------------------------------------------------
; find_faces: of each pair of opposite faces, at most one is visible. Which one is the sign
; of the cross product of its two edge directions, and the size is its brightness.
; Walking around a visible face clockwise, an edge going UP has the face on its right,
; an edge going DOWN has it on its left.
;--------------------------------------------------------------------------------------
find_faces:
        ld a,1
        ld (face),a
        ld iy,cube_faces
        ld ix,axis_pairs
        ld b,3
ff_1:   push bc
        push ix
        call cross                      ; HL = i.x * j.y - i.y * j.x
        pop ix
        ld de,24                        ; bytes per pair of faces
        push iy
        ld a,h
        or l
        jr z,ff_none                    ; seen exactly from the side
        bit 7,h
        jr z,ff_2
        ld de,12                        ; negative: the other face of the pair
        add iy,de
        call negate
        ld a,(face)
        inc a
        ld (face),a
ff_2:   ld a,h                          ; brightness 4-15
        rrca
        rrca
        and 15
        add a,4
        cp 16
        jr c,ff_3
        ld a,15
ff_3:   call set_shade
        call add_face
ff_none:
        pop iy
        ld de,24
        add iy,de
        ld a,(face)                     ; 1, 2 -> 3, 4 -> 5
        dec a
        or 1
        add a,2
        ld (face),a
        inc ix
        inc ix
        pop bc
        djnz ff_1
        ret

set_shade:                              ; A = brightness of face (face): red 1/1, green 2/3
        ld d,a                          ; or so, blue 1/3
        ld a,(face)
        dec a
        add a,a
        ld c,a
        ld b,0
        ld hl,shades
        add hl,bc
        ld a,d
        srl a
        ld e,a
        srl a                           ; blue = b / 4, green = b / 2 + b / 4
        ld c,a
        add a,e
        rlca
        rlca
        rlca
        rlca
        or c
        ld (hl),a
        inc hl
        ld (hl),d
        ret

add_face:
        ld b,4                          ; 4 edges: from, to, edge
af_1:   push bc
        ld c,(iy+0)
        ld b,0
        ld hl,corners+2
        add hl,bc
        ld e,(hl)                       ; y from (0-199: one byte is enough)
        ld c,(iy+1)
        ld hl,corners+2
        add hl,bc
        ld a,(hl)                       ; y to
        ld c,(iy+2)
        ld hl,edge_faces                ; + 0 = face on the left, + 1 = on the right
        add hl,bc
        cp e
        jr z,af_3                       ; horizontal: no lines, not needed
        jr nc,af_2                      ; down: this face is on the edge's left
        inc hl
af_2:   ld a,(face)
        ld (hl),a
af_3:   inc iy
        inc iy
        inc iy
        pop bc
        djnz af_1
        ret

; cross: IX -> offsets of two axes. Exact products from the maths unit:
; (a * 64) * (b * 256) / 16384 = a * b
cross:  ld l,(ix+0)
        ld h,axes/256
        push hl
        ld e,(ix+1)
        ld d,h
        push de
        inc e
        inc e
        call product                    ; i.x * j.y
        pop de
        pop bc
        push hl
        ld h,b
        ld l,c
        inc l
        inc l
        call product                    ; i.y * j.x
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ret
product:                                ; HL, DE -> values from -127 to 127
        ld a,(hl)
        ld l,0                          ; a * 64 = a * 256 / 4
        ld h,a
        sra h
        rr l
        sra h
        rr l
        ld (mult_table+510),hl          ; entry 255 is borrowed from the sine table
        ld a,255
        ld (mult_index),a
        ld a,(de)
        ld h,a
        ld l,0
        ld (mult_write),hl
        ld hl,(mult_read)
        ld de,sine_255
        ld (mult_table+510),de
        ret
sine_255 equ $fe6e                      ; sin(255) * 16384

;--------------------------------------------------------------------------------------
draw_edges:
        ld ix,edge_faces
        ld iy,cube_edges
        ld b,12
de_1:   push bc
        ld a,(ix+0)
        cp (ix+1)
        call nz,draw_edge               ; same on both sides (0, 0): hidden
        inc ix
        inc ix
        inc iy
        inc iy
        pop bc
        djnz de_1
        ret

draw_edge:
        xor (ix+1)
        if solid_mul = 16
        rlca                            ; faces in colours 16, 32... instead of 1, 2...
        rlca
        rlca
        rlca
        endif
        ld (colour),a
        ld c,0                          ; x offset by position, from left to right
        ld a,(ix+0)
        or a
        jr z,ed_2                       ; nothing on the left: outer left edge, 0
        ld c,3
        ld b,a                          ; B = face on the left
        ld a,(ix+1)
        or a
        jr z,ed_2                       ; nothing on the right: outer right edge, 3
        ld c,1                          ; inner edge: 1, or 2 if the face on its left has
        ld hl,edge_faces                ; another inner edge as its own left edge
        ld e,12
ed_1:   ld a,(hl)                       ; other edge's left face: 0 = outer edge
        inc hl
        or a
        jr z,ed_no
        ld a,(hl)
        cp b
        jr nz,ed_no
        ld c,2
ed_no:  inc hl
        dec e
        jr nz,ed_1
ed_2:   ld a,c
        ld (offset),a

        ld c,(iy+0)                     ; the two corners, upper one first
        call get_corner
        push hl                         ; x
        push de                         ; y
        ld c,(iy+1)
        call get_corner
        pop bc                          ; BC = y0, DE = y1
        ld a,e
        sub c
        jr nc,ed_3
        neg
        ld c,e                          ; swap
        ex (sp),hl
ed_3:   ld e,a                          ; E = dy (never 0), C = upper y
        pop de                          ; DE = upper x, HL = lower x
        ld (dy),a
        push de
        push bc
        or a
        sbc hl,de                       ; dx

        ld e,a                          ; dx = q * dy + r with 0 <= r < dy
        ld d,0
        ld bc,cube_lw                    ; BC = cube_lw + q
        bit 7,h
        jr z,ed_5
ed_4:   dec bc
        add hl,de
        bit 7,h
        jr nz,ed_4
        jr ed_6
ed_5:   or a
        sbc hl,de
        inc bc
        jr nc,ed_5
        add hl,de
        dec bc
ed_6:   push bc
        push hl                         ; r
        call wait_blit                  ; everything below is in use by a running line
        pop hl
        pop bc
        ld (linedraw_lut7),bc           ; normal step
        inc bc
        ld (linedraw_lut2),bc           ; step with one more pixel
        add hl,hl
        ld (linedraw_reg1),hl           ; 2r
        ex de,hl
        add hl,hl
        ex de,hl
        or a
        sbc hl,de
        ld (linedraw_reg0),hl           ; 2 (r - dy)
        pop bc
        ld h,c                          ; start address: y * 320 + x + offset
        ld l,0
        srl h
        rr l
        srl h
        rr l
        ld a,h
        add a,c
        ld h,a
        pop de
        add hl,de
        ld a,(offset)
        ld e,a
        ld d,0
        add hl,de
        ld (linedraw_reg2),hl
        ld a,(colour)
        ld (linedraw_colour),a
        ld a,(page_blk+2)                   ; address bits 18:16
        add a,a
        or %01100000                    ; steep, down
        ld h,a
        ld a,(dy)                       ; dy pixels: the last line is not included
        ld l,a
        ld (linedraw_reg3),hl           ; go
        ret

get_corner:                             ; C = offset -> HL = x, DE = y
        ld b,0
        ld hl,corners
        add hl,bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld h,b
        ld l,c
        ret


angle_x db 0
angle_y db 0
angle_z db 0
face    db 0
colour  db 0
offset  db 0
dy      db 0
shades  dw 0,0,0,0,0,0
axis_pairs                              ; the other two axes of each pair of faces
        db (axes+4) and 255,(axes+8) and 255
        db (axes+8) and 255,(axes+0) and 255
        db (axes+0) and 255,(axes+4) and 255
edge_faces ds 24
corners ds 32
cube_faces:
        include "cube.inc"
        ds (0-$) and 15                 ; "cross" and "swap_xy" need these within one page
axes    ds 12

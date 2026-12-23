; rot3d.asm - rotates points in 3D and projects them, using the maths unit in two ways:
;   1. The table holds sines, the multiplier the amplitude: calculates the 3 x 3 matrix.
;   2. The table holds the MATRIX (entries 240-248), the multiplier one coordinate: one
;      multiplier write and three reads give a coordinate's part of x, y and z.
; So a point costs 3 + 1 multiplier writes for 11 products.
; EQU: rot_persp ($xx00): 512 bytes for the perspective table.

rot_m1  equ 240                         ; table entry of the matrix
rot_px  equ 249                         ; entries for the projection
rot_py  equ 250

;--------------------------------------------------------------------------------------
; rot3d_init: sine table and perspective table: 16384 * 256 / (256 + z), z = -128 to 127
;--------------------------------------------------------------------------------------
rot3d_init:
        call load_sine
        ld e,0
rp_1:   ld c,e                          ; BC = 256 + z
        ld b,1
        bit 7,e
        jr z,rp_2
        ld b,0
rp_2:   ld hl,1                         ; $400000 / BC: bit 22 is the only one set
        ld ix,0
        ld a,22
rp_3:   add ix,ix
        add hl,hl
        or a
        sbc hl,bc
        jr nc,rp_4
        add hl,bc
        jr rp_5
rp_4:   inc ix
rp_5:   dec a
        jr nz,rp_3
        ld d,rot_persp/256
        ld a,ixl
        ld (de),a
        inc d
        ld a,ixh
        cp $80                          ; z = -128: 32768 is too much
        jr c,rp_6
        dec a
rp_6:   ld (de),a
        inc e
        jr nz,rp_1
        ret

;--------------------------------------------------------------------------------------
; rot3d_matrix: from rot_ay, rot_ax, rot_az (turn around y, then x, then z; 256 = full
; circle) and rot_size (16384 = objects in their original size).
; Row = where the object's x, y or z axis points to:
;   x: ( cos p,  sin p sin q, -sin p cos q)
;   y: ( 0,      cos q,        sin q      )     and x, y of each turned by r
;   z: ( sin p, -cos p sin q,  cos p cos q)
;--------------------------------------------------------------------------------------
rot3d_matrix:
        ld hl,sine_words+rot_m1*2       ; the sines that were overwritten
        ld de,mult_table+rot_m1*2
        ld bc,22
        ldir
        ld hl,(rot_size)
        ld a,(rot_ay)
        call sine
        ld (rot_m+12),hl                ; z.x = sin p
        push hl
        call sin_q
        ld (rot_m+2),hl                 ; x.y = sin p sin q
        pop hl
        call cos_q
        call rot_neg
        ld (rot_m+4),hl                 ; x.z = -sin p cos q
        ld hl,(rot_size)
        ld a,(rot_ay)
        add a,64
        call sine
        ld (rot_m),hl                   ; x.x = cos p
        push hl
        call cos_q
        ld (rot_m+16),hl                ; z.z = cos p cos q
        pop hl
        call sin_q
        call rot_neg
        ld (rot_m+14),hl                ; z.y = -cos p sin q
        ld hl,0
        ld (rot_m+6),hl                 ; y.x
        ld hl,(rot_size)
        call cos_q
        ld (rot_m+8),hl                 ; y.y
        ld hl,(rot_size)
        call sin_q
        ld (rot_m+10),hl                ; y.z

        ld ix,rot_m
        ld b,3
rm_1:   ld l,(ix+2)
        ld h,(ix+3)
        ld a,(rot_az)
        call sine                       ; y sin r
        ex de,hl
        ld l,(ix+0)
        ld h,(ix+1)
        ld a,(rot_az)
        add a,64
        call sine                       ; x cos r
        or a
        sbc hl,de
        push hl
        ld l,(ix+0)
        ld h,(ix+1)
        ld a,(rot_az)
        call sine                       ; x sin r
        ex de,hl
        ld l,(ix+2)
        ld h,(ix+3)
        ld a,(rot_az)
        add a,64
        call sine                       ; y cos r
        add hl,de
        ld (ix+2),l
        ld (ix+3),h
        pop hl
        ld (ix+0),l
        ld (ix+1),h
        ld de,6
        add ix,de
        djnz rm_1
        ld hl,rot_m
        ld de,mult_table+rot_m1*2
        ld bc,18
        ldir
        ret
sin_q:  ld a,(rot_ax)
        jp sine
cos_q:  ld a,(rot_ax)
        add a,64
        jp sine
rot_neg:
        xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ret

;--------------------------------------------------------------------------------------
; rot3d_points: A points from HL (words x, y, z = coordinate * 64) to DE, 4 bytes each:
; x and y on the screen from the centre, z (negative = near), unused. About 900 cycles
; per point. Matrix first. Uses all registers.
;--------------------------------------------------------------------------------------
rot3d_points:
        ld (rot_n),a
        push hl
        push de
        exx
        pop bc                          ; BC' = where to, HL' = where from
        pop hl
rt_1:   ld e,(hl)                       ; x
        inc hl
        ld d,(hl)
        inc hl
        ld (mult_write),de
        exx                             ; x', y', z' are added up in HL, IY, IX
        ld a,rot_m1
        ld (mult_index),a
        ld hl,(mult_read)
        inc a
        ld (mult_index),a
        ld iy,(mult_read)
        inc a
        ld (mult_index),a
        ld ix,(mult_read)
        exx
        ld e,(hl)                       ; y
        inc hl
        ld d,(hl)
        inc hl
        ld (mult_write),de
        exx
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add hl,de
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add iy,de
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add ix,de
        exx
        ld e,(hl)                       ; z
        inc hl
        ld d,(hl)
        inc hl
        ld (mult_write),de
        exx
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add hl,de
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add iy,de
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        add ix,de

        add ix,ix                       ; projection: * 256 / (256 + z)
        add ix,ix                       ; high byte = z
        ld a,ixh
        ld e,a
        ld d,rot_persp/256
        ld a,(de)
        ld c,a
        inc d
        ld a,(de)
        ld b,a
        ld (mult_write),bc
        ld (mult_table+rot_px*2),hl
        ld (mult_table+rot_py*2),iy
        ld a,rot_px
        ld (mult_index),a
        ld hl,(mult_read)
        inc a
        ld (mult_index),a
        ld de,(mult_read)
        ld bc,32                        ; rounded / 64
        add hl,bc
        add hl,hl
        add hl,hl
        ld a,h
        ex de,hl
        add hl,bc
        add hl,hl
        add hl,hl
        ld d,h
        exx
        ld (bc),a
        inc bc
        exx
        ld a,d
        exx
        ld (bc),a
        inc bc
        ld a,ixh
        ld (bc),a
        inc bc
        inc bc
        ld a,(rot_n)
        dec a
        ld (rot_n),a
        jp nz,rt_1
        exx
        ret

; rot3d_words: B points of 3 signed bytes from HL -> words * 64 at DE
rot3d_words:
        push hl
        ld l,b
        ld h,0
        ld c,b
        ld b,h
        add hl,hl
        add hl,bc                       ; B * 3
        ld b,h
        ld c,l
        pop hl
rw_1:   push bc
        ld b,(hl)
        inc hl
        ld c,0
        sra b
        rr c
        sra b
        rr c
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,rw_1
        ret

rot_ax  db 0
rot_ay  db 0
rot_az  db 0
rot_n   db 0
rot_size dw 16384
rot_m   ds 18

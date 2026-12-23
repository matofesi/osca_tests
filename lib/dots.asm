; dots.asm - 160 dots in 3D that flow from shape to shape. Needs rot3d, page3d, objects.inc.
; EQUs (all buffers in system RAM): dots_all (3840 bytes: 4 shapes), dots_cur (960 bytes),
; dots_out (640 bytes), dots_y (512 bytes, $xx00). Colours: 16 (far) - 79 (near)
dots_sz equ dots_n*6

dots_init:
        ld hl,dots_shapes               ; bytes -> words
        ld de,dots_all
        ld b,4
di_1:   push bc
        ld b,dots_n
        call rot3d_words
        pop bc
        djnz di_1
        ld hl,dots_all
        ld de,dots_cur
        ld bc,dots_sz
        ldir
        ld ix,dots_y                    ; addresses of the lines: low bytes, high bytes
        ld hl,0
        ld de,320
        ld b,0
di_2:   ld (ix+0),l
        inc ixh
        ld (ix+0),h
        dec ixh
        inc ixl
        add hl,de
        djnz di_2
        ret

;--------------------------------------------------------------------------------------
; dots_morph: A = shape 0-3. Every coordinate moves by 1/8 of its distance: fast start,
; soft landing. Half of the dots per call.
;--------------------------------------------------------------------------------------
dots_morph:
        ld hl,dots_all
        ld bc,dots_sz
        inc a
        jr mo_2
mo_1:   add hl,bc
mo_2:   dec a
        jr nz,mo_1
        ex de,hl
        ld hl,dots_cur
        ld a,(mo_half)
        xor 1
        ld (mo_half),a
        jr z,mo_3
        ld bc,dots_sz/2
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
mo_3:   ld b,dots_n*3/2
mo_4:   push bc
        ld a,(de)
        inc de
        sub (hl)
        ld c,a
        ld a,(de)
        inc de
        inc hl
        sbc a,(hl)
        dec hl
        sra a
        rr c
        sra a
        rr c
        sra a
        rr c
        ld b,a
        ld a,c
        add a,(hl)
        ld (hl),a
        inc hl
        ld a,b
        adc a,(hl)
        ld (hl),a
        inc hl
        pop bc
        djnz mo_4
        ret
mo_half db 0

;--------------------------------------------------------------------------------------
; dots_draw: near dots are 2 x 2 pixels, far ones 2 x 1.
;--------------------------------------------------------------------------------------
dots_draw:
        call page_flip
        call rot3d_matrix               ; while the blitter clears
        ld hl,dots_cur
        ld de,dots_out
        ld a,dots_n
        call rot3d_points
        ld a,(page_blk+2)                   ; first 8KB page
        add a,a
        add a,a
        add a,a
        ld (do_page),a
        call wait_blit
        call vram_on
        ld ix,dots_out
        ld b,dots_n
do_1:   push bc
        ld a,(ix+1)                     ; address = line[y] + x
        add a,100
        ld l,a
        ld h,dots_y/256
        ld e,(hl)
        inc h
        ld d,(hl)
        ld a,(ix+0)
        ld l,a
        rlca
        sbc a,a
        ld h,a
        ld bc,160
        add hl,bc
        add hl,de
        ld a,(ix+2)                     ; colour = 16 + (127 - z) / 4
        cpl
        add a,128
        rrca
        rrca
        and 63
        add a,16
        ld c,a
        ld a,h                          ; 8KB page = bits 15:13
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,(do_page)
        or b
        ld (vreg_vidpage),a
        ld b,a
        ld a,h
        and $1f
        or video_base/256
        ld h,a
        ld (hl),c                       ; 2 pixels, with a check for the end of the 8KB
        inc hl                          ; page each time
        ld a,h
        cp video_base/256+$20
        call z,do_next
        ld (hl),c
        bit 7,(ix+2)
        jr z,do_3
        ld de,319                       ; near: 2 more below
        add hl,de
        ld a,h
        cp video_base/256+$20
        call nc,do_next
        ld (hl),c
        inc hl
        ld a,h
        cp video_base/256+$20
        call z,do_next
        ld (hl),c
do_3:   ld de,4
        add ix,de
        pop bc
        djnz do_1
        jp vram_off
do_next:
        sub $20                         ; next 8KB page
        ld h,a
        ld a,b
        inc a
        ld b,a
        ld (vreg_vidpage),a
        ret
do_page db 0

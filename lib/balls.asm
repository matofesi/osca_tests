; balls.asm - shaded 16 x 16 balls for sprites, in 4 colours. Needs dist2.asm.
; make_balls: definitions 0-3 in sprite RAM, colours 16-23, 32-39, 48-55, 64-71

make_balls:
        xor a
        call sprram_on
        ld hl,sprite_base
        ld e,16                         ; first colour
mb_ball:
        ld c,0                          ; y
mb_1:   ld b,0                          ; x
mb_2:   push de
        push hl
        ld a,8
        call dist2
        ld a,l
        cp 60                           ; radius
        ld a,0
        jr nc,mb_3
        ld a,5                          ; highlight at (5, 5)
        call dist2
        ld a,h                          ; 0-162: / 16
        or a
        ld a,l
        jr z,mb_4
        ld a,127
mb_4:   rrca
        rrca
        rrca
        rrca
        and 15
        cp 8
        jr c,mb_5
        ld a,7
mb_5:   ld l,a
        ld a,7                          ; 7 = bright, 0 = dark
        sub l
        pop hl
        pop de
        push de
        push hl
        add a,e
mb_3:   pop hl
        pop de
        ld (hl),a
        inc hl
        inc b
        bit 4,b
        jr z,mb_2
        inc c
        bit 4,c
        jr z,mb_1
        ld a,e
        add a,16
        ld e,a
        cp 80
        jr nz,mb_ball
        call sprram_off

        ld hl,ball_colours
        ld de,palette+16*2
        ld b,4
mb_6:   push bc
        ld bc,16
        ldir
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        pop bc
        djnz mb_6
        ret
ball_colours
        dw $400,$600,$810,$a21,$c32,$e54,$f98,$fed      ; red
        dw $420,$630,$850,$a70,$c91,$eb3,$fd7,$ffd      ; yellow
        dw $041,$062,$083,$1a4,$3c5,$5e7,$9fa,$dfe      ; green
        dw $026,$038,$04a,$16c,$38e,$5af,$9cf,$def      ; blue

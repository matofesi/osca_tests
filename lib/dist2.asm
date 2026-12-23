; dist2: HL = (B - A)^2 + (C - A)^2 (changes A, DE)
dist2:  ld d,a
        ld a,b
        sub d
        push de
        call sq
        pop de
        push hl
        ld a,c
        sub d
        call sq
        pop de
        add hl,de
        ret
; sq: A signed, -64..63 -> HL = A * A (shift and add)
sq:     or a
        jp p,sq_1
        neg
sq_1:   ld e,a
        ld d,0
        ld hl,0
sq_2:   srl a
        jr nc,sq_3
        add hl,de
sq_3:   sla e
        rl d
        or a
        jr nz,sq_2
        ret

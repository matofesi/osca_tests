; stretch.asm - twister and flipping card: one bitmap address per screen line. Explained in
; COPSTRCH. EQUs: stretch_list (2404 bytes), bar_msb (128KB of VRAM: 256 lines of 512),
; card_msb (64KB), empty_msb (an empty line at its start), card_base (colours + 1, 2, 15).
; draw_bar, draw_card, stretch_build once; then twister or card for each frame.

bar_r   equ 85                          ; half the diagonal of the bar

;--------------------------------------------------------------------------------------
; Line y shows angle a = 2t + 90 * sin(t + y / 2), moved left by 50 + 49 * sin(t + y).
; Address = $20000 + a * 512 + offset.
;--------------------------------------------------------------------------------------
twister:
        ld ix,stretch_list+2
        ld de,12
        ld b,0                          ; y
tw_1:   ld a,(frame)
        ld c,a
        ld a,b
        srl a
        add a,c
        ld hl,90
        call sine
        ld a,l
        add a,c
        add a,c
        ld h,bar_msb                    ; bits 18:16
        add a,a                         ; a * 2 = bits 16:9
        jr nc,tw_2
        inc h
tw_2:   ld (ix+4),a
        ld (ix+6),h
        ld a,b
        add a,c
        ld hl,49
        call sine
        ld a,l
        add a,50
        ld (ix+2),a
        add ix,de
        inc b
        ld a,b
        cp 200
        jr nz,tw_1
        ret

;--------------------------------------------------------------------------------------
; The card is 2h lines tall with h = 99 * sin(2t); negative = upside down.
; Going down one screen line moves 64 / h lines in the picture (8.8 bit fraction).
;--------------------------------------------------------------------------------------
card:   ld a,(frame)
        add a,a
        add a,30
        ld hl,99
        call sine
        ld a,l                          ; |h|, at least 2
        ld c,0
        bit 7,a
        jr z,ca_1
        neg
        inc c                           ; C = 1: upside down
ca_1:   cp 2
        jr nc,ca_2
        ld a,2
ca_2:   ld (half),a
        ld e,a
        push bc
        ld hl,64*256                    ; step = 16384 / h
        ld a,0
        ld b,16
ca_div: add hl,hl
        rla
        cp e
        jr c,ca_3
        sub e
        inc l
ca_3:   djnz ca_div
        pop bc
        ex de,hl                        ; DE = step
        ld hl,0                         ; HL = line in the picture * 256
        bit 0,c
        jr z,ca_4
        ld hl,0
        or a
        sbc hl,de                       ; backwards from the last line
        ex de,hl
        ld hl,$7fff
ca_4:   ld ix,stretch_list+2
        ld a,(half)
        ld c,a
        ld a,100                        ; empty lines above
        sub c
        call empty
        sla c                           ; 2h lines of the card
ca_5:   ld a,h
        and 127                         ; (rounding could step just outside)
        add a,a
        ld (ix+2),0
        ld (ix+4),a
        ld (ix+6),card_msb
        add hl,de
        ld a,ixl
        add a,12
        ld ixl,a
        jr nc,ca_6
        inc ixh
ca_6:   dec c
        jr nz,ca_5
        ld a,(half)
        ld c,a
        ld a,100
        sub c
empty:  or a
        ret z
        ld b,a
em_1:   ld (ix+4),0
        ld (ix+6),empty_msb
        ld (ix+2),0
        ld a,ixl
        add a,12
        ld ixl,a
        jr nc,em_2
        inc ixh
em_2:   djnz em_1
        ret
half    db 0

;--------------------------------------------------------------------------------------
; Per line: select address set A or B, 3 bytes, select vidctrl, switch + next line.
;--------------------------------------------------------------------------------------
stretch_build:
        ld hl,stretch_list
        ld de,$c000+40
        call st_put
        ld c,0
bl_1:   ld de,$8000+bitplane0a_loc
        bit 0,c
        jr z,bl_2
        ld de,$8000+bitplane0b_loc
bl_2:   call st_put
        ld de,$4000                     ; + 2: bits 7:0
        call st_put
        ld de,$4000                     ; + 4: bits 15:8
        call st_put
        ld de,empty_msb                     ; + 6: bits 18:16
        call st_put
        ld de,$8000+vreg_vidctrl
        call st_put
        ld a,c
        and 1
        rrca
        rrca
        rrca
        or %10000000
        ld e,a
        ld d,$20
        call st_put
        inc c
        ld a,c
        cp 200
        jr nz,bl_1
        ld de,$c1ff
st_put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret

;--------------------------------------------------------------------------------------
; The bar: corners at x = 210 + 85 * sin(a + k * 64). Side k is visible if corner k + 1
; is to the right of corner k. Its middle half is a lighter panel.
; Colours: side k = 16 * (k + 1) + brightness (width / 8), panel: + 64
;--------------------------------------------------------------------------------------
draw_bar:
        call vram_on
        ld c,0                          ; angle
br_1:   ld a,c                          ; 16 lines per 8KB page, from page 16
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,bar_msb*8
        ld (vreg_vidpage),a
        ld a,c
        and 15
        add a,a
        add a,video_base/256
        ld h,a                          ; HL = line
        ld l,0
        ld (br_line),hl
        ld d,h
        ld e,1
        ld (hl),0
        push bc
        ld bc,511
        ldir
        pop bc
        ld b,0                          ; side
br_2:   push bc
        ld a,b
        rrca
        rrca                            ; k * 64
        add a,c
        push af
        ld hl,bar_r
        call sine
        pop af
        push hl
        add a,64
        ld hl,bar_r
        call sine
        pop de                          ; DE = left, HL = right corner
        or a
        sbc hl,de
        jr z,br_3
        jp m,br_3
        ld a,l                          ; width 1-120
        ld (br_width),a
        ld hl,210
        add hl,de
        ld de,(br_line)
        add hl,de                       ; HL -> first pixel
        rrca
        rrca
        rrca
        and 15
        ld c,a
        ld a,b
        inc a
        rlca
        rlca
        rlca
        rlca
        or c
        ld e,a                          ; colour
        ld a,(br_width)
        srl a
        srl a
        ld d,a                          ; quarter
        push hl
        ld a,(br_width)
        ld b,a
br_4:   ld (hl),e
        inc hl
        djnz br_4
        pop hl
        ld a,d
        or a
        jr z,br_3
        ld c,d
        ld b,0
        add hl,bc
        ld b,d
        sla b
        ld a,e
        add a,64
br_5:   ld (hl),a
        inc hl
        djnz br_5
br_3:   pop bc
        inc b
        ld a,b
        cp 4
        jr nz,br_2
        inc c
        jp nz,br_1
        jp vram_off
br_line dw 0
br_width db 0

;--------------------------------------------------------------------------------------
draw_card:                              ; checks with the logo, blocks of 12 x 12
        call vram_on
        ld a,card_msb*8
        call vs_start
        ld c,0                          ; y
dc_1:   ld de,0                         ; x
dc_2:   push hl
        call card_pixel
        pop hl
        call vs_put
        inc de
        bit 1,d
        jr z,dc_2
        inc c
        bit 7,c
        jr z,dc_1
        jp vram_off

card_pixel:
        push de
        ld a,c                          ; block row: (y - 34) / 12 = 0-4
        sub 34
        jr c,cp_back
        ld h,255
cp_1:   inc h
        sub 12
        jr nc,cp_1
        ld a,h
        cp 5
        jr nc,cp_back
        ld l,a                          ; row * 24
        add a,a
        add a,l
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        push hl
        ld hl,0-22                      ; block column: (x - 22) / 12 = 0-22
        add hl,de
        pop de
        bit 7,h
        jr nz,cp_back
        push bc
        ld bc,12
        ld a,255
cp_2:   inc a
        or a
        sbc hl,bc
        jr nc,cp_2
        pop bc
        cp 23
        jr nc,cp_back
        ld l,a
        ld h,0
        add hl,de
        ld de,logo
        add hl,de
        ld a,(hl)
        cp "#"
        jr nz,cp_back
        pop de
        ld a,card_base+15
        ret
cp_back:
        pop de
        ld a,d                          ; outside x 0-319: empty
        cp 1
        jr c,cp_3
        jr nz,cp_4
        ld a,e
        cp 64
        jr nc,cp_4
cp_3:   ld a,e
        xor c
        and 16
        ld a,card_base+1
        ret z
        inc a
        ret
cp_4:   xor a
        ret
logo    db "#####.#####.#####.#####."
        db "#...#.#.....#.....#...#."
        db "#...#.#####.#.....#####."
        db "#...#.....#.#.....#...#."
        db "#####.#####.#####.#...#."

; Colours 16-143: 4 sides + 4 panels of 16 levels
; (needs only the CPU: the tints are levels of 16)
set_bar_colours:
        ld hl,palette+32
bar_colours:                            ; the same to a table at HL
        ld ix,tints
        ld b,8
sc_1:   push bc
        ld c,0
sc_2:   ld e,(ix+0)                     ; green
        call st_level
        rlca
        rlca
        rlca
        rlca
        ld d,a
        ld e,(ix+1)                     ; blue
        call st_level
        or d
        ld (hl),a
        inc hl
        ld e,(ix+2)                     ; red
        call st_level
        ld (hl),a
        inc hl
        inc c
        bit 4,c
        jr z,sc_2
        inc ix
        inc ix
        inc ix
        pop bc
        djnz sc_1
        ret
st_level:  push bc                         ; A = C * E / 16
        ld b,e
        xor a
        inc b
        jr lv_2
lv_1:   add a,c
lv_2:   djnz lv_1
        rrca
        rrca
        rrca
        rrca
        and 15
        pop bc
        ret
tints   db 2,2,15, 12,1,14, 13,4,2, 4,15,3      ; green, blue, red
        db 9,8,16, 16,8,16, 16,10,9, 11,16,10


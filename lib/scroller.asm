; scroller.asm - bouncing text of 16 x 16 sprites in FLOS's own font, and three layers of
; stars, in 57 sprites. EQU: font_buf (2KB), spr_buf (256 bytes).
; Colours: text 240-255 (shadow 241, letters 242-255), stars 1-3.
; Sprite definitions: 0-63 = characters 32-95, 64-66 = stars, 67 = empty
stars_n equ 36
chars_n equ 21
spr_n   equ stars_n+chars_n

;--------------------------------------------------------------------------------------
; scroll_init: FLOS keeps its font at VRAM $1E800: line y of character c at y * 256 + c,
; one bit per pixel. Doubled, with a shadow one pixel right and below.
;--------------------------------------------------------------------------------------
scroll_init:
        call vram_on
        ld a,15                         ; 8KB page 15 = VRAM $1E000
        ld (vreg_vidpage),a
        ld hl,video_base+$800
        ld de,font_buf
        ld bc,$800
        ldir
        call vram_off
        ld c,0                          ; definition
si_1:   ld a,c
        rrca
        rrca
        rrca
        rrca
        and 15                          ; 16 definitions per 4KB page
        push bc
        call sprram_on
        pop bc
        ld a,c
        and 15
        or sprite_base/256
        ld h,a
        ld l,0
        push bc
        ld de,0                         ; DE = the line above
        ld b,0                          ; B = y
si_2:   push bc
        push hl
        ld a,b                          ; font line = y / 2
        srl a
        add a,font_buf/256
        ld h,a
        ld a,c
        add a,32
        ld l,a
        ld a,(hl)
        pop hl
        push de                         ; shadow = line above, one to the right
        call sc_double                  ; A -> DE, each bit twice
        ex (sp),hl                      ; HL = line above, (SP) = pointer
        srl h
        rr l
        push hl
        pop ix
        pop hl
        push de
        ld a,b
        add a,242-1                     ; colour of the line: 242-255
        cp 242
        jr nc,si_3
        ld a,242
si_3:   cp 255
        jr c,si_4
        ld a,255
si_4:   ld c,a
        ld b,16
si_5:   add ix,ix
        ld a,0
        jr nc,si_6
        ld a,241
si_6:   sla e
        rl d
        jr nc,si_7
        ld a,c
si_7:   ld (hl),a
        inc hl
        djnz si_5
        pop de
        pop bc
        inc b
        bit 4,b
        jr z,si_2
        pop bc
        call sprram_off
        inc c
        ld a,c
        cp 64
        jr nz,si_1

        ld a,4                          ; page 4: 3 stars and an empty definition
        call sprram_on
        ld hl,sprite_base               ; (no LDIR onto itself: it can't be read)
        ld b,0
si_10:  xor a
        ld (hl),a
        inc h
        ld (hl),a
        inc h
        ld (hl),a
        inc h
        ld (hl),a
        dec h
        dec h
        dec h
        inc l
        djnz si_10
        ld a,1
        ld (sprite_base),a
        ld a,2
        ld (sprite_base+$100),a
        ld a,3
        ld (sprite_base+$200),a
        ld (sprite_base+$201),a
        call sprram_off

        ld ix,spr_buf                   ; stars: spread out, 3 layers
        ld b,stars_n
        ld hl,$3a71                     ; any number
si_8:   ld de,$6255                     ; HL = HL * 5 + constant: random enough
        push bc
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        add hl,de
        pop bc
        ld (ix+0),h
        ld a,b
        and 1
        or $10                          ; x bit 8: half of them. 1 block tall
        ld (ix+1),a
        ld a,b                          ; y: 5 lines apart
        add a,a
        add a,a
        add a,b
        add a,40
        ld (ix+2),a
        ld a,b
si_9:   sub 3
        jr nc,si_9
        add a,3+64
        ld (ix+3),a
        ld de,4
        add ix,de
        djnz si_8
        ret

sc_double:                              ; A -> DE = every bit twice
        push bc
        ld b,8
sd_1:   rlca
        push af
        rl e
        rl d
        pop af
        push af
        rl e
        rl d
        pop af
        djnz sd_1
        pop bc
        ret

;--------------------------------------------------------------------------------------
; scroll_calc: next positions of all sprites, in spr_buf. scroll_show: copy them to the
; registers, right after next_frame.
;--------------------------------------------------------------------------------------
scroll_calc:
        ld hl,sine_words+240*2          ; rot3d.asm keeps its matrix in the sine table
        ld de,mult_table+240*2
        ld bc,22
        ldir
        ld ix,spr_buf                   ; stars to the left: 1, 2 or 3 pixels
        ld b,stars_n
        ld de,4
sk_1:   ld a,(ix+3)
        sub 63                          ; 1-3
        ld c,a
        ld a,(ix+0)
        sub c
        ld (ix+0),a
        jr nc,sk_2
        ld a,(ix+1)                     ; below 0 ($100 with bit 8 = 1 becomes $0FF)
        xor 1
        ld (ix+1),a
sk_2:   add ix,de                       ; (x runs 0-511, 111-447 are visible)
        djnz sk_1

        ld a,(scroll_x)                 ; text: 2 pixels
        sub 2
        ld (scroll_x),a
        jr nc,sk_3
        add a,16
        ld (scroll_x),a
        ld hl,(scroll_pos)
        inc hl
        ld a,(hl)
        or a
        jr nz,sk_4
        ld hl,scroll_text
sk_4:   ld (scroll_pos),hl
sk_3:   ld hl,(scroll_pos)
        ld a,(scroll_x)
        add a,111                       ; first letter: left of the window
        ld e,a
        ld d,0
        ld b,chars_n
        ld a,(scroll_t)
        add a,3
        ld (scroll_t),a
        ld c,a
sk_5:   ld (ix+0),e
        ld a,d
        or $10
        ld (ix+1),a
        push hl
        ld a,c
        add a,10
        ld c,a
        ld hl,8
        call sine
        ld a,l
        add a,41+176
        ld (ix+2),a
        pop hl
        ld a,(hl)
        inc hl
        or a
        jr nz,sk_6
        ld hl,scroll_text
        ld a,(hl)
        inc hl
sk_6:   sub 32
        ld (ix+3),a
        ld a,e                          ; x + 16
        add a,16
        ld e,a
        jr nc,sk_7
        inc d
sk_7:   push de
        ld de,4
        add ix,de
        pop de
        djnz sk_5
        ret

scroll_show:
        ld hl,spr_buf
        ld de,sprite_registers
        ld a,(stars_on)
        or a
        jr nz,sh_2
        ld b,stars_n                    ; no stars: definition 67, all empty
sh_1:   ldi
        ldi
        ldi
        inc bc
        inc bc
        inc bc
        ld a,67
        ld (de),a
        inc de
        inc hl
        djnz sh_1
        ld bc,chars_n*4
        ldir
        ret
sh_2:   ld bc,spr_n*4
        ldir
        ret

scroll_x db 0
scroll_t db 0
stars_on db 1
scroll_pos dw scroll_text

; WINDOW - the display window: size and position of the picture on the screen.
; test frames: 20,60,a0,e0,120
;
; Shows:  - the two window registers behind one address (vreg_rasthi bit 2 selects)
;         - the size formulas:   left   = X_START * 16          (pixel counter)
;                                right  = 256 + X_STOP * 16
;                                top    = Y_START * 8           (line counter)
;                                bottom = 160 + Y_STOP * 8
;         - the bitmap is read for the window's width, so the modulo depends on it
;         - sprite coordinates of the corners:  left - 1, top + 1
;
; You should see 5 windows, 64 frames each, on a grey border: 320 x 200, 368 x 256 (the
; whole visible screen), 192 x 256, 368 x 96, 192 x 96. Always a checked picture that
; starts at the same corner, and in each corner a white box that touches both edges
; exactly.

        include "osca.inc"
        org $5000

stride  equ 512                         ; bytes per line of the bitmap at VRAM $20000

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        call rainbow
        ld hl,$0444
        ld (palette),hl                 ; border
        ld hl,$0fff
        ld (palette+2),hl               ; boxes
        call draw_picture
        call make_box
        ld hl,0
        ld (bitplane0a_loc),hl
        ld a,2
        ld (bitplane0a_loc+2),a
        call wait_vrt
        call set_size
        ld a,%10000000
        ld (vreg_vidctrl),a
        ld a,1
        ld (vreg_sprctrl),a

main:   call next_frame
        jr nz,quit
        call set_size
        jr main

quit:   call osca_exit
        xor a
        ret

; Window number = (frame / 64) mod 5
set_size:
        ld hl,(frame)
        add hl,hl
        add hl,hl
        ld a,h
ss_1:   sub 5
        jr nc,ss_1
        add a,5
        add a,a
        ld e,a
        ld d,0
        ld hl,sizes
        add hl,de
        ld b,(hl)                       ; Y_START, Y_STOP
        inc hl
        ld c,(hl)                       ; X_START, X_STOP
        push bc
        call set_window
        pop bc

        ld a,c                          ; right = 256 + X_STOP * 16
        and 15
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        inc h
        ld a,c                          ; left = X_START * 16
        and $f0
        ld e,a
        ld d,0
        ld (left),de
        ld (right),hl
        or a
        sbc hl,de                       ; width
        ex de,hl
        ld hl,stride
        or a
        sbc hl,de
        srl h
        rr l                            ; (stride - width) / 2 words: 72-160
        ld a,l
        ld (bitplane_modulo),a

        ld a,b                          ; top = Y_START * 8
        and $f0
        rrca
        ld (top),a
        ld a,b                          ; bottom = 160 + Y_STOP * 8
        and 15
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,160
        add hl,de
        ld (bottom),hl

        ld ix,sprite_registers          ; 4 corners
        ld hl,(left)
        dec hl
        ld de,(top)
        inc de
        call place
        ld hl,(right)
        ld de,-17
        add hl,de
        ld de,(top)
        inc de
        call place
        ld hl,(bottom)
        ld de,-15
        add hl,de
        push hl
        ex de,hl
        ld hl,(left)
        dec hl
        call place
        ld hl,(right)
        ld de,-17
        add hl,de
        pop de
place:  ld (ix+0),l                     ; HL = x, DE = y
        ld (ix+2),e
        ld a,d
        and 1
        add a,a                         ; y bit 8 -> bit 1
        ld d,a
        ld a,h
        and 1
        or d
        or $10
        ld (ix+1),a
        ld (ix+3),0
        ld de,4
        add ix,de
        ret

sizes   db $5a,$8c, $2e,$7e, $2e,$c8, $b3,$7e, $b3,$c8
left    dw 0
right   dw 0
top     dw 0
bottom  dw 0

draw_picture:                           ; 512 x 256: checks, brighter to the bottom right
        call vram_on
        ld a,2*8
        call vs_start
        ld c,0
dp_1:   ld de,0
dp_2:   ld a,e
        xor c
        and 16
        ld b,a
        ld a,d
        rra
        ld a,e
        rra                             ; x / 2
        srl a
        add a,c
        rra
        add a,b
        cp 2                            ; keep off the border and box colours
        jr nc,dp_3
        ld a,2
dp_3:   call vs_put
        inc de
        bit 1,d
        jr z,dp_2
        inc c
        jr nz,dp_1
        jp vram_off

make_box:
        xor a
        call sprram_on
        ld hl,sprite_base
        ld c,0
mb_1:   ld b,0
mb_2:   ld a,b
        or a
        jr z,mb_on
        cp 15
        jr z,mb_on
        ld a,c
        or a
        jr z,mb_on
        cp 15
        jr z,mb_on
        xor a
        jr mb_put
mb_on:  ld a,1
mb_put: ld (hl),a
        inc hl
        inc b
        bit 4,b
        jr z,mb_2
        inc c
        bit 4,c
        jr z,mb_1
        jp sprram_off

        include "common.asm"

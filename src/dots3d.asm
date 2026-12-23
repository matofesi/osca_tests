; DOTS3D - 160 dots in 3D that flow from one shape to the next.
; test frames: 60,8a,f0,170,1f0
;
; Shows:  - 160 points per frame turned and projected with the maths unit (lib/rot3d.asm)
;         - the blitter clears the page while the CPU calculates
;         - drawing single pixels fast: a table of line addresses, 8KB pages
;         - depth: 64 brightness levels, and near dots are 2 x 2 pixels
;         - morphing: each dot moves by 1/8 of the way that is left
;
; You should see: a ring, a sphere, a cube (with a small one inside) and a knot, 128
; frames each, turning smoothly. The dots stream from shape to shape. No flicker.

        include "osca.inc"
        include "blitmac.asm"
        org $5000

page_xor equ 2                          ; pages: VRAM $00000, $20000
rot_persp equ $8000                     ; buffers: FLOS bank 0
dots_y  equ $8200
dots_out equ $8400
dots_cur equ $8800
dots_all equ $9000

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call rot3d_init
        call dots_init
        call page_clear
        ld hl,$0002
        ld (palette),hl
        ld hl,palette+32
        ld c,0
co_1:   ld a,c                          ; 64 levels: green to yellow and white
        srl a
        srl a
        srl a
        add a,7
        cp 16
        jr c,co_2
        ld a,15
co_2:   ld b,a                          ; green = 7 + level / 8
        ld a,c
        srl a
        srl a
        ld d,a                          ; red = level / 4
        ld a,c
        sub 24
        jr nc,co_3
        xor a
co_3:   srl a
        cp 16
        jr c,co_4
        ld a,15
co_4:   ld e,a                          ; blue = (level - 24) / 2
        ld a,b
        rlca
        rlca
        rlca
        rlca
        or e
        ld (hl),a
        inc hl
        ld (hl),d
        inc hl
        inc c
        bit 6,c
        jr z,co_1
        ld hl,0
        ld (bitplane0a_loc),hl
        call wait_vrt
        call page_show
        ld a,%10000000
        ld (vreg_vidctrl),a

main:   ld hl,(frame)                   ; shape = (frame / 128) AND 3
        add hl,hl
        ld a,h
        and 3
        call dots_morph
        ld hl,rot_ay
        inc (hl)
        ld hl,rot_ax
        inc (hl)
        inc (hl)
        ld a,(frame)
        and 1
        ld hl,rot_az
        add a,(hl)
        ld (hl),a
        call dots_draw
        call next_frame
        jr nz,quit
        call page_show
        jr main

quit:   call osca_exit
        xor a
        ret

        include "rot3d.asm"
        include "dots.asm"
        include "page3d.asm"
        include "blit.asm"
        include "common.asm"
        include "objects.inc"

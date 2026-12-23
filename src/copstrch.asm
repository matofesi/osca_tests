; COPSTRCH - "stretch": a different bitmap address for every line.
; test frames: 40,120
;
; Shows:  - in chunky mode one address per line is all the hardware needs, so each screen
;           line can show ANY line of video memory, at any x offset
;         1. twister: VRAM holds one line of a square bar for each of 256 angles. The bar on
;            the screen is 200 of these lines, each with its own angle and x offset
;         2. a flipping card: the lines of a picture stretched, squeezed and mirrored
;         - clean switching with two address sets (explained in COPWAVE)
;         - the parts change every 256 frames
;
; You should see: 1. a coloured bar with four different sides, twisting and swinging;
; 2. a card with the OSCA logo turning around its horizontal axis. Clean left edges.
;
; The bitmaps never change: the CPU writes 600 bytes per frame into the LineCop program.

        include "osca.inc"
        org $5000

stretch_list equ $7000                  ; 12 bytes per line
bar_msb equ 2
card_msb equ 4
empty_msb equ 5
card_base equ 0
; VRAM $20000-$3FFFF: 256 lines of the bar, 512 bytes each
;      $40000-$4FFFF: the card, 128 lines of 512
;      $50000:        an empty line

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,0
        ld (palette),hl
        ld hl,$0126
        ld (palette+2),hl
        ld hl,$0238
        ld (palette+4),hl
        ld hl,$0fff
        ld (palette+30),hl
        call set_bar_colours
        call draw_bar
        call draw_card
        ld a,5*8
        ld bc,1*256
        call vram_fill
        call stretch_build
        ld a,$ff
        ld (bitplane_modulo),a          ; every line starts at its address
        call wait_vrt
        call update
        ld a,$80
        ld (linecop_addr2),a
        ld a,stretch_list/256
        ld (linecop_addr1),a
        ld a,1
        ld (linecop_addr0),a

main:   call next_frame
        jr nz,quit
        call update                     ; top to bottom, ahead of the raster beam
        jr main

quit:   call osca_exit
        xor a
        ret

update: ld a,(frame+1)
        and 1
        jp nz,card
        jp twister

        include "stretch.asm"
        include "common.asm"
        if $ > stretch_list
        error "program runs into the LineCop list"
        endif

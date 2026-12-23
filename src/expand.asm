; EXPAND - big pixels: a full-screen plasma of 80 x 50 "pixels" of 4 x 4.
;
; Shows:  - horizontal pixel expansion: the hardware repeats each byte 4 times (1-8)
;         - vertical expansion with the LineCop: modulo $FF makes the display restart at
;           the bitmap address on every line; every 4th line gets a new address
;         - the classic trade: 1/16 of the pixels, so the CPU can calculate all of them
;           50 times per second
;         - two LineCop programs, one per page, for double buffering
;
; You should see: a smooth, colourful, flowing plasma. All blocks are exactly 4 x 4.
;
; Effect ideas: fire, tunnels, rotating zoomers: everything that is calculated per pixel.

        include "osca.inc"
        org $5000

plasma_lists equ $7000                  ; LineCop programs: page 0 at $7000, page 1 at $7400
waves   equ $7800                       ; 2 tables: 64 + 63 * sin, 32 + 31 * sin(2x)
plasma_page equ 16                      ; VRAM $20000 and $24000 (4000 bytes each)
plasma_all equ 1

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call rainbow
        ld hl,$00aa                     ; the plasma uses all 256 colours, 0 too: it has to
                                        ; fit between 255 and 1 (and is the border)
        ld (palette),hl
        call plasma_init
        call plasma_mode
        call plasma
        call wait_vrt
        ld a,$80
        ld (linecop_addr2),a
        call plasma_show
        ld a,1
        ld (linecop_addr0),a

main:   call plasma
        call next_frame
        jr nz,quit
        call plasma_show
        jr main

quit:   call osca_exit
        xor a
        ret


        include "plasmafx.asm"
        include "common.asm"

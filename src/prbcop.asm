; PRBCOP - hardware probe: how much can the LineCop do on one line?
; test frames: 8
;
; Stripe n (n = 1-24) is switched on, followed by n * 20 register writes on the same line,
; then switched off 4 lines later. The manual says: if the LineCop is not finished at the
; end of the line, it stops until the next frame. Then the stripe that was too much is
; never switched off and fills the rest of the screen.
;
; Count the stripes; every 5th is yellow. If stripe n is the endless one, a line has time
; for at least (n - 1) * 20 and less than about n * 20 writes. From the manual's timing (1024
; clocks per line, 3 per write, some for the sound DMA) n should be 17.
; Measured on real hardware (V6Z80P OSCA on Tang, 2026-12-23): n = 17. 16 * 20 = 320 writes fit,
; 340 do not, and the LineCop then stops until the next frame, as the manual says.
; Versions of osca-emu up to 0.3.1 don't have this limit and show all 24 stripes.
;
; While this runs, the CPU loses most of the time on 24 lines per frame.

        include "osca.inc"
        org $5000

list    equ $8000                       ; about 12KB, FLOS bank 0 = system RAM $08000
stripes equ 24

        call osca_init
        ld bc,$5a8c
        call set_window
        ld a,%00000100                  ; colour 0 everywhere
        ld (vreg_vidctrl),a

        ld hl,list
        ld c,0                          ; stripe - 1
bl_1:   ld a,c                          ; wait for line 42 + 8 * stripe
        add a,a
        add a,a
        add a,a
        add a,42
        push af
        call put_wait
        ld de,$8000                     ; colour 0
        call put
        ld a,c
        inc a
bl_2:   sub 5
        jr z,bl_yellow
        jr nc,bl_2
        ld de,$4000+$6c                 ; low byte, next register
        call put
        ld de,$0003                     ; $36C blue
        jr bl_3
bl_yellow:
        ld de,$4000+$c0
        call put
        ld de,$000f                     ; $FC0 yellow
bl_3:   call put
        ld de,$8000+255*2               ; the ballast: writes to colour 255, not visible
        call put
        ld de,$0000
        ld a,c
        inc a
bl_4:   ld b,20
bl_5:   call put
        djnz bl_5
        dec a
        jr nz,bl_4
        pop af
        add a,4                         ; stripe off: dark grey
        call put_wait
        ld de,$8000
        call put
        ld de,$4022
        call put
        ld de,$0002
        call put
        inc c
        ld a,c
        cp stripes
        jr nz,bl_1
        ld de,$c0fc                     ; below the last stripe: black
        call put
        ld de,$8000
        call put
        ld de,$4000
        call put
        ld de,$0000
        call put
        ld de,$c1ff
        call put

        call wait_vrt
        ld a,$80                        ; address bits 18:16 = 0
        ld (linecop_addr2),a
        ld a,list/256
        ld (linecop_addr1),a
        ld a,1
        ld (linecop_addr0),a

main:   call next_frame
        jr z,main
        call osca_exit
        xor a
        ret

put_wait:
        ld e,a
        ld d,$c0
put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret

        include "common.asm"

; PRBFETCH - hardware probe: left border in chunky mode, and when the fine scroll acts.
; test frames: 8
;
; 1. TOP: a chunky picture of upright colour columns, 16 pixels wide, with the wide left
;    border on (vreg_vidctrl bit 1) in all lines.
;      columns upright:             the border only covers the pixels (as in the emulator)
;      columns lean / shredded:     with the border on, every line reads 16 bytes less
;
; 2. BOTTOM: a planar picture with upright white stripes on the left. The LineCop sets the
;    fine scroll (vreg_xhws) to 8 after "wait L", and back to 0 after "wait L + 32": the
;    stripes jump 8 pixels to the right, and back. On the right there is a small staircase at
;    both places, one line per step: L - 3, L - 2, L - 1, then the LONG step is line L, then
;    L + 1, L + 2, L + 3. On which step do the stripes jump?
;      on the long step:            the scroll acts from line L (as in the emulator)

        include "osca.inc"
        include "copmac.asm"
        org $5000

y0      equ 40
top_h   equ 90                          ; lines of part 1
bot     equ 96                          ; first line of part 2 (6 blank lines between)
jump    equ bot+30                      ; picture line L

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call rainbow
        ld hl,$0fff
        ld (palette+2),hl
        call draw_top
        call draw_bottom
        call wait_vrt
        ld a,$80
        ld (linecop_addr2),a
        ld hl,list+1
        ld a,h
        ld (linecop_addr1),a
        ld a,l
        ld (linecop_addr0),a

main:   call next_frame
        jr z,main
        call osca_exit
        xor a
        ret

        if $ and 1
        db 0
        endif
list:   cwait y0-4
        csel vreg_xhws
        cputi 0
        cput %10000110                  ; chunky, border, inhibit
        csel vreg_yhws_bplcount
        cput 0
        csel bitplane0a_loc
        cputi 0
        cputi 0
        cput 2
        csel bitplane_modulo
        cput 0
        cwait y0
        csel vreg_vidctrl
        cput %10000010
        csel bitplane0a_loc+3
        cput 0
        cwait y0+top_h
        csel vreg_vidctrl
        cput %10000110
        cwait y0+top_h+3
        csel vreg_vidctrl
        cput %00000100                  ; planar, no border, inhibit
        csel bitplane0a_loc
        cputi 0
        cputi 0
        cput 3
        cwait y0+bot
        csel vreg_vidctrl
        cput %00000000
        csel bitplane0a_loc+3
        cput 0
        cwait y0+jump
        csel vreg_xhws
        cput 8
        cwait y0+jump+32
        csel vreg_xhws
        cput 0
        cwait $1ff

draw_top:                               ; VRAM $20000: 320 bytes per line
        call vram_on
        ld a,2*8
        call vs_start
        ld c,top_h
dt_1:   ld b,20
        ld d,16
dt_2:   ld e,16
dt_3:   ld a,d
        call vs_put
        dec e
        jr nz,dt_3
        ld a,d
        add a,37
        ld d,a
        djnz dt_2
        dec c
        jr nz,dt_1
        jp vram_off

draw_bottom:                            ; VRAM $30000: 40 bytes per line
        call vram_on
        ld a,3*8
        call vs_start
        ld c,bot                        ; picture line
db_1:   ld b,5                          ; 5 white and 5 black stripes
db_2:   ld a,$ff
        call vs_put
        ld a,$ff
        call vs_put
        xor a
        call vs_put
        xor a
        call vs_put
        djnz db_2
        ld a,c                          ; step 0-6, others: none
        sub jump-3
        cp 7
        jr c,db_3
        sub 32
db_3:   ld d,a
        ld b,0                          ; word 0-9 of the right half
db_4:   ld a,d
        cp 7
        jr nc,db_5
        cp b
        jr z,db_6                       ; the step
        cp 3
        jr nz,db_5
        cp b
        jr c,db_6                       ; line L: all to the right of it, too
db_5:   xor a
        jr db_7
db_6:   ld a,$ff
db_7:   ld e,a
        call vs_put
        ld a,e
        call vs_put
        inc b
        ld a,b
        cp 10
        jr nz,db_4
        inc c
        ld a,c
        cp 200
        jr nz,db_1
        jp vram_off

        include "common.asm"

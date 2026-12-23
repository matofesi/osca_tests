; COPSPLIT - five video modes on one screen, switched by the LineCop.
;
; Shows:  - which registers make up a "screen", and how to change them all at a line
;         - the join: when does a LineCop write become visible? Counting picture lines
;           (the window's first line is 40), a write after "wait L" shows
;             from line L - 2:   colours, hi-res, wide left border: act while a finished
;                                line is displayed
;             from line L - 1:   bitmap address, pixel width on / off: act while a line is
;                                being fetched
;             from line L:       video mode, video inhibit, address restart
;           (Seen on OSCA on Tang.)
;           So three lines are blanked (video inhibit), everything changes behind them, and
;           the next line starts cleanly in the new mode. Scroll, border, address and
;           mode are set one line early: a line is already being fetched while the one
;           before it is displayed. Setting them in the last moment made the first line
;           jump, and shifted a chunky band by 16 pixels.
;         - wide left border: hides the garbage at the left edge of fine scrolling
;
; You should see 5 bands with three black lines between them:
;   1. chunky, 256 colours           swinging left and right
;   2. planar, 1 plane               orange zigzag, moving left smoothly for ever
;   3. chunky, pixels 4 wide         swinging the other way
;   4. tilemap, 16 x 16 tiles        swinging by 15 pixels (fine scroll only)
;   5. hi-res, 640 pixels            left: 1 pixel wide stripes, right: 2 pixels wide;
;                                    below: 16 greys. (No fine stripes on a VGA screen.)
; The edges of the bands must be perfectly still and clean.

        include "osca.inc"
        include "copmac.asm"
        org $5000

y0      equ 40                          ; first line of the window
band    equ 40                          ; lines per band
ink     equ $f80                        ; colour 1 in band 2

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call rainbow
        call greys
        call draw_band1
        call draw_band2
        call draw_band3
        call draw_band4
        call draw_band5
        call animate
        call wait_vrt
        ld a,$80                        ; LineCop on. Bit 7: not the palette control
        ld (linecop_addr2),a
        ld hl,list+1
        ld a,h
        ld (linecop_addr1),a
        ld a,l
        ld (linecop_addr0),a

main:   call next_frame
        jr nz,quit
        call animate                    ; patches the running list, but in the last line of
        jr main                         ; the frame it has nothing left to do

quit:   call osca_exit
        xor a
        ret

;--------------------------------------------------------------------------------------
; The LineCop program. A band starts at line T, and the 3 lines above it are blank:
;   wait T - 3:  old mode + video inhibit
;   wait T - 1:  scroll, address, new mode + video inhibit. The fastest bits (border) are
;                visible from T - 3, so nothing of this can be seen
;   wait T:      restart at the bitmap address, inhibit off: from T. Hi-res and colours:
;                from T - 2, blank
;--------------------------------------------------------------------------------------
; old: vreg_vidctrl of the band above. msb, address: start of the data. scroll, mode, yhws,
; ext, modulo: the registers.
; The offsets are used by "animate" to patch the list.
split   macro top,old,msb,scroll,mode,yhws,ext,modulo
        cwait top-3
        csel vreg_vidctrl
        cput (old)+%00000100
        cwait top-1
        csel vreg_xhws
        cputi scroll                    ; + 10
        cput (mode)+%00000100
        csel vreg_yhws_bplcount
        cput yhws
        csel bitplane0a_loc
        cputi 0                         ; + 20
        cputi 0                         ; + 22
        cput msb
        csel bitplane_modulo
        cput modulo
        cwait top
        csel vreg_vidctrl
        cput mode
        csel bitplane0a_loc+3
        cput 0                          ; restart at the bitmap address
        csel vreg_ext_vidctrl
        cput ext
        endm

o_scroll equ 10                         ; offsets of the bytes that "animate" changes
o_addr  equ 20

        if $ and 1
        db 0                            ; a LineCop program must start at an even address
        endif
list:
band1:  split y0,%10000000,2,0,%10000000,0,0,96
band2:  split y0+band,%10000000,3,0,%00000010,0,0,12
        csel palette+2                  ; colour 1 belongs to this band...
        cputi ink and 255
        cput ink/256
band3:  split y0+band*2,%00000010,4,0,%10001000,3,0,88
band4:  split y0+band*3,%10001000,0,0,%00000011,0,0,0
band5:  split y0+band*4,%00000011,5,0,%10000000,0,%00001000,0
        csel palette+2                  ; ...and is dark grey in this one
        cputi $11
        cput $01
        cwait y0+band*5+2               ; first line below the window: normal pixels again
        csel vreg_ext_vidctrl
        cput 0
        cwait $1ff

animate:
        ld a,(frame)                    ; band 1: x = 96 + 95 * sin(t)
        ld hl,95
        call sine
        ld de,96
        add hl,de
        ld a,l
        ld (band1+o_addr),a
        ld a,h
        ld (band1+o_addr+2),a

        ld a,(frame)                    ; band 2: x = t. Planar data is fetched in words:
        neg                             ; address in steps of 16 pixels, and the fine
        and 15                          ; scroll register (to the right!) for the rest
        ld (band2+o_scroll),a
        ld a,(frame)
        and 127                         ; the pattern repeats after 128 pixels
        add a,15
        rrca
        rrca
        rrca
        and %00011110                   ; (x + 15) / 16 * 2
        ld (band2+o_addr),a

        ld a,(frame)                    ; band 3: x = 88 - 87 * sin(t)
        add a,128
        ld hl,87
        call sine
        ld a,l
        add a,88
        ld (band3+o_addr),a

        ld a,(frame)                    ; band 4: 0-15-0
        bit 4,a
        jr z,an_1
        cpl
an_1:   and 15
        ld (band4+o_scroll),a
        ret

;--------------------------------------------------------------------------------------
; Pictures
;--------------------------------------------------------------------------------------
draw_band1:                             ; VRAM $20000: 512 x 40, colour x / 2 + 4y, not 0-15
        call vram_on
        ld a,2*8
        call vs_start
        ld c,0
d1_1:   ld b,0
d1_2:   ld a,c
        add a,a
        add a,a
        add a,b
        cp 16
        jr nc,d1_3
        add a,16
d1_3:   push af
        call vs_put
        pop af
        call vs_put
        inc b
        jr nz,d1_2
        inc c
        ld a,c
        cp band
        jr nz,d1_1
        jp vram_off

draw_band2:                             ; VRAM $30000: 1 bit per pixel, 64 bytes per line
        call vram_on
        ld a,3*8
        call vs_start
        ld c,0                          ; y
d2_1:   ld b,0                          ; x; twice 256 pixels = 64 bytes
        call d2_half
        call d2_half
        inc c
        ld a,c
        cp band
        jr nz,d2_1
        jp vram_off
d2_half:
        ld d,1                          ; the 1 falls out after 8 pixels
d2_2:   ld a,c
        sub band/2                      ; arrow: |y - 20| + x
        jr nc,d2_3
        neg
d2_3:   add a,b
        and 16
        add a,$ff                       ; carry = pixel
        rl d
        inc b
        jr c,d2_4
        jr d2_2
d2_4:   ld a,d
        call vs_put
        ld a,b
        or a
        jr nz,d2_half
        ret

draw_band3:                             ; VRAM $40000: 256 bytes per line
        call vram_on
        ld a,4*8
        call vs_start
        ld c,0
d3_1:   ld b,0
d3_2:   ld a,c
        srl a                           ; pixels 4 wide, 4 lines tall
        srl a
        xor b
        add a,a
        add a,a
        add a,a
        or 32
        call vs_put
        inc b
        jr nz,d3_2
        inc c
        ld a,c
        cp band
        jr nz,d3_1
        jp vram_off

draw_band4:                             ; legacy tilemap: map at $00000, tiles 8-15
        call vram_on
        xor a
        ld (vreg_vidpage),a
        ld hl,video_base                ; map: 16 rows of 32
        ld bc,512
d4_1:   ld a,l
        ld d,a
        rrca                            ; row
        rrca
        rrca
        rrca
        rrca
        add a,d                         ; + column
        and 7
        or 8
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,d4_1
        ld hl,video_base+8*256          ; tile n at n * 256
        ld e,8
d4_tile:
        ld c,0
d4_2:   ld b,0
d4_3:   ld a,b                          ; frame: white top and left, dark bottom and right
        or a
        jr z,d4_white
        ld a,c
        or a
        jr z,d4_white
        ld a,b
        cp 15
        jr z,d4_dark
        ld a,c
        cp 15
        jr z,d4_dark
        ld a,e                          ; inside: one colour per tile
        rlca
        rlca
        rlca
        rlca
        rlca
        or 24
        jr d4_put
d4_white:
        ld a,15
        jr d4_put
d4_dark:
        ld a,3
d4_put: ld (hl),a
        inc hl
        inc b
        bit 4,b
        jr z,d4_3
        inc c
        bit 4,c
        jr z,d4_2
        inc e
        bit 4,e
        jr z,d4_tile
        jp vram_off

draw_band5:                             ; VRAM $50000: 2 pixels per byte, 320 bytes per line
        call vram_on
        ld a,5*8
        call vs_start
        ld c,0
d5_1:   ld de,$ff00                     ; upper half. D = byte, E = x
        ld b,160
        ld a,c
        cp band/2
        jr nc,d5_grey
d5_2:   ld a,$f0                        ; white, black
        call vs_put
        djnz d5_2
        ld b,160
d5_3:   ld a,d                          ; white, white, then black, black
        call vs_put
        ld a,d
        cpl
        ld d,a
        djnz d5_3
        jr d5_next
d5_grey:
        ld d,0                          ; 16 greys of 20 bytes
d5_4:   ld b,20
d5_5:   ld a,d
        call vs_put
        djnz d5_5
        ld a,d
        add a,$11
        ld d,a
        jr nc,d5_4
d5_next:
        inc c
        ld a,c
        cp band
        jr nz,d5_1
        jp vram_off

greys:  ld hl,palette                   ; colours 0-15 = grey levels
        xor a
gr_1:   ld (hl),a
        inc hl
        ld b,a
        and 15
        ld (hl),a
        inc hl
        ld a,b
        add a,$11
        jr nc,gr_1
        ret

        include "common.asm"

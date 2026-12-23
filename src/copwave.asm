; COPWAVE - a sunset over water: per-line scroll, mirror and colours by the LineCop.
;
; Shows:  - wobble: a different fine scroll value on every line
;         - mirror: every line of the window has its own bitmap address, so the water
;           is the same picture read upside down (and squeezed by 2/3)
;         - the CLEAN way to change bitmap addresses on each line: there are two sets of
;           address registers. Line n writes the set that is not in use, then switches
;           sets with vreg_vidctrl; the switch happens between lines. Writing the
;           set in use would show some old pixels at the left edge
;         - colour 0 as a sky gradient, also in the border
;
; You should see: a striped sun behind dark hills, OSCA in the sky waving gently, and the
; whole picture reflected in water with waves that grow towards the bottom. The left edge
; must be straight and clean.
;
; The CPU only changes ONE byte per line and frame: the scroll value.

        include "osca.inc"
        org $5000

list    equ $6000                       ; LineCop program: 32 bytes per line
y0      equ 40                          ; first line of the window
horizon equ 120                         ; lines of sky; the other 80 are water
o_xhws  equ 14*2                        ; offset of the scroll value in a line's part

; Planes, VRAM $20000 / $22000 / $24000, 40 bytes per line: hills, sun, logo
        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,colours
        ld de,palette
        ld bc,16
        ldir
        call make_hills
        call draw_picture
        call draw_logo
        call build_list

        ld a,2                          ; 3 planes
        ld (vreg_yhws_bplcount),a
        ld (bitplane0a_loc+2),a         ; bits 18:16 = 2 for all planes in both sets
        ld (bitplane1a_loc+2),a
        ld (bitplane2a_loc+2),a
        ld (bitplane0b_loc+2),a
        ld (bitplane1b_loc+2),a
        ld (bitplane2b_loc+2),a
        ld a,$ff                        ; modulo $FF: every line starts at offset 0, the
        ld (bitplane_modulo),a          ; addresses alone say what is shown
        call wait_vrt
        call wave
        ld a,$80
        ld (linecop_addr2),a
        ld a,list/256
        ld (linecop_addr1),a
        ld a,1
        ld (linecop_addr0),a            ; LineCop on

main:   call next_frame
        jr nz,quit
        call wave                       ; about 30 lines of time; the window starts later
        jr main

quit:   call osca_exit
        xor a
        ret

colours dw $000,$203,$fd3,$203,$fff,$fff,$fff,$fff

;--------------------------------------------------------------------------------------
; For each line of the window, 16 instructions = 32 bytes:
;   (nothing), colour 0, addresses of 3 planes, fine scroll, set switch + next line
; "wait L" + set switch shows on line L of the picture, colours already on line L - 2.
;--------------------------------------------------------------------------------------
build_list:
        ld hl,list
        ld de,$c000+y0
        call put
        ld c,0                          ; C = line of the window
bl_line:
        ld de,$8000                     ; select colour 0
        call put                        ; (twice: rounds the part up to 32 bytes)
        call put
        push hl
        ld a,c                          ; a colour is visible 2 lines before the bitmap
        sub 2
        jr nc,bl_1
        xor a
bl_1:   rrca
        rrca
        and %00111110                   ; line / 8 * 2
        ld e,a
        ld d,0
        ld hl,sky
        add hl,de
        ld e,(hl)
        inc hl
        ld b,(hl)
        pop hl
        ld d,$40                        ; low byte, then the next register
        call put
        ld e,b
        ld d,0
        call put

        ld a,c                          ; which line of the picture?
        cp horizon
        jr c,bl_2
        sub horizon                     ; water: 119 - n * 3 / 2
        ld b,a
        srl a
        add a,b
        ld b,a
        ld a,horizon-1
        sub b
bl_2:   push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de                       ; * 40
        ld (address),hl
        pop hl
        ld e,bitplane0a_loc and 255     ; set A on even lines, set B on odd ones
        bit 0,c
        jr z,bl_3
        ld e,bitplane0b_loc and 255
bl_3:   ld b,3
bl_plane:
        ld d,$80+bitplane0a_loc/256
        call put                        ; select the plane's address
        push de
        ld de,(address)
        ld a,d
        ld d,$40
        call put                        ; bits 7:0
        ld e,a
        ld d,0
        call put                        ; bits 15:8
        ld de,(address)                 ; next plane: $2000 further
        ld a,d
        add a,$20
        ld d,a
        ld (address),de
        pop de
        ld a,e
        add a,4
        ld e,a
        djnz bl_plane
        ld de,$8000+vreg_xhws
        call put
        ld de,$4000+7                   ; scroll, changed by "wave"; next register
        call put
        ld a,c                          ; vreg_vidctrl: planar, wide left border,
        and 1                           ; bit 5 = the set written above
        rrca
        rrca
        rrca
        or %00000010
        ld e,a
        ld d,$20                        ; then wait for the next line
        call put
        inc c
        ld a,c
        cp 200
        jp nz,bl_line
        ld de,$c000+y0+200+2            ; black below the window (colours: 2 lines later)
        call put
        ld de,$8000
        call put
        ld de,$4000
        call put
        ld de,$0000
        call put
        ld de,$c1ff
put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret
address dw 0

; 25 steps of 8 lines: 15 of sky, 10 of water
sky     dw $003,$004,$105,$206,$306,$407,$507,$607,$716,$825,$934,$a43,$b52,$c61,$d71
        dw $840,$731,$621,$522,$413,$313,$213,$113,$103,$002

;--------------------------------------------------------------------------------------
; wave: the scroll values. 0-15 pixels to the right, 7 = rest.
; Scrolling shows garbage in the first 0-15 pixels: hidden by the wide left border.
;--------------------------------------------------------------------------------------
wave:   ld ix,list+2+8*32+o_xhws        ; the logo, lines 8-55
        ld a,(frame)
        add a,a
        ld c,a                          ; angle
        ld b,48
wa_1:   ld a,c
        ld hl,4
        call sine
        ld a,l
        add a,7
        ld (ix+0),a
        ld a,c
        add a,5
        ld c,a
        ld de,32
        add ix,de
        djnz wa_1

        ld ix,list+2+horizon*32+o_xhws  ; water: amplitude 1-7, longer waves at the bottom
        ld a,(frame)
        neg
        add a,a
        add a,a
        ld c,a
        ld b,80
wa_2:   ld a,80+12
        sub b
        rrca
        rrca
        rrca
        and 31
        cp 8
        jr c,wa_3
        ld a,7
wa_3:   ld l,a
        ld h,0
        ld a,c
        call sine
        ld a,l
        add a,7
        ld (ix+0),a
        ld a,b                          ; angle step 12-31
        srl a
        srl a
        add a,12
        add a,c
        ld c,a
        ld de,32
        add ix,de
        djnz wa_2
        ret

;--------------------------------------------------------------------------------------
; Picture
;--------------------------------------------------------------------------------------
make_hills:                             ; top line of the hills for x = 0-319
        ld ix,hills
        ld bc,0
mh_1:   ld a,c                          ; 98 + 9 sin(2x) + 5 sin(5x + 30)
        add a,a
        ld hl,9
        call sine
        ld e,l
        ld a,c
        add a,a
        add a,a
        add a,c
        add a,30
        ld hl,5
        call sine
        ld a,l
        add a,e
        add a,98
        ld (ix+0),a
        inc ix
        inc bc
        ld a,b
        or a
        jr z,mh_1
        ld a,c
        cp 320-256
        jr nz,mh_1
        ret

; Planes 0 (hills) and 1 (sun) line by line, each in its own 8KB page
draw_picture:
        call vram_on
        ld iy,video_base
        ld c,0                          ; y
dp_line:
        ld ix,hills
        ld de,0-160                     ; x - 160
dp_byte:
        ld b,8
dp_pix: ld a,c                          ; hills: y >= top
        cp (ix+0)
        ccf
        ld hl,bits_hills
        rl (hl)
        call sun_pixel
        ld hl,bits_sun
        rl (hl)
        inc ix
        inc de
        djnz dp_pix
        ld a,2*8
        ld (vreg_vidpage),a
        ld a,(bits_hills)
        ld (iy+0),a
        ld a,2*8+1
        ld (vreg_vidpage),a
        ld a,(bits_sun)
        ld (iy+0),a
        inc iy
        ld a,d
        or a
        jr nz,dp_byte
        ld a,e
        cp 160
        jr nz,dp_byte
        inc c
        ld a,c
        cp horizon
        jr nz,dp_line
        jp vram_off
bits_hills db 0
bits_sun   db 0

; carry = (DE = x - 160, C = y) is in the sun: centre (0, 78), radius 40
sun_pixel:
        ld a,c                          ; gaps of 2 lines in the lower half
        cp 72
        jr c,su_1
        and 7
        cp 2
        ccf
        ret nc
su_1:   ld a,d                          ; |x| < 64 only
        or a
        ld a,e
        jr z,su_2
        neg
        jr z,su_no
su_2:   cp 64
        ret nc
        push bc
        push de
        ld b,a
        ld a,c
        sub 78
        cp 64
        jr c,su_3
        cp 192
        jr nc,su_3
        or a
        jr su_4
su_3:   ld c,a
        xor a                           ; squares of B - 0 and C - 0
        call dist2
        ld de,1600
        or a
        sbc hl,de                       ; carry = inside
su_4:   pop de
        pop bc
        ret
su_no:  or a
        ret

draw_logo:                              ; plane 2: 4 letters of 5 x 5 blocks of 8 x 8
        ld a,2*8+2
        ld bc,1*256
        call vram_fill
        call vram_on
        ld a,2*8+2
        ld (vreg_vidpage),a
        ld hl,logo
        ld de,video_base+12*40+8        ; line 12, x 64
        ld b,5
dl_row: push bc
        push de
        ld c,24                         ; 24 columns
dl_col: ld b,8
        ld a,(hl)
        inc hl
        sub "."
        jr z,dl_1
        ld a,$ff
dl_1:   push de
        push hl
        ex de,hl
        ld de,40
dl_2:   ld (hl),a
        add hl,de
        djnz dl_2
        pop hl
        pop de
        inc de
        dec c
        jr nz,dl_col
        pop de
        ex de,hl
        ld bc,8*40
        add hl,bc
        ex de,hl
        pop bc
        djnz dl_row
        jp vram_off
logo    db "#####.#####.#####.#####."
        db "#...#.#.....#.....#...#."
        db "#...#.#####.#.....#####."
        db "#...#.....#.#.....#...#."
        db "#####.#####.#####.#...#."

        include "dist2.asm"
        include "common.asm"
        if $ > list
        error "program runs into the LineCop list"
        endif
hills   equ list+200*32+32              ; 320 bytes after the list

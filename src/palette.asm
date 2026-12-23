; PALETTE - 256 colours at a time, 4096 on one screen.
; test frames: 10,110
;
; Shows:  - the 12-bit colours: $0RGB, low byte first
;         - the two palettes: one is shown, the other can be written ("live" and "target")
;         1. all 4096 colours at once: while a band of 12 lines is shown with one palette,
;            the LineCop loads the other one, 32 colours per line, and then swaps them
;         2. fading by the CPU: calculate into the hidden palette, swap between frames
;         - the parts change every 256 frames
;
; You should see: 1. 16 bands. Red grows from band to band; from left to right there are 16
; steps of green, each with 16 shades of blue. The border follows colour 0 (red only).
; Sharp edges between the bands. 2. A rainbow that fades to black and back, evenly.
;
; Effect ideas: 256 new colours every 8 lines: pictures with thousands of colours.

        include "osca.inc"
        org $5000

list    equ $8000                       ; 17KB of LineCop program (system RAM $08000)
y0      equ 40

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$59aa                     ; 256 x 192
        call set_window
        ld a,2*8                        ; bitmap: colour = x, VRAM $20000, one line only
        ld (vreg_vidpage),a
        call vram_on
        ld hl,video_base
dl_1:   ld (hl),l
        inc l
        jr nz,dl_1
        call vram_off
        ld a,$ff                        ; modulo $FF: repeat this line for ever
        ld (bitplane_modulo),a
        ld hl,0
        ld (bitplane0a_loc),hl
        ld a,2
        ld (bitplane0a_loc+2),a
        call build_list
        ld hl,colours
        call rainbow_to
        ld hl,0
        ld (colours),hl
        call wait_vrt
        ld a,%10000000
        ld (vreg_vidctrl),a
        ld a,$80
        ld (linecop_addr2),a
        ld a,list/256
        ld (linecop_addr1),a

main:   ld a,(frame+1)                  ; bit 8 of the frame counter: part
        and 1
        jr nz,part2
        ld a,1
        ld (linecop_addr0),a            ; part 1: only the LineCop works
        call next_frame
        jr z,main
        jr quit

part2:  xor a
        ld (linecop_addr0),a
        call fade
        call next_frame
        jr nz,quit
        ld a,(target)                   ; show the new palette: 0 or 1
        ld (vreg_palette_ctrl),a
        jr main

quit:   call osca_exit
        xor a
        ret

;--------------------------------------------------------------------------------------
; Part 1. For band n (red = n), palette n AND 1 is loaded in the 8 lines from 11 lines
; before the band, and shown from its first line.
;--------------------------------------------------------------------------------------
build_list:
        ld hl,list
        ld c,0                          ; n
bl_1:   ld a,c                          ; first line of the band
        add a,a
        add a,c
        add a,a
        add a,a
        add a,y0+1                      ; "wait L" shows the swap from line L - 1. (Colour writes
                                        ; are a line faster.)
        ld (band),a
        sub 11                          ; not 12: that is the line of the previous swap, and
        ld (line),a                     ; a wait for the line we are on lasts until next frame
        ld a,c
        and 1
        or 2                            ; 2 / 3: write to palette A / B
        ld e,a
        ld b,0                          ; colour number
bl_2:   push de
        ld a,(line)
        ld e,a
        inc a
        ld (line),a
        ld d,$c0
        call put                        ; wait
        ld de,$8000+vreg_palette_ctrl
        call put
        pop de
        ld d,0
        call put                        ; target palette
        push de
        ld e,b                          ; select colour B: register B * 2
        ld d,0
        sla e
        rl d
        set 7,d
        call put
bl_3:   ld e,b                          ; low byte: green and blue = colour number
        ld d,$40
        call put
        ld e,c                          ; high byte: red = band
        call put
        inc b
        ld a,b
        and 31
        jr nz,bl_3
        pop de
        ld a,b
        or a
        jr nz,bl_2
        ld a,(band)
        ld e,a
        ld d,$c0
        call put
        ld de,$8000+vreg_palette_ctrl
        call put
        ld a,c
        and 1                           ; 0 / 1: show palette A / B
        ld e,a
        ld d,0
        call put
        inc c
        ld a,c
        cp 16
        jr nz,bl_1
        ld de,$c000+y0+192+2            ; border black below the last band: colour 0 of
        call put                        ; palette B, which is also the target now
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
band    db 0
line    db 0

;--------------------------------------------------------------------------------------
; Part 2. Brightness 0-16; a small table of c * brightness / 16 for the 16 levels makes it
; fast enough for 256 colours per frame.
;--------------------------------------------------------------------------------------
fade:   ld a,(target)
        xor 1
        ld (target),a
        or 2
        ld (vreg_palette_ctrl),a        ; write to the hidden palette
        ld a,(frame)                    ; 16...0...16 in 128 frames
        rrca
        rrca
        and 31
        sub 16
        jr nc,fa_1
        neg
fa_1:   ld e,a
        ld hl,levels
        ld d,0                          ; sum
        ld b,16
fa_2:   ld a,d
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (hl),a
        inc hl
        ld a,d
        add a,e
        ld d,a
        djnz fa_2
        ld hl,colours
        ld de,palette
        ld b,0
fa_3:   push bc
        ld a,(hl)                       ; blue
        and 15
        call level
        ld c,a
        ld a,(hl)                       ; green
        rrca
        rrca
        rrca
        rrca
        and 15
        call level
        rlca
        rlca
        rlca
        rlca
        or c
        ld (de),a
        inc hl
        inc de
        ld a,(hl)                       ; red
        call level
        ld (de),a
        inc hl
        inc de
        pop bc
        djnz fa_3
        ret
level:  push hl                         ; levels does not cross a page: only L changes
        ld hl,levels
        add a,l
        ld l,a
        ld a,(hl)
        pop hl
        ret
target  db 0
        ds (0-$) and 15
levels  ds 16

        include "common.asm"
colours equ $                           ; 512 bytes after the program

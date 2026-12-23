; CHUNKY - the 256-colour chunky bitmap: 1 byte = 1 pixel.
;
; Shows:  - display window and chunky mode
;         - a bitmap (512 x 256) bigger than the window (320 x 200), using the modulo
;         - free 2D scrolling, only by changing the start address
;         - page flipping, also only by changing the start address
;
; You should see: a colourful XOR pattern gliding smoothly in all directions, swapped for
; a pattern of round rings every 128 frames. No tearing, no jumps, no garbage at the edges.
;
; Effect ideas: this is the base of plasmas, zoomers, tunnels, and "big picture" scrollers.

        include "osca.inc"
        org $5000

; The assembler has 16-bit numbers: a VRAM page number = address bits 18:16 * 8 (+ bits 15:13)
pic1    equ 2*8                         ; first 8KB page of picture 1: VRAM $20000-$3FFFF
pic2    equ 4*8                        ; picture 2: VRAM $40000-$5FFFF
skip    equ (512-320)/2

        call osca_init
        call load_sine
        call build_squares
        ld a,%00000100                  ; video off (colour 0) while drawing
        ld (vreg_vidctrl),a
        ld bc,$5a8c                     ; 320 x 200
        call set_window
        call rainbow

        call draw_xor
        call draw_rings

; Bytes to skip at the end of each line: 512 - 320 = 192. The register counts WORDS.
        ld a,skip                       ; ("ld a,(...)" would read memory, hence the EQU)
        ld (bitplane_modulo),a
        call set_position
        call wait_vrt
        ld a,%10000000                  ; bitmap mode, chunky, location set A
        ld (vreg_vidctrl),a

main:   call next_frame
        jr nz,quit
        call set_position
        jr main

quit:   call osca_exit
        xor a
        ret

; Start address = picture + y * 512 + x. y * 512 is just y * 2 in the middle byte.
set_position:
        ld a,(frame)                    ; x = 96 + 95 * sin(t): 1-191
        ld hl,95
        call sine
        ld de,96
        add hl,de
        push hl
        ld a,(frame)                    ; y = 28 + 27 * sin(t * 2 + 64): 1-55
        add a,a
        add a,64
        ld hl,27
        call sine
        ld a,l
        add a,28
        add a,a                         ; y * 2 (max 110, so it can't reach bit 16)
        pop hl
        add a,h                         ; + bit 8 of x
        ld h,a
        ld a,(frame)                    ; bit 7 of the frame counter chooses the picture
        rlca
        and 1
        inc a
        add a,a                         ; bits 18:16 = 2 or 4
        ld (bitplane0a_loc+2),a
        ld (bitplane0a_loc),hl
        ret

; Picture 1: colour = (x / 2) XOR y
draw_xor:
        call vram_on
        ld a,pic1
        ld d,0                          ; y
dx_page:
        ld (vreg_vidpage),a             ; one 8KB page = 16 lines of 512
        push af
        ld hl,video_base
dx_line:
        ld c,0                          ; x / 2
dx_pix: ld a,c
        xor d
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        inc c
        jr nz,dx_pix
        inc d
        ld a,h
        cp video_base/256+$20
        jr nz,dx_line
        pop af
        inc a
        inc d
        dec d                           ; y = 256?
        jr nz,dx_page
        jp vram_off

; Picture 2: colour = squared distance from the centre / 64
draw_rings:
        call vram_on
        ld a,pic2
        call vs_start
        ld c,0                          ; y
dr_line:
        ld a,c
        sub 128
        jr nc,dr_1
        neg
dr_1:   srl a                           ; |y - 128| / 2: same scale as x / 2 below
        call square
        ld (dr_y2),de
        ld b,0                          ; x / 2
dr_pix: ld a,b
        sub 128
        jr nc,dr_2
        neg
dr_2:   call square
        push hl
        ld hl,(dr_y2)
        add hl,de
        add hl,hl
        add hl,hl                       ; * 4 / 256 = / 64
        ld a,h
        pop hl
        push af
        call vs_put
        pop af
        call vs_put
        inc b
        jr nz,dr_pix
        inc c
        jr nz,dr_line
        jp vram_off
dr_y2   dw 0

; square: A = 0-128 -> DE = A * A, from a table (keeps HL and BC)
square: push hl
        ld l,a
        ld h,0
        add hl,hl
        ld de,squares
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret

; (n + 1)^2 = n^2 + 2n + 1: no multiplication needed
build_squares:
        ld ix,squares
        ld hl,0                         ; n^2
        ld de,1                         ; 2n + 1
        ld b,129
bs_1:   ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        add hl,de
        inc de
        inc de
        djnz bs_1
        ret

        include "common.asm"
squares equ $                           ; 258 bytes after the program

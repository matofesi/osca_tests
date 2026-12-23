; test frames: 25,90
; FLOOD - filled polygons: only the outlines are drawn, the display hardware fills them.
;
; Flood mode (chunky): every pixel shown is the XOR of all bytes from the start of the
; line up to it. One byte $05 switches colour 5 on, the next $05 switches it off again.
;
; So each polygon edge needs EXACTLY ONE pixel per line. Three problems, three tricks:
;   1. The line draw gives a row of pixels per line for flat edges. But its offset table
;      can be changed: with dx = q * dy + r, the "steep" Bresenham steps become
;      1 line down + q pixels (or q + 1). One pixel per line at any slope.
;   2. Two edges must not hit the same pixel (the second overwrites the first). The
;      faces' edges get different x offsets, by their order from left to right:
;      outer left + 0, inner + 1 or + 2, outer right + 3.
;   3. Corners: an edge does not include its last line, the next edge starts there.
; An edge between two faces is drawn once, in colour left XOR right.
;
; Test:   on 24 pictures of the turning cube, all bytes of each line must XOR to 0 (nothing
;         spills over to the right border). The result is printed after the return to
;         FLOS; a RED border means failure.
;
; You should see: a solid cube tumbling smoothly, up to three faces, each with its own
; brightness. No horizontal streaks, no holes, no flicker.
;
; Effect ideas: the CPU sets up only 9 lines per frame, for any size of the object. The
; brightness is just the palette.

        include "osca.inc"
        include "blitmac.asm"
        org $5000

page_xor equ 2                          ; pages: VRAM $00000 and $20000
solid_mul equ 1

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,0
        ld (palette),hl
        call page_clear
        call solid_init

        ld b,24                         ; self test
st_1:   push bc
        call draw_cube
        call wait_blit
        call check_lines
        ld hl,(angle_x)                 ; far apart angles
        ld de,$0b17
        add hl,de
        ld (angle_x),hl
        pop bc
        djnz st_1
        ld hl,0
        ld (angle_x),hl
        ld hl,(errors)
        ld a,h
        or l
        jr z,passed
        ld hl,$0c00
        ld (palette),hl                 ; red border
passed:
        call draw_cube
        call wait_blit
        ld hl,0
        ld (bitplane0a_loc),hl
        call wait_vrt
        call show_page
        ld a,%11000000                  ; chunky + flood
        ld (vreg_vidctrl),a

main:   call draw_cube
        call wait_blit
        call next_frame
        jr nz,quit
        call show_page
        jr main

quit:   call osca_exit
        ld hl,msg_pass
        ld de,(errors)
        ld a,d
        or e
        push af
        jr z,q_1
        ld hl,msg_fail
q_1:    call kjt_print_string
        pop af
        ret z
        ld a,$80                        ; silent error code: only sets FLOS's ERR
        or a
        ret
msg_pass db "FLOOD: PASS",11,0
msg_fail db "FLOOD: FAIL",11,0

; Show the finished page, with the brightness of its faces (palette entries 1-6)
show_page:
        ld a,(page_blk+2)
        ld (bitplane0a_loc+2),a
        ld hl,shades
        ld de,palette+2
        ld bc,12
        ldir
        ret

;--------------------------------------------------------------------------------------
; check_lines: XOR of all bytes of a line = 0?
;--------------------------------------------------------------------------------------
check_lines:
        call vram_on
        ld a,(page_blk+2)
        add a,a
        add a,a
        add a,a
        ld (vreg_vidpage),a
        ld (vs_page),a
        ld hl,video_base
        ld c,200
cl_1:   ld de,320
        ld b,0
cl_2:   ld a,(hl)
        xor b
        ld b,a
        inc hl
        ld a,h
        cp video_base/256+$20
        jr nz,cl_3
        ld a,(vs_page)
        inc a
        call vs_start
cl_3:   dec de
        ld a,d
        or e
        jr nz,cl_2
        ld a,b
        or a
        jr z,cl_4
        push hl
        ld hl,(errors)
        inc hl
        ld (errors),hl
        pop hl
cl_4:   dec c
        jr nz,cl_1
        jp vram_off

errors  dw 0
        include "blit.asm"
        include "common.asm"
        include "page3d.asm"
        include "solid.asm"

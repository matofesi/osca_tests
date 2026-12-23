; BOBS - moving objects drawn by the blitter ("blitter objects"), in two classic ways.
; test frames: 40,140
;
; Shows:  1. 32 bobs of 32 x 32 over a picture: on the hidden page, copy the background
;            back over the old positions, then draw the bobs with zero-skip transparency
;         2. "unlimited bobs": 6 pages are shown in turn. Each frame ONE bob is added to
;            the next page and nothing is ever erased, yet hundreds of bobs seem to move
;         - the parts change every 256 frames
;
; You should see: 1. a snake of 32 golden balls over a dark tiled background, no trails,
; no flicker; 2. on black, a growing chain of balls, all flowing along the same path.
;
; Part 1 needs 64 blits of 1KB per frame: 40% of the frame's clocks. If a real machine is
; slower than that, the snake moves at half speed.

        include "osca.inc"
        include "blitmac.asm"
        org $5000

count   equ 32
bg_msb  equ 7                           ; background picture: VRAM $70000-$7F9FF
bob     equ $fa00                       ; the ball: VRAM $7FA00-$7FDFF, 32 bytes per line
zeros   equ $fe00                       ; 256 zeros: VRAM $7FE00

        call osca_init
        call load_sine
        ld a,%00000100                  ; video off while drawing
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        call draw_background
        call draw_ball
        ld hl,0
        ld (bitplane0a_loc),hl
        call start_part1
        call step
        call wait_blit
        call wait_vrt
        ld a,(page)
        ld (bitplane0a_loc+2),a
        ld a,%10000000
        ld (vreg_vidctrl),a             ; chunky bitmap

main:   call step                       ; draw on a page that is not shown
        call wait_blit
        call next_frame
        jr nz,quit
        ld a,(page)
        ld (bitplane0a_loc+2),a         ; show it
        jr main

quit:   call osca_exit
        xor a
        ret

; One frame. Bit 8 of the frame counter chooses the part.
step:   ld a,(frame+1)
        and 1
        ld b,a
        ld a,(part)
        cp b
        jr z,st_1
        ld a,b
        ld (part),a
        or a
        push af
        call z,start_part1
        pop af
        call nz,start_part2
st_1:   ld a,(part)
        or a
        jp nz,part2

;--------------------------------------------------------------------------------------
; Part 1: background restore. Each page has its own list of old positions.
;--------------------------------------------------------------------------------------
part1:  ld a,(page)
        xor 2
        ld (page),a
        ld (restore+2),a
        ld (draw+2),a
        ld ix,old_a
        or a
        jr z,p1_1
        ld ix,old_b
p1_1:   push ix
        ld b,count
p1_old: push bc
        ld l,(ix+0)
        ld h,(ix+1)
        inc ix
        inc ix
        ld (restore+3),hl               ; picture and page have the same layout: source
        ld (restore+5),hl               ; and destination differ only in the msb
        ld hl,restore
        call blit
        pop bc
        djnz p1_old
        pop ix

        ld c,0                          ; bob number
p1_new: push bc
        ld a,(frame)                    ; y angle = 2t + 9n, x angle = t + 5n
        add a,a
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,c
        add a,b
        ld e,a
        ld a,c
        add a,a
        add a,a
        add a,c
        ld b,a
        ld a,(frame)
        add a,b
        call bob_address
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        ld (draw+5),hl
        ld hl,draw
        call blit
        pop bc
        inc c
        ld a,c
        cp count
        jr nz,p1_new
        ret

start_part1:                            ; both pages = background, twice 128 x 250 bytes...
        xor a                           ; (64000 = 250 lines of 256 bytes)
        ld (whole+2),a
        ld hl,whole
        call blit
        ld a,2
        ld (whole+2),a
        ld hl,whole
        call blit
        ld hl,old_a                     ; nothing to restore: address 0 is harmless
        ld b,count*4
sp_1:   ld (hl),0
        inc hl
        djnz sp_1
        xor a
        ld (page),a
        ret

;--------------------------------------------------------------------------------------
; Part 2: unlimited bobs. Neighbours on ONE page are 6 steps apart; showing the 6 pages in
; turn moves each of them step by step to where its neighbour was, then it starts again.
;--------------------------------------------------------------------------------------
part2:  ld hl,(page_ptr)
        ld a,(hl)                       ; next page, in a circle
        inc hl
        cp 255
        jr nz,p2_1
        ld hl,pages
        ld a,(hl)
        inc hl
p2_1:   ld (page_ptr),hl
        ld (page),a
        ld (draw+2),a
        ld hl,(path_x)                  ; 8.8 bit angles, for slow smooth movement
        ld de,$00d0
        add hl,de
        ld (path_x),hl
        ld a,h
        ld hl,(path_y)
        ld de,$0170
        add hl,de
        ld (path_y),hl
        ld e,h
        call bob_address
        ld (draw+5),hl
        ld hl,draw
        jp blit

start_part2:                            ; clear the 6 pages
        ld hl,pages
        ld (page_ptr),hl
s2_1:   ld a,(hl)
        cp 255
        ret z
        inc hl
        push hl
        ld (clear+2),a
        ld hl,clear
        call blit
        pop hl
        jr s2_1

pages   db 0,2,3,4,5,6,255              ; bits 18:16. Not 1: that is FLOS's screen
page_ptr dw pages
path_x  dw 0
path_y  dw $4000

; A = x angle, E = y angle -> HL = address of the bob: (84 + 80 sin) * 320 + 144 + 140 sin
bob_address:
        ld hl,140
        call sine
        ld bc,144
        add hl,bc
        push hl
        ld a,e
        ld hl,80
        call sine
        ld a,l
        add a,84
        ld h,a
        ld l,0
        srl h
        rr l
        srl h
        rr l
        add a,h
        ld h,a
        pop de
        add hl,de
        ret

restore blk bg_msb,0,0,0,288,288,32,32,blit_up
draw    blk 7,bob,0,0,0,288,32,32,blit_up+blit_skip0
whole   blk bg_msb,0,0,0,0,0,250,256,blit_up
clear   blk 7,zeros,0,0,0-256,0,250,256,blit_up   ; the same 256 zeros for every line

;--------------------------------------------------------------------------------------
draw_background:                        ; tiles in the colours 64-127
        call vram_on
        ld a,bg_msb*8
        call vs_start
        ld c,0                          ; y
db_1:   ld de,0                         ; x
db_2:   ld a,e
        xor c
        and 15
        ld b,a
        ld a,e
        add a,c
        and $30
        or b
        or 64
        call vs_put
        inc de
        ld a,d
        cp 1
        jr nz,db_2
        ld a,e
        cp 320-256
        jr nz,db_2
        inc c
        ld a,c
        cp 200
        jr nz,db_1
        jp vram_off

draw_ball:                              ; radius 16, highlight at (11, 11)
        call vram_on
        ld a,7
        ld hl,bob
        call vram_ptr
        ld c,0
ba_1:   ld b,0
ba_2:   push hl
        ld a,16
        call dist2
        ld a,h
        or a                            ; 256 or more: outside
        ld a,0
        jr nz,ba_4
        ld a,11
        call dist2
        add hl,hl                       ; * 16 / 256
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        cp 32
        jr c,ba_3
        ld a,31
ba_3:   ld e,a
        ld a,63
        sub e                           ; 32-63
ba_4:   pop hl
        ld (hl),a
        inc hl
        inc b
        bit 5,b
        jr z,ba_2
        inc c
        bit 5,c
        jr z,ba_1
        ld b,0                          ; HL = $7FE00 now: the zeros
ba_5:   ld (hl),0
        inc hl
        djnz ba_5
        jp vram_off

set_colours:
        ld hl,0
        ld (palette),hl
        ld hl,palette+64
        ld c,0                          ; 32-63: gold: red i/2 + 4, green i/2, blue i - 16
sc_1:   ld a,c
        sub 16
        jr nc,sc_2
        xor a
sc_2:   ld b,a
        ld a,c
        srl a
        ld d,a
        rlca
        rlca
        rlca
        rlca
        or b
        ld (hl),a
        inc hl
        ld a,d
        add a,4
        cp 16
        jr c,sc_3
        ld a,15
sc_3:   ld (hl),a
        inc hl
        inc c
        bit 5,c
        jr z,sc_1
        ld c,0                          ; 64-127: dark blue to violet
sc_4:   ld a,c
        and 15
        srl a
        srl a
        add a,3
        ld (hl),a                       ; green 0, blue 3-6
        inc hl
        ld a,c
        rlca
        rlca
        rlca
        rlca
        and 3
        ld (hl),a                       ; red 0-3
        inc hl
        inc c
        bit 6,c
        jr z,sc_4
        ret

part    db 0
page    db 0

        include "dist2.asm"
        include "blit.asm"
        include "common.asm"
old_a   equ $                           ; 2 lists of addresses after the program
old_b   equ $+count*2

; SPRMUX - 400 sprites: 40 sprites used 10 times on each frame.
;
; Shows:  - multiplexing: when the raster beam has passed a row of sprites, the LineCop
;           writes new positions into their registers for the next row
;         - 160 register writes on one line: about half of the LineCop's time per line
;           (runs fine on the real hardware: OSCA on Tang)
;         - two LineCop programs, swapped with one write, so the CPU has a whole frame to
;           calculate the next positions
;
; You should see: 10 rows of 40 balls, neighbouring rows moving in opposite directions,
; the outer rows faster than the inner ones. No missing or cut balls: that would mean that
; a row was rewritten too early or too late.
;
; Effect ideas: star fields (a sprite with a single pixel), huge sprite texts, rain.

        include "osca.inc"
        org $5000

org_x   equ 127
org_y   equ 41
rows    equ 10
per_row equ 40
pitch   equ 20                          ; lines per row: 16 + 3 for the zigzag + 1 spare
row_len equ (2+per_row*4)*2             ; bytes of LineCop program per row
list_a  equ $8000                       ; FLOS bank 0 = system RAM $08000 and $09000
list_b  equ $9000

        call osca_init
        ld bc,$5a8c
        call set_window
        ld a,%00000100
        ld (vreg_vidctrl),a
        call make_balls
        ld hl,$0112
        ld (palette),hl
        ld hl,list_a
        call build_list
        ld hl,list_b
        call build_list
        call prepare
        call wait_vrt
        ld a,$80
        ld (linecop_addr2),a
        ld a,(hidden)
        ld (linecop_addr1),a
        ld a,1
        ld (linecop_addr0),a
        ld (vreg_sprctrl),a             ; sprites on

main:   call prepare
        call next_frame
        jr nz,quit
        ld a,(hidden)
        ld (linecop_addr1),a
        jr main

quit:   call osca_exit
        xor a
        ret
hidden  db list_a/256

;--------------------------------------------------------------------------------------
; Row r: wait for the line before it, select register $400, then 40 * 4 writes, each
; followed by "next register".
;--------------------------------------------------------------------------------------
build_list:
        ld c,0                          ; row
bl_1:   ld a,c                          ; row * 20
        add a,a
        add a,a
        ld b,a
        add a,a
        add a,a
        add a,b
        ld b,a
        add a,39
        ld e,a
        ld d,$c0
        call put
        ld de,$8000+sprite_registers
        call put
        ld a,b
        add a,org_y
        ld b,a                          ; B = y
        ld ixl,per_row
bl_2:   ld d,$40
        ld e,0                          ; x: filled in later
        call put
        ld e,$10
        call put
        ld a,ixl                        ; zigzag: every second ball 3 lines lower
        and 1
        ld e,a
        add a,a
        add a,e
        add a,b
        ld e,a
        call put
        ld a,c                          ; definition: colour by row
        and 3
        ld e,a
        call put
        dec ixl
        jr nz,bl_2
        inc c
        ld a,c
        cp rows
        jr nz,bl_1
        ld de,$c1ff
put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret

;--------------------------------------------------------------------------------------
; prepare: x positions for the hidden program. A row is a belt of 40 * 9 = 360 pixels;
; it starts 16 pixels left of the window, so balls enter and leave hidden.
;--------------------------------------------------------------------------------------
prepare:
        ld a,(hidden)
        xor list_a/256 xor list_b/256
        ld (hidden),a
        ld h,a
        ld l,4                          ; first x byte
        ld ix,belts
        ld a,rows
pr_1:   push af
        ld e,(ix+0)                     ; position 0-359 + speed
        ld d,(ix+1)
        push hl
        ld l,(ix+2)
        ld h,(ix+3)
        add hl,de
        bit 7,h
        ld de,360
        jr z,pr_2
        add hl,de
pr_2:   or a
        sbc hl,de
        jr nc,pr_3
        add hl,de
pr_3:   ld (ix+0),l
        ld (ix+1),h
        ld bc,org_x-16                  ; sprite coordinates: 111-470
        add hl,bc
        ex de,hl
        pop hl
        ld b,per_row
pr_4:   ld (hl),e
        inc hl
        inc hl
        ld a,d
        or $10
        ld (hl),a
        ld a,l                          ; next sprite: 6 bytes further
        add a,6
        ld l,a
        jr nc,pr_5
        inc h
pr_5:   ld a,e                          ; x + 9
        add a,9
        ld e,a
        jr nc,pr_6
        inc d
pr_6:   ld a,d                          ; >= 471 ($1D7)? back by 360
        or a
        jr z,pr_7
        ld a,e
        cp $d7
        jr c,pr_7
        sub 360-256
        ld e,a
        dec d
pr_7:   djnz pr_4
        inc hl                          ; over the next row's "wait" and "select"
        inc hl
        inc hl
        inc hl
        ld de,4
        add ix,de
        pop af
        dec a
        jr nz,pr_1
        ret

belts   dw 0,3, 40,0-3, 80,2, 120,0-2, 160,1    ; position, speed
        dw 200,0-1, 240,2, 280,0-2, 320,3, 10,0-3

        include "balls.asm"
        include "dist2.asm"
        include "common.asm"

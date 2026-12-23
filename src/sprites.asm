; SPRITES - hardware sprites: definitions, position, height, mirror, clipping, big objects.
;
; Shows:  - writing sprite definitions (sprite RAM is write-only, 1 byte = 1 pixel)
;         - the 4 register bytes of a sprite
;         - heights 16, 32, 48 and 64 from the same definition
;         - X mirror
;         - exact coordinates: window corner = (X_START * 16 - 1, Y_START * 8 + 1)
;         - a 64 x 64 object made of 4 tall sprites, clipped by the window edges
;
; You should see, on a blue grid of 16 x 16 cells:
;   - a white box in each corner of the window, touching both window edges exactly
;   - four two-tone columns, 1, 2, 3 and 4 blocks tall, each block another colour
;   - the same four again, mirrored: the bright part on the other side
;   - a shaded red ball flying around IN FRONT of all that, leaving the window at the edges
;
; For real hardware: the ball uses the highest sprite numbers. The emulator draws higher
; numbers on top, which nobody has checked. If the ball passes BEHIND the columns, the
; order is the other way round.

        include "osca.inc"
        org $5000

org_x   equ 8*16-1                      ; sprite coordinates of the window's top left pixel
org_y   equ 5*8+1                       ; (window $5A / $8C: X_START 8, Y_START 5)

        call osca_init
        call load_sine
        ld a,%00000100                  ; video off while drawing
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        call draw_grid
        call make_column
        call make_box
        call make_ball

        ld hl,0                         ; bitmap at VRAM $00000
        ld (bitplane0a_loc),hl
        xor a
        ld (bitplane0a_loc+2),a
        call place_fixed
        call place_ball
        call wait_vrt
        ld a,%10000000                  ; chunky bitmap
        ld (vreg_vidctrl),a
        ld a,%00000001                  ; sprites on, in front of the bitmap
        ld (vreg_sprctrl),a

main:   call next_frame
        jr nz,quit
        call place_ball                 ; right after the last line: no tearing
        jr main

quit:   call osca_exit
        xor a
        ret

;--------------------------------------------------------------------------------------
; Sprite registers, 4 bytes each at $400:
;   +0 X bits 7:0
;   +1 height in blocks (7:4), X mirror (3), definition bit 8 (2), Y bit 8 (1), X bit 8 (0)
;   +2 Y bits 7:0
;   +3 definition block bits 7:0 (a block is 256 bytes: 16 x 16)
;--------------------------------------------------------------------------------------
place_fixed:
        ld hl,fixed
        ld de,sprite_registers
        ld bc,fixed_end-fixed
        ldir
        ret

spr     macro x,y,blocks,mirror,def
        db (org_x+x) and 255
        db blocks*16+mirror*8+((org_x+x)/256)
        db org_y+y
        db def
        endm

fixed:  spr 0,0,1,0,4                   ; boxes in the corners
        spr 304,0,1,0,4
        spr 0,184,1,0,4
        spr 304,184,1,0,4
        spr 32,48,1,0,0                 ; heights
        spr 64,48,2,0,0
        spr 96,48,3,0,0
        spr 128,48,4,0,0
        spr 176,48,1,1,0                ; mirrored
        spr 208,48,2,1,0
        spr 240,48,3,1,0
        spr 272,48,4,1,0
fixed_end:

ball_regs equ sprite_registers+fixed_end-fixed

; The ball: 4 sprites of 16 x 64 next to each other, definitions 16, 20, 24, 28.
place_ball:
        ld a,(frame)                    ; x = 128 + 170 * sin(t): -42 to 298
        ld hl,170
        call sine
        ld de,org_x+128                 ; never below 0, so 9 bits are enough
        add hl,de
        push hl
        ld a,(frame)                    ; y = 68 + 100 * sin(t * 2 + 40): -32 to 168
        add a,a
        add a,40
        ld hl,100
        call sine
        ld a,l
        add a,org_y+68                  ; 9-209: Y bit 8 is always 0
        ld c,a
        pop hl
        ld ix,ball_regs
        ld de,16
        ld b,4
        ld a,16
pb_1:   ld (ix+3),a
        ld (ix+0),l
        push af
        ld a,h
        and 1
        or 4*16                         ; 4 blocks = 64 lines
        ld (ix+1),a
        pop af
        ld (ix+2),c
        add hl,de                       ; 16 pixels to the right
        inc ix
        inc ix
        inc ix
        inc ix
        add a,4                         ; next column of the ball
        djnz pb_1
        ret

;--------------------------------------------------------------------------------------
; Definitions
;--------------------------------------------------------------------------------------
; Blocks 0-3: a 16 x 64 column. Each block has its own colour pair, split by a diagonal,
; so height, block order and mirroring are all visible.
make_column:
        xor a
        call sprram_on
        ld hl,sprite_base
        ld c,0                          ; line 0-63
mc_line:
        ld b,0                          ; x
mc_pix: ld a,c
        and 15
        cp b
        ld e,8                          ; colours 8-11: bright (x <= line in block)
        jr nc,mc_1
        ld e,12                         ; colours 12-15: dark
mc_1:   ld a,c
        rrca
        rrca
        rrca
        rrca
        and 3                           ; block number
        add a,e
        ld (hl),a
        inc hl
        inc b
        bit 4,b
        jr z,mc_pix
        inc c
        bit 6,c
        jr z,mc_line
        jp sprram_off

; Block 4: a hollow box, colour 7, transparent (0) inside
make_box:
        xor a
        call sprram_on
        ld hl,sprite_base+4*256
        ld c,0
mb_line:
        ld b,0
mb_pix: ld e,7
        ld a,b
        or a
        jr z,mb_put
        cp 15
        jr z,mb_put
        ld a,c
        or a
        jr z,mb_put
        cp 15
        jr z,mb_put
        ld e,0
mb_put: ld (hl),e
        inc hl
        inc b
        bit 4,b
        jr z,mb_pix
        inc c
        bit 4,c
        jr z,mb_line
        jp sprram_off

; Blocks 16-31 (sprite RAM page 1): the ball, column by column, each 16 x 64.
; Inside if dx^2 + dy^2 < 1024; colour from the squared distance to a highlight.
make_ball:
        ld a,1
        call sprram_on
        ld hl,sprite_base
        ld b,0                          ; first x of the column
ba_col: ld c,0                          ; y
ba_line:
        push bc
        ld a,16
ba_pix: push af
        push hl
        ld a,32                         ; (x - 32)^2 + (y - 32)^2
        call dist2
        ld a,h
        cp 1024/256
        ld a,0                          ; outside: transparent
        jr nc,ba_put
        ld a,22                         ; highlight at (22, 22)
        call dist2                      ; at most about 47^2 = 2200
        add hl,hl
        add hl,hl                       ; H = distance^2 / 64
        ld a,h
        cp 32
        jr c,ba_1
        ld a,31
ba_1:   ld e,a
        ld a,63
        sub e                           ; colours 32 (dark) to 63 (bright)
ba_put: pop hl
        ld (hl),a
        inc hl
        inc b
        pop af
        dec a
        jr nz,ba_pix
        pop bc
        inc c
        bit 6,c
        jr z,ba_line
        ld a,b
        add a,16
        ld b,a
        cp 64
        jr nz,ba_col
        jp sprram_off

;--------------------------------------------------------------------------------------
; Background: lines (colour 2) every 16 pixels on colour 1
;--------------------------------------------------------------------------------------
draw_grid:
        call vram_on
        xor a
        call vs_start
        ld c,0                          ; y
dg_line:
        ld de,320                       ; pixels left; x and -x have the same low 4 bits = 0
dg_pix: ld a,e
        and 15
        jr z,dg_on
        ld a,c
        and 15
        jr z,dg_on
        ld a,1
        jr dg_put
dg_on:  ld a,2
dg_put: call vs_put
        dec de
        ld a,d
        or e
        jr nz,dg_pix
        inc c
        ld a,c
        cp 200
        jr nz,dg_line
        jp vram_off

set_colours:
        ld hl,colours
        ld de,palette
        ld bc,32
        ldir
        ld hl,palette+32*2              ; 32-63: dark red ... red ... white
        ld c,0
sc_1:   ld a,c
        sub 16
        jr nc,sc_2
        xor a                           ; green = blue = max(0, i - 16)
sc_2:   ld b,a
        rlca
        rlca
        rlca
        rlca
        or b
        ld (hl),a
        inc hl
        ld a,c
        srl a
        add a,4                         ; red = min(15, i / 2 + 4)
        cp 16
        jr c,sc_3
        ld a,15
sc_3:   ld (hl),a
        inc hl
        inc c
        bit 5,c
        jr z,sc_1
        ret

colours dw $0333,$0014,$0137,0,0,0,0,$0fff      ; border, cell, grid line, ..., 7 = box
        dw $0fd0,$00f4,$00df,$0f6f              ; column blocks, bright half
        dw $0640,$0062,$0046,$0616              ; dark half

        include "dist2.asm"
        include "common.asm"

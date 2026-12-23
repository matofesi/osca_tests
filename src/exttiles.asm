; EXTTILES - extended tile mode: 8 x 8 tiles, 2-byte tile numbers, mirror and flip.
; test frames: 20,60
;
; Shows:  - 1000 different 8 x 8 tiles: the "tilemap" is a complete 320 x 200 picture
;         - tile numbers above 255: low bytes and high bytes are in two separate tables
;         - bit 6 of the high byte mirrors a tile left-right, bit 7 flips it upside down
;         - both map buffers of playfield A, switched every frame
;
; You should see: a picture with coloured spheres. Every 2.5 seconds a wave runs over it
; from the top left: behind its front, the tiles are mirrored, turned and flipped before
; they fall back into place. At rest the picture must be perfect: any wrong tile number,
; mirror or flip bit would show.
;
; Effect ideas: nothing in the bitmap moves, 1000 bytes per frame change everything:
; dissolves, lenses, twisting pictures, all in steps of 8 pixels.

        include "osca.inc"
        org $5000

map_page equ 7*8                        ; VRAM $70000
; 64 bytes per row. Buffer 0: low bytes $0000, high $0800; buffer 1: low $1000, high $1800

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        call make_tiles

        call vram_on                    ; low bytes: tile = row * 40 + column, never change
        ld a,map_page
        ld (vreg_vidpage),a
        ld hl,video_base
        call low_map
        ld hl,video_base+$1000
        call low_map
        call vram_off

        ld a,%00100000
        ld (buffer),a
        call draw_map
        call wait_vrt
        ld a,%00000001                  ; extended tiles
        ld (vreg_ext_vidctrl),a
        call show

main:   call draw_map
        call next_frame
        jr nz,quit
        call show
        jr main

quit:   call osca_exit
        xor a
        ret

show:   ld a,(buffer)
        or %00001001                    ; bit 3: 8 x 8 tiles, bit 0: tilemap mode
        ld (vreg_vidctrl),a
        ret
buffer  db 0

low_map:                                ; HL -> table
        ld de,0
        ld c,25
lm_1:   ld b,40
lm_2:   ld (hl),e
        inc hl
        inc de
        djnz lm_2
        push de
        ld de,64-40
        add hl,de
        pop de
        dec c
        jr nz,lm_1
        ret

;--------------------------------------------------------------------------------------
; High bytes: bits 9:8 of the tile number + the wave.
; phase = (2t - 2 * (row + column)) AND 255: the last 32 steps turn the tile, else rest.
;--------------------------------------------------------------------------------------
draw_map:
        call vram_on
        ld a,map_page
        ld (vreg_vidpage),a
        ld a,(buffer)
        xor %00100000
        ld (buffer),a
        ld hl,video_base+$800
        jr z,dm_1
        ld hl,video_base+$1800
dm_1:   ld de,0                         ; tile number
        ld a,(frame)
        add a,a
        ld c,a                          ; phase of the row's first tile
        ld b,25
dm_row: push bc
        ld b,40
dm_tile:
        ld a,c
        cp 256-32
        ld a,0
        jr c,dm_2
        ld a,c                          ; steps of 8: none, mirror, both, flip
        rrca
        rrca
        rrca
        and 3
        push hl
        ld hl,turns
        add a,l
        ld l,a
        jr nc,dm_3
        inc h
dm_3:   ld a,(hl)
        pop hl
dm_2:   or d
        ld (hl),a
        inc hl
        inc de
        dec c
        dec c
        djnz dm_tile
        push de
        ld de,64-40
        add hl,de
        pop de
        pop bc
        dec c
        dec c
        djnz dm_row
        jp vram_off
turns   db %01000000,%11000000,%10000000,%11000000

;--------------------------------------------------------------------------------------
; The picture, tile by tile: 6 spheres of radius 48 in 3 x 2 fields of 107 x 100 pixels,
; on a checked background. Colour = 16 * sphere + shade.
;--------------------------------------------------------------------------------------
make_tiles:
        call vram_on
        xor a
        call vs_start
        ld c,0                          ; y
pt_row: ld de,0                         ; x
pt_tile:
        push bc
        ld b,8
pt_1:   push bc
        push de
        ld b,8
pt_2:   push bc
        push hl
        push de
        call pixel
        pop de
        pop hl
        call vs_put
        pop bc
        inc de
        djnz pt_2
        pop de
        pop bc
        inc c
        djnz pt_1
        pop bc
        ld a,e
        add a,8
        ld e,a
        jr nc,pt_3
        inc d
pt_3:   ld a,d                          ; until x = 320
        or a
        jr z,pt_tile
        ld a,e
        cp 320-256
        jr nz,pt_tile
        ld a,c
        add a,8
        ld c,a
        cp 200
        jr nz,pt_row
        jp vram_off

pixel:                                  ; DE = x, C = y -> A = colour
        ld a,e                          ; background: 1 or 2
        xor c
        and 16
        ld a,1
        jr z,px_1
        inc a
px_1:   ld (px_back),a
        ld b,16                         ; first colour of the sphere
        ld hl,107
px_2:   push hl                         ; field column: x / 107
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        pop hl
        jr c,px_3
        ld a,b
        add a,16
        ld b,a
        jr px_2
px_3:   ex de,hl
        add hl,de                       ; HL = x in the field
        ld a,l
        sub 53
        ld e,a                          ; E = dx: -53 to 53
        ld a,c
        cp 100
        jr c,px_4
        sub 100
        ld c,a
        ld a,b
        add a,48
        ld b,a
        ld a,c
px_4:   sub 50
        ld c,a                          ; C = dy
        ld a,b
        ld (px_colour),a
        ld b,e
        xor a
        call dist2
        ld de,48*48
        or a
        sbc hl,de
        ld a,(px_back)
        ret nc
        ld a,b                          ; highlight at (-16, -16); distances up to 64
        add a,16
        call half
        ld b,a
        ld a,c
        add a,16
        call half
        ld c,a
        xor a
        call dist2                      ; quarter of the squared distance, up to 1024
        add hl,hl
        add hl,hl                       ; / 64: 0-16
        ld a,h
        cp 15
        jr c,px_5
        ld a,15
px_5:   ld b,a
        ld a,(px_colour)
        add a,15
        sub b                           ; bright = high number
        ret
half:   sra a
        ret
px_back   db 0
px_colour db 0

set_colours:                            ; 16 shades of 6 colours
        ld hl,$000
        ld (palette),hl
        ld hl,$112
        ld (palette+2),hl
        ld hl,$224
        ld (palette+4),hl
        ld hl,palette+32
        ld ix,tints
        ld b,6
cs_1:   push bc
        ld c,0                          ; shade s
cs_2:   ld a,(ix+0)                     ; green, blue
        call level
        rlca
        rlca
        rlca
        rlca
        ld d,a
        ld a,(ix+1)
        call level
        or d
        ld (hl),a
        inc hl
        ld a,(ix+2)                     ; red
        call level
        ld (hl),a
        inc hl
        inc c
        bit 4,c
        jr z,cs_2
        ld de,3
        add ix,de
        pop bc
        djnz cs_1
        ret
level:                                  ; full: s, dark: max(0, 2s - 15) = white highlight
        or a
        ld a,c
        ret nz
        add a,a
        sub 15
        ret nc
        xor a
        ret
tints   db 0,0,1, 1,0,1, 1,0,0          ; green, blue, red: red, yellow, green
        db 1,1,0, 0,1,0, 0,1,1          ; cyan, blue, magenta

        include "dist2.asm"
        include "common.asm"

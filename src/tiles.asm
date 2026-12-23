; TILES - legacy tilemap mode: the screen is a small table of tile numbers.
;
; Shows:  - tile definitions (16 x 16, 1 byte = 1 pixel) and the map (1 byte per tile)
;         - endless scrolling in all directions: fine scroll registers for 0-15 pixels,
;           the map for whole tiles
;         - two map buffers: build the hidden one, switch to it in the last line of the frame
;         - palette animation: the water moves without changing any tile
;
; You should see: a flight over a landscape of lakes, beaches, meadows, woods and rocks.
; Smooth, without jumps when the map is rebuilt every 16 pixels, and no garbage at the
; edges. (Jumping up and down by up to 16 lines = the Y scroll register works the other way
; round on your hardware. Please run PRBTILE.)
;
; The whole 1024 x 1024 picture is 4KB of map and 10 tiles. As a bitmap: 1MB.

        include "osca.inc"
        org $5000

world   equ $8000                       ; 4KB of system RAM (FLOS bank 0)
first   equ 8                           ; tiles 0-7 would be the maps themselves

        call osca_init
        call load_sine
        ld a,%00000100                  ; video off
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        call make_tiles
        call make_world

        ld a,%00100000                  ; buffer 1 "shown": prepare draws in buffer 0
        ld (buffer),a
        call prepare
        call wait_vrt
        call show

main:   call prepare
        call next_frame
        jr nz,quit
        call show
        jr main

quit:   call osca_exit
        xor a
        ret

; The next position goes to the map that is not on the screen
prepare:
        ld a,(frame)                    ; x = 2t (mod 1024)
        ld l,a
        ld a,(frame+1)
        ld h,a
        add hl,hl
        ld (tv_x),hl
        ld a,(frame)                    ; y = 500 + 300 * sin(t)
        ld hl,300
        call sine
        ld de,500
        add hl,de
        ld (tv_y),hl
        call vram_on
        xor a
        ld (vreg_vidpage),a             ; the maps: VRAM $00000 and $00200
        ld a,(buffer)
        xor %00100000                   ; bit 5 of vreg_vidctrl: map buffer of playfield A
        ld (buffer),a
        ld de,video_base
        jr z,pr_1
        ld de,video_base+$200
pr_1:   ld a,world/256
        call tile_view
        jp vram_off

show:   ld a,(tv_fine_x)
        ld (vreg_xhws),a
        ld a,(tv_fine_y)
        ld (vreg_yhws_bplcount),a       ; bit 7 = 0: playfield A
        ld a,(buffer)
        or %00000011                    ; tilemap mode, wide left border, tile set A
        ld (vreg_vidctrl),a
        ld a,(frame)                    ; water: rotate 4 colours, a step every 8 frames
        rrca
        rrca
        rrca
        ld c,a
        ld hl,palette+32
        ld b,4
sh_1:   ld a,c
        inc c
        and 3
        add a,a
        ld e,a
        ld d,0
        push hl
        ld hl,water
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        djnz sh_1
        ret
buffer  db 0
water   dw $25b,$26c,$38d,$26c

;--------------------------------------------------------------------------------------
; World: height = 40 sin(4c) + 40 sin(4r) + 38 sin(8c + 4r + 50), cut into 5 kinds of
; ground. All sines fit 1, 2, ... times into 64 tiles, so the borders match.
;--------------------------------------------------------------------------------------
make_world:
        ld hl,$abcd
        ld (seed),hl
        ld ix,world
        ld c,0                          ; row
mw_row: ld b,0                          ; column
mw_col: ld a,b
        add a,a
        add a,a
        ld d,a                          ; D = 4c
        ld hl,40
        call sine
        push hl
        ld a,c
        add a,a
        add a,a
        ld e,a                          ; E = 4r
        ld hl,40
        call sine
        push hl
        ld a,d
        add a,a
        add a,e
        add a,50
        ld hl,38
        call sine
        pop de
        add hl,de
        pop de
        add hl,de
        ld a,l
        add a,120                       ; 2-238
        ld d,first                      ; ground = height / 48, 2 tiles each
mw_1:   sub 48
        jr c,mw_2
        inc d
        inc d
        jr mw_1
mw_2:   call random                     ; one of the two variants
        ld a,(seed)
        and 1
        add a,d
        ld (ix+0),a
        inc ix
        inc b
        bit 6,b
        jr z,mw_col
        inc c
        bit 6,c
        jr z,mw_row
        ret

;--------------------------------------------------------------------------------------
; Tiles 8-17: kind k = 0-4 in 2 variants. Colours 16 + 8k ...
;--------------------------------------------------------------------------------------
make_tiles:
        ld hl,$1234
        ld (seed),hl
        call vram_on
        xor a
        ld (vreg_vidpage),a
        ld hl,video_base+first*256
        ld c,0                          ; tile
mt_tile:
        ld d,0                          ; y
mt_1:   ld e,0                          ; x
mt_2:   push de
        push hl
        call mt_pixel
        pop hl
        pop de
        ld (hl),a
        inc hl
        inc e
        bit 4,e
        jr z,mt_2
        inc d
        bit 4,d
        jr z,mt_1
        inc c
        ld a,c
        cp 10
        jr nz,mt_tile
        jp vram_off

mt_pixel:                               ; C = tile, D = y, E = x -> A = colour (keeps C)
        ld a,c
        srl a
        jr z,mt_water
        cp 3
        jr z,mt_wood
mt_ground:                              ; random speckles
        add a,a
        add a,a
        add a,a
        add a,16
        push af
        call random
        pop af
        ld b,a
        ld a,(seed+1)
        and 3
        add a,b
        ret
mt_water:                               ; waves: (x + zigzag of y) / 4
        ld a,d
        and 7
        cp 4
        jr c,mt_3
        xor 7
mt_3:   add a,e
        add a,d                         ; both variants join: the pattern repeats after 16
        srl a
        srl a
        and 3
        add a,16
        ret
mt_wood:                                ; a round tree on grass
        push bc
        ld b,e
        ld c,d
        ld a,8
        call dist2
        ld a,l
        pop bc
        cp 50
        ld a,2                          ; outside: grass
        jr nc,mt_ground
        push bc
        ld a,l                          ; shade by distance: 0-3
        rrca
        rrca
        rrca
        rrca
        and 3
        add a,16+3*8
        pop bc
        ret

; random: 16-bit xorshift in (seed)
random: push hl
        ld hl,(seed)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (seed),hl
        pop hl
        ret
seed    dw 0

set_colours:
        ld hl,0
        ld (palette),hl
        ld hl,ground
        ld de,palette+32
        ld bc,ground_end-ground
        ldir
        ret
ground  dw $25b,$26c,$38d,$26c,0,0,0,0  ; water (animated)
        dw $dc8,$ed9,$db7,$ec8,0,0,0,0  ; sand
        dw $4a3,$5b4,$493,$4a4,0,0,0,0  ; grass
        dw $382,$271,$161,$050,0,0,0,0  ; tree
        dw $777,$888,$666,$999          ; rock
ground_end:

        include "tile.asm"
        include "dist2.asm"
        include "common.asm"

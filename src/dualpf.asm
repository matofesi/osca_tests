; DUALPF - dual playfield: two tilemaps on top of each other, colour 0 is transparent.
; test frames: 40,a0
;
; Shows:  - two layers with their own maps, tile sets, fine scroll and speed = parallax
;         - the priority switch (vreg_ext_vidctrl bit 1): which layer is in front
;         - a third "layer" for free: colour 0 changed by the LineCop
;
; You should see: blue diamonds and orange rings moving at different speeds over a
; gradient. The rings are in front; every 128 frames the order changes. Both layers are
; smooth and have clean edges.
;
; This is the mode that needs the most video memory bandwidth. Tile set B is FLOS's screen
; memory, so the program ends with a restart of FLOS.

        include "osca.inc"
        include "copmac.asm"
        org $5000

world_a equ $8000                       ; 4KB each (FLOS bank 0)
world_b equ $9000

        call osca_init
        call load_sine
        ld a,%00000100                  ; video off
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        ld iy,diamond                   ; playfield A: tile set A at $00000, tiles 8-23
        xor a
        ld hl,8*256
        call make_tiles
        ld iy,ring                      ; playfield B: tile set B at $10000, tiles 0-15
        ld a,1
        ld hl,0
        call make_tiles
        ld hl,world_a
        ld b,8
        call make_world
        ld hl,world_b
        ld b,0
        call make_world
        call make_gradient

        ld a,%01100000                  ; "buffers 1 are shown"
        ld (buffers),a
        call prepare
        call wait_vrt
        call show
        ld a,$80
        ld (linecop_addr2),a
        ld a,list/256
        ld (linecop_addr1),a
        ld a,1+(list and 255)
        ld (linecop_addr0),a

main:   call prepare
        call next_frame
        jr nz,quit
        call show
        jr main

quit:   jp osca_reset

prepare:
        call vram_on
        xor a
        ld (vreg_vidpage),a
        ld a,(buffers)                  ; bit 5: map buffer of A, bit 6: of B
        xor %01100000
        ld (buffers),a
        rrca                            ; bit 5 * $200: high byte + 2
        rrca
        rrca
        rrca
        and 2
        add a,video_base/256
        ld d,a
        ld e,0
        push de
        ld a,(frame)                    ; A: slow
        ld l,a
        ld a,(frame+1)
        ld h,a
        ld (tv_x),hl
        ld a,(frame)
        ld hl,60
        call sine
        ld bc,200
        add hl,bc
        ld (tv_y),hl
        ld a,world_a/256
        call tile_view
        ld hl,(tv_fine_x)               ; L = x, H = y
        ld (fine_a),hl

        ld hl,(tv_x)                    ; B: 3 times as fast
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld (tv_x),hl
        ld a,(frame)
        add a,64
        ld hl,150
        call sine
        ld bc,300
        add hl,bc
        ld (tv_y),hl
        pop de
        ld a,d                          ; maps of B: $400 further
        add a,4
        ld d,a
        ld a,world_b/256
        call tile_view
        ld hl,(tv_fine_x)
        ld (fine_b),hl
        jp vram_off

show:   ld a,(fine_b)                   ; X scroll: B in bits 7:4, A in bits 3:0
        rlca
        rlca
        rlca
        rlca
        ld b,a
        ld a,(fine_a)
        or b
        ld (vreg_xhws),a
        ld a,(fine_a+1)                 ; Y scroll: bit 7 selects the playfield
        ld (vreg_yhws_bplcount),a
        ld a,(fine_b+1)
        or $80
        ld (vreg_yhws_bplcount),a
        ld a,(frame)                    ; priority: bit 1 = 1: B behind A
        rlca
        rlca
        and %00000010
        ld (vreg_ext_vidctrl),a
        ld a,(buffers)
        or %10010011                    ; dual playfield, B uses tile set B, wide left
        ld (vreg_vidctrl),a             ; border, tilemap mode
        ret

buffers db 0
fine_a  dw 0
fine_b  dw 0

;--------------------------------------------------------------------------------------
; A 64 x 64 picture cut into 4 x 4 tiles. IY = routine: B = x, C = y (0-63) -> A = colour
;--------------------------------------------------------------------------------------
make_tiles:                             ; A:HL = VRAM address
        push af
        call vram_on
        pop af
        call vram_ptr
        ld c,0                          ; y of the tile
mt_1:   ld b,0                          ; x of the tile
mt_2:   push bc
        ld d,16
mt_3:   ld e,16
mt_4:   push de
        push bc
        push hl
        call call_iy
        pop hl
        pop bc
        pop de
        ld (hl),a
        inc hl
        inc b
        dec e
        jr nz,mt_4
        ld a,b
        sub 16
        ld b,a
        inc c
        dec d
        jr nz,mt_3
        pop bc
        ld a,b
        add a,16
        ld b,a
        cp 64
        jr nz,mt_2
        ld a,c
        add a,16
        ld c,a
        cp 64
        jr nz,mt_1
        jp vram_off
call_iy:
        jp (iy)

diamond:                                ; |x - 32| + |y - 32| < 28: colours 16-29
        ld a,b
        sub 32
        jr nc,di_1
        neg
di_1:   ld d,a
        ld a,c
        sub 32
        jr nc,di_2
        neg
di_2:   add a,d
        cp 28
        jr nc,transp
        srl a
        add a,16
        ret
transp: xor a
        ret

ring:                                   ; distance^2 from 256 to 767: colours 32-47
        ld a,32
        call dist2
        ld a,h
        dec a
        cp 2
        jr nc,transp
        add hl,hl                       ; (d^2 - 256) / 32
        add hl,hl
        add hl,hl
        ld a,h
        sub 8
        add a,32
        ret

make_world:                             ; repeats the 4 x 4 tiles. HL = world, B = first tile
        ld c,0                          ; row
wo_1:   ld e,0                          ; column
wo_2:   ld a,c
        and 3
        add a,a
        add a,a
        ld d,a
        ld a,e
        and 3
        add a,d
        add a,b
        ld (hl),a
        inc hl
        inc e
        bit 6,e
        jr z,wo_2
        inc c
        bit 6,c
        jr z,wo_1
        ret

set_colours:
        ld hl,0
        ld (palette),hl
        ld hl,palette+32
        ld b,14                         ; 16-29: white to blue
        ld de,$eef
co_1:   ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        push hl
        ld hl,-$110
        add hl,de
        ex de,hl
        pop hl
        djnz co_1
        ld hl,palette+64
        ld de,rings
        ex de,hl
        ld bc,32
        ldir
        ret
rings   dw $410,$620,$830,$a40,$c60,$e80,$fa2,$fc6      ; from the inner to the outer edge
        dw $fd9,$fc6,$fa2,$e80,$c60,$a40,$830,$620

;--------------------------------------------------------------------------------------
; Gradient: colour 0 changes every 8 lines
;--------------------------------------------------------------------------------------
make_gradient:
        ld hl,list
        ld bc,grad
        ld de,42                        ; colours show 2 lines earlier: line 40
gr_1:   ld (hl),e                       ; wait
        inc hl
        ld (hl),$c0
        inc hl
        ld (hl),0                       ; select colour 0
        inc hl
        ld (hl),$80
        inc hl
        ld a,(bc)
        inc bc
        ld (hl),a                       ; low byte, next register
        inc hl
        ld (hl),$40
        inc hl
        ld a,(bc)
        inc bc
        ld (hl),a                       ; high byte
        inc hl
        ld (hl),0
        inc hl
        ld a,e
        add a,8
        ld e,a
        cp 42+26*8
        jr nz,gr_1
        ld (hl),$ff
        inc hl
        ld (hl),$c1
        ret
grad    dw $001,$002,$003,$103,$104,$204,$205,$305,$306,$406,$407,$507,$508
        dw $608,$618,$718,$728,$828,$838,$938,$948,$a48,$a58,$b58,$b68,$000

        include "tile.asm"
        include "dist2.asm"
        include "common.asm"
        if $ and 1
        db 0
        endif
list    ds 26*8+2

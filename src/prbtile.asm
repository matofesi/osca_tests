; PRBTILE - hardware probe: two open questions about tilemaps.
; test frames: 8
;
; The emulator had to guess here, because the manual is unclear. Run this on a real OSCA,
; take a photo, and compare it with ref/prbtile_run.png.
;
; 1. TOP BAND: which way does the Y scroll register move a playfield? It is set to 4, and
;    each tile has a white line at its top. There are green and red markers:
;      GREEN pieces are part of the white lines: picture moves up (as in the emulator)
;      RED pieces are part of the white lines:   picture moves down
;
; 2. FIVE BANDS BELOW: where are the maps of extended 16 x 16 tiles? Each of the 4 low byte
;    tables ($70000 + n * $200) and the 4 high byte tables ($70800 + n * $200) contains only
;    its own number n. The tiles show both numbers: yellow = low table, blue = high table.
;                                              in the emulator
;      band 1: playfield A, buffer 0               0 0
;      band 2: playfield A, buffer 1               1 1
;      band 3: playfield B, buffer 0               2 2
;      band 4: playfield B, buffer 1               3 3
;      band 5: A, buffer 0 + definition swap       0 4   (tile 0 -> tile 1024)
;
; The tiles need all VRAM up to $40400: ends with a restart of FLOS.

        include "osca.inc"
        include "copmac.asm"
        org $5000

y0      equ 40
org_x   equ 127                         ; sprite position of the window's top left pixel
org_y   equ 41

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,colours
        ld de,palette
        ld bc,14
        ldir
        call make_tiles
        call make_maps
        call make_markers
        call wait_vrt
        ld a,%00000001                  ; extended tiles; bit 3 of vidctrl = 0: 16 x 16
        ld (vreg_ext_vidctrl),a
        ld (vreg_sprctrl),a             ; sprites on
        ld a,$80
        ld (linecop_addr2),a
        ld a,list/256
        ld (linecop_addr1),a
        ld a,1+(list and 255)
        ld (linecop_addr0),a

main:   call next_frame
        jr z,main
        jp osca_reset

        if $ and 1
        db 0
        endif
list:
        cwait 20
        csel vreg_vidctrl
        cput %00000001                  ; Y scroll test: A, buffer 0
        csel vreg_yhws_bplcount
        cput 4
        cwait y0+40
        csel vreg_vidctrl
        cput %00000100                  ; 8 black lines
        cwait y0+44
        csel vreg_yhws_bplcount
        cput 0
        csel vreg_vidctrl
        cwait y0+48
        cput %00000001                  ; A, buffer 0
        cwait y0+80
        cput %00100001                  ; A, buffer 1
        cwait y0+112
        cput %10000001                  ; dual playfield: B (in front) buffer 0
        cwait y0+144
        cput %11000001                  ; B, buffer 1
        cwait y0+176
        cput %00010001                  ; A, buffer 0, definition swap
        cwait $1ff

colours dw $222,$335,$fe0,$5cf,$fff,$0f0,$f00

; Tile number = high * 256 + low, 256 bytes each: tile (h, l) is at VRAM h * $10000 + l * 256
make_tiles:
        call vram_on
        ld c,0                          ; h = 0-4
mt_h:   ld b,0                          ; l = 0-3
mt_l:   push bc
        ld h,b
        ld l,0
        ld a,c
        call vram_ptr
        push hl
        ld b,0
mt_1:   ld a,l                          ; background, first line white
        cp 16                           ; (tiles start at $xx00)
        ld (hl),4
        jr c,mt_2
        ld (hl),1
mt_2:   inc hl
        djnz mt_1
        pop hl
        pop bc
        push bc
        push hl
        ld de,5*16+2                    ; low number at x 2, y 5
        add hl,de
        ld a,b
        ld e,2
        call digit
        pop hl
        pop bc
        push bc
        ld de,5*16+9                    ; high number at x 9
        add hl,de
        ld a,c
        ld e,3
        call digit
        pop bc
        inc b
        ld a,b
        cp 4
        jr nz,mt_l
        inc c
        ld a,c
        cp 5
        jr nz,mt_h
        jp vram_off

digit:                                  ; A = 0-4, HL -> pixel, E = colour
        ld c,a
        add a,a
        add a,a
        add a,a
        sub c                           ; * 7
        push hl
        ld hl,font
        ld c,a
        ld b,0
        add hl,bc
        push hl
        pop ix
        pop hl
        ld b,7
dg_1:   push bc
        ld a,(ix+0)
        inc ix
        ld b,5
dg_2:   rlca
        jr nc,dg_3
        ld (hl),e
dg_3:   inc hl
        djnz dg_2
        ld bc,16-5
        add hl,bc
        pop bc
        djnz dg_1
        ret
font    db $70,$88,$98,$a8,$c8,$88,$70
        db $20,$60,$20,$20,$20,$20,$70
        db $70,$88,$08,$10,$20,$40,$f8
        db $f8,$10,$20,$10,$08,$88,$70
        db $10,$30,$50,$90,$f8,$10,$10

make_maps:                              ; 8 tables of 512 bytes from VRAM $70000
        call vram_on
        ld a,7*8
        call vs_start
        ld c,0
mm_1:   ld de,512
mm_2:   ld a,c
        and 3
        call vs_put
        dec de
        ld a,d
        or e
        jr nz,mm_2
        inc c
        bit 3,c
        jr z,mm_1
        jp vram_off

; Marker: a sprite with only its first line visible. Block 0 green, block 1 red.
make_markers:
        xor a
        call sprram_on
        ld hl,sprite_base
        ld bc,2*256
        ld e,5
mk_1:   ld a,l
        cp 16
        ld (hl),0
        jr nc,mk_2
        ld (hl),e
mk_2:   inc hl
        dec c
        jr nz,mk_1
        inc e
        djnz mk_1
        call sprram_off
        ld hl,markers
        ld de,sprite_registers
        ld bc,20
        ldir
        ret

mark    macro x,line,def
        db (org_x+x) and 255,16+(org_x+x)/256,org_y+line,def
        endm
markers mark 160,12,0
        mark 160,28,0
        mark 200,4,1
        mark 200,20,1
        mark 200,36,1

        include "common.asm"

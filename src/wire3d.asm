; WIRE3D - wireframe objects in perspective.
; test frames: 70,190,2a0,3b0
;
; Shows:  - rotation and projection with the maths unit, the matrix in its table (see
;           lib/rot3d.asm): about 900 cycles per point
;         - the hardware line draw at work: up to 100 lines per frame
;         - brightness of a line by its distance; zoom by scaling the matrix
;
; You should see: four objects, 256 frames each, that zoom in, tumble and zoom out: the
; letters OSCA, an icosahedron, a cube in a cube, a ring. Near lines are brighter and
; near parts bigger. All lines meet exactly at the corners. No flicker.

        include "osca.inc"
        include "blitmac.asm"
        org $5000

page_xor equ 2                          ; pages: VRAM $00000, $20000
rot_persp equ $7000
wire_pts equ $7200
wire_out equ $7400

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call rot3d_init
        call line_init
        call page_clear
        ld hl,$0003                     ; background
        ld (palette),hl
        ld hl,palette+32                ; colours 16-31: dark blue to white
        ld b,16
        ld c,0
co_1:   ld a,c                          ; green = red = level, blue = 6 + level, up to 15
        rlca
        rlca
        rlca
        rlca
        ld e,a
        ld a,c
        add a,6
        cp 16
        jr c,co_2
        ld a,15
co_2:   or e
        ld (hl),a
        inc hl
        ld (hl),c
        inc hl
        inc c
        djnz co_1
        ld hl,0
        ld (bitplane0a_loc),hl
        call wait_vrt
        call page_show
        ld a,%10000000
        ld (vreg_vidctrl),a

main:   ld a,(frame)
        or a
        jr nz,ma_1
        ld a,(frame+1)                  ; every 256 frames: next object
        and 3
        add a,a
        ld e,a
        ld d,0
        ld hl,objects
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call wire_select
ma_1:   ld a,(frame)                    ; size: 32 frames in, 32 out
        cp 32
        jr c,ma_2
        cpl                             ; 255 - frame
        cp 32
        jr c,ma_2
        ld a,32
ma_2:   ld l,0                          ; * 512, up to 16384
        add a,a
        ld h,a
        ld (rot_size),hl
        ld hl,rot_ay
        inc (hl)
        inc (hl)
        ld hl,rot_ax
        inc (hl)
        ld a,(frame)                    ; every 4th frame
        and 3
        jr nz,ma_3
        ld hl,rot_az
        inc (hl)
ma_3:
        call wire_draw
        call wait_blit
        call next_frame
        jr nz,quit
        call page_show
        jr main

quit:   call osca_exit
        xor a
        ret

objects dw obj_logo,obj_ico,obj_hyper,obj_torus

        include "rot3d.asm"
        include "wire.asm"
        include "line.asm"
        include "page3d.asm"
        include "blit.asm"
        include "common.asm"
        include "objects.inc"

; test frames: 40,a0
; PLANAR - bitplanes: colour bit n of every pixel comes from plane n, 1 bit per pixel.
;
; Shows:  - planar mode with 3 planes = 8 colours
;         - each plane has its own start address, so planes move independently
;         - planes bigger (512 x 512) than the window, using the modulo
;         - pre-shifted copies: an address moves a plane in steps of 8 pixels, so for
;           smooth movement there are 8 copies, each shifted by one more pixel
;
; You should see: red, green and blue rings gliding over each other, mixing to yellow,
; magenta, cyan and white and making moving interference patterns. All moves are smooth.
;
; Effect ideas: only 9 registers change per frame, the CPU is free for something else.

        include "osca.inc"
        org $5000

planes  equ 3
stride  equ 64                          ; bytes per line of the 512 pixel wide planes
skip    equ (stride-40)/2               ; modulo in words
; Copy s (rings shifted s pixels to the right) is at VRAM $20000 + s * $8000.
first_page equ 2*8

        call osca_init
        call load_sine
        ld a,%00000100                  ; video off while drawing
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,colours
        ld de,palette
        ld bc,16
        ldir
        call make_rings

        ld a,planes-1
        ld (vreg_yhws_bplcount),a
        ld a,skip
        ld (bitplane_modulo),a          ; one modulo for all planes
        call wait_vrt
        call place_planes
        xor a                           ; bitmap mode, planar, location set A
        ld (vreg_vidctrl),a

main:   call next_frame
        jr nz,quit
        call place_planes
        jr main

quit:   call osca_exit
        xor a
        ret

colours dw $000,$e22,$2e2,$ee3,$22e,$e3e,$3ee,$fff

;--------------------------------------------------------------------------------------
; Pixel (x, y) of a plane goes to the window's top left corner. Copy s shows pixel
; 8 * byte - s first, so: s = -x AND 7, byte = (x + 7) / 8.
;--------------------------------------------------------------------------------------
place_planes:
        ld ix,bitplane0a_loc
        ld iy,paths
        ld b,planes
pp_1:   push bc
        ld a,(iy+0)                     ; x = 96 + 95 * sin(angle): 1-191
        add a,(iy+1)
        ld (iy+0),a
        ld hl,95
        call sine
        ld a,l
        add a,96
        ld c,a                          ; C = x
        ld a,(iy+2)                     ; y = 156 + 150 * sin(angle): 6-306
        add a,(iy+3)
        ld (iy+2),a
        ld hl,150
        call sine
        ld de,156
        add hl,de
        add hl,hl                       ; y * 64
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,c
        add a,7
        rrca
        rrca
        rrca
        and 31
        add a,l                         ; no carry: L is a multiple of 64
        ld l,a                          ; HL = offset in the copy, 0-$7FFF
        ld a,c
        neg
        and 7                           ; copy number s
        rra                             ; bit 0 -> address bit 15
        jr nc,pp_2
        set 7,h
pp_2:   add a,2                         ; $20000: bits 18:16 = 2 + s / 2
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        ld de,4
        add ix,de
        add iy,de
        pop bc
        djnz pp_1
        ret

paths   db 0,1, 64,2                    ; x angle, x speed, y angle, y speed
        db 90,2, 0,1
        db 170,255, 128,1

;--------------------------------------------------------------------------------------
; Rings 8 pixels wide around the centre. No square roots: walking along a line, only the
; distance to the next ring border is tracked:  rest = R^2 - x^2 - y^2.
;   x -> x + 1:    rest = rest - (2x + 1)
;   R -> R + 8:    rest = rest + (16R + 64)
; One quarter is computed, the other three are its mirror images.
;--------------------------------------------------------------------------------------
make_rings:
        call vram_on
        ld bc,0                         ; y (from the centre)
mr_line:
        push bc
        ld hl,(rest)                    ; state at x = 0 of this line
        ld de,(gap)
        ld a,(ring)
        ld ixh,a                        ; bit 0 = colour of the ring
        ld bc,1                         ; 2x + 1
        ld iy,buffer+32
mr_byte:
        ld ixl,1                        ; the 1 falls out after 8 pixels
mr_pix: ld a,ixh
        rra
        ld a,ixl
        rla
        ld ixl,a
        push af
        or a
        sbc hl,bc
        call z,next_ring
        call c,next_ring
        inc bc
        inc bc
        pop af
        jr nc,mr_pix
        ld (iy+0),a
        inc iy
        ld a,iyl
        cp (buffer+64) and 255
        jr nz,mr_byte

        ld hl,buffer+32                 ; left half: bytes and bits reversed
        ld de,buffer+31
        ld b,32
mr_mir: ld a,(hl)
        inc hl
        ld c,1
mr_rev: rra
        rl c
        jr nc,mr_rev
        ld a,c
        ld (de),a
        dec de
        djnz mr_mir

        xor a                           ; 8 copies of lines 256 + y and 255 - y
mr_copy:
        ld (copy),a
        pop bc
        push bc
        ld h,1
        ld l,c
        call store_line
        pop bc
        push bc
        ld h,0
        ld a,c
        cpl
        ld l,a
        call store_line
        ld hl,buffer                    ; one pixel to the right
        ld b,64
        or a
mr_shift:
        rr (hl)
        inc hl
        djnz mr_shift
        ld a,(copy)
        inc a
        cp 8
        jr nz,mr_copy

        pop bc                          ; next line: y -> y + 1
        ld h,0
        ld l,c
        add hl,hl
        inc hl
        ex de,hl                        ; 2y + 1
        ld hl,(rest)
        or a
        sbc hl,de
        jr z,mr_out
        jr nc,mr_in
mr_out: ld de,(gap)
        ld a,(ring)
        ld ixh,a
        call next_ring
        ld (gap),de
        ld a,ixh
        ld (ring),a
mr_in:  ld (rest),hl
        inc c
        jp nz,mr_line
        jp vram_off

; HL = rest, DE = gap, IXH = ring number
next_ring:
        add hl,de
        ld a,e
        add a,128                       ; 16R + 64 grows by 128
        ld e,a
        jr nc,nr_1
        inc d
nr_1:   inc ixh
        or a                            ; carry clear for the caller's second test
        ret

; store_line: buffer -> line HL (0-511) of the current copy. 64 bytes per line: a line
; never crosses an 8KB page.
store_line:
        add hl,hl                       ; H = line / 128, L = (line AND 127) * 2
        ld a,(copy)
        add a,a
        add a,a
        add a,first_page
        add a,h
        ld (vreg_vidpage),a
        ld h,0
        add hl,hl                       ; * 64 in total
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,video_base
        add hl,de
        ex de,hl
        ld hl,buffer
        ld bc,64
        ldir
        ret

rest    dw 64                           ; y = 0: R = 8, R^2 = 64
gap     dw 192                          ; 16R + 64
ring    db 1
copy    db 0
buffer  ds 64

        include "common.asm"

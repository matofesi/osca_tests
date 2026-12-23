; BLIT - the blitter: copying rectangles inside video RAM.
;
; Shows:  - rectangles in a bigger bitmap: modulo = line length - width
;         - overlapping moves: ascending to move up / left, descending to move down / right
;         - scratch space in VRAM
;         - filling with a one-line source (negative modulo)
;
; Test:   8 blits (see "tests") in a 16KB area of random bytes that crosses a 64KB border.
;         The CPU does the same to a copy of the area, and the two must be equal. The
;         result is printed after the return to FLOS, with one bit per failed test; a
;         RED border means failure.
;
; You should see: four pictures scrolling endlessly inside their frames, up and down on
; the left, left and right on the right. There is only one bitmap, no double buffering:
; the blits stay ahead of the raster beam. Tearing would mean that the blitter is slower
; than expected.

        include "osca.inc"
        include "blitmac.asm"
        org $5000

; Test areas, 16KB each, across a 64KB border:
area_a  equ $e000                       ; blitter: VRAM $2E000-$31FFF
area_b  equ $e000                       ; CPU:     VRAM $4E000-$51FFF
page_a  equ 2*8+7
page_b  equ 4*8+7
buffer  equ $8000                       ; 8KB of system RAM (FLOS bank 0)

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a             ; video off
        ld bc,$5a8c
        call set_window
        call rainbow

        call self_test
        ld a,(failed)
        or a
        jr z,passed
        ld hl,$0c00
        ld (palette),hl                 ; red border
passed:
        call draw_screen
        ld hl,0
        ld (bitplane0a_loc),hl
        xor a
        ld (bitplane0a_loc+2),a
        call wait_vrt
        ld a,%10000000
        ld (vreg_vidctrl),a             ; chunky bitmap at VRAM $00000

main:   call next_frame
        jr nz,quit
        ld hl,scroll_blits              ; 12 blits, upper pictures first
        ld b,12
m_1:    push bc
        call blit                       ; HL moves on to the next description
        pop bc
        djnz m_1
        jr main

quit:   call osca_exit
        ld a,(failed)
        or a
        jr nz,q_fail
        ld hl,msg_pass
        call kjt_print_string
        xor a
        ret
q_fail: ld hl,msg_bits
        call kjt_hex_byte_to_ascii
        ld hl,msg_fail
        call kjt_print_string
        ld a,$80                        ; silent error code: only sets FLOS's ERR
        or a
        ret
msg_pass db "BLIT: PASS",11,0
msg_fail db "BLIT: FAIL, tests $"
msg_bits db "00",11,0

;--------------------------------------------------------------------------------------
; The show: 4 pictures of 128 x 80 in a 320 x 200 bitmap. Each step needs 3 blits:
; save the line that falls out, move the rest by one, put the saved line in the gap.
; For a descending blit the addresses are those of the LAST byte.
;--------------------------------------------------------------------------------------
pic_w   equ 128
pic_h   equ 80
rest    equ 320-pic_w                       ; modulo
up      equ 10*320+16                   ; the pictures' top left corners
left    equ 10*320+176
down    equ 110*320+16
right   equ 110*320+176
tmp     equ $fb00                       ; scratch, below the bitmap (64000 = $FA00)
last    equ (pic_h-1)*320

scroll_blits:
        blk 0,up,0,tmp,rest,0,1,pic_w,blit_up
        blk 0,up+320,0,up,rest,rest,pic_h-1,pic_w,blit_up
        blk 0,tmp,0,up+last,0,rest,1,pic_w,blit_up

        blk 0,left,0,tmp,319,0,pic_h,1,blit_up
        blk 0,left+1,0,left,rest+1,rest+1,pic_h,pic_w-1,blit_up
        blk 0,tmp,0,left+pic_w-1,0,319,pic_h,1,blit_up

        blk 0,down+last,0,tmp,rest,0,1,pic_w,blit_up
        blk 0,down+last-320+pic_w-1,0,down+last+pic_w-1,rest,rest,pic_h-1,pic_w,0
        blk 0,tmp,0,down,0,rest,1,pic_w,blit_up

        blk 0,right+pic_w-1,0,tmp,319,0,pic_h,1,blit_up
        blk 0,right+last+pic_w-2,0,right+last+pic_w-1,rest+1,rest+1,pic_h,pic_w-1,0
        blk 0,tmp,0,right,0,319,pic_h,1,blit_up

; Background: 8 lines are drawn by the CPU, the blitter repeats them. Then the pictures.
draw_screen:
        call vram_on
        xor a
        ld (vreg_vidpage),a
        ld hl,video_base
        ld c,0                          ; y
ds_1:   ld de,320
ds_2:   ld a,e
        add a,c
        and 7
        ld a,8                          ; diagonal lines in two dark colours
        jr z,ds_3
        ld a,1
ds_3:   ld (hl),a
        inc hl
        dec de
        ld a,d
        or e
        jr nz,ds_2
        inc c
        bit 3,c
        jr z,ds_1
        call vram_off
        ld hl,$0113                     ; colours 1 and 8 of the rainbow are replaced
        ld (palette+2),hl
        ld hl,$0336
        ld (palette+16),hl
        ld hl,bg_blit                   ; copies forward over itself: each line comes from
        call blit                       ; 8 lines above, already written. 320 does not fit
        ld hl,bg_blit2                  ; in one blit (max 256), so two of 160
        call blit
        call wait_blit

        call vram_on
        ld ix,corners
        ld b,4
ds_pic: push bc
        ld e,(ix+0)
        ld d,(ix+1)
        ld c,0                          ; y
ds_l:   ld l,0                          ; x
ds_p:   push hl
        push de
        ld a,l
        xor c                           ; XOR pattern in 64 colours
        srl a
        and 63
        add a,(ix+2)
        push af
        ld h,0
        add hl,de
        xor a
        push bc
        call vram_ptr
        pop bc
        pop af
        ld (hl),a
        pop de
        pop hl
        inc l
        ld a,l
        cp pic_w
        jr nz,ds_p
        ld hl,320
        add hl,de
        ex de,hl
        inc c
        ld a,c
        cp pic_h
        jr nz,ds_l
        inc ix
        inc ix
        inc ix
        pop bc
        djnz ds_pic
        jp vram_off

corners dw up
        db 16
        dw left
        db 72
        dw down
        db 128
        dw right
        db 184

bg_blit  blk 0,0,0,8*320,160,160,192,160,blit_up
bg_blit2 blk 0,160,0,8*320+160,160,160,192,160,blit_up

;--------------------------------------------------------------------------------------
; Self test
;--------------------------------------------------------------------------------------
self_test:
        ld a,page_a
        call randomize
        ld a,page_b
        call randomize
        ld b,8
st_1:   push bc
        ld ix,(st_ptr)
        call hw_blit
        ld ix,(st_ptr)
        call cpu_blit
        call compare_areas              ; Z = equal
        scf                             ; one bit per test, test 1 = bit 0
        jr nz,st_2
        or a
st_2:   ld hl,failed
        rr (hl)
        ld hl,(st_ptr)
        ld de,test_len
        add hl,de
        ld (st_ptr),hl
        pop bc
        djnz st_1
        ret
st_ptr  dw tests
failed  db 0

; Offsets in the area; the 64KB border is at $2000.
test    macro src,dst,smod,dmod,lines,bytes,flags
        dw src,dst,smod,dmod
        db (lines)-1,(bytes)-1,flags
        endm
test_len equ 11
tests:
        test $0100,$1000,0,0,1,256,blit_up              ; 1 longest line
        test $0000,$2800,96,32,16,32,blit_up            ; 2 rectangle, two line lengths
        test $0a00,$1f80,8,0,24,40,blit_up+blit_skip0   ; 3 transparent, across 64KB
        test $1810,$1800,16,16,20,48,blit_up            ; 4 overlap, forward
        test $33ff,$340f,16,16,20,48,0                  ; 5 overlap, backward
        test $0400,$2200,0-64,0,20,64,blit_up           ; 6 fill: one line repeated
        test $0200,$3000,300,511,4,8,blit_up            ; 7 modulos above 255
        test $1200,$2700,1,2,256,1,blit_up              ; 8 most lines

hw_blit:
        call wait_blit
        ld l,(ix+0)
        ld h,(ix+1)
        ld de,area_a
        add hl,de
        ld (blit_src_loc),hl
        ld a,2
        adc a,0                         ; past the 64KB border: next msb
        ld (blit_src_msb),a
        ld l,(ix+2)
        ld h,(ix+3)
        ld de,area_a
        add hl,de
        ld (blit_dst_loc),hl
        ld a,2
        adc a,0
        ld (blit_dst_msb),a
        ld a,(ix+4)
        ld (blit_src_mod),a
        ld a,(ix+6)
        ld (blit_dst_mod),a
        ld a,(ix+7)                     ; modulo bits 9:8 to misc bits 3:2 and 1:0
        and 3
        add a,a
        add a,a
        ld b,a
        ld a,(ix+5)
        and 3
        or b
        or (ix+10)
        ld (blit_misc),a
        ld a,(ix+8)
        ld (blit_height),a
        ld a,(ix+9)
        ld (blit_width),a
        jp wait_blit

; The same by the CPU, byte by byte, on the other area
cpu_blit:
        ld l,(ix+0)
        ld h,(ix+1)
        ld (c_src),hl
        ld l,(ix+2)
        ld h,(ix+3)
        ld (c_dst),hl
        ld de,1                         ; direction
        bit 6,(ix+10)
        jr nz,cb_1
        ld de,$ffff
cb_1:   ld (c_dir),de
        call vram_on
        ld c,(ix+8)
        inc c                           ; lines, 0 = 256
cb_line:
        ld b,(ix+9)
        inc b                           ; bytes, 0 = 256
cb_byte:
        push bc
        ld hl,(c_src)
        call area_b_ptr
        ld a,(hl)
        or a
        jr nz,cb_put
        bit 7,(ix+10)
        jr nz,cb_skip
cb_put: ld hl,(c_dst)
        push af
        call area_b_ptr
        pop af
        ld (hl),a
cb_skip:
        ld de,(c_dir)
        ld hl,(c_src)
        add hl,de
        ld (c_src),hl
        ld hl,(c_dst)
        add hl,de
        ld (c_dst),hl
        pop bc
        djnz cb_byte
        ld e,(ix+4)
        ld d,(ix+5)
        ld hl,(c_src)
        call add_modulo
        ld (c_src),hl
        ld e,(ix+6)
        ld d,(ix+7)
        ld hl,(c_dst)
        call add_modulo
        ld (c_dst),hl
        dec c
        jr nz,cb_line
        jp vram_off
c_src   dw 0
c_dst   dw 0
c_dir   dw 0

add_modulo:                             ; descending: subtract it
        bit 6,(ix+10)
        jr z,am_1
        add hl,de
        ret
am_1:   or a
        sbc hl,de
        ret

; HL = offset in area B -> pointer in the video window
area_b_ptr:
        ld de,area_b
        add hl,de
        ld a,4
        adc a,0
        jp vram_ptr

randomize:                              ; same "random" bytes in both areas, 1/4 zeros
        ld (vs_page),a
        call vram_on
        ld a,(vs_page)
        call vs_start
        ld de,$1234
        ld bc,$4000
ra_1:   ld a,d                          ; 16-bit xorshift
        rra
        ld a,e
        rra
        xor d
        ld d,a
        ld a,e
        rra
        ld a,d
        rra
        xor e
        ld e,a
        xor d
        ld d,a
        and 3
        jr z,ra_2
        ld a,e
ra_2:   call vs_put
        dec bc
        ld a,b
        or c
        jr nz,ra_1
        jp vram_off

compare_areas:                          ; Z = both areas are equal
        call vram_on
        ld c,0
ca_page:
        ld a,page_a
        add a,c
        ld (vreg_vidpage),a
        push bc
        ld hl,video_base
        ld de,buffer
        ld bc,$2000
        ldir
        pop bc
        ld a,page_b
        add a,c
        ld (vreg_vidpage),a
        ld hl,video_base
        ld de,buffer
ca_1:   ld a,(de)
        cp (hl)
        jr nz,ca_end
        inc de
        inc hl
        ld a,h
        cp video_base/256+$20
        jr nz,ca_1
        inc c
        ld a,c
        cp 2
        jr nz,ca_page
ca_end: push af
        call vram_off
        pop af
        ret

        include "blit.asm"
        include "common.asm"

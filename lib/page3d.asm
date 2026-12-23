; page3d.asm - two 320 x 200 chunky pages for moving objects. Include blitmac.asm before,
; blit.asm somewhere. The pages are at VRAM $00000 and page_xor * $10000 (an EQU).
; Objects have to stay inside the box: only that is cleared.
box_x   equ 60
box_y   equ 2
box_w   equ 204
box_h   equ 196
zeros   equ $fb00                       ; 256 zeros below page 0 (VRAM $0FB00)

; page_flip: next drawing page; the blitter starts to clear its box (about 1/4 frame).
page_flip:
        ld a,(page_blk+2)
        xor page_xor
        ld (page_blk+2),a
        ld hl,page_blk
        jp blit

; page_show: the page that was just drawn becomes visible. Call after next_frame.
page_show:
        ld a,(page_blk+2)
        ld (bitplane0a_loc+2),a
        ret

; page_clear: both pages completely empty, and the zeros
page_clear:
        xor a
        ld bc,8*256
        call vram_fill
        ld a,page_xor*8
        ld bc,8*256
        jp vram_fill

page_blk blk 0,zeros,page_xor,box_y*320+box_x,0-box_w,320-box_w,box_h,box_w,blit_up

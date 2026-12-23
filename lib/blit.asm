; blit.asm - start a blit from an 11-byte description.
;
; blit: HL -> description made by the "blk" macro. Waits until the blitter is free.
; The width register starts the blit, so $218-$21A have to be written before $210-$217.

blit:   call wait_blit
        ld de,blit_misc                 ; $218 misc, $219 source msb, $21A destination msb
        ld bc,3
        ldir
        ld de,blit_src_loc              ; $210-$217: addresses, modulos, height, width = go
        ld c,8
        ldir
        ret

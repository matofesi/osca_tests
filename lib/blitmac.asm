; blitmac.asm - descriptions for the blit routine in blit.asm. Include before first use.
;
; blk  source msb, source, dest msb, dest, source modulo, dest modulo, height, width, flags
; Modulos are signed 10-bit numbers: bits 9:8 live in the misc register.
; Flags: blit_up = ascending addresses, blit_skip0 = do not copy zero bytes.
blit_up    equ %01000000
blit_skip0 equ %10000000

blk     macro smsb,src,dmsb,dst,smod,dmod,lines,bytes,flags
        db flags+(((dmod) shr 8) and 3)*4+(((smod) shr 8) and 3)
        db smsb
        db dmsb
        dw src                          ; + 3
        dw dst                          ; + 5
        db (smod) and 255
        db (dmod) and 255
        db (lines)-1
        db (bytes)-1
        endm

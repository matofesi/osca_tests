; copmac.asm - LineCop instructions as macros. Include before first use.
cwait   macro line                      ; wait for a line
        dw $c000+(line)
        endm
csel    macro reg                       ; select a register
        dw $8000+(reg)
        endm
cput    macro value                     ; write
        dw value
        endm
cputi   macro value                     ; write, then select the next register
        dw $4000+(value)
        endm

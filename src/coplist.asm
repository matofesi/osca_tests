; COPLIST - animation without the CPU: LineCop programs that start each other.
;
; Shows:  - the LineCop can write its own start address. The new address is used from the
;           next frame: here, 32 programs form a circle, one frame each
;         - LineCop programs above 64KB (system RAM $10000-$1FFFF = FLOS banks 1 and 2)
;         - it runs under FLOS's own screen, by changing only the "paper" colour
;
; You should see: FLOS's text on moving rainbow stripes. After the set-up, this program
; only waits for a key.
;
; Effect ideas: any effect that repeats can be precalculated like this: 100% of the CPU
; stays free for the next effect. Two programs that swap are "automatic double buffering".

        include "osca.inc"
        org $5000

count   equ 32                          ; programs, $800 bytes each from $10000
lines   equ 200
paper   equ palette+16*2                ; FLOS's background is colour 16

        call osca_init                  ; (reads the arguments)
        call kjt_flos_settings          ; but keep FLOS's screen
        ld hl,text
        call kjt_print_string
        ld hl,colours
        call rainbow_table
        call kjt_get_bank
        ld (old_bank),a

        ld c,0                          ; program number
bl_1:   push bc
        ld a,c                          ; 16 programs per 32KB bank
        rrca
        rrca
        rrca
        rrca
        and 1
        inc a
        call kjt_set_bank
        pop bc
        ld a,c                          ; address in the bank: $8000 + n * $800
        and 15
        add a,a
        add a,a
        add a,a
        or $80
        ld h,a
        ld l,0
        call build_list
        inc c
        ld a,c
        cp count
        jr nz,bl_1
        ld a,(old_bank)
        call kjt_set_bank

        call wait_vrt
        ld a,$81                        ; address $10000: bits 18:16 = 1
        ld (linecop_addr2),a
        xor a
        ld (linecop_addr1),a
        inc a
        ld (linecop_addr0),a            ; from now on it runs by itself

main:   call next_frame
        jr z,main
        call osca_exit
        xor a
        ret

text    db 11,"The CPU is waiting for a key.",11
        db "The LineCop does the rest.",11,0
old_bank db 0

build_list:                             ; C = program number, HL = where
        ld de,$c000+42                  ; the paper colour of line 40
        call put
        ld a,c                          ; colour of the first line: 8n, so 32 programs are
        add a,a                         ; one full circle of 256
        add a,a
        add a,a
        ld ixl,a
        ld b,lines
li_1:   push bc
        ld de,$8000+paper
        call put
        push hl
        ld a,ixl
        inc ixl
        ld l,a
        ld h,0
        add hl,hl
        ld de,colours
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        pop hl
        ld e,c
        ld d,$40
        call put
        ld e,b
        ld d,$20                        ; and wait for the next line
        call put
        pop bc
        djnz li_1
        ld de,$8000+linecop_addr1       ; the next program: bits 15:8 = (n + 1) * 8
        call put
        ld a,c
        inc a
        and count-1
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        call put
        ld de,$c1ff
put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret

; Darker rainbow, so the text stays readable: every component / 2
rainbow_table:
        push hl
        call rainbow_to                 ; (also writes border colour 0: black)
        pop hl
        ld bc,512
rt_1:   ld a,(hl)
        srl a
        and $77
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,rt_1
        ret

        include "common.asm"
colours equ $

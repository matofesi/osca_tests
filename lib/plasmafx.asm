; plasmafx.asm - full-screen plasma of 80 x 50 big pixels. Explained in EXPAND.
; EQUs: plasma_lists ($800 bytes, $xx00: LineCop programs of page 0 and, $400 further,
; page 1), waves ($200 bytes, $xx00), plasma_page (first 8KB page of VRAM, even: page 0,
; page 1 is 16KB further), plasma_all (1 = all 256 colours, 0 = only 2-238)
; plasma_init once, "plasma" calculates the hidden page, plasma_show shows it.

wide    equ 80
high_   equ 50
waves2  equ waves+256

plasma_init:
        call make_waves
        ld hl,plasma_lists
        ld d,(plasma_page and 7)*32
        call plasma_list
        ld hl,plasma_lists+$400
        ld d,(plasma_page and 7)*32+64
        jp plasma_list

plasma_mode:                            ; display registers for this mode
        ld a,4-1                        ; pixels 4 wide
        ld (vreg_yhws_bplcount),a
        ld a,plasma_page/8              ; bits 18:16 of both address sets
        ld (bitplane0a_loc+2),a
        ld (bitplane0b_loc+2),a
        ld a,$ff
        ld (bitplane_modulo),a
        ret

plasma_show:
        ld a,(page)                     ; 0 or 1 -> $70 or $74
        add a,a
        add a,a
        add a,plasma_lists/256
        ld (linecop_addr1),a
        ret
page    db 0

;--------------------------------------------------------------------------------------
; LineCop program for one page, HL = list, D = high byte of the bitmap address. For each
; row: write the address into the unused set, switch sets. Clean, see COPWAVE.
;--------------------------------------------------------------------------------------
plasma_list:
        ld e,0
        ld (pb_addr),de
        ld c,0                          ; row
pb_1:   ld a,c
        add a,a
        add a,a
        add a,40
        ld e,a
        ld d,$c0
        call pl_put                        ; wait for line 40 + 4 * row
        ld de,$8000+bitplane0a_loc
        bit 0,c
        jr z,pb_2
        ld de,$8000+bitplane0b_loc
pb_2:   call pl_put
        ld a,(pb_addr)
        ld e,a
        ld d,$40
        call pl_put
        ld a,(pb_addr+1)
        ld e,a
        ld d,0
        call pl_put
        ld de,$8000+vreg_vidctrl
        call pl_put
        ld a,c                          ; chunky, expand, set A or B
        and 1
        rrca
        rrca
        rrca
        or %10001000
        ld e,a
        ld d,0
        call pl_put
        push hl
        ld hl,(pb_addr)
        ld de,wide
        add hl,de
        ld (pb_addr),hl
        pop hl
        inc c
        ld a,c
        cp high_
        jr nz,pb_1
        ld de,$c1ff
pl_put:    ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret
pb_addr dw 0

;--------------------------------------------------------------------------------------
; colour = waves[x + a] + waves2[x + b] + c, where a, b, c are different for each row and
; change with time. The tables start at $xx00, so "inc l" wraps around by itself.
;--------------------------------------------------------------------------------------
plasma: ld a,(page)
        xor 1
        ld (page),a
        rlca                            ; 16KB further = 2 pages of 8KB
        add a,plasma_page
        call vram_on_page
        exx
        ld hl,video_base                ; HL' = pixel
        exx
        ld b,0                          ; row
pl_row: push bc
        ld a,(frame)                    ; a = t + 40 * sin(2 * row + t)
        ld c,a
        ld a,b
        add a,a
        add a,c
        ld hl,40
        call sine
        ld a,l
        add a,c
        ld ixl,a
        ld a,b                          ; b = 50 * sin(3 * row - 2t)
        add a,a
        add a,b
        sub c
        sub c
        ld hl,50
        call sine
        ld a,l
        ld ixh,a
        ld a,b                          ; c = 60 * sin(row + t) + t
        add a,c
        if plasma_all
        ld hl,60
        call sine
        ld a,l
        add a,c
        endif
        if plasma_all = 0               ; or 24 + 24 * sin(row + t): colours 2-238 only
        ld hl,24
        call sine
        ld a,l
        add a,24
        endif
        ld c,a
        ld d,waves/256
        ld e,ixl
        ld h,waves2/256
        ld a,ixh                        ; ("ld l,ixh" does not exist: pasmo makes
        ld l,a                          ; "ld ixl,ixh" of it, without a warning)
        ld b,wide
pl_1:   ld a,(de)
        inc e
        add a,(hl)
        inc l
        add a,c
        exx
        ld (hl),a
        inc hl
        exx
        djnz pl_1
        pop bc
        inc b
        ld a,b
        cp high_
        jr nz,pl_row
        jp vram_off
vram_on_page:
        ld (vreg_vidpage),a
        jp vram_on

make_waves:
        ld de,waves
mw_1:   ld a,e
        ld hl,63
        call sine
        ld a,l
        add a,64
        ld (de),a
        inc e
        jr nz,mw_1
        ld de,waves2
mw_2:   ld a,e
        add a,a
        ld hl,31
        call sine
        ld a,l
        add a,32
        ld (de),a
        inc e
        jr nz,mw_2
        ret


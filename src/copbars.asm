; COPBARS - raster bars made by the LineCop, without a single byte of bitmap.
;
; Shows:  - a LineCop program that changes colour 0 on every line
;         - its three instructions: wait, select register, write
;         - double-buffered LineCop programs, swapped with ONE register write
;         - "video inhibit": colour 0 everywhere, so the bars also cover the border
;
; You should see: seven shaded bars weaving up and down over a dark blue gradient, across
; the whole width of the screen. No flicker, no broken lines.
;
; Effect ideas: point the writes at other registers and the same loop makes wobble
; (scroll / bitmap address), split screens (video mode) or colour cycling per line.

        include "osca.inc"
        org $5000

; Two LineCop programs in system RAM. Both start at $xx00, so only the middle address
; byte differs. System RAM address = Z80 address here (lower page 0, below $8000).
list_a  equ $6000
list_b  equ $7000

first   equ 8                           ; a colour written at "wait L" shows from line L - 1;
lines   equ 272                         ; 7-278 is what a PAL TV shows
bars    equ 7

        call osca_init
        call load_sine
        ld bc,$5a8c
        call set_window
        ld a,%00000100                  ; video inhibit: colour 0 instead of the bitmap
        ld (vreg_vidctrl),a

        ld hl,list_a
        call build_list
        ld hl,list_b
        call build_list
        ld a,list_a/256
        ld (draw_list),a
        call draw_bars

        ld a,%10000000                  ; address bits 18:16 = 0. Bit 7 = 1 because $20F is
        ld (linecop_addr2),a            ; also the palette control register
        ld a,list_a/256
        ld (linecop_addr1),a            ; bits 15:8
        ld a,1
        ld (linecop_addr0),a            ; bits 7:1, bit 0 = run: always written last

main:   ld a,(draw_list)                ; draw into the program that is not running
        xor list_a/256 xor list_b/256
        ld (draw_list),a
        call draw_bars
        call next_frame
        jr nz,quit
        ld a,(draw_list)                ; the LineCop reloads its address at the end of the
        ld (linecop_addr1),a            ; frame: the swap is free of glitches
        jr main

quit:   call osca_exit
        xor a
        ret

;--------------------------------------------------------------------------------------
; build_list: the fixed part of a program at HL.
;   $C008        wait for line 8
;   then for each line (6 bytes):
;   $8000        select register $000: low byte of palette entry 0
;   $40gb        write green / blue, then select the next register ($001)
;   $200r        write red, then wait for the next line
;   at the end:
;   $8000 $4000 $0000   black again
;   $C1FF        wait for line $1FF: never comes, end of program
; Only the "gb" and "r" bytes change later.
;--------------------------------------------------------------------------------------
build_list:
        ld (hl),first
        inc hl
        ld (hl),$c0
        inc hl
        ld bc,lines
bl_1:   ld de,$8000
        call put_word
        ld de,$4000
        call put_word
        ld de,$2000
        call put_word
        dec bc
        ld a,b
        or c
        jr nz,bl_1
        ld de,$8000
        call put_word
        ld de,$4000
        call put_word
        ld de,$0000
        call put_word
        ld de,$c1ff
put_word:                               ; instructions are little endian
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ret

;--------------------------------------------------------------------------------------
; draw_bars: fills in the colours. First the gradient, then the bars, back to front.
;--------------------------------------------------------------------------------------
draw_bars:
        ld a,(draw_list)
        ld h,a
        ld l,2+2                        ; the first "gb" byte
        ld bc,lines
db_1:   ld a,c                          ; blue = 0-8, darkest at the top
        srl a
        srl a
        srl a
        srl a
        srl a                           ; low byte / 32: 0-7
        bit 0,b
        jr z,db_2
        ld a,8                          ; lines left >= 256
db_2:   ld e,a
        ld a,8
        sub e
        ld (hl),a                       ; green 0, blue
        inc hl
        inc hl
        ld (hl),0                       ; red 0
        ld de,4
        add hl,de
        dec bc
        ld a,b
        or c
        jr nz,db_1

        ld ix,bar_masks
        ld c,0                          ; bar number
db_bar: ld a,(frame)                    ; angle = t * 2 + bar * 14
        add a,a
        ld b,a
        ld a,c
        add a,a
        ld d,a                          ; bar * 2
        add a,a
        add a,a
        add a,a                         ; bar * 16
        sub d                           ; bar * 14
        add a,b
        ld hl,115
        call sine
        ld de,128
        add hl,de                       ; line in the list: 13-243
        ld d,h                          ; * 6
        ld e,l
        add hl,hl
        add hl,de
        add hl,hl
        ld a,(draw_list)
        ld d,a
        ld e,2+2
        add hl,de                       ; HL -> "gb" byte of the bar's first line
        ld de,shades
        ld b,16
db_line:
        ld a,(de)                       ; grey level s as $ss
        and (ix+0)                      ; keep the bar's green / blue
        ld (hl),a
        inc hl
        inc hl
        ld a,(de)
        and (ix+1)                      ; and red
        ld (hl),a
        inc hl
        inc hl
        inc hl
        inc hl
        inc de
        djnz db_line
        inc ix
        inc ix
        inc c
        ld a,c
        cp bars
        jr nz,db_bar
        ret

shades  db $33,$55,$77,$99,$bb,$dd,$ee,$ff,$ff,$ee,$dd,$bb,$99,$77,$55,$33
bar_masks                               ; low byte GB, high byte R
        db $00,$0f                      ; red
        db $f0,$0f                      ; yellow
        db $f0,$00                      ; green
        db $ff,$00                      ; cyan
        db $0f,$00                      ; blue
        db $0f,$0f                      ; magenta
        db $ff,$0f                      ; white
draw_list db 0

        include "common.asm"
        if $ > list_a
        error "program runs into the LineCop lists"
        endif

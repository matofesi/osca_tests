; SPRMANY - all sprites at once.
; test frames: 40,140
;
; Shows:  1. all 127 sprites. The new positions are calculated in system RAM and copied to
;            the registers in one go after the last line of the frame
;         2. double-buffered registers: 2 banks of 63 sprites. The CPU writes to the bank
;            that is not shown, at any time, and one register bit swaps them
;         - the parts change every 256 frames
;
; You should see: 1. a dense stream of 127 balls in 4 colours on a figure of eight that
; keeps changing; 2. the same with 63 balls. No flicker, no torn or missing balls.

        include "osca.inc"
        org $5000

org_x   equ 127
org_y   equ 41

        call osca_init
        call load_sine
        ld bc,$5a8c
        call set_window
        ld a,%00000100                  ; no bitmap
        ld (vreg_vidctrl),a
        call make_balls
        ld hl,$0113
        ld (palette),hl

main:   ld a,(frame+1)
        and 1
        jr nz,part2

part1:  ld hl,buffer
        ld b,127
        call place
        call next_frame
        jr nz,quit
        ld hl,buffer                    ; 508 bytes: 11 lines of time, and the first
        ld de,sprite_registers          ; visible line is much later
        ld bc,127*4
        ldir
        ld a,%00000001                  ; sprites on, all registers
        ld (vreg_sprctrl),a
        jr main

part2:  ld a,(bank)
        xor %00000100
        ld (bank),a
        ld hl,sprite_registers          ; bank 0: $400
        jr z,p2_1
        ld hl,sprite_registers+$100     ; bank 1: $500
p2_1:   ld b,63
        call place                      ; straight into the hidden registers
        call next_frame
        jr nz,quit
        ld a,(bank)                     ; bit 3: double buffer mode, bit 2: bank shown
        or %00001001
        ld (vreg_sprctrl),a
        jr main

quit:   call osca_exit
        xor a
        ret
bank    db 0

;--------------------------------------------------------------------------------------
; place: B sprites, 4 bytes each to HL (memory or registers: only written, never read)
;   x = 152 + 150 * sin(t + 6i), y = 92 + 90 * sin(2t + 11i)
;--------------------------------------------------------------------------------------
place:  ld a,(frame)
        ld d,a                          ; D = x angle
        add a,a
        ld e,a                          ; E = y angle
pl_1:   push hl
        ld a,d
        add a,6
        ld d,a
        ld hl,150
        call sine
        push de
        ld de,org_x+152
        add hl,de
        pop de
        ld a,h                          ; x bit 8, height 1 block
        or $10
        ld c,l
        pop hl
        ld (hl),c
        inc hl
        ld (hl),a
        inc hl
        push hl
        ld a,e
        add a,11
        ld e,a
        ld hl,90
        call sine
        ld a,l
        add a,org_y+92
        pop hl
        ld (hl),a
        inc hl
        ld a,b                          ; colour = definition 0-3
        and 3
        ld (hl),a
        inc hl
        djnz pl_1
        ret

        include "balls.asm"
        include "dist2.asm"
        include "common.asm"
buffer  equ $

; PRBSPR - hardware probe: sprite order and the limit of sprites per line.
; test frames: 8
;
; The emulator assumes the answers. Run this on a real OSCA and compare the picture with
; ref/prbspr_run.png.
;
; 1. UPPER ROW: overlapping sprites, registers 0 (red), 1 (green), 2 (blue). On the left
;    red is the leftmost, on the right it is the rightmost.
;      blue complete in both groups:  the highest number is in front (as in the emulator)
;      red complete in both groups:   the lowest number is in front
;      different groups differ:       the position matters
;
; 2. LOWER ROW: 64 sprites on the same lines, each a thin bar; every 10th is yellow. Count
;    the bars. The manual promises 55 per line: 5 yellow bars and 5 white ones after the
;    last yellow (as in the emulator). If bars are missing on the left instead, the
;    hardware drops the first sprites, not the last.

        include "osca.inc"
        org $5000

org_x   equ 127
org_y   equ 41
many    equ 64

        call osca_init
        ld bc,$5a8c
        call set_window
        ld a,%00000100                  ; no bitmap: colour 0 behind the sprites
        ld (vreg_vidctrl),a
        ld hl,colours
        ld de,palette
        ld bc,12
        ldir
        call make_defs

        ld hl,group
        ld de,sprite_registers
        ld bc,6*4
        ldir
        ld ix,sprite_registers+6*4
        ld hl,org_x
        ld b,many
        ld c,1                          ; counts to 10
ms_1:   ld (ix+0),l
        ld a,h
        or $10                          ; 16 lines
        ld (ix+1),a
        ld (ix+2),org_y+120
        ld (ix+3),3                     ; white bar
        ld a,c
        inc c
        cp 10
        jr nz,ms_2
        ld (ix+3),4                     ; yellow bar
        ld c,1
ms_2:   ld de,5
        add hl,de
        ld de,4
        add ix,de
        djnz ms_1
        call wait_vrt
        ld a,1
        ld (vreg_sprctrl),a

main:   call next_frame
        jr z,main
        call osca_exit
        xor a
        ret

colours dw $223,$f22,$2d2,$44f,$fff,$fe0

spr     macro x,y,def
        db (org_x+x) and 255,16+(org_x+x)/256,org_y+y,def
        endm
group   spr 80,50,0
        spr 88,54,1
        spr 96,58,2
        spr 216,50,0
        spr 208,54,1
        spr 200,58,2

; Blocks 0-2: full squares in colours 1-3. Blocks 3, 4: bars, 3 pixels wide, colours 4, 5
make_defs:
        xor a
        call sprram_on
        ld hl,sprite_base
        ld c,1                          ; colour
md_1:   ld b,0
md_2:   ld a,c
        cp 4
        jr c,md_3
        ld a,b
        neg                             ; B counts down: x = -B AND 15
        and 15
        cp 3
        ld a,0
        jr nc,md_3
        ld a,c
md_3:   ld (hl),a
        inc hl
        djnz md_2
        inc c
        ld a,c
        cp 6
        jr nz,md_1
        jp sprram_off

        include "common.asm"

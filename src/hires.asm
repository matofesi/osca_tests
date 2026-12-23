; HIRES - 640 x 200 pixels in 16 colours. TV output only.
; HIRESI (hiresi.asm) - the same with interlace: 640 x 400. Needs a real 50 Hz TV signal:
;           on OSCA on Tang with HDMI the whole screen rolls (see there).
;
; Shows:  - hi-res: every byte is two pixels, left in bits 7:4, right in bits 3:0
;         - modulo: the picture in VRAM has 400 lines, only every second one is shown
;         - palette cycling: the only thing that moves the rings
;         - interlace (HIRESI)
;
; You should see: fine grey rings floating outwards from the centre, with more rings
; appearing in the corners. The rings must be round and smooth. The border is colour 0, so
; it changes too.

        include "osca.inc"
        org $5000

line_b  equ 320                         ; bytes per line of 640 pixels
; Picture: VRAM $20000-$3F3FF

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call draw_rings
        ld a,line_b/2                   ; skip every second line (in words)
        ld (bitplane_modulo),a
        ld a,2
        ld (bitplane0a_loc+2),a
        call wait_vrt
        call colours
        ifdef interlace
        call field
        ld a,%00001100                  ; hi-res + interlace
        else
        ld hl,0
        ld (bitplane0a_loc),hl
        ld a,%00001000                  ; hi-res
        endif
        ld (vreg_ext_vidctrl),a
        ld a,%10000000                  ; chunky
        ld (vreg_vidctrl),a

main:   call next_frame
        jr nz,quit
        ifdef interlace
        call field
        endif
        call colours
        jr main

quit:   call osca_exit
        xor a
        ret

        ifdef interlace
; We are in the last line of a field: the picture for the OTHER one comes next.
field:  in a,(sys_vreg_read)
        rlca                            ; bit 7 = field being shown (1 = long)
        ld hl,0
        jr c,fi_1                       ; long now, short next: lines 0, 2, 4...
        ld hl,line_b                    ; short now, long next: lines 1, 3, 5...
fi_1:   ld (bitplane0a_loc),hl
        ret
        endif

; 16 greys up and down, moved by one step every 2 frames
colours:
        ld a,(frame)
        srl a
        neg
        ld c,a
        ld hl,palette
        ld b,16
co_1:   ld a,c
        inc c
        and 15
        cp 8
        jr c,co_2
        xor 15
co_2:   add a,a                         ; 0-14
        ld d,a
        rlca
        rlca
        rlca
        rlca
        or d
        ld (hl),a
        inc hl
        ld (hl),d
        inc hl
        djnz co_1
        ret

;--------------------------------------------------------------------------------------
; colour = (squared distance / 1024) AND 15. The square changes from pixel to pixel by
; 2x + 1, so there is nothing to multiply. 16 bits are enough, higher ones are not used.
;--------------------------------------------------------------------------------------
draw_rings:
        call vram_on
        ld a,2*8
        call vs_start
        exx
        ld hl,$2c40                     ; 320^2 + 200^2 = $22C40: distance of the top left corner
        ld (dr_line),hl
        ld hl,0-2*200+1                 ; step for y -> y + 1 at y = -200
        ld (dr_step),hl
        ld bc,400
dr_1:   push bc
        ld hl,(dr_line)
        ld de,0-2*320+1                 ; step for x -> x + 1 at x = -320
        ld bc,line_b
dr_2:   ld a,h                          ; left pixel: bits 13:10 -> 7:4
        add a,a
        add a,a
        and $f0
        ld ixl,a
        add hl,de
        inc de
        inc de
        ld a,h                          ; right pixel -> 3:0
        rrca
        rrca
        and $0f
        add hl,de
        inc de
        inc de
        or ixl
        exx
        call vs_put
        exx
        dec bc
        ld a,b
        or c
        jr nz,dr_2
        ld hl,(dr_line)
        ld de,(dr_step)
        add hl,de
        ld (dr_line),hl
        inc de
        inc de
        ld (dr_step),de
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,dr_1
        exx
        jp vram_off
dr_line dw 0
dr_step dw 0

        include "common.asm"

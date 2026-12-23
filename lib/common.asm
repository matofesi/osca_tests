; common.asm - code shared by all the programs. Include it AFTER the program's own code.
;
; House rules that keep every program FLOS friendly:
;   - started from FLOS at $5000, FLOS's keyboard interrupt stays on
;   - VRAM $10000-$1FFFF belongs to FLOS's display: a program that leaves it alone ends
;     with osca_exit and FLOS's screen is back; one that needs it ends with osca_reset
;
; Optional argument: a hex frame number. The program then freezes on that frame until a
; key is pressed (used for the reference screenshots): "COPBARS 40"

;--------------------------------------------------------------------------------------
; osca_init: call first, with HL as FLOS set it (command line arguments).
; Puts the video hardware in a known state: nothing may be left to chance, real registers
; and RAM contain leftovers of the previous program.
;--------------------------------------------------------------------------------------
osca_init:
        ld a,(hl)
        or a
        jr z,init_noarg
        call kjt_ascii_to_hex_word      ; DE = value, Z = OK
        jr nz,init_noarg
        ld (freeze_at),de
init_noarg:
        call wait_vrt
video_defaults:
        call wait_blit
        xor a
        ld (linecop_addr0),a            ; LineCop off
        ld (vreg_sprctrl),a             ; sprites off
        ld (vreg_ext_vidctrl),a         ; no hi-res, interlace, extended tiles
        ld (vreg_xhws),a                ; no fine scroll
        ld (vreg_yhws_bplcount),a       ; 1 plane / 1 pixel wide / playfield A Y scroll 0
        ld a,$80
        ld (vreg_yhws_bplcount),a       ; playfield B Y scroll 0
        xor a
        ld (bitplane_modulo),a
        ld (blit_src_msb),a             ; FLOS draws its text with the blitter and expects
        ld (blit_dst_msb),a             ; these to be 0: leave them set and its display breaks
        ld (vreg_palette_ctrl),a        ; 0 = show palette A
        ld a,2
        ld (vreg_palette_ctrl),a        ; 2 = write to palette A
        ld hl,sprite_registers          ; all sprites: x 0, y 0 (hidden in the border)
        ld bc,512
vd_spr: ld (hl),0                       ; write-only: LDIR onto themselves would copy junk
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,vd_spr
        ret

;--------------------------------------------------------------------------------------
; osca_exit: everything off, FLOS's display back. Returns to the caller, which may then
; print with kernal calls and RET to FLOS.
;--------------------------------------------------------------------------------------
osca_exit:
        call wait_vrt
        call video_defaults
        jp kjt_flos_settings            ; FLOS video mode, palette, interrupts, key buffer

;--------------------------------------------------------------------------------------
; osca_reset: for programs that used FLOS's VRAM ($10000-$1FFFF). Everything off, then
; "jp osca_reset" ends the program: return code $FF makes FLOS restart.
;--------------------------------------------------------------------------------------
osca_reset:
        call wait_vrt
        call video_defaults
        ld a,$ff
        or a
        ret

;--------------------------------------------------------------------------------------
; next_frame: call once per frame. Waits for the last line of the frame, so registers
; written right after it change outside the picture. Returns Z = go on, NZ = quit.
;--------------------------------------------------------------------------------------
next_frame:
        call wait_vrt
        ld hl,(frame)
        inc hl
        ld (frame),hl
        ld de,(freeze_at)
        ld a,d
        or e
        jr z,nf_key                     ; no freeze wanted
        or a
        sbc hl,de
        jr nz,nf_key
        call kjt_wait_key_press         ; frozen: LineCop, sprites, bitmap keep showing
        or 1
        ret
nf_key: call kjt_get_key                ; A = scancode, 0 = none
        or a
        ret

; Status bit 0 (VRT) is 1 during the last line of the frame.
wait_vrt:
        in a,(sys_vreg_read)
        rrca
        jr c,wait_vrt                   ; still in the line of the previous call
wv_2:   in a,(sys_vreg_read)
        rrca
        jr nc,wv_2
        ret

; Status bit 4: blitter or line draw busy.
wait_blit:
        in a,(sys_vreg_read)
        and %00010000
        jr nz,wait_blit
        ret

;--------------------------------------------------------------------------------------
; set_window: B = Y start / stop, C = X start / stop (guide 5.2).
; $5A / $8C = 320 x 200, centred: line counter 40-239, pixel counter 128-447.
;--------------------------------------------------------------------------------------
set_window:
        xor a
        ld (vreg_rasthi),a              ; bit 2 = 0: the next write is the Y pair
        ld a,b
        ld (vreg_window_size),a
        ld a,%00000100
        ld (vreg_rasthi),a              ; bit 2 = 1: the next write is the X pair
        ld a,c
        ld (vreg_window_size),a
        ret

;--------------------------------------------------------------------------------------
; CPU access to video RAM: an 8KB page appears at $2000-$3FFF, on top of FLOS.
; NO KERNAL CALLS between vram_on and vram_off. (FLOS's interrupt code is below $2000.)
;--------------------------------------------------------------------------------------
vram_on:
        in a,(sys_mem_select)
        or %01000000
        out (sys_mem_select),a
        ret
vram_off:
        in a,(sys_mem_select)
        and %10111111
        out (sys_mem_select),a
        ret

; vram_ptr: A:HL = VRAM address (A = bits 18:16) -> page selected, HL = $2000-$3FFF.
vram_ptr:
        add a,a
        add a,a
        add a,a                         ; bits 18:16 -> page bits 5:3
        ld b,a
        ld a,h
        rlca
        rlca
        rlca
        and 7                           ; address bits 15:13 -> page bits 2:0
        or b
        ld (vreg_vidpage),a
        ld a,h
        and $1f
        or video_base/256
        ld h,a
        ret

; Writing a long run of bytes: vs_start (A = first 8KB page), then vs_put for each byte.
; HL is the pointer; vs_put moves to the next page at the end of the window.
vs_start:
        ld (vs_page),a
        ld (vreg_vidpage),a
        ld hl,video_base
        ret
vs_put: ld (hl),a
        inc hl
        ld a,h
        cp video_base/256+$20
        ret nz
        ld a,(vs_page)
        inc a
        jr vs_start

; vram_fill: A = first 8KB page, B = number of pages, C = value.
vram_fill:
        push af
        call vram_on
        pop af
vf_page:
        ld (vreg_vidpage),a
        push af
        push bc
        ld hl,video_base
        ld de,video_base+1
        ld (hl),c
        ld bc,$1fff
        ldir
        pop bc
        pop af
        inc a
        djnz vf_page
        jp vram_off

;--------------------------------------------------------------------------------------
; CPU access to sprite RAM: WRITES to $1000-$1FFF go to a 4KB sprite RAM page (A = 0-31).
; Interrupts are off meanwhile.
;--------------------------------------------------------------------------------------
sprram_on:
        di
        or $80                          ; bit 7 = 1: sprite page
        ld (vreg_vidpage),a
        in a,(sys_mem_select)
        or %10000000
        out (sys_mem_select),a
        ret
sprram_off:
        in a,(sys_mem_select)
        and %01111111
        out (sys_mem_select),a
        ei
        ret

;--------------------------------------------------------------------------------------
; Maths unit as a sine calculator: table = sin * 16384, multiplier = amplitude;
; the unit returns table * multiplier / 16384.
;--------------------------------------------------------------------------------------
load_sine:
        ld hl,sine_words
        ld de,mult_table
        ld bc,512
        ldir
        ret

; sine: A = angle (256 = full circle), HL = amplitude -> HL = amplitude * sin(angle)
sine:   ld (mult_index),a
        ld (mult_write),hl
        ld hl,(mult_read)
        ret

;--------------------------------------------------------------------------------------
; rainbow: palette entries 1-255 = a cyclic rainbow, entry 0 (border, background) = black
;--------------------------------------------------------------------------------------
rainbow:
        ld hl,palette
rainbow_to:                             ; the same to a table at HL
        ld c,0
rb_1:   ld a,c
        add a,85                        ; green, a third of the circle away from red
        call rb_tri
        rlca
        rlca
        rlca
        rlca
        ld b,a
        ld a,c
        add a,170                       ; blue
        call rb_tri
        or b
        ld (hl),a                       ; low byte: green, blue
        inc hl
        ld a,c
        call rb_tri
        ld (hl),a                       ; high byte: red
        inc hl
        inc c
        jr nz,rb_1
        ld hl,0
        ld (palette),hl
        ret
rb_tri: bit 7,a                         ; triangle wave 0..15..0
        jr z,rb_2
        cpl
rb_2:   rrca
        rrca
        rrca
        and 15
        ret

;--------------------------------------------------------------------------------------
frame      dw 0                         ; frames shown so far
freeze_at  dw 0                         ; 0 = never
vs_page    db 0
sine_words:
        include "sine.inc"

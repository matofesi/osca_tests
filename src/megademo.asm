; MEGADEMO - everything together: 6 parts of 9 seconds, then from the start again.
; test frames: 100,1100,2090,30b0,4100,5048,010
;
; Parts:  0 flipping card (LineCop: one bitmap address per line)
;         1 plasma (wide pixels, repeated lines, double-buffered LineCop programs)
;         2 solid cube (line draw, flood fill)
;         3 160 dots that change shape (maths unit)
;         4 twister (one bitmap address per line)
;         5 wireframe objects (line draw, maths unit)
; Always: - a scroller of 21 sprites in FLOS's font, on level 1: in front of everything
;         - 36 star sprites on level 0. The priority registers put all bitmap colours from
;           16 up in front of them: the stars fly BEHIND the objects (see SPRPRIO)
;         - parts 2, 3, 5: colour 0 changes every 6 lines (LineCop), also in the border
;         - fading between the parts: palette and LineCop colours
;
; You should see: all parts at a smooth 50 frames per second, without a stop of the
; scroller when the part changes; text and stars clean all the time.
;
; A hex argument freezes a frame, like in the other programs, and its first digit is the
; part to start with: MEGADEMO 3000 starts with part 3, MEGADEMO 3100 freezes it at $100.
;
; How it is organised: everything that takes time is prepared before the start. Every part
; has 3 routines: start (screen is black), draw (calculate the next frame, any time), show
; (after next_frame: only quick register writes).

        include "osca.inc"
        include "blitmac.asm"
        org $5000

part_len equ 448

; VRAM: $00000 page A, $10000 FLOS's screen (kept), $20000-$3FFFF twister, $40000 card,
;       $50000 page B, $60000 empty line, $64000 / $68000 plasma pages
page_xor equ 5
solid_mul equ 16
bar_msb equ 2
card_msb equ 4
card_base equ 16
empty_msb equ 6
plasma_page equ 50
plasma_all equ 0

; System RAM: program from $5000, buffers from $9800 (FLOS bank 0)
buffers equ $9800
stretch_list equ $9800                  ; 2404 bytes
plasma_lists equ $a400                  ; $800
waves   equ $ac00                       ; $200
rot_persp equ $ae00                     ; $200
dots_y  equ $b000                       ; $200
band_list equ $b200                     ; 300 bytes
spr_buf equ $b400                       ; 228
colours equ $b500                       ; 512: palette of the part at full brightness
fade_tab equ $b700                      ; 256
dots_out equ $b800                      ; 640
dots_cur equ $bc00                      ; 960
dots_all equ $c000                      ; 3840
wire_pts equ $d000                      ; 360
wire_out equ $d200                      ; 240
font_buf equ $d400                      ; $800

bands_n equ 36                          ; colour bands, 6 lines each

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,palette                   ; black while preparing
        ld b,0
bk_1:   ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        djnz bk_1

        ld a,(freeze_at+1)              ; first digit of the argument: part
        rrca
        rrca
        rrca
        rrca
        and 7
        cp 6
        jr c,ar_1
        xor a
ar_1:   ld (part),a
        ld a,(freeze_at+1)
        and 15
        ld (freeze_at+1),a

        call scroll_init
        call rot3d_init
        call dots_init
        call page_clear
        ld a,empty_msb*8
        ld bc,1*256
        call vram_fill
        call draw_bar
        call draw_card
        call stretch_build
        call plasma_init
        call build_bands
        ld hl,priority_registers        ; group 0 (colours 0-15) behind the stars, all
        ld (hl),0                       ; others between stars and text
        ld b,15
pr_1:   inc hl
        ld (hl),%01
        djnz pr_1
        ld hl,text_colours
        ld de,palette+240*2
        ld bc,32
        ldir
        ld a,$80
        ld (linecop_addr2),a

        call start_part
main:   call draw                       ; the part's next picture
        call scroll_calc
        call next_frame
        jr nz,quit
        call show
        call scroll_show
        ld a,%00000011                  ; sprites on, with priorities
        ld (vreg_sprctrl),a
        call fade
        ld hl,(part_t)
        inc hl
        ld (part_t),hl
        ld de,part_len
        or a
        sbc hl,de
        jr nz,main
        ld a,(part)
        inc a
        cp 6
        jr nz,ma_1
        xor a
ma_1:   ld (part),a
        call start_part
        jr main

quit:   ld hl,priority_registers        ; as it was
        ld b,16
qu_1:   ld (hl),0
        inc hl
        djnz qu_1
        call osca_exit
        xor a
        ret

part    db 0
part_t  dw 0
draw:   jp 0                            ; addresses are filled in by start_part
show:   jp 0

;--------------------------------------------------------------------------------------
; start_part: the screen is black (faded out). Neutral settings, then the part's own.
;--------------------------------------------------------------------------------------
start_part:
        xor a
        ld (linecop_addr0),a
        ld a,%00000100
        ld (vreg_vidctrl),a
        xor a
        ld (vreg_yhws_bplcount),a
        ld (bitplane_modulo),a
        ld hl,0
        ld (bitplane0a_loc),hl
        ld (part_t),hl
        ld a,1
        ld (stars_on),a
        ld hl,colours                   ; colours: black, stars
        ld de,colours+1
        ld (hl),0
        ld bc,511
        ldir
        ld hl,star_colours
        ld de,colours+2
        ld bc,6
        ldir
        ld a,(part)
        add a,a
        ld l,a
        add a,a
        add a,l                         ; * 6
        ld l,a
        ld h,0
        ld de,parts
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push de
        ld de,draw+1
        ldi
        ldi
        ld de,show+1
        ldi
        ldi
        ret                             ; jump to the start routine

parts   dw card_start,card_draw,no_show
        dw plasma_start,plasma,plasma_show
        dw cube_start,cube_draw,cube_show
        dw dots_start,dots_next,page_show
        dw twist_start,twister,no_show
        dw wire_start,wire_next,page_show
no_show ret

star_colours dw $0446,$0889,$0ddf
text_colours dw 0,$0000,$0fff,$0ffc,$0ff9,$0ff6,$0fe3,$0fc2,$0fa1,$0f80,$0f60,$0e40,$0d20
        dw $0c10,$0b02,$0a04

;---- part 0: card, part 4: twister ----------------------------------------------------
card_start:
        ld hl,$0148
        ld (colours+17*2),hl
        ld hl,$026b
        ld (colours+18*2),hl
        ld hl,$0fff
        ld (colours+31*2),hl
        call card_draw
        jr stretch_on
twist_start:
        ld hl,colours+32
        call bar_colours
        call twister
stretch_on:
        ld a,$ff
        ld (bitplane_modulo),a
        ld a,stretch_list/256
linecop_on:
        ld (linecop_addr1),a
        ld a,1
        ld (linecop_addr0),a
        ret
card_draw:                              ; hanging upside down at the start of the fade
        jp card

;---- part 1: plasma -------------------------------------------------------------------
plasma_start:
        ld hl,colours                   ; the rainbow writes colours 0-255
        call rainbow_to
        ld hl,0
        ld (colours),hl
        xor a                           ; (the picture uses colours 2-238: no stars)
        ld (stars_on),a
        call plasma_mode
        call plasma
        call plasma_show
        ld a,(page)
        add a,a
        add a,a
        add a,plasma_lists/256
        jr linecop_on

;---- part 2: cube ---------------------------------------------------------------------
cube_start:
        call solid_init
        ld hl,bands_blue
        call set_bands
        call cube_draw
        call wait_vrt
        call cube_show
        ld a,%11000000                  ; chunky + flood
        jr page_on
cube_draw:
        call draw_cube
        jp wait_blit
cube_show:
        call page_show
        ld hl,shades                    ; faces 1-6 = colours 16, 32... 96
        ld de,colours+32
        ld b,6
cu_1:   ldi
        ldi
        push hl
        ld hl,30
        add hl,de
        ex de,hl
        pop hl
        inc bc                          ; (LDI counted them)
        inc bc
        djnz cu_1
        ld a,(level)                    ; not fading: straight into the palette
        cp 16
        ret nz
        ld hl,shades
        ld de,palette+32
        ld b,6
cu_2:   ldi
        ldi
        push hl
        ld hl,30
        add hl,de
        ex de,hl
        pop hl
        inc bc
        inc bc
        djnz cu_2
        ret

; A page on the screen, with colour bands behind it. A = vidctrl
page_on:
        push af
        ld a,band_list/256
        call linecop_on
        pop af
        ld (vreg_vidctrl),a
        ret

;---- part 3: dots ---------------------------------------------------------------------
dots_start:
        call rot3d_colours
        ld hl,bands_green
        call set_bands
        ld a,16384/256
        ld (rot_size+1),a
        ld hl,dots_all                  ; first shape
        ld de,dots_cur
        ld bc,dots_sz
        ldir
        call dots_next
        call wait_vrt
        call page_show
        ld a,%10000000
        jr page_on
dots_next:
        ld hl,(part_t)                  ; 4 shapes, 112 frames each
        ld a,255
        ld de,112
dn_1:   inc a
        or a
        sbc hl,de
        jr nc,dn_1
        ld b,a
        ld hl,(part_t)                  ; no time for morphing during the fades: there the
        ld de,34                        ; shape is complete anyway
        sbc hl,de                       ; (carry is set here: 1 less, no matter)
        ld de,part_len-34-36
        or a
        sbc hl,de
        ld a,b
        call c,dots_morph
        call turn
        jp dots_draw

turn:   ld hl,rot_ay
        inc (hl)
        ld hl,rot_ax
        inc (hl)
        inc (hl)
        ld a,(frame)
        and 1
        ld hl,rot_az
        add a,(hl)
        ld (hl),a
        ret

; Colours 16-79: from dark to white, for dots (all 64) and lines (first 16)
rot3d_colours:
        ld hl,colours+32
        ld c,0
rc_1:   ld a,c
        srl a
        srl a
        srl a
        add a,7
        rlca
        rlca
        rlca
        rlca
        ld b,a                          ; green 7-14
        ld a,c
        sub 32
        jr nc,rc_2
        xor a
rc_2:   srl a
        or b
        ld (hl),a                       ; blue 0-15
        inc hl
        ld a,c
        srl a
        srl a
        ld (hl),a                       ; red 0-15
        inc hl
        inc c
        bit 6,c
        jr z,rc_1
        ret

;---- part 5: wire ---------------------------------------------------------------------
wire_start:
        ld hl,colours+32                ; 16 levels of orange to white
        ld c,0
ws_1:   ld a,c
        rlca
        rlca
        rlca
        rlca
        ld b,a
        ld a,c
        srl a
        or b
        ld (hl),a
        inc hl
        ld a,c
        add a,5
        cp 16
        jr c,ws_2
        ld a,15
ws_2:   ld (hl),a
        inc hl
        inc c
        bit 4,c
        jr z,ws_1
        ld hl,bands_red
        call set_bands
        call line_init                  ; the cube has changed the line draw's table
        ld a,255
        ld (wire_now),a
        call wire_next
        call wait_vrt
        call page_show
        ld a,%10000000
        jp page_on

wire_next:                              ; 4 objects, 112 frames each
        ld hl,(part_t)
        ld a,255
        ld de,112
wn_1:   inc a
        or a
        sbc hl,de
        jr nc,wn_1
        add hl,de
        and 3
        push hl
        ld hl,wire_now
        cp (hl)
        jr z,wn_2
        ld (hl),a
        add a,a
        ld e,a
        ld d,0
        ld hl,objects
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call wire_select
wn_2:   pop hl                          ; L = 0-111: 16 frames in, 16 out
        ld a,l
        cp 16
        jr c,wn_3
        ld a,111
        sub l
        cp 16
        jr c,wn_3
        ld a,16
wn_3:   add a,a
        add a,a
        ld h,a
        ld l,0
        ld (rot_size),hl
        call turn
        call wire_draw
        jp wait_blit
wire_now db 0
objects dw obj_logo,obj_ico,obj_hyper,obj_torus

;--------------------------------------------------------------------------------------
; Colour bands: a LineCop program that changes colour 0 every 6 lines, from line 32
; Per band 8 bytes: wait, select colour 0, low byte, high byte
;--------------------------------------------------------------------------------------
build_bands:
        ld hl,band_list
        ld b,bands_n
        ld c,32
bb_1:   ld (hl),c
        inc hl
        ld (hl),$c0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$80
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$40
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld a,c
        add a,6
        ld c,a
        djnz bb_1
        ld (hl),c                       ; and black below
        inc hl
        ld (hl),$c0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$80
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$40
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),$ff
        inc hl
        ld (hl),$c1
        ret
set_bands:                              ; HL = table of 9 colours, 4 bands each
        ld (bands),hl
        ret
bands   dw bands_blue
bands_blue  dw $001,$002,$003,$004,$005,$106,$207,$308,$409
bands_green dw $001,$002,$012,$013,$023,$024,$034,$035,$045
bands_red   dw $100,$101,$201,$202,$302,$303,$403,$404,$504

;--------------------------------------------------------------------------------------
; fade: brightness 0-16 by the time in the part, a new level every 2 frames. Nothing to do
; in the middle of a part. Fast, because it comes on top of everything else:
;   even frames: a table with the faded value of each byte GB (it also works for 0R), the
;                colour bands and 60 colours
;   odd frames:  the other 180 colours (0-239 in all: the text stays)
;--------------------------------------------------------------------------------------
fade:   ld hl,(part_t)
        ld a,h
        or a
        jr nz,fd_1
        ld a,l
        srl a                           ; the first 34 frames
        cp 17
        ret nc
        jr fd_2
fd_1:   ex de,hl
        ld hl,part_len-1
        or a
        sbc hl,de                       ; frames left
        ld a,h
        or a
        ret nz
        ld a,l
        srl a
        cp 17
        ret nc
fd_2:   ld (level),a
        ld a,(part_t)
        rrca
        jr c,fd_odd

        ld a,(level)                    ; 16 levels: c * level / 16, as 0G and G0
        ld e,a
        ld hl,levels
        ld d,0
        ld b,16
fd_3:   ld a,d
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (hl),a
        inc hl
        ld a,d
        add a,e
        ld d,a
        djnz fd_3
        ld hl,fade_tab
        ld de,levels
        ld c,16
fd_4:   ld a,(de)                       ; high digit
        inc de
        push de
        rlca
        rlca
        rlca
        rlca
        ld ixl,a
        ld de,levels
        ld b,16
fd_5:   ld a,(de)                       ; low digit
        inc e
        or ixl
        ld (hl),a
        inc l
        djnz fd_5
        pop de
        dec c
        jr nz,fd_4

        ld de,(bands)                   ; 9 colours -> 36 bands
        ld hl,band_list+4
        ld c,9
fd_6:   push bc
        ld a,(de)
        inc de
        push de
        ld e,a
        ld d,fade_tab/256
        ld a,(de)
        ld c,a                          ; C = GB
        pop de
        ld a,(de)
        inc de
        push de
        ld e,a
        ld d,fade_tab/256
        ld a,(de)                       ; A = 0R
        ld b,4
        ld de,6
fd_7:   ld (hl),c
        inc hl
        inc hl
        ld (hl),a
        add hl,de
        djnz fd_7
        pop de
        pop bc
        dec c
        jr nz,fd_6

        ld bc,colours
        ld de,palette
        ld a,60
        jr fd_8
fd_odd: ld bc,colours+120
        ld de,palette+120
        ld a,180
fd_8:   ld ixl,a
        ld h,fade_tab/256
fd_9:   ld a,(bc)
        inc bc
        ld l,a
        ld a,(hl)
        ld (de),a
        inc de
        ld a,(bc)
        inc bc
        ld l,a
        ld a,(hl)
        ld (de),a
        inc de
        dec ixl
        jr nz,fd_9
        ret
level   db 0
        ds (0-$) and 15                 ; (one page: only E changes)
levels  ds 16

scroll_text:
        db "                     HELLO FROM OSCA!   "
        db "THIS IS A Z80 WITH A LOT OF FRIENDS: SPRITES, LINECOP, BLITTER, LINE DRAW "
        db "AND A MATHS UNIT ...   ALL PARTS RUN AT 50 FRAMES PER SECOND, STARTED FROM FLOS.   "
        db "EVERY EFFECT HAS ITS OWN LITTLE PROGRAM THAT EXPLAINS HOW IT WORKS.   "
        db "OSCA AND FLOS BY PHIL RUSTON ...   PRESS ANY KEY TO GO BACK TO FLOS.   ",0

        include "scroller.asm"
        include "stretch.asm"
        include "plasmafx.asm"
        include "rot3d.asm"
        include "dots.asm"
        include "wire.asm"
        include "line.asm"
        include "blit.asm"
        include "common.asm"
        include "objects.inc"
        include "page3d.asm"
        include "solid.asm"

        if $ > buffers
        error "program runs into the buffers"
        endif

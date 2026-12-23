; INTLACE - hardware probe: interlace, in normal and in hi-res mode. TV output only.
; test frames: 1,2,3,4
;
; Space = next mode, Esc = end. "INTLACE 2" starts with mode 2 (then any key ends).
;   mode 1: 320 x 200                       mode 3: 640 x 200 (hi-res)
;   mode 2: 320 x 400, interlace            mode 4: 640 x 400 (hi-res), interlace
; Interlace is bit 2 of vreg_ext_vidctrl ($20C), hi-res is bit 3. Nothing else differs
; between modes 1 and 2, or 3 and 4, except that with interlace each field shows its own half
; of the lines. No LineCop, no sprites, no blitter.
;
; You should see: still grey rings and a text box in all four modes. With interlace:
;   - the screen stands still (on OSCA on Tang with HDMI it rolled, 2026-12-23)
;   - the rings are smoother. Edges like saw teeth = the two fields are swapped
;   - field order at the top edge: a red line, and just BELOW it a green one. If green is
;     above red, the fields are swapped. (Without interlace there is only the red line.)
;
; The text box shows how many lines each field really has: the program counts how often it
; can read the status register from one VRT to the next. Mode 1 is taken as 312 lines at the
; start. The manual says: 312 without interlace, 312 and 313 in turn with it. The results
; are printed again at the end, in FLOS.

        include "osca.inc"
        org $5000

font_buf equ $8000                      ; 2KB: copy of FLOS's font (FLOS bank 0)
line_b  equ 320                         ; bytes per picture line in both pictures
; Pictures of 400 lines: VRAM $20000 (320 pixels wide), $40000 (640 pixels wide)
c_box   equ 8                           ; colours 0-7: rings
c_text  equ 9
c_red   equ 10
c_green equ 11
box_x   equ 16                          ; in bytes; a character is 8 bytes wide in both modes
box_y   equ 288                         ; in picture lines; a character is 16 lines high
box_w   equ 288
box_h   equ 96
loops   equ 30                          ; turns of the loop in "measure" per line

        push hl
        ld hl,t_wait
        call kjt_print_string
        pop hl
        call osca_init
        ld hl,(freeze_at)               ; argument 1-4: first mode
        ld a,h
        or a
        jr nz,st_1
        ld a,l
        dec a
        cp 4
        jr nc,st_1
        ld (mode),a
        ld a,1
        ld (one_mode),a
st_1:   ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        ld hl,colours
        ld de,palette
        ld bc,24
        ldir
        call get_font
        xor a
        call draw_picture
        ld a,1
        call draw_picture
        ld a,line_b/2                   ; skip every second line (in words)
        ld (bitplane_modulo),a

        ld b,8                          ; calibrate: normal frames = 312 lines
        call wait_vrt
ca_1:   push bc
        call measure
        call field
        ld de,(normal)                  ; the highest count is right (see "store")
        or a
        sbc hl,de
        jr c,ca_2
        ld hl,(me_n)
        ld (normal),hl
ca_2:   pop bc
        djnz ca_1

new_mode:
        call show_text
        call wait_vrt
        ld a,(mode)
        call get_mode                   ; IX -> description
        ld a,(ix+1)
        ld (bitplane0a_loc+2),a
        ld a,(ix+0)
        ld (vreg_ext_vidctrl),a
        ld a,%10000000                  ; chunky, video on
        ld (vreg_vidctrl),a
        call field
        ld b,3                          ; let the first fields pass
nm_1:   push bc
        call wait_vrt
        call field
        pop bc
        djnz nm_1

; Three frames: measure two (both fields), then show the numbers and look at the keys.
main:   call measure
        call field
        ld hl,(me_n)
        ld a,(me_a)
        push hl
        push af
        call measure
        call field
        ld hl,(me_n)
        ld a,(me_a)
        call store
        pop af
        pop hl
        call store
        call show_lines
        call kjt_get_key
        push af
        call wait_vrt
        call field
        pop af
        or a
        jr z,main
        ld b,a
        ld a,(one_mode)
        or a
        jr nz,quit
        ld a,b
        cp $76                          ; Esc
        jr z,quit
        cp $29                          ; Space
        jr nz,main
        ld a,(mode)
        inc a
        and 3
        ld (mode),a
        jr new_mode

quit:   call osca_exit
        ld hl,t_result                  ; the measured lines of all modes that were shown
        call kjt_print_string
        ld de,results
        ld b,4
        ld ix,modes
qu_1:   push bc
        ld l,(ix+2)                     ; title
        ld h,(ix+3)
        call print
        call print_result               ; field 0
        call print_result               ; field 1
        ld hl,t_newline
        call print
        ld bc,4
        add ix,bc
        pop bc
        djnz qu_1
        xor a
        ret
print_result:
        ld hl,t_space
        call print
        ld h,d
        ld l,e
        call print
        inc de
        inc de
        inc de
        inc de
        ret
print:  push de
        push ix
        call kjt_print_string
        pop ix
        pop de
        ret

;--------------------------------------------------------------------------------------
; field: call in the last line of a field. Sets the start address for the OTHER field,
; which comes next. Status bit 7 = the field being shown (1 = long).
;--------------------------------------------------------------------------------------
field:  ld hl,0                         ; lines 0, 2, 4...
        ld a,(mode)
        rrca
        jr nc,fi_1                      ; modes 1, 3: always these
        in a,(sys_vreg_read)
        rlca
        jr c,fi_1                       ; long now, short next: lines 0, 2, 4...
        ld hl,line_b                    ; short now, long next: lines 1, 3, 5...
fi_1:   ld (bitplane0a_loc),hl
        ret

;--------------------------------------------------------------------------------------
; measure: call in the last line of a field. Waits for the last line of the next one.
; HL = number of loop turns, A bit 6 = that field's status bit 7.
; Both loops take 33 clocks per turn; the sound DMA takes about 20 clocks per line.
;--------------------------------------------------------------------------------------
measure:
        ld hl,0
me_1:   in a,(sys_vreg_read)
        inc hl
        rrca
        jr c,me_1
me_2:   in a,(sys_vreg_read)
        inc hl
        rrca
        jr nc,me_2
        ld (me_a),a
        ld (me_n),hl
        ret
me_a    db 0
me_n    dw 0

; store: HL, A = result of "measure". Lines = 312 + (turns - normal) / turns per line, as
; text. A key press takes time away (FLOS's interrupt), so a count can be too low, but
; never too high: only a higher result than before is kept.
store:  ld (me_a),a
        ld de,(normal)
        or a
        sbc hl,de
        ld de,loops/2+10*loops          ; + 1/2 to round, + 10 lines to stay positive
        add hl,de
        ld c,0-1
        ld de,loops
        or a
so_1:   inc c
        sbc hl,de
        jr nc,so_1
        ld a,c                          ; lines - 302
        cp 98
        jr c,so_2
        ld a,97                         ; nonsense: shows 399
so_2:   add a,2                         ; lines - 300
        ld bc,$2f0a
so_3:   inc b
        sub c
        jr nc,so_3
        add a,$3a
        ld c,a                          ; B, C = tens and ones
        ld a,(mode)                     ; place in the results: mode * 8, + 4 for field 1
        add a,a
        add a,a
        add a,a
        ld l,a
        ld a,(me_a)
        and %01000000
        rrca
        rrca
        rrca
        rrca
        add a,l
        ld l,a
        ld h,0
        ld de,results
        add hl,de
        inc hl                          ; old tens and ones ("-" is lower than "0")
        ld a,(hl)
        cp b
        jr c,so_4
        ret nz
        inc hl
        ld a,(hl)
        dec hl
        cp c
        ret nc
so_4:   dec hl
        ld (hl),"3"
        inc hl
        ld (hl),b
        inc hl
        ld (hl),c
        ret

;--------------------------------------------------------------------------------------
; Text. Every byte is one pixel (320) or two (640), so both pictures use the same code.
;--------------------------------------------------------------------------------------
get_mode:                               ; A = mode -> IX = its 4 bytes
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld ix,modes
        add ix,de
        ret

show_text:
        ld a,(mode)
        call get_mode
        ld a,(ix+1)
        ld (pic),a
        ld l,(ix+2)
        ld h,(ix+3)
        ld de,box_y+8
        call text
        ld hl,t_lines
        ld de,box_y+8+20
        call text
        ld hl,t_top
        ld a,(mode)
        rrca
        jr c,sh_1
        ld hl,t_top0
sh_1:   ld de,box_y+8+40
        call text
        ld hl,t_keys
        ld de,box_y+8+60
        ; continue

text:   ld bc,box_x+8                   ; HL = text, DE = picture line
text_at:
        ld (tx),bc                      ; BC = x in bytes
        ld (ty),de
        call vram_on
tt_1:   ld a,(hl)
        or a
        jp z,vram_off
        inc hl
        push hl
        call char
        pop hl
        ld bc,(tx)
        ld de,8
        ex de,hl
        add hl,bc
        ld (tx),hl
        ex de,hl
        jr tt_1

show_lines:                             ; the two results of this mode
        ld a,(mode)
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,results
        add hl,de
        push hl
        ld bc,box_x+8+17*8
        ld de,box_y+8+20
        call text_at
        pop hl
        ld a,(mode)
        rrca
        ret nc                          ; no interlace: only field 0
        ld de,4
        add hl,de
        ld bc,box_x+8+26*8
        ld de,box_y+8+20
        jr text_at

char:   ld l,a                          ; A = character, at (tx), (ty)
        ld h,font_buf/256
        ld de,(ty)
        ld b,8
ch_1:   push bc
        ld c,(hl)                       ; 8 pixels
        inc h                           ; next line of the font
        push hl
        call ch_line                    ; each font line twice
        inc de
        call ch_line
        inc de
        pop hl
        pop bc
        djnz ch_1
        ret
ch_line:                                ; C = pixels, DE = picture line
        push bc
        push de
        push bc
        ld bc,(tx)
        call line_ptr
        pop bc
        ld b,8                          ; 8 bytes never cross an 8KB page
        ld a,(pic)
        cp 4
        ld de,c_box*256+c_text          ; D = background, E = letter
        jr nz,cl_1
        ld de,c_box*17*256+c_text*17
cl_1:   ld a,d
        rlc c
        jr nc,cl_2
        ld a,e
cl_2:   ld (hl),a
        inc hl
        djnz cl_1
        pop de
        pop bc
        ret

; line_ptr: DE = picture line, BC = byte in it, (pic) = address bits 18:16 -> page, HL
line_ptr:
        ld h,d                          ; line * 64
        ld l,e
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,bc
        ld a,h                          ; + line * 256
        add a,e
        ld h,a
        ld a,(pic)
        adc a,d
        jp vram_ptr

get_font:                               ; FLOS: line y of character c at $1E800 + y * 256 + c
        call vram_on
        ld a,15
        ld (vreg_vidpage),a
        ld hl,video_base+$800
        ld de,font_buf
        ld bc,$800
        ldir
        jp vram_off

;--------------------------------------------------------------------------------------
; draw_picture: A = 0: 320 x 400, 1: 640 x 400. Rings as in HIRES: squared distance / 1024,
; here as 8 greys up and down. x and y count in 640 x 400 pixels in both pictures.
;--------------------------------------------------------------------------------------
draw_picture:
        ld (dr_hi),a
        inc a
        add a,a                         ; 2 or 4
        ld (pic),a
        call vram_on
        ld a,(pic)
        add a,a
        add a,a
        add a,a
        call vs_start
        exx
        ld hl,$2c40                     ; 320^2 + 200^2 = $22C40, 16 bits are enough
        ld (dr_line),hl
        ld hl,0-2*200+1
        ld (dr_step),hl
        ld bc,400
dr_1:   push bc
        ld hl,(dr_line)
        ld de,0-2*320+1
        ld bc,line_b
dr_2:   call dr_ring                    ; left pixel
        ld (dr_left),a
        call dr_ring                    ; right pixel
        push bc
        ld b,a
        ld a,(dr_hi)
        or a
        ld a,(dr_left)
        jr z,dr_3                       ; 320: one pixel per byte, the left one
        add a,a
        add a,a
        add a,a
        add a,a
        or b
dr_3:   pop bc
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

        ld de,0                         ; field markers: line 0 red, line 1 green
        ld a,c_red
        call dr_mark
        ld de,1
        ld a,c_green
        call dr_mark
        ld de,box_y                     ; text box
        ld b,box_h
dr_4:   push bc
        push de
        ld a,c_box
        ld hl,box_w
        ld bc,box_x
        call dr_bar
        pop de
        inc de
        pop bc
        djnz dr_4
        jp vram_off

dr_mark:
        ld hl,line_b
        ld bc,0
dr_bar: ld (dr_n),hl                    ; A = colour, DE = line, BC = x, HL = bytes
        ld l,a
        ld a,(dr_hi)
        or a
        ld a,l
        jr z,db_1
        add a,a                         ; two pixels
        add a,a
        add a,a
        add a,a
        or l
db_1:   ld (dr_left),a
db_2:   push bc                         ; 8 bytes at a time: never cross a page
        push de
        call line_ptr
        ld b,8
        ld a,(dr_left)
db_3:   ld (hl),a
        inc hl
        djnz db_3
        pop de
        pop bc
        ld hl,8
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(dr_n)
        push bc
        ld bc,8
        or a
        sbc hl,bc
        pop bc
        ld (dr_n),hl
        jr nz,db_2
        ret

dr_ring:                                ; HL = squared distance -> A = 0-7, next x
        ld a,h
        rrca
        rrca
        and 15
        cp 8
        jr c,dn_1
        xor 15
dn_1:   add hl,de
        inc de
        inc de
        ret
dr_hi   db 0
dr_left db 0
dr_n    dw 0
dr_line dw 0
dr_step dw 0

;--------------------------------------------------------------------------------------
colours dw $000,$222,$444,$666,$888,$aaa,$ccc,$eee      ; rings
        dw $003,$ff0,$f00,$0f0                          ; box, text, red, green
; vreg_ext_vidctrl, picture (address bits 18:16), title
modes   db %0000,2
        dw t_1
        db %0100,2
        dw t_2
        db %1000,4
        dw t_3
        db %1100,4
        dw t_4
; same lengths: the new text covers the old one
t_1     db "1: 320 X 200, INTERLACE OFF",0
t_2     db "2: 320 X 400, INTERLACE ON ",0
t_3     db "3: 640 X 200, INTERLACE OFF",0
t_4     db "4: 640 X 400, INTERLACE ON ",0
t_lines db "LINES: FIELD 0 = ---  1 = ---",0
t_top   db "TOP: RED LINE ABOVE GREEN",0
t_top0  db "TOP: ONLY A RED LINE     ",0
t_keys  db "SPACE: NEXT MODE   ESC: END",0
t_wait  db "Drawing, about 5 seconds...",11,0

mode    db 0
one_mode db 0
normal  dw 0
pic     db 0
tx      dw 0
ty      dw 0
results db "---",0,"---",0,"---",0,"---",0
        db "---",0,"---",0,"---",0,"---",0
t_result db "INTLACE: lines in field 0 and 1",11,0
t_space db "  ",0
t_newline db 11,0

        include "common.asm"

; MATHS - the maths assist unit: result = table[index] * multiplier / 16384 (all signed).
;
; Shows:  - look-up:  multiplier 16384 returns the table entry itself
;         - scaling:  table[0] = value, multiplier = factor * 16384
;         - plain 8 x 8 bit multiplication, using table = a * 64, multiplier = b * 256
;         - sine:     table = sin * 16384, multiplier = amplitude
;         - the same unit through I/O ports $28-$2A
;
; Test:   all 256 table entries by look-up, then 1024 pseudo-random products compared
;         with a multiplication done by the CPU, half of them through the ports. The
;         result is printed after the return to FLOS; a RED border means failure.
;
; You should see: 256 dots on a smooth closed curve that keeps turning and changes its
; shape every 128 frames. Each dot costs two sine look-ups and multiplications.

        include "osca.inc"
        org $5000

        call osca_init
        ld a,%00000100
        ld (vreg_vidctrl),a             ; video off
        ld bc,$5a8c
        call set_window
        call rainbow

        call test_lookup
        call test_unscaled
        call test_random
        ld hl,(errors)
        ld a,h
        or l
        jr z,passed
        ld hl,$0c00
        ld (palette),hl                 ; red border
passed:
        call load_sine
        xor a                           ; both pages empty: VRAM $00000 and $20000
        ld bc,8*256
        call vram_fill
        ld a,2*8
        ld bc,8*256
        call vram_fill
        ld hl,old_a                     ; "old dots" of the first two frames: address 0
        ld de,old_a+1
        ld bc,1023
        ld (hl),0
        ldir
        ld hl,0
        ld (bitplane0a_loc),hl
        xor a
        ld (bitplane0a_loc+2),a
        call wait_vrt
        ld a,%10000000
        ld (vreg_vidctrl),a             ; chunky bitmap

main:   ld a,(draw_msb)
        xor 2
        ld (draw_msb),a
        call draw_dots
        call next_frame
        jr nz,quit
        ld a,(draw_msb)
        ld (bitplane0a_loc+2),a
        jr main

quit:   call osca_exit
        ld hl,msg_pass
        ld de,(errors)
        ld a,d
        or e
        push af
        jr z,q_1
        ld hl,msg_fail
q_1:    call kjt_print_string
        pop af
        ret z
        ld a,$80                        ; silent error code: only sets FLOS's ERR
        or a
        ret
msg_pass db "MATHS: PASS",11,0
msg_fail db "MATHS: FAIL",11,0

;--------------------------------------------------------------------------------------
; Dots: x = 160 + 150 * sin(fx * i + t), y = 100 + 95 * sin(fy * i + 3t)
; The two phases must not run in the ratio fx : fy, or the dots only slide along a curve
; that stands still (2t with the shape 1,2 did exactly that).
; Each page remembers where its dots are, to wipe only those.
;--------------------------------------------------------------------------------------
draw_dots:
        ld a,(frame)                    ; the shape: bits 9:7 of the frame number
        rlca
        ld a,(frame+1)
        rla
        and 3
        add a,a
        ld e,a
        ld d,0
        ld hl,shapes
        add hl,de
        ld a,(hl)
        ld (freq_x),a
        inc hl
        ld a,(hl)
        ld (freq_y),a

        ld ix,old_a
        ld a,(draw_msb)
        or a
        jr z,dd_1
        ld ix,old_b
dd_1:   call vram_on
        push ix
        ld c,0
dd_wipe:
        ld l,(ix+0)
        ld h,(ix+1)
        inc ix
        inc ix
        ld a,(draw_msb)
        call vram_ptr
        ld (hl),0
        inc c
        jr nz,dd_wipe
        pop ix

        ld a,(frame)
        ld (angle_x),a
        ld b,a
        add a,a
        add a,b
        ld (angle_y),a
        ld c,0                          ; i
dd_dot: ld a,(freq_y)
        ld b,a
        ld a,(angle_y)
        add a,b
        ld (angle_y),a
        ld hl,95
        call sine
        ld a,l
        add a,100
        ld h,a                          ; y * 320 = y * 256 + y * 64
        ld l,0
        srl h
        rr l
        srl h
        rr l
        add a,h
        ld h,a
        ld de,160
        add hl,de
        push hl
        ld a,(freq_x)
        ld b,a
        ld a,(angle_x)
        add a,b
        ld (angle_x),a
        ld hl,150
        call sine
        pop de
        add hl,de
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        ld a,(draw_msb)
        call vram_ptr
        ld a,c
        or a
        jr nz,dd_2
        inc a                           ; colour 0 would be invisible
dd_2:   ld (hl),a
        inc c
        jr nz,dd_dot
        jp vram_off

shapes  db 1,2, 3,2, 5,4, 3,7           ; fx, fy

;--------------------------------------------------------------------------------------
; Tests
;--------------------------------------------------------------------------------------
; 256 different words in, the same 256 words out.
test_lookup:
        ld hl,$1234
        ld ix,mult_table
        ld b,0
tl_1:   call random
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        djnz tl_1
        ld hl,16384
        ld (mult_write),hl
        ld hl,$1234                     ; same seed, same sequence
        ld b,0
        ld c,0
tl_2:   call random
        ld a,c
        ld (mult_index),a
        ld de,(mult_read)
        call compare
        inc c
        djnz tl_2
        ret

; Unscaled, like the manual's example ($87 * $25)
test_unscaled:
        ld hl,$25*64
        ld (mult_table),hl
        ld hl,$87*256
        ld (mult_write),hl
        xor a
        ld (mult_index),a
        ld de,(mult_read)
; careful: $8700 is a NEGATIVE multiplier (-$7900), and so is the expected product
        ld hl,-$79*$25
        jp compare

test_random:
        ld hl,$beef
        ld bc,1024
tr_1:   push bc
        call random
        ld (val_a),hl
        call random
        ld (val_b),hl
        push hl
        ld a,c
        ld (mult_index),a
        push bc
        ld b,0                          ; table entry C
        ld hl,mult_table
        add hl,bc
        add hl,bc
        pop bc
        ld de,(val_a)
        ld (hl),e
        inc hl
        ld (hl),d
        bit 0,c
        jr z,tr_port
        ld hl,(val_b)
        ld (mult_write),hl
        ld hl,(mult_read)
        jr tr_2
tr_port:
        ld a,c
        out (sys_mult_index),a
        ld a,(val_b)
        out (sys_mult_write_lo),a
        ld a,(val_b+1)
        out (sys_mult_write_hi),a
        in a,(sys_mult_read_lo)
        ld l,a
        in a,(sys_mult_read_hi)
        ld h,a
tr_2:   push hl
        call cpu_mult                   ; HL = expected
        pop de
        call compare
        pop hl                          ; random state
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,tr_1
        ret

; compare: HL and DE must be equal
compare:
        push hl
        or a
        sbc hl,de
        pop hl
        ret z
        push hl
        ld hl,(errors)
        inc hl
        ld (errors),hl
        pop hl
        ret

; cpu_mult: HL = bits 29:14 of val_a * val_b, signed
cpu_mult:
        ld hl,(val_a)
        ld de,(val_b)
        ld a,h
        xor d
        push af                         ; S = sign of the product
        call abs_hl
        ex de,hl
        call abs_hl
        ld b,h
        ld c,l
        ld hl,0                         ; DE * BC -> DE:HL
        ld a,16
cm_1:   add hl,hl
        rl e
        rl d
        jr nc,cm_2
        add hl,bc
        jr nc,cm_2
        inc de
cm_2:   dec a
        jr nz,cm_1
        pop af
        jp p,cm_3
        xor a                           ; negate DE:HL
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ld a,0
        sbc a,e
        ld e,a
        ld a,0
        sbc a,d
        ld d,a
cm_3:   add hl,hl                       ; * 4: bits 29:14 become bits 31:16
        rl e
        rl d
        add hl,hl
        rl e
        rl d
        ex de,hl
        ret
abs_hl: bit 7,h
        ret z
        xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ret

; random: 16-bit xorshift, HL -> HL
random: ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ret

errors  dw 0
val_a   dw 0
val_b   dw 0
draw_msb db 0
freq_x  db 0
freq_y  db 0
angle_x db 0
angle_y db 0

        include "common.asm"
old_a   equ $                           ; 2 x 256 words after the program
old_b   equ $+512

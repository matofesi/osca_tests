; LINES - the hardware line draw, first tested, then shown off.
;
; Shows:  - line set-up for all 8 octants (lib/line.asm)
;         - both register sets: preparing a line while the previous one is drawn
;         - clearing a page with the blitter
;         - double buffering: draw on the hidden page, flip in the last line of the frame
;
; Test:   18 lines in all directions are drawn on a hidden page. The CPU walks each one
;         with its own Bresenham: every expected pixel must be there, the last must be
;         the end point, and nothing else may have been drawn. The result is printed
;         after the return to FLOS; while the program runs, a RED border means failure.
;
; You should see: a twisting ribbon of 48 coloured lines on black, without flicker.

        include "osca.inc"
        org $5000

count   equ 48                          ; lines per picture
test_msb equ 3                          ; test page: VRAM $30000
zero_msb equ 5                          ; 64000 zeros for clearing: VRAM $50000

        call osca_init                  ; display pages: VRAM $00000 and $20000
        call load_sine
        call line_init
        ld a,%00000100
        ld (vreg_vidctrl),a             ; video off
        ld bc,$5a8c
        call set_window
        call rainbow

        ld a,test_msb*8
        ld bc,8*256
        call vram_fill
        ld a,zero_msb*8
        ld bc,8*256
        call vram_fill

        call self_test
        ld hl,(errors)
        ld a,h
        or l
        jr z,passed
        ld hl,$0c00
        ld (palette),hl                 ; red border
passed:
        ld hl,0
        ld (bitplane0a_loc),hl
        call draw_picture               ; page 0 (draw_msb = 0)
        call wait_blit
        call wait_vrt
        xor a
        ld (bitplane0a_loc+2),a         ; show it
        ld a,%10000000
        ld (vreg_vidctrl),a             ; chunky bitmap

main:   ld a,(draw_msb)
        xor 2                           ; pages $00000 / $20000
        ld (draw_msb),a
        call draw_picture
        call wait_blit                  ; the last line must be finished
        call next_frame
        jr nz,quit
        ld a,(draw_msb)
        ld (bitplane0a_loc+2),a         ; flip: only address bits 18:16 differ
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
        ret z                           ; no error
        ld a,$80                        ; silent error code: only sets FLOS's ERR
        or a
        ret
msg_pass db "LINES: PASS",11,0
msg_fail db "LINES: FAIL",11,0

;--------------------------------------------------------------------------------------
; The ribbon: line i joins two points moving on different Lissajous curves.
;--------------------------------------------------------------------------------------
draw_picture:
        call wait_blit                  ; clear the page: copy 250 x 256 zeros
        ld hl,0
        ld (blit_src_loc),hl
        ld (blit_dst_loc),hl
        ld a,zero_msb
        ld (blit_src_msb),a
        ld a,(draw_msb)
        ld (blit_dst_msb),a
        ld (line_msb),a
        xor a
        ld (blit_src_mod),a
        ld (blit_dst_mod),a
        ld a,%01000000                  ; ascending, copy zeros too
        ld (blit_misc),a
        ld a,250-1
        ld (blit_height),a
        ld a,256-1
        ld (blit_width),a               ; go. The CPU already works on the first line.

        ld c,0                          ; i
dp_1:   push bc
        ld a,(frame)
        ld b,a                          ; B = t
        ld a,c
        add a,a
        add a,b                         ; t + 2i
        call x_of
        ld (line_x0),hl
        ld a,c
        add a,a
        add a,c
        add a,b
        add a,b                         ; 2t + 3i
        call y_of
        ld (line_y0),hl
        ld a,c
        add a,b
        add a,b
        add a,b                         ; 3t + i
        add a,90
        call x_of
        ld (line_x1),hl
        ld a,c
        add a,a
        add a,b                         ; t + 2i + 150
        add a,150
        call y_of
        ld (line_y1),hl
        ld a,c                          ; colour: 4 per line, never 0
        add a,a
        add a,a
        add a,b
        jr nz,dp_2
        inc a
dp_2:   ld (line_colour),a
        call draw_line
        pop bc
        inc c
        ld a,c
        cp count
        jr nz,dp_1
        ret

x_of:   ld hl,155                       ; 160 + 155 * sin(A): 5-315
        call sine
        ld de,160
        add hl,de
        ret
y_of:   ld hl,96                        ; 100 + 96 * sin(A): 4-196
        call sine
        ld de,100
        add hl,de
        ret

;--------------------------------------------------------------------------------------
; Self test
;--------------------------------------------------------------------------------------
self_test:
        ld a,test_msb
        ld (line_msb),a
        ld a,255
        ld (line_colour),a
        ld ix,vectors
        ld b,vector_count
st_1:   push bc
        ld l,(ix+0)
        ld h,(ix+1)
        ld (line_x0),hl
        ld l,(ix+2)
        ld h,0
        ld (line_y0),hl
        ld l,(ix+3)
        ld h,(ix+4)
        ld (line_x1),hl
        ld l,(ix+5)
        ld h,0
        ld (line_y1),hl
        call draw_line
        call wait_blit
        call vram_on
        call check_line
        call vram_off
        ld de,6
        add ix,de
        pop bc
        djnz st_1

; The check wiped each correct pixel, so now the page must be empty.
        call vram_on
        ld b,8
        ld a,test_msb*8
st_2:   ld (vreg_vidpage),a
        push af
        ld hl,video_base
st_3:   ld a,(hl)
        or a
        call nz,error
        inc hl
        ld a,h
        cp video_base/256+$20
        jr nz,st_3
        pop af
        inc a
        djnz st_2
        jp vram_off

error:  push hl
        ld hl,(errors)
        inc hl
        ld (errors),hl
        pop hl
        ret

; Software Bresenham along the line, checking and wiping the pixels.
check_line:
        ld hl,(line_x1)                 ; steps to the side and down, from the coordinates
        ld de,(line_x0)
        or a
        sbc hl,de
        ld de,1
        jp p,cl_1
        ld de,-1
cl_1:   ld (step_x),de
        ld hl,(line_y1)
        ld de,(line_y0)
        or a
        sbc hl,de
        ld de,line_w
        jp p,cl_2
        ld de,-line_w
cl_2:   ld (step_y),de
        ld hl,(line_r3)                 ; the axial step: y if steep, else x
        bit 6,h
        jr nz,cl_3
        ld de,(step_x)
cl_3:   ld (step_a),de
        ld hl,(line_start)              ; HL = address
        ld bc,(line_r0)                 ; BC = Bresenham's error term
        ld de,(line_len)
        inc de                          ; DE = pixels left
cl_pix: ld (cl_addr),hl
        push bc
        ld a,test_msb
        call vram_ptr
        ld a,(hl)
        cp 255
        call nz,error
        ld (hl),0
        pop bc
        dec de
        ld a,d
        or e
        jr z,cl_end
        push de
        ld hl,(cl_addr)
        bit 7,b
        jr z,cl_diag
        ld de,(step_a)
        add hl,de
        push hl
        ld hl,(line_r1)
        jr cl_next
cl_diag:
        ld de,(step_x)
        add hl,de
        ld de,(step_y)
        add hl,de
        push hl
        ld hl,(line_r0)
cl_next:
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        pop de
        jr cl_pix
cl_end: ld a,(line_y1)                  ; last pixel = end point?
        ld h,a
        ld l,0
        srl h
        rr l
        srl h
        rr l
        add a,h
        ld h,a
        ld de,(line_x1)
        add hl,de
        ld de,(cl_addr)
        or a
        sbc hl,de
        call nz,error
        ret

vec     macro xa,ya,xb,yb
        dw xa
        db ya
        dw xb
        db yb
        endm
vectors:
        vec 160,100,300,140             ; the 8 octants, clockwise from right-down
        vec 160,100,200,190
        vec 160,100,120,190
        vec 160,100,20,140
        vec 160,100,20,60
        vec 160,100,120,10
        vec 160,100,200,10
        vec 160,100,300,60
        vec 0,0,319,0                   ; horizontal and vertical, both ways
        vec 319,199,0,199
        vec 0,0,0,199
        vec 319,199,319,0
        vec 10,10,110,110               ; exactly 45 degrees, all four
        vec 110,10,10,110
        vec 110,110,10,10
        vec 10,110,110,10
        vec 0,0,319,199                 ; corner to corner
        vec 77,33,77,33                 ; a single pixel
vector_count equ ($-vectors)/6

errors  dw 0
draw_msb db 0
step_x  dw 0
step_y  dw 0
step_a  dw 0
cl_addr dw 0

        include "line.asm"
        include "common.asm"

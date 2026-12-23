; SPRPRIO - sprites in front of and behind the background.
;
; Shows:  - "priority interleave": the background palette is 16 groups of 16 colours, and
;           for each group a mask says whether it covers the sprites
;         - two levels: a sprite is on level 0 or 1 by bit 7 of its colours. Each group has
;           one mask bit per level
;         - "modify colour MSBs": that bit comes from the sprite's register instead of the
;           picture, so the same ball can be on both levels
;         - "fix colours low": both levels are shown with the same colours
;         - "matte": one bit turns a sprite into a silhouette (hit flash)
;
; You should see: 8 red balls circling around the wide pillar and through the thin ones.
; On the far side they pass BEHIND the three pillars, on the near side IN FRONT, while
; the wall and the floor are always behind them. Each ball flashes white for a moment on
; its way through the front.

        include "osca.inc"
        org $5000

org_x   equ 127
org_y   equ 41
count   equ 8
pillar  equ $80                         ; pillars: colours $80-$9F = groups 8 and 9

        call osca_init
        call load_sine
        ld a,%00000100
        ld (vreg_vidctrl),a
        ld bc,$5a8c
        call set_window
        call set_colours
        call draw_scene
        call make_ball

        ld hl,priority_registers        ; $280-$28F, one per colour group
        ld b,16                         ;   bit 0 = 1: in front of level 0 sprites
        ld c,0                          ;   bit 1 = 1: in front of level 1 sprites
pr_1:   ld (hl),0                       ; groups 0-7 (wall, floor): behind all sprites
        ld a,c
        cp pillar/16
        jr c,pr_2
        ld (hl),%01                     ; groups 8-15 (pillars): between the levels
pr_2:   inc hl
        inc c
        djnz pr_1

        ld hl,0
        ld (bitplane0a_loc),hl
        xor a
        ld (bitplane0a_loc+2),a
        call wait_vrt
        call place_balls
        ld a,%10000000
        ld (vreg_vidctrl),a
        ld a,%01110011                  ; fix colours low, matte, modify MSBs, interleave, on
        ld (vreg_sprctrl),a

main:   call next_frame
        jr nz,quit
        call place_balls
        jr main

quit:   call osca_exit
        xor a
        ret

;--------------------------------------------------------------------------------------
; Balls of 32 x 32 = 2 sprites, on an ellipse. sin(angle) > 0 is the near half. The far
; balls get the first registers, because higher sprite numbers are drawn on top.
;--------------------------------------------------------------------------------------
place_balls:
        ld ix,sprite_registers
        ld c,0                          ; far ones
        call pass
        ld c,1                          ; near ones
pass:   ld b,count
pa_1:   ld a,b
        rrca
        rrca
        rrca                            ; ball * 32
        ld d,a
        ld a,(frame)
        add a,d
        ld d,a                          ; D = angle
        rlca
        and 1                           ; 1 = angle 128-255 = far
        xor c
        call nz,ball
        djnz pa_1
        ret

ball:   push bc
        ld a,d
        add a,64
        ld hl,132
        call sine
        ld bc,org_x+160-16
        add hl,bc
        push hl
        ld a,d
        ld hl,45
        call sine
        ld a,l
        add a,org_y+80
        ld e,a                          ; y
        pop hl
        ; Register + 1 in this mode: 7 = level, 6 = matte, 5:4 = height in blocks
        ld a,%00100000                  ; 2 blocks = 32 lines
        bit 7,d
        jr nz,ba_1
        or %10000000                    ; near: level 1
ba_1:   ld c,a
        ld a,d                          ; angle 56-71 (nearest point): flash
        sub 56
        cp 16
        jr nc,ba_2
        set 6,c
ba_2:   ld b,0                          ; definition 0, then 2
ba_3:   ld (ix+0),l
        ld a,h
        and 1
        or c
        ld (ix+1),a
        ld (ix+2),e
        ld (ix+3),b
        push de
        ld de,16
        add hl,de
        ld de,4
        add ix,de
        pop de
        ld a,b
        add a,2
        ld b,a
        cp 4
        jr nz,ba_3
        pop bc
        ret

;--------------------------------------------------------------------------------------
make_ball:                              ; blocks 0, 1 = left half, 2, 3 = right half
        xor a
        call sprram_on
        ld hl,sprite_base
        ld b,0
mk_1:   ld c,0
mk_2:   push bc
        ld d,16
mk_3:   push de
        push hl
        ld a,16
        call dist2
        ld a,h
        or a
        ld a,0
        jr nz,mk_4
        ld a,11
        call dist2
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        cp 32
        jr c,mk_5
        ld a,31
mk_5:   ld e,a
        ld a,63
        sub e
mk_4:   pop hl
        pop de
        ld (hl),a
        inc hl
        inc b
        dec d
        jr nz,mk_3
        pop bc
        inc c
        bit 5,c
        jr z,mk_2
        ld a,b
        add a,16
        ld b,a
        cp 32
        jr nz,mk_1
        jp sprram_off

;--------------------------------------------------------------------------------------
draw_scene:
        call vram_on
        xor a
        call vs_start
        ld c,0
ds_1:   ld de,0
ds_2:   ld a,e
        ld b,40                         ; pillars: x 40-55, 128-191, 264-279
        sub b
        cp 16
        jr nc,ds_3
        bit 0,d
        jr nz,ds_3
        add a,a                         ; 16 pixels -> shades 0-31
        jr ds_pillar
ds_3:   ld a,d
        or a
        jr nz,ds_4
        ld a,e
        sub 128
        cp 64
        jr nc,ds_5
        srl a
        jr ds_pillar
ds_4:   ld a,e
        sub 264-256
        cp 16
        jr nc,ds_5
        add a,a
ds_pillar:
        or pillar
        jr ds_put
ds_5:   ld a,c
        cp 110
        jr nc,ds_floor
        and 15                          ; wall: bricks
        ld a,1
        jr z,ds_put
        ld a,c
        and 16
        add a,e
        and 31
        ld a,1
        jr z,ds_put
        inc a
        jr ds_put
ds_floor:
        sub 110                         ; floor: stripes, wider towards the bottom
        ld b,3
        cp 6
        jr c,ds_6
        inc b
        cp 18
        jr c,ds_6
        dec b
        cp 40
        jr c,ds_6
        inc b
ds_6:   ld a,b
ds_put: call vs_put
        inc de
        ld a,d
        cp 1
        jr nz,ds_2
        ld a,e
        cp 64
        jr nz,ds_2
        inc c
        ld a,c
        cp 200
        jp nz,ds_1
        jp vram_off

set_colours:
        ld hl,scene
        ld de,palette
        ld bc,10
        ldir
        ld hl,palette+32*2              ; ball: 32-63
        ld c,0
sc_1:   ld a,c
        sub 16
        jr nc,sc_2
        xor a
sc_2:   ld b,a
        rlca
        rlca
        rlca
        rlca
        or b
        ld (hl),a
        inc hl
        ld a,c
        srl a
        add a,4
        cp 16
        jr c,sc_3
        ld a,15
sc_3:   ld (hl),a
        inc hl
        inc c
        bit 5,c
        jr z,sc_1
        ld hl,$0fff                     ; matte colour 127
        ld (palette+127*2),hl
        ld hl,palette+pillar*2          ; pillars: 32 shades, brightest at a third
        ld c,0
sc_4:   ld a,c
        sub 10
        jr nc,sc_5
        neg
sc_5:   srl a
        ld b,a
        ld a,13
        sub b                           ; 13-3
        ld b,a
        rlca
        rlca
        rlca
        rlca
        or b
        dec a                           ; a little less blue
        ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        inc c
        bit 5,c
        jr z,sc_4
        ret
scene   dw $000,$312,$524,$142,$253

        include "dist2.asm"
        include "common.asm"

; made by a script: the 3 pairs of faces of a cube. Corner number = bits z y x.
; Edge number = axis * 4 + the other two bits of the corner. Offsets are ready to use:
; corners * 4 (x and y words), edges * 2 (left and right colour).
        ; axis 0, side +
        db 4,12,10, 12,28,22, 28,20,14, 20,4,18
        ; axis 0, side -
        db 0,16,16, 16,24,12, 24,8,20, 8,0,8
        ; axis 1, side +
        db 8,24,20, 24,28,6, 28,12,22, 12,8,2
        ; axis 1, side -
        db 0,4,0, 4,20,18, 20,16,4, 16,0,16
        ; axis 2, side +
        db 16,20,4, 20,28,14, 28,24,6, 24,16,12
        ; axis 2, side -
        db 0,8,8, 8,12,2, 12,4,10, 4,0,0
cube_edges ; the two corners of each edge, * 4
        db 0,4, 8,12, 16,20, 24,28
        db 0,8, 4,12, 16,24, 20,28
        db 0,16, 4,20, 8,24, 12,28

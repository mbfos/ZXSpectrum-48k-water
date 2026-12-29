;================================================================
; Liquid - drops that push and drag on each other, in a glass tank
;
; tools/liquid/liquid_model.py is the reference; this must match it
; exactly. One-pass double density relaxation (Clavet et al. 2005).
;
; Each property of the drops has its own page, so L is the drop number
; and H chooses the property. Drops stay sorted by x.
;================================================================

;================================================================
; Liquid_Init - stand the block of liquid at the left
;================================================================
Liquid_Init:
        LD      HL, Drops               ; everything else starts at zero
        LD      DE, Drops + 1
        LD      BC, 14 * 256 - 1
        LD      (HL), 0
        LDIR
        LD      HL, Start_Drops
        LD      DE, Drop_X
        LD      BC, COUNT
        LDIR
        LD      A, 255                  ; marks the end of the list
        LD      (DE), A
        LD      DE, Drop_Y
        LD      BC, COUNT
        LDIR
        LD      HL, Tops                ; nothing drawn yet
        LD      B, 32
.top
        LD      (HL), WATER_END
        INC     HL
        DJNZ    .top
        LD      HL, Buffer
        LD      DE, Buffer + 1
        LD      BC, 32 * 256 - 1
        LD      (HL), 0
        LDIR
        LD      HL, Buffer + WATER_END  ; a mark below the last line stops
        LD      B, 32                   ; the search for water
.mark
        LD      (HL), 255
        INC     H
        DJNZ    .mark
        LD      HL, Times_Low           ; 16 times a signed push
.times
        LD      A, L
        RLCA
        RLCA
        RLCA
        RLCA
        LD      C, A
        AND     0xF0
        LD      (HL), A
        INC     H
        LD      A, C
        AND     0x0F
        XOR     0x08
        SUB     0x08
        LD      (HL), A
        DEC     H
        INC     L
        JR      NZ, .times
        XOR     A
        LD      (Time), A
        LD      A, (Sways)              ; the tank waits at the left
        LD      (Offset), A
        ADD     A, WALL_1
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (Glass_1_Was), A
; Fix: both walls started in one column, so the right one's first move
; took the colour off the left one.
        LD      A, (Sways)
        ADD     A, WALL_2
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (Glass_2_Was), A
        RET

;================================================================
; Liquid_Tick - one physics update
;================================================================
Liquid_Tick:
        CALL    Sort_Drops
        CALL    Push_Drops
        CALL    Move_Drops
        LD      HL, Time
        INC     (HL)
        RET

;----------------------------------------------------------------
; Sort_Drops - insertion sort by x; nearly sorted already
;----------------------------------------------------------------
; Swap a property of drop L with the drop before, then step to another
        MACRO   SWAP pages
        LD      A, (HL)
        DEC     L
        LD      B, (HL)
        LD      (HL), A
        INC     L
        LD      (HL), B
        REPT    pages
        INC     H
        ENDR
        ENDM

Sort_Drops:
        LD      HL, Drop_X
        LD      C, COUNT - 1
.next
        LD      A, (HL)
        INC     L
        CP      (HL)
        JR      Z, .in_order
        JR      NC, .swap
.in_order
        DEC     C
        JP      NZ, .next
        RET
.swap
        LD      E, L                    ; come back here afterwards
.again
        LD      D, L
        SWAP    1                       ; x
        SWAP    2                       ; y; density is zero now
        SWAP    1                       ; pressure level
        SWAP    2                       ; speed / 128 along; push is zero
        SWAP    2                       ; and down
        SWAP    1                       ; fractions
        SWAP    1
        SWAP    1                       ; speeds
        SWAP    1
        SWAP    1
        SWAP    1
        LD      H, HIGH Drop_X
        LD      L, D
        DEC     L
        JR      Z, .placed
        LD      A, (HL)
        DEC     L
        CP      (HL)
        INC     L
        JR      C, .again
.placed
        LD      L, E
        DEC     C
        JP      NZ, .next
        RET

;----------------------------------------------------------------
; Push_Drops - visit each close pair once
;
; Drop i is held in registers and in the instructions themselves:
; B = y, IXH = push x, IYL = push y, IXL = density.
;----------------------------------------------------------------
; Handle a pair. A = |dy| * 16, E = dx, HL = Drop_Y of the other drop.
; up = 1 if the other drop is higher. The last three arguments name
; the instructions that hold drop i's level and speed. The pages of the
; properties are in the order they are needed here.
        MACRO   PAIR up, level_at, vx_at, vy_at
        OR      E
        LD      E, A                    ; E = |dy| * 16 + dx
        LD      D, HIGH Weight
        LD      A, (DE)
        OR      A
        JP      Z, Look_Again           ; just out of reach
        LD      D, A
        ADD     A, IXL                  ; density of both
        LD      IXL, A
        INC     H                       ; Drop_Den
        LD      A, (HL)
        ADD     A, D
        LD      (HL), A
        INC     H                       ; Drop_Level
        LD      A, (HL)
level_at:
        ADD     A, 0                    ; page for the pair's pressure
        LD      D, A
        INC     H                       ; Drop_VX7
        LD      A, (DE)
        SUB     (HL)                    ; friction: 1/4 of the difference
vx_at:
        ADD     A, 0
        LD      C, A                    ; C = push along x
        LD      A, IXH
        SUB     C
        LD      IXH, A
        INC     H                       ; Drop_PX
        LD      A, (HL)
        ADD     A, C
        LD      (HL), A
        INC     H                       ; Drop_VY7
        SET     4, D                    ; Push_Y is 16 pages on
        LD      A, (DE)
        IF up
        ADD     A, (HL)
vy_at:
        SUB     0
        LD      C, A                    ; C = minus the push along y
        LD      A, IYL
        ADD     A, C
        LD      IYL, A
        INC     H                       ; Drop_PY
        LD      A, (HL)
        SUB     C
        ELSE
        SUB     (HL)
vy_at:
        ADD     A, 0
        LD      C, A                    ; C = push along y
        LD      A, IYL
        SUB     C
        LD      IYL, A
        INC     H                       ; Drop_PY
        LD      A, (HL)
        ADD     A, C
        ENDIF
        LD      (HL), A
        ENDM

Push_Drops:
        LD      L, 0
        JP      Next_Drop

Drop_Done:
        LD      A, (Drop)
        LD      L, A
        LD      H, HIGH Drop_PX
        LD      A, IXH
        LD      (HL), A
        LD      H, HIGH Drop_PY
        LD      A, IYL
        LD      (HL), A
        LD      H, HIGH Drop_Den
        LD      (HL), 0                 ; ready for next time
        LD      D, HIGH Level
        LD      A, IXL
        LD      E, A
        LD      A, (DE)
        INC     H                       ; nothing needs the old level now
        LD      (HL), A
        INC     L
        LD      A, L
        CP      COUNT
        RET     Z
Next_Drop:
        LD      A, L
        LD      (Drop), A
        LD      H, HIGH Drop_X
        LD      A, (HL)
        LD      (Look_X + 1), A
        INC     H
        LD      B, (HL)
        INC     H
        LD      A, (HL)                 ; density
        LD      IXL, A
        INC     H
        LD      A, (HL)
        ADD     A, HIGH Push_X
        LD      (Down_Level + 1), A
        LD      (Up_Level + 1), A
        INC     H
        LD      A, (HL)
        LD      (Down_VX + 1), A
        LD      (Up_VX + 1), A
        INC     H
        LD      A, (HL)
        LD      IXH, A
        INC     H
        LD      A, (HL)
        LD      (Down_VY + 1), A
        LD      (Up_VY + 1), A
        INC     H
        LD      A, (HL)
        LD      IYL, A

; Look at each drop to the right until one is out of reach
Look_Again:
        LD      H, HIGH Drop_X
Look:
        INC     L
        LD      A, (HL)
Look_X:
        SUB     0
        CP      REACH
        JR      NC, Drop_Done
        LD      E, A                    ; E = dx
        INC     H
        LD      A, (HL)
        SUB     B
        JR      C, Look_Up
        CP      REACH
        JR      NC, Look_Again
        ADD     A, A
        ADD     A, A
        ADD     A, A
        ADD     A, A
Down_Pair:
        PAIR    0, Down_Level, Down_VX, Down_VY
        JP      Look_Again
Look_Up:
        CP      1 - REACH
        JR      C, Look_Again
        NEG
        ADD     A, A
        ADD     A, A
        ADD     A, A
        ADD     A, A
Up_Pair:
        PAIR    1, Up_Level, Up_VX, Up_VY
        JP      Look_Again

;----------------------------------------------------------------
; Move_Drops - apply pushes, gravity and tilt, then move
;----------------------------------------------------------------
; Slide drop L along one axis. force_at names the force instruction.
        MACRO   SLIDE push, low, speed, place, small, first, last, force_at
        LD      H, HIGH push
        LD      A, (HL)
        LD      (HL), 0
        LD      C, A                    ; DE = speed + 16 * push
        LD      B, HIGH Times_Low
        LD      A, (BC)
        LD      H, HIGH speed
        ADD     A, (HL)
        LD      E, A
        INC     B
        LD      A, (BC)
        INC     H
        ADC     A, (HL)
        LD      D, A
        EX      DE, HL
force_at:
        LD      BC, 0
        ADD     HL, BC
        LD      A, H                    ; drag: take off 1/64
        ADD     A, A
        ADD     A, A
        LD      C, A
        RLA
        SBC     A, A
        LD      B, A
        OR      A
        SBC     HL, BC
        LD      A, H                    ; limit the speed
        ADD     A, TOP_SPEED
        CP      2 * TOP_SPEED
        JR      C, .speed_ok
        BIT     7, H
        LD      HL, TOP_SPEED * 256
        JR      Z, .speed_ok
        LD      HL, -TOP_SPEED * 256
.speed_ok
        EX      DE, HL                  ; DE = speed
        LD      H, HIGH low
        LD      A, (HL)
        ADD     A, E
        LD      (HL), A
        LD      H, HIGH place
        LD      A, (HL)
        ADC     A, D
        CP      first
        JR      NC, .above
        LD      A, first
        JR      .stop
.above
        CP      last
        JR      C, .placed
        LD      A, last
.stop
        LD      DE, 0
        LD      H, HIGH low
        LD      (HL), D
        LD      H, HIGH place
.placed
        LD      (HL), A
        LD      H, HIGH speed
        LD      (HL), E
        INC     H
        LD      (HL), D
        LD      H, HIGH small           ; speed / 128, for friction
        LD      A, E
        ADD     A, A
        LD      A, D
        RLA
        LD      (HL), A
        ENDM

Move_Drops:
        LD      HL, 0                   ; no push until the tank slides
        LD      A, (Time)
        SUB     SLIDE_AT
        JR      C, .still
        LD      B, A                    ; phase = 3 * time
        ADD     A, A
        ADD     A, B
        ASSERT  PACE == 3
        LD      L, A
        LD      H, HIGH Sways
        LD      A, (HL)
        LD      (Offset), A
        LD      C, A                    ; push = 1 3/8 of the distance
        SRA     A
        SRA     A
        LD      B, A
        SRA     A
        ADD     A, B
        ADD     A, C
        LD      L, A
        RLA
        SBC     A, A
        LD      H, A
.still
        LD      (Tilt_Force + 1), HL
        LD      HL, GRAVITY
        LD      (Fall_Force + 1), HL
        LD      L, 0
        LD      A, 255
        LD      (Highest), A
Move_One:                               ; along, then down
        SLIDE   Drop_PX, Drop_XL, Drop_VX, Drop_X, Drop_VX7, LEFT, RIGHT, Tilt_Force
Move_Down:
        SLIDE   Drop_PY, Drop_YL, Drop_VY, Drop_Y, Drop_VY7, CEILING, FLOOR, Fall_Force
Move_Highest:
        LD      H, HIGH Drop_Y
        LD      A, (Highest)
        CP      (HL)
        JR      C, .not_higher
        LD      A, (HL)
        LD      (Highest), A
.not_higher
        INC     L
        LD      A, L
        CP      COUNT
        JP      NZ, Move_One
        RET

;================================================================
; Liquid_Draw - draw every drop, then copy to the screen
;
; The buffer holds one page per screen column, one byte per line, so
; INC L moves down a line and INC H moves right a column.
;================================================================
Liquid_Draw:
        LD      A, (Offset)
        LD      (.offset + 1), A
        LD      BC, Drop_X              ; C = drop
.drop
        LD      B, HIGH Drop_X
        LD      A, (BC)
.offset
        ADD     A, 0
        LD      E, A
        INC     B
        LD      A, (BC)
        SUB     RISE
        LD      D, A                    ; D = top line
        LD      A, E
        AND     7
        ADD     A, A
        ADD     A, LOW Blob_List
        LD      L, A
        LD      H, HIGH Blob_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        LD      (.call + 1), HL
        LD      A, E
        RRCA
        RRCA
        RRCA
        AND     0x1F
        ADD     A, HIGH Buffer - 1
        LD      H, A
        LD      L, D
        LD      E, 0xFF
.call
        CALL    0
        INC     C
        LD      A, C
        CP      COUNT
        JP      NZ, .drop

;----------------------------------------------------------------
; The glass, where the tank is now. Where a wall is wet it goes into the
; buffer with the water; the rest goes straight to the screen
;----------------------------------------------------------------
Draw_Glass:
        LD      A, (Highest)
        SUB     RISE
        AND     0xF8
        LD      (Find_Water + 1), A     ; no water above this line
        LD      A, (Offset)
        ADD     A, WALL_1
        LD      HL, Glass_1
        CALL    Wall
        LD      A, (Offset)
        ADD     A, WALL_2
        LD      HL, Glass_2
        CALL    Wall

        LD      HL, 0x5000 + ((LAST_ROW + 1) & 7) * 32
        LD      A, (Glass_1_Was)        ; it may have left these cells
        CALL    .clear
        LD      A, (Glass_2_Was)
        CALL    .clear
        LD      A, (Glass_1)
        ADD     A, L
        LD      L, A
        LD      A, (Offset)
        ADD     A, WALL_1
        LD      DE, From_Here
        CALL    Mask_Of
        CALL    .store
        LD      A, (Glass_1)
        LD      B, A
        LD      A, (Glass_2)
        SUB     B
        DEC     A
        LD      B, A                    ; whole cells between the ends
        LD      A, 255
.base
        CALL    .store
        DJNZ    .base
        LD      A, (Offset)
        ADD     A, WALL_2
        LD      DE, To_Here
        CALL    Mask_Of
        CALL    .store
        CALL    Show
        LD      A, (Glass_1)
        LD      HL, Bits_1
        CALL    Dry_Wall
        LD      A, (Glass_2)
        LD      HL, Bits_2
        JP      Dry_Wall
.clear
        PUSH    HL
        ADD     A, L
        LD      L, A
        XOR     A
        CALL    .store
        POP     HL
        RET
.store
        LD      (HL), A
        INC     H
        LD      (HL), A
        DEC     H
        INC     L
        RET

; A wall at pixel A. HL = where to keep its column; where it was last
; time is two bytes on.
Wall:
        LD      B, A
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (HL), A
        INC     HL
        INC     HL
        LD      C, (HL)
        CP      C
        LD      A, C
        PUSH    HL
        PUSH    BC
        CALL    NZ, .leave
        POP     BC
        LD      A, B
        LD      DE, From_Here           ; the bits both masks share
        CALL    Mask_Of
        LD      C, A
        LD      A, B
        LD      DE, To_Here
        CALL    Mask_Of
        AND     C
        LD      C, A                    ; C = the wall's two pixels
        POP     HL
        INC     HL
        INC     HL
        LD      (HL), A                 ; kept in Bits_1 or Bits_2
        LD      A, B
        RRCA
        RRCA
        RRCA
        AND     31
        PUSH    AF
        ADD     A, HIGH Buffer
        LD      H, A
        CALL    Find_Water
        LD      A, L
        AND     0xF8
        LD      E, A
        POP     AF
        PUSH    HL
        CALL    Colour_Wall
        POP     HL
        LD      L, E
        LD      A, WATER_END
        SUB     E
        RET     Z                       ; it is dry
        RRCA
        RRCA
        RRCA
        LD      B, A
.cell
        REPT    8
        LD      A, (HL)
        OR      C
        LD      (HL), A
        INC     L
        ENDR
        DJNZ    .cell
        RET

; The wall has left column A: Show will blank it from the top down
.leave
        LD      HL, Tops
        LD      E, A
        LD      D, 0
        ADD     HL, DE
        LD      (HL), WALL_TOP
        LD      E, D                    ; and no glass there now
        JP      Colour_Wall

; Draw the wall in column A above the water. HL = where its pixels are
Dry_Wall:
        LD      C, (HL)
        LD      HL, Tops
        LD      E, A
        LD      D, 0
        ADD     HL, DE
        LD      A, (HL)
        SUB     WALL_TOP
        RET     Z
        RET     C                       ; wet above the glass
        RRCA
        RRCA
        RRCA
        LD      B, A
        LD      HL, 0x4000 + WALL_TOP * 4
        ADD     HL, DE
        LD      DE, 32
.cell
        REPT    7
        LD      (HL), C
        INC     H
        ENDR
        LD      (HL), C
        LD      A, L
        ADD     A, E
        LD      L, A
        JR      C, .third
        LD      A, H
        SUB     7
        LD      H, A
        DJNZ    .cell
        RET
.third
        INC     H
        DJNZ    .cell
        RET

; A = the mask for pixel A (always even) in the four at DE
Mask_Of:
        RRCA
        AND     3
        ADD     A, E
        LD      E, A
        LD      A, (DE)
        RET
        ALIGN   8
From_Here:      DB      0xFF, 0x3F, 0x0F, 0x03
To_Here:        DB      0xC0, 0xF0, 0xFC, 0xFF

; Colour a wall in column A: white down to line E, then like the water.
; Clobbers A, B, D, HL
Colour_Wall:
        LD      HL, 0x5800 + WALL_TOP / 8 * 32
        ADD     A, L
        LD      L, A
        LD      B, LAST_ROW + 1 - WALL_TOP / 8
        LD      D, WALL_TOP
.cell
        LD      A, D
        CP      E
        LD      (HL), WATER
        JR      NC, .wet
        LD      (HL), GLASS
.wet
        ADD     A, 8
        LD      D, A
        LD      A, L
        ADD     A, 32
        LD      L, A
        JR      NC, .same_page
        INC     H
.same_page
        DJNZ    .cell
        RET

; Find the first line with water in buffer column H. Out: L = a line in
; its cell, or WATER_END. Clobbers A
Find_Water:
        LD      L, 0
        XOR     A
.search
        REPT    7
        OR      (HL)
        INC     L
        ENDR
        OR      (HL)
        RET     NZ
        INC     L
        JP      .search

;----------------------------------------------------------------
; Show - copy the buffer to the screen and clear it
;
; The water is one flat colour, so only pixels are copied, in the columns
; the tank covers or has just left. Each column is dry down to its first
; drop; from there to the floor all is copied.
; HL = buffer, DE = screen, B = 0
;----------------------------------------------------------------
Show:
        LD      HL, (Glass_1)           ; L = first column, H = last
        LD      DE, (Glass_1_Was)
        LD      (Glass_1_Was), HL
        LD      A, H
        CP      D
        JR      NC, .last
        LD      A, D
.last
        ADD     A, HIGH Buffer + 1
        LD      (.end + 1), A
        LD      A, L
        CP      E
        JR      C, .begin
        LD      A, E
.begin
        LD      HL, Tops
        LD      E, A
        LD      D, 0
        ADD     HL, DE
        ADD     A, HIGH Buffer
        LD      C, A
.column
        LD      (Top_At), HL
        LD      H, C
        CALL    Find_Water
.found
        LD      A, L
        AND     0xF8                    ; top line of the first wet cell
        LD      L, A
        LD      IXL, A
        EX      DE, HL
        LD      HL, (Top_At)
        LD      C, (HL)                 ; and where it was last time
        LD      (HL), A
        LD      A, C
        CP      E
        JR      NC, .place

; The water has fallen here: blank the cells it has left
        EX      DE, HL
        LD      L, C
        CALL    Cell_Place
.blank
        XOR     A
        LD      C, D
        REPT    7
        LD      (DE), A
        INC     D
        ENDR
        LD      (DE), A
        LD      D, C
        LD      A, E
        ADD     A, 32
        LD      E, A
        JR      NC, .same_third
        LD      A, D
        ADD     A, 8
        LD      D, A
.same_third
        LD      A, L
        ADD     A, 8
        LD      L, A
        CP      IXL
        JP      C, .blank
        EX      DE, HL
.place
        EX      DE, HL
        CALL    Cell_Place
        LD      B, 0
        LD      A, L
        CP      WATER_END
        JR      NC, .column_done
.cell
        REPT    8
        LD      A, (HL)
        LD      (DE), A
        LD      (HL), B
        INC     L
        INC     D
        ENDR
        LD      A, L
        CP      WATER_END
        JR      Z, .column_done
        LD      A, E                    ; D is right if this carries
        ADD     A, 32
        LD      E, A
        JP      C, .cell
        LD      A, D
        SUB     8
        LD      D, A
        JP      .cell
.column_done
        LD      C, H
        INC     C
        LD      HL, (Top_At)
        INC     HL
        LD      A, C
.end
        CP      0
        JP      NZ, .column
        RET

; DE = screen address for buffer address HL (L is a multiple of 8)
Cell_Place:
        LD      A, L
        RRCA
        RRCA
        RRCA
        AND     0x18
        OR      0x40
        LD      D, A
        LD      A, L
        ADD     A, A
        ADD     A, A
        AND     0xE0
        ADD     A, H
        SUB     HIGH Buffer
        LD      E, A
        RET

Start_Drops:
        INCBIN  "liquid_start.bin"
Blobs:
        INCBIN  "liquid_blobs.bin"
        ALIGN   64
Blob_List:
        DW      Blobs + BLOB_0, Blobs + BLOB_1, Blobs + BLOB_2
        DW      Blobs + BLOB_3, Blobs + BLOB_4, Blobs + BLOB_5
        DW      Blobs + BLOB_6, Blobs + BLOB_7

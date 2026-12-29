;================================================================
; Liquid - balls that push and drag on each other, in a glass tank
;
; tools/liquid/liquid_model.py is the reference; this must match it
; exactly. One-pass double density relaxation (Clavet et al. 2005).
;
; Each property of the balls has its own page, so L is the ball number
; and H chooses the property. Balls stay sorted by x.
;================================================================

;================================================================
; Liquid_Init - stand the block of balls at the left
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
        LD      HL, Drop_Level
        LD      B, COUNT
.level
        LD      (HL), LEVEL_BASE
        INC     L
        DJNZ    .level
        LD      HL, Tops + HIGH Buffer  ; nothing drawn yet
        LD      DE, Tops_Were + HIGH Buffer
        LD      A, WATER_END
        LD      B, 32
.top
        LD      (HL), A
        LD      (DE), A
        INC     L
        INC     E
        DJNZ    .top
        LD      HL, Buffer
        LD      DE, Buffer + 1
        LD      BC, 32 * 256 - 1
        LD      (HL), 0
        LDIR
        LD      BC, 0                   ; 16 times a signed push
        LD      HL, Times_Low
        CALL    Make_Times
        LD      BC, GRAVITY             ; and the same with gravity
        LD      HL, Falls_Low
        CALL    Make_Times
        LD      HL, Code_Low            ; for each place across the screen:
.place                                  ; the code for a ball there, and
        LD      A, L                    ; the page of its first column
        AND     7
        ADD     A, A
        ADD     A, LOW Ball_List
        LD      E, A
        LD      D, HIGH Ball_List
        LD      A, (DE)
        LD      (HL), A
        INC     E
        INC     H
        LD      A, (DE)
        LD      (HL), A
        INC     H
        LD      A, L
        RRCA
        RRCA
        RRCA
        AND     31
        ADD     A, HIGH Buffer
        LD      (HL), A
        DEC     H
        DEC     H
        INC     L
        JR      NZ, .place
        LD      HL, 0
        LD      (Time), HL
        LD      A, (Sways)              ; the tank waits at the left
        LD      (Offset), A
        ADD     A, WALL_1
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (Glass_1_Was), A
        LD      A, (Sways)
        ADD     A, WALL_2
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (Glass_2_Was), A
        LD      B, A                    ; the bottom, between the walls
        LD      A, (Glass_1_Was)
        LD      C, A
        LD      A, B
        SUB     C
        DEC     A
        LD      B, A
        LD      HL, 0x5000 + ((LAST_ROW + 1) & 7) * 32 + 1
        LD      A, L
        ADD     A, C
        LD      L, A
.bottom
        LD      (HL), 255
        INC     H
        LD      (HL), 255
        DEC     H
        INC     L
        DJNZ    .bottom
        RET

; Fill two pages at HL with 16 * n + BC, for n as a signed byte
Make_Times:
        LD      D, 0
        LD      A, L
        ADD     A, A                    ; carry = sign of n
        JR      NC, .positive
        LD      D, 0xFF
.positive
        LD      E, L
        EX      DE, HL
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, BC
        EX      DE, HL
        LD      (HL), E
        INC     H
        LD      (HL), D
        DEC     H
        INC     L
        JR      NZ, Make_Times
        RET

;================================================================
; Liquid_Tick - one physics update
;================================================================
Liquid_Tick:
        CALL    Sort_Drops
        CALL    Push_Drops
        CALL    Move_Drops
        LD      HL, (Time)
        INC     HL
        LD      (Time), HL
        RET

;----------------------------------------------------------------
; Sort_Drops - insertion sort by x; nearly sorted already
;----------------------------------------------------------------
; Swap a property of ball L with the ball before, then step to another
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
        LD      A, (HL)
.next                                   ; A = x of the ball before
        INC     L
        CP      (HL)
        LD      A, (HL)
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
        LD      A, (HL)
        DEC     C
        JP      NZ, .next
        RET

;----------------------------------------------------------------
; Push_Drops - visit each close pair once
;
; B = this ball, L = the other, which is to its right.
;----------------------------------------------------------------
; Handle a pair. A = its weight, E = |dy| * 16 + dx, HL = Drop_X of the
; other ball. up = 1 if the other ball is higher; then all along y is
; negated. The pages of the properties are in the order needed here.
        MACRO   PAIR up
        LD      C, L                    ; C = the other ball
        LD      D, A
        LD      H, HIGH Drop_Den        ; density of both
        ADD     A, (HL)
        LD      (HL), A
        LD      L, B
        LD      A, D
        ADD     A, (HL)
        LD      (HL), A
        INC     H                       ; Drop_Level
        LD      A, (HL)
        LD      L, C
        ADD     A, (HL)
        LD      D, A                    ; page for the pair's pressure
        INC     H                       ; Drop_VX7
        LD      A, (DE)
        SUB     (HL)                    ; friction: 1/4 of the difference
        LD      L, B
        ADD     A, (HL)
        LD      IXL, A                  ; the push along x
        INC     H                       ; Drop_PX
        LD      A, (HL)
        SUB     IXL
        LD      (HL), A
        LD      L, C
        LD      A, (HL)
        ADD     A, IXL
        LD      (HL), A
        INC     H                       ; Drop_VY7
        SET     4, D                    ; Push_Y is 16 pages on
        LD      A, (DE)
        IF up
        ADD     A, (HL)
        LD      L, B
        SUB     (HL)
        LD      IXL, A                  ; minus the push along y
        INC     H                       ; Drop_PY
        LD      A, (HL)
        ADD     A, IXL
        LD      (HL), A
        LD      L, C
        LD      A, (HL)
        SUB     IXL
        ELSE
        SUB     (HL)
        LD      L, B
        ADD     A, (HL)
        LD      IXL, A                  ; the push along y
        INC     H                       ; Drop_PY
        LD      A, (HL)
        SUB     IXL
        LD      (HL), A
        LD      L, C
        LD      A, (HL)
        ADD     A, IXL
        ENDIF
        LD      (HL), A
        LD      H, HIGH Drop_X
        LD      D, HIGH Weight
        JP      Look
        ENDM

Push_Drops:
        LD      B, 0
        JR      Next_Drop
Drop_Done:
        LD      L, B
        LD      H, HIGH Drop_Den
        LD      E, (HL)
        LD      (HL), 0                 ; ready for next time
        LD      D, HIGH Level
        LD      A, (DE)
        INC     H                       ; nothing needs the old level now
        LD      (HL), A
        INC     B
        LD      A, B
        CP      COUNT
        RET     Z
Next_Drop:
        LD      L, B
        LD      H, HIGH Drop_Y
        LD      A, REACH - 1
        SUB     (HL)
        LD      (Look_Y + 1), A
        DEC     H
        LD      A, (HL)
        LD      (Look_X + 1), A
        LD      D, HIGH Weight

; Look at each ball to the right until one is out of reach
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
Look_Y:
        ADD     A, 0                    ; dy + REACH - 1
        DEC     H
        CP      2 * REACH - 1
        JP      NC, Look
Near:
        SUB     REACH - 1
        JP      C, Near_Up
        ADD     A, A
        ADD     A, A
        ADD     A, A
        ADD     A, A
        OR      E
        LD      E, A
        LD      A, (DE)
        OR      A
        JP      Z, Look                 ; just out of reach
Down_Pair:
        PAIR    0
Near_Up:
        NEG
        ADD     A, A
        ADD     A, A
        ADD     A, A
        ADD     A, A
        OR      E
        LD      E, A
        LD      A, (DE)
        OR      A
        JP      Z, Look
Up_Pair:
        PAIR    1

;----------------------------------------------------------------
; Move_Drops - apply pushes, gravity and the slide, then move
;----------------------------------------------------------------
; Slide ball L along one axis. times = table of 16 * push, plus gravity
; if down; sideways = 1 to add the push of the tank
        MACRO   SLIDE push, times, low, speed, place, small, first, last, sideways
        LD      H, HIGH push
        LD      C, (HL)
        LD      (HL), 0
        LD      B, HIGH times
        LD      A, (BC)                 ; DE = speed + 16 * push
        LD      H, HIGH speed
        ADD     A, (HL)
        LD      E, A
        INC     B
        LD      A, (BC)
        INC     H
        ADC     A, (HL)
        LD      D, A
        IF sideways
        EX      DE, HL
Tilt_Force:
        LD      BC, 0
        ADD     HL, BC
        EX      DE, HL
        LD      A, D
        ENDIF
        ADD     A, A                    ; drag: take off 1/64
        ADD     A, A
        LD      C, A
        RLA
        SBC     A, A
        LD      B, A
        LD      A, E
        SUB     C
        LD      E, A
        LD      A, D
        SBC     A, B
        LD      D, A                    ; DE = speed
        ADD     A, TOP_SPEED            ; limit it
        CP      2 * TOP_SPEED
        JR      NC, .too_fast
.speed_ok
        LD      H, HIGH low
        LD      A, (HL)
        ADD     A, E
        LD      (HL), A
        LD      H, HIGH place
        LD      A, (HL)
        ADC     A, D
        LD      C, A
        SUB     first
        CP      last - first
        JR      NC, .outside
        LD      (HL), C
.placed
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
        JR      .done
.too_fast
        BIT     7, D
        LD      DE, TOP_SPEED * 256
        JR      Z, .speed_ok
        LD      DE, -TOP_SPEED * 256
        JR      .speed_ok
.outside                                ; stop at the wall
        ASSERT  first >= TOP_SPEED + 1 && last + TOP_SPEED < 256
        LD      A, C
        CP      first
        LD      A, first
        JR      C, .stop
        LD      A, last
.stop
        LD      (HL), A
        LD      DE, 0
        LD      H, HIGH low
        LD      (HL), D
        JR      .placed
.done
        ENDM

Move_Drops:
        LD      DE, 0                   ; no push until the tank slides
        LD      HL, (Time)
        LD      BC, -SLIDE_AT
        ADD     HL, BC
        JR      NC, .still
        LD      H, HIGH Sways           ; phase = time, for ever
        LD      A, (HL)
        LD      (Offset), A
        SRA     A                       ; push = half the distance
        LD      E, A
        RLA
        SBC     A, A
        LD      D, A
.still
        LD      (Tilt_Force + 1), DE
        LD      L, COUNT - 1
Move_One:                               ; along, then down
        SLIDE   Drop_PX, Times_Low, Drop_XL, Drop_VX, Drop_X, Drop_VX7, LEFT, RIGHT, 1
Move_Down:
        SLIDE   Drop_PY, Falls_Low, Drop_YL, Drop_VY, Drop_Y, Drop_VY7, CEILING, FLOOR, 0
        DEC     L
        JP      P, Move_One
        RET

;================================================================
; Liquid_Draw - draw the balls and the wet parts of the walls
;
; The buffer holds one page per screen column, one byte per line, so
; INC L moves down a line and INC H moves right a column. Tops has the
; first line used in each column, a multiple of 8; it is indexed by the
; page of the column.
;================================================================
Liquid_Draw:
        LD      A, (Offset)
        LD      (.offset + 1), A
        LD      C, COUNT - 1            ; C = ball
.drop
        LD      B, HIGH Drop_X
        LD      A, (BC)
.offset
        ADD     A, 0
        LD      L, A                    ; L = place on the screen
        INC     B
        LD      A, (BC)
        LD      D, A                    ; D = top line
        LD      H, HIGH Code_Low
        LD      A, (HL)
        LD      (.call + 1), A
        INC     H                       ; Code_High
        LD      A, (HL)
        LD      (.call + 2), A
        INC     H                       ; Column_Page
        LD      H, (HL)
        LD      L, D
.call
        CALL    0
        DEC     C
        JP      P, .drop

        LD      A, (Offset)
        ADD     A, WALL_1
        LD      HL, Glass_1
        CALL    Wall
        LD      A, (Offset)
        ADD     A, WALL_2
        LD      HL, Glass_2

; A wall at pixel A. HL = where to keep its column; its pixels are kept
; four bytes on. Add it to the buffer where there are balls beside it
Wall:
        LD      B, A
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (HL), A
        LD      DE, 4
        ADD     HL, DE
        LD      E, A                    ; E = column
        LD      A, B
        RRCA
        AND     3
        ADD     A, LOW Two_Pixels
        LD      C, A
        LD      B, HIGH Two_Pixels
        LD      A, (BC)
        LD      (HL), A
        LD      C, A                    ; C = the wall's two pixels
        LD      A, E
        ADD     A, HIGH Buffer
        LD      L, A
        LD      H, HIGH Tops
        LD      E, (HL)
        LD      H, L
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

;================================================================
; Show - copy the buffer to the screen and clear it
;
; The dry glass goes straight to the screen. Then each column is copied
; from the first line used, now or last time, down to the floor. POP
; reads two lines at once, and PUSH clears them.
;
; An interrupt pushes on to the buffer too. It puts DE back there, so DE
; must always hold the word just above the one to be read. Above a column
; all is zero.
;================================================================
Show:
        LD      HL, (Glass_1)           ; L = left column, H = right
        LD      DE, (Glass_1_Was)
        LD      (Glass_1_Was), HL
        PUSH    HL
        PUSH    DE
        LD      A, L
        CP      E
        CALL    NZ, Wall_Left
        LD      A, H
        CP      D
        LD      E, D
        CALL    NZ, Wall_Left
        CALL    Base
        LD      A, (Glass_1)
        LD      HL, Bits_1
        CALL    Dry_Wall
        LD      A, (Glass_2)
        LD      HL, Bits_2
        CALL    Dry_Wall
        POP     DE
        POP     HL
        LD      A, H                    ; the last column to copy
        CP      D
        JR      NC, .last
        LD      A, D
.last
        INC     A
        LD      (Show_End + 1), A
        LD      A, L
        CP      E
        JR      C, .first
        LD      A, E
.first
        LD      C, A                    ; C = column
        LD      (Show_Stack + 1), SP
        LD      DE, 0
Show_Column:
        LD      A, C
        ADD     A, HIGH Buffer
        LD      L, A
        LD      H, HIGH Tops
        LD      A, (HL)
        LD      (HL), WATER_END         ; ready for the next picture
        LD      H, HIGH Tops_Were
        LD      B, (HL)
        LD      (HL), A
        CP      B
        JR      C, .higher
        LD      A, B
.higher
        CP      WATER_END
        JP      Z, Show_Next
        LD      H, L
        LD      L, A
        LD      SP, HL
        RRCA                            ; where to enter Clear_Lines
        LD      (Show_Clear + 1), A
        RRCA
        ADD     A, LOW Copy_List - WALL_TOP / 4
        LD      L, A
        LD      H, HIGH Copy_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        JP      (HL)

ROW_CODE        EQU     25              ; bytes of code for a row
; Copy the cells of rows WALL_TOP / 8 to LAST_ROW in column C
row     DEFL    WALL_TOP / 8
Show_Rows:
        REPT    LAST_ROW + 1 - WALL_TOP / 8
        LD      A, (row & 7) * 32
        OR      C
        LD      L, A
        LD      H, 0x40 + (row & 0x18)
        REPT    3
        POP     DE
        LD      (HL), E
        INC     H
        LD      (HL), D
        INC     H
        ENDR
        POP     DE
        LD      (HL), E
        INC     H
        LD      (HL), D
row     DEFL    row + 1
        ENDR
        ASSERT  $ - Show_Rows == (LAST_ROW + 1 - WALL_TOP / 8) * ROW_CODE
        LD      DE, 0
Show_Clear:
        JP      Clear_Lines
Show_Next:
        INC     C
        LD      A, C
Show_End:
        CP      0
        JP      NZ, Show_Column
Show_Stack:
        LD      SP, 0
        RET

; The wall has left column E: Show will blank it from the top down.
; Clobbers A, B
Wall_Left:
        PUSH    HL
        LD      A, E
        ADD     A, HIGH Buffer
        LD      L, A
        LD      H, HIGH Tops_Were
        LD      (HL), WALL_TOP
        POP     HL
        RET

; The bottom of the tank. A wall moves by a column at most, so it is
; enough to blank the cell outside each end and fill the one inside. All
; between them was drawn at the start
Base:
        LD      A, (Glass_1)
        LD      B, A
        LD      A, (Glass_2)
        LD      C, A
        LD      HL, 0x5000 + ((LAST_ROW + 1) & 7) * 32
        LD      A, B                    ; the cells outside each end
        DEC     A
        CALL    .blank
        LD      A, C
        INC     A
        CALL    .blank
        LD      A, B
        ADD     A, L
        LD      L, A
        LD      A, (Offset)
        ADD     A, WALL_1
        LD      DE, From_Here
        CALL    Mask_Of
        CALL    .store
        LD      A, 255                  ; the end may have been here
        CALL    .store
        LD      A, C                    ; the same at the right
        SUB     B
        SUB     3
        ADD     A, L
        LD      L, A
        LD      A, 255
        CALL    .store
        LD      A, (Offset)
        ADD     A, WALL_2
        LD      DE, To_Here
        CALL    Mask_Of
.store
        LD      (HL), A
        INC     H
        LD      (HL), A
        DEC     H
        INC     L
        RET
.blank
        LD      E, A
        CP      32
        RET     NC
        LD      A, L
        PUSH    HL
        ADD     A, E
        LD      L, A
        XOR     A
        CALL    .store
        POP     HL
        RET

; A = the mask for pixel A (always even) in the four at DE
Mask_Of:
        RRCA
        AND     3
        ADD     A, E
        LD      E, A
        LD      A, (DE)
        RET

; Draw the wall in column A down to the first ball beside it. HL = where
; its pixels are. Show will copy it from there down
Dry_Wall:
        LD      C, (HL)
        LD      E, A
        ADD     A, HIGH Buffer
        LD      L, A
        LD      H, HIGH Tops_Were
        LD      (HL), WATER_END
        LD      H, HIGH Tops
        LD      A, (HL)
        SUB     WALL_TOP
        RET     Z
        RRCA
        RRCA
        RRCA
        LD      B, A
        LD      HL, 0x4000 + WALL_TOP * 4
        LD      D, 0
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

        ALIGN   256
Clear_Lines:                            ; entered at line / 2
        REPT    WATER_END / 2
        PUSH    DE
        ENDR
        JP      Show_Next
Copy_List:
row     DEFL    WALL_TOP / 8
        REPT    LAST_ROW + 1 - WALL_TOP / 8
        DW      Show_Rows + (row - WALL_TOP / 8) * ROW_CODE
row     DEFL    row + 1
        ENDR
Ball_List:
        DW      Balls + BALL_0, Balls + BALL_1, Balls + BALL_2
        DW      Balls + BALL_3, Balls + BALL_4, Balls + BALL_5
        DW      Balls + BALL_6, Balls + BALL_7
From_Here:      DB      0xFF, 0x3F, 0x0F, 0x03  ; from a pixel to the right
To_Here:        DB      0xC0, 0xF0, 0xFC, 0xFF  ; up to a pixel and the next
Two_Pixels:     DB      0xC0, 0x30, 0x0C, 0x03  ; those two alone
        ASSERT  HIGH $ == HIGH Clear_Lines

Start_Drops:
        INCBIN  "liquid_start.bin"
Balls:
        INCBIN  "liquid_balls.bin"

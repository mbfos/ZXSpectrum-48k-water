;================================================================
; Liquid - balls that push and drag on each other, in a tumbler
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
        LD      A, FLOOR_LINE           ; the floor is always drawn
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
        LD      A, (Sways)              ; the glass waits at the left
        LD      (Offset), A
        LD      (Offset_Was), A
        CALL    Draw_Glass              ; draw all of it now, as the first
        CALL    Move_Glass              ; update has no time to spare
        LD      HL, Glass_Fixed         ; and what no move changes
.fixed
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        INC     HL
        LD      A, D
        OR      A
        RET     Z
        LD      A, (HL)
        INC     HL
        LD      (DE), A
        JR      .fixed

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
        SET     3, D                    ; Push_Y is 8 pages on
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
; if down; sideways = 1 to add the push of the glass. The glass slopes
; and its floor curves, so the limits depend on where the ball is
        MACRO   SLIDE push, times, low, speed, place, small, sideways
        IF sideways                     ; look up the sides at its line
        LD      H, HIGH Drop_Y
        LD      C, (HL)
        LD      B, HIGH Left_Limit
        LD      A, (BC)
        LD      (.first + 1), A
        INC     B                       ; Right_Limit
        ELSE                            ; and the floor at its place across
        LD      H, HIGH Drop_X
        LD      C, (HL)
        LD      B, HIGH Floor_Limit
        ENDIF
        LD      A, (BC)
        LD      (.last + 1), A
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
.first
        CP      CEILING
        JR      C, .too_low
.last
        CP      0
        JR      NC, .too_high
        LD      (HL), A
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
.too_low                                ; stop at the glass
        LD      A, (.first + 1)
        JR      .stop
.too_high
        LD      A, (.last + 1)
.stop
        LD      (HL), A
        LD      DE, 0
        LD      H, HIGH low
        LD      (HL), D
        JR      .placed
.done
        ENDM

Move_Drops:
        LD      DE, 0                   ; no push until the glass slides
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
        SLIDE   Drop_PX, Times_Low, Drop_XL, Drop_VX, Drop_X, Drop_VX7, 1
Move_Down:
        SLIDE   Drop_PY, Falls_Low, Drop_YL, Drop_VY, Drop_Y, Drop_VY7, 0
        DEC     L
        JP      P, Move_One
        RET

;================================================================
; Liquid_Draw - draw the balls, and the glass around them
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

Draw_Glass:
; The glass: find the settings for its place, then add the parts that are
; level with balls to the buffer
        LD      A, (Offset)
        ADD     A, SWAY
        LD      C, A
        AND     6                       ; which of the four
        LD      L, A
        LD      H, HIGH Glass_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        LD      (Glass_Now), HL
        PUSH    HL
        POP     IX
        LD      A, C
        RRCA
        RRCA
        RRCA
        AND     31
        LD      (Column), A
        ADD     A, HIGH Buffer
        LD      (Column_1), A
        LD      B, A
        LD      L, (IX + GLASS_FLOOR)
        LD      H, (IX + GLASS_FLOOR + 1)
        CALL    Jump_HL
        LD      A, (IX + GLASS_COLUMNS)
        LD      (Columns_Left), A
        LD      DE, GLASS_SIZE
        ADD     IX, DE

; A column of the sides. Up to the highest ball in it, now or last time,
; the glass goes into the buffer with the balls. The rest stays as it is,
; or if the glass has moved, goes straight to the screen
Wet_Side:
        LD      A, (Column_1)
        ADD     A, (IX + SIDE_COLUMN)
        LD      C, A                    ; C = page of the buffer
        LD      L, A
        LD      H, HIGH Tops
        LD      A, (HL)
        LD      H, HIGH Tops_Were
        CP      (HL)
        JR      C, .higher
        LD      A, (HL)
.higher
        LD      B, A
        LD      A, (IX + SIDE_LOW)
        LD      L, A
        SUB     B
        JR      NC, .some
        XOR     A
.some
        RRCA                            ; cells up to there
        RRCA
        RRCA
        CP      (IX + SIDE_COUNT)
        JR      C, .fits
        LD      A, (IX + SIDE_COUNT)
.fits
        LD      (IX + SIDE_WET), A
        OR      A
        JR      Z, .next
        LD      B, A                    ; B = cells
        LD      (.stack + 1), SP
        LD      A, L
        LD      L, (IX + SIDE_CELLS)
        LD      H, (IX + SIDE_CELLS + 1)
        DEC     HL                      ; DE = the word before the first: see
        LD      D, (HL)                 ; Show
        DEC     HL
        LD      E, (HL)
        INC     HL
        INC     HL
        LD      SP, HL
        LD      H, C
.cell
        SUB     8                       ; A = its top line
        LD      L, A
        LD      C, A
        REPT    4
        POP     DE
        LD      A, (HL)
        OR      E
        LD      (HL), A
        INC     L
        LD      A, (HL)
        OR      D
        LD      (HL), A
        INC     L
        ENDR
        LD      A, C
        DJNZ    .cell
.stack
        LD      SP, 0
.next
        LD      DE, SIDE_SIZE
        ADD     IX, DE
        LD      HL, Columns_Left
        DEC     (HL)
        JR      NZ, Wet_Side
        RET

Jump_HL:
        JP      (HL)

;================================================================
; Show - copy the buffer to the screen and clear it
;
; If the glass has moved, first draw what is not in the buffer. Then each
; column is copied from the first line used, now or last time, down to the
; floor. POP reads two lines at once, and PUSH clears them.
;
; An interrupt pushes on to the buffer too. It puts DE back there, so DE
; must always hold the word just above the one to be read. Above a column
; all is zero.
;================================================================
Show:
        LD      A, (Offset)
        LD      HL, Offset_Was
        CP      (HL)
        LD      (HL), A
        CALL    NZ, Move_Glass
        JR      Show_Buffer

; Draw the parts of the glass that are not in the buffer
Move_Glass:
        LD      IX, (Glass_Now)
        LD      A, (Column)
        LD      C, A
        LD      DE, 0xFF00              ; the code needs these
        LD      L, (IX + GLASS_ENDS)
        LD      H, (IX + GLASS_ENDS + 1)
        CALL    Jump_HL
        JP      Dry_Sides

Show_Buffer:
        LD      IX, (Glass_Now)
        LD      A, (Column)
        LD      C, A
        ADD     A, (IX + GLASS_LAST)
        LD      (Show_End + 1), A
        LD      A, C
        ADD     A, (IX + GLASS_FIRST)
        LD      C, A                    ; C = column
        LD      (Show_Stack + 1), SP
        LD      DE, 0
Show_Column:
        LD      A, C
        ADD     A, HIGH Buffer
        LD      L, A
        LD      H, HIGH Tops
        LD      A, (HL)
        LD      (HL), FLOOR_LINE        ; ready for the next picture
        LD      H, HIGH Tops_Were
        LD      B, (HL)
        LD      (HL), A
        CP      B
        JR      C, .higher
        LD      A, B
.higher
        LD      H, L
        LD      L, A
        LD      SP, HL
        RRCA                            ; where to enter Clear_Lines
        LD      (Show_Clear + 1), A
        RRCA
        ADD     A, LOW Copy_List - CEILING / 4
        LD      L, A
        LD      H, HIGH Copy_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        JP      (HL)

ROW_CODE        EQU     25              ; bytes of code for a row
; Copy the cells of rows TOP_ROW to the floor in column C
row     DEFL    TOP_ROW
Show_Rows:
        REPT    WATER_END / 8 - TOP_ROW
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
        ASSERT  $ - Show_Rows == (WATER_END / 8 - TOP_ROW) * ROW_CODE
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

; Draw the cells of the sides that are above the balls in their column, and
; so not in the buffer. IX = settings of the glass, C = its column
Dry_Sides:
        LD      A, (IX + GLASS_COLUMNS)
        LD      (Columns_Left), A
        LD      A, C
        LD      (.across + 1), A
        LD      DE, GLASS_SIZE
        ADD     IX, DE
.column
        LD      E, (IX + SIDE_WET)
        LD      A, (IX + SIDE_COUNT)
        SUB     E
        JR      Z, .next
        LD      C, A                    ; C = cells to draw
        LD      D, 0
        LD      H, D                    ; skip 8 bytes for each wet one
        LD      L, E
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        LD      A, (IX + SIDE_LOW)      ; the line to start from
        SUB     L
        SUB     8
        LD      E, (IX + SIDE_CELLS)
        LD      D, (IX + SIDE_CELLS + 1)
        ADD     HL, DE
        LD      (.stack + 1), SP
        DEC     HL                      ; DE = the word before the first
        LD      D, (HL)
        DEC     HL
        LD      E, (HL)
        INC     HL
        INC     HL
        LD      SP, HL
        LD      H, A                    ; HL = address of the line
        AND     0x38
        ADD     A, A
        ADD     A, A
        ADD     A, (IX + SIDE_COLUMN)
.across
        ADD     A, 0
        LD      L, A
        LD      A, H
        AND     0xC0
        RRCA
        RRCA
        RRCA
        OR      0x40
        LD      B, A                    ; B = its high byte at the top line
        LD      A, L
.cell                                   ; A = L
        LD      H, B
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
        SUB     32                      ; up a row
        LD      L, A
        JR      C, .third
        DEC     C
        JP      NZ, .cell
.stack
        LD      SP, 0
.next
        LD      DE, SIDE_SIZE
        ADD     IX, DE
        LD      HL, Columns_Left
        DEC     (HL)
        JR      NZ, .column
        RET
.third                                  ; that is in the third above
        LD      A, B                    ; (DE must stay as it is: see Show)
        SUB     8
        LD      B, A
        LD      A, L
        DEC     C
        JP      NZ, .cell
        JR      .stack

        ALIGN   256
Clear_Lines:                            ; entered at line / 2
        REPT    WATER_END / 2
        PUSH    DE
        ENDR
        JP      Show_Next
Copy_List:
row     DEFL    TOP_ROW
        REPT    WATER_END / 8 - TOP_ROW
        DW      Show_Rows + (row - TOP_ROW) * ROW_CODE
row     DEFL    row + 1
        ENDR
Ball_List:
        DW      Balls + BALL_0, Balls + BALL_1, Balls + BALL_2
        DW      Balls + BALL_3, Balls + BALL_4, Balls + BALL_5
        DW      Balls + BALL_6, Balls + BALL_7
        ASSERT  HIGH $ == HIGH Clear_Lines

Start_Drops:
        INCBIN  "liquid_start.bin"
Balls:
        INCBIN  "liquid_balls.bin"

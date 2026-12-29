;================================================================
; Glass - the tumbler: poured into, tipped, and coming up again
;
; Upright, the glass is a picture. Balls are drawn into the buffer, and
; the glass beside them is added there. While it tips, it is drawn with
; lines and the balls are turned with it. A new glass that comes up is
; copied from the buffer, further up each time.
;
; The buffer holds one page per screen column, one byte per line, so
; INC L moves down a line and INC H moves right a column. Tops and Lows
; have the lines used in each column, multiples of 8; they are indexed by
; the page of the column. The tipped rim has its own, RIM_LIST further on.
;================================================================
RIM_LIST        EQU     0x40
; Fix: 4 rows left the bottom of the last rim on the screen
RIM_ROWS        EQU     5               ; rows of a rim that comes up, and of
                                        ; a base
BASE_ROWS       EQU     (BASE_LINE / 8) - (ART_LINE - HIDDEN) / 8
                                        ; from the top of the picture to it
RISE_WAIT       EQU     216             ; until the TV is almost at the end,
FIRST_WAIT      EQU     230             ; or, for the first glass, past it
CLEAR_WORDS     EQU     (192 + HIDDEN) / 2      ; a whole column
FILL_EXIT       EQU     Show_Rows + (WATER_END / 8) * ROW_CODE
LOAD_A          EQU     0x3E            ; the code that starts a row
OR_C            EQU     0xB1
JUMP            EQU     0xC3

;================================================================
; Draw what is wanted, by phase
;================================================================
Liquid_Draw:
        LD      A, (Phase)
        DEC     A
        JP      Z, Tip_Draw
        RET     P                       ; coming up: there is a picture

; Balls in an upright glass
        LD      A, (Count)
        DEC     A
        LD      C, A                    ; C = ball
.drop
        LD      B, HIGH Drop_X
        LD      A, (BC)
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

; Add the glass to the buffer where Show will copy it: from the highest
; ball in the column, now or last time, down to the floor
Draw_Glass:
        LD      D, HIGH Art
        LD      C, ART_FIRST + HIGH Buffer
        LD      HL, Art_Sides
.column
        LD      A, (HL)
        INC     HL
        PUSH    HL
        LD      L, C
        LD      H, HIGH Tops
        LD      B, (HL)
        LD      H, HIGH Tops_Were
        OR      A                       ; is a side in this column?
        LD      A, (HL)
        JR      Z, .middle
        CP      B
        JR      C, .higher
        LD      A, B
.higher
        CP      ART_LINE
        JR      NC, .in_art
        LD      A, ART_LINE
.in_art
        LD      B, A                    ; all down from there
        LD      A, WATER_END + HIDDEN
        SUB     B
        RRCA
        RRCA
        RRCA
        LD      L, B
        LD      B, A
        CALL    Add_Cells
        JR      .next
.middle                                 ; only the rim and the floor
        CP      B
        JR      C, .higher_2
        LD      A, B
.higher_2
        CP      BELOW_LINE
        JR      NC, .floor
        CP      ART_LINE
        JR      NC, .in_art_2
        LD      A, ART_LINE
.in_art_2
        LD      L, A
        LD      A, BELOW_LINE
        SUB     L
        RRCA
        RRCA
        RRCA
        LD      B, A
        CALL    Add_Cells
.floor
        LD      L, FLOOR_LINE
        LD      B, 1
        CALL    Add_Cells
.next
        POP     HL
        INC     C
        INC     D
        LD      A, C
        CP      ART_FIRST + ART_COLUMNS + HIGH Buffer
        JR      NZ, .column
        RET

; Add B cells of the picture to the buffer. C, D = page of the column in
; the buffer and in the picture, L = line
Add_Cells:
        LD      H, C
        LD      E, L
.cell
        REPT    8
        LD      A, (DE)
        OR      (HL)
        LD      (HL), A
        INC     E
        INC     L
        ENDR
        DJNZ    .cell
        RET

;================================================================
; Tipping: the settings for an update
;================================================================
Tip_Settings:
        LD      A, (Step)
        LD      E, A
        CP      GUARD_FROM              ; from which edge places count
        LD      A, HIGH Column_Page
        JR      C, .screen
        LD      A, HIGH Guard_Page
.screen
        LD      (Turn_Page + 1), A
        LD      (Lines_Page + 1), A
        LD      L, E
        LD      H, 0
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        LD      BC, Tips
        ADD     HL, BC
        LD      C, (HL)
        INC     HL
        LD      B, (HL)
        INC     HL
        LD      (Strokes_Now), BC
        LD      C, (HL)
        INC     HL
        LD      B, (HL)
        INC     HL
        LD      (Spans_Now), BC
        LD      A, (HL)
        INC     HL
        LD      (Turn_Up + 1), A        ; how far up the balls are
        LD      A, (HL)
        INC     HL
        LD      (Lifted), A             ; and the glass, since its list began
        LD      B, (HL)                 ; B = how far to the left
        INC     HL
        LD      A, (HL)
        LD      (Tip_Columns + 1), A
        LD      A, E                    ; the balls: a pose for two pictures
        SRL     A
        LD      E, A
        LD      L, A
        LD      H, 0
        ADD     HL, HL
        ADD     HL, HL
        LD      A, B
        LD      BC, Poses
        ADD     HL, BC
        LD      B, A
        LD      A, (HL)
        INC     HL
        SUB     B
        LD      (Turn_Across + 1), A
        LD      A, (HL)                 ; what pulls the balls
        INC     HL
        LD      (Tilt_Force + 1), A
        LD      A, (HL)
        INC     HL
        LD      (Fall_Force + 1), A
        LD      A, (HL)                 ; balls whose pushes are worked out
        LD      (Push_First + 1), A     ; in the first of two pictures
        LD      (Push_Rest + 1), A
        LD      A, E                    ; which tables to use
        AND     1
        ADD     A, A
        ADD     A, HIGH Turn_Pages
        LD      (Sine_Page + 1), A
        INC     A
        LD      (Cosine_Page + 1), A
        RET

; Make a table for the pose two pictures ahead: its sines, or in the second
; picture its cosines. A = that picture. For n from TURN_FROM to TURN_END - 1
; it holds n * sine; no place or line of a ball in the glass is outside that
Make_Turns:
        CP      2 * POSES
        RET     NC
        LD      L, A
        LD      H, 0
        ADD     HL, HL
        LD      DE, Turns
        ADD     HL, DE
        LD      E, (HL)
        INC     HL
        LD      D, (HL)                 ; DE = sine * 256
        AND     3                       ; two poses take turns
        ADD     A, HIGH Turn_Pages
        LD      B, A
        LD      H, D
        LD      L, E
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, DE
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL                  ; HL = TURN_FROM * DE
        ASSERT  TURN_FROM == 72 && (TURN_END - TURN_FROM) % 8 == 0
        LD      A, L                    ; + 1/2
        ADD     A, 128
        LD      L, A
        JR      NC, .start
        INC     H
.start
        LD      C, TURN_FROM
.loop
        REPT    8
        LD      A, H
        LD      (BC), A
        ADD     HL, DE
        INC     C
        ENDR
        LD      A, C
        CP      TURN_END
        JP      NZ, .loop
        RET

;================================================================
; Tip_Draw - the balls and the glass, turned
;================================================================
Tip_Draw:
        LD      HL, (Spans_Now)
Tip_Columns:
        LD      E, 0
        LD      BC, (Tip_From)          ; the columns to copy: those used last
        LD      A, (HL)                 ; time, and now
        INC     HL
        ADD     A, E
        SUB     HIGH Buffer
        JR      NC, .from
        XOR     A                       ; it has begun to leave the screen
.from
        LD      (Tip_From), A
        CP      C
        JR      C, .first
        LD      A, C
.first
        LD      (Show_From + 1), A
        LD      A, (HL)
        INC     HL
        ADD     A, E
        SUB     HIGH Buffer
        JR      NC, .to
        XOR     A
.to
        LD      (Tip_To), A
        CP      B
        JR      NC, .last
        LD      A, B
.last
        LD      (Show_To + 1), A
        PUSH    DE
        CALL    Set_Spans
        POP     DE
        LD      A, E
        ADD     A, RIM_LIST
        LD      E, A
        CALL    Set_Spans
Turn_First:                             ; the balls as they are, or SPOTS
        LD      C, 0                    ; further on, half way
Turn_Drop:                              ; C = ball
        LD      B, HIGH Drop_Y
        LD      A, (BC)
        LD      L, A
        DEC     B
        LD      A, (BC)
        LD      E, A
Sine_Page:
        LD      H, 0                    ; HL = sine of the line
Cosine_Page:
        LD      D, 0                    ; DE = cosine of x
        LD      A, (DE)
        SUB     (HL)
Turn_Across:
        ADD     A, 0
        LD      (Turn_Place + 1), A
        LD      A, L
        LD      L, E                    ; HL = sine of x
        LD      E, A                    ; DE = cosine of the line
        LD      A, (HL)
        EX      DE, HL
Turn_Up:
        SUB     0
        JR      NC, .positive
        ADD     A, (HL)                 ; from below 0
        JR      C, .seen
        JP      Turn_Next               ; it is off the screen
.positive
        ADD     A, (HL)
.seen
        LD      D, A                    ; D = top line
Turn_Place:
        LD      HL, Code_Low
        LD      A, (HL)
        LD      (Turn_Call + 1), A
        INC     H                       ; Code_High
        LD      A, (HL)
        LD      (Turn_Call + 2), A
Turn_Page:
        LD      H, 0                    ; page of its first column
        LD      H, (HL)
        LD      L, D
Turn_Call:
        CALL    0
Turn_Next:
        DEC     C
        BIT     5, C                    ; past 0, or past SPOTS
        JP      Z, Turn_Drop
        ASSERT  COUNT <= 32 && SPOTS == 0x80

;----------------------------------------------------------------
; Draw the lines of the glass. Each goes up from its lower end. There is
; one macro use for each way: steep or flat, to the right or left. Each
; pixel of a byte has its own piece of code, FLAT_SIZE or STEEP_SIZE long,
; so that SET can draw it. HL = the byte, A and E = the fraction and its
; step, B = pixels to go
;----------------------------------------------------------------
FLAT_SIZE       EQU     9
STEEP_SIZE      EQU     14

        MACRO   STROKES code, flat, left, table
        EXX
        LD      A, (HL)                 ; how many
        INC     HL
        OR      A
        JP      Z, .none
        LD      IXL, A
.stroke
        LD      D, (HL)                 ; x
        INC     HL
        LD      E, (HL)                 ; line
        INC     HL
        PUSH    DE
        LD      D, (HL)                 ; length
        INC     HL
        LD      E, (HL)                 ; step
        INC     HL
        PUSH    DE
        EXX
        POP     BC
        LD      E, C
        POP     HL
        LD      A, H                    ; the code for its first pixel
        AND     7
        ADD     A, LOW table
        LD      (.fetch + 1), A
.fetch
        LD      A, (table)
        LD      (.go + 1), A
        LD      A, L
        LD      L, H
        LD      H, D                    ; and the page of its column
        LD      H, (HL)
        LD      L, A
        LD      A, 128
.go
        JP      code
        IF flat
.ups
piece   DEFL    0
        REPT    8
        DEC     L
        JP      code + piece * FLAT_SIZE + 6
piece   DEFL    piece + 1
        ENDR
        ALIGN   128                     ; all of it in a page
code:
piece   DEFL    0
        REPT    8                       ; along, and up now and then
        IF left
        SET     piece, (HL)
        ELSE
        SET     7 - piece, (HL)
        ENDIF
        ADD     A, E
        JP      C, .ups + piece * 4
        DEC     B
        JR      Z, .more
piece   DEFL    piece + 1
        ENDR
        IF left
        DEC     H
        ELSE
        INC     H
        ENDIF
        JP      code
        ELSE
        ALIGN   128                     ; all of it in a page
code:
piece   DEFL    0
        REPT    8                       ; up, and along now and then
        IF left
        SET     piece, (HL)
        ELSE
        SET     7 - piece, (HL)
        ENDIF
        DEC     L
        ADD     A, E
        JR      C, $ + 6
        DJNZ    code + piece * STEEP_SIZE
        JR      .more
        IF piece < 7
        DJNZ    $ + 4
        JR      .more
        ENDIF
piece   DEFL    piece + 1
        ENDR
        IF left
        DEC     H
        ELSE
        INC     H
        ENDIF
        DJNZ    code
        ENDIF
.more
        EXX
        DEC     IXL
        JP      NZ, .stroke
.none
        EXX
        ENDM

Tip_Lines:
        EXX
        LD      HL, (Strokes_Now)
        EXX
Lines_Page:
        LD      D, 0                    ; page of the list of columns
        STROKES Steep_Right, 0, 0, Pixels_0
        STROKES Steep_Left, 0, 1, Pixels_1
        STROKES Flat_Right, 1, 0, Pixels_2
        STROKES Flat_Left, 1, 1, Pixels_3
        RET

; Set the lines used in each column by the glass, in Tops and Lows. HL =
; data of the pose, E = where column 0 is in the lists. Moves HL on
Set_Spans:
        LD      A, (HL)                 ; first column
        INC     HL
        ADD     A, E
        LD      E, A
        LD      B, (HL)                 ; and how many
        INC     HL
        LD      A, B
        OR      A
        RET     Z
        LD      A, (Lifted)
        LD      C, A
.column
        LD      A, (HL)                 ; the end
        INC     HL
        SUB     C
        JR      C, .none                ; all of it is off the screen, or
        JR      Z, .none                ; there is nothing here
        ADD     A, 7
        AND     0xF8
        LD      D, HIGH Lows
        LD      (DE), A
        LD      A, (HL)                 ; the first line
        INC     HL
        SUB     C
        JR      NC, .in_buffer
        XOR     A
.in_buffer
        AND     0xF8
        LD      D, HIGH Tops
        LD      (DE), A
        INC     E
        DJNZ    .column
        RET
.none
        INC     HL
        INC     E
        DJNZ    .column
        RET

;================================================================
; Show - copy the buffer to the screen, and clear it
;
; Each column is copied from the first line used, now or last time, to
; the last. POP reads two lines at once, and PUSH clears them.
;
; The copy goes from the top down, behind the TV's beam: a line is changed
; when the TV has drawn it, and before it is drawn again, one frame later.
; Otherwise a part of a picture would be seen a frame before the rest.
;
; An interrupt pushes on to the buffer too. It puts DE back there, so DE
; must always hold the word just above the one to be read. Above a column
; all is zero.
;================================================================
Show:
        LD      (Show_Stack + 1), SP
        LD      A, (Showing)
        DEC     A
        JP      Z, Show_Tip
        JP      P, Show_Rise
        LD      HL, Pour_Waits
        CALL    Wait_Step
        LD      DE, 0

; An upright glass: every column goes down to the floor
        LD      C, ART_FIRST            ; C = column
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
        LD      L, A
        ADD     A, CLEAR_WORDS - (WATER_END + HIDDEN) / 2
        LD      (Fill_Clear + 1), A
        LD      A, L
        RRCA
Enter_Rows:                             ; A = line / 4: go to its code
        ADD     A, LOW Copy_List
        LD      L, A
        LD      H, HIGH Copy_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        JP      (HL)

ROW_CODE        EQU     25              ; bytes of code for a row
; Copy the cells down column C. Two rows above the screen are only read. A
; jump is put in place of the row where to stop
Show_Hidden:
        REPT    HIDDEN / 2
        POP     DE
        ENDR
row     DEFL    0
Show_Rows:
        REPT    24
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
        ASSERT  $ - Show_Rows == 24 * ROW_CODE
        LD      A, 0                    ; like the start of a row: see Tip_Part
        JP      Rise_Done
Fill_Done:
        LD      DE, 0
Fill_Clear:
        JP      Clear_Lines
Show_Next:
        INC     C
        LD      A, C
        CP      ART_FIRST + ART_COLUMNS
        JP      NZ, Show_Column
Show_Stack:
        LD      SP, 0
        RET

; Wait until the TV has drawn what will be changed first. HL = the table to
; use. tools/harness/make_waits.py measures how long each picture must wait
Wait_Step:
        LD      A, (Showing + 1)
        LD      C, A
        LD      B, 0
        ADD     HL, BC
        LD      A, (HL)
Wait_Beam:                              ; A = how long, in steps of 252 T
        OR      A
        RET     Z
.loop
        LD      B, 18
        DJNZ    $
        DEC     A
        JR      NZ, .loop
        RET

;----------------------------------------------------------------
; A tipped glass. A column can have two parts to copy: the rim, and the
; rest, or body. Once the left side leans over the balls, it counts as part
; of the rim. All the rim is copied first. In both, the columns that end
; highest go first
;----------------------------------------------------------------
; B, D = first line and end of a list's part, now or last time. L = place
; in the list. The lists are made ready for the next picture
        MACRO   LINES_USED
        LD      H, HIGH Tops
        LD      B, (HL)
        LD      (HL), 255
        LD      H, HIGH Tops_Were
        LD      A, (HL)
        LD      (HL), B
        CP      B
        JR      NC, .top
        LD      B, A
.top
        LD      H, HIGH Lows
        LD      D, (HL)
        LD      (HL), 0
        LD      H, HIGH Lows_Were
        LD      A, (HL)
        LD      (HL), D
        CP      D
        JR      C, .low
        LD      D, A
.low
        ENDM

Show_Tip:
Show_From:                              ; first find the parts
        LD      A, 0
        ADD     A, HIGH Buffer
        LD      L, A
        EXX
        LD      L, A                    ; L', E' = the columns left to copy
        LD      H, HIGH Part_Ends
        LD      D, H
        EXX
Show_To:
        LD      A, 0
        ADD     A, HIGH Buffer
        LD      C, A
        DEC     A
        EXX
        LD      E, A
        EXX
Tip_Column:
        SET     6, L
        LD      H, HIGH Lows
        LD      A, (HL)
        LD      H, HIGH Lows_Were
        OR      (HL)
        JR      NZ, .rim
        LD      H, HIGH Part_Ends       ; there is none here
        LD      (HL), A
        RES     6, L
        LINES_USED
        JP      .body
.rim
        LINES_USED
        LD      E, B                    ; E, A' = the rim
        LD      A, D
        EX      AF, AF'
        RES     6, L
        LINES_USED
        EX      AF, AF'
        CP      B                       ; do they meet?
        JR      C, .apart
        INC     D
        DEC     D
        JR      Z, .apart               ; there is no body
        LD      H, A
        LD      A, B
        CP      E
        JR      NC, .rim_first
        LD      E, B                    ; the body starts above the rim
.rim_first
        LD      A, H
        LD      B, A                    ; it goes on where the rim ends
        CP      D
        JR      C, .apart
        LD      D, 0                    ; or there is nothing left of it
.apart
        SET     6, L
        LD      H, HIGH Part_Ends
        LD      (HL), A
        DEC     H
        LD      (HL), E
        RES     6, L
.body
        LD      H, HIGH Part_Tops
        LD      (HL), B
        INC     H
        LD      (HL), D
        ASSERT  HIGH Part_Ends == HIGH Part_Tops + 1
        INC     L
        LD      A, L
        CP      C
        JP      C, Tip_Column

Rim_Wait:
        LD      HL, Rim_Waits
        CALL    Wait_Step
        LD      IX, Tip_Done
        EXX
        SET     6, L
        SET     6, E
        JR      Tip_Choose
Tip_Next:
        EXX
Tip_Choose:                             ; from the left or from the right?
        LD      A, E
        CP      L
        JR      C, Tip_Pass_Done
        LD      A, (DE)
        OR      A
        JR      Z, .skip_right
        LD      B, (HL)
        INC     B
        DEC     B
        JR      Z, .skip_left
        CP      B
        JR      C, .right
        LD      A, L
        INC     L
        JR      .take
.right
        LD      A, E
        DEC     E
.take
        EXX
        LD      L, A
        SUB     HIGH Buffer
        AND     31
        ASSERT  RIM_LIST % 32 == 0
        LD      C, A
        LD      H, HIGH Part_Ends
        LD      D, (HL)
        DEC     H
        LD      B, (HL)
        JP      Tip_Part
.skip_left
        INC     L
        JR      Tip_Choose
.skip_right
        DEC     E
        JR      Tip_Choose

Tip_Pass_Done:
        LD      A, (Show_To + 1)
        ADD     A, HIGH Buffer - 1
        CP      E                       ; was it the body? E is then further
        JR      NC, .all_done           ; to the left than that
        LD      E, A
        LD      A, (Show_From + 1)
        ADD     A, HIGH Buffer
        LD      L, A
        EXX
        LD      HL, Body_Waits
        CALL    Wait_Step
        JP      Tip_Next
.all_done
        EXX
        JR      Tip_Follow

; Copy lines B to D of column C
Tip_Part:
        LD      A, D                    ; hidden rows start with other code
        CP      HIDDEN
        JR      NC, .on_screen
        LD      D, HIDDEN
.on_screen
        LD      A, B                    ; CLEAR_WORDS - (D - B) / 2
        SUB     D
        RRCA
        ADD     A, CLEAR_WORDS - 128
        LD      (Tip_Clear + 1), A
        LD      A, D                    ; stop at the row of line D
        RRCA
        RRCA
        ADD     A, LOW Copy_List
        LD      L, A
        LD      H, HIGH Copy_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        LD      (Tip_Restore + 1), HL   ; its code comes back afterwards
        LD      (HL), 0xDD              ; JP (IX), in place of LD A, n
        INC     HL
        LD      A, (HL)
        LD      (HL), 0xE9
        LD      (Tip_Code + 1), A
        LD      A, C
        ADD     A, HIGH Buffer
        LD      H, A
        LD      L, B
        LD      DE, 0
        LD      SP, HL
        LD      A, B
        RRCA
        RRCA
        JP      Enter_Rows
Tip_Done:
        LD      DE, 0
Tip_Clear:
        JP      Clear_Lines
Tip_Cleared:
        LD      SP, (Show_Stack + 1)
Tip_Restore:
        LD      HL, 0
        LD      (HL), LOAD_A
        INC     HL
Tip_Code:
        LD      (HL), 0
        JP      Tip_Next

Tip_Follow:
        LD      A, (Showing + 1)
        SUB     RISE_WITH               ; does the next glass follow?
        RET     C
        PUSH    AF
        LD      C, A
        LD      B, 0
        LD      HL, Follow_Waits
        ADD     HL, BC
        LD      A, (HL)
        CALL    Wait_Beam
        POP     AF
        JR      Show_Below

;----------------------------------------------------------------
; The next glass comes up. Its picture is copied from further down each
; time. It is below the glass that leaves, so it is copied after that one.
; Its sides go down to the end of the screen. Between them only the rim and
; the base are copied, as the rest is empty
;----------------------------------------------------------------
Show_Rise:
        LD      A, (Showing + 1)
        CP      RISE_SEEN
        LD      A, RISE_WAIT
        JR      NC, .wait
        LD      A, FIRST_WAIT           ; low down it is copied sooner
.wait
        CALL    Wait_Beam
        LD      A, (Showing + 1)
Show_Below:
        LD      HL, Belows
        CALL    Set_Below
        LD      C, ART_FIRST
        LD      A, ART_FIRST + ART_LEFT
        CALL    Rise_Columns
        LD      C, ART_FIRST + ART_COLUMNS - ART_RIGHT
        LD      A, ART_FIRST + ART_COLUMNS
        CALL    Rise_Columns
        LD      A, RIM_ROWS * 2
        CALL    Rise_Middle
        LD      HL, Rise_Row + 1        ; from the base on
        LD      A, (HL)
        ADD     A, BASE_ROWS * 2
        LD      (HL), A
        CP      (192 + HIDDEN) / 4
        RET     NC                      ; it is still below the screen
        LD      HL, Rise_Line + 1
        LD      A, (HL)
        ADD     A, BASE_ROWS * 8
        LD      (HL), A
        LD      A, RIM_ROWS * 2

; Copy A / 2 rows of the columns between the sides
Rise_Middle:
        LD      HL, Rise_Row + 1
        ADD     A, (HL)
        CP      (192 + HIDDEN) / 4
        JR      NC, .columns            ; it goes on below the screen
        ADD     A, LOW Copy_List
        LD      L, A
        LD      H, HIGH Copy_List
        LD      A, (HL)
        INC     L
        LD      H, (HL)
        LD      L, A
        LD      IX, Rise_Done
        LD      (HL), 0xDD              ; JP (IX), in place of LD A, n
        INC     HL
        LD      A, (HL)
        LD      (HL), 0xE9
        PUSH    HL
        PUSH    AF
        CALL    .columns
        POP     AF
        POP     HL
        LD      (HL), A
        DEC     HL
        LD      (HL), LOAD_A
        RET
.columns
        LD      C, ART_FIRST + ART_LEFT
        LD      A, ART_FIRST + ART_COLUMNS - ART_RIGHT
        JR      Rise_Columns

Set_Below:                              ; HL = list, A = place in it
        LD      C, A
        LD      B, 0
        ADD     HL, BC
        LD      B, (HL)                 ; B = lines below its place
        LD      A, B
        RRCA                            ; its row, and those above the
        RRCA                            ; picture; two bytes for each in
        AND     0x3E                    ; Copy_List
        ADD     A, ART_LINE / 4
        LD      (Rise_Row + 1), A
        LD      A, B
        NEG
        AND     7
        ADD     A, ART_LINE - 8         ; that row starts 0 to 7 lines
        LD      L, A                    ; above the glass's own row
        LD      A, B
        AND     7
        LD      A, L
        JR      NZ, .part_row
        ADD     A, 8
.part_row
        LD      (Rise_Line + 1), A
        RET

; Copy columns C to A - 1 of it
Rise_Columns:
        LD      (Rise_End + 1), A
        LD      (Rise_Stack + 1), SP
Rise_Column:
        LD      DE, 0
        LD      A, C
        ADD     A, HIGH Art - ART_FIRST
        LD      H, A
Rise_Line:
        LD      L, 0
        LD      SP, HL
Rise_Row:
        LD      A, 0
        JP      Enter_Rows
Rise_Done:
Rise_Stack:
        LD      SP, 0
        INC     C
        LD      A, C
Rise_End:
        CP      0
        JR      NZ, Rise_Column
        RET

;================================================================
; Phase_Start - get ready to draw and show another phase, when the last
; picture of the one before has been shown
;================================================================
Phase_Start:
        LD      A, (Phase)
        DEC     A
        JR      Z, Start_Tip
        RET     P                       ; coming up: nothing to do

; Pour into an upright glass. It is on the screen, and the buffer is clear
        LD      L, HIGH Buffer          ; nothing used by a tipped glass, so
        LD      B, RIM_LIST + 32        ; that its lists are ready
.empty
        LD      H, HIGH Lows
        LD      (HL), 0
        LD      H, HIGH Lows_Were
        LD      (HL), 0
        LD      H, HIGH Tops_Were
        LD      (HL), 255
        INC     L
        DJNZ    .empty
        LD      HL, Tops + HIGH Buffer
        LD      DE, Tops_Were + HIGH Buffer
        LD      A, FLOOR_LINE           ; the floor is always drawn
        LD      B, 32
.top
        LD      (HL), A
        LD      (DE), A
        INC     L
        INC     E
        DJNZ    .top
        LD      A, JUMP                 ; copy down to there
        LD      (FILL_EXIT), A
        LD      HL, Fill_Done
        LD      (FILL_EXIT + 1), HL
        LD      HL, Show_Next
        LD      (Clear_Exit + 1), HL
        RET

Start_Tip:
        LD      HL, FILL_EXIT           ; the code of that row again
        LD      (HL), LOAD_A
        INC     HL
        LD      (HL), ((WATER_END / 8) & 7) * 32
        INC     HL
        LD      (HL), OR_C
        LD      HL, Tip_Cleared
        LD      (Clear_Exit + 1), HL
        LD      L, HIGH Buffer + ART_FIRST      ; the glass itself is on the
        LD      B, ART_COLUMNS          ; screen already, in the same places
.glass
        LD      H, HIGH Tops_Were
        LD      A, (HL)
        SUB     FLOOR_LINE              ; if there are balls to replace,
        JR      Z, .no_balls            ; copy down to the floor
        LD      A, ART_LINE + ART_LINES
.no_balls
        LD      H, HIGH Lows_Were
        LD      (HL), A
        INC     L
        DJNZ    .glass
        LD      HL, (ART_FIRST + ART_COLUMNS) * 256 + ART_FIRST
        LD      (Tip_From), HL
        LD      A, BELOW_LINE           ; no ball falls out
        LD      (Ceiling + 1), A
        RET

        ALIGN   256
Clear_Lines:                            ; entered at a word
        REPT    CLEAR_WORDS
        PUSH    DE
        ENDR
Clear_Exit:
        JP      Show_Next
Copy_List:                              ; code for each row of the buffer
        DW      Show_Hidden, Show_Hidden + 4
row     DEFL    0
        REPT    25
        DW      Show_Rows + row * ROW_CODE
row     DEFL    row + 1
        ENDR
Ball_List:
        DW      Balls + BALL_0, Balls + BALL_1, Balls + BALL_2
        DW      Balls + BALL_3, Balls + BALL_4, Balls + BALL_5
        DW      Balls + BALL_6, Balls + BALL_7

; Low byte of the code for a line, by its first pixel in a byte
Pixels_0:
        DB      LOW (Steep_Right + 0 * STEEP_SIZE), LOW (Steep_Right + 1 * STEEP_SIZE)
        DB      LOW (Steep_Right + 2 * STEEP_SIZE), LOW (Steep_Right + 3 * STEEP_SIZE)
        DB      LOW (Steep_Right + 4 * STEEP_SIZE), LOW (Steep_Right + 5 * STEEP_SIZE)
        DB      LOW (Steep_Right + 6 * STEEP_SIZE), LOW (Steep_Right + 7 * STEEP_SIZE)
Pixels_1:
        DB      LOW (Steep_Left + 7 * STEEP_SIZE), LOW (Steep_Left + 6 * STEEP_SIZE)
        DB      LOW (Steep_Left + 5 * STEEP_SIZE), LOW (Steep_Left + 4 * STEEP_SIZE)
        DB      LOW (Steep_Left + 3 * STEEP_SIZE), LOW (Steep_Left + 2 * STEEP_SIZE)
        DB      LOW (Steep_Left + 1 * STEEP_SIZE), LOW (Steep_Left + 0 * STEEP_SIZE)
Pixels_2:
        DB      LOW (Flat_Right + 0 * FLAT_SIZE), LOW (Flat_Right + 1 * FLAT_SIZE)
        DB      LOW (Flat_Right + 2 * FLAT_SIZE), LOW (Flat_Right + 3 * FLAT_SIZE)
        DB      LOW (Flat_Right + 4 * FLAT_SIZE), LOW (Flat_Right + 5 * FLAT_SIZE)
        DB      LOW (Flat_Right + 6 * FLAT_SIZE), LOW (Flat_Right + 7 * FLAT_SIZE)
Pixels_3:
        DB      LOW (Flat_Left + 7 * FLAT_SIZE), LOW (Flat_Left + 6 * FLAT_SIZE)
        DB      LOW (Flat_Left + 5 * FLAT_SIZE), LOW (Flat_Left + 4 * FLAT_SIZE)
        DB      LOW (Flat_Left + 3 * FLAT_SIZE), LOW (Flat_Left + 2 * FLAT_SIZE)
        DB      LOW (Flat_Left + 1 * FLAT_SIZE), LOW (Flat_Left + 0 * FLAT_SIZE)
        ASSERT  HIGH $ == HIGH Clear_Lines

Art_Sides:
        ART_SIDES

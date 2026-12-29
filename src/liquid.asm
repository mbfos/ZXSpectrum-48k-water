;================================================================
; Liquid - balls that push and drag on each other, in a tumbler
;
; They are simulated in a glass that stands still and upright. When it
; tips, only the direction in which they fall turns.
;
; tools/liquid/liquid_model.py is the reference; this must match it
; exactly. One-pass double density relaxation (Clavet et al. 2005).
;
; Each property of the balls has its own page, so L is the ball number
; and H chooses the property. Balls stay sorted by x.
;================================================================

;================================================================
; Liquid_Init - make the tables that are not on the tape
;================================================================
Liquid_Init:
        LD      HL, Buffer
        LD      DE, Buffer + 1
        LD      BC, 32 * 256 - 1
        LD      (HL), 0
        LDIR
        LD      HL, Times_Low           ; 16 times a signed push
        CALL    Make_Times
        LD      HL, Guard_Page          ; page for places from the guard
.guard
        LD      A, L
        RRCA
        RRCA
        RRCA
        AND     31
        ADD     A, HIGH Buffer - GUARD_COLUMNS
        LD      (HL), A
        INC     L
        JR      NZ, .guard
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
        RET

; Fill two pages at HL with 16 * n, for n as a signed byte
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
        EX      DE, HL
        LD      (HL), E
        INC     H
        LD      (HL), D
        DEC     H
        INC     L
        JR      NZ, Make_Times
        RET

;================================================================
; Liquid_Tick - one physics update; half of one while the glass tips
;================================================================
Liquid_Tick:
        LD      A, (Phase)
        DEC     A
        JR      Z, .tip
        RET     P                       ; a glass comes up: no balls
        LD      A, (Step)
        OR      A
        CALL    Z, Start_Balls
        CALL    Add_Ball
        LD      A, (Step)
        SUB     TIP_AT - 2              ; it will tip soon
        CALL    NC, Make_Turns
        JR      Tick_Move
.tip
        CALL    Tip_Settings
        LD      A, (Step)
        ADD     A, 2
        CALL    Make_Turns
        LD      A, (Step)               ; two pictures for each time that
        RRCA                            ; the balls move
        JR      C, Tick_Halfway
        LD      A, COUNT - 1            ; the first shows them as they are,
        LD      (Turn_First + 1), A     ; and works out most of the pushes
        CALL    Sort_Drops
        LD      B, 0
Push_First:
        LD      A, 0
        JP      Push_Some
Tick_Halfway:                           ; the second works out the others,
Push_Rest:                              ; moves the balls, and shows them
        LD      B, 0                    ; half way
        LD      A, COUNT
        CALL    Push_Some
        LD      A, SPOTS + COUNT - 1
        LD      (Turn_First + 1), A
        LD      HL, Drop_X
        LD      DE, Drop_X + SPOTS
        LD      BC, COUNT
        LDIR
        LD      HL, Drop_Y
        LD      DE, Drop_Y + SPOTS
        LD      BC, COUNT
        LDIR
        CALL    Move_Drops
        LD      HL, Drop_X
        LD      DE, Drop_X + SPOTS
        CALL    .average
        LD      HL, Drop_Y
        LD      DE, Drop_Y + SPOTS
.average
        LD      B, COUNT
.spot
        LD      A, (DE)
        ADD     A, (HL)
        RRA
        LD      (DE), A
        INC     L
        INC     E
        DJNZ    .spot
        RET
Tick_Move:
        CALL    Sort_Drops
        CALL    Push_Drops
        JP      Move_Drops

; Take the old balls away, and get ready to pour
Start_Balls:
        LD      HL, Drops
        LD      C, 14
.page
        XOR     A
        LD      L, A
        LD      B, COUNT + 1
.byte
        LD      (HL), A
        INC     L
        DJNZ    .byte
        INC     H
        DEC     C
        JR      NZ, .page
        LD      (Count), A
        LD      (Ceiling + 1), A        ; they come in from above
        LD      (Tilt_Force + 1), A
        LD      A, GRAVITY
        LD      (Fall_Force + 1), A
        RET

;----------------------------------------------------------------
; Add_Ball - pour in a ball every POUR_GAP updates, until all are there
;
; It comes in above the screen, at the end of the list. The sort puts it
; in its place.
;----------------------------------------------------------------
Add_Ball:
        LD      A, (Step)
        CP      COUNT * POUR_GAP
        RET     NC
        AND     POUR_GAP - 1
        RET     NZ
        ASSERT  (POUR_GAP & (POUR_GAP - 1)) == 0 && COUNT * POUR_GAP < 256
        LD      HL, Count
        LD      E, (HL)
        INC     (HL)
        LD      D, 0
        LD      HL, Pour_X
        ADD     HL, DE
        LD      A, (HL)
        LD      BC, COUNT               ; Pour_VX comes next
        ADD     HL, BC
        LD      C, (HL)
        LD      L, E                    ; all else about it is still zero
        LD      H, HIGH Drop_X
        LD      (HL), A
        INC     L
        LD      (HL), 255               ; marks the end of the list
        DEC     L
        LD      H, HIGH Drop_Y
        LD      (HL), POUR_Y
        LD      H, HIGH Drop_Level
        LD      (HL), LEVEL_BASE
        LD      H, HIGH Drop_VX
        LD      (HL), C
        INC     H
        LD      (HL), 1
        LD      H, HIGH Drop_VY
        LD      (HL), LOW POUR_VY
        INC     H
        LD      (HL), HIGH POUR_VY
        LD      H, HIGH Drop_VY9
        LD      (HL), POUR_VY / 512     ; along, that is 0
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
        LD      A, (Count)
        DEC     A
        RET     Z                       ; a single ball
        LD      C, A
        LD      HL, Drop_X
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
        SWAP    2                       ; speed / 512 along; push is zero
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
        INC     H                       ; Drop_VX9
        LD      A, (DE)
        SUB     (HL)                    ; friction: 1/32 of the difference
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
        INC     H                       ; Drop_VY9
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
        LD      A, (Count)
        LD      B, 0
Push_Some:                              ; from ball B to A - 1
        LD      (Last_Drop + 1), A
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
Last_Drop:
        CP      0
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
; Slide ball L along one axis. times = table of 16 * push,
; sideways = 1 along, 0 down. The glass slopes and its floor curves, so
; the limits depend on where the ball is. Down, the lower limit is 0, or
; the rim once the glass tips. top = top speed
        MACRO   SLIDE push, times, low, speed, place, small, top, sideways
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
        EX      DE, HL
        IF sideways
Tilt_Force:
        ELSE
Fall_Force:
        ENDIF
        LD      BC, 0
        ADD     HL, BC
        EX      DE, HL
        LD      A, D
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
        ADD     A, top                  ; limit it
        CP      2 * top
        JR      NC, .too_fast
.speed_ok
        LD      H, HIGH low
        LD      A, (HL)
        ADD     A, E
        LD      (HL), A
        LD      H, HIGH place
        LD      A, (HL)
        ADC     A, D
        IF !sideways
Ceiling:
        ENDIF
.first
        CP      0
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
        LD      H, HIGH small           ; speed / 512, for friction
        LD      A, D
        SRA     A
        ASSERT  DRAG == 9
        LD      (HL), A
        JR      .done
.too_fast
        BIT     7, D
        LD      DE, top * 256
        JR      Z, .speed_ok
        LD      DE, -top * 256
        JR      .speed_ok
.too_low                                ; back to the glass, and bounce
        LD      A, (.first + 1)
        JR      .stop
.too_high
        LD      A, (.last + 1)
.stop
        LD      (HL), A
        LD      H, HIGH low
        LD      (HL), 0
        CALL    Bounce
        JR      .placed
.done
        ENDM

; Turn speed DE round, and take off 1/4. A slow ball stops instead
Bounce:
        LD      A, D
        OR      A
        LD      A, E
        JR      NZ, .not_low
        CP      LEAST_BOUNCE
        JR      C, .stop
.not_low
        INC     D
        DEC     D
        JP      P, .bounce              ; so is it from -1 to -LEAST_BOUNCE?
        INC     D
        JR      NZ, .negative
        CP      257 - LEAST_BOUNCE
        JR      NC, .stop
.negative
        DEC     D
.bounce
        LD      B, D                    ; speed / 4 - speed
        LD      C, E
        SRA     B
        RR      C
        SRA     B
        RR      C
        LD      A, C
        SUB     E
        LD      E, A
        LD      A, B
        SBC     A, D
        LD      D, A
        RET
.stop
        LD      DE, 0
        RET

Move_Drops:
        LD      A, (Count)
        DEC     A
        LD      L, A
Move_One:                               ; along, then down
        SLIDE   Drop_PX, Times_Low, Drop_XL, Drop_VX, Drop_X, Drop_VX9, TOP_SPEED, 1
Move_Down:
        SLIDE   Drop_PY, Times_Low, Drop_YL, Drop_VY, Drop_Y, Drop_VY9, TOP_FALL, 0
        DEC     L
        JP      P, Move_One
        RET

Pour_X:                                 ; where each ball comes in, and the
        INCBIN  "liquid_pour.bin"       ; low byte of its speed along
Balls:
        INCBIN  "liquid_balls.bin"

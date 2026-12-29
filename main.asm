;================================================================
; Water Tank - glass balls poured from tumbler to tumbler without end,
; simulated live on a stock 48K ZX Spectrum
;
; This file has the memory map, the main loop and the variables. The
; balls are in src/liquid.asm, and the glass in src/glass.asm. Build with
; build.ps1, which first makes src/gen (tables and the code that draws
; balls) with Python.
;================================================================
        DEVICE  ZXSPECTRUM48
        INCLUDE "liquid_set.inc"

; Lines of balls and of the buffer count from HIDDEN lines above the screen
BELOW_LINE      EQU     BELOW_RIM + HIDDEN      ; under the rim's front
FLOOR_LINE      EQU     WATER_END - 8 + HIDDEN  ; from here down, always drawn

; Ready-made tables, page aligned, then the lines of the tipped glass
Pages           EQU     0xC000
Push_X          EQU     Pages           ; 8 pressures, one page each
Push_Y          EQU     Pages + 0x800
Weight          EQU     Pages + 0x1000  ; density from a neighbour
Level           EQU     Pages + 0x1100  ; density -> pressure level
Left_Limit      EQU     Pages + 0x1200  ; line -> how far left a ball can go
Right_Limit     EQU     Pages + 0x1300
Floor_Limit     EQU     Pages + 0x1400  ; place across -> how far down
Glass_High      EQU     Pages + 0x1500  ; the lines, in each picture. More
                                        ; are in the gaps of Drops
PAGES_SIZE      EQU     0x1500

; The picture of the glass has a page for each column. It is in memory that
; is slow while the TV draws. The program begins here
Image           EQU     0x5C00
Art             EQU     Image
Spans           EQU     0x6C00          ; columns and settings of the tipped glass;
                                        ; slow too

; Work space
Buffer          EQU     0x9C00          ; a page for each screen column; before
                                        ; it, GUARD_COLUMNS that never show
Turn_Pages      EQU     0xBC00          ; sines and cosines, for two poses
Tops            EQU     TOPS_PAGE * 256 ; first line drawn, by buffer page
Drops           EQU     0xE400          ; one page per property
Drop_X          EQU     Drops           ; whole pixels
Drop_Y          EQU     Drops + 0x100
Drop_Den        EQU     Drops + 0x200
Drop_Level      EQU     Drops + 0x300   ; pressure, plus LEVEL_BASE
Drop_VX9        EQU     Drops + 0x400   ; speed / 512
Drop_PX         EQU     Drops + 0x500   ; pushes from neighbours
Drop_VY9        EQU     Drops + 0x600
Drop_PY         EQU     Drops + 0x700
Drop_XL         EQU     Drops + 0x800   ; fractions of pixels
Drop_YL         EQU     Drops + 0x900
Drop_VX         EQU     Drops + 0xA00   ; low bytes, then high bytes
Drop_VY         EQU     Drops + 0xC00
SPOTS           EQU     0x80            ; further on in Drop_X and Drop_Y are
                                        ; the places half way to the next
Vars            EQU     0xF200
Tops_Were       EQU     Vars            ; Tops of the picture on the screen
Times_Low       EQU     0xF300          ; 16 times a push, low and high
Lows            EQU     0xF500          ; end of the lines used, like Tops;
Lows_Were       EQU     0xF600          ; and in the picture on the screen
Code_Low        EQU     0xF700          ; by place across the screen: code for
Code_High       EQU     0xF800          ; a ball there, low and high, and the
Column_Page     EQU     0xF900          ; page of the buffer it starts in
Guard_Page      EQU     0xFA00          ; the same, for places from the guard
Part_Tops       EQU     0xFB00          ; what to copy of each column of a
Part_Ends       EQU     0xFC00          ; tipped glass, indexed like Tops

; How long to wait for the TV before a copy: see Wait_Beam. They are in the
; gaps of Turn_Pages
Pour_Waits      EQU     Turn_Pages + 0xB0
Rim_Waits       EQU     Turn_Pages + 0x1B0
Body_Waits      EQU     Turn_Pages + 0x2B0
Follow_Waits    EQU     Turn_Pages
        ASSERT  TURN_END <= 0xB0 && TIP_AT <= 0x50 + TURN_FROM
        ASSERT  TIP_BY <= 0x50 + TURN_FROM && TIP_BY - RISE_WITH <= TURN_FROM
Stack_Top       EQU     0xFDF0
Int_Jump        EQU     0xFDFD
Int_Table       EQU     0xFE00

;================================================================
; Start - src/unpack.asm has put all of it in place
;================================================================
        ORG     Image                   ; nothing between the parts
        DS      High_End - Image, 0
        ORG     0x8000
Start:
        DI
        LD      SP, Stack_Top
        CALL    Install_Interrupt

;================================================================
; Restart - an empty screen, and a glass about to come up
;================================================================
        XOR     A                       ; black border
        OUT     (0xFE), A
        LD      HL, 0x4000              ; black screen
        LD      DE, 0x4001
        LD      BC, 6143
        LD      (HL), L
        LDIR
        INC     HL                      ; everything on it will be white
        INC     DE
        LD      BC, 767
        LD      (HL), WHITE
        LDIR
        CALL    Liquid_Init
        LD      HL, 2                   ; phase 2, step 0 is ready to be
        LD      (Showing), HL           ; shown: there is nothing to draw
        INC     H
        LD      (Phase), HL
        EI

;================================================================
; Main loop - for ever. The phases are: 0, the balls are poured in and
; settle; 1, the glass tips and rises off the screen, and the next one
; follows; 2, that one gets to its place.
;
; An update takes two television frames. First the balls are moved for the
; next picture, while the TV draws the top of the screen. Then the last
; picture is copied to the screen behind the TV's beam, so that all of it
; is seen for the first time in the next frame, and not a part of it
; before. Then the next one is drawn into the buffer.
;================================================================
PACE            EQU     2               ; television frames per update

Main_Loop:
        LD      HL, Shown
.wait
        LD      A, (Frames)
        SUB     (HL)
        CP      PACE
        JR      NC, Frame_Start
        HALT
        JR      .wait
Frame_Start:
        LD      A, (Frames)
        LD      (HL), A
        CALL    Liquid_Tick
Show_Now:
        CALL    Show
Shown_Now:
        LD      A, (Step)
        OR      A
        CALL    Z, Phase_Start
        CALL    Liquid_Draw
        LD      HL, (Phase)             ; L = phase, H = step
        LD      (Showing), HL
        LD      A, L
        ADD     A, LOW Phase_Lengths
        LD      E, A
        LD      D, HIGH Phase_Lengths
        LD      A, (DE)
        INC     H
        CP      H
        JR      NZ, .same_phase
        LD      H, 0
        INC     L
        LD      A, L
        CP      2
        JR      C, .same_phase
        LD      H, RISE_SEEN            ; that glass is on its way already
        JR      Z, .same_phase
        LD      HL, 0
.same_phase
        LD      (Phase), HL
        JP      Main_Loop

Phase_Lengths:
        DB      TIP_AT, TIP_BY, RISE_BY
        ASSERT  HIGH Phase_Lengths == HIGH $

        INCLUDE "src/interrupt.asm"
        INCLUDE "src/liquid.asm"
        INCLUDE "src/glass.asm"
Code_End:

        ORG     Pages
        INCBIN  "liquid_pages.bin"
        ASSERT  $ == Glass_High
        INCLUDE "glass_strokes.inc"
        INCLUDE "waits.inc"
High_End        EQU     Vars            ; the program ends here

        ORG     Spans
        INCLUDE "glass_spans.inc"
        INCLUDE "glass_poses.inc"
Spans_End:

column  DEFL    0
        REPT    ART_COLUMNS
        ORG     Art + column * 256 + ART_LINE
        INCBIN  "glass_art.bin", column * ART_LINES, ART_LINES
column  DEFL    column + 1
        ENDR

        ASSERT  Code_End <= Buffer - GUARD_COLUMNS * 256
        ASSERT  Art + ART_COLUMNS * 256 <= Spans
        ASSERT  Buffer + 32 * 256 <= Turn_Pages && Turn_Pages + 0x400 <= Pages
        ASSERT  Spans_End <= Start
        ASSERT  Glass_High + 0x0E00 <= Tops
        ASSERT  HIGH Push_X == 2 * LEVEL_BASE && (HIGH Push_X & 0x0F) == 0

        ORG     Vars
Phase:          DS      1               ; what is going on: see Main_Loop
Step:           DS      1               ; and its updates so far
Showing:        DS      2               ; the same for the picture to show next
Frames:         DS      2               ; television frames
Shown:          DS      1               ; frame of the last picture
Count:          DS      1               ; balls so far
Lifted:         DS      1               ; lines risen since its list began
Tip_From:       DS      1               ; columns the tipped glass uses, from
Tip_To:         DS      1               ; and to
Strokes_Now:    DS      2               ; the lines of the pose
Spans_Now:      DS      2               ; and the lines they use, by column
        ASSERT  $ <= Tops_Were + HIGH Buffer    ; Tops_Were uses the page
                                                ; numbers of the buffer
        SAVEBIN "builds/water-tank.bin", Image, High_End - Image

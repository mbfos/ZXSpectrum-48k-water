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

; Ready-made tables, page aligned, then the lines of the tipped glass. The
; tape has them straight after the program, and Start moves them here
Pages           EQU     0xC000
Push_X          EQU     Pages           ; 8 pressures, one page each
Push_Y          EQU     Pages + 0x800
Weight          EQU     Pages + 0x1000  ; density from a neighbour
Level           EQU     Pages + 0x1100  ; density -> pressure level
Left_Limit      EQU     Pages + 0x1200  ; line -> how far left a ball can go
Right_Limit     EQU     Pages + 0x1300
Floor_Limit     EQU     Pages + 0x1400  ; place across -> how far down
Glass_High      EQU     Pages + 0x1500  ; the lines
PAGES_SIZE      EQU     0x1500

; Work space, not on the tape. The picture of the glass has a page for each
; column. It is in memory that is slow while the TV draws
Art             EQU     0x5C00
Spans           EQU     0x7000          ; columns and settings of the tipped glass;
                                        ; slow too
Buffer          EQU     0x9C00          ; a page for each screen column; before
                                        ; it, GUARD_COLUMNS that never show
Turn_Pages      EQU     0xBC00          ; sines and cosines, for two poses
Tops            EQU     TOPS_PAGE * 256 ; first line drawn, by buffer page
Drops           EQU     0xE400          ; one page per property
Drop_X          EQU     Drops           ; whole pixels
Drop_Y          EQU     Drops + 0x100
Drop_Den        EQU     Drops + 0x200
Drop_Level      EQU     Drops + 0x300   ; pressure, plus LEVEL_BASE
Drop_VX7        EQU     Drops + 0x400   ; speed / 128
Drop_PX         EQU     Drops + 0x500   ; pushes from neighbours
Drop_VY7        EQU     Drops + 0x600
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
Stack_Top       EQU     0xFDF0
Int_Jump        EQU     0xFDFD
Int_Table       EQU     0xFE00

;================================================================
; Start - put the tables in place and start the interrupts
;================================================================
        ORG     0x8000
Start:
        DI
        LD      SP, Stack_Top
        LD      HL, Art                 ; nothing around the picture
        LD      DE, Art + 1
        LD      BC, ART_COLUMNS * 256 - 1
        LD      (HL), 0
        LDIR
        LD      HL, Loaded_Art          ; first, as the rest will cover it
        LD      DE, Art + ART_LINE
        LD      A, ART_COLUMNS
.column
        LD      BC, ART_LINES
        LDIR
        LD      E, ART_LINE
        INC     D
        DEC     A
        JR      NZ, .column
        LD      HL, Loaded_Spans
        LD      DE, Spans
        LD      BC, Spans_End - Spans
        LDIR
        LD      HL, Loaded_Pages
        LD      DE, Pages
        LD      BC, High_End - Pages
        LDIR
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
        LD      HL, 2                   ; phase 2, step 0
        LD      (Phase), HL
        EI

;================================================================
; Main loop - for ever. The phases are: 0, the balls are poured in and
; settle; 1, the glass tips and rises off the screen, and the next one
; follows; 2, that one gets to its place. An update takes two television
; frames, and its picture is shown at the start of a frame
;================================================================
Main_Loop:
        CALL    Liquid_Tick
        CALL    Liquid_Draw
Wait_Frame:
        LD      HL, Pace
        LD      B, (HL)
        LD      HL, Shown
.wait
        LD      A, (Frames)
        SUB     (HL)
        CP      B
        JR      NC, .ready
        HALT
        JR      .wait
.ready
        LD      A, (Frames)
        LD      (HL), A
Show_Now:
        CALL    Show
        LD      HL, (Phase)             ; L = phase, H = step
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
        JR      Main_Loop

Phase_Lengths:
        DB      TIP_AT, TIP_BY, RISE_BY
        ASSERT  HIGH Phase_Lengths == HIGH $

        INCLUDE "src/interrupt.asm"
        INCLUDE "src/liquid.asm"
        INCLUDE "src/glass.asm"
Code_End:
Loaded_Pages:
        INCBIN  "liquid_pages.bin"
        ASSERT  $ - Loaded_Pages == PAGES_SIZE
        DISP    Glass_High
        INCLUDE "glass_strokes.inc"
High_End:
        ENT
Loaded_Spans:
        DISP    Spans
        INCLUDE "glass_spans.inc"
        INCLUDE "glass_poses.inc"
Spans_End:
        ENT
Loaded_Art:
        INCBIN  "glass_art.bin"
Tape_End:
        ASSERT  Code_End <= Buffer - GUARD_COLUMNS * 256 && Loaded_Spans <= Pages
        ASSERT  Buffer + 32 * 256 <= Turn_Pages && Turn_Pages + 0x400 <= Pages
        ASSERT  Spans_End <= Start
        ASSERT  High_End <= Tops
        ASSERT  HIGH Push_X == 2 * LEVEL_BASE && (HIGH Push_X & 0x0F) == 0

        ORG     Vars
Phase:          DS      1               ; what is going on: see Main_Loop
Step:           DS      1               ; and its updates so far
Pace:           DS      1               ; television frames per update
Frames:         DS      2               ; television frames
Shown:          DS      1               ; frame of the last picture
Count:          DS      1               ; balls so far
Lifted:         DS      1               ; lines risen since the pose began
Gone_Left:      DS      1               ; pixels to the left, less the guard
Tip_From:       DS      1               ; columns the tipped glass uses, from
Tip_To:         DS      1               ; and to
Strokes_Now:    DS      2               ; the lines of the pose
Spans_Now:      DS      2               ; and the lines they use, by column
        ASSERT  $ <= Tops_Were + HIGH Buffer    ; Tops_Were uses the page
                                                ; numbers of the buffer
        SAVEBIN "builds/water-tank.bin", Start, Tape_End - Start

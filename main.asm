;================================================================
; Water Tank - glass balls that slosh like water in a sliding tumbler,
; simulated live on a stock 48K ZX Spectrum
;
; This file has the memory map, the main loop and the variables. The
; balls are in src/liquid.asm. Build with build.ps1, which first makes
; src/gen (tables and the code that draws balls) with Python.
;================================================================
        DEVICE  ZXSPECTRUM48
        INCLUDE "liquid_set.inc"

PACE            EQU     2               ; television frames per update

; Lines of balls and of the buffer count from HIDDEN lines above the screen
BELOW_LINE      EQU     BELOW_RIM + HIDDEN      ; under the rim's front
RIM_LINES       EQU     BELOW_RIM - 8           ; the rim is in rows 1 to 3
FLOOR_LINE      EQU     WATER_END - 8 + HIDDEN  ; from here down, always drawn

; Ready-made tables, page aligned, then code and data for the glass. The
; tape has them straight after the program, and Start moves them here
Pages           EQU     0xC000
Push_X          EQU     Pages           ; 8 pressures, one page each
Push_Y          EQU     Pages + 0x800
Weight          EQU     Pages + 0x1000  ; density from a neighbour
Level           EQU     Pages + 0x1100  ; density -> pressure level
Sways           EQU     Pages + 0x1200  ; time -> place of the glass: first
                                        ; as the slide grows, then for ever
Left_Limit      EQU     Pages + 0x1400  ; line -> how far left a ball can go
Right_Limit     EQU     Pages + 0x1500
Floor_Limit     EQU     Pages + 0x1600  ; place across -> how far down
Glass_High      EQU     Pages + 0x1700  ; the rest of the glass
PAGES_SIZE      EQU     0x1700

; Work space, not on the tape
Buffer          EQU     0x9600          ; a page for each screen column
Glass_Middle    EQU     0xB600          ; more of the glass; on the tape too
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
Vars            EQU     0xF200
Tops_Were       EQU     Vars            ; Tops of the picture on the screen
Times_Low       EQU     0xF300          ; 16 times a push, low and high
Falls_Low       EQU     0xF500          ; the same, plus gravity
Code_Low        EQU     0xF700          ; by place across the screen: code for
Code_High       EQU     0xF800          ; a ball there, low and high, and the
Column_Page     EQU     0xF900          ; page of the buffer it starts in
Stack_Top       EQU     0xFDF0
Int_Jump        EQU     0xFDFD
Int_Table       EQU     0xFE00

;================================================================
; Start - put the tables in place and start the interrupts
;================================================================
; Code to draw the rim and the base of the glass. This memory is slow while
; the TV draws the picture, but it runs at the start of a frame, before that
        ORG     0x7000
Low_Start:
        INCLUDE "glass_ends.inc"
Low_End:
        ASSERT  $ <= 0x8000

        ORG     0x8000
Start:
        DI
        LD      SP, Stack_Top
        LD      HL, Loaded_Pages
        LD      DE, Pages
        LD      BC, High_End - Pages
        LDIR
        LD      HL, Tape_End - 1        ; the last byte first, as the two
        LD      DE, Middle_End - 1      ; places overlap
        LD      BC, Middle_End - Glass_Middle
        LDDR
        CALL    Install_Interrupt

;================================================================
; Restart - an empty glass
;================================================================
Restart:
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
        EI

;================================================================
; Main loop - an update every two frames; at the end, play again. The
; picture is shown at the start of a frame, ahead of the TV's beam
;================================================================
Main_Loop:
        CALL    Liquid_Tick
        CALL    Liquid_Draw
Wait_Frame:
        LD      HL, Shown
.wait
        LD      A, (Frames)
        SUB     (HL)
        CP      PACE
        JR      NC, .ready
        HALT
        JR      .wait
.ready
        LD      A, (Frames)
        LD      (HL), A
Show_Now:
        CALL    Show
        LD      HL, (Time)
        LD      DE, -END_AT
        ADD     HL, DE
        JR      NC, Main_Loop
        JP      Restart

        INCLUDE "src/interrupt.asm"
        INCLUDE "src/liquid.asm"
Code_End:
Loaded_Pages:
        INCBIN  "liquid_pages.bin"
        ASSERT  $ - Loaded_Pages == PAGES_SIZE
        DISP    Glass_High
        INCLUDE "glass_left.inc"
High_End:
        ENT
Loaded_Middle:
        DISP    Glass_Middle
        INCLUDE "glass_right.inc"
Middle_End:
        ENT
Tape_End:
        ASSERT  Code_End <= Buffer && Tape_End <= Pages
        ASSERT  Buffer + 32 * 256 <= Glass_Middle && Middle_End <= Pages
        ASSERT  High_End <= Tops
        ASSERT  Loaded_Middle < Glass_Middle
        ASSERT  HIGH Push_X == 2 * LEVEL_BASE && (HIGH Push_X & 0x0F) == 0
        ASSERT  LOW Glass_List == 0

; The settings of the glass for one of its four places. After them come
; those of each column of its sides
GLASS_ENDS      EQU     0               ; code for the rim and the base,
GLASS_FLOOR     EQU     2               ; and for the glass by the floor
GLASS_FIRST     EQU     4               ; columns that Show copies
GLASS_LAST      EQU     5
GLASS_COLUMNS   EQU     6               ; columns with sides
GLASS_SIZE      EQU     7

SIDE_COLUMN     EQU     0               ; which column
SIDE_LOW        EQU     1               ; the line below its lowest cell
SIDE_COUNT      EQU     2               ; how many cells, from there up
SIDE_CELLS      EQU     3               ; 8 bytes for each
SIDE_WET        EQU     5               ; how many are in the buffer now
SIDE_SIZE       EQU     6

        ORG     Vars
Time:           DS      2               ; updates since the start
Frames:         DS      2               ; television frames
Shown:          DS      1               ; frame of the last picture
Count:          DS      1               ; balls so far
Offset:         DS      1               ; glass, from the middle
Offset_Was:     DS      1               ; in the picture on the screen
Column:         DS      1               ; column its settings count from
Column_1:       DS      1               ; and that column's page
Columns_Left:   DS      1               ; a counter
Glass_Now:      DS      2               ; settings for its place now
        ASSERT  $ <= Tops_Were + HIGH Buffer    ; Tops_Were uses the page
                                                ; numbers of the buffer
        SAVEBIN "builds/water-tank.bin", Low_Start, Tape_End - Low_Start

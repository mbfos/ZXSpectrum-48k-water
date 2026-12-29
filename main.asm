;================================================================
; Water Tank - 80 drops of water in a sliding glass tank, simulated
; live on a stock 48K ZX Spectrum
;
; This file has the memory map, the main loop and the variables. The
; water itself is in src/liquid.asm. Build with build.ps1, which first
; makes src/gen (tables and the code that draws drops) with Python.
;================================================================
        DEVICE  ZXSPECTRUM48

Frames          EQU     0x6006          ; television frames, two bytes
SCENE_CELLS     EQU     22 * 32         ; the last two rows stay black

; Ready-made tables, page aligned, 0xC000 to 0xE2FF
Pages           EQU     0xC000
Push_X          EQU     Pages           ; 16 pressures, one page each
Push_Y          EQU     Pages + 0x1000
Weight          EQU     Pages + 0x2000  ; density from a neighbour
Level           EQU     Pages + 0x2100  ; density -> pressure level
Sways           EQU     Pages + 0x2200  ; phase -> place of the tank
Tape_End        EQU     Pages + 0x2300

; Work space, not on the tape
Buffer          EQU     0x9600          ; a page for each screen column
Drops           EQU     0xE400          ; one page per property
Drop_X          EQU     Drops           ; whole pixels
Drop_Y          EQU     Drops + 0x100
Drop_Den        EQU     Drops + 0x200
Drop_Level      EQU     Drops + 0x300
Drop_VX7        EQU     Drops + 0x400   ; speed / 128
Drop_PX         EQU     Drops + 0x500   ; pushes from neighbours
Drop_VY7        EQU     Drops + 0x600
Drop_PY         EQU     Drops + 0x700
Drop_XL         EQU     Drops + 0x800   ; fractions of pixels
Drop_YL         EQU     Drops + 0x900
Drop_VX         EQU     Drops + 0xA00   ; low bytes, then high bytes
Drop_VY         EQU     Drops + 0xC00
Vars            EQU     0xF200
Times_Low       EQU     0xF300          ; 16 times a push, low and high
Stack_Top       EQU     0xFDF0
Int_Jump        EQU     0xFDFD
Int_Table       EQU     0xFE00

;================================================================
; Start - clear the screen, set the colours, start the interrupts
;================================================================
        ORG     0x8000
Start:
        DI
        XOR     A                       ; black border
        OUT     (0xFE), A
        LD      HL, 0x4000              ; black screen
        LD      DE, 0x4001
        LD      BC, 6911
        LD      (HL), L
        LDIR
        LD      SP, Stack_Top
        LD      HL, 0x5800
        LD      DE, 0x5801
        LD      BC, SCENE_CELLS - 1
        LD      (HL), WATER             ; one flat colour, but for the glass
        LDIR
        LD      HL, 0x5800 + (LAST_ROW + 1) * 32
        LD      B, 32
.base
        LD      (HL), GLASS
        INC     HL
        DJNZ    .base
        CALL    Install_Interrupt
        CALL    Liquid_Init
        EI

;================================================================
; Main loop - as fast as it will go; at the end, play again
;================================================================
Main_Loop:
        CALL    Liquid_Tick
Main_Draw:
        CALL    Liquid_Draw
        LD      A, (Time)
        CP      END_AT
        JR      NZ, Main_Loop
        JP      Start

        INCLUDE "src/interrupt.asm"
        INCLUDE "liquid_set.inc"
WATER_END       EQU     (LAST_ROW + 1) * 8      ; first line below the water
        INCLUDE "src/liquid.asm"
Code_End:
        ASSERT  Code_End <= Buffer
        ASSERT  FLOOR - RISE + 12 < WATER_END + 8 ; drops may dip just below the last line

        ORG     Pages
        INCBIN  "liquid_pages.bin"
        ASSERT  $ == Tape_End
        ASSERT  (HIGH Push_X & 0x1F) == 0       ; SET 4 finds Push_Y
        ASSERT  LOW Blob_List <= 0xD0 && Buffer + 32 * 256 <= Pages

        ORG     Vars
Time:           DS      1               ; updates since the start
Drop:           DS      1               ; the drop whose pairs are visited
Highest:        DS      1               ; place of the highest drop
Top_At:         DS      2               ; place in the list below
Tops:           DS      32              ; first line drawn, by column
Offset:         DS      1               ; tank, from the middle
Glass_1:        DS      1               ; column of each wall
Glass_2:        DS      1
Glass_1_Was:    DS      1               ; and where they were last time
Glass_2_Was:    DS      1
Bits_1:         DS      1               ; the pixels of each wall
Bits_2:         DS      1

        SAVEBIN "builds/water-tank.bin", Start, Tape_End - Start

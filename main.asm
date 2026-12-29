;================================================================
; Water Tank - glass balls that slosh like water in a sliding tank,
; simulated live on a stock 48K ZX Spectrum
;
; This file has the memory map, the main loop and the variables. The
; balls are in src/liquid.asm. Build with build.ps1, which first makes
; src/gen (tables and the code that draws balls) with Python.
;================================================================
        DEVICE  ZXSPECTRUM48
        INCLUDE "liquid_set.inc"

PACE            EQU     2               ; television frames per update

; Ready-made tables, page aligned. The tape has them straight after the
; code, and Start moves them here
Pages           EQU     0xC000
Push_X          EQU     Pages           ; 16 pressures, one page each
Push_Y          EQU     Pages + 0x1000
Weight          EQU     Pages + 0x2000  ; density from a neighbour
Level           EQU     Pages + 0x2100  ; density -> pressure level
Sways           EQU     Pages + 0x2200  ; phase -> place of the tank
PAGES_SIZE      EQU     0x2300

; Work space, not on the tape
Buffer          EQU     0x9600          ; a page for each screen column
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
        ORG     0x8000
Start:
        DI
        LD      SP, Stack_Top
        LD      HL, Loaded_Pages
        LD      DE, Pages
        LD      BC, PAGES_SIZE
        LDIR
        CALL    Install_Interrupt

;================================================================
; Restart - an empty screen, and the balls back in their block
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
        LD      (HL), GLASS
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
Tape_End:
        ASSERT  Tape_End - Loaded_Pages == PAGES_SIZE
        ASSERT  Code_End <= Buffer && Tape_End <= Pages
        ASSERT  Buffer + 32 * 256 <= Pages && Pages + PAGES_SIZE <= Tops
        ASSERT  HIGH Push_X == 2 * LEVEL_BASE && (HIGH Push_X & 0x1F) == 0

        ORG     Vars
Time:           DS      2               ; updates since the start
Frames:         DS      2               ; television frames
Shown:          DS      1               ; frame of the last picture
Offset:         DS      1               ; tank, from the middle
Glass_1:        DS      1               ; column of each wall
Glass_2:        DS      1
Glass_1_Was:    DS      1               ; and where they were last time
Glass_2_Was:    DS      1
Bits_1:         DS      1               ; the pixels of each wall
Bits_2:         DS      1
        ASSERT  $ <= Tops_Were + HIGH Buffer    ; Tops_Were uses the page
                                                ; numbers of the buffer
        SAVEBIN "builds/water-tank.bin", Start, Tape_End - Start

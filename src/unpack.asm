;================================================================
; Unpack - what the tape loads: the packed program, and code to unpack it
;
; tools/tape/pack.py describes the format, and packs the program so that it
; can be unpacked over itself: writing never catches up with reading. This
; code is just after the place where the program ends. Interrupts are off
; until the program starts them.
;================================================================
        DEVICE  ZXSPECTRUM48
        INCLUDE "tape_set.inc"          ; addresses, from the finished program

        ORG     PACKED
Packed:
        INCBIN  "builds/packed.bin"

Unpack:
        DI
        LD      SP, STACK_TOP           ; BASIC's stack will be covered
        LD      HL, PACKED
        LD      DE, IMAGE
        LD      A, 0x80                 ; no bits left
Literals:
        CALL    Gamma
        LDIR
        CALL    Bit
        JR      C, Match
        CALL    Gamma                   ; the same distance again
Copy:                                   ; BC bytes from Distance back
        PUSH    HL
Distance:
        ; Fix: this began as 0, but the packer starts from a distance of 1
        LD      HL, -1                  ; less than 0
        ADD     HL, DE
        LDIR
        POP     HL
        CALL    Bit
        JR      NC, Literals
Match:
        CALL    Gamma                   ; (distance - 1) / 128 + 1
        INC     B
        DEC     B
        JR      NZ, Unpacked            ; 256 is the end
        DEC     C
        EX      AF, AF'                 ; keep the bits
        LD      B, C
        LD      C, (HL)
        INC     HL
        SRL     B
        RR      C                       ; BC = distance - 1. Carry = a bit
        LD      A, C                    ; of the length
        CPL
        LD      (Distance + 1), A
        LD      A, B
        CPL
        LD      (Distance + 2), A
        LD      BC, 1
        JR      C, .short
        EX      AF, AF'
        CALL    Gamma_More
        INC     BC
        JR      Copy
.short
        EX      AF, AF'
        INC     BC
        JR      Copy

; Read a number into BC: its bits below the first, each after a 0
Gamma:
        LD      BC, 1
.next
        CALL    Bit
        RET     C
Gamma_More:
        CALL    Bit
        RL      C
        RL      B
        JR      Gamma.next

; Read a bit into the carry. A = the bits left, then a 1 that marks the end
Bit:
        ADD     A, A
        RET     NZ
        LD      A, (HL)
        INC     HL
        RLA
        RET

;----------------------------------------------------------------
; Some tables are packed as differences, as they change evenly
;----------------------------------------------------------------
Unpacked:
        LD      DE, SPANS               ; each pair less the pair before
        LD      HL, SPANS + 2
        LD      BC, SPANS_SIZE - 2
        CALL    Add_Up
        LD      DE, TIPS                ; the same for rows of eight,
        LD      HL, TIPS + 8
        LD      BC, TIPS_SIZE - 8
        CALL    Add_Up
        LD      DE, POSES               ; and of four
        LD      HL, POSES + 4
        LD      BC, POSES_SIZE - 4
        CALL    Add_Up

; The lines of the glass in each picture are less those in the one before
        LD      IX, TIPS
        LD      B, PICTURES - 1
.picture
        LD      E, (IX + 0)             ; DE = the one before
        LD      D, (IX + 1)
        LD      L, (IX + 8)
        LD      H, (IX + 9)
        LD      C, 4
.way
        CALL    Add_Byte                ; how many lines, 4 bytes each
        ADD     A, A
        ADD     A, A
        JR      Z, .no_lines
        PUSH    BC
        LD      B, A
.line_byte
        CALL    Add_Byte
        DJNZ    .line_byte
        POP     BC
.no_lines
        DEC     C
        JR      NZ, .way
        LD      DE, 8
        ADD     IX, DE
        DJNZ    .picture
        LD      DE, PUSH_X              ; pushes down are those along, with
        LD      HL, PUSH_Y              ; the two halves of the place swapped
.push
        LD      A, L
        RLCA
        RLCA
        RLCA
        RLCA
        LD      E, A
        LD      A, (DE)
        LD      (HL), A
        INC     L
        JR      NZ, .push
        INC     D
        INC     H
        LD      A, H
        CP      HIGH PUSH_Y + 8
        JR      NZ, .push
        JP      START

; Add to each of BC bytes at HL the one at DE
Add_Up:
        CALL    Add_Byte
        DEC     BC
        LD      A, B
        OR      C
        JR      NZ, Add_Up
        RET
Add_Byte:
        LD      A, (DE)
        ADD     A, (HL)
        LD      (HL), A
        INC     DE
        INC     HL
        RET
Unpack_End:
        ASSERT  PACKED > 0x6000 && Unpack >= IMAGE_END + SPARE - 8
        ASSERT  Unpack_End <= STACK_TOP - 64
        SAVEBIN "builds/water-tank_tape.bin", PACKED, Unpack_End - PACKED

;----------------------------------------------------------------
; Interrupt - count television frames
;
; The ROM's own routine would write through IY. This one also works
; while SP is reading data: the return address has just overwritten the
; last word popped, so if DE holds that word, pushing it repairs it.
;----------------------------------------------------------------
Install_Interrupt:
        LD      HL, Int_Table           ; 257 bytes of 0xFD
        LD      DE, Int_Table + 1
        LD      BC, 256
        LD      (HL), HIGH Int_Jump
        LDIR
        LD      A, 0xC3                 ; JP Interrupt
        LD      (Int_Jump), A
        LD      HL, Interrupt
        LD      (Int_Jump + 1), HL
        LD      A, HIGH Int_Table
        LD      I, A
        IM      2
        RET

Interrupt:
        LD      (Int_HL + 1), HL
        POP     HL
        LD      (Int_Return + 1), HL
        PUSH    DE
        INC     SP
        INC     SP
        LD      HL, (Frames)
        INC     HL                      ; changes no flags
        LD      (Frames), HL
Int_HL:
        LD      HL, 0
        EI
Int_Return:
        JP      0

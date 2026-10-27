; Writes $00-$FF to $7000-$70FF and returns (memory-read test: in a 128K
; launch that page goes back to aux when the program returns)
        .org $0900
start:  ldx #0
:       txa
        sta $7000,x
        inx
        bne :-
        rts

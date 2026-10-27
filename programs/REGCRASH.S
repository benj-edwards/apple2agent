; Prints HI, pushes $AB $CD, then crashes into BRK with A=$11 X=$22 Y=$33
; (crash-report test: registers, stack and screen in the snapshot)
        .org $0900
start:  lda #$C8
        jsr $FDED
        lda #$C9
        jsr $FDED
        lda #$AB
        pha
        lda #$CD
        pha
        ldx #$22
        ldy #$33
        lda #$11
        brk
        .byte 0

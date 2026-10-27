        .org $0800
PTR     = $06
start:  sta $C006
        ldx #1
@s:     txa
        ora #$C0
        sta PTR+1
        lda #0
        sta PTR
        txa
        asl a
        asl a
        asl a
        asl a
        asl a
        sta DSTL+1
        ldy #0
@c:     lda (PTR),y
DSTL:   sta $1000,y
        iny
        cpy #16
        bne @c
        ldy #$FB
        lda (PTR),y
        ldy #16
        jsr putb
        ldy #$FF
        lda (PTR),y
        ldy #17
        jsr putb
        inx
        cpx #8
        bne @s
@w:     lda $C000
        bpl @w
        sta $C010
        rts
putb:   pha
        lda DSTL+1
        sta P2+1
        pla
P2:     sta $1000,y
        rts

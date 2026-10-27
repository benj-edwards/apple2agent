; SIMCITY //e - a double hi-res city builder
; 32x32 map, 20x16 tile view, mouse + keyboard
        .org $4000

DP      = $50
TP      = $52
SRC     = $54
DST     = $56
MP      = $58
MP2     = $5A
TXP     = $5C
STRP    = $5E
MVEC    = $60
ACC     = $62
QH      = $66
QT      = $68
T0      = $70
T1      = $71
T2      = $72
T3      = $73

MAP     = $9000
PWR     = $9400
QBUF    = $9800

KBD     = $C000
STROBE  = $C010
SPKR    = $C030
VBL     = $C019

NTILES  = 55
MONLEN  = 128
PLANTCAP = 40

M_WELCOME = 0
M_FUNDS   = 1
M_CANT    = 2
M_WATER   = 3
M_PLSPACE = 4
M_PLANT   = 5
M_BROWN   = 6
M_NEEDPWR = 7
M_WANTR   = 8
M_STABLE  = 11
M_PAUSE   = 12

.macro PRAT row, col, str
        lda #row
        sta TROW
        lda #col
        sta TCOL
        lda #<str
        sta STRP
        lda #>str
        sta STRP+1
        jsr prstr
.endmacro

start:
        cld
        tsx
        stx savesp
        jsr mkrows
        jsr mktabs
        jsr cvtiles
        lda #0
        sta curvis
        sta ptrvis
        sta paused
        sta blink
        sta tool
        sta mheld
        sta INV
        lda $4E
        sta seed
        lda $4F
        sta seed+1
        jsr initmouse
        jsr dispon
        jsr clrbot
        lda #6
        sta vx
        lda #8
        sta vy
title:
        jsr newmap
        jsr cleartext
        jsr drawview
        jsr titletext
        sta STROBE
@wait:  inc seed
        bne :+
        inc seed+1
:       lda KBD
        bpl @mouse
        sta STROBE
        and #$7F
        cmp #$1B
        bne :+
        jmp quit
:       and #$DF
        cmp #'N'
        beq title
        jmp game
@mouse: lda mslot
        beq @wait
        ldy #$14
        jsr mcall
        ldx mslot
        lda $0778,x
        bpl @wait
@rel:   ldy #$14
        jsr mcall
        ldx mslot
        lda $0778,x
        bmi @rel
        jmp game

game:
        lda #<20000
        sta funds
        lda #>20000
        sta funds+1
        lda #0
        sta mon
        sta tool
        sta paused
        sta tick
        sta blink
        sta msgtime
        sta brown
        sta ptrvis
        sta mheld
        sta pwrdirty
        lda #<1900
        sta year
        lda #>1900
        sta year+1
        lda #MONLEN
        sta mtimer
        lda vx
        clc
        adc #10
        sta cx
        lda vy
        clc
        adc #8
        sta cy
        lda #$FF
        sta lax
        sta ompx
        jsr cleartext
        jsr census
        jsr demand
        jsr drawstatus
        jsr drawtools
        jsr drawhelp
        jsr drawarrows
        lda #M_WELCOME
        jsr msg
        jsr showcur
        sta STROBE
mainloop:
        jsr waitvbl
        inc tick
        jsr pollmouse
        jsr pollkeys
        lda msgtime
        beq :+
        dec msgtime
:       lda tick
        and #31
        bne @nb
        lda pwrdirty
        beq :+
        jsr dopower
:       lda blink
        eor #1
        sta blink
        lda #0
        sta ZMODE
        jsr zonescan
@nb:    lda paused
        bne mainloop
        dec mtimer
        bne mainloop
        lda #MONLEN
        sta mtimer
        jsr month
        jmp mainloop

quit:
        ldx savesp
        txs
        lda mslot
        beq :+
        lda #0
        ldy #$12
        jsr mcall
:       sta $C051
        sta $C052
        sta $C054
        sta $C056
        sta $C05F
        sta $C00E
        sta $C00C
        sta $C000
        sta STROBE
        rts

dispon:
        sta $C001
        sta $C00D
        sta $C00F
        sta $C057
        sta $C053
        sta $C05E
        sta $C054
        sta $C050
        rts

; clear graphics rows 160-191 (under the text lines)
clrbot:
        ldx #160
@r:     lda rowlo,x
        sta DP
        lda rowhi,x
        sta DP+1
        lda #0
        ldy #39
        sta $C055
@a:     sta (DP),y
        dey
        bpl @a
        sta $C054
        ldy #39
@m:     sta (DP),y
        dey
        bpl @m
        inx
        cpx #192
        bne @r
        rts

waitvbl:
        ldx #0
        ldy #12
@a:     lda VBL
        bmi @b0
        dex
        bne @a
        dey
        bne @a
        rts
@b0:    ldx #0
        ldy #12
@b:     lda VBL
        bpl @r
        dex
        bne @b
        dey
        bne @b
@r:     rts

;---------------- tables
mkrows:
        ldx #0
@l:     txa
        and #7
        asl a
        asl a
        ora #$20
        sta rowhi,x
        txa
        lsr a
        lsr a
        lsr a
        and #7
        lsr a
        php
        clc
        adc rowhi,x
        sta rowhi,x
        lda #0
        plp
        ror a
        sta rowlo,x
        txa
        asl a
        rol a
        rol a
        and #3
        tay
        lda rowlo,x
        ora tab28,y
        sta rowlo,x
        inx
        cpx #192
        bne @l
        rts
tab28:  .byte 0,$28,$50

mktabs:
        ldx #0
        lda #0
@m10:   sta mul10,x
        clc
        adc #10
        inx
        cpx #20
        bne @m10
        ldx #0
        ldy #0
        stx T0
@d7:    tya
        sta div7,x
        inc T0
        lda T0
        cmp #7
        bne :+
        lda #0
        sta T0
        iny
:       inx
        cpx #140
        bne @d7
        ldx #0
        ldy #0
        stx T0
@d10:   tya
        sta div10,x
        inc T0
        lda T0
        cmp #10
        bne :+
        lda #0
        sta T0
        iny
:       inx
        cpx #192
        bne @d10
        lda #<tiles
        sta T0
        lda #>tiles
        sta T1
        ldx #0
@tp:    lda T0
        sta tplo,x
        lda T1
        sta tphi,x
        lda T0
        clc
        adc #40
        sta T0
        bcc :+
        inc T1
:       inx
        cpx #NTILES
        bne @tp
        ldx #0
@mr:    txa
        asl a
        asl a
        asl a
        asl a
        asl a
        sta maplo,x
        txa
        lsr a
        lsr a
        lsr a
        clc
        adc #>MAP
        sta maphi,x
        inx
        cpx #32
        bne @mr
        rts

; convert ASCII hex art (7 px x 10 rows per tile) to DHGR bytes
; each row stored as aux0, aux1, main0, main1
cvtiles:
        lda #<art
        sta SRC
        lda #>art
        sta SRC+1
        lda #<tiles
        sta DST
        lda #>tiles
        sta DST+1
@row:   lda #0
        sta ACC
        sta ACC+1
        sta ACC+2
        sta ACC+3
        ldy #6
@px:    ldx #4
@sh:    jsr @sh1
        dex
        bne @sh
        lda (SRC),y
        cmp #$41
        bcc @dig
        sbc #$37
        bne @or
@dig:   and #$0F
@or:    ora ACC
        sta ACC
        dey
        bpl @px
        ldy #0
        lda ACC
        and #$7F
        sta (DST),y
        jsr @sh1
        lda ACC+1
        and #$7F
        ldy #2
        sta (DST),y
        jsr @sh1
        lda ACC+2
        and #$7F
        ldy #1
        sta (DST),y
        jsr @sh1
        lda ACC+3
        and #$7F
        ldy #3
        sta (DST),y
        lda SRC
        clc
        adc #7
        sta SRC
        bcc :+
        inc SRC+1
:       lda DST
        clc
        adc #4
        sta DST
        bcc :+
        inc DST+1
:       lda SRC
        cmp #<artend
        lda SRC+1
        sbc #>artend
        bcc @row
        rts
@sh1:   asl ACC
        rol ACC+1
        rol ACC+2
        rol ACC+3
        rts

;---------------- tile drawing
; A = gfx index, DCOL 0-19, DROW 0-15
drawgfx:
        tay
        lda tplo,y
        sta TP
        lda tphi,y
        sta TP+1
        ldy DROW
        lda mul10,y
        sta RROW
        lda DCOL
        asl a
        sta COL2
        lda #10
        sta RCNT
@r:     ldx RROW
        lda rowlo,x
        clc
        adc COL2
        sta DP
        lda rowhi,x
        sta DP+1
        sta $C055
        ldy #0
        lda (TP),y
        sta (DP),y
        iny
        lda (TP),y
        sta (DP),y
        sta $C054
        iny
        lda (TP),y
        ldy #0
        sta (DP),y
        ldy #3
        lda (TP),y
        ldy #1
        sta (DP),y
        lda TP
        clc
        adc #4
        sta TP
        bcc :+
        inc TP+1
:       inc RROW
        dec RCNT
        bne @r
        rts

; white frame around tile DCOL,DROW
drawframe:
        ldy DROW
        lda mul10,y
        sta RROW
        lda DCOL
        asl a
        sta COL2
        ldx RROW
        jsr @full
        lda #8
        sta RCNT
@l:     inc RROW
        ldx RROW
        lda rowlo,x
        clc
        adc COL2
        sta DP
        lda rowhi,x
        sta DP+1
        ldy #0
        sta $C055
        lda (DP),y
        ora #$0F
        sta (DP),y
        sta $C054
        iny
        lda (DP),y
        ora #$78
        sta (DP),y
        dec RCNT
        bne @l
        inc RROW
        ldx RROW
@full:  lda rowlo,x
        clc
        adc COL2
        sta DP
        lda rowhi,x
        sta DP+1
        lda #$7F
        ldy #0
        sta $C055
        sta (DP),y
        iny
        sta (DP),y
        sta $C054
        sta (DP),y
        dey
        sta (DP),y
        rts

; X=mx Y=my -> A = map value
peekmap:
        lda maplo,y
        sta MP2
        lda maphi,y
        sta MP2+1
        txa
        tay
        lda (MP2),y
        rts

; X=mx Y=my -> A = gfx index
getgfx:
        stx GX
        sty GY
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        txa
        tay
        lda (MP),y
        cmp #8
        bcs @hi
        cmp #3
        beq @road
        cmp #4
        beq @wire
        cmp #6
        beq @cross
        tax
        lda simgfx,x
        rts
@road:  lda #1
        jsr nmask
        clc
        adc #4
        rts
@wire:  lda #2
        jsr nmask
        clc
        adc #20
        rts
@cross: lda #1
        jsr nmask
        and #5
        beq :+
        lda #53
        rts
:       lda #54
        rts
@hi:    cmp #20
        bcs @plant
        adc #28
        sta GT
        lda blink
        beq @z
        lda MP+1
        clc
        adc #4
        sta MP+1
        lda (MP),y
        and #1
        bne @z
        lda #52
        rts
@z:     lda GT
        rts
@plant: adc #27
        rts
simgfx: .byte 0,1,2,0,0,3,0,0

; neighbor mask N1 E2 S4 W8 of class bits A, around GX,GY
nmask:
        sta CLS
        lda #0
        sta MASK
        ldy GY
        beq @e
        dey
        ldx GX
        jsr peekmap
        tax
        lda cls,x
        and CLS
        beq @e
        lda #1
        sta MASK
@e:     ldx GX
        cpx #31
        beq @s
        inx
        ldy GY
        jsr peekmap
        tax
        lda cls,x
        and CLS
        beq @s
        lda MASK
        ora #2
        sta MASK
@s:     ldy GY
        cpy #31
        beq @w
        iny
        ldx GX
        jsr peekmap
        tax
        lda cls,x
        and CLS
        beq @w
        lda MASK
        ora #4
        sta MASK
@w:     ldx GX
        beq @d
        dex
        ldy GY
        jsr peekmap
        tax
        lda cls,x
        and CLS
        beq @d
        lda MASK
        ora #8
        sta MASK
@d:     lda MASK
        rts

; class bits per map type: 1 = road, 2 = conducts power
cls:    .byte 0,0,0,1,2,0,3,0
        .byte 2,2,2,2,2,2,2,2,2,2,2,2
        .byte 2,2,2,2,0,0,0,0,0,0,0,0

; draw map tile X=mx Y=my if it is in view
drawmap:
        txa
        sec
        sbc vx
        bcc @no
        cmp #20
        bcs @no
        sta DCOL
        tya
        sec
        sbc vy
        bcc @no
        cmp #16
        bcs @no
        sta DROW
        jsr getgfx
        jsr drawgfx
        lda curvis
        beq @no
        lda GX
        cmp cx
        bne @no
        lda GY
        cmp cy
        bne @no
        jmp drawframe
@no:    rts

drawview:
        lda #0
        sta VR
@r:     lda #0
        sta VC
@c:     lda vx
        clc
        adc VC
        tax
        lda vy
        clc
        adc VR
        tay
        jsr drawmap
        inc VC
        lda VC
        cmp #20
        bne @c
        inc VR
        lda VR
        cmp #16
        bne @r
        rts

; redraw zones in view: ZMODE 0 = unpowered, 1 = power changed
zonescan:
        lda #0
        sta VR
@r:     lda #0
        sta VC
@c:     lda vy
        clc
        adc VR
        tay
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        lda vx
        clc
        adc VC
        tay
        lda (MP),y
        cmp #8
        bcc @n
        cmp #20
        bcs @n
        lda MP+1
        clc
        adc #4
        sta MP+1
        lda (MP),y
        sta T0
        ldx ZMODE
        bne @chg
        and #1
        eor #1
        jmp @t
@chg:   lsr a
        eor T0
        and #1
@t:     beq @n
        lda vx
        clc
        adc VC
        tax
        lda vy
        clc
        adc VR
        tay
        jsr drawmap
@n:     inc VC
        lda VC
        cmp #20
        bne @c
        inc VR
        lda VR
        cmp #16
        bne @r
        rts

showcur:
        lda #1
        sta curvis
        lda cx
        sec
        sbc vx
        sta DCOL
        lda cy
        sec
        sbc vy
        sta DROW
        jmp drawframe

hidecur:
        lda curvis
        beq @r
        lda #0
        sta curvis
        ldx cx
        ldy cy
        jmp drawmap
@r:     rts

; redraw map rect RX0..RX1, RY0..RY1 (signed, clamped)
redrawrect:
        lda RX0
        bpl :+
        lda #0
        sta RX0
:       lda RY0
        bpl :+
        lda #0
        sta RY0
:       lda RX1
        cmp #32
        bcc :+
        lda #31
        sta RX1
:       lda RY1
        cmp #32
        bcc :+
        lda #31
        sta RY1
:       lda RY0
        sta RYY
@y:     lda RX0
        sta RXX
@x:     ldx RXX
        ldy RYY
        jsr drawmap
        inc RXX
        lda RX1
        cmp RXX
        bcs @x
        inc RYY
        lda RY1
        cmp RYY
        bcs @y
        rts

; redraw 3x3 around X=mx Y=my
redraw3:
        dex
        stx RX0
        inx
        inx
        stx RX1
        dey
        sty RY0
        iny
        iny
        sty RY1
        jmp redrawrect

;---------------- 80-column text (rows 20-23)
txtlo:  .byte $50,$D0,$50,$D0
txthi:  .byte $06,$06,$07,$07

; A = screen code at TROW/TCOL, advance (respects mouse pointer)
putc:
        ldx ptrvis
        beq @w
        ldx TROW
        cpx prow
        bne @w
        ldx TCOL
        cpx pcol
        bne @w
        sta ptrsave
        inc TCOL
        rts
@w:     jsr rawput
        inc TCOL
        rts

rawput:
        pha
        ldx TROW
        lda txtlo-20,x
        sta TXP
        lda txthi-20,x
        sta TXP+1
        lda TCOL
        lsr a
        tay
        pla
        bcs @m
        sta $C055
        sta (TXP),y
        sta $C054
        rts
@m:     sta (TXP),y
        rts

rawget:
        ldx TROW
        lda txtlo-20,x
        sta TXP
        lda txthi-20,x
        sta TXP+1
        lda TCOL
        lsr a
        tay
        bcs @m
        sta $C055
        lda (TXP),y
        sta $C054
        rts
@m:     lda (TXP),y
        rts

; A = ASCII char, INV = 1 for inverse
prch:
        ldx INV
        beq @n
        cmp #$60
        bcs @p
        and #$3F
        jmp putc
@n:     ora #$80
@p:     jmp putc

prstr:
        ldy #0
@l:     lda (STRP),y
        beq @d
        sty SY
        jsr prch
        ldy SY
        iny
        bne @l
@d:     rts

; print spaces until TCOL = A
padto:
        sta PADC
@l:     lda TCOL
        cmp PADC
        bcs @d
        lda #' '
        jsr prch
        jmp @l
@d:     rts

; print 16-bit NUM in decimal
prdec:
        lda #0
        sta LZ
        ldx #0
@p:     stx SX
        ldy #0
@s:     lda NUM
        sec
        sbc p10lo,x
        sta T0
        lda NUM+1
        sbc p10hi,x
        bcc @dg
        sta NUM+1
        lda T0
        sta NUM
        iny
        bne @s
@dg:    tya
        bne @pr
        lda LZ
        bne @pr0
        cpx #4
        bne @nx
@pr0:   lda #0
@pr:    ora #$30
        ldx #1
        stx LZ
        jsr prch
@nx:    ldx SX
        inx
        cpx #5
        bne @p
        rts
p10lo:  .byte <10000,<1000,<100,<10,1
p10hi:  .byte >10000,>1000,>100,>10,0

cleartext:
        ldx #39
@l:     lda #$A0
        sta $0650,x
        sta $06D0,x
        sta $0750,x
        sta $07D0,x
        sta $C055
        sta $0650,x
        sta $06D0,x
        sta $0750,x
        sta $07D0,x
        sta $C054
        dex
        bpl @l
        lda #0
        sta ptrvis
        rts

titletext:
        lda #1
        sta INV
        PRAT 20,17,s_t1
        lda #0
        sta INV
        PRAT 21,8,s_t2
        PRAT 22,13,s_t3
        PRAT 23,12,s_t4
        rts

drawstatus:
        lda #0
        sta INV
        PRAT 20,0,s_funds
        lda funds
        sta NUM
        lda funds+1
        sta NUM+1
        jsr prdec
        lda #14
        jsr padto
        PRAT 20,14,s_pop
        lda rpop
        ora rpop+1
        beq @z
        lda rpop
        sta NUM
        lda rpop+1
        sta NUM+1
        jsr prdec
        lda #'0'
        jsr prch
@z:     lda #'0'
        jsr prch
        lda #27
        jsr padto
        lda mon
        asl a
        clc
        adc mon
        tax
        ldy #3
@mn:    lda monnames,x
        stx SX
        sty SY
        jsr prch
        ldx SX
        ldy SY
        inx
        dey
        bne @mn
        lda #' '
        jsr prch
        lda year
        sta NUM
        lda year+1
        sta NUM+1
        jsr prdec
        lda #40
        jsr padto
        lda #'R'
        jsr prch
        lda dR
        jsr prbar
        lda #'C'
        jsr prch
        lda dC
        jsr prbar
        lda #'I'
        jsr prch
        lda dI
        jsr prbar
        lda paused
        beq @np
        PRAT 20,74,s_paused
        rts
@np:    lda #80
        jmp padto

; A = signed demand -7..7
prbar:
        sta BARV
        lda #':'
        jsr prch
        lda TCOL
        clc
        adc #9
        sta BARE
        lda BARV
        beq @pad
        bmi @neg
@pl:    lda #'+'
        jsr prch
        dec BARV
        bne @pl
        beq @pad
@neg:   lda #'-'
        jsr prch
        inc BARV
        bne @neg
@pad:   lda BARE
        jmp padto

drawtools:
        lda #0
        sta TI
@l:     ldx #0
        lda TI
        cmp tool
        bne :+
        inx
:       stx INV
        lda #22
        sta TROW
        ldx TI
        lda mul10,x
        sta TCOL
        lda TI
        asl a
        tax
        lda toolnames,x
        sta STRP
        lda toolnames+1,x
        sta STRP+1
        jsr prstr
        lda #0
        sta INV
        lda #' '
        jsr prch
        inc TI
        lda TI
        cmp #8
        bne @l
        rts

drawhelp:
        lda #0
        sta INV
        PRAT 23,0,s_cost
        ldx tool
        lda costlo,x
        sta NUM
        lda costhi,x
        sta NUM+1
        jsr prdec
        lda #12
        jsr padto
        PRAT 23,12,s_help
        lda #80
        jmp padto

drawarrows:
        lda #21
        sta TROW
        lda #72
        sta TCOL
        lda #$48
        jsr putc
        lda #$A0
        jsr putc
        lda #$55
        jsr putc
        lda #$A0
        jsr putc
        lda #$4B
        jsr putc
        lda #$A0
        jsr putc
        lda #$4A
        jsr putc
        rts

; A = message number
msg:
        asl a
        tax
        lda msgtab,x
        sta STRP
        lda msgtab+1,x
        sta STRP+1
        lda #0
        sta INV
        sta TCOL
        lda #21
        sta TROW
        jsr prstr
        lda #71
        jsr padto
        lda #240
        sta msgtime
        rts

msgbeep:
        jsr msg
        jmp beep

;---------------- mouse
initmouse:
        lda #0
        sta mslot
        sta $C006
        ldx #7
@l:     txa
        ora #$C0
        sta MVEC+1
        lda #0
        sta MVEC
        ldy #5
        lda (MVEC),y
        cmp #$38
        bne @n
        ldy #7
        lda (MVEC),y
        cmp #$18
        bne @n
        ldy #$0B
        lda (MVEC),y
        cmp #$01
        bne @n
        ldy #$0C
        lda (MVEC),y
        cmp #$20
        beq @found
@n:     dex
        bne @l
        rts
@found: stx mslot
        txa
        ora #$C0
        sta mslotc
        txa
        asl a
        asl a
        asl a
        asl a
        sta mslot16
        lda #1
        ldy #$12
        jsr mcall
        ldy #$19
        jsr mcall
        lda #0
        sta $0478
        sta $0578
        lda #<279
        sta $04F8
        lda #>279
        sta $05F8
        lda #0
        ldy #$17
        jsr mcall
        lda #0
        sta $0478
        sta $0578
        sta $05F8
        lda #191
        sta $04F8
        lda #1
        ldy #$17
        jsr mcall
        ldx mslot
        lda #140
        sta $0478,x
        lda #80
        sta $04F8,x
        lda #0
        sta $0578,x
        sta $05F8,x
        ldy #$16
        jsr mcall
        lda #1
        ldy #$12
        jmp mcall

; Y = firmware entry offset, A = parameter
mcall:
        sta MPARM
        lda mslotc
        sta MVEC+1
        lda #0
        sta MVEC
        lda (MVEC),y
        sta MVEC
        lda MPARM
        ldx mslotc
        ldy mslot16
        php
        sei
        jsr @go
        plp
        rts
@go:    jmp (MVEC)

pollmouse:
        lda mslot
        bne :+
        rts
:       ldy #$14
        jsr mcall
        ldx mslot
        lda $0578,x
        lsr a
        lda $0478,x
        ror a
        cmp #140
        bcc :+
        lda #139
:       sta mpx
        lda $04F8,x
        sta mpy
        lda $0778,x
        sta mst
        lda mpx
        cmp ompx
        bne @mv
        lda mpy
        cmp ompy
        beq @btn
@mv:    lda mpx
        sta ompx
        lda mpy
        sta ompy
        jsr mousemoved
@btn:   lda mst
        bmi @down
        lda #0
        sta mheld
        rts
@down:  lda mheld
        bne @held
        lda #1
        sta mheld
        jmp mclick
@held:  lda mpy
        cmp #160
        bcs @r
        lda cx
        cmp lax
        bne @ap
        lda cy
        cmp lay
        beq @r
@ap:    jmp mapapply
@r:     rts

mousemoved:
        lda mpy
        cmp #160
        bcs @txt
        jsr hideptr
        ldx mpx
        lda div7,x
        clc
        adc vx
        sta NX
        ldy mpy
        lda div10,y
        clc
        adc vy
        sta NY
        lda NX
        cmp cx
        bne @mv
        lda NY
        cmp cy
        beq @r
@mv:    jsr hidecur
        lda NX
        sta cx
        lda NY
        sta cy
        jmp showcur
@r:     rts
@txt:   lda mpy
        sec
        sbc #160
        lsr a
        lsr a
        lsr a
        clc
        adc #20
        sta NROW
        jsr mcol80
        sta NCOL
        lda ptrvis
        beq @sh
        lda NROW
        cmp prow
        bne @mvp
        lda NCOL
        cmp pcol
        beq @r
@mvp:   jsr hideptr
@sh:    lda NROW
        sta prow
        lda NCOL
        sta pcol
        jmp showptr

; text column 0-79 under the mouse
mcol80:
        ldx mpx
        lda div7,x
        sta T0
        asl a
        asl a
        sta T1
        lda T0
        asl a
        asl a
        asl a
        sec
        sbc T0
        sta T2
        lda mpx
        sec
        sbc T2
        tax
        lda m4tab,x
        clc
        adc T1
        rts
m4tab:  .byte 0,0,1,1,2,2,3

showptr:
        lda prow
        sta TROW
        lda pcol
        sta TCOL
        jsr rawget
        sta ptrsave
        lda #$42
        jsr rawput
        lda #1
        sta ptrvis
        rts

hideptr:
        lda ptrvis
        beq @r
        lda #0
        sta ptrvis
        lda prow
        sta TROW
        lda pcol
        sta TCOL
        lda ptrsave
        jsr rawput
@r:     rts

mclick:
        lda mpy
        cmp #160
        bcs @txt
        jmp mapapply
@txt:   sec
        sbc #160
        lsr a
        lsr a
        lsr a
        cmp #2
        beq @tool
        cmp #1
        bne @r
        jsr mcol80
        cmp #72
        bcc @r
        sec
        sbc #72
        lsr a
        tax
        jmp scrolldir
@tool:  jsr mcol80
        ldx #0
@d:     cmp #10
        bcc @t
        sbc #10
        inx
        bne @d
@t:     txa
        jmp seltool
@r:     rts

mapapply:
        lda cx
        sta lax
        lda cy
        sta lay
        jmp apply

;---------------- keyboard
pollkeys:
        lda KBD
        bmi :+
        rts
:       sta STROBE
        and #$7F
        cmp #$1B
        bne :+
        jmp quit
:       cmp #$60
        bcc :+
        and #$DF
:       cmp #'I'
        bne :+
        ldx #0
        ldy #$FF
        jmp movecur
:       cmp #'K'
        bne :+
        ldx #0
        ldy #1
        jmp movecur
:       cmp #'J'
        bne :+
        ldx #$FF
        ldy #0
        jmp movecur
:       cmp #'L'
        bne :+
        ldx #1
        ldy #0
        jmp movecur
:       cmp #' '
        beq @ap
        cmp #$0D
        bne :+
@ap:    jmp apply
:       cmp #8
        bne :+
        ldx #0
        jmp scrolldir
:       cmp #21
        bne :+
        ldx #1
        jmp scrolldir
:       cmp #11
        bne :+
        ldx #2
        jmp scrolldir
:       cmp #10
        bne :+
        ldx #3
        jmp scrolldir
:       cmp #'P'
        bne :+
        jmp togglepause
:       cmp #'1'
        bcc @r
        cmp #'9'
        bcs @r
        sec
        sbc #'1'
        jmp seltool
@r:     rts

seltool:
        sta tool
        jsr drawtools
        jmp drawhelp

togglepause:
        lda paused
        eor #1
        sta paused
        beq :+
        lda #M_PAUSE
        jsr msg
        lda #0
        sta msgtime
        jmp drawstatus
:       lda #0
        sta msgtime
        jsr tips
        jmp drawstatus

; X = dx, Y = dy (signed)
movecur:
        stx DX
        sty DY
        jsr hidecur
        lda #0
        sta SCRL
        lda cx
        clc
        adc DX
        cmp #32
        bcs :+
        sta cx
:       lda cy
        clc
        adc DY
        cmp #32
        bcs :+
        sta cy
:       lda cx
        cmp vx
        bcs @c1
        lda vx
        sec
        sbc #4
        bcs :+
        lda #0
:       sta vx
        inc SCRL
@c1:    lda vx
        clc
        adc #19
        cmp cx
        bcs @c2
        lda vx
        clc
        adc #4
        cmp #13
        bcc :+
        lda #12
:       sta vx
        inc SCRL
@c2:    lda cy
        cmp vy
        bcs @c3
        lda vy
        sec
        sbc #4
        bcs :+
        lda #0
:       sta vy
        inc SCRL
@c3:    lda vy
        clc
        adc #15
        cmp cy
        bcs @c4
        lda vy
        clc
        adc #4
        cmp #17
        bcc :+
        lda #16
:       sta vy
        inc SCRL
@c4:    lda SCRL
        beq :+
        jsr drawview
:       jmp showcur

; X = 0 left, 1 right, 2 up, 3 down
scrolldir:
        lda vx
        sta T2
        lda vy
        sta T3
        cpx #0
        bne @n0
        lda vx
        sec
        sbc #4
        bcs :+
        lda #0
:       sta vx
        jmp @done
@n0:    cpx #1
        bne @n1
        lda vx
        clc
        adc #4
        cmp #13
        bcc :+
        lda #12
:       sta vx
        jmp @done
@n1:    cpx #2
        bne @n2
        lda vy
        sec
        sbc #4
        bcs :+
        lda #0
:       sta vy
        jmp @done
@n2:    lda vy
        clc
        adc #4
        cmp #17
        bcc :+
        lda #16
:       sta vy
@done:  lda vx
        cmp T2
        bne @chg
        lda vy
        cmp T3
        bne @chg
        rts
@chg:   lda #0
        sta curvis
        lda cx
        cmp vx
        bcs :+
        lda vx
        sta cx
:       lda vx
        clc
        adc #19
        cmp cx
        bcs :+
        sta cx
:       lda cy
        cmp vy
        bcs :+
        lda vy
        sta cy
:       lda vy
        clc
        adc #15
        cmp cy
        bcs :+
        sta cy
:       jsr drawview
        jmp showcur

;---------------- tools
apply:
        ldx cx
        ldy cy
        jsr peekmap
        sta CT
        ldx tool
        lda costlo,x
        sta COST
        lda costhi,x
        sta COST+1
        lda tool
        asl a
        tax
        lda tooljmp+1,x
        pha
        lda tooljmp,x
        pha
        rts
tooljmp: .word t_dozer-1,t_road-1,t_wire-1,t_zone-1
        .word t_zone-1,t_zone-1,t_park-1,t_plant-1

isclear:
        lda CT
isclr2: cmp #0
        beq :+
        cmp #2
:       rts

t_dozer:
        lda CT
        beq @r
        cmp #1
        beq @wat
        cmp #20
        bcs @pl
        jsr spend
        bcs @r
        lda #0
        jmp setcur
@wat:   lda #M_WATER
        jmp msgbeep
@pl:    jsr spend
        bcs @r
        lda CT
        sec
        sbc #20
        sta T0
        and #1
        sta T1
        lda cx
        sec
        sbc T1
        sta PX
        lda T0
        lsr a
        sta T1
        lda cy
        sec
        sbc T1
        sta PY
        lda #0
        sta PT
        jsr setplant
        jmp sndboom
@r:     rts

t_road:
        lda CT
        cmp #4
        beq @x
        jsr isclear
        bne @bad
        jsr spend
        bcs @r
        lda #3
        jmp setcur
@x:     jsr spend
        bcs @r
        lda #6
        jmp setcur
@bad:   lda CT
        cmp #3
        beq @r
        cmp #6
        beq @r
        lda #M_CANT
        jmp msgbeep
@r:     rts

t_wire:
        lda CT
        cmp #3
        beq @x
        jsr isclear
        bne @bad
        jsr spend
        bcs @r
        lda #4
        jmp setcur
@x:     jsr spend
        bcs @r
        lda #6
        jmp setcur
@bad:   lda CT
        cmp #4
        beq @r
        cmp #6
        beq @r
        lda #M_CANT
        jmp msgbeep
@r:     rts

t_zone:
        jsr isclear
        bne @bad
        jsr spend
        bcs @r
        lda tool
        sec
        sbc #3
        asl a
        asl a
        clc
        adc #8
        jmp setcur
@bad:   lda CT
        cmp #8
        bcc :+
        cmp #20
        bcc @r
:       lda #M_CANT
        jmp msgbeep
@r:     rts

t_park:
        jsr isclear
        bne @bad
        jsr spend
        bcs @r
        lda #5
        jmp setcur
@bad:   lda CT
        cmp #5
        beq @r
        lda #M_CANT
        jmp msgbeep
@r:     rts

t_plant:
        lda cx
        cmp #31
        bcs @bad
        lda cy
        cmp #31
        bcs @bad
        ldx cx
        ldy cy
        jsr peekmap
        jsr isclr2
        bne @bad
        ldx cx
        inx
        ldy cy
        jsr peekmap
        jsr isclr2
        bne @bad
        ldx cx
        ldy cy
        iny
        jsr peekmap
        jsr isclr2
        bne @bad
        ldx cx
        inx
        ldy cy
        iny
        jsr peekmap
        jsr isclr2
        bne @bad
        jsr spend
        bcs @r
        lda cx
        sta PX
        lda cy
        sta PY
        lda #20
        sta PT
        jsr setplant
        lda #M_PLANT
        jmp msg
@bad:   lda #M_PLSPACE
        jmp msgbeep
@r:     rts

; C=1 if funds < COST, else pay
spend:
        lda funds
        sec
        sbc COST
        tax
        lda funds+1
        sbc COST+1
        bcc @no
        sta funds+1
        stx funds
        jsr drawstatus
        clc
        rts
@no:    lda #M_FUNDS
        jsr msgbeep
        sec
        rts

; A = new map type at cursor
setcur:
        pha
        ldy cy
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy cx
        pla
        sta (MP),y
        lda #1
        sta pwrdirty
        jsr sndclick
        ldx cx
        ldy cy
        jmp redraw3

; fill 2x2 at PX,PY: PT=0 clears, PT=20 builds a plant
setplant:
        ldy PY
        jsr @row
        lda PT
        beq :+
        lda #22
        sta PT
:       ldy PY
        iny
        jsr @row
        lda #1
        sta pwrdirty
        ldx PX
        dex
        stx RX0
        inx
        inx
        inx
        stx RX1
        ldy PY
        dey
        sty RY0
        iny
        iny
        iny
        sty RY1
        jmp redrawrect
@row:   lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy PX
        lda PT
        sta (MP),y
        iny
        lda PT
        beq :+
        clc
        adc #1
:       sta (MP),y
        rts

;---------------- sounds
sndclick:
        ldx #12
@l:     lda SPKR
        ldy #24
@w:     dey
        bne @w
        dex
        bne @l
        rts

beep:
        ldx #100
@l:     lda SPKR
        ldy #70
@w:     dey
        bne @w
        dex
        bne @l
        rts

sndboom:
        ldx #0
@l:     jsr rand
        and #$7F
        tay
@w:     dey
        bne @w
        lda SPKR
        inx
        bne @l
        rts

rand:
        lda seed+1
        lsr a
        lda seed
        ror a
        eor seed+1
        sta seed+1
        ror a
        eor seed
        sta seed
        eor seed+1
        sta seed+1
        rts

;---------------- simulation
month:
        jsr dopower
        jsr dogrowth
        jsr census
        jsr demand
        jsr budget
        inc mon
        lda mon
        cmp #12
        bcc :+
        lda #0
        sta mon
        inc year
        bne :+
        inc year+1
:       jsr drawstatus
        jmp tips

; flood power from plants through wires and zones
dopower:
        lda #0
        sta pwrdirty
        sta brown
        tax
@s:     lda PWR,x
        and #1
        asl a
        sta PWR,x
        lda PWR+$100,x
        and #1
        asl a
        sta PWR+$100,x
        lda PWR+$200,x
        and #1
        asl a
        sta PWR+$200,x
        lda PWR+$300,x
        and #1
        asl a
        sta PWR+$300,x
        inx
        bne @s
        lda #<QBUF
        sta QH
        sta QT
        lda #>QBUF
        sta QH+1
        sta QT+1
        lda #0
        sta cap
        sta cap+1
        sta NLO
        sta NHI
        lda #<MAP
        sta MP
        lda #>MAP
        sta MP+1
@sc:    ldy #0
        lda (MP),y
        cmp #20
        bcc @nx
        bne @np
        lda cap
        clc
        adc #PLANTCAP
        sta cap
        bcc @np
        inc cap+1
@np:    lda MP+1
        clc
        adc #4
        sta MP+1
        lda (MP),y
        ora #1
        sta (MP),y
        lda MP+1
        sec
        sbc #4
        sta MP+1
        jsr push
@nx:    inc MP
        bne :+
        inc MP+1
:       inc NLO
        bne :+
        inc NHI
:       lda NHI
        cmp #4
        bne @sc
@bfs:   lda QH
        cmp QT
        bne @pop
        lda QH+1
        cmp QT+1
        bne @pop
        lda #1
        sta ZMODE
        jmp zonescan
@pop:   ldy #0
        lda (QH),y
        sta CLO
        iny
        lda (QH),y
        sta CHI
        lda QH
        clc
        adc #2
        sta QH
        bcc :+
        inc QH+1
:       lda CHI
        bne @hn
        lda CLO
        cmp #32
        bcc @nn
@hn:    lda CLO
        sec
        sbc #32
        sta NLO
        lda CHI
        sbc #0
        sta NHI
        jsr trynb
@nn:    lda CHI
        cmp #3
        bcc @hs
        lda CLO
        cmp #$E0
        bcs @ns
@hs:    lda CLO
        clc
        adc #32
        sta NLO
        lda CHI
        adc #0
        sta NHI
        jsr trynb
@ns:    lda CLO
        and #31
        beq @nw
        lda CLO
        sec
        sbc #1
        sta NLO
        lda CHI
        sta NHI
        jsr trynb
@nw:    lda CLO
        and #31
        cmp #31
        beq @ne
        lda CLO
        clc
        adc #1
        sta NLO
        lda CHI
        sta NHI
        jsr trynb
@ne:    jmp @bfs

push:
        ldy #0
        lda NLO
        sta (QT),y
        iny
        lda NHI
        sta (QT),y
        lda QT
        clc
        adc #2
        sta QT
        bcc :+
        inc QT+1
:       rts

trynb:
        lda NLO
        sta MP
        lda NHI
        clc
        adc #>MAP
        sta MP+1
        ldy #0
        lda (MP),y
        tax
        lda cls,x
        and #2
        beq @no
        lda MP+1
        clc
        adc #4
        sta MP+1
        lda (MP),y
        lsr a
        bcs @no
        cpx #8
        bcc @ok
        cpx #20
        bcs @ok
        lda cap
        ora cap+1
        bne @use
        lda #1
        sta brown
        rts
@use:   lda cap
        bne :+
        dec cap+1
:       dec cap
@ok:    lda (MP),y
        ora #1
        sta (MP),y
        jmp push
@no:    rts

; zones grow or decline
dogrowth:
        lda #0
        sta GY2
@y:     lda #0
        sta GX2
@x:     ldy GY2
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy GX2
        lda (MP),y
        cmp #8
        bcc @nx
        cmp #20
        bcs @nx
        sta ZT
        jsr rand
        and #3
        bne @nx
        jsr evalzone
@nx:    inc GX2
        lda GX2
        cmp #32
        bne @x
        inc GY2
        lda GY2
        cmp #32
        bne @y
        rts

evalzone:
        lda MP+1
        clc
        adc #4
        sta MP+1
        ldy GX2
        lda (MP),y
        and #1
        sta ZPOW
        jsr hasroad
        and ZPOW
        beq @decl
        lda ZT
        sec
        sbc #8
        lsr a
        lsr a
        tax
        lda dR,x
        beq @r
        bmi @neg
        sta T0
        lda ZT
        and #3
        cmp #3
        beq @r
        jsr rand
        and #7
        cmp T0
        bcs @r
        inc ZT
        jmp @set
@neg:   eor #$FF
        clc
        adc #1
        sta T0
        lda ZT
        and #3
        beq @r
        jsr rand
        and #7
        cmp T0
        bcs @r
        dec ZT
        jmp @set
@decl:  lda ZT
        and #3
        beq @r
        jsr rand
        and #1
        beq @r
        dec ZT
@set:   ldy GY2
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy GX2
        lda ZT
        sta (MP),y
        ldx GX2
        ldy GY2
        jmp drawmap
@r:     rts

; A=1 if a road is among the 8 neighbors of GX2,GY2
hasroad:
        lda #$FF
        sta HDY
@dy:    lda GY2
        clc
        adc HDY
        cmp #32
        bcs @ndy
        tay
        lda maplo,y
        sta MP2
        lda maphi,y
        sta MP2+1
        lda #$FF
        sta HDX
@dx:    lda GX2
        clc
        adc HDX
        cmp #32
        bcs @ndx
        tay
        lda (MP2),y
        tax
        lda cls,x
        and #1
        bne @yes
@ndx:   inc HDX
        lda HDX
        cmp #2
        bne @dx
@ndy:   inc HDY
        lda HDY
        cmp #2
        bne @dy
        lda #0
        rts
@yes:   lda #1
        rts

census:
        lda #0
        ldx #11
@z:     sta rpop,x
        dex
        bpl @z
        lda #<MAP
        sta MP
        lda #>MAP
        sta MP+1
        ldx #4
        ldy #0
@l:     lda (MP),y
        cmp #8
        bcc @lo
        cmp #20
        bcs @pl
        sec
        sbc #8
        sta T0
        stx T2
        and #3
        tax
        lda wtab,x
        sta T1
        lda T0
        lsr a
        lsr a
        asl a
        tax
        lda rpop,x
        clc
        adc T1
        sta rpop,x
        bcc :+
        inc rpop+1,x
:       inc nzones
        bne :+
        inc nzones+1
:       ldx T2
        jmp @nx
@pl:    bne @nx
        inc nplants
        jmp @nx
@lo:    cmp #3
        beq @rd
        cmp #6
        bne @nx
@rd:    inc nroads
        bne @nx
        inc nroads+1
@nx:    iny
        bne @l
        inc MP+1
        dex
        bne @l
        rts
wtab:   .byte 0,1,2,4

demand:
        lda cpop
        clc
        adc ipop
        sta T0
        lda cpop+1
        adc ipop+1
        sta T1
        asl T0
        rol T1
        lda T0
        clc
        adc #8
        sta T0
        bcc :+
        inc T1
:       lda T0
        sec
        sbc rpop
        sta DL
        lda T1
        sbc rpop+1
        sta DH
        jsr clampd
        sta dR
        lda rpop+1
        sta T1
        lda rpop
        lsr T1
        ror a
        lsr T1
        ror a
        clc
        adc #2
        sta T0
        bcc :+
        inc T1
:       lda T0
        sec
        sbc cpop
        sta DL
        lda T1
        sbc cpop+1
        sta DH
        jsr clampd
        sta dC
        lda rpop+1
        sta T1
        lda rpop
        lsr T1
        ror a
        clc
        adc #4
        sta T0
        bcc :+
        inc T1
:       lda T0
        sec
        sbc ipop
        sta DL
        lda T1
        sbc ipop+1
        sta DH
        jsr clampd
        sta dI
        rts

clampd:
        lda DH
        bmi @neg
        bne @max
        lda DL
        cmp #8
        bcc @r
@max:   lda #7
@r:     rts
@neg:   cmp #$FF
        bne @min
        lda DL
        cmp #$F9
        bcs @r
@min:   lda #$F9
        rts

; taxes in, upkeep out
budget:
        lda rpop
        asl a
        sta income
        lda rpop+1
        rol a
        sta income+1
        lda cpop
        clc
        adc ipop
        sta T0
        lda cpop+1
        adc ipop+1
        sta T1
        lda T0
        asl a
        sta T2
        lda T1
        rol a
        sta T3
        lda T2
        clc
        adc T0
        sta T2
        lda T3
        adc T1
        sta T3
        lda income
        clc
        adc T2
        sta income
        lda income+1
        adc T3
        sta income+1
        asl income
        rol income+1
        lda nroads+1
        sta T1
        lda nroads
        lsr T1
        ror a
        lsr T1
        ror a
        sta expense
        lda T1
        sta expense+1
        lda nplants
        sta T2
        lda #0
        sta T3
        asl T2
        rol T3
        asl T2
        rol T3
        asl T2
        rol T3
        lda expense
        clc
        adc T2
        sta expense
        lda expense+1
        adc T3
        sta expense+1
        lda funds
        clc
        adc income
        sta funds
        lda funds+1
        adc income+1
        sta funds+1
        bcc :+
        lda #$FF
        sta funds
        sta funds+1
:       lda funds
        sec
        sbc expense
        sta T0
        lda funds+1
        sbc expense+1
        bcs :+
        lda #0
        sta T0
:       sta funds+1
        lda T0
        sta funds
        rts

tips:
        lda msgtime
        bne @r
        lda brown
        beq :+
        lda #M_BROWN
        bne @show
:       lda nzones
        ora nzones+1
        bne :+
        lda #M_WELCOME
        bne @show
:       lda nplants
        bne :+
        lda #M_NEEDPWR
        bne @show
:       lda dR
        clc
        adc #8
        sta T0
        ldx #0
        lda dC
        clc
        adc #8
        cmp T0
        bcc :+
        beq :+
        sta T0
        ldx #1
:       lda dI
        clc
        adc #8
        cmp T0
        bcc :+
        beq :+
        sta T0
        ldx #2
:       lda T0
        cmp #9
        bcc @st
        txa
        clc
        adc #M_WANTR
        bne @show
@st:    lda #M_STABLE
@show:  jsr msg
        lda #0
        sta msgtime
@r:     rts

;---------------- map generation
newmap:
        lda seed
        ora seed+1
        bne :+
        inc seed
:       lda #0
        tax
@f:     sta MAP,x
        sta MAP+$100,x
        sta MAP+$200,x
        sta MAP+$300,x
        sta PWR,x
        sta PWR+$100,x
        sta PWR+$200,x
        sta PWR+$300,x
        inx
        bne @f
        jsr rand
        and #15
        clc
        adc #8
        sta RVX
        lda #0
        sta RVY
@rv:    jsr rand
        and #1
        clc
        adc #2
        sta RVW
        ldy RVY
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy RVX
@rw:    lda #1
        sta (MP),y
        iny
        dec RVW
        bne @rw
        jsr rand
        and #3
        beq @left
        cmp #3
        bne @nd
        inc RVX
        lda RVX
        cmp #28
        bcc @nd
        lda #27
        sta RVX
        bne @nd
@left:  dec RVX
        bne @nd
        lda #1
        sta RVX
@nd:    inc RVY
        lda RVY
        cmp #32
        bne @rv
        lda #18
        sta CNT
@tc:    jsr rand
        and #31
        sta TCX
        jsr rand
        and #31
        sta TCY
        lda #14
        sta CNT2
@tt:    jsr rand
        and #3
        sta T0
        jsr rand
        and #3
        clc
        adc T0
        sec
        sbc #3
        clc
        adc TCX
        cmp #32
        bcs @tn
        sta T1
        jsr rand
        and #3
        sta T0
        jsr rand
        and #3
        clc
        adc T0
        sec
        sbc #3
        clc
        adc TCY
        cmp #32
        bcs @tn
        tay
        lda maplo,y
        sta MP
        lda maphi,y
        sta MP+1
        ldy T1
        lda (MP),y
        bne @tn
        lda #2
        sta (MP),y
@tn:    dec CNT2
        bne @tt
        dec CNT
        bne @tc
        rts

;---------------- strings and data
s_t1:   .byte " S I M C I T Y   //e   Double Hi-Res Edition ",0
s_t2:   .byte "Lay out roads, power lines and zones - then watch your city grow!",0
s_t3:   .byte "RETURN or click: start     N: new map     ESC: quit",0
s_t4:   .byte "Tip: every zone needs electricity and a road next to it.",0
s_funds: .byte "Funds $",0
s_pop:  .byte "Pop ",0
s_paused: .byte "PAUSED",0
s_cost: .byte "Cost $",0
s_help: .byte "IJKL/mouse:move  SPACE/click:build  arrows:scroll  P:pause  ESC:quit",0
monnames: .byte "JanFebMarAprMayJunJulAugSepOctNovDec"

toolnames: .word tn0,tn1,tn2,tn3,tn4,tn5,tn6,tn7
tn0:    .byte "1 Dozer  ",0
tn1:    .byte "2 Road   ",0
tn2:    .byte "3 Wire   ",0
tn3:    .byte "4 Resid  ",0
tn4:    .byte "5 Comm   ",0
tn5:    .byte "6 Indust ",0
tn6:    .byte "7 Park   ",0
tn7:    .byte "8 Plant  ",0
costlo: .byte <1,<10,<5,<100,<100,<100,<10,<3000
costhi: .byte >1,>10,>5,>100,>100,>100,>10,>3000

msgtab: .word m0,m1,m2,m3,m4,m5,m6,m7,m8,m9,m10,m11,m12
m0:     .byte "Welcome, Mayor! Build a Power Plant (8), roads, wires and zones.",0
m1:     .byte "Not enough money!",0
m2:     .byte "Can't build there - bulldoze it first (1).",0
m3:     .byte "You can't bulldoze water.",0
m4:     .byte "A power plant needs a clear 2x2 area.",0
m5:     .byte "Power plant built! Run wires (3) from it to your zones.",0
m6:     .byte "Brownout! Not enough power - build another Power Plant (8).",0
m7:     .byte "Zones need electricity: build a Power Plant (8).",0
m8:     .byte "Citizens want more homes: zone Residential (4).",0
m9:     .byte "Residents want shops and offices: zone Commercial (5).",0
m10:    .byte "Residents need jobs: zone Industrial (6).",0
m11:    .byte "Your city is in balance. Well done, Mayor!",0
m12:    .byte "Game paused - press P to continue.",0

;---------------- variables
savesp: .res 1
curvis: .res 1
ptrvis: .res 1
paused: .res 1
blink:  .res 1
tool:   .res 1
mheld:  .res 1
INV:    .res 1
vx:     .res 1
vy:     .res 1
seed:   .res 2
mslot:  .res 1
mslotc: .res 1
mslot16: .res 1
MPARM:  .res 1
funds:  .res 2
year:   .res 2
mon:    .res 1
tick:   .res 1
msgtime: .res 1
brown:  .res 1
pwrdirty: .res 1
mtimer: .res 1
cx:     .res 1
cy:     .res 1
lax:    .res 1
lay:    .res 1
ompx:   .res 1
ompy:   .res 1
mpx:    .res 1
mpy:    .res 1
mst:    .res 1
ZMODE:  .res 1
TROW:   .res 1
TCOL:   .res 1
RROW:   .res 1
RCNT:   .res 1
COL2:   .res 1
DCOL:   .res 1
DROW:   .res 1
GX:     .res 1
GY:     .res 1
GT:     .res 1
CLS:    .res 1
MASK:   .res 1
VR:     .res 1
VC:     .res 1
RX0:    .res 1
RY0:    .res 1
RX1:    .res 1
RY1:    .res 1
RXX:    .res 1
RYY:    .res 1
prow:   .res 1
pcol:   .res 1
ptrsave: .res 1
SX:     .res 1
SY:     .res 1
PADC:   .res 1
LZ:     .res 1
NUM:    .res 2
TI:     .res 1
BARV:   .res 1
BARE:   .res 1
dR:     .res 1
dC:     .res 1
dI:     .res 1
rpop:   .res 2
cpop:   .res 2
ipop:   .res 2
nroads: .res 2
nplants: .res 2
nzones: .res 2
NX:     .res 1
NY:     .res 1
NROW:   .res 1
NCOL:   .res 1
DX:     .res 1
DY:     .res 1
SCRL:   .res 1
CT:     .res 1
COST:   .res 2
PX:     .res 1
PY:     .res 1
PT:     .res 1
NLO:    .res 1
NHI:    .res 1
CLO:    .res 1
CHI:    .res 1
cap:    .res 2
GX2:    .res 1
GY2:    .res 1
ZT:     .res 1
ZPOW:   .res 1
HDX:    .res 1
HDY:    .res 1
DL:     .res 1
DH:     .res 1
income: .res 2
expense: .res 2
RVX:    .res 1
RVY:    .res 1
RVW:    .res 1
CNT:    .res 1
CNT2:   .res 1
TCX:    .res 1
TCY:    .res 1

;---------------- tile art: 7x10 pixels per tile, one hex digit per pixel
; 0 black 1 magenta 2 dk blue 3 purple 4 dk green 5 grey 6 med blue 7 lt blue
; 8 brown 9 orange A grey B pink C green D yellow E aqua F white
art:
        .byte "4444444444C44444444444C44444444444444444C44444444444444444C44444444444" ;grass
        .byte "2222222222222222662222222222222222222222226222226222222222222222222222" ;water
        .byte "4C44444CCC44C4CCC4CCC4C44CCC4844CCC44444C44C44484CCC4444CCC44C44844CCC" ;trees
        .byte "CCCCCCCC4CCCDC444CCCCC8CCCCCCCCC77CCCC7777CCCC77CCBCCCCCCCCCCDCCCCCCCC" ;park
        .byte "4444444455555445555544555554455555445555544555554455555445555544444444" ;road
        .byte "4555554455D554455D554455555445555544555554455D554455D55445555544444444" ;road
        .byte "4444444455555545555554555555DD55DD5DD55DD54555555455555545555554444444" ;road
        .byte "4555554455555545555554555555455555545555554555555455555545555554444444" ;road
        .byte "4444444455D554455D554455555445555544555554455D554455D55445555544555554" ;road
        .byte "4555554455D554455D554455555445555544555554455D554455D55445555544555554" ;road
        .byte "4444444455555545555554555555455555545555554555555455555545555554555554" ;road
        .byte "4555554455555545555554555555455555545555554555555455555545555554555554" ;road
        .byte "4444444555555455555545555554DD55DD4DD55DD45555554555555455555544444444" ;road
        .byte "4555554555555455555545555554555555455555545555554555555455555544444444" ;road
        .byte "4444444555555555555555555555DD55DD5DD55DD55555555555555555555554444444" ;road
        .byte "4555554555555555555555555555555555555555555555555555555555555554444444" ;road
        .byte "4444444555555455555545555554555555455555545555554555555455555544555554" ;road
        .byte "4555554555555455555545555554555555455555545555554555555455555544555554" ;road
        .byte "4444444555555555555555555555555555555555555555555555555555555554555554" ;road
        .byte "4555554555555555555555555555555555555555555555555555555555555554555554" ;road
        .byte "4444444444444444888444448444444844444484444448444444844444484444444444" ;wire
        .byte "4440444444044444888444448444444844444484444448444444844444484444444444" ;wire
        .byte "4444444444444444888004448444444844444484444448444444844444484444444444" ;wire
        .byte "4440444444044444888004448444444844444484444448444444844444484444444444" ;wire
        .byte "4444444444444444888444448444444844444484444448444444844444484444440444" ;wire
        .byte "4440444444044444888444448444444844444484444448444444844444484444440444" ;wire
        .byte "4444444444444444888004448444444844444484444448444444844444484444440444" ;wire
        .byte "4440444444044444888004448444444844444484444448444444844444484444440444" ;wire
        .byte "4444444444444400888444448444444844444484444448444444844444484444444444" ;wire
        .byte "4440444444044400888444448444444844444484444448444444844444484444444444" ;wire
        .byte "4444444444444400888004448444444844444484444448444444844444484444444444" ;wire
        .byte "4440444444044400888004448444444844444484444448444444844444484444444444" ;wire
        .byte "4444444444444400888444448444444844444484444448444444844444484444440444" ;wire
        .byte "4440444444044400888444448444444844444484444448444444844444484444440444" ;wire
        .byte "4444444444444400888004448444444844444484444448444444844444484444440444" ;wire
        .byte "4440444444044400888004448444444844444484444448444444844444484444440444" ;wire
        .byte "CCCCCCCC00000CC0CC00CC0C0C0CC0CC00CC0C0C0CC0C0C0CC00000CC00000CCCCCCCC" ;R0
        .byte "44444444441444441114441111144FFFFF44F7F8F44FFF8F444444444C444C44444444" ;R1
        .byte "49944449999444F7FF414F8F1114FFF11114C4F7F4444FF844C4FF84444444444C4444" ;R2
        .byte "4AAAAA44BBBBB44B6B6B44BBBBB44B6B6B44BBBBB44B6B6B44BBBBB44BB8BB44444444" ;R3
        .byte "EEEEEEEE00000EE00EE0EE0E000EE0E000EE0E000EE00EE0EE00000EE00000EEEEEEEE" ;C0
        .byte "4444444444444446666644DDDDD44FFFFF44F77F844F77F844FFFFF455555554444444" ;C1
        .byte "44444444AAAAA44A7A7A44AAAAA44A7A7A44AAAAA44A7A7A44AAAAA44AA8AA45555555" ;C2
        .byte "444F44444AAA444A767A44A767A4AA767AAA76767AA76767AA76767AA77877A5555555" ;C3
        .byte "DDDDDDDD00000DD0DDD0DD00D00DD00D00DD00D00DD0DDD0DD00000DD00000DDDDDDDD" ;I0
        .byte "4444444444444444444444A4A4A4AAAAAAA88888888D88D88888888888008D85555555" ;I1
        .byte "44444AA4444AA444444A444448144A4A814AAAAAAA88888888D8D8D888800885555555" ;I2
        .byte "AA44AA44AA44AA41441444144144555555559959955555555595859555585555555555" ;I3
        .byte "444AA4444AAAA4444AA4444411444441144444FF4444411444441144444FF445555555" ;plant
        .byte "444AA4444AAAA4444AA4444411444441144444FF4444411444441144444FF445555555" ;plant
        .byte "5AAAA005A6AA005AAAA0D5A6AADD5AAAA0D5A6AA0D5AAAA005AAAAA85AAAAA85555555" ;plant
        .byte "00AAAA5D0A6AA5D0AAAA5DDA6AA5D0AAAA500A6AA500AAAA58AAAAA58AAAAA55555555" ;plant
        .byte "00000000000DD0000DD0000DD0000DDDDD0000DD0000DD0000DD00000D000000000000" ;bolt
        .byte "4555554455D55400888004558554455855445585544558554455855445585544555554" ;cross
        .byte "4440444555055555888555558555DD58DD5DD58DD55558555555855555585554440444" ;cross
artend:

;---------------- tables built at startup
rowlo:  .res 192
rowhi:  .res 192
mul10:  .res 20
div7:   .res 140
div10:  .res 192
tplo:   .res 64
tphi:   .res 64
maplo:  .res 32
maphi:  .res 32
tiles:  .res NTILES*40
progend:

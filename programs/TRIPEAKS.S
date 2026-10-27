; TRIPEAKS SOLITAIRE - HI-RES
        .org $6000
PTR     = $06
GP      = $08
TMP     = $EB
TMP2    = $EC
CNT     = $ED
CNT2    = $EE
KBD     = $C000
KSTRB   = $C010
SPKR    = $C030

.macro SETGP base
        clc
        adc #<base
        sta GP
        lda #>base
        adc #0
        sta GP+1
.endmacro
.macro PRINTAT row,col,str
        lda #row
        ldx #col
        jsr setpos
        lda #<str
        sta GP
        lda #>str
        sta GP+1
        jsr putsn
.endmacro
.macro PRINTINV row,col,str
        lda #row
        ldx #col
        jsr setpos
        lda #<str
        sta GP
        lda #>str
        sta GP+1
        jsr putsi
.endmacro

start:
        jsr buildrows
        jsr buildcur
        lda #0
        sta hisc
        sta hisc+1
        sta curvis
        jsr initmouse
title:
        jsr hgron
        jsr clrtext
        lda #0
        sta TMP
        lda #192
        sta TMP2
        jsr fillrows
        ldx #0
@d:     stx DI
        lda demov,x
        sta CV
        lda democ,x
        sta CC
        lda demoy,x
        sta CY
        lda demof,x
        sta CF
        jsr drawcard
        ldx DI
        inx
        cpx #8
        bne @d
        PRINTINV 20,10,t1
        PRINTAT 21,0,t2
        PRINTAT 22,0,t3
        PRINTAT 23,0,t4
        lda KSTRB
@w:     inc seed
        bne @w2
        inc seed+1
@w2:    lda hasmouse
        beq @w3
        jsr readm
        lda mstat
        and #$C0
        cmp #$80
        beq @go
@w3:    lda KBD
        bpl @w
        sta KSTRB
        cmp #$9B
        bne @go
        jmp quit
@go:    lda seed
        ora seed+1
        bne newdeal
        inc seed

newdeal:
        lda #0
        sta curvis
        jsr shuffle
        ldx #27
@t:     lda deck,x
        sta tab,x
        lda #1
        sta st,x
        dex
        bpl @t
        lda deck+28
        sta waste
        lda #29
        sta sp
        lda #0
        sta score
        sta score+1
        sta run
        sta cleared
        sta over
        sta pend
        jsr hgron
        jsr clrtext
        lda #0
        sta TMP
        lda #192
        sta TMP2
        jsr fillrows
        jsr buildavail
        lda navail
        lsr
        sta cp
        tax
        lda avail,x
        sta sel
        jsr drawtab
        jsr drawpiles
        jsr checkstate
        jsr drawstatus
        PRINTAT 22,1,h1
        PRINTAT 23,0,h2
        lda KSTRB

mainloop:
        jsr showcur
@poll:  lda KBD
        bmi @key
        lda hasmouse
        beq @poll
        jsr readm
        lda mstat
        and #$C0
        cmp #$80
        bne @nc
        jsr hidecur
        jmp click
@nc:    lda mx
        cmp dmx
        bne @mv
        lda mx+1
        cmp dmx+1
        bne @mv
        lda my
        cmp dmy
        beq @poll
@mv:    jsr hidecur
        jsr showcur
        jmp @poll
@key:   sta KSTRB
        pha
        jsr hidecur
        pla
        cmp #$9B
        bne @k1
        jmp quit
@k1:    cmp #$88
        bne @k2
        jmp kleft
@k2:    cmp #$95
        bne @k3
        jmp kright
@k3:    cmp #$8D
        beq @kp
        cmp #$8B
        bne @k4
@kp:    jmp kplay
@k4:    cmp #$A0
        beq @kd
        cmp #$8A
        bne @k5
@kd:    jmp kdraw
@k5:    and #$DF
        cmp #$CE
        bne mainloop
        jmp newdeal

quit:
        lda hasmouse
        beq @q
        lda #0
        ldy #$12
        jsr mcall
@q:     sta $C051
        sta $C054
        jsr $FC58
        rts

kleft:
        lda over
        bne @x
        lda cp
        beq @x
        jsr invsel
        dec cp
        ldx cp
        lda avail,x
        sta sel
        jsr invsel
        jsr sndtick
@x:     jmp mainloop

kright:
        lda over
        bne @x
        lda cp
        clc
        adc #1
        cmp navail
        bcs @x
        jsr invsel
        inc cp
        ldx cp
        lda avail,x
        sta sel
        jsr invsel
        jsr sndtick
@x:     jmp mainloop

kplay:
        lda over
        bne @x
        lda sel
        bmi @x
        tax
        lda tab,x
        jsr adjw
        bcs @ok
        jsr snderr
@x:     jmp mainloop
@ok:    ldx sel
        lda tab,x
        sta waste
        lda #0
        sta st,x
        inc cleared
        inc run
        lda score
        clc
        adc run
        sta score
        bcc @s1
        inc score+1
@s1:    cpx #3
        bcs @np
        lda score
        clc
        adc #15
        sta score
        bcc @s2
        inc score+1
@s2:    lda #1
        sta pend
@np:    lda cxt,x
        sta OX
        jsr sndplay
        jsr buildavail
        lda #$FF
        sta sel
        lda navail
        beq @draw
        ldx #0
@f:     ldy avail,x
        lda cxt,y
        cmp OX
        bcs @got
        inx
        cpx navail
        bne @f
        dex
@got:   stx cp
        lda avail,x
        sta sel
@draw:  jsr drawtab
        jsr drawpiles
        jsr checkstate
        jsr drawstatus
        lda over
        beq @end
        jsr sndend
@end:   jmp mainloop

kdraw:
        lda over
        bne @x
        lda sp
        cmp #52
        bcc @ok
        jsr snderr
@x:     jmp mainloop
@ok:    tax
        lda deck,x
        sta waste
        inc sp
        lda #0
        sta run
        jsr snddraw
        jsr drawpiles
        jsr checkstate
        jsr drawstatus
        lda over
        beq @end
        jsr sndend
@end:   jmp mainloop

; ---------- mouse ----------
MP      = $FA
CURP    = $FC

; Y = firmware offset, A = param
mcall:  sta mparm
        lda #0
        sta MP
        lda mcn
        sta MP+1
        sta mvec+1
        lda (MP),y
        sta mvec
        lda mparm
        ldx mcn
        ldy mn0
        php
        sei
        jsr @j
        plp
        rts
@j:     jmp (mvec)

FAKE    = 0
initmouse:
.if FAKE
        lda #1
        sta hasmouse
        lda #0
        sta fk
        sta fk+1
        rts
fk:     .res 2
fakerd: inc fk
        bne @a
        inc fk+1
@a:     lda #107
        sta mx
        lda #0
        sta mx+1
        sta mstat
        lda #110
        sta my
        lda fk+1
        cmp #$80
        bne @b
        lda fk
        bne @b
        lda #$80
        sta mstat
@b:     rts
.endif
        sta $C006       ; slot ROMs visible
        lda #0
        sta hasmouse
        ldx #7
@s:     jsr chkslot
        beq @fnd
        dex
        bne @s
        rts
@fnd:   stx mslot
        lda MP+1
        sta mcn
        txa
        asl
        asl
        asl
        asl
        sta mn0
        lda #1
        sta hasmouse
        lda #0
        ldy #$19        ; INITMOUSE
        jsr mcall
        lda #1
        ldy #$12        ; SETMOUSE passive
        jsr mcall
        lda #0
        sta $0478
        sta $0578
        lda #<279
        sta $04F8
        lda #>279
        sta $05F8
        lda #0
        ldy #$17        ; CLAMP X
        jsr mcall
        lda #0
        sta $0478
        sta $0578
        sta $05F8
        lda #159
        sta $04F8
        lda #1
        ldy #$17        ; CLAMP Y
        jsr mcall
        ldx mslot
        lda #140
        sta $0478,x
        lda #0
        sta $0578,x
        sta $05F8,x
        lda #80
        sta $04F8,x
        ldy #$16        ; POSMOUSE
        jsr mcall
        jsr readm
        rts

; X = slot -> Z set if mouse card
chkslot:
        txa
        ora #$C0
        sta MP+1
        lda #0
        sta MP
        ldy #5
        lda (MP),y
        cmp #$38
        bne @x
        ldy #7
        lda (MP),y
        cmp #$18
        bne @x
        ldy #$0B
        lda (MP),y
        cmp #$01
        bne @x
        ldy #$0C
        lda (MP),y
        cmp #$20
@x:     rts

readm:
.if FAKE
        jmp fakerd
.endif
        ldy #$14        ; READMOUSE
        jsr mcall
        ldx mslot
        lda $0478,x
        sta mx
        lda $0578,x
        sta mx+1
        lda $04F8,x
        sta my
        lda $0778,x
        sta mstat
        lda mx+1
        beq @ok
        cmp #2
        bcs @fix
        lda mx
        cmp #24
        bcc @ok
@fix:   lda #<279
        sta mx
        lda #1
        sta mx+1
@ok:    lda my
        cmp #160
        bcc @k
        lda #159
        sta my
@k:     rts

; mt,mt2 / 7 -> A = quotient, mt = remainder
div7:   lda #0
        sta mq
@l:     lda mt2
        bne @s
        lda mt
        cmp #7
        bcc @d
@s:     lda mt
        sec
        sbc #7
        sta mt
        lda mt2
        sbc #0
        sta mt2
        inc mq
        jmp @l
@d:     lda mq
        rts

; build 7 pre-shifted cursor images: per shift 51 shape + 51 white
buildcur:
        lda #<curtab
        sta CURP
        lda #>curtab
        sta CURP+1
        lda #0
        sta bsh
@sh:    ldx #0
@r:     stx brow
        txa
        asl
        tay
        lda curshp,y
        sta p0
        lda curshp+1,y
        sta p1
        jsr shsplit
        lda brow
        asl
        adc brow
        tay
        jsr st3
        ldx brow
        txa
        asl
        tay
        lda curwht,y
        sta p0
        lda curwht+1,y
        sta p1
        jsr shsplit
        lda brow
        asl
        adc brow
        clc
        adc #51
        tay
        jsr st3
        ldx brow
        inx
        cpx #17
        bne @r
        lda CURP
        clc
        adc #102
        sta CURP
        bcc @c
        inc CURP+1
@c:     inc bsh
        lda bsh
        cmp #7
        bne @sh
        rts
st3:    lda c0
        sta (CURP),y
        iny
        lda c1
        sta (CURP),y
        iny
        lda c2
        sta (CURP),y
        rts
shsplit:
        lda #0
        sta p2
        ldx bsh
        beq @d
@l:     asl p0
        rol p1
        rol p2
        dex
        bne @l
@d:     lda p0
        and #$7F
        sta c0
        lda p0
        asl
        lda p1
        rol
        and #$7F
        sta c1
        lda p1
        sta mt
        lda p2
        asl mt
        rol
        asl mt
        rol
        and #$7F
        sta c2
        rts

; set PTR for cursor row crow; Z clear if off screen (carry set)
currow: lda dmy
        clc
        adc crow
        cmp #192
        bcs @x
        tax
        lda rowlo,x
        clc
        adc dbc
        sta PTR
        lda rowhi,x
        adc #0
        sta PTR+1
        lda crow
        asl
        adc crow
        sta cidx
        lda #0
        sta ck
        clc
@x:     rts

showcur:
        lda curvis
        beq @a
        rts
@a:     lda hasmouse
        bne @go
        rts
@go:    lda mx
        sta dmx
        sta mt
        lda mx+1
        sta dmx+1
        sta mt2
        lda my
        sta dmy
        jsr div7
        sta dbc
        lda #<curtab
        sta CURP
        lda #>curtab
        sta CURP+1
        ldx mt
        beq @cp
@ca:    lda CURP
        clc
        adc #102
        sta CURP
        bcc @cb
        inc CURP+1
@cb:    dex
        bne @ca
@cp:    lda #0
        sta crow
@row:   jsr currow
        bcs @done
@b:     lda dbc
        clc
        adc ck
        cmp #40
        bcs @nb
        ldy ck
        lda (PTR),y
        ldx cidx
        sta cursave,x
        sta mt
        ldy cidx
        lda (CURP),y
        eor #$FF
        and mt
        sta mt
        tya
        clc
        adc #51
        tay
        lda (CURP),y
        ora mt
        ldy ck
        sta (PTR),y
@nb:    inc cidx
        inc ck
        lda ck
        cmp #3
        bne @b
        inc crow
        lda crow
        cmp #17
        bne @row
@done:  lda #1
        sta curvis
        rts

hidecur:
        lda curvis
        beq @x
        lda #0
        sta curvis
        sta crow
@row:   jsr currow
        bcs @x
@b:     lda dbc
        clc
        adc ck
        cmp #40
        bcs @nb
        ldx cidx
        lda cursave,x
        ldy ck
        sta (PTR),y
@nb:    inc cidx
        inc ck
        lda ck
        cmp #3
        bne @b
        inc crow
        lda crow
        cmp #17
        bne @row
@x:     rts

; mouse button pressed during play
click:  lda over
        beq @p
        jmp newdeal
@p:     lda mx
        sta mt
        lda mx+1
        sta mt2
        jsr div7
        sta ccol
        cmp #14
        bcc @tab
        cmp #17
        bcs @tab
        lda my
        cmp #98
        bcc @tab
        cmp #134
        bcs @tab
        jmp kdraw
@tab:   ldx #27
@l:     lda st,x
        beq @n
        lda ccol
        cmp cxt,x
        bcc @n
        sec
        sbc cxt,x
        cmp #3
        bcs @n
        lda my
        cmp cyt,x
        bcc @n
        sec
        sbc cyt,x
        cmp #32
        bcs @n
        jsr isopen
        bcs @open
        jsr snderr
        jmp mainloop
@open:  stx mt
        ldy #0
@f:     lda avail,y
        cmp mt
        beq @fy
        iny
        cpy navail
        bne @f
        jmp mainloop
@fy:    sty mt2
        lda sel
        bmi @ns
        jsr invsel
@ns:    lda mt
        sta sel
        lda mt2
        sta cp
        jsr invsel
        jmp kplay
@n:     dex
        bpl @l
        jmp mainloop

curshp: .word $0001,$0003,$0007,$000F,$001F,$003F,$007F,$00FF,$01FF,$03FF,$07FF,$007F,$00F7,$00F3,$01E1,$01E0,$00C0
curwht: .word $0000,$0000,$0002,$0006,$000E,$001E,$003E,$007E,$00FE,$01FE,$003E,$0036,$0062,$0060,$00C0,$00C0,$0000

; ---------- game logic ----------
rand:   ldy #8
        lda seed
@l:     asl
        rol seed+1
        bcc @n
        eor #$39
@n:     dey
        bne @l
        sta seed
        rts

shuffle:
        ldx #51
@i:     txa
        sta deck,x
        dex
        bpl @i
        ldx #51
@s:     inx
        stx TMP
        dex
        jsr rand
@m:     cmp TMP
        bcc @ok
        sbc TMP
        jmp @m
@ok:    tay
        lda deck,x
        pha
        lda deck,y
        sta deck,x
        pla
        sta deck,y
        dex
        bne @s
        rts

; X=index -> carry set if face up and playable
isopen: lda st,x
        beq @no
        cpx #18
        bcs @yes
        ldy c1t,x
        lda st,y
        bne @no
        ldy c2t,x
        lda st,y
        bne @no
@yes:   sec
        rts
@no:    clc
        rts

; A=card -> carry set if one rank from waste
adjw:   tay
        lda rkt,y
        sta TMP
        ldy waste
        lda rkt,y
        sec
        sbc TMP
        cmp #1
        beq @y
        cmp #$FF
        beq @y
        cmp #12
        beq @y
        cmp #$F4
        beq @y
        clc
        rts
@y:     sec
        rts

buildavail:
        lda #0
        sta navail
        sta COL
@c:     ldx #0
@i:     lda cxt,x
        cmp COL
        bne @n
        jsr isopen
        bcc @n
        txa
        ldy navail
        sta avail,y
        inc navail
@n:     inx
        cpx #28
        bne @i
        inc COL
        inc COL
        lda COL
        cmp #40
        bcc @c
        rts

checkstate:
        lda pend
        sta msg
        lda #0
        sta pend
        lda cleared
        cmp #28
        bne @notwin
        lda #52
        sec
        sbc sp
        sta TMP
        asl
        asl
        clc
        adc TMP
        adc #50
        sta bonus
        clc
        adc score
        sta score
        lda score+1
        adc #0
        sta score+1
        lda #1
        sta over
        lda #2
        sta msg
        jmp @hi
@notwin:
        ldx #0
@a:     cpx navail
        beq @none
        ldy avail,x
        lda tab,y
        jsr adjw
        bcs @some
        inx
        bne @a
@none:  lda sp
        cmp #52
        bcc @np
        lda #1
        sta over
        lda #3
        sta msg
        jmp @hi
@np:    lda #4
        sta msg
        rts
@some:  lda msg
        bne @r
        lda run
        cmp #3
        bcc @r
        lda #5
        sta msg
@r:     rts
@hi:    lda score+1
        cmp hisc+1
        bcc @r
        bne @set
        lda score
        cmp hisc
        bcc @r
        beq @r
@set:   lda score
        sta hisc
        lda score+1
        sta hisc+1
        rts

; ---------- drawing ----------
hgron:  sta $C050
        sta $C053
        sta $C054
        sta $C057
        rts

buildrows:
        ldx #0
@l:     txa
        and #7
        asl
        asl
        ora #$20
        sta rowhi,x
        txa
        lsr
        lsr
        lsr
        and #7
        lsr
        pha
        lda #0
        ror
        sta rowlo,x
        pla
        clc
        adc rowhi,x
        sta rowhi,x
        txa
        and #$C0
        beq @s
        cmp #$40
        bne @two
        lda #$28
        bne @add
@two:   lda #$50
@add:   clc
        adc rowlo,x
        sta rowlo,x
@s:     inx
        cpx #192
        bne @l
        rts

; fill hires rows TMP..TMP2-1 with green felt
fillrows:
        ldx TMP
@r:     lda rowlo,x
        sta PTR
        lda rowhi,x
        sta PTR+1
        ldy #39
@c:     lda #$2A
        sta (PTR),y
        dey
        lda #$55
        sta (PTR),y
        dey
        bpl @c
        inx
        cpx TMP2
        bne @r
        rts

; set PTR to hires row (X = card row) for card at CC,CY
cardrow:
        txa
        clc
        adc CY
        tax
        lda rowlo,x
        clc
        adc CC
        sta PTR
        lda rowhi,x
        adc #0
        sta PTR+1
        rts

; draw card CV at byte col CC, top CY; CF=1 face down
drawcard:
        ldx #0
@row:   stx CNT
        jsr cardrow
        ldx CNT
        beq @blk
        cpx #31
        beq @blk
        lda CF
        beq @wht
        cpx #3
        bcc @wht
        cpx #29
        bcs @wht
        ldy #0
        lda #$AA
        sta (PTR),y
        iny
        lda #$D5
        sta (PTR),y
        iny
        lda #$AA
        sta (PTR),y
        jmp @nx
@blk:   lda #0
        ldy #0
        sta (PTR),y
        iny
        sta (PTR),y
        iny
        sta (PTR),y
        jmp @nx
@wht:   ldy #0
        lda #$7E
        sta (PTR),y
        iny
        lda #$7F
        sta (PTR),y
        iny
        lda #$3F
        sta (PTR),y
@nx:    ldx CNT
        inx
        cpx #32
        bne @row
        lda CF
        beq @face
        rts
@face:  ldx CV
        lda rkt,x
        sta RK
        lda sut,x
        sta SU
        lda #0
        sta GC
        sta GB
        lda RK
        asl
        asl
        asl
        SETGP rankn
        lda #3
        sta GR
        lda #7
        sta GN
        jsr drawgl
        lda SU
        asl
        asl
        asl
        SETGP suitn
        lda #11
        sta GR
        lda #5
        sta GN
        jsr drawgl
        lda #2
        sta GB
        lda SU
        asl
        asl
        asl
        SETGP suitr
        lda #16
        sta GR
        jsr drawgl
        lda RK
        asl
        asl
        asl
        SETGP rankr
        lda #22
        sta GR
        lda #7
        sta GN
        jsr drawgl
        lda #1
        sta GB
        ldx SU
        lda redt,x
        sta GC
        lda SU
        asl
        asl
        asl
        asl
        SETGP suitb
        lda #11
        sta GR
        lda #9
        sta GN
        jsr drawgl
        rts

; glyph GP, byte GB, start row GR, GN rows, GC=1 orange
drawgl: ldx #0
@l:     stx CNT2
        txa
        clc
        adc GR
        tax
        jsr cardrow
        ldy CNT2
        lda (GP),y
        sta TMP
        ldy GB
        eor #$7F
        and (PTR),y
        ldx GC
        beq @st
        sta TMP2
        lda TMP
        and #$2A
        ora TMP2
        ora #$80
@st:    sta (PTR),y
        ldx CNT2
        inx
        cpx GN
        bne @l
        rts

invsel: ldx sel
        lda cxt,x
        sta CC
        lda cyt,x
        sta CY
        ldx #0
@r:     stx CNT
        jsr cardrow
        ldy #2
@b:     lda (PTR),y
        eor #$7F
        sta (PTR),y
        dey
        bpl @b
        ldx CNT
        inx
        cpx #32
        bne @r
        rts

drawtab:
        lda #0
        sta TMP
        lda #88
        sta TMP2
        jsr fillrows
        ldx #0
@l:     stx DI
        lda st,x
        beq @n
        lda cxt,x
        sta CC
        lda cyt,x
        sta CY
        lda tab,x
        sta CV
        jsr isopen
        lda #0
        bcs @u
        lda #1
@u:     sta CF
        jsr drawcard
@n:     ldx DI
        inx
        cpx #28
        bne @l
        lda sel
        bmi @x
        jsr invsel
@x:     rts

drawpiles:
        lda #96
        sta TMP
        lda #140
        sta TMP2
        jsr fillrows
        lda sp
        cmp #52
        bcs @no
        lda #14
        sta CC
        lda #102
        sta CY
        lda #1
        sta CF
        jsr drawcard
        lda sp
        cmp #48
        bcs @no
        lda #14
        sta CC
        lda #100
        sta CY
        jsr drawcard
        lda #98
        sta CY
        jsr drawcard
@no:    lda #22
        sta CC
        lda #100
        sta CY
        lda waste
        sta CV
        lda #0
        sta CF
        jsr drawcard
        rts

; ---------- text ----------
setpos: tay
        txa
        clc
        adc txlo,y
        sta PTR
        lda txhi,y
        adc #0
        sta PTR+1
        rts
putsn:  lda #$FF
        sta ANDM
        lda #$80
        sta ORAM
        jmp puts
putsi:  lda #$3F
        sta ANDM
        lda #0
        sta ORAM
puts:   ldy #0
@l:     lda (GP),y
        beq @d
        and ANDM
        ora ORAM
        sta (PTR),y
        iny
        bne @l
@d:     tya
        clc
        adc PTR
        sta PTR
        bcc @x
        inc PTR+1
@x:     rts
putc:   ldy #0
        sta (PTR),y
        inc PTR
        bne @x
        inc PTR+1
@x:     rts

clrrow: ldx #0
        jsr setpos
        ldy #39
        lda #$A0
@l:     sta (PTR),y
        dey
        bpl @l
        rts
clrtext:
        lda #23
        sta CNT
@l:     lda CNT
        jsr clrrow
        dec CNT
        bpl @l
        rts

printnum:
        lda #0
        sta STARTED
        ldx #0
@pow:   lda #0
        sta DIG
@sub:   lda NUM
        sec
        sbc plo,x
        sta TMP
        lda NUM+1
        sbc phi,x
        bcc @done
        sta NUM+1
        lda TMP
        sta NUM
        inc DIG
        bne @sub
@done:  lda DIG
        bne @out
        lda STARTED
        beq @skip
@out:   lda #1
        sta STARTED
        lda DIG
        ora #$B0
        jsr putc
@skip:  inx
        cpx #4
        bne @pow
        lda NUM
        ora #$B0
        jsr putc
        rts
plo:    .byte <10000,<1000,<100,<10
phi:    .byte >10000,>1000,>100,>10

drawstatus:
        lda #20
        jsr clrrow
        lda #21
        jsr clrrow
        PRINTAT 20,0,s_score
        lda score
        sta NUM
        lda score+1
        sta NUM+1
        jsr printnum
        PRINTAT 20,12,s_run
        lda run
        sta NUM
        lda #0
        sta NUM+1
        jsr printnum
        PRINTAT 20,19,s_stock
        lda #52
        sec
        sbc sp
        sta NUM
        lda #0
        sta NUM+1
        jsr printnum
        PRINTAT 20,29,s_hi
        lda hisc
        sta NUM
        lda hisc+1
        sta NUM+1
        jsr printnum
        lda msg
        cmp #1
        bne @m2
        PRINTAT 21,1,m_peak
        rts
@m2:    cmp #2
        bne @m3
        PRINTINV 21,0,m_win
        lda #$A0
        jsr putc
        lda #$AB
        jsr putc
        lda bonus
        sta NUM
        lda #0
        sta NUM+1
        jsr printnum
        rts
@m3:    cmp #3
        bne @m4
        PRINTINV 21,1,m_over
        rts
@m4:    cmp #4
        bne @m5
        PRINTAT 21,1,m_noplay
        rts
@m5:    cmp #5
        bne @m6
        PRINTAT 21,1,m_run
        lda run
        sta NUM
        lda #0
        sta NUM+1
        jsr printnum
        lda #$A1
        jsr putc
@m6:    rts

; ---------- sound ----------
tone:   sty TMP
@c:     lda SPKR
        ldy TMP
@d:     dey
        bne @d
        dex
        bne @c
        rts
sndtick: ldx #3
        ldy #30
        jmp tone
sndplay: ldx #40
        ldy #50
        jsr tone
        ldx #50
        ldy #38
        jmp tone
snddraw: ldx #20
        ldy #120
        jmp tone
snderr: ldx #40
        ldy #250
        jmp tone
sndend: lda msg
        cmp #2
        bne @lose
        ldx #60
        ldy #80
        jsr tone
        ldx #75
        ldy #64
        jsr tone
        ldx #90
        ldy #53
        jsr tone
        ldx #160
        ldy #40
        jmp tone
@lose:  ldx #60
        ldy #120
        jsr tone
        ldx #80
        ldy #180
        jmp tone

; ---------- strings ----------
t1:     .byte " TRIPEAKS SOLITAIRE ",0
t2:     .byte "PLAY CARDS ONE HIGHER OR LOWER THAN THE",0
t3:     .byte "WASTE CARD. CLEAR ALL 3 PEAKS TO WIN!",0
t4:     .byte "CLICK OR PRESS A KEY TO DEAL (ESC QUIT)",0
h1:     .byte "CLICK A CARD TO PLAY, THE DECK TO DRAW",0
h2:     .byte "OR ARROWS/RETURN/SPACE  N:NEW  ESC:QUIT",0
s_score: .byte "SCORE ",0
s_run:  .byte "RUN ",0
s_stock: .byte "STOCK ",0
s_hi:   .byte "HIGH ",0
m_peak: .byte "PEAK CLEARED! +15",0
m_win:  .byte " YOU CLEARED ALL THE PEAKS! ",0
m_over: .byte " NO MORE MOVES - GAME OVER ",0
m_noplay: .byte "NO PLAY - PRESS SPACE TO DRAW",0
m_run:  .byte "GREAT RUN OF ",0
redt:   .byte 0,1,1,0
demov:  .byte 0,0,0,9,23,50,38,0
democ:  .byte 6,18,30,10,14,18,22,26
demoy:  .byte 12,12,12,60,60,60,60,60
demof:  .byte 1,1,1,0,0,0,0,0

rankn:
  .byte $1C,$22,$22,$3E,$22,$22,$22,$00
  .byte $1C,$22,$20,$18,$04,$02,$3E,$00
  .byte $1E,$20,$20,$1C,$20,$20,$1E,$00
  .byte $10,$18,$14,$12,$3E,$10,$10,$00
  .byte $3E,$02,$1E,$20,$20,$22,$1C,$00
  .byte $18,$04,$02,$1E,$22,$22,$1C,$00
  .byte $3E,$20,$10,$08,$04,$04,$04,$00
  .byte $1C,$22,$22,$1C,$22,$22,$1C,$00
  .byte $1C,$22,$22,$3C,$20,$10,$0C,$00
  .byte $3A,$2A,$2A,$2A,$2A,$2A,$3A,$00
  .byte $38,$10,$10,$10,$10,$12,$0C,$00
  .byte $1C,$22,$22,$22,$2A,$12,$2C,$00
  .byte $22,$12,$0A,$06,$0A,$12,$22,$00
rankr:
  .byte $22,$22,$22,$3E,$22,$22,$1C,$00
  .byte $3E,$20,$10,$0C,$02,$22,$1C,$00
  .byte $3C,$02,$02,$1C,$02,$02,$3C,$00
  .byte $04,$04,$3E,$24,$14,$0C,$04,$00
  .byte $1C,$22,$02,$02,$3C,$20,$3E,$00
  .byte $1C,$22,$22,$3C,$20,$10,$0C,$00
  .byte $10,$10,$10,$08,$04,$02,$3E,$00
  .byte $1C,$22,$22,$1C,$22,$22,$1C,$00
  .byte $18,$04,$02,$1E,$22,$22,$1C,$00
  .byte $2E,$2A,$2A,$2A,$2A,$2A,$2E,$00
  .byte $18,$24,$04,$04,$04,$04,$0E,$00
  .byte $1A,$24,$2A,$22,$22,$22,$1C,$00
  .byte $22,$24,$28,$30,$28,$24,$22,$00
suitn:
  .byte $08,$1C,$3E,$08,$1C,$00,$00,$00
  .byte $14,$3E,$3E,$1C,$08,$00,$00,$00
  .byte $08,$1C,$3E,$1C,$08,$00,$00,$00
  .byte $08,$1C,$2A,$3E,$08,$00,$00,$00
suitr:
  .byte $1C,$08,$3E,$1C,$08,$00,$00,$00
  .byte $08,$1C,$3E,$3E,$14,$00,$00,$00
  .byte $08,$1C,$3E,$1C,$08,$00,$00,$00
  .byte $08,$3E,$2A,$1C,$08,$00,$00,$00
suitb:
  .byte $08,$1C,$3E,$7F,$7F,$7F,$2A,$08
  .byte $1C,$00,$00,$00,$00,$00,$00,$00
  .byte $36,$7F,$7F,$7F,$3E,$3E,$1C,$1C
  .byte $08,$00,$00,$00,$00,$00,$00,$00
  .byte $08,$1C,$1C,$3E,$7F,$3E,$1C,$1C
  .byte $08,$00,$00,$00,$00,$00,$00,$00
  .byte $1C,$1C,$1C,$6B,$7F,$6B,$08,$08
  .byte $1C,$00,$00,$00,$00,$00,$00,$00
cxt: .byte 6,18,30,4,8,16,20,28,32,2,6,10,14,18,22,26,30,34,0,4,8,12,16,20,24,28,32,36
cyt: .byte 4,4,4,20,20,20,20,20,20,36,36,36,36,36,36,36,36,36,52,52,52,52,52,52,52,52,52,52
c1t: .byte 3,5,7,9,10,12,13,15,16,18,19,20,21,22,23,24,25,26,255,255,255,255,255,255,255,255,255,255
c2t: .byte 4,6,8,10,11,13,14,16,17,19,20,21,22,23,24,25,26,27,255,255,255,255,255,255,255,255,255,255
rkt: .byte 0,1,2,3,4,5,6,7,8,9,10,11,12,0,1,2,3,4,5,6,7,8,9,10,11,12,0,1,2,3,4,5,6,7,8,9,10,11,12,0,1,2,3,4,5,6,7,8,9,10,11,12
sut: .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,2,2,2,2,2,2,2,2,2,2,2,2,2,3,3,3,3,3,3,3,3,3,3,3,3,3
txlo: .byte $00,$80,$00,$80,$00,$80,$00,$80,$28,$A8,$28,$A8,$28,$A8,$28,$A8,$50,$D0,$50,$D0,$50,$D0,$50,$D0
txhi: .byte $04,$04,$05,$05,$06,$06,$07,$07,$04,$04,$05,$05,$06,$06,$07,$07,$04,$04,$05,$05,$06,$06,$07,$07

; ---------- variables ----------
seed:   .res 2
hisc:   .res 2
score:  .res 2
NUM:    .res 2
sp:     .res 1
waste:  .res 1
run:    .res 1
cleared: .res 1
over:   .res 1
pend:   .res 1
msg:    .res 1
bonus:  .res 1
navail: .res 1
cp:     .res 1
sel:    .res 1
OX:     .res 1
COL:    .res 1
DI:     .res 1
CC:     .res 1
CY:     .res 1
CV:     .res 1
CF:     .res 1
RK:     .res 1
SU:     .res 1
GB:     .res 1
GR:     .res 1
GN:     .res 1
GC:     .res 1
ANDM:   .res 1
ORAM:   .res 1
STARTED: .res 1
DIG:    .res 1
deck:   .res 52
tab:    .res 28
st:     .res 28
avail:  .res 28
rowlo:  .res 192
rowhi:  .res 192
hasmouse: .res 1
mslot:  .res 1
mcn:    .res 1
mn0:    .res 1
mparm:  .res 1
mvec:   .res 2
mx:     .res 2
my:     .res 1
mstat:  .res 1
dmx:    .res 2
dmy:    .res 1
curvis: .res 1
dbc:    .res 1
crow:   .res 1
cidx:   .res 1
ck:     .res 1
mt:     .res 1
mt2:    .res 1
mq:     .res 1
ccol:   .res 1
bsh:    .res 1
brow:   .res 1
p0:     .res 1
p1:     .res 1
p2:     .res 1
c0:     .res 1
c1:     .res 1
c2:     .res 1
cursave: .res 51
curtab: .res 714

; frame.s -- GEOS on the Atari: our share of GEOS's frame interrupt (its NMI, the
; vertical blank). frame_init puts `frame` in front of whatever intTopVector held
; (GEOS's mouse, timers and the like), and frame_done puts it back.
;
; Once a frame: our tick count (net_sio.s's 4-second safety call) and PROCEED.
; geos-atari's NMI counts every frame (jiffyCounter) but skips intTopVector
; while its kernal's bank is in (interrupt_lock): during its drawing, disk reads and
; such calls as GetNextChar. A loop of those loses most of our ticks (a minute's turn
; clock under the instruction pages showed 54 s left after 19). So ticks() reads
; GEOS's count, its address taken from the INC in GEOS's NMI handler (STA NMIRES, then
; INC jiffyCounter), and ours only should that not be there. FujiNet's PROCEED (data waiting) reaches the PIA's CA1
; input, whose latch is PACTL bit 7. GEOS passes on no PIA interrupt, and its
; joystick driver reads PORTA every frame, which clears the latch, so this looks
; just before it does: GEOS calls intTopVector first, and the joystick from there.
;
; The chords can't wait for intTopVector: GEOS skips it while its kernal bank is in,
; which is whenever it draws, and the game draws most just as a chord starts (the
; board's news), so a chord stopped changing: its arpeggio stuck on one note and
; its fade held, and it sounded choppy and too long. So `nmi` goes in front of
; GEOS's NMI handler (the vector at $FFFA) and steps the chord on every frame,
; locked or not; it, sound.s and all they touch are in LOWCODE, below the bank's
; $4000-$7FFF. During net_sio.s's transfers (sio_busy) it is the whole NMI: the
; chord, GEOS's jiffyCounter and the acknowledgement, about 120 cycles at most,
; within one byte at 19200 (930), where GEOS's own handler is too long for one.
; Before, a transfer turned the frame interrupt off, and the chord stopped with it.
;
; void frame_init(void)  (snd_init's, under GEOS)
; void frame_done(void)
; unsigned char ticks(void)  frames, a free-running byte

        .export frame_init, _frame_done, geos_tick, _geos_tick, _ticks, sio_busy
        .import net_ready, snd_vbi, snd_vol, _snd_hold
        .importzp ptr1

NMI_VECTOR = $FFFA      ; RAM under GEOS: its NMI handler

intTopVector = $849D
PACTL   = $D302
NMIEN   = $D40E
NMIRES  = $D40F

        .segment "LOWCODE"

geos_tick:
_geos_tick: .byte 0
sio_busy: .byte 0       ; bit 7: net_sio.s is in a transfer

; The NMI, before GEOS's handler: the chord, then GEOS's, or during our SIO, only
; the frame count. 23 cycles on to GEOS's when no chord sounds.
nmi:    pha
        lda snd_vol
        beq @on                 ; no chord
        lda _snd_hold
        bne @on                 ; GEOS reads the disk: the chord waits
        txa
        pha
        tya
        pha
        jsr snd_vbi
        pla
        tay
        pla
        tax
@on:    bit sio_busy
        bmi own
        pla
        .byte $4C               ; JMP: GEOS's handler
geosnmi: .word 0
own:    sta NMIRES
        .byte $EE               ; INC: GEOS's jiffyCounter, or geos_tick
jiffy:  .word geos_tick
        pla
        rti

frame_init:
        lda NMI_VECTOR
        sta ptr1
        sta geosnmi
        lda NMI_VECTOR+1
        sta ptr1+1
        sta geosnmi+1
        ldy #3
        lda (ptr1),y
        cmp #$EE                ; INC abs: its operand is jiffyCounter
        bne :+
        iny
        lda (ptr1),y
        sta count
        sta jiffy
        iny
        lda (ptr1),y
        sta count+1
        sta jiffy+1
:       lda intTopVector
        ldx intTopVector+1
        sta old
        stx old+1               ; (in the JMP itself: a JMP ($xxFF) would read the wrong high byte)
        lda #0
        sta NMIEN               ; no frame interrupt halfway through a vector
        lda #<frame
        sta intTopVector
        lda #>frame
        sta intTopVector+1
        lda #<nmi
        sta NMI_VECTOR
        lda #>nmi
        sta NMI_VECTOR+1
        lda #$40
        sta NMIEN
        rts

; GEOS's vectors back, before the DeskTop.
_frame_done:
        lda geosnmi+1
        beq @rts                ; frame_init never ran
        lda #0
        sta NMIEN
        lda old
        sta intTopVector
        lda old+1
        sta intTopVector+1
        lda geosnmi
        sta NMI_VECTOR
        lda geosnmi+1
        sta NMI_VECTOR+1
        lda #$40
        sta NMIEN
@rts:   rts

_ticks: .byte $AD               ; LDA: GEOS's count, or geos_tick
count:  .word geos_tick
        ldx #0
        rts

frame:  inc geos_tick
        bit PACTL               ; PROCEED latched since the last look?
        bpl :+
        lda #1
        sta net_ready
:       .byte $4C               ; JMP: on to what intTopVector held before
old:    .word 0

; frame.asm -- the NABU PC's frame, in place of the Adam's nmi.asm. The VDP's
; interrupt is a maskable one here: the IM 2 table's VDP entry (z88dk's:
; I * 256 + 6), let through by bit 4 (10h) of the interrupt mask, the AY's
; I/O port A (register 14). Each frame it counts `frames` (ticks()), plays
; the sound (sound.asm), turns the joystick into the pad's events and, on the
; title, writes the static into its tiles, as the Adam's NMI does.
;
; Reading the VDP's status acknowledges the interrupt, but also resets its
; address latch, which would spoil an address being set or a burst of data
; under way. While the program is at the VDP (vdp_busy, vdp.h) the status is
; left and vdp_pend set; the VDP would hold its interrupt line down, and a
; maskable interrupt would come straight back, so the VDP is taken out of
; the mask until VDP_UNLOCK catches up (vdp_catch_up), as FujiBlast's NABU
; port does. Every other write to the AY's registers runs with interrupts
; off (rn.c, sound.asm's sn_out), so this one can't come between a latch
; and its data.
;
; The pad: the NABU's joystick (input.c keeps its byte, nabu_joy: left 1,
; down 2, right 4, up 8, fire 10h) as the Adam's controller would give it:
; fire = A $80, up $08, down $04, left $02, right $01; what was newly
; pressed goes into the 8-event ring input.c empties. (No keypad: SELECT,
; START and the digits are the keyboard's.)

        SECTION code_user

        PUBLIC  _frame_install, _vdp_catch_up
        PUBLIC  _vdp_busy, _vdp_pend, _frames, _int_mask, _nabu_joy
        PUBLIC  _pad_ring, _pad_head, _pad_tail, _pad_now, _pad_digit
        PUBLIC  _noise, _noise_on, _st_adr, _st_n
        EXTERN  snd_frame

        defc    MASK = $30              ; the keyboard (20h) and the VDP (10h)

; void frame_install(void): our handler in the VDP's entry, the VDP let through
_frame_install:
        di
        ld      a,i
        ld      h,a
        ld      l,6
        ld      de,vdp_isr
        ld      (hl),e
        inc     hl
        ld      (hl),d
        ld      a,MASK
        ld      (_int_mask),a
        ld      a,14
        out     ($41),a
        ld      a,MASK
        out     ($40),a
        in      a,($A1)                 ; (one that was waiting: gone)
        ei
        ret

vdp_isr:
        push    af
        ld      a,(_vdp_busy)
        or      a
        jr      nz,defer
        in      a,($A1)                 ; the status: acknowledges it
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        call    frame
        ld      a,(_noise_on)
        or      a
        call    nz,static
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ei
        reti
defer:
        ld      a,1
        ld      (_vdp_pend),a
        ld      a,14
        out     ($41),a
        ld      a,(_int_mask)
        and     $EF                     ; the VDP out of the mask
        out     ($40),a
        pop     af
        ei
        reti

; the frames the program kept the VDP from (VDP_UNLOCK), then the VDP back in the mask
_vdp_catch_up:
        ld      a,i                     ; (P/V: interrupts were on)
        di
        push    af
cu_again:
        xor     a
        ld      (_vdp_pend),a
        in      a,($A1)
        rla
        call    c,frame
        ld      a,14
        out     ($41),a
        ld      a,(_int_mask)
        out     ($40),a
        pop     af
        ret     po
        ei
        ret

frame:
        ld      hl,_frames
        inc     (hl)
        call    snd_frame
pad:
        ld      a,(_pad_now)
        ld      (prev),a
        ld      a,(_nabu_joy)
        ld      c,a
        xor     a
        bit     3,c
        jr      z,p_s
        or      $08                     ; up
p_s:    bit     1,c
        jr      z,p_w
        or      $04                     ; down
p_w:    bit     0,c
        jr      z,p_e
        or      $02                     ; left
p_e:    bit     2,c
        jr      z,p_f
        or      $01                     ; right
p_f:    bit     4,c
        jr      z,p_ev
        or      $80                     ; fire: A
p_ev:   ld      b,a
        ld      (_pad_now),a
        ld      a,(prev)
        cpl
        and     b
        ret     z
push:   ld      c,a                     ; the event
        ld      a,(_pad_head)
        ld      e,a
        ld      d,0
        ld      hl,_pad_ring
        add     hl,de
        ld      (hl),c
        inc     a
        and     7
        ld      hl,_pad_tail
        cp      (hl)
        ret     z                       ; full: dropped
        ld      (_pad_head),a
        ret

; ---------------------------------------------------------------- the title's static
; 8 random bytes into each of the st_n tiles at st_adr (text.c txt_title),
; from a different place in `noise` each frame (an 8-bit LFSR). In the
; vertical blank: no wait between bytes.
static:
        ld      a,(noise_at)            ; never 0, so it starts at 1
        or      a
        jr      nz,st_lf
        inc     a
st_lf:  add     a,a
        jr      nc,st_at
        xor     $1D
st_at:  ld      (noise_at),a
        ld      c,a
        ld      a,(_st_n)
        or      a
        ret     z
        ld      b,a
        ld      hl,_st_adr
st_tile:
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,e
        out     ($A1),a
        ld      a,d
        or      $40
        out     ($A1),a
        push    hl
        push    bc
        ld      b,0
        ld      hl,_noise
        add     hl,bc                   ; noise + c: up to 7 past its 256 (it has 264)
        ld      b,8
st_byte:
        ld      a,(hl)
        out     ($A0),a
        inc     hl
        djnz    st_byte
        pop     bc
        pop     hl
        ld      a,c
        add     a,8
        ld      c,a
        djnz    st_tile
        ret

        SECTION bss_user
_vdp_busy:      defs    1
_vdp_pend:      defs    1
_frames:        defs    1
_int_mask:      defs    1
_nabu_joy:      defs    1
_pad_ring:      defs    8
_pad_head:      defs    1
_pad_tail:      defs    1
_pad_now:       defs    1       ; the buttons held, as the last frame found them
_pad_digit:     defs    1
_noise:         defs    264     ; random bytes (text.c fills it)
_noise_on:      defs    1       ; the title's static runs
_st_adr:        defs    16      ; the static's tiles: their patterns' addresses
_st_n:          defs    1
prev:           defs    1
noise_at:       defs    1

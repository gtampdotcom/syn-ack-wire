/* The NABU PC's start and quit (platform.h's platform_quit, QUIT_TO_OS).
 *
 * nabu_start (from snd_init, the first thing main does): the AY's tones off
 * and its port A an output (the interrupt mask), our keyboard handler
 * (nabu_hw.asm) and the frame's (frame.asm) in the IM 2 table, both let
 * through. platform_quit: back to the boot ROM (the Internet Adapter's
 * menu), as after a reset. */
#include <stdint.h>
#include "../platform.h"

__sfr __at 0x40 IO_AY_DATA;
__sfr __at 0x41 IO_AY_LATCH;

void kb_install(void);                  /* nabu_hw.asm */
void frame_install(void);               /* frame.asm */
void sound_off(void);                   /* sn.c */

static unsigned char started;

void nabu_start(void)
{
    if (started)
        return;
    started = 1;
    __asm__("di");
    IO_AY_LATCH = 7;
    IO_AY_DATA = 0x7F;                  /* the tones off; port A an output, B an input */
    IO_AY_LATCH = 14;
    IO_AY_DATA = 0x20;
    __asm__("ei");
    kb_install();
    frame_install();
}

void platform_quit(void)
{
    __asm__("di");
    sound_off();
    __asm
        ld      a,14
        out     (0x41),a
        xor     a
        out     (0x40),a                ; no interrupts
        ld      a,0x80                  ; VDP register 1: 16K, blanked, no interrupt
        out     (0xA1),a
        ld      a,0x81
        out     (0xA1),a
        in      a,(0xA1)
        ld      a,2                     ; the boot ROM back in
        out     (0),a
        rst     0
    __endasm;
}

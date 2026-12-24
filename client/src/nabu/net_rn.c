/* The platform.h network calls for the NABU PC: a TCP socket the NABU
 * Internet Adapter makes (RetroNET's D0h-D4h, rn.c built with
 * NABU_TCP_NETWORK), in place of the Adam's FujiNet (src/adam/net_fn.c).
 * Every call returns 0 when fine, else NET_CLOSED.
 *
 * The adapter is the other end of the HCCA and answers at once, but each
 * call runs with interrupts off for a millisecond or two, so net_poll asks
 * at most every POLL_TICKS frames: a read of as many bytes as rx_ring has
 * room for (a read with nothing waiting is answered with none). net_send
 * writes at once. The link is down after DOWN_AFTER reads in a row say the
 * socket is shut, or a call the adapter doesn't answer.
 *
 * The lobby's AppKeys are files in the adapter's store (rn.c); with no
 * lobby name (key 0) saved, the player name set in the adapter. */
#include <string.h>
#include <stdint.h>
#include "../platform.h"

uint8_t network_open(const char *devicespec, uint8_t mode, uint8_t trans);
uint8_t network_status(const char *devicespec, uint16_t *bw, uint8_t *conn, uint8_t *err);
int16_t network_read(const char *devicespec, uint8_t *buf, uint16_t len);
uint8_t network_write(const char *devicespec, const uint8_t *buf, uint16_t len);
uint8_t network_close(const char *devicespec);
uint16_t custom_read_appkey(uint16_t creator_id, uint8_t app_id, uint8_t key_id, char *destination);

#define POLL_TICKS 3
#define DOWN_AFTER 3

unsigned char rx_ring[256], rx_head, rx_tail, tx[16];

static const char dev[] = "N:";
static unsigned char up, down, polled, free_n, i;
static unsigned char rbuf[128];
static int16_t got;

unsigned char __fastcall__ net_open(const char *url)
{
    unsigned bw;
    unsigned char conn, err;

    rx_head = rx_tail = 0;
    down = 0;
    up = 0;
    if (network_open(url, 0, 0) || network_status(dev, &bw, &conn, &err) || !conn) {
        network_close(dev);
        return NET_CLOSED;
    }
    up = 1;
    polled = ticks() - POLL_TICKS;
    return 0;
}

void net_close(void)
{
    if (up)
        network_close(dev);
    up = 0;
}

unsigned char net_poll(void)
{
    if (!up)
        return NET_CLOSED;
    if ((unsigned char)(ticks() - polled) < POLL_TICKS)
        return 0;
    polled = ticks();
    free_n = (unsigned char)(rx_head - rx_tail - 1);    /* the ring's room */
    if (!free_n)
        return 0;
    if (free_n > sizeof rbuf)
        free_n = sizeof rbuf;
    got = network_read(dev, rbuf, free_n);
    if (got < 0) {
        if (++down >= DOWN_AFTER) {
            net_close();
            return NET_CLOSED;
        }
        return 0;
    }
    down = 0;
    for (i = 0; i < (unsigned char)got; ++i)
        rx_ring[rx_tail++] = rbuf[i];
    return 0;
}

unsigned char __fastcall__ net_send(unsigned char len)
{
    if (!up || network_write(dev, tx, len)) {
        net_close();
        return NET_CLOSED;
    }
    return 0;
}

/* The lobby's AppKey (creator 1, app 1) as a C string from rx_ring[2]; its length, 0 if none. */
unsigned char __fastcall__ net_appkey(unsigned char key)
{
    custom_read_appkey(1, 1, key, (char *)rx_ring + 2);
    rx_ring[2 + 64] = 0;
    for (i = 0; rx_ring[2 + i]; ++i)
        ;
    return i;
}

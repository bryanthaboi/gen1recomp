/* Included in the ARM7 microphone responder. Only the current frame's
 * signed 16 kHz mono samples enter the game. There is no host input device,
 * queue or retained source buffer. The DS timer advances even in silence. */
#include <stdint.h>

#define BLACK_MIC_LAST 0x02FFFF90u
#define BLACK_MIC_CLOCK 33513982u
#define BLACK_MIC_FRAME 560190u

void black_mic_step(const int16_t *mono, uint32_t count);
int black_mic_active(void);

static struct {
    u32 next;
    u32 fields[3];
} black_mic_rx;

static struct {
    u8 *buffer;
    u32 address, size, offset, period, remaining, flags;
} black_mic;

/* The matched SDK sends address, byte count and timer period high half
 * first, numbered 1..6. Reject out-of-order or truncated requests. */
static void black_mic_payload(u32 data)
{
    u32 n = (data >> 16) & 0xffu;
    if (n != black_mic_rx.next || n < 1 || n > 6) {
        black_mic_rx.next = 0;
        return;
    }
    if (n & 1u)
        black_mic_rx.fields[n / 2] = data << 16;
    else
        black_mic_rx.fields[n / 2 - 1] |= data & 0xffffu;
    ++black_mic_rx.next;
}

static void black_mic_stop(void)
{
    /* Readers can still ask where the last complete word was written. */
    memset(&black_mic, 0, sizeof black_mic);
}

int black_mic_active(void)
{
    return black_mic.buffer != NULL;
}

static int black_mic_start(u32 flags)
{
    u32 address = black_mic_rx.fields[0];
    u32 size = black_mic_rx.fields[1];
    u32 period = black_mic_rx.fields[2];
    u32 limit = BW_DS_MAIN_BASE + BW_DS_MAIN_SIZE - 0x1000u;
    u32 zero = 0;
    if (black_mic_active() || black_mic_rx.next != 7)
        return RES_ILLEGAL_STATUS;
    if (address < BW_DS_MAIN_BASE || address >= limit || size > limit - address ||
        size == 0 || ((size | address) & 31u) || bw_ds_registered(address, size))
        return RES_ILLEGAL_STATUS;
    if (period < 0x2bfu || period > UINT32_MAX - BLACK_MIC_FRAME ||
        (flags & ~0x17u) || (flags & 7u) == 4 || (flags & 7u) == 6)
        return 2; /* illegal parameter */

    black_mic.buffer = bw_ds_ptr(address);
    black_mic.address = address;
    black_mic.size = size;
    black_mic.period = black_mic.remaining = period;
    black_mic.flags = flags;
    memcpy(bw_ds_ptr(BLACK_MIC_LAST), &zero, sizeof zero);
    return RES_SUCCESS;
}

void black_mic_step(const int16_t *mono, uint32_t count)
{
    u32 tick, last;
    if (!black_mic_active()) return;
    if (!mono || count > 272) count = 0;
    last = 0;
    for (tick = black_mic.remaining; tick <= BLACK_MIC_FRAME; tick += black_mic.period) {
        u32 i = (u32)((uint64_t)(tick - 1) * 16000u / BLACK_MIC_CLOCK);
        int sample = i < count ? mono[i] : 0;
        u16 value;
        /* Black requests ~8.18 kHz. Average each pair at that rate
         * before converting to the requested signed/unsigned format. */
        if (black_mic.period >= 4096 && i && i < count)
            sample = (sample + mono[i - 1]) / 2;
        value = (u16)(sample + ((black_mic.flags & 2u) ? 0 : 32768));
        if (black_mic.flags & 1u) {
            /* Twelve significant bits, left aligned in a PCM16 slot. */
            black_mic.buffer[black_mic.offset++] = (u8)(value & 0xf0u);
        }
        black_mic.buffer[black_mic.offset++] = (u8)(value >> 8);
        if (!(black_mic.offset & 3u))
            last = black_mic.address + black_mic.offset - 4;
        if (black_mic.offset == black_mic.size) {
            int loop = (black_mic.flags & 0x10u) != 0;
            if (loop) black_mic.offset = 0;
            else black_mic_stop();
            /* MicCommonCallback dispatches 0x51 to the original full
             * callback. The normal PXI receive IRQ delivers it. */
            (void)bw_pxi_arm7_send(BW_PXI_TAG_MIC, SPI_START | SPI_END | 0xd100u, 0);
            if (!loop) break;
        }
    }
    if (black_mic_active()) black_mic.remaining = tick - BLACK_MIC_FRAME;
    if (last) memcpy(bw_ds_ptr(BLACK_MIC_LAST), &last, sizeof last);
}

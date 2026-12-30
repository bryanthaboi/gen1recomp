/* After integration, run in a muted offline OrbStack builder from repo root.
 * cc -std=c99 -fsigned-char -I.build/eidos -I.build/eidos/sdk \
 *    tests/black/microphone.c -o /tmp/mic-test && /tmp/mic-test
 * Only the PXI bus and DS RAM are mocked. No sound device is accessed. */
#include <assert.h>
#include <stdio.h>
#include "sdk/arm7/mic.c"

enum { BASE = BW_DS_MAIN_BASE + 0x200000, BYTES = 8160, GUARD = 32 };
static u8 memory[GUARD + BYTES + GUARD];
static u32 last, completed, result;
static BwPxiArm7Callback receive;

void *bw_ds_ptr(u32 address)
{
    if (address == BLACK_MIC_LAST) return &last;
    assert(address == BASE);
    return memory + GUARD;
}

int bw_ds_registered(u32 address, u32 size)
{
    (void)size;
    return address == BASE + 32;
}

void bw_pxi_arm7_set_callback(int tag, BwPxiArm7Callback callback)
{
    assert(tag == BW_PXI_TAG_MIC);
    receive = callback;
}

int bw_pxi_arm7_send(int tag, u32 data, int err)
{
    assert(tag == BW_PXI_TAG_MIC && !err);
    if (((data >> 8) & 127) == 0x51) {
        assert((data & 255) == 0);
        ++completed;
    } else result = data & 255;
    return 0;
}

static void send(u32 data) { receive(BW_PXI_TAG_MIC, data, 0); }

static u32 start(u32 command, u32 flags, u32 address, u32 size, u32 rate)
{
    result = 999;
    send(SPI_START | (command << 8) | flags);
    send(0x10000 | (address >> 16));
    send(0x20000 | (address & 65535));
    send(0x30000 | (size >> 16));
    send(0x40000 | (size & 65535));
    send(0x50000 | (rate >> 16));
    send(SPI_END | 0x60000 | (rate & 65535));
    return result;
}

int main(void)
{
    int16_t pcm[272];
    int pos = 0, neg = 0;
    for (int i = 0; i < 272; ++i) pcm[i] = (i / 20) % 2 ? -24000 : 24000;
    memset(memory, 0xa5, sizeof memory);
    bw_arm7_mic_init();
    assert(!black_mic_active());
    assert(start(0x41, 2, BASE, BYTES, 4097) == 0);
    assert(start(0x41, 2, BASE, BYTES, 4097) == 3); /* busy */
    for (int i = 0; i < 59; ++i) black_mic_step(pcm, 268);
    assert(!completed && black_mic_active());
    black_mic_step(pcm, 268);
    black_mic_step(NULL, 0);
    assert(completed == 1 && !black_mic_active() && last == BASE + BYTES - 4);
    for (int i = 0; i < BYTES; ++i) {
        int8_t sample = (int8_t)memory[GUARD + i];
        assert(sample == 93 || sample == -94 || sample == 0);
        pos += sample > 0;
        neg += sample < 0;
    }
    assert(pos > 3000 && neg > 3000);
    for (int i = 0; i < GUARD; ++i)
        assert(memory[i] == 0xa5 && memory[GUARD + BYTES + i] == 0xa5);

    assert(start(0x44, 2, BASE, BYTES, 4097) == 0 && !last);
    for (int i = 0; i < 60; ++i) black_mic_step(NULL, 0);
    assert(completed == 2 && !black_mic_active());
    for (int i = 0; i < BYTES; ++i) assert(!memory[GUARD + i]);

    assert(start(0x41, 0, BASE, 0, 4097) == 3);
    assert(start(0x41, 0, BASE, 64, 0) == 2);
    assert(start(0x41, 0, BASE, 64, UINT32_MAX) == 2);
    assert(start(0x41, 0, BASE + 1, 64, 4097) == 3);
    assert(start(0x41, 0, BASE + 32, 64, 4097) == 3);
    assert(start(0x41, 0, BASE, 0xffffffe0, 4097) == 3);
    assert(start(0x41, 0, 0x02ffffe0, 64, 4097) == 3);
    send(SPI_START | 0x4102);
    send(SPI_END | 0x61001); /* missing payload */
    assert(result == 3 && !black_mic_active());
    assert(start(0x41, 0x10, BASE, 256, 4097) == 0);
    black_mic_step(pcm, 273); /* oversized and null input become silence */
    black_mic_step(NULL, 272);
    for (int i = 0; i < 256; ++i) assert(memory[GUARD + i] == 128);
    assert(completed == 3 && black_mic_active());
    send(SPI_START | SPI_END | 0x4200);
    black_mic_step(pcm, 268);
    assert(!black_mic_active() && result == 0 && completed == 3);
    puts("Chatter, silence, buffer guards, invalid requests and stop passed");
    return 0;
}

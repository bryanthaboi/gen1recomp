/* A display-only override for the two fixed-size Game Sync backgrounds.
 * The cartridge still owns every save block. Only the transient copy used
 * by ov029/c_gear.c or ov211/zukan_search_screen.c is replaced. */
#include "../../sdk/save.h"

extern u16 GF_STANDARD_CalcCrc16(const u8 *, u32) __attribute__((weak));
extern void *SAVE_CONTROL_GetExtraSaveRecord(void *, u32, u32) __attribute__((weak));
extern void ZUKAN_SKIN_SAVE_SetValidFlag(void *, u32) __attribute__((weak));

u8 __real_CGEAR_SAVE_GetGsyncState(const void *);
u16 __real_CGEAR_SAVE_GetGsyncId(const void *);
u32 __real_SAVE_CONTROL_LoadExtraSaveWithBuffer(void *, u32, u16, void *, u32);
u32 __real_SAVE_CONTROL_LoadExtraSave(void *, u32, u8);
u8 __wrap_CGEAR_SAVE_GetGsyncState(const void *);
u16 __wrap_CGEAR_SAVE_GetGsyncId(const void *);
u32 __wrap_SAVE_CONTROL_LoadExtraSaveWithBuffer(void *, u32, u16, void *, u32);
u32 __wrap_SAVE_CONTROL_LoadExtraSave(void *, u32, u8);

enum { BLACK_GEAR_BYTES = 0x2600, BLACK_DEX_BYTES = 0x6200 };
static u8 black_gear_image[BLACK_GEAR_BYTES+2];
static u8 black_dex_image[BLACK_DEX_BYTES+2];
static int black_gear_pending, black_gear_loaded;
/* BLACK_DETAILS reports the last display request. Negative numbers
 * identify a failed validation stage, zero means the screen is unopened. */
static int black_skin_gear_status, black_skin_dex_status;

static u16 black_skin_word(const u8 *p)
{
    return (u16)(p[0] | p[1] << 8);
}

static int black_skin_read(u8 *data, u32 size, const char *suffix, int *status)
{
    char path[1024];
    int slot = bw_slots_current();
    *status = -2;
    if (!black_attached || slot < 1 || !GF_STANDARD_CalcCrc16 ||
        bw_slots_path(slot, path, sizeof path) || strlen(path)+strlen(suffix)>=sizeof path)
        return 0;
    strcat(path, suffix);
    *status = -3;
    long bytes = bw_save_read(path, data, size+2);
    if (bytes != (long)(size+2)) {
        if (bytes<0) *status = 0;
        return 0;
    }
    *status = -4;
    if (black_skin_word(data+size) != GF_STANDARD_CalcCrc16(data, size)) return 0;
    *status = -5;

    /* RGB555 palettes. A blank background is never a replacement. */
    u32 start = size == BLACK_GEAR_BYTES ? 0x1fe0 : 0x6000;
    u16 colors = 0;
    for (u32 p=start; p<size && (size!=BLACK_GEAR_BYTES || p<0x2000); p+=2)
        colors |= black_skin_word(data+p);
    if (!colors || (colors & 0x8000)) return 0;
    *status = -6;
    if (size == BLACK_GEAR_BYTES) {
        /* 15 rows of 17 tiles placed at row 5 on a 32-tile stride.
         * Bits 10 and 11 are the horizontal and vertical flip bits. */
        for (u32 p=0x2000; p<size; p+=2) {
            u16 cell = black_skin_word(data+p);
            u16 tile = cell & 0x3ff;
            if ((cell >> 12)!=10 || tile/32<5 || tile/32>=20 || tile%32>=17) return 0;
        }
    }
    *status = 1;
    return 1;
}

/* ov029 consults the flag before requesting the temporary buffer and
 * compares the image's checksum immediately after the read. The field
 * called GsyncId in cgear_save.c holds that CRC16, not an account ID.
 * No getter result is written back. Do not retain an override across
 * another open, a slot change, or a call from other overlays. */
u8 __wrap_CGEAR_SAVE_GetGsyncState(const void *gear)
{
    black_gear_loaded = black_gear_pending = 0;
    black_skin_gear_status = -1;
    if (black_attached && bw_overlay_is_loaded(29) &&
        black_skin_read(black_gear_image, BLACK_GEAR_BYTES, ".cgb", &black_skin_gear_status)) {
        black_gear_pending = bw_slots_current();
        return 1;
    }
    return __real_CGEAR_SAVE_GetGsyncState(gear);
}

u32 __wrap_SAVE_CONTROL_LoadExtraSaveWithBuffer(void *save, u32 slot, u16 heap, void *work, u32 bytes)
{
    u32 result = __real_SAVE_CONTROL_LoadExtraSaveWithBuffer(save, slot, heap, work, bytes);
    if (slot==4 && heap==0x70 && bytes==0x3000 && work && black_gear_pending &&
        black_gear_pending==bw_slots_current() && bw_overlay_is_loaded(29)) {
        memcpy(work, black_gear_image, BLACK_GEAR_BYTES);
        black_skin_gear_status = 2;
        black_gear_loaded = black_gear_pending;
        black_gear_pending = 0;
        return 1;
    }
    return result;
}

u16 __wrap_CGEAR_SAVE_GetGsyncId(const void *gear)
{
    int slot = black_gear_loaded;
    black_gear_loaded = 0;
    if (slot && slot==bw_slots_current() && bw_overlay_is_loaded(29)) {
        black_skin_gear_status = 3;
        return black_skin_word(black_gear_image+BLACK_GEAR_BYTES);
    }
    return __real_CGEAR_SAVE_GetGsyncId(gear);
}

u32 __wrap_SAVE_CONTROL_LoadExtraSave(void *save, u32 slot, u8 heap)
{
    u32 result = __real_SAVE_CONTROL_LoadExtraSave(save, slot, heap);
    if (slot==7) black_skin_dex_status = -1;
    if (slot==7 && heap==0x7e && black_attached && bw_overlay_is_loaded(211) &&
        SAVE_CONTROL_GetExtraSaveRecord && ZUKAN_SKIN_SAVE_SetValidFlag &&
        black_skin_read(black_dex_image, BLACK_DEX_BYTES, ".pds", &black_skin_dex_status)) {
        void *record = SAVE_CONTROL_GetExtraSaveRecord(save, slot, 0);
        if (record) {
            memcpy(record, black_dex_image, BLACK_DEX_BYTES);
            ZUKAN_SKIN_SAVE_SetValidFlag(record, 1);
            black_skin_dex_status = 3;
            return 1;
        }
    }
    return result;
}

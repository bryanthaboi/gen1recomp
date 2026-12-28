/* A local game may invite a visitor to one save's Entree Forest. The
 * cartridge owns the forest pages, roaming objects and capture sequence.
 * See Aletheia ov123/gsync_state.c GSYNC_STATE_BuildMonEntry and
 * ov018/intrude_field.c INTRUDE_FIELD_CreateSymbolMon. */
extern void *GAME_DATA_GetSaveControl(void *) __attribute__((weak));
extern void *CGEAR_SAVE_GetBlockFromGameData(void *) __attribute__((weak));
extern u8 CGEAR_SAVE_GetObtained(const void *) __attribute__((weak));
extern void *DREAM_WORLD_SAVE_GetBlock(void *) __attribute__((weak));
extern u8 DREAM_WORLD_SAVE_GetActive(const void *) __attribute__((weak));
extern u8 DREAM_WORLD_SAVE_GetPending(const void *) __attribute__((weak));
extern u16 DREAM_WORLD_SAVE_GetEntryId(const void *, int) __attribute__((weak));
extern u8 DREAM_WORLD_SAVE_GetEntryValue(const void *, int) __attribute__((weak));
extern void DREAM_WORLD_SAVE_SetEntry(void *, int, u16, u8) __attribute__((weak));
extern u32 SYMBOL_SAVE_GetBlockSize(void) __attribute__((weak));
extern void *SYMBOL_SAVE_GetBlock(void *) __attribute__((weak));
extern u32 SYMBOL_SAVE_FindFreeSlot(const void *, int) __attribute__((weak));
extern void SYMBOL_SAVE_WriteRecord(void *, u16, u16, u8, u8, u8, u32) __attribute__((weak));
extern u8 ov010_SYMBOL_MAP_CopyEntryRange(void *, void *, u32, u32, int) __attribute__((weak));
extern void *TPOKE_DATA_Create(u16) __attribute__((weak));
extern void TPOKE_Delete(void *) __attribute__((weak));
extern u32 TPOKE_DATA_FindEntryIndex(const void *, u32, u32, u32) __attribute__((weak));
extern int TPOKE_DATA_IsRecordKindTwo(u32, void *, u32, u32, u16) __attribute__((weak));
extern u32 POKE_TOOL_GetPersonalParam(u16, u16, u32) __attribute__((weak));
extern u32 GFL_USE_GetRandom(u32) __attribute__((weak));

static int black_has_cgear(const void *gd)
{
    if (!gd || !GAME_DATA_GetSaveControl || !CGEAR_SAVE_GetBlockFromGameData ||
        !CGEAR_SAVE_GetObtained || !GAME_DATA_GetSaveControl((void *)gd)) return 0;
    const void *gear = CGEAR_SAVE_GetBlockFromGameData((void *)gd);
    return gear && CGEAR_SAVE_GetObtained(gear);
}

static int black_dream_allowed(int species)
{
    /* Local activity roster in Dream.lua. No arbitrary forms, moves,
     * event exclusives, or levels can be supplied by the controller. */
    static const u16 guests[] = {
        19, 29, 32, 43, 69, 102, 114, 133, 161, 179, 187, 234, 261, 263, 270, 273, 300, 399, 403, 417,
        16, 21, 41, 83, 84, 142, 163, 165, 177, 193, 198, 207, 225, 227, 276, 278, 333, 396, 425, 441,
        72, 79, 86, 90, 98, 116, 118, 120, 129, 131, 138, 140, 147, 170, 194, 211, 222, 223, 341, 418,
        52, 63, 92, 96, 122, 167, 200, 202, 209, 228, 238, 280, 302, 303, 315, 353, 355, 358, 434, 442,
        27, 37, 56, 66, 74, 77, 81, 104, 111, 218, 231, 236, 240, 246, 304, 307, 328, 331, 359, 449,
        50, 95, 100, 124, 215, 220, 299, 337, 338, 343, 345, 347, 361, 363, 374, 408, 410, 436, 443, 459,
        10, 13, 23, 25, 35, 39, 46, 48, 54, 58, 60, 108, 113, 115, 123, 127, 128, 175, 190, 216,
    };
    for (unsigned i = 0; i < sizeof guests / sizeof guests[0]; ++i)
        if (species == guests[i]) return 1;
    return 0;
}

/* A garden win offers a parcel of three berries. In the Dream request,
 * positive values denote visitors, negative values denote item numbers.
 * The Entralink's own script and ov021/pdw_postman.c check the player's
 * bag and deliver these items. Never replace an unclaimed parcel. */
static int black_dream_berries(void *block, u16 item)
{
    if (!DREAM_WORLD_SAVE_GetEntryId || !DREAM_WORLD_SAVE_GetEntryValue ||
        !DREAM_WORLD_SAVE_SetEntry) return -4;
    int free_slot = -1;
    for (int i = 0; i < 20; ++i) {
        u16 id = DREAM_WORLD_SAVE_GetEntryId(block, i);
        if (id == item) return -8;
        if (free_slot < 0 && !id && !DREAM_WORLD_SAVE_GetEntryValue(block, i))
            free_slot = i;
    }
    if (free_slot < 0) return -9;
    DREAM_WORLD_SAVE_SetEntry(block, free_slot, item, 3);
    return 0x10000 + item;
}

static int black_dream_visit(int species)
{
    int berry = species >= -212 && species <= -149;
    if (!berry && !black_dream_allowed(species)) return -1;
    void *sys = ui_game_system();
    void *gd = sys ? rdp_ds(sys, GAMESYS_GAMEDATA) : NULL;
    if (!black_has_cgear(gd)) return -2;
    char path[1024];
    void *save = GAME_DATA_GetSaveControl(gd);
    if (!save || !SAVE_CONTROL_WouldOverwriteSave || SAVE_CONTROL_WouldOverwriteSave(save) ||
        bw_slots_path(bw_slots_current(), path, sizeof path) || bw_save_image_loadable(path) != 1)
        return -3;
    if (!DREAM_WORLD_SAVE_GetBlock || !DREAM_WORLD_SAVE_GetActive || !DREAM_WORLD_SAVE_GetPending)
        return -4;
    void *sleep = DREAM_WORLD_SAVE_GetBlock(save);
    if (!sleep || DREAM_WORLD_SAVE_GetActive(sleep) || DREAM_WORLD_SAVE_GetPending(sleep))
        return -5;
    if (berry) return black_dream_berries(sleep, (u16)-species);

    if (!SYMBOL_SAVE_GetBlockSize || !SYMBOL_SAVE_GetBlock || !SYMBOL_SAVE_FindFreeSlot ||
        !SYMBOL_SAVE_WriteRecord || !ov010_SYMBOL_MAP_CopyEntryRange || !bw_overlay_is_loaded(10) ||
        !TPOKE_DATA_Create || !TPOKE_Delete || !TPOKE_DATA_FindEntryIndex ||
        !TPOKE_DATA_IsRecordKindTwo || !POKE_TOOL_GetPersonalParam || !GFL_USE_GetRandom)
        return -4;

    /* arm9/symbol_save.c holds 530 entries. The game writer would evict
     * the oldest entry in a full band. Preflight on a copy so a refused
     * invitation changes nothing in the current forest. */
    u32 snapshot[0x850 / sizeof(u32)], entries[530];
    void *forest = SYMBOL_SAVE_GetBlock(save);
    if (!forest || SYMBOL_SAVE_GetBlockSize() != sizeof snapshot) return -4;
    memcpy(snapshot, forest, sizeof snapshot);
    ov010_SYMBOL_MAP_CopyEntryRange(snapshot, entries, 530, 0, 530);
    for (unsigned i = 0; i < 530; ++i)
        if ((entries[i] & 0x7ffu) == (u32)species) return -6;

    /* Only base forms. Game Sync resolves single-gender species first.
     * Check the field sprite table before asking it for the forest band.
     * Use the same heap as SCRCMD_SYMBOL_CreateObjectPokemon. */
    u32 ratio = POKE_TOOL_GetPersonalParam((u16)species, 0, 20);
    u8 gender = ratio == 0 ? 0 : ratio == 254 ? 1 : ratio == 255 ? 2 : (u8)GFL_USE_GetRandom(2);
    void *list = TPOKE_DATA_Create(4);
    if (!list) return -4;
    int band = -1;
    if (TPOKE_DATA_FindEntryIndex(list, (u32)species, gender, 0) != 0xffffu)
        band = TPOKE_DATA_IsRecordKindTwo((u32)(uintptr_t)gd, list, (u32)species, gender, 0) ? 2 : 3;
    TPOKE_Delete(list);
    if (band < 0) return -1;
    if (SYMBOL_SAVE_FindFreeSlot(entries, band) == 0xffffu) return -7;
    SYMBOL_SAVE_WriteRecord(forest, (u16)species, 0, gender, 0, 0, (u32)band);
    return species;
}

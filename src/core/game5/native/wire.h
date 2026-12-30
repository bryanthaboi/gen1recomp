/* Included verbatim by LuaJIT, the Black core, and its local transport.
 * Only fixed-width values cross the process boundary. A request advances
 * one DS frame, even when the host elects to skip drawing that frame. */
enum {
    BLACK_PROTOCOL = 0x424B0009,
    BLACK_VIDEO = 1, BLACK_TOUCH = 2, BLACK_LID = 4,
    BLACK_NAV = 8, BLACK_INSPECT = 16, BLACK_QUIT = 32,
    BLACK_SAVE = 64, BLACK_LOAD = 128, BLACK_GIFT = 256,
    BLACK_HOLD_AUDIO = 512, BLACK_DETAILS = 1024,
    BLACK_IMPORT = 2048, BLACK_EXPORT = 4096, BLACK_PICK = 8192, BLACK_LOCAL = 16384,
    BLACK_DREAM = 32768, BLACK_MODS = 65536,
    /* Mod observations apply only to this reply. No native handles cross. */
    BLACK_MOD_PROFILE = 1, BLACK_MOD_NEW = 2, BLACK_MOD_CONTINUE = 4,
    BLACK_MOD_SAVING = 8, BLACK_MOD_SAVED = 16,
    BLACK_MOD_BATTLE = 32, BLACK_MOD_TURN = 64, BLACK_MOD_RESULT = 128,
    BLACK_IN_GAME = 1, BLACK_FIELD = 2, BLACK_FREE = 4, BLACK_MOVING = 8,
    BLACK_GRID = 16, BLACK_BATTLE = 32, BLACK_EVENT = 64,
    BLACK_TITLE_MENU = 128, BLACK_X_MENU = 256, BLACK_WRITING = 512,
    BLACK_EVOLUTION = 1024, BLACK_SPECIAL_MAP = 2048,
    BLACK_CART_MOVING = 4096, BLACK_CART_PARKED = 8192, BLACK_CANNON = 16384,
    BLACK_GOAL_BOARD = 32768, BLACK_GOAL_STEP = 65536,
    BLACK_CGEAR = 131072, BLACK_RECOMP_BUTTON = 262144,
    BLACK_FIELD_SHORTCUT = 1 << 19, BLACK_FIELD_MODE_MASK = 15 << 20,
    BLACK_FIELD_TEXT = 1 << 24, BLACK_FIELD_CHOICE = 1 << 25,
    BLACK_EVOLUTION_MENU = 1 << 26, BLACK_EVOLUTION_LIST = 1 << 27,
    BLACK_SUMMARY = 1 << 28, BLACK_GEAR_BOOT = 1 << 29,
    BLACK_MIC_ACTIVE = 1 << 30, BLACK_MIC_SAMPLES = 272,
    BLACK_SCREEN = 196608, BLACK_SAMPLES = 1024, BLACK_EXTRA = 65536, BLACK_RADIO = 32768
};
typedef struct BlackTransferMon {
    uint32_t pid, ot_id, experience;
    uint16_t species, moves[4], nickname[11], ot[8];
    uint8_t level, version, language, ball, ot_gender, ability;
    uint8_t ivs[6], evs[6], pp_ups[4], fateful, form, contest[6];
    uint32_t ribbons[3];
} BlackTransferMon;
typedef struct BlackInput {
    uint32_t protocol, flags, buttons;
    int32_t touch_x, touch_y, music, effects, zoom;
    int32_t target_x, target_z, target_h, target_kind, target_id;
    int32_t dream_species;
    uint8_t card[204];
    char save_path[1024];
    uint32_t donor_action, donor_count, donor_score;
    BlackTransferMon donor[6];
    /* A short mono frame for the local game only. Zero count is silence. */
    uint32_t mic_count;
    int16_t mic[BLACK_MIC_SAMPLES];
    uint32_t radio_size;
    uint8_t radio[BLACK_RADIO];
} BlackInput;
typedef struct BlackPartyMon {
    uint16_t species, item, level, hp, max_hp, is_egg;
    uint16_t attack, defense, speed, special_attack, special_defense;
    uint16_t moves[4], pp[4];
} BlackPartyMon;
typedef struct BlackFrame {
    uint32_t protocol, frame, flags, samples, video, extra;
    int32_t overlay, sub, root, zone, map, x, z, height, direction, mode;
    int32_t path_length, next_dir, next_kind, next_x, next_z, face;
    int32_t badges, party, money, bgm;
    int32_t save_status, gift_status, dream_status;
    int32_t battle_screen, battle_cursor, battle_rule, battle_wild;
    uint32_t message, battle_busy;
    int32_t slot, slot_count, transfer;
    int32_t title_cursor, title_y;
    /* A field choice and the title menu are mutually exclusive. Keeping
     * them together preserves the byte layout of the frame. */
    union {
        uint8_t title_rows[8];
        struct {
            uint8_t choice_x, choice_y, choice_w, choice_h; /* tiles */
            uint8_t choice_count, choice_rows, choice_scroll, choice_cursor;
        };
    };
    float camera[16];
    int32_t donor_mode, donor_status, donor_space, donor_saved;
    uint32_t radio_size, radio_state, radio_sent, radio_heard;
    uint32_t radio_parents, radio_children, radio_dropped;
    uint32_t mod_events, mod_trainer;
    uint16_t mod_opponent, mod_turn;
    uint8_t mod_wild, mod_format, mod_result, mod_weather;
    int32_t mod_party_count;
    int32_t mod_battle_count, mod_battle_chooser;
    struct BlackBattleMon {
        uint16_t slot, species, level, hp, max_hp;
        uint16_t moves[4], pp[4], max_pp[4];
    } mod_battle[6];
    BlackPartyMon mod_party[6];
} BlackFrame;
typedef struct BlackConnection BlackConnection;
uint32_t black_protocol(void);
BlackConnection *black_open(const char *core, const char *profile, const char *data,
                            const char *rom, const char *log, int resume);
int black_send(BlackConnection *connection, const BlackInput *input);
int black_receive(BlackConnection *connection, BlackFrame *output,
                  void *top, void *bottom, void *pcm, void *extra, int wait_ms);
void black_close(BlackConnection *connection);

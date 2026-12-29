/* Translate native event payloads into observations for the next controller
 * reply. A handler never blocks the cartridge or edits an Eidos payload.
 * These are edges (one start/end per battle, one start per turn), not the
 * event history. Only scalar data survives the native callback. */
#include "../../sdk/mod_event.h"

struct GameData;
struct MyStatus;
extern struct MyStatus *GAME_DATA_GetMyStatus(struct GameData *) __attribute__((weak));
extern u32 MYSTATUS_GetId(const struct MyStatus *) __attribute__((weak));

static struct {
    u32 events;
    u16 opponent, turn;
    u8 wild, format, result, weather;
} black_mod;

static int black_mod_event(void *state, BwEvent *event)
{
    const BwEventPayload *payload = (const BwEventPayload *)event;
    (void)state;
    if (!(black_input.flags & BLACK_MODS)) return BW_EVENT_CONTINUE;
    switch (event->kind) {
    case BW_EVENT_GAME_NEW:
        black_mod.events |= BLACK_MOD_NEW;
        break;
    case BW_EVENT_SAVE_LOAD:
        black_mod.events |= BLACK_MOD_CONTINUE;
        break;
    case BW_EVENT_SAVE_BEGIN:
        black_mod.events |= BLACK_MOD_SAVING;
        break;
    case BW_EVENT_SAVE_DONE:
        /* SAVE_DONE also fires while the write is still in progress. */
        if (payload->save_done.ok) black_mod.events |= BLACK_MOD_SAVED;
        break;
    case BW_EVENT_BATTLE_START:
        black_mod.events |= BLACK_MOD_BATTLE;
        black_mod.wild = payload->battle_start.wild;
        black_mod.format = payload->battle_start.format;
        black_mod.opponent = payload->battle_start.trainer_id[0];
        break;
    case BW_EVENT_BATTLE_TURN:
        black_mod.events |= BLACK_MOD_TURN;
        black_mod.turn = payload->battle_turn.turn;
        black_mod.weather = payload->battle_turn.weather;
        break;
    case BW_EVENT_BATTLE_END:
        black_mod.events |= BLACK_MOD_RESULT;
        black_mod.result = payload->battle_end.outcome;
        black_mod.turn = payload->battle_end.turns;
        break;
    }
    return BW_EVENT_CONTINUE;
}

void black_mod_bind(void)
{
    static const u32 kinds[] = {
        BW_EVENT_GAME_NEW, BW_EVENT_SAVE_LOAD, BW_EVENT_SAVE_BEGIN, BW_EVENT_SAVE_DONE,
        BW_EVENT_BATTLE_START, BW_EVENT_BATTLE_TURN, BW_EVENT_BATTLE_END
    };
    memset(&black_mod, 0, sizeof black_mod);
    for (unsigned i = 0; i < sizeof kinds / sizeof kinds[0]; ++i) {
        if (bw_mod_event_register(kinds[i], black_mod_event) != 0)
            fprintf(stderr, "Black: unavailable mod event %u\n", (unsigned)kinds[i]);
    }
}

/* The same slot can hold a different adventure after New Game or import.
 * Use the full trainer ID, including the upper half, to separate them.
 * A zero ID can be valid, so presence is a separate bit. */
static void black_mod_profile(const void *gd, BlackFrame *f)
{
    if (!gd || !GAME_DATA_GetMyStatus || !MYSTATUS_GetId) return;
    const struct MyStatus *player = GAME_DATA_GetMyStatus((struct GameData *)gd);
    if (!player) return;
    f->mod_events |= BLACK_MOD_PROFILE;
    f->mod_trainer = MYSTATUS_GetId(player);
}

static void black_mod_observe(BlackFrame *f)
{
    if (!black_mod.events) return;
    f->mod_events |= black_mod.events;
    f->mod_opponent = black_mod.opponent;
    f->mod_wild = black_mod.wild;
    f->mod_format = black_mod.format;
    f->mod_turn = black_mod.turn;
    f->mod_weather = black_mod.weather;
    f->mod_result = black_mod.result;
    memset(&black_mod, 0, sizeof black_mod);
}

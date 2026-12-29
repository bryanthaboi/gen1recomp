/* Included twice, once in the controller and once in overlay 107. Only
 * a decoded batch crosses this boundary. There is no save path, arbitrary
 * command, item request or raw box payload on the donor interface. */
#ifdef BLACK_TRANSFER_FRAME
static struct {
    int mode, status, space, saved, phase, sub, child, recruit, parent, cursor;
} black_donor;

const BlackInput *black_donor_input(void);
void black_donor_report(int, int, int, int, int, int, int, int, int, int);
int black_donor_writable(void *);
int black_donor_flush(void);

const BlackInput *black_donor_input(void)
{
    if (!black_attached || black_saving || black_local ||
        (black_input.flags & (BLACK_LOCAL | BLACK_SAVE | BLACK_LOAD | BLACK_IMPORT |
                              BLACK_EXPORT | BLACK_TOUCH | BLACK_QUIT)) ||
        black_input.buttons || black_input.donor_action != 1) return NULL;
    return &black_input;
}

int black_donor_writable(void *save)
{
    char path[1024];
    return save && SAVE_CONTROL_WouldOverwriteSave && !SAVE_CONTROL_WouldOverwriteSave(save)
        && !bw_slots_path(bw_slots_current(), path, sizeof path) && bw_save_image_loadable(path) == 1;
}

int black_donor_flush(void)
{
    return bw_arm7_backup_flush() == 0;
}

void black_donor_report(int mode, int status, int space, int saved,
                        int phase, int sub, int child, int recruit, int parent, int cursor)
{
    black_donor.mode = mode;
    black_donor.status = status;
    black_donor.space = space;
    black_donor.saved = saved;
    black_donor.phase = phase;
    black_donor.sub = sub;
    black_donor.child = child;
    black_donor.recruit = recruit;
    black_donor.parent = parent;
    black_donor.cursor = cursor;
}

static void black_donor_frame(BlackFrame *f)
{
    if (!bw_overlay_is_loaded(107)) {
        memset(&black_donor, 0, sizeof black_donor);
        return;
    }
    f->donor_mode = black_donor.mode;
    f->donor_status = black_donor.status;
    f->donor_space = black_donor.space;
    f->donor_saved = black_donor.saved;
    /* MB_UTIL_MSG_OpenYesNoMenu creates a BmpMenu on the top LCD in
     * the Relocator only. The Lab has its own touch task on the bottom. */
    if (f->root == 107 && black_donor.mode == 2 && (unsigned)black_donor.cursor < 2) {
        f->flags |= BLACK_FIELD_CHOICE;
        f->choice_x = 24;
        f->choice_y = 13;
        f->choice_w = 7;
        f->choice_h = 4;
        f->choice_count = f->choice_rows = 2;
        f->choice_scroll = 0;
        f->choice_cursor = (u8)black_donor.cursor;
    }
    if (black_input.flags & BLACK_DETAILS)
        black_line("donor %d %d %d %d %d\n", black_donor.phase, black_donor.sub,
                   black_donor.child, black_donor.recruit, black_donor.parent);
}

#else
#include <stdint.h>
#include "wire.h"

extern const BlackInput *black_donor_input(void);
extern void black_donor_report(int, int, int, int, int, int, int, int, int, int);
extern int black_donor_cursor(const void *);
extern int black_donor_writable(void *);
extern int black_donor_flush(void);
struct Party;
extern u32 POKEPARTY_GetCount(const struct Party *);
extern struct PokemonParam *POKEPARTY_GetMember(struct Party *, u32);

/* A donor is local only for the lifetime of this parent process. The
 * structure never holds a game pointer across a frame or overlay unload. */
static struct BlackLocalDonor {
    unsigned active, count, score, delivered, saved;
    int status, space;
    BlackTransferMon mons[6];
} donor;

static void black_donor_init(void)
{
    donor = (struct BlackLocalDonor){.space = -1};
}

static int black_donor_name(const u16 *s, unsigned limit)
{
    for (unsigned i = 0; i < limit; ++i) {
        if (!s[i]) return 1;
        if (s[i] < 0x20 || (s[i] >= 0x7f && s[i] < 0xa0) ||
            (s[i] >= 0xd800 && s[i] <= 0xf8ff) || s[i] >= 0xfff0) return 0;
    }
    return 0;
}

static unsigned black_donor_ability(const BlackTransferMon *m)
{
    unsigned second = POKE_TOOL_GetPersonalParam(m->species, m->form, 0x1b);
    if ((m->pid & 1) && second) return second;
    return POKE_TOOL_GetPersonalParam(m->species, m->form, 0x1a);
}

static int black_donor_check(const BlackTransferMon *m, int relocator)
{
    if (!m->species || m->species > 493 || !m->level || m->level > 100 ||
        m->language != 2 || m->ball < 1 || m->ball > 24 || m->ot_gender > 1 ||
        (m->version != 7 && m->version != 8 && m->version != 10 &&
         m->version != 11 && m->version != 12) ||
        !m->ot[0] || !black_donor_name(m->ot, 8) || !black_donor_name(m->nickname, 11) ||
        m->fateful > 1 || (m->ribbons[0] >> 28) || (m->ribbons[2] >> 20)) return 0;
    /* Special Pikachu, battle-only forms and item-dependent forms cannot
     * cross from the donor boxes. Items are never accepted from the host. */
    if (m->form && (m->form >= POKE_TOOL_GetPersonalParam(m->species, 0, 32) ||
        (m->species != 201 && m->species != 386 && m->species != 412 &&
         m->species != 413 && m->species != 422 && m->species != 423))) return 0;
    unsigned total = 0;
    for (int i = 0; i < 6; ++i) {
        if (m->ivs[i] > 31) return 0;
        total += m->evs[i];
    }
    if (total > 510 || !m->moves[0]) return 0;
    for (int i = 0; i < 4; ++i) {
        unsigned move = m->moves[i];
        if (move > 467 || m->pp_ups[i] > 3 || (!move && m->pp_ups[i])) return 0;
        if (!move) continue;
        for (int j = 0; j < i; ++j)
            if (!m->moves[j] || move == m->moves[j]) return 0;
        if (move == 15 || move == 19 || move == 57 || move == 70 ||
            move == 127 || move == 249 || move == 431 ||
            move == ((m->version == 7 || m->version == 8) ? 250 : 432)) return 0;
    }
    if (m->experience) {
        unsigned min = POKE_TOOL_GetExpForLevel(m->species, m->form, m->level);
        if (m->experience < min || (m->level == 100 ? m->experience != min :
            m->experience >= POKE_TOOL_GetExpForLevel(m->species, m->form, m->level + 1))) return 0;
    }
    if (m->ability && m->ability != black_donor_ability(m)) return 0;
    if (relocator) {
        int shiny = POKE_TOOL_IsShinyOtIdPersonality(m->ot_id, m->pid);
        if (!m->fateful || !((m->species == 251 && !shiny) ||
            (m->species >= 243 && m->species <= 245 && shiny))) return 0;
    }
    return 1;
}

static int black_donor_space(MbCommSysWork *p)
{
    return BOX_SAVEDATA_CountFreeSlots((void *)GAME_DATA_GetBoxManager(p->arg->gameData));
}

static int black_donor_matches(const BlackInput *in, struct BoxPokemon *mon)
{
    if (!POKE_TOOL_GetBoxValue(mon, POKE_TOOL_PARAM_SPECIES_EXISTS, 0)) return 0;
    u32 pid = POKE_TOOL_GetBoxValue(mon, POKE_TOOL_PARAM_PERSONALITY, 0);
    for (unsigned i = 0; i < in->donor_count; ++i)
        if (pid == in->donor[i].pid &&
            POKE_TOOL_GetBoxValue(mon, POKE_TOOL_PARAM_OT_ID, 0) == in->donor[i].ot_id) return 1;
    return 0;
}

/* A read-only donor may be selected again. Check the actual party and
 * all 24 PC boxes on submission, even if a transferred Pokémon evolved. */
static int black_donor_present(MbCommSysWork *p, const BlackInput *in)
{
    struct Party *party = GAME_DATA_GetMyParty(p->arg->gameData);
    void *pc = GAME_DATA_GetBoxManager(p->arg->gameData);
    unsigned n = POKEPARTY_GetCount(party);
    for (unsigned i = 0; i < n; ++i)
        if (black_donor_matches(in, POKE_TOOL_CastToBoxParam(POKEPARTY_GetMember(party, i)))) return 1;
    for (unsigned b = 0; b < 24; ++b)
        for (unsigned slot = 0; slot < 30; ++slot)
            if (black_donor_matches(in, BOX_SAVEDATA_GetPokemon(pc, b, slot))) return 1;
    return 0;
}

static int black_donor_offer(MbCommSysWork *p)
{
    const BlackInput *in = black_donor_input();
    if (!in || gMbParentSys.connectedMask || !gMbParentSys.registered || donor.active) return 0;
    int space = black_donor_space(p);
    int err = 0;
    if (in->donor_count > 6 || in->donor_score > 65535 ||
        (p->standalone && in->donor_score)) err = -1;
    else if (!p->standalone && (unsigned)space < in->donor_count) err = -2;
    else if (GAME_DATA_IsSaving(p->arg->gameData) ||
             !black_donor_writable(GAME_DATA_GetSaveControl(p->arg->gameData))) err = -3;
    for (unsigned i = 0; !err && i < in->donor_count; ++i) {
        const BlackTransferMon *m = &in->donor[i];
        if (!black_donor_check(m, p->standalone)) err = -4;
        for (unsigned j = 0; j < i; ++j)
            if (m->pid == in->donor[j].pid && m->ot_id == in->donor[j].ot_id) err = -5;
    }
    if (!err && in->donor_count && black_donor_present(p, in)) err = -5;
    if (err) {
        black_donor_report(1 + p->standalone, err, space, 0, p->phase, p->subPhase,
                            p->childPhase, p->recruitPhase, gMbParentSys.state, -1);
        return 0;
    }
    donor.count = in->donor_count;
    donor.score = in->donor_score;
    donor.space = space;
    for (unsigned i = 0; i < donor.count; ++i) donor.mons[i] = in->donor[i];
    donor.active = 1;
    donor.status = 2;
    black_donor_report(1 + p->standalone, 2, space, 0, p->phase, p->subPhase,
                       p->childPhase, p->recruitPhase, gMbParentSys.state, -1);
    return 1;
}

static void black_donor_box(struct BoxPokemon *box, const BlackTransferMon *m, int relocator)
{
    u16 name[11];
    POKE_TOOL_SetupBoxParamEx(box, m->species, m->level, m->ot_id, 0, m->pid);
    if (m->form) POKE_TOOL_ChangeBoxForm(box, m->form);
    if (m->experience) POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_EXP, m->experience);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_NATURE, m->pid % 25);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_ABILITY, black_donor_ability(m));
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_LANGUAGE, m->language);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_BALL, m->ball);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_OT_GENDER, m->ot_gender);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_ORIGIN_GAME, m->version);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_FATEFUL_ENCOUNTER, m->fateful);
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_MET_LOCATION,
                          relocator ? (m->species == 251 ? 0x753a : 0x753c) : 0x7531);
    for (int i = 0; i < 8; ++i) name[i] = m->ot[i] ? m->ot[i] : 0xffff;
    POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_OT_NAME, (uptr)name);
    if (m->nickname[0]) {
        for (int i = 0; i < 11; ++i) name[i] = m->nickname[i] ? m->nickname[i] : 0xffff;
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_NICKNAME, (uptr)name);
    }
    for (int i = 0; i < 6; ++i) {
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_IV_HP + i, m->ivs[i]);
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_EV_HP + i, m->evs[i]);
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_CONTEST_COOL + i, m->contest[i]);
    }
    for (int i = 0; i < 4; ++i) {
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_MOVE1 + i, m->moves[i]);
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_PP_UP1 + i, m->pp_ups[i]);
        POKE_TOOL_SetBoxValue(box, POKE_TOOL_PARAM_PP1 + i, 0);
    }
    POKE_TOOL_RecoverBoxAllPP(box);
    static const unsigned first[] = {POKE_TOOL_PARAM_RIBBON_SINNOH_FIRST,
        POKE_TOOL_PARAM_RIBBON_HOENN_FIRST, POKE_TOOL_PARAM_RIBBON_CONTEST_FIRST};
    for (int r = 0; r < 3; ++r)
        for (unsigned bits = m->ribbons[r], n = 0; bits; bits >>= 1, ++n)
            if (bits & 1) POKE_TOOL_SetBoxValue(box, first[r] + n, 1);
}

static void black_donor_message(MbNetState *net, u8 kind, u32 value)
{
    MbCommMsg msg = {value, kind};
    MB_COMM_SYS_OnMessage(1, sizeof msg, &msg, net);
}

/* A local peer can only supply the one batch the player just approved.
 * The original Lab/Relocator owns display, prompts, storage and all game
 * saves. An empty offer has no associated item or save acknowledgment. */
static void black_donor_start(MbCommSysWork *p)
{
    MB_COMM_SYS_ClearRoundFlags(p->net);
    MB_COMM_SYS_ClearMonBuffer(p->net);
    if (p->standalone) {
        black_donor_message(p->net, 19, donor.count);
        if (!donor.count) black_donor_message(p->net, 21, 0);
        p->phase = 32;
    } else {
        black_donor_message(p->net, 10, 2);
        p->phase = 12;
    }
}

static int black_donor_deliver(MbCommSysWork *p)
{
    if (donor.delivered || !donor.count || black_donor_space(p) < (int)donor.count) return 0;
    MbMonList *batch = MB_COMM_SYS_GetMonBuffer(0, p->net);
    for (unsigned i = 0; i < donor.count; ++i) {
        struct BoxPokemon *box = MB_COMM_SYS_GetMon(p->net, i);
        const BlackTransferMon *m = &donor.mons[i];
        black_donor_box(box, m, p->standalone);
        if (POKE_TOOL_GetBoxValue(box, POKE_TOOL_PARAM_SPECIES, 0) != m->species ||
            POKE_TOOL_CalcBoxLevel(box) != m->level ||
            (p->standalone && !SAVE_EVENT_CheckStage((struct SaveData *)box,
                                                       m->species == 251 ? 0 : 2))) return 0;
    }
    batch->count = (u8)donor.count;
    batch->maxSeen = (u16)donor.score;
    MB_COMM_SYS_OnMonsReceived(1, 0, 0, p->net);
    donor.delivered = 1;
    return 1;
}

static int black_donor_send(MbNetState *net, u8 kind, u32 value)
{
    if (!donor.active) return MB_COMM_SYS_SendMessage(net, kind, value);
    switch (kind) {
    case 0:
        black_donor_message(net, 0, 0);
        black_donor_message(net, 10, 6);
        black_donor_message(net, 20, 0);
        black_donor_message(net, 21, 0);
        break;
    case 1:
    case 2:
    case 3:
    case 4:
        /* A read-only donor has nothing to write. Honor both delays
         * while the game commits its destination save in two stages. */
        black_donor_message(net, kind, value);
        break;
    case 5:
        black_donor_message(net, 10, 9);
        break;
    case 15:
        if (value) {
            donor.status = 4;
            black_donor_message(net, 21, 0);
        }
        break;
    case 17:
        black_donor_message(net, 10, 6);
        break;
    case 18:
        if (!donor.delivered) donor.status = 4;
        break;
    default: return 0;
    }
    return 1;
}

static int black_donor_registered(MbCommSysWork *p)
{
    struct ZukanSave *dex = ZUKAN_SAVE_GetFromGameData(p->arg->gameData);
    if (!dex || !donor.delivered || black_donor_space(p) != donor.space - (int)donor.count)
        return 0;
    for (unsigned i = 0; i < donor.count; ++i)
        if (!ZUKAN_SAVE_IsCaught(dex, donor.mons[i].species)) return 0;
    return 1;
}

static int black_donor_save(MbCommSysWork *p)
{
    int result = GAME_DATA_SaveMain(p->arg->gameData);
    if (!donor.active) return result;
    if (result == 2 && black_donor_flush() && black_donor_registered(p)) {
        donor.saved = donor.count;
        donor.status = 3;
    } else if (result == 3 || result == 2) {
        donor.status = -7;
        p->errorScreenRequested = 1;
    }
    return result;
}

static void black_donor_tick(MbCommSysWork *p)
{
    int waiting = p->phase == 8 && p->subPhase == 3 && !p->recruitPhase &&
        gMbParentSys.state == MB_PARENT_STATE_RECRUITING && !gMbParentSys.connectedMask &&
        gMbParentSys.registered;
    if (donor.active && p->phase == 32 && p->childPhase == 14 && !donor.delivered) {
        if (!black_donor_deliver(p)) {
            donor.status = -6;
            p->errorScreenRequested = 1;
        }
    }
    if (donor.active && p->phase >= 15 && p->phase <= 17 &&
        MB_UTIL_MSG_IsStreamIdle(p->msg)) {
        if (p->phase == 15) black_donor_message(p->net, 10, 3);
        else if (p->phase == 16) black_donor_message(p->net, 10, 4);
        else if (!donor.count) {
            donor.status = 4;
            black_donor_message(p->net, 10, 8);
        } else if (black_donor_deliver(p)) black_donor_message(p->net, 10, 5);
        else {
            donor.status = -6;
            p->errorScreenRequested = 1;
        }
    }
    if (donor.active && p->phase == 21 && donor.delivered) {
        if (p->subPhase == 9) black_donor_message(p->net, 11, 0);
        if (p->subPhase == 13) black_donor_message(p->net, 12, 0);
        if (p->subPhase == 17 && donor.saved) black_donor_message(p->net, 14, 0);
    }
    /* A full scan visits all 720 records. The box UI cannot change them
     * while recruiting. Recheck on offer and immediately before delivery. */
    if (waiting && donor.space < 0) donor.space = black_donor_space(p);
    black_donor_report(1 + p->standalone, donor.active ? donor.status : waiting,
        waiting ? donor.space : 0, donor.saved, p->phase,
        p->phase == 8 || p->phase == 21 ? p->subPhase : 0,
        p->childPhase, p->phase == 8 ? p->recruitPhase : 0, gMbParentSys.state,
        p->standalone ? black_donor_cursor(p->msg) : -1);
}
#endif

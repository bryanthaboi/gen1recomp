/* Included in engine/boot/frame.c. The same calls that feed the game's
 * hardware in a window now take their clock and input from the Lua host. */
#include <stdarg.h>
#include "wire.h"
#include "../g2d/scanline.h"
#include "../../sdk/wasm_host.h"
#include "../../sdk/arm7/arm7.h"
#include "../../sdk/arm7/wm.h"
#include "../../sdk/link.h"
#include "../../sdk/firmware.h"
#include "../../sdk/mod_state.h"
#include "../../sdk/mod_context.h"
#include "../../sdk/overlay.h"
#include "../../sdk/save_slots.h"
#include "../../sdk/save_tidy.h"
#include "../ui/game_state.h"
#include "../ui/game_mem.h"
#include "../ui/battle/battle.h"
#include "../ui/field/field.h"
#include "../ui/title/title.h"
#include "../access/nav_path.h"
#include "../access/world_map.h"

BW_WASM_IMPORT(black_read) int black_host_read(void *, unsigned);
BW_WASM_IMPORT(black_frame) int black_host_frame(const void *, unsigned, const void *,
                                                const void *, const void *, const void *);
extern void *ov021_FIELDMAP_GetCamera(void *field) __attribute__((weak));
extern void black_mic_step(const int16_t *, uint32_t);
extern int black_mic_active(void);
extern void ov068_OPTION_MENU_StateMain(void *, u32 *, void *) __attribute__((weak));
extern void ov029_C_GEAR_StepOpen(void *) __attribute__((weak));
extern void ov029_C_GEAR_StepIntroEnd(void *) __attribute__((weak));
extern void BMP_MENULIST_GetPos(void *, u16 *, u16 *) __attribute__((weak));
extern const void *party_evo_scene(void);
extern const void *party_app_work(int, const void **, const void **);
extern void *ov021_FIELD_CAMERA_GetG3dCamera(void *camera) __attribute__((weak));
extern u16 GFL_USE_GetCurrentBgmId(void) __attribute__((weak));
extern void *SAVE_CONTROL_Get(void) __attribute__((weak));
extern int SAVE_CONTROL_WouldOverwriteSave(void *save) __attribute__((weak));
extern int GAME_DATA_SaveStart(void *data) __attribute__((weak));
extern int GAME_DATA_SaveMain(void *data) __attribute__((weak));
extern u8 GAME_DATA_IsSaving(const void *data) __attribute__((weak));
extern u32 ZONEDATA_IsNormalFieldZone(u32 zone) __attribute__((weak));
extern u32 ZONEDATA_IsNoGameEventZone(u32 zone) __attribute__((weak));
extern void *bw_dsref_gSndSeqPlayers __attribute__((weak));
extern u8 _GflUse[] __attribute__((weak));
extern void GFL_USE_RunHBlankTasks(void) __attribute__((weak));

int black_attached;
static BlackInput black_input;
static BlackFrame black_frame;
static u8 black_pixels[2][BLACK_SCREEN];
static s16 black_pcm[2 * BLACK_SAMPLES];
static char black_info[BLACK_EXTRA];
static void *black_saving;
static int black_channel_music[16];
static char black_prompt[1024];
static u32 black_messages;

#include "mod_events.inc"

/* One local DS radio per profile. Its packets ride on the same private
 * controller socket as the LCDs. No host name, port, relay or external
 * traffic is involved. Both consoles advance at the same frame rate. */
static u8 black_air_out[BLACK_RADIO];
static u32 black_air_start, black_air_bytes, black_air_dropped;
static int black_local;

static int black_packet(const u8 *bytes, u32 size, u8 tag)
{
    if (!black_local) return 0;
    if (!size || size > BW_WM_AIR_MAX || black_air_bytes + size + 2 > BLACK_RADIO) {
        ++black_air_dropped;
        return -1;
    }
    black_air_out[black_air_bytes++] = (u8)size;
    black_air_out[black_air_bytes++] = (u8)(size >> 8) | tag;
    memcpy(black_air_out + black_air_bytes, bytes, size);
    black_air_bytes += size;
    return 0;
}

static int black_air_send(void *user, const u8 *bytes, u32 size)
{
    (void)user;
    return black_packet(bytes, size, 0);
}

/* The tag belongs to this transport, outside the game's packet.
 * A cartridge poll reads one complete packet. A short FIFO covers
 * bursts between polls. All handshakes, retries, packet checks, roles
 * and data transfers remain in ov015. */
enum { BLACK_IR_TAG = 0x80, BLACK_IR_MAX = 181, BLACK_IR_QUEUE = 8 };
static struct { u8 bytes[BLACK_IR_MAX], size; } black_ir[BLACK_IR_QUEUE];
static unsigned black_ir_read, black_ir_count, black_ir_sent, black_ir_received;
static int black_ir_powered;

int __real_ov015_IRCi_Read(u8 *data);
void __real_ov015_IRCi_Write(u8 *data, u8 size);
int __wrap_ov015_IRCi_Read(u8 *data);
void __wrap_ov015_IRCi_Write(u8 *data, u8 size);
void __real_ov015_IRCi_Init(void);
void __real_ov015_IRCi_End(void);
void __wrap_ov015_IRCi_Init(void);
void __wrap_ov015_IRCi_End(void);

/* Overlay 15 is resident even on the idle C-Gear screen. An unpowered
 * receiver must not accumulate the other player's discovery pulses
 * before its activity starts. Leave the game's bus lock untouched. */
void __wrap_ov015_IRCi_Init(void)
{
    __real_ov015_IRCi_Init();
    black_ir_powered = 1;
    black_ir_count = 0;
}

void __wrap_ov015_IRCi_End(void)
{
    black_ir_powered = 0;
    black_ir_count = 0;
    __real_ov015_IRCi_End();
}

int __wrap_ov015_IRCi_Read(u8 *data)
{
    if (!black_attached) return __real_ov015_IRCi_Read(data);
    if (!black_ir_count) { data[0] = 0; return 0; }
    unsigned slot = black_ir_read;
    black_ir_read = (slot + 1) % BLACK_IR_QUEUE;
    --black_ir_count;
    ++black_ir_received;
    /* The card interface in ov015/irc_internal.c returns the bytes
     * with the infrared line coding removed, including one-byte pulses. */
    u8 n = black_ir[slot].size;
    for (unsigned i = 0; i < n; ++i) data[i] = black_ir[slot].bytes[i] ^ 0xaa;
    return n;
}

void __wrap_ov015_IRCi_Write(u8 *data, u8 size)
{
    if (!black_attached) { __real_ov015_IRCi_Write(data, size); return; }
    if (black_local && size && size <= BLACK_IR_MAX && !black_packet(data, size, BLACK_IR_TAG))
        ++black_ir_sent;
}

/* Separate infrared from radio even when the WM device is powered off.
 * Remove IR records in place so the radio still sees a normal packet list. */
static void black_split_links(void)
{
    u32 start = 0, out = 0, available = black_input.radio_size;
    if (available > BLACK_RADIO) available = 0;
    if (!bw_overlay_is_loaded(15)) black_ir_powered = 0;
    int infrared = black_ir_powered;
    if (!infrared) black_ir_count = 0;
    while (start + 2 <= available) {
        u8 *src = black_input.radio + start;
        u32 n = src[0] | ((u32)(src[1] & 127) << 8);
        if (!n || n > BW_WM_AIR_MAX || start + n + 2 > available) break;
        if (src[1] & BLACK_IR_TAG) {
            if (infrared && n <= BLACK_IR_MAX && black_ir_count < BLACK_IR_QUEUE) {
                unsigned i = (black_ir_read + black_ir_count++) % BLACK_IR_QUEUE;
                black_ir[i].size = (u8)n;
                memcpy(black_ir[i].bytes, src + 2, n);
            } else if (infrared) ++black_air_dropped;
        } else {
            if (out != start) memmove(black_input.radio + out, src, n + 2);
            out += n + 2;
        }
        start += n + 2;
    }
    if (start != available) ++black_air_dropped;
    black_input.radio_size = out;
}

static int black_air_recv(void *user, u8 *bytes, u32 capacity, u32 *size)
{
    (void)user;
    u32 available = black_input.radio_size;
    if (available > BLACK_RADIO || black_air_start + 2 > available) return 0;
    const u8 *p = black_input.radio + black_air_start;
    u32 n = (u32)p[0] | ((u32)p[1] << 8);
    if (!n || n > BW_WM_AIR_MAX || n > capacity || black_air_start + n + 2 > available) {
        black_air_start = available;
        ++black_air_dropped;
        return 0;
    }
    memcpy(bytes, p + 2, n);
    *size = n;
    black_air_start += n + 2;
    return 1;
}

static void black_radio_begin(void)
{
    static const BwWmAir local = {NULL, black_air_send, black_air_recv, NULL};
    int enabled = !!(black_input.flags & BLACK_LOCAL);
    black_air_start = 0;
    /* An isolated DS still has a radio. Let the player power on the
     * C-Gear, warp to Entralink and play solo. Only an explicit local
     * pairing can exchange any packets. Retain the same MAC throughout. */
    if (!bw_arm7_wm_has_air()) {
        u8 mac[6];
        bw_link_mac(mac);
        memcpy(bw_ds_ptr(BW_FW_MAC_ADDR), mac, sizeof mac);
        bw_arm7_wm_set_air(&local);
    }
    if (enabled != black_local) {
        black_air_bytes = black_air_dropped = black_ir_count = 0;
        black_ir_read = black_ir_sent = black_ir_received = 0;
    }
    black_local = enabled;
    if (enabled) black_split_links();
    else black_input.radio_size = 0;
}

static void black_radio_end(BlackFrame *f)
{
    if (!black_local) return;
    BwWmInfo info = {0};
    bw_arm7_wm_info(&info);
    f->radio_state = info.state;
    f->radio_sent = info.sent;
    f->radio_heard = info.heard;
    f->radio_parents = info.parents_heard;
    f->radio_children = info.child_bitmap;
    /* A long optional inspector listing must never crowd out the radio. */
    if (f->extra > BLACK_EXTRA - black_air_bytes) f->extra = BLACK_EXTRA - black_air_bytes;
    memcpy(black_info + f->extra, black_air_out, black_air_bytes);
    f->extra += black_air_bytes;
    f->radio_size = black_air_bytes;
    f->radio_dropped = black_air_dropped;
    black_air_bytes = 0;
}

/* Preserve only the last printed prompt, in memory. It is returned only
 * when explicitly requested by a test, never written into a save or log. */
void black_dialogue(const void *str)
{
    if (!black_attached || !str || !bw_ds_game_ptr(str)) return;
    int n = rd16(str, 2);
    if (!n || n > 1024 || !bw_ds_game_ptr((const u8 *)str + 8 + n * 2)) return;
    ui_utf8((const u16 *)((const u8 *)str + 8), n, black_prompt, sizeof black_prompt, 0);
    ++black_messages;
}

/* Latch ownership at note-on. Releasing a note severs its link to
 * the track while the note's tail is still audible. Non-sequence
 * sound (including PCM Pokémon cries) is an effect. */
void black_note(int channel, int player)
{
    if (!black_attached || (unsigned)channel >= 16) return;
    black_channel_music[channel] = 0;
    if ((unsigned)player >= 16) return;
    /* IRBO gSndSeqPlayers, arm9/nns_snd_types.h, SndSeqPlayer.seqNo */
    const void *pool = &bw_dsref_gSndSeqPlayers ? bw_dsref_gSndSeqPlayers : NULL;
    if (pool) {
        u32 seq = rd16(pool, 0x44u * (u32)player + 0x38u);
        black_channel_music[channel] = seq >= 1000 && seq < 1350;
    }
}

int black_gain(int channel)
{
    if (!black_attached) return 7;
    int value = black_channel_music[channel] ? black_input.music : black_input.effects;
    return value < 0 ? 0 : value > 7 ? 7 : value;
}

static void black_begin(void)
{
    BwInputState pad = {0};
    if (!black_host_read(&black_input, sizeof black_input)
        || black_input.protocol != BLACK_PROTOCOL || (black_input.flags & BLACK_QUIT)) {
        boot_finish(0, "controller disconnected");
        return;
    }
    black_radio_begin();
    black_mic_step(black_input.mic, black_input.mic_count);
    int locked = black_saving != NULL || (black_input.flags &
        (BLACK_SAVE | BLACK_LOAD | BLACK_GIFT | BLACK_IMPORT | BLACK_EXPORT | BLACK_DREAM));
    pad.buttons = locked ? 0 : black_input.buttons & BW_KEY_GAME;
    pad.touch = !locked && !!(black_input.flags & BLACK_TOUCH);
    pad.touch_x = black_input.touch_x;
    pad.touch_y = black_input.touch_y;
    /* IRBO ov173 draws Teach and Quit as nine-tile windows at columns
     * 13 and 22. Its cursor table starts the two hits at x128 and x192,
     * so a tap on the left of Quit otherwise chooses Teach. Translate only
     * the two mismatched strips, and only while both windows are visible.
     * The closed menu has a different back button in the same row. */
    if (pad.touch && black_frame.overlay == 173 && black_frame.sub == 1
        && pad.touch_y >= 168 && pad.touch_y < 192 && pad.touch_x >= 104 && pad.touch_x < 192) {
        const void *work = ui_game_app(173);
        if (work && rd32(work, 0x220) && rd32(work, 0x224)) {
            if (pad.touch_x < 128) pad.touch_x = 144;
            else if (pad.touch_x >= 176) pad.touch_x = 208;
        }
    }
    pad.lid_closed = !!(black_input.flags & BLACK_LID);
    bw_input_set_host(&pad);
}

/* OS_ResetSystem has already stopped the game thread. Restarting that
 * thread inside a headless worker leaves VBlank disabled. Instead, reply
 * to the next tick at the reset boundary and let the controller open a
 * clean worker on the title. Do not query field or overlay pointers here. */
static void black_return_title(void)
{
    if (!black_host_read(&black_input, sizeof black_input)) {
        boot_finish(0, "controller disconnected during reset");
        return;
    }
    BlackFrame *f = &black_frame;
    memset(f, 0, sizeof *f);
    f->protocol = BLACK_PROTOCOL;
    f->root = f->overlay = f->zone = -1;
    f->gift_status = -100;
    f->save_status = bw_arm7_backup_flush() == 0 ? 4 : -5;
    black_host_frame(f, sizeof *f, black_pixels[0], black_pixels[1], black_pcm, black_info);
    boot_finish(f->save_status == 4 ? 0 : 1, "reset to title");
}

/* Import is only offered while the title menu accepts keys. At that
 * point the loader is available and no in-progress adventure is at risk.
 * The SDK validates the save and game version, writes a new slot and
 * asks the title menu to rebuild. Exports never replace a file. */
static int black_transfer(u32 wanted)
{
    BlackFrame *f = &black_frame;
    char path[1024], dir[1024], out[1200], name[80], note[192];
    if (wanted == BLACK_IMPORT) {
        const char *src = black_input.save_path;
        if (!(f->flags & BLACK_TITLE_MENU)) return BW_SAVEMOVE_BUSY;
        if (!memchr(src, 0, sizeof black_input.save_path) || *src != '/')
            return BW_SAVEMOVE_READ;
        if (bw_save_image_loadable(src) != 1) return BW_SAVEMOVE_NOT_SAVE;
        return bw_saves_import_file(src, NULL, note, sizeof note);
    }
    if (wanted != BLACK_EXPORT || !(f->flags & (BLACK_TITLE_MENU | BLACK_FREE))
        || (f->flags & (BLACK_EVENT | BLACK_BATTLE | BLACK_MOVING))) return BW_SAVEMOVE_BUSY;
    if (bw_arm7_backup_flush() != 0) return BW_SAVEMOVE_WRITE;
    int n = bw_slots_current();
    if (bw_slots_path(n, path, sizeof path) || bw_save_image_loadable(path) != 1)
        return BW_SAVEMOVE_NONE;
    if (bw_save_path(dir, sizeof dir, "exports")) return BW_SAVEMOVE_WRITE;
    snprintf(name, sizeof name, "Pokemon Black - Slot %d.sav", n);
    return bw_saves_export_to_folder(path, dir, name, out, sizeof out);
}

#include "dream.inc"
#include "skins.inc"

/* Manual actions use exactly the same files as the title screen.
 * The save controller owns sector selection, checksums and completion.
 * A new run can never replace an existing adventure via the shortcut. */
static void black_actions(void)
{
    BlackFrame *f = &black_frame;
    const u32 wanted = black_input.flags & (BLACK_SAVE | BLACK_LOAD | BLACK_GIFT | BLACK_IMPORT | BLACK_EXPORT | BLACK_DREAM);
    f->gift_status = -100;
    if (black_saving) {
        int status = GAME_DATA_SaveMain(black_saving);
        if (status == 2 || status == 3) black_saving = NULL;
        if (status == 2) {
            f->flags &= ~BLACK_WRITING;
            f->save_status = bw_arm7_backup_flush() == 0 ? 2 : -1;
        } else f->save_status = status == 3 ? -1 : 1;
        return;
    }
    if (!wanted) return;
    if (wanted & (BLACK_IMPORT | BLACK_EXPORT)) {
        int result = black_transfer(wanted);
        f->transfer = result ? -result : wanted == BLACK_IMPORT ? 1 : 2;
        /* The menu will rebuild from the new save on its next tick.
         * Do not accept a touch on the previous list in the meantime. */
        if (f->transfer == 1) f->flags &= ~BLACK_TITLE_MENU;
        return;
    }
    if (!(f->flags & BLACK_FREE) ||
        (f->flags & (BLACK_EVENT | BLACK_BATTLE | BLACK_MOVING | BLACK_WRITING | BLACK_X_MENU | BLACK_SPECIAL_MAP))) {
        f->save_status = -2;
        return;
    }
    if (wanted == BLACK_GIFT) {
        f->gift_status = bw_mod_state_table()->mystery_card_add(black_input.card, sizeof black_input.card);
    } else if (wanted == BLACK_DREAM) {
        f->dream_status = black_dream_visit(black_input.dream_species);
    } else if (wanted == BLACK_LOAD) {
        char path[1024];
        if (bw_arm7_backup_flush() != 0) f->save_status = -1;
        else if (bw_slots_path(bw_slots_current(), path, sizeof path) != 0
            || bw_save_image_loadable(path) != 1) {
            f->save_status = -3;
        } else {
            /* The Lua host will start a clean game process in Continue. */
            f->save_status = 3;
        }
    } else if (wanted == BLACK_SAVE) {
        void *save = SAVE_CONTROL_Get ? SAVE_CONTROL_Get() : NULL;
        void *gd = rdp_ds(ui_game_system(), GAMESYS_GAMEDATA);
        if (!save || !gd || !SAVE_CONTROL_WouldOverwriteSave ||
            !GAME_DATA_SaveStart || !GAME_DATA_SaveMain) {
            f->save_status = -2;
        } else if (SAVE_CONTROL_WouldOverwriteSave(save)) {
            f->save_status = -4;
        } else {
            black_saving = gd;
            GAME_DATA_SaveStart(gd);
            f->save_status = 1;
        }
    }
}

/* Read the look-at record that the field actually uses. The eight
 * projection words are followed by eye, up and target in that order.
 * Distances are in tiles, projection values in the game's own units. */
static void black_camera(void)
{
    if (!ov021_FIELDMAP_GetCamera || !ov021_FIELD_CAMERA_GetG3dCamera) return;
    void *field_camera = ov021_FIELDMAP_GetCamera(wm_field());
    if (!field_camera) return;
    const void *camera = ov021_FIELD_CAMERA_GetG3dCamera(field_camera);
    if (!camera) return;
    float *out = black_frame.camera;
    for (unsigned i = 0; i < 9; ++i)
        out[i] = rds32(camera, 32 + 4 * i) / (i >= 3 && i < 6 ? 4096.f : 65536.f);
    out[9] = (float)rd32(camera, 0);
    for (unsigned i = 0; i < 6; ++i) out[10+i] = rds32(camera, 4 + 4 * i) / 4096.f;
}

static void black_line(const char *format, ...)
{
    unsigned left = sizeof black_info - black_frame.extra;
    if (left <= 1) return;
    va_list ap;
    va_start(ap, format);
    int n = vsnprintf(black_info + black_frame.extra, left, format, ap);
    va_end(ap);
    if (n > 0 && (unsigned)n < left) black_frame.extra += (u32)n;
}

/* A curved map stores distance, lane and rail number in place of
 * x, z and height. Ask the field rail manager where those points are
 * in the camera's world. All coordinates in a point record are fixed
 * point with 65536 units per tile, just like the camera's vectors. */
static void black_point(const AccTile *at, int id)
{
    s32 v[3];
    if (at->map & ACC_MAP_CURVED) {
        if (!wr_pos(at, v)) return;
    } else {
        v[0] = at->x * 65536 + 32768;
        v[1] = at->h * 4096;
        v[2] = at->z * 65536 + 32768;
    }
    black_line("point %d %d %d %d %d %d %d\n", id, (int)at->x, (int)at->z,
               (int)at->h, v[0], v[1], v[2]);
}

/* Read-only diagnostics for the controller tests, never a state writer. */
static void black_inspect(const BwModState *state, const AccPlayer *player)
{
    static const u32 fields[] = {BW_MON_FIELD_SPECIES, BW_MON_FIELD_LEVEL, BW_MON_FIELD_HP,
        BW_MON_FIELD_MAX_HP, BW_MON_FIELD_MOVE1, BW_MON_FIELD_MOVE2,
        BW_MON_FIELD_MOVE3, BW_MON_FIELD_MOVE4, BW_MON_FIELD_EXP,
        BW_MON_FIELD_PP1, BW_MON_FIELD_PP2, BW_MON_FIELD_PP3, BW_MON_FIELD_PP4,
        BW_MON_FIELD_ITEM, BW_MON_FIELD_ATK, BW_MON_FIELD_SPATK,
        BW_MON_FIELD_TYPE1, BW_MON_FIELD_TYPE2, BW_MON_FIELD_SPEED,
        BW_MON_FIELD_ABILITY, BW_MON_FIELD_FATEFUL, BW_MON_FIELD_MET_LOCATION,
        BW_MON_FIELD_GENDER, BW_MON_FIELD_FORM, BW_MON_FIELD_NATURE};
    if (black_input.flags & BLACK_DETAILS) black_line("text %s\n", black_prompt);
    for (int i = 0; (black_input.flags & BLACK_DETAILS) && i < black_frame.party && i < 6; ++i) {
        BwMonRef ref;
        if (state->party_ref((u32)i, &ref) != 0) continue;
        black_line("party %d", i);
        for (u32 j = 0; j < sizeof fields / sizeof fields[0]; ++j) {
            u32 v = 0;
            state->party_get(ref, fields[j], &v);
            black_line(" %u", (unsigned)v);
        }
        black_line("\n");
    }
    if (!player || !player->free || !(black_input.flags & BLACK_INSPECT)) return;
    const char *place = acc_world_zone_name(player->zone);
    black_line("zone %d %s\n", player->zone, place ? place : "");
    int count = acc_world_things();
    for (int i = 0; i < count; ++i) {
        const AccThing *t = acc_world_thing(i);
        if (!t || t->hops || t->nowhere) continue;
        if (black_input.flags & BLACK_PICK) {
            int push = 0;
            if (t->category == ACC_C_OBSTACLE && t->w == 2 && t->d == 2) {
                extern int wb_in_hole(const AccThing *);
                if (wb_in_hole(t)) continue;  /* now part of the floor */
                push = acc_world_strength_on();
            }
            /* The list can gain a flying shadow or a walker between
             * steps. Pass the stable key as well as today's list index.
             * Skip names and story metadata on the interactive path. */
            black_line("object %d %d %d %d %d pick %u %d %d %d %d %d\n", i, t->category,
                (int)t->at.x, (int)t->at.z, (int)t->at.h, t->key, t->w, t->d, t->faces, t->machine, push);
            if ((t->at.map | player->at.map) & ACC_MAP_CURVED) {
                /* The three lanes at the top of a spiral staircase
                 * project to different pixels. Its corner may be offscreen. */
                for (int z = 0; z < t->d && z < 8; ++z) {
                    for (int x = 0; x < t->w && x < 8; ++x) {
                        AccTile at = t->at;
                        at.x += x;
                        at.z += z;
                        black_point(&at, i);
                    }
                }
            }
            continue;
        }
        black_line("object %d %d %d %d %d %d %d %d %d %d %s\n",
            i, t->category, (int)t->at.x, (int)t->at.z, (int)t->at.h, t->faces,
            t->step_on, t->to_zone, t->story, t->leader, t->name);
    }
    if (player->grid && (black_input.flags & BLACK_PICK)) {
        static AccSearch nearby;
        acc_path_start(&nearby, &player->at, player->how, NULL, 0);
        acc_path_run(&nearby, 480);
        for (int i = 0; i < nearby.nodes && i < 680; ++i) {
            const AccPathNode *node = &nearby.node[i];
            if (node->steps > 32 || !ACC_SAME_MAP(node->at.map, player->at.map)) continue;
            /* A single field can join curved stairs and a square floor.
             * Keep both coordinate systems and tag the opposite one. */
            black_point(&node->at, node->at.map == player->at.map ? -1 : -2);
            /* The middle of an ice slide or a one-way jump (including
             * the arrows between Opelucid's walkways) isn't an A* goal.
             * Report the actual crossing to this reachable landing.
             * Leave curved rails and turns to their own movement rules. */
            if ((node->kind == ACC_STEP_LEDGE
                    || (node->kind == ACC_STEP_SLIDE && (node->terrain & ACC_T_OVER_ICE)))
                && !(node->at.map & ACC_MAP_CURVED) && node->parent >= 0) {
                const AccTile *from = &nearby.node[node->parent].at;
                if (from->map == node->at.map && (from->x == node->at.x || from->z == node->at.z))
                    black_line("%s %d %d %d %d %d %d %u\n", node->kind == ACC_STEP_LEDGE ? "ledge" : "slide",
                        (int)from->x, (int)from->z,
                        (int)from->h, (int)node->at.x, (int)node->at.z, (int)node->at.h, node->g);
            }
        }
    }
}

#include "mod_party.inc"
#include "mod_battle.inc"

static void black_battle(const BwModState *s)
{
    Bt b;
    BlackFrame *f = &black_frame;
    f->flags |= BLACK_BATTLE;
    if (!bt_read(&b)) return;
    if (black_input.flags & BLACK_MODS) black_mod_battle(&b, f);
    f->battle_rule = b.rule;
    if (b.in) {
        f->battle_screen = b.bag ? 197 : b.plist ? 198 : b.screen;
        f->battle_cursor = bt_input_cursor(&b);
        f->battle_busy = rd32(b.in, 0x68) & (0xFu | (1u << 13) | (1u << 31));
    }
    if (!(black_input.flags & BLACK_DETAILS)) return;
    black_line("battle %d %d %d %d %d %d\n", f->battle_screen, f->battle_cursor,
        f->battle_rule, f->battle_wild, s->battle_trainer(0), (int)f->battle_busy);
    for (int i = 2; i < 8; ++i) {
        u8 *poke = bt_poke_at_view(&b, i);
        if (!poke) continue;
        MonView v;
        bt_mon_view(poke, &v);
        black_line("side %d %d %d %d %d", i, v.species, v.level, v.hp, v.maxhp);
        if (!(i & 1)) {
            for (int j = 0; j < 4; ++j) {
                u8 *move = poke + 0x104 + 14 * j;
                if (move[12]) move += 6;
                black_line(" %d %d", (int)rd16(move, 0), (int)move[2]);
            }
        }
        black_line(" %s\n", v.name);
    }
}

/* Replan only when Lua needs a step. Reuse the game's terrain solver
 * and dynamic collision map, including people, stairs and one-way tiles.
 * The controller still has to walk the route using ordinary pad input. */
static void black_navigate(const AccPlayer *p)
{
    static AccSearch search;
    AccGoal goal = {0};
    const BlackInput *in = &black_input;
    int surf = 0;
    goal.at = p->at;
    if (in->target_kind == 4) goal.at.map ^= ACC_MAP_CURVED;
    goal.at.x = (s16)in->target_x;
    goal.at.z = (s16)in->target_z;
    goal.at.h = (s16)in->target_h;
    goal.w = goal.d = 1;
    goal.faces = -1;
    goal.step_on = in->target_kind != 1;
    if (in->target_kind == 2 || in->target_kind == 3) {
        int count = acc_world_things();
        const AccThing *t = NULL;
        if (in->target_kind == 2) {
            if (in->target_id < 0 || in->target_id >= count) return;
            t = acc_world_thing(in->target_id);
        } else {
            for (int i = 0; i < count; ++i) {
                const AccThing *candidate = acc_world_thing(i);
                if (candidate && candidate->key == (u32)in->target_id &&
                    !candidate->hops && !candidate->nowhere) {
                    t = candidate;
                    break;
                }
            }
        }
        if (!t || t->hops || t->nowhere) return;
        goal.at = t->at;
        goal.w = t->w;
        goal.d = t->d;
        goal.faces = t->faces;
        goal.step_on = t->step_on;
        goal.exit = acc_is_exit(t);
        if (t->machine == ACC_MACHINE_RIDE) black_frame.flags |= BLACK_GOAL_BOARD;
        if (t->step_on) black_frame.flags |= BLACK_GOAL_STEP;
    } else if (!(goal.at.map & ACC_MAP_CURVED)) {
        WmHit hit;
        if (wm_outside(goal.at.x, goal.at.z)) return;
        if (wm_near(goal.at.x, goal.at.z, goal.at.h * 4096, &hit)) {
            goal.at.h = (s16)((hit.height + 2048) >> 12);
            surf = in->target_kind == 1 && p->how != ACC_ON_WATER
                && (hit.attr & (WM_BLOCKED | WM_WATER)) == WM_WATER;
        }
    }
    /* A bank can be two tiles away from the first swimmable tile.
     * Plan as far as the tap, then stop on the near side and face the
     * water for A. The player still has to confirm Surf in the game. */
    if (surf) goal.step_on = 1;
    acc_path_start(&search, &p->at, p->how, &goal, surf ? ACC_PATH_THROUGH : 0);
    if (acc_path_run(&search, 8192) != ACC_PATH_FOUND) return;
    if (surf) {
        int i = 0;
        while (i < search.steps && search.step[i].kind != ACC_STEP_NO) {
            if (search.step[i].kind == ACC_STEP_BLOCKED) return;
            ++i;
        }
        if (i == search.steps || !(search.step[i].terrain & ACC_T_WATER)) return;
        black_frame.path_length = i;
        black_frame.face = search.step[i].dir;
    } else {
        black_frame.path_length = search.steps;
        black_frame.face = search.face;
    }
    if (black_frame.path_length > 0) {
        const AccPathStep *step = search.step;
        black_frame.next_dir = step->dir;
        black_frame.next_kind = step->kind;
        black_frame.next_x = step->to.x;
        black_frame.next_z = step->to.z;
    }
}

#include "field_touch.inc"

static void black_status(void)
{
    const BwModState *s = bw_mod_state_table();
    const void *proc = ui_game_proc(), *root = ui_procsys_top(ui_root_procsys());
    BlackFrame *f = &black_frame;
    f->protocol = BLACK_PROTOCOL;
    f->frame = bw_input_frame_number();
    f->message = black_messages;
    f->overlay = proc ? rds32(proc, PROC_OVERLAY) : -1;
    f->sub = proc ? rds32(proc, PROC_SUBSEQ) : -1;
    f->root = root ? rds32(root, PROC_OVERLAY) : -1;
    f->zone = f->path_length = f->next_dir = f->face = -1;
    if (f->root == 88) {
        TtProc *menu = NULL;
        if (title_scene(&menu) == TT_SCENE_MENU && menu->seq >= 2 && menu->work) {
            /* ov088 StartMenuWork: the on-screen Y already includes scrolling. */
            const u8 *work = (const u8 *)menu->work;
            memcpy(f->title_rows, work + SM_ROWS, sizeof f->title_rows);
            f->title_cursor = work[SM_CURSOR];
            f->title_y = 8 * (s8)work[0x12f];
            if (rds32(work, SM_STATE) == SM_STATE_SELECT && f->title_cursor < 8)
                f->flags |= BLACK_TITLE_MENU;
            /* The two C-Gear questions during Continue are regular
             * upper-screen BmpMenus (ov088 STARTMENU_OpenYesNoMenu). */
            if (rds32(work, SM_STATE) == 7 && (work[0x12A] == 3 || work[0x12A] == 8)) {
                const u8 *yesno = rdp(work, 0x7C);
                if (yesno && yesno[0x2D] < 2) {
                    f->flags |= BLACK_FIELD_CHOICE;
                    f->choice_x = 24;
                    f->choice_y = 13;
                    f->choice_w = 7;
                    f->choice_h = 4;
                    f->choice_count = f->choice_rows = 2;
                    f->choice_scroll = 0;
                    f->choice_cursor = yesno[0x2D];
                }
            }
        }
    }
    if (!ui_game_system()) {
        /* There is no field proc during the title and Juniper's introduction.
         * Keep the actual active application with the displayed frame. */
        f->sub = bw_overlay_is_loaded(194) ? 194 : bw_overlay_is_loaded(204) ? 204 :
                 f->root == 88 ? title_scene(NULL) : -1;
        if (black_input.flags & BLACK_DETAILS) black_line("text %s\n", black_prompt);
        return;
    }
    f->flags |= BLACK_IN_GAME;
    black_app_touch(f, proc);
    if (f->overlay == 119) {
        /* TradeWork.tradeState. The noninteractive requests use the
         * upper LCD for the trainer and outgoing Pokémon. Keep the
         * interactive offer, boxes and confirmation on their own path. */
        const void *work = ui_proc_work(proc, 119);
        int state = work ? rds32(work, 0x118C) : -1;
        if (state == 4 || (state >= 6 && state <= 8)) f->sub = 119;
    }
    if (f->overlay == 203) {
        /* Demo3dWork.arg -> Demo3dArg.data. Only some story movies
         * alternate 3D rendering between the two physical screens. */
        const void *work = ui_proc_work(proc, 203);
        const void *arg = work ? rdp(work, 4) : NULL;
        f->sub = arg ? rds32(arg, 4) : 0;
    }
    if (f->overlay == -1 && f->root == -1) {
        if (bw_overlay_is_loaded(133)) f->sub = 133;
        else if (bw_overlay_is_loaded(112)) f->sub = 112;
        else if (bw_overlay_is_loaded(110)) f->sub = 110;
        else if (bw_overlay_is_loaded(136)) f->sub = 136;
    }
    if (f->overlay == 68) {
        /* OptionMenuWork runner.callback and runner.state. Leave the
         * native confirmation prompt, tutorial and fades alone. */
        const void *work = ui_proc_work(proc, 68);
        if (work && ov068_OPTION_MENU_StateMain &&
            rdp(work, 0xD4) == (void *)ov068_OPTION_MENU_StateMain && rd32(work, 0xDC) == 0)
            f->flags |= BLACK_RECOMP_BUTTON;
    }
    const void *gd = rdp_ds(ui_game_system(), GAMESYS_GAMEDATA);
    if (gd && GAME_DATA_IsSaving && GAME_DATA_IsSaving(gd)) f->flags |= BLACK_WRITING;
    if (bw_overlay_is_loaded(195)) {
        f->flags |= BLACK_EVOLUTION;
        /* ov195 Scene. A post-battle evolution runs a nested proc
         * under ov092 and can ask the player to choose a move. */
        const void *scene = party_evo_scene();
        if (scene && (rds32(scene, 0x28) == 22 || rds32(scene, 0x28) == 40)) {
            const void *yesno = rdp(scene, 0x9C);
            if (yesno && rds32(yesno, 0x98) == 2) f->flags |= BLACK_EVOLUTION_MENU;
        }
        if (scene && rds32(scene, 0x28) == 28) f->flags |= BLACK_EVOLUTION_LIST;
    }
    if (bw_overlay_is_loaded(131) && party_app_work(131, NULL, NULL))
        f->flags |= BLACK_SUMMARY;
    if (rdp_ds(ui_game_system(), GAMESYS_EVENT)) f->flags |= BLACK_EVENT;
    /* IR battles leave via their link proc, skipping the ordinary
     * field battle-end hook. The mod layer can still hold the previous
     * match's pointer after its overlay is gone. Never read a freed
     * battle or let it block walking, saving and returning from a link. */
    int battle_loaded = bw_overlay_is_loaded(93);
    if (!battle_loaded && f->overlay == 21 && !(f->flags & BLACK_EVENT)
        && s->battle_wild() >= 0) {
        bw_mod_battle_context.active = 0;
        bw_mod_state_set_battle(NULL);
    }
    f->battle_wild = battle_loaded ? s->battle_wild() : -1;
    if (battle_loaded) black_battle(s);
    f->party = (int)s->party_count();
    f->badges = (int)s->badge_count();
    f->money = (int)s->money();
    if (black_input.flags & BLACK_MODS) {
        black_mod_profile(gd, f);
        black_mod_party(s, f);
    }
    if (GFL_USE_GetCurrentBgmId) f->bgm = GFL_USE_GetCurrentBgmId();
    AccPlayer p;
    if (!(f->flags & BLACK_BATTLE) && bw_overlay_is_loaded(21) && acc_world_player(&p)) {
        f->flags |= BLACK_FIELD;
        if (black_has_cgear(gd)) f->flags |= BLACK_CGEAR;
        FieldNow field;
        if (f->overlay == 21 && field_now(&field)) {
            f->flags |= (field.mode << 20) & BLACK_FIELD_MODE_MASK;
            if (field.mode == 0 && field.panel && bw_overlay_is_loaded(29)) {
                const void *step = rdp(field.panel, 0);
                if (step && (step == (const void *)ov029_C_GEAR_StepOpen ||
                             step == (const void *)ov029_C_GEAR_StepIntroEnd))
                    f->flags |= BLACK_GEAR_BOOT;
            }
            if (field.main_state == 1) {
                u8 *list, *window;
                if (field_shortcut_now(&field)) f->flags |= BLACK_FIELD_SHORTCUT;
                if (ui_textbox_field_active(field.fm)) f->flags |= BLACK_FIELD_TEXT;
                if (field_choices_now(&field, &list, &window) && list && window &&
                    window[2] < 4 && BMP_MENULIST_GetPos) {
                    /* The field prints script choices on the upper LCD.
                     * Read the hit area and cursor, never change the menu. */
                    u16 count = rd16(list, 0x10), rows = rd16(list, 0x12);
                    if (count > 0 && count <= 255 && rows > 0 && rows <= 24) {
                        u16 scroll = 0, cursor = 0;
                        BMP_MENULIST_GetPos(list, &scroll, &cursor);
                        f->flags |= BLACK_FIELD_CHOICE;
                        f->choice_x = window[3];
                        f->choice_y = window[4];
                        f->choice_w = window[5];
                        f->choice_h = window[6];
                        f->choice_count = count;
                        f->choice_rows = rows > count ? count : rows;
                        f->choice_scroll = (u8)scroll;
                        f->choice_cursor = (u8)cursor;
                    }
                }
                black_field_touch(f, &field);
            }
            if (field.mode == 1 && field.panel) {
                f->flags |= BLACK_X_MENU;
                /* FieldMenu.state == 3 waits for a choice. The other states
                 * include the save prompt, where the bottom bar is occupied. */
                if (field.sstate == 0 && rd32(field.panel, 0x0C) == 3)
                    f->flags |= BLACK_RECOMP_BUTTON;
            }
        }
        if (p.free) f->flags |= BLACK_FREE;
        if (p.moving) f->flags |= BLACK_MOVING;
        if (p.grid) f->flags |= BLACK_GRID;
        f->zone = p.zone;
        if (p.zone < 0 || (ZONEDATA_IsNormalFieldZone && !ZONEDATA_IsNormalFieldZone(p.zone))
            || (ZONEDATA_IsNoGameEventZone && ZONEDATA_IsNoGameEventZone(p.zone)))
            f->flags |= BLACK_SPECIAL_MAP;
        f->map = p.at.map;
        f->x = p.at.x;
        f->z = p.at.z;
        f->height = p.at.h;
        f->direction = p.dir;
        f->mode = p.how;
        switch (acc_world_ride()) {
        case ACC_RIDE_CART: f->flags |= BLACK_CART_MOVING; break;
        case ACC_RIDE_STOPPED: f->flags |= BLACK_CART_PARKED; break;
        case ACC_RIDE_CANNON: f->flags |= BLACK_CANNON; break;
        }
        black_camera();
        if ((black_input.flags & BLACK_NAV) && p.free && p.grid) black_navigate(&p);
    }
    if (black_input.flags & (BLACK_INSPECT | BLACK_DETAILS))
        black_inspect(s, f->flags & BLACK_FIELD ? &p : NULL);
}

/* Preserve the vblank state that the game loop expects on return. The
 * game's HBlank handlers write the display registers for the NEXT row.
 * The last line programs row zero of the next frame. Keep those writes
 * live even on skipped frames. Only save registers for rows we render. */
static void black_scanout(int display)
{
    black_lcd[0].changed = black_lcd[1].changed = 0;
    const u32 status = io_raw_read(REG_DISPSTAT, 2);
    if (!(status & 16) || !_GflUse || !GFL_USE_RunHBlankTasks) return;
    /* gfl_use.c GflUseState.runtime -> GflRuntime.hblankTasks, followed
     * by tcb_list.c TcbSystem.usedCount. No work on normal frames. */
    const void *runtime = rdp(_GflUse, 0x10);
    const void *tasks = runtime ? rdp(runtime, 0x18) : NULL;
    if (!tasks || !rd32(tasks, 4)) return;
    u32 count = io_raw_read(REG_VCOUNT, 2);
    io_raw_write(REG_DISPSTAT, 2, (status & ~5u) | 2u);
    for (unsigned y = 0; y < BLACK_LINES; ++y) {
        io_raw_write(REG_VCOUNT, 2, y);
        if (display) {
            for (unsigned lcd = 0; lcd < 2; ++lcd) {
                BlackRaster *r = &black_lcd[lcd];
                const u8 *io = (const u8 *)bw_io(0x04000000u + lcd * 0x1000u);
                u8 *line = r->io[y];
                memcpy(line, io, BLACK_DISPLAY_BYTES);
                /* Ignore line counters and unrelated interrupt state. */
                if (y && memcmp(line + 0x10, r->io[0] + 0x10, BLACK_DISPLAY_BYTES - 0x10))
                    r->changed = 1;
            }
        }
        GFL_USE_RunHBlankTasks();
    }
    io_raw_write(REG_VCOUNT, 2, count);
    io_raw_write(REG_DISPSTAT, 2, status);
}

static void black_end(BootRun *run)
{
    BlackFrame *f = &black_frame;
    memset(f, 0, sizeof *f);
    f->samples = (black_input.flags & BLACK_HOLD_AUDIO) ? 0 : boot_audio_frames(run);
    if (f->samples > BLACK_SAMPLES) boot_finish(3, "unexpected audio frame size");
    if (f->samples) bw_snd_render(black_pcm, f->samples);
    if (black_input.flags & BLACK_VIDEO) f->video = BLACK_SCREEN;
    /* The DS can capture a composited screen into VRAM. It must do so
     * exactly once, including on frames omitted during fast forward. */
    int display = f->video || (bw_io_read32(G2D_HW_DISPCAPCNT) & 0x80000000u);
    black_scanout(display);
    if (display) {
        u32 unsupported[2];
        g2d_hw_render_dsmem(g3d_hw_frame(), black_pixels[0], black_pixels[1], unsupported);
    }
    black_status();
    if (black_mic_active()) f->flags |= BLACK_MIC_ACTIVE;
    if (black_input.flags & BLACK_DETAILS) {
        black_line("scanlines %u %u\n", black_lcd[0].changed, black_lcd[1].changed);
        black_line("skins %d %d\n", black_skin_gear_status, black_skin_dex_status);
        black_line("infrared %d %u %u %u\n", bw_overlay_is_loaded(15),
            black_ir_sent, black_ir_received, black_ir_count);
    }
    int zoom = black_input.zoom;
    if (!(f->flags & BLACK_FREE) || zoom < 256 || zoom > 65536) zoom = 4096;
    g3d_hw_set_view_scale(zoom, zoom);
    black_actions();
    black_mod_observe(f);
    f->slot = bw_slots_current();
    if ((f->flags & BLACK_TITLE_MENU) || f->transfer == 1) f->slot_count = bw_slots_count();
    black_radio_end(f);
    if (!black_host_frame(f, sizeof *f, black_pixels[0], black_pixels[1], black_pcm, black_info))
        boot_finish(0, "controller disconnected");
}

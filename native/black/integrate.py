"""Install the frame adapter in the disposable, pinned Eidos source tree."""
from pathlib import Path
import subprocess
import sys
import microphone
import rendering
import transfer

HERE = Path(__file__).resolve().parent
WIRE = HERE.parents[1] / "src/core/game5/native/wire.h"


def write(path, data):
    if not path.is_file() or path.read_bytes() != data:
        path.write_bytes(data)


def integrate(root):
    def edit(path, edits):
        original = subprocess.check_output(["git", "show", "HEAD:" + path], cwd=root)
        src = original.decode()
        for old, new in edits:
            if src.count(old) != 1:
                raise RuntimeError(f"unrecognized {path}: {old!r}")
            src = src.replace(old, new)
        dst = root / path
        if dst.read_bytes() not in (original, src.encode()) and b"/* Recomp adapter */" not in dst.read_bytes():
            raise RuntimeError(f"local edits in {dst}, use a clean build directory")
        write(dst, src.encode())

    for dest in ("host", "engine/boot"):
        write(root / dest / "wire.h", WIRE.read_bytes())
    for name in ("transport.h", "server.c"):
        write(root / "host" / name, (HERE / name).read_bytes())
    for name in ("scanline.h", "render_rows.inc"):
        write(root / "engine/g2d" / name, (HERE / name).read_bytes())
    write(root / "engine/boot/recomp.inc", (HERE / "frame.inc").read_bytes())
    for name in ("field_touch.inc", "dream.inc", "skins.inc", "mod_events.inc",
                 "mod_party.inc", "mod_battle.inc"):
        write(root / "engine/boot" / name, (HERE / name).read_bytes())
    # Register after every reset of Eidos' native event table. The bridge
    # observes the selected events and never changes the event payload.
    edit("sdk/mod_event.c", [
        ("void bw_mod_event_bind_all(void)\n{", """void bw_mod_event_bind_all(void)
{
    /* Recomp adapter */
    extern void black_mod_bind(void) __attribute__((weak));
    if (black_mod_bind) black_mod_bind();"""),
    ])
    edit("engine/boot/frame.c", [
        ('#include "../../sdk/field_time.h"', '#include "../../sdk/field_time.h"\n/* Recomp adapter */\n#include "recomp.inc"'),
        ("    restart_step(run);", """    if (black_attached && g_boot_restart_pending && g_boot_run_next == BOOT_RUN_TITLE) {
        black_return_title();
        return;
    }
    restart_step(run);"""),
        ("    bw_input_frame();", "    if (black_attached) black_begin();\n    bw_input_frame();"),
        ("    if (!run->refresh) {\n        boot_shots(run);", "    if (!run->refresh && !black_attached) {\n        boot_shots(run);"),
        ("    if (!audio_device) {\n        boot_audio_silent", "    if (black_attached) {\n        black_end(run);\n    } else if (!audio_device) {\n        boot_audio_silent"),
    ])
    edit("engine/boot/main.c", [
        ("    int tool_args = 0;", "    /* Recomp adapter */\n    extern int black_attached;\n    int tool_args = 0;"),
        ("        int sr = eidos_settings_parse_arg", """        if (!strcmp(argv[i], "--recomp") || !strcmp(argv[i], "--recomp-continue")) {
            if (!strcmp(argv[i], "--recomp-continue")) {
                g_boot_run_next = BOOT_RUN_CONTINUE;
                g_boot_run_quick = 1;
            }
            black_attached = tool_args = 1;
            continue;
        }
        int sr = eidos_settings_parse_arg"""),
        ("if (setup.rom != NULL && !window)", "if (setup.rom != NULL && !window && !black_attached)"),
    ])
    edit("host/main.c", [
        ('#include "host.h"', '#include "host.h"\n/* Recomp adapter */\n#include "server.c"')
    ])
    # Keep the cartridge's infrared state machine and messages. Supply
    # the SPI data functions from the same private link as the radio.
    edit("CMakeLists.txt", [
        ('        "-Wl,--wrap=PRINTSYS_PrintStream"', '''        # /* Recomp adapter */
        "-Wl,--wrap=ov015_IRCi_Read"
        "-Wl,--wrap=ov015_IRCi_Write"
        "-Wl,--wrap=ov015_IRCi_Init"
        "-Wl,--wrap=ov015_IRCi_End"
        "-Wl,--wrap=CGEAR_SAVE_GetGsyncState"
        "-Wl,--wrap=CGEAR_SAVE_GetGsyncId"
        "-Wl,--wrap=SAVE_CONTROL_LoadExtraSaveWithBuffer"
        "-Wl,--wrap=SAVE_CONTROL_LoadExtraSave"
        "-Wl,--wrap=PRINTSYS_PrintStream"'''),
    ])
    # A local pair has its own connected WM transport. Let the original
    # menus check for that before the optional external session provider.
    edit("sdk/link.c", [
        ("    t = bw_clock_ns();\n    srand((unsigned)(t ^ (t >> 32)));",
         """    /* Recomp adapter: two local profiles may start in one clock tick.
     * Mix in the virtual save directory only on first creation. */
    t = bw_clock_ns();
    for (const unsigned char *p = (const unsigned char *)bw_save_dir(); *p; ++p)
        t = t * 6364136223846793005ull + *p;
    srand((unsigned)(t ^ (t >> 32)));"""),
        ("int bw_link_wireless_on(void)\n{", """/* Recomp adapter */
int bw_link_wireless_on(void)
{
    if (bw_arm7_wm_has_air() && !g_link.air_installed) return 1;"""),
    ])
    # LÖVE owns display, input and audio. Leave the game's Options alone.
    # The two title patches below also contain the save-slot implementation.
    # Their standalone settings branches stay off via --no-hook title_settings.
    edit("stubs/ov/patch_ov068_option_menu.c", [])  # restore older adapter builds
    edit("cmake/overlays.cmake", [
        ("set(EIDOS_OVLINK_PLATFORM_ARGS)",
         "set(EIDOS_OVLINK_PLATFORM_ARGS --no-platform-ui) # /* Recomp adapter */"),
    ])
    edit("tools/ovlink.py", [
        # These three ov011 senders push r0-r3 on the DS. Aletheia uses
        # variadic declarations to match that prologue, but the bodies
        # and callers use only the named arguments. Keep the variadic ABI
        # on BOTH sides of the resident-overlay check. A fixed-argument
        # declaration here also breaks the wasm32 argument-list pointer.
        ("def signature(head, name, typedefs):", '''# /* Recomp adapter */
_ENTRALINK_SEND = {
    "INTRUDE_COMM_SendPeerFlags", "INTRUDE_COMM_SendSupportMode",
    "INTRUDE_COMM_SendPairMessage",
}


def signature(head, name, typedefs):'''),
        ('''        if p.strip() == "...":
            return None''', '''        if p.strip() == "...":
            if name in _ENTRALINK_SEND:
                continue
            return None'''),
        ('''    plist = ", ".join("%s a%d" % (t, k) for k, t in enumerate(params)) or "void"''',
         '''    plist = ", ".join("%s a%d" % (t, k) for k, t in enumerate(params)) or "void"
    if name in _ENTRALINK_SEND:
        plist += ", ..."'''),
        ('''    plist = ", ".join(str(t) for t in params) or "void"''',
         '''    plist = ", ".join(str(t) for t in params) or "void"
    if name.removeprefix("ov011_") in _ENTRALINK_SEND:
        plist += ", ..."'''),
        ('            if getattr(self.args, "no_platform_ui", False) and re.search(',
         '''            # /* Recomp adapter */ Keep slot selection and live imports.
            slot_patch = fname in ("patch_ov088_STARTMENU_StateSelectRow.c",
                                   "patch_ov088_STARTMENU_BuildRowList.c")
            if not slot_patch and getattr(self.args, "no_platform_ui", False) and re.search('''),
    ])
    # Suspending LÖVE or pausing both consoles must not count as missed
    # beacons. Keep the sub-frame PXI callback scheduler on the host clock.
    edit("sdk/arm7/wm.c", [
        ('#include "wm.h"', '#include "wm.h"\n#include "overlay.h"'),
        ("    API_START_SCAN_EX = 38,", "    API_SET_LIFETIME = 29, API_START_SCAN_EX = 38,"),
        # Draw, IR Friend Code, Spin Trade and Xtransceiver end both radios
        # together. The parent can finish before the child's EndMP callback.
        # A group departure is still reported if the child never disconnects.
        ("    u64 parent_heard;", "    u64 parent_heard, disband_due;"),
        ("    g_wm.parent_heard = now;\n    set_state(ST_CHILD);",
         "    g_wm.parent_heard = now;\n    g_wm.disband_due = 0;\n    set_state(ST_CHILD);"),
        ("               && (aid == 0xFFFF || aid == st16(S_AID))) {\n        child_lost(SC_DISCONNECTED, 1);",
         """               && (aid == 0xFFFF || aid == st16(S_AID))) {
        if (aid == 0xFFFF && (bw_overlay_is_loaded(23) || bw_overlay_is_loaded(100)
                || bw_overlay_is_loaded(137) || bw_overlay_is_loaded(172))) {
            if (!g_wm.disband_due) {
                g_wm.disband_due = now_ms() + 200;
                if (wm_log())
                    fprintf(stderr, "wm: disband before local disconnect in overlay %d\\n",
                        bw_overlay_is_loaded(172) ? 172 : bw_overlay_is_loaded(100) ? 100 :
                        bw_overlay_is_loaded(137) ? 137 : 23);
            }
            return;
        }
        child_lost(SC_DISCONNECTED, 1);"""),
        ("if (!g_wm.has_air || now - g_wm.parent_heard > LINK_TIMEOUT_MS) {",
         """if (!g_wm.has_air || now - g_wm.parent_heard > LINK_TIMEOUT_MS ||
            (g_wm.disband_due && now >= g_wm.disband_due)) {"""),
        ("    return bw_clock_ns() / 1000000ull;", """    /* Recomp adapter */
    extern int black_attached;
    extern u32 bw_input_frame_number(void);
    if (black_attached)
        return (u64)bw_input_frame_number() * 560190000ull / 33513982ull;
    return bw_clock_ns() / 1000000ull;"""),
        ("        memcpy(slot, p->rec, SLOT_SIZE);", """        /* EndScan can race a queued completion from the preceding channel.
         * A stale callback would restart scanning during the IR handoff. */
        if (rd16(p->rec) == API_START_SCAN_EX && state() != ST_SCAN)
            continue;
        /* During IR matching and Xtransceiver, WIH already announced idle
         * before posting SetLifeTime. Its success callback only sets idle
         * again. After StartScanEx this would make the first scan result
         * end the scan instead of waiting for the partner's beacon. */
        if (rd16(p->rec) == API_SET_LIFETIME && rd16(p->rec + 2) == ERR_SUCCESS
            && state() == ST_SCAN && bw_overlay_is_loaded(14)
            && (bw_overlay_is_loaded(100) || bw_overlay_is_loaded(172))) {
            if (wm_log())
                fprintf(stderr, "wm: skipped late SetLifeTime reply during %s scan\\n",
                        bw_overlay_is_loaded(172) ? "Xtransceiver" : "IR");
            continue;
        }
        memcpy(slot, p->rec, SLOT_SIZE);"""),
    ])
    # Keep the two kinds of DS colour distinct. The 3D engine widens
    # nonzero five-bit texture and vertex components to odd six-bit
    # values *before* modulation. The 2D engine widens palette colours
    # with a zero low bit. Expand the final LCD channels by replication,
    # including when MASTER_BRIGHT is off. Alpha remains five-bit.
    for path in ("engine/g3d/gx.c", "engine/g3d/hw3d.c"):
        edit(path, [
            ("return (u8)((v & 0x1Fu) * 255u / 31u);",
             """/* Recomp adapter */
    v &= 31u;
    return (u8)(v ? (2u * v + 1u) * 255u / 63u : 0u);"""),
        ])
    edit("engine/g3d/texture.c", [
        ("void g3d_bgr555(u16 v, u8 *r, u8 *g, u8 *b)", """/* Recomp adapter */
static u8 black_tex_channel(u32 v)
{
    v &= 31u;
    return (u8)(v ? (2u * v + 1u) * 255u / 63u : 0u);
}

void g3d_bgr555(u16 v, u8 *r, u8 *g, u8 *b)"""),
        ("*r = (u8)(((v      ) & 0x1Fu) * 255u / 31u);", "*r = black_tex_channel(v);"),
        ("*g = (u8)(((v >>  5) & 0x1Fu) * 255u / 31u);", "*g = black_tex_channel(v >> 5);"),
        ("*b = (u8)(((v >> 10) & 0x1Fu) * 255u / 31u);", "*b = black_tex_channel(v >> 10);"),
    ])
    edit("engine/g2d/window.c", [
        ("c -= (c * factor) >> 4;", "c = (c * (16u - factor)) >> 4;"),
        ("return c5 != 0 ? c5 * 2u + 1u : 0u;", "/* Recomp adapter */\n    return c5 * 2u;"),
        ("return (u8)(c6 * 255u / 63u);", "return (u8)((c6 << 2) | (c6 >> 4));"),
    ])
    edit("engine/g2d/hwcompose.c", [
        ("if ((mode != 1u && mode != 2u) || factor == 0) {\n        return;\n    }",
         "/* Recomp adapter */\n    if (!bright_on(e)) factor = 0;"),
        ("graphics6 != NULL || bright_on(e) ? out6 : NULL", "out6"),
        ("static int compose_graphics(Engine *e,", '#include "render_rows.inc"\n\nstatic int compose_graphics(Engine *e,'),
        ("g2d_frame_compose_desc_scaled(&desc, SCREEN_W, SCREEN_H, e->scale, rgba);",
         "black_display(e, &desc, rgba);"),
    ])
    edit("engine/g2d/bg.c", [
        ("typedef struct ComposeCtx {", "/* Recomp adapter */\ntypedef struct ComposeCtx {\n    const G2dFrameDesc *rows;"),
        ("        row.np = row_plan(desc,", """        if (row.rows) row.desc = desc = row.rows + y;
        row.np = row_plan(desc,"""),
        ("void g2d_frame_compose_desc_scaled(const G2dFrameDesc *desc, u32 width,", """void black_compose_rows(const G2dFrameDesc *, u32, u32, u32, u8 *, const G2dFrameDesc *);

void g2d_frame_compose_desc_scaled(const G2dFrameDesc *desc, u32 width, u32 height, u32 scale, u8 *rgba)
{
    black_compose_rows(desc, width, height, scale, rgba, NULL);
}

void black_compose_rows(const G2dFrameDesc *desc, u32 width,"""),
        ("u32 height, u32 scale, u8 *rgba)\n{\n    u32 np = 0;",
         "u32 height, u32 scale, u8 *rgba, const G2dFrameDesc *rows)\n{\n    u32 np = 0;"),
        ("    ctx.desc = desc;", "    ctx.rows = rows;\n    ctx.desc = desc;"),
    ] + rendering.bg_edits())
    rendering.integrate(edit)
    # Keep the original Black menu with its Mic Test, but enable the
    # platform's safe slot handling independent of the settings overlay.
    edit("stubs/ov/patch_ov088_STARTMENU_BuildRowList.c", [
        ("    if (hook)\n        bw_slots_settle();", "    /* Recomp adapter */\n    bw_slots_settle();"),
    ])
    edit("stubs/ov/patch_ov088_STARTMENU_StateSelectRow.c", [
        ("if (bw_mod_title_settings_on() && bw_slots_take_changed())",
         "/* Recomp adapter */\n    if (bw_slots_take_changed())"),
        ("if (bw_mod_title_settings_on() && !bw_mp_take_started_peek())",
         "if (!bw_mp_take_started_peek())"),
        ("if (bw_mod_title_settings_on() &&\n        *(u8 *)", "if (*(u8 *)"),
    ])
    # The test runner can identify the game's printed prompts without
    # changing the text speed or synthesising input in the core.
    edit("engine/platform/text_instant.c", [
        ("static int32_t instant(int32_t wait)", """/* Recomp adapter */
extern void black_dialogue(const void *) __attribute__((weak));
static int32_t instant(int32_t wait)"""),
        ("    printer = __real_PRINTSYS_PrintStream(", """    if (black_dialogue) black_dialogue(str);
    printer = __real_PRINTSYS_PrintStream("""),
        ("    printer = __real_PRINTSYS_PrintStreamCallBack(", """    if (black_dialogue) black_dialogue(str);
    printer = __real_PRINTSYS_PrintStreamCallBack("""),
    ])
    # Apply gains at mix time. Registers and envelope/voice priorities,
    # which the game also reads, keep their original values.
    edit("sdk/arm7/snd_hw.c", [
        ("void bw_sndhw_start(int ch)\n{", """/* Recomp adapter */
extern void black_note(int, int) __attribute__((weak));
extern int black_gain(int) __attribute__((weak));
void bw_sndhw_start(int ch)
{
    if (black_note) black_note(ch, -1);"""),
        ("    int pan[BW_SNDHW_CHANNELS];", """    int pan[BW_SNDHW_CHANNELS];
    int gain[BW_SNDHW_CHANNELS];
    for (int ch = 0; ch < BW_SNDHW_CHANNELS; ++ch)
        gain[ch] = black_gain ? black_gain(ch) : 7;"""),
        ("            if (surround != 0) {", """            if (gain[i] != 7) level[i] = level[i] * gain[i] / 7;
            if (surround != 0) {"""),
    ])
    edit("sdk/arm7/snd_seq.c", [
        ("            bw_sndhw_start(c);", """            bw_sndhw_start(c);
            /* Recomp adapter */
            extern void black_note(int, int) __attribute__((weak));
            if (black_note && e->track >= 0) black_note(c, g.tr[e->track].player);""")
    ])


    donor = transfer.install(root, edit, write)
    mic = microphone.install(root, edit, write)
    # The gift courier treats 0xff (random) as 2. The album instead adds
    # it to the sprite index, requesting the wrong icon or a nonexistent
    # archive member. Normalize only the icon lookups, including for
    # previously received cards. Leave the saved card and delivery intact.
    point = "    source = _read(src_path)\n"
    edit("tools/dsaddr.py", [(point, point + r'''    # /* Recomp adapter */
    if src_path.replace("\\", "/").endswith("/src/game/ov121/mystery_album.c"):
        gender = "((MysteryAlbumCard *)q)->gender"
        if source.count(gender) != 2:
            raise RuntimeError("unrecognized Mystery Gift album icons")
        source = source.replace(gender, "(" + gender + " > 2 ? 2 : " + gender + ")")
''' + donor + mic)])


if __name__ == "__main__":
    integrate(Path(sys.argv[1]).resolve())

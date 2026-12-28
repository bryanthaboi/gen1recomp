"""Install the optional local donor transport into the generated overlay 107."""
from pathlib import Path

HERE = Path(__file__).resolve().parent


def install(root, edit, write):
    # dsaddr already prepares per-target host copies. Apply only to the
    # named units, never to the user's cartridge or the Aletheia checkout.
    write(root / "engine/boot/transfer.inc", (HERE / "transfer.inc").read_bytes())
    frame = root / "engine/boot/recomp.inc"
    source = frame.read_text()
    for before, after in (
        ("static void black_end(BootRun *run)", '''#define BLACK_TRANSFER_FRAME
#include "transfer.inc"
#undef BLACK_TRANSFER_FRAME

static void black_end(BootRun *run)'''),
        ("    black_status();", "    black_status();\n    black_donor_frame(f);"),
    ):
        if source.count(before) != 1:
            raise RuntimeError(f"unrecognized Black frame adapter: {before}")
        source = source.replace(before, after)
    write(frame, source.encode())

    # FS_OpenFileDirect expects an absolute cartridge address. The Eidos
    # file record has its own layout, including an opaque 1-based slot.
    point = "int bw_fs_open(void *file, const char *host_path)"
    edit("sdk/fs.c", [(point, '''/* Recomp adapter */
u32 black_donor_top(const void *file);
u32 black_donor_top(const void *file)
{
    const BwFsRecord *r = (const BwFsRecord *)file;
    u32 start, end;
    if (!r || r->magic != BW_FS_MAGIC || r->file_id == BW_FS_NO_ID ||
        bw_fs_file_extent(r->file_id, &start, &end) || r->base > end - start)
        return 0;
    return start + r->base;
}

''' + point)])

    # Apply alongside the other per-unit fixes when dsaddr copies the source.
    return r'''
    if src_path.replace("\\", "/").endswith("/src/game/ov107/mb_fileinfo.c"):
        source = "extern unsigned int black_donor_top(const void *);\n" + source
        source = _need(source, "arc = (char *)file->arc;",
                       'arc = (char *)"rom";')
        if source.count("FS_GetFileImageTop(file)") != 4:
            raise RuntimeError("unrecognized multiboot cache")
        source = source.replace("FS_GetFileImageTop(file)", "black_donor_top(file)")
    if src_path.replace("\\", "/").endswith("/src/game/ov107/mb_util_msg.c"):
        source += """
int black_donor_cursor(const void *);
int black_donor_cursor(const void *raw)
{
    const MbMsgWork *msg = raw;
    return msg && msg->yesNoMenu ? ((const u8 *)msg->yesNoMenu)[0x2D] : -1;
}
"""
    if src_path.replace("\\", "/").endswith("/src/game/ov107/mb_parent_sys.c"):
        inc = os.path.abspath(os.path.join(os.path.dirname(__file__),
                             "../engine/boot/transfer.inc")).replace("\\", "/")
        point = "void MB_PARENT_SYS_CheckRequest(u16 aid);"
        source = _need(source, point, point + '\n#include "../arm9/poke_tool_param.h"\n#include "' + inc + '"')
        source = _need(source, "    p->childPhase = 0;\n    p->phase = 0;",
                       "    black_donor_init();\n    p->childPhase = 0;\n    p->phase = 0;")
        source = _need(source, "    MB_COMM_SYS_UpdateNetState(p->net);",
                       "    black_donor_tick(p);\n    if (!donor.active) MB_COMM_SYS_UpdateNetState(p->net);")
        source = _need(source, "            } else if (MB_PARENT_SYS_AllBootable()) {",
                       "            } else if (black_donor_offer(p)) {\n"
                       "                MB_PARENT_SYS_Cancel();\n"
                       "            } else if (MB_PARENT_SYS_AllBootable()) {")
        source = _need(source, "        p->subPhase = 8;",
                       "        p->subPhase = donor.active ? 4 : 8;")
        source = _need(source, "        if (p->lobbyAccepted == 1) {",
                       "        if (p->lobbyAccepted == 1 && donor.active) {\n"
                       "            black_donor_start(p);\n"
                       "        } else if (p->lobbyAccepted == 1) {")
        source = _need(source, "                MB_COMM_SYS_QueuePayload(",
                       "                if (!donor.active) MB_COMM_SYS_QueuePayload(")
        if source.count("GAME_DATA_SaveMain(p->arg->gameData)") != 2:
            raise RuntimeError("unrecognized transfer save")
        source = source.replace("GAME_DATA_SaveMain(p->arg->gameData)", "black_donor_save(p)")
        # Keep the original calls for ordinary WM peers.
        for call, count, replacement in (
            ("MB_COMM_SYS_SendMessage(p->net,", 11, "black_donor_send(p->net,"),
            ("MB_COMM_SYS_SetSyncRange(p->net);", 4, "if (!donor.active) MB_COMM_SYS_SetSyncRange(p->net);"),
            ("MB_COMM_SYS_IsSyncDone(p->net)", 1, "(donor.active || MB_COMM_SYS_IsSyncDone(p->net))"),
            ("MB_COMM_SYS_StopNetSession(p->net);", 2, "if (!donor.active) MB_COMM_SYS_StopNetSession(p->net);"),
            ("MB_COMM_SYS_IsNetSessionNull(p->net)", 2, "(donor.active || MB_COMM_SYS_IsNetSessionNull(p->net))"),
        ):
            if source.count(call) != count:
                raise RuntimeError("unrecognized transfer call: " + call)
            source = source.replace(call, replacement)
'''

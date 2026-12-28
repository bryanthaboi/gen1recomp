"""Install the frame-fed microphone in the disposable Eidos tree."""
from pathlib import Path

HERE = Path(__file__).resolve().parent


def install(root, edit, write):
    write(root / "sdk/arm7/microphone.inc", (HERE / "microphone.inc").read_bytes())
    edit("sdk/arm7/mic.c", [
        ("static int run(void)", '''/* Recomp adapter */
#include "microphone.inc"

static int run(void)'''),
        ("""    case MIC_AUTO_START:
    case MIC_AUTO_ADJUST:
    case MIC_LIMITED_START:
    case MIC_LIMITED_ADJUST:""", """    case MIC_AUTO_START:
    case MIC_LIMITED_START:
        return black_mic_start(g_mic.first);
    case MIC_AUTO_ADJUST:
    case MIC_LIMITED_ADJUST:"""),
        ("    case MIC_LIMITED_STOP:", """    case MIC_LIMITED_STOP:
        black_mic_stop();"""),
        ("        g_mic.in_command = 1;", """        black_mic_rx.next = 1;
        g_mic.in_command = 1;"""),
        ("    if (!(data & SPI_END) || !g_mic.in_command)", """    if (g_mic.in_command && !(data & SPI_START))
        black_mic_payload(data);
    if (!(data & SPI_END) || !g_mic.in_command)"""),
        ("    g_mic.commands = 0;", """    black_mic_stop();
    g_mic.commands = 0;"""),
    ])

    # Keep ARM9 validation, FIFO sends and the real full-buffer callback.
    # MicWaitBusy is an ARM spin loop with no host body. Each matched PXI
    # send already services the ARM7 when restoring interrupts. If the
    # result is still pending, offer the host one explicit IRQ safe point.
    return r'''
    if src_path.replace("\\", "/").endswith("/src/game/arm9/mic.c"):
        source = "extern unsigned int bw_ds_addr_of(const void *);\nextern void bw_os_poll(void);\n" + source
        point = "MICResult MIC_StartAutoSampling(MICAutoParam *param)\n{"
        source = _need(source, point, """static MICResult black_mic_sync(MICResult issued)
{
    if (issued != MIC_RESULT_SUCCESS) return issued;
    if (mic_bss.micWork.lock) bw_os_poll();
    return mic_bss.micWork.lock ? MIC_RESULT_BUSY : mic_bss.micWork.result;
}

""" + point)
        for operation in ("MIC_StartAutoSamplingAsync(param, MicGetResultCallback, NULL)",
                          "MIC_StopAutoSamplingAsync(MicGetResultCallback, NULL)"):
            source = _need(source,
                "    mic_bss.micWork.result = " + operation + ";\n"
                "    if (mic_bss.micWork.result == MIC_RESULT_SUCCESS)\n"
                "    {\n        MicWaitBusy();\n    }\n    return mic_bss.micWork.result;",
                "    return black_mic_sync(" + operation + ");")
        # A DS address on the wire must not be a movable host pointer.
        source = _need(source, "((uptr)buf >> 16)", "(address >> 16)")
        source = _need(source, "((uptr)buf & 0xffff)", "(address & 0xffff)")
        point = "BOOL MicStartAutoSampling(void *buf, u32 size, u32 span, u8 flags)\n{"
        source = _need(source, point, point + "\n    u32 address = bw_ds_addr_of(buf);")
        source = _need(source, "return *(void **)0x02FFFF90;",
                       "return HW_MIC_LAST_ADDRESS ? bw_ds_ptr(HW_MIC_LAST_ADDRESS) : NULL;")
        source = _need(source, "return (void *)micWork;", "return &mic_bss.micWork;")
    if src_path.replace("\\", "/").endswith("/src/game/twl/micex.c"):
        source = "extern unsigned int bw_ds_addr_of(const void *);\n" + source
        source = _need(source, "MicexStartLimitedSampling((uptr)param->buffer,",
                       "MicexStartLimitedSampling(bw_ds_addr_of(param->buffer),")
'''

/* The native end of the Aletheia frame hooks. File descriptor zero is
 * one end of the socket pair inherited from the Lua host. The game has
 * no window, audio device, input polling thread, or independent clock. */
#include "host.h"
#include "transport.h"

static int read_block(char *p, u32 size)
{
    while (size) {
        ssize_t n = recv(STDIN_FILENO, p, size, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return 0;
        p += n;
        size -= (u32)n;
    }
    return 1;
}

u32 w2c_eidos_black_read(struct w2c_eidos *e, u32 offset, u32 size)
{
    BlackInput *input = host_ptr(offset, size);
    (void)e;
    if (!input || size != sizeof *input) return 0;
    black_socket(STDIN_FILENO);
    /* Reject an older controller before waiting on a different-sized
     * request. A quick reload may launch a newly installed executable. */
    if (!read_block((char *)input, 4) || input->protocol != BLACK_PROTOCOL) return 0;
    if (!read_block((char *)input + 4, size - BLACK_RADIO - 4) || input->radio_size > BLACK_RADIO) return 0;
    return read_block((char *)input->radio, input->radio_size);
}

static int send_block(u32 offset, u32 size)
{
    void *p = host_ptr(offset, size);
    return p && !black_write(STDIN_FILENO, p, size);
}

u32 w2c_eidos_black_frame(struct w2c_eidos *e, u32 info, u32 size,
                          u32 top, u32 bottom, u32 sound, u32 extra)
{
    const BlackFrame *f = host_ptr(info, size);
    (void)e;
    if (size != sizeof *f || !f || f->samples > BLACK_SAMPLES || f->extra > BLACK_EXTRA
        || (f->video && f->video != BLACK_SCREEN)) return 0;
    return send_block(info, size) && send_block(sound, 4 * f->samples)
        && (!f->video || (send_block(top, f->video) && send_block(bottom, f->video)))
        && (!f->extra || send_block(extra, f->extra));
}

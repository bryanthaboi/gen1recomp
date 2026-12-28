/* Included in g2d/hwcompose.c, after the register decoders. Use the
 * standard compositor and palette/OBJ plan even for a scrolling wipe.
 * The row records stay immutable while compose bands run in parallel. */
#include "scanline.h"

BlackRaster black_lcd[2];

void black_compose_rows(const G2dFrameDesc *, u32, u32, u32, u8 *,
                        const G2dFrameDesc *);

static void black_display(Engine *e, G2dFrameDesc *base, u8 *rgba)
{
    unsigned side = e->main ? 0u : 1u;
    BlackRaster *r = &black_lcd[side];
    if (!r->changed) {
        g2d_frame_compose_desc_scaled(base, SCREEN_W, SCREEN_H, e->scale, rgba);
        return;
    }

    static G2dFrameDesc frames[2][BLACK_LINES];
    static G2dWindows windows[2][BLACK_LINES];
    static G2dBlend blends[2][BLACK_LINES];
    static G2dBgLayer layers[2][BLACK_LINES][4];
    const u8 *io = e->io;
    for (unsigned y = 0; y < BLACK_LINES; ++y) {
        G2dFrameDesc *f = &frames[side][y];
        G2dBgLayer *bg = layers[side][y];
        *f = *base;
        e->io = r->io[y];
        build_windows(e, &windows[side][y]);
        build_blend(e, &blends[side][y]);
        f->windows = &windows[side][y];
        f->blend = &blends[side][y];
        for (u32 n = 0; n < 4; ++n) {
            bg[n] = base->bgs[n];
            bg[n].hofs = (reg16(e, REG_BG0HOFS + n * 4u) + g_shift_x) & 511;
            bg[n].vofs = (reg16(e, REG_BG0HOFS + n * 4u + 2u) + g_shift_y) & 511;
        }
        f->bgs = bg;
    }
    e->io = io;
    black_compose_rows(base, SCREEN_W, SCREEN_H, e->scale, rgba, frames[side]);
}

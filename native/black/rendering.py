"""Dual-screen display corrections for the pinned Eidos software renderer.

The original target keeps two precisions in the compositor. Palette output
is five bits per component. The 3D framebuffer has six, including when a
translucent 2D layer (for example the battle text panel) covers it.
"""

_PANEL = """/* Recomp adapter */
static u8 black_alpha_channel(u8 fg, u8 bg, u32 eva, u32 evb)
{
    u32 a = g_six_lut[0][fg], b = g_six_lut[1][bg];
    return g2d_c6to8((a * eva + b * evb + 8u) >> 4);
}

static void black_alpha_panel(const u8 *top, const u8 *below, const G2dBlend *blend, u8 *out)
{
    u32 eva = blend->eva > 16u ? 16u : blend->eva;
    u32 evb = blend->evb > 16u ? 16u : blend->evb;
    for (unsigned k = 0; k < 3u; ++k)
        out[k] = black_alpha_channel(top[k], below[k], eva, evb);
}

/* Field menu BLDY darkens the scene by 6/16. Matching all 64 input
 * levels requires rounding once, after multiplying the six-bit value. */
static u8 black_brightness_3d(u8 color, const G2dBlend *blend)
{
    u32 evy = blend->evy > 16u ? 16u : blend->evy;
    u32 dst = blend->effect == G2D_BLEND_BRIGHT_UP ? 63u : 0u;
    return g2d_c6to8((g_six_lut[1][color] * (16u - evy) + dst * evy + 8u) >> 4);
}

"""


def bg_edits():
    """Keep the per-pixel and the optimized row compositors in sync."""
    edits = [("static int blend_pixel(", _PANEL + "static int blend_pixel(")]
    # The semi-transparent OBJ branch and the normal alpha branch have
    # different indentation in blend_pixel. A return value of 1 selects
    # the six-bit output LUT in six_of().
    for indent in ("            ", "        "):
        old = f"\n{indent}g2d_blend_alpha(top, below, desc->blend->eva,"
        edits.append((old, f"""
{indent}if (n > 1 && stack[1].is_3d) {{
{indent}    black_alpha_panel(top, below, desc->blend, out);
{indent}    return 1;
{indent}}}""" + old))
    edits.append((
        "static u32 rp_alpha(u32 first, u32 second, u32 eva, u32 evb)\n{",
        """static u32 rp_alpha(u32 first, u32 second, u32 eva, u32 evb, int *six)
{
    if (*six) {
        u32 value = 0;
        for (u32 shift = 0; shift < 24u; shift += 8u) {
            u8 channel = black_alpha_channel((u8)(first >> shift), (u8)(second >> shift), eva, evb);
            value |= (u32)channel << shift;
        }
        return value;
    }"""))
    old = """        *is3d = 0;
        return rp_alpha(top, below, bl->eva > 16u ? 16u : bl->eva, bl->evb > 16u ? 16u : bl->evb);"""
    new = """        *is3d = has_below && (ba & RP_3D) != 0;
        return rp_alpha(top, below, bl->eva > 16u ? 16u : bl->eva, bl->evb > 16u ? 16u : bl->evb, is3d);"""
    for tail in ("    if (bl->effect == G2D_BLEND_NONE", "    *is3d = 0;\n    return rp_bright"):
        suffix = "\n    }\n" + tail
        edits.append((old + suffix, new + suffix))
    edits.extend([
        ("        g2d_blend_brightness(top,", """        if (top3d) {
            for (unsigned k = 0; k < 3u; ++k)
                out[k] = black_brightness_3d(top[k], desc->blend);
            return 1;
        }
        g2d_blend_brightness(top,"""),
        ("    *is3d = 0;\n    return rp_bright(", """    if (*is3d) {
        u32 value = 0;
        for (u32 shift = 0; shift < 24u; shift += 8u)
            value |= (u32)black_brightness_3d((u8)(top >> shift), bl) << shift;
        return value;
    }
    *is3d = 0;
    return rp_bright("""),
    ])
    return edits


_W_INTERP = """/* Keep W-buffered attributes in native units. Quantize the perspective
 * fraction once per edge crossing (9 bits), then per span (8 bits).
 * Dividing the five attributes independently at the end of the span
 * shifts the texels on the large sloping quads in the tower reveal. */
static void black_w_interp(ScreenV *out, const ScreenV *a, const ScreenV *b,
                           s32 n, s32 len, unsigned bits)
{
    s64 right = b->q * n;
    s64 sum = a->q * (len - n) + right;
    s64 weight = sum > 0 ? (right << bits) / sum : 0;
    out->q = lerp64(a->q, b->q, n, len);
    out->s = a->s + (((b->s - a->s) * weight) >> bits);
    out->t = a->t + (((b->t - a->t) * weight) >> bits);
    out->r = a->r + (((b->r - a->r) * weight) >> bits);
    out->g = a->g + (((b->g - a->g) * weight) >> bits);
    out->b = a->b + (((b->b - a->b) * weight) >> bits);
}

"""


def integrate(edit):
    edit("engine/g3d/raster.c", [
        ("static void interp(ScreenV *o,", _W_INTERP + "static void interp(ScreenV *o,"),
        ("        sv[i].q = div64(Q_ONE, w);", """        sv[i].q = div64(Q_ONE, w);
        if (t->wbuffer) {
            sv[i].s = in[i].s; sv[i].t = in[i].t;
            sv[i].r = in[i].r; sv[i].g = in[i].g; sv[i].b = in[i].b;
            continue;
        }"""),
        ("""                if (a->y <= b->y) {
                    interp(&cross[ncross++], a, b,""", """                if (t->wbuffer) {
                    const ScreenV *u = a->y <= b->y ? a : b;
                    const ScreenV *v = a->y <= b->y ? b : a;
                    ScreenV *edge = &cross[ncross++];
                    s32 n = yc - u->y, len = v->y - u->y;
                    s32 xhit = (s32)lerp64(u->x, v->x, n, len);
                    edge->x = ((xhit - SUB_HALF) & ~(SUB_ONE - 1)) + SUB_HALF;
                    black_w_interp(edge, u, v, n, len, 9);
                } else if (a->y <= b->y) {
                    interp(&cross[ncross++], a, b,"""),
        ("""            {
                /* the seven values a pixel reads,""", """            if (!t->wbuffer) {
                /* the seven values a pixel reads,"""),
        ("""                p.depth = (s32)span_step_value(&st[0]);""",
         """                if (t->wbuffer) {
                    black_w_interp(&p, L, R, xc - L->x, span, 8);
                    c.s = (s32)p.s; c.t = (s32)p.t;
                    c.r = (s32)p.r; c.g = (s32)p.g; c.b = (s32)p.b;
                } else {
                p.depth = (s32)span_step_value(&st[0]);"""),
        ("""                c.depth = p.depth;
                if (t->wbuffer) {""", """                c.depth = p.depth;
                }
                if (t->wbuffer) {"""),
        ("""                if (g3d_raster_selfcheck
                    && (c.r !=""", """                if (!t->wbuffer && g3d_raster_selfcheck
                    && (c.r !="""),
        # A clipped corner becomes a new vertex. Restore the low
        # fractional bits, just as on entry to the polygon clipper.
        ("    o->b = (s32)(a->b + ((s64)(b->b - a->b) * num) / den);",
         """    o->b = (s32)(a->b + ((s64)(b->b - a->b) * num) / den);
    o->r |= 7; o->g |= 7; o->b |= 7;"""),
        # Keep the existing high precision depth test. Its Z projection
        # centres on 0x4000, one table unit above the GX fog origin.
        # The clear plane and the W buffer already use register units.
        ("""        d = (u32)dd >> (t->wbuffer ? 9 : 8);""",
         """        d = (u32)dd >> (t->wbuffer ? 9 : 8);
        if (!t->wbuffer && d && (t->pflag[i] & G3D_PIX_OPAQUE))
            --d;"""),
        (""" * (by 9 for a w-buffered frame, whose depth is w in 20.12), and the colour
 * is blended on the 8-bit expansion.""",
         """ * (by 9 for a w-buffered frame, whose depth is w in 20.12).
 * Approximate the GX Z origin (0x3fff) at lookup. Converting after
 * interpolation preserves the renderer's depth ordering."""),
        ("""            px[0] = (u8)((fr * den + px[0] * (128u - den)) >> 7);
            px[1] = (u8)((fg * den + px[1] * (128u - den)) >> 7);
            px[2] = (u8)((fb * den + px[2] * (128u - den)) >> 7);""",
         """            /* GX fog mixes RGB666, truncating once. Blending the
             * expanded bytes first brightens the mist on snow and ice. */
            const u8 fog[3] = { fr, fg, fb };
            for (unsigned k = 0; k < 3; ++k) {
                u32 v = ((fog[k] >> 2) * den + (px[k] >> 2) * (128u - den)) >> 7;
                px[k] = (u8)((v << 2) | (v >> 4));
            }"""),
        # GX interpolates vertex colour in 6.3 fixed point. Expanding to
        # host bytes before interpolation biases the gradients on walls,
        # floors and other large, shaded polygons.
        ("        in[i].r = v[i].r; in[i].g = v[i].g; in[i].b = v[i].b;",
         """        in[i].r = ((v[i].r >> 2) << 3) | 7;
        in[i].g = ((v[i].g >> 2) << 3) | 7;
        in[i].b = ((v[i].b >> 2) << 3) | 7;"""),
        ("                if (c.r < 0) { c.r = 0; }",
         """                /* Drop the three fractional bits only after the
                 * perspective divide, before texture modulation. */
                c.r = (c.r >> 3) * 255 / 63;
                c.g = (c.g >> 3) * 255 / 63;
                c.b = (c.b >> 3) * 255 / 63;
                if (c.r < 0) { c.r = 0; }"""),
        # A polygon boundary and a texture's transparent cutout are
        # different. Only the former needs an underlying sample for GX
        # edge marking. Keep the unmodified colour on fully covered ends
        # until the edge pass has compared their polygon IDs and depths.
        ("""            t->cov[o] = (u8)cov5;
            if (cov5 < 31u) {""",
         """            t->cov[o] = (u8)(cov5 > 31u ? 31u : cov5);
            if (t->aa && cov5 <= 31u) {"""),
        ("""                cov = 31u;
                if (t->aa && a5 >= 31u && (x == x0 || x == x1)) {""",
         """                /* 32 is an interior sample. Use the actual polygon
                 * bounds here, never a worker's clipped row range. */
                cov = (x == x0 || x == x1 || yc == ymin || yc + SUB_ONE == ymax) ? 31u : 32u;
                if (t->aa && a5 >= 31u && (x == x0 || x == x1)) {"""),
        ("""            if ((t->pflag[o] & G3D_PIX_OPAQUE) == 0) {""",
         """            if ((t->pflag[o] & G3D_PIX_OPAQUE) == 0
                || (t->aa && !(t->pflag[o] & G3D_PIX_EDGE))) {"""),
        ("""        if (mark[x]) {
            g3d_bgr555""", """        if (mark[x]) {
            /* With anti-aliasing enabled a marked edge contributes
             * 17/32 of its colour, even on a fully covered span end. */
            if (t->aa) t->cov[x] = 16u;
            g3d_bgr555"""),
        ("                px[k] = (u8)((px[k] * (c + 1u) + un[k] * (31u - c)) >> 5);",
         """                u32 v = ((px[k] >> 2) * (c + 1u) + (un[k] >> 2) * (31u - c)) >> 5;
                px[k] = (u8)((v << 2) | (v >> 4));"""),
        ("            clip_lerp(&out[m++], a, b, da, da - db);",
         """            /* Neighbouring faces traverse their shared edge in
             * opposite directions. Always start at the outside vertex so
             * integer division puts both intersections at the same pixel.
             * This keeps the battle platforms closed at the screen rim. */
            if (ia)
                clip_lerp(&out[m++], b, a, db, db - da);
            else
                clip_lerp(&out[m++], a, b, da, da - db);"""),
        ("""        px[0] = (u8)((col[0] * alpha5 + px[0] * (31u - alpha5)) / 31u);
        px[1] = (u8)((col[1] * alpha5 + px[1] * (31u - alpha5)) / 31u);
        px[2] = (u8)((col[2] * alpha5 + px[2] * (31u - alpha5)) / 31u);""",
         """        /* Recomp adapter */
        /* Blend GX fragments at six bits, in thirty-seconds. In
         * particular a shadow with alpha 15 contributes exactly half. */
        for (unsigned k = 0; k < 3; ++k) {
            u32 v = ((col[k] >> 2) * (alpha5 + 1u) + (px[k] >> 2) * (31u - alpha5)) >> 5;
            px[k] = (u8)((v << 2) | (v >> 4));
        }"""),
        ("""        sv[i].x = (s32)(div64((s64)in[i].x * hx, w) + hx);
        sv[i].y = (s32)(hy - div64((s64)in[i].y * hy, w));""",
         """        if (t->width == 256u && t->height == 192u) {
            /* Quantize AFTER adding the viewport origin, including for
             * negative clip coordinates. The scanline loop samples at
             * SUB_HALF, so place DS integer vertices on that lattice. */
            s64 x = div64((w + in[i].x) * hx, w);
            s64 y = div64((w - in[i].y) * hy, w);
            sv[i].x = ((s32)x & ~(SUB_ONE - 1)) + SUB_HALF;
            sv[i].y = ((s32)y & ~(SUB_ONE - 1)) + SUB_HALF;
        } else {
            sv[i].x = (s32)(div64((s64)in[i].x * hx, w) + hx);
            sv[i].y = (s32)(hy - div64((s64)in[i].y * hy, w));
        }"""),
    ])

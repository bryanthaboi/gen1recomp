/* The console runs a horizontal blank interrupt after each visible
 * scanline. Aletheia uses it for wipe masks, per-row blending and scroll.
 * The display engines share the interrupt but have separate registers. */
#ifndef BLACK_SCANLINE_H
#define BLACK_SCANLINE_H

enum { BLACK_LINES = 192, BLACK_DISPLAY_BYTES = 0x56 };
typedef struct {
    unsigned char io[BLACK_LINES][BLACK_DISPLAY_BYTES];
    unsigned changed;
} BlackRaster;

extern BlackRaster black_lcd[2];

#endif

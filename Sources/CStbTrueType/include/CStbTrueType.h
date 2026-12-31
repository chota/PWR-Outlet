#ifndef C_STB_TRUETYPE_H
#define C_STB_TRUETYPE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct OutletFont OutletFont;

OutletFont *outlet_font_create(const uint8_t *data, int length);
void outlet_font_destroy(OutletFont *font);

/// Pixel scale for a desired em height in pixels.
float outlet_font_scale_for_pixel_height(OutletFont *font, float pixel_height);

int outlet_font_glyph_index(OutletFont *font, int codepoint);

/// Horizontal advance in pixels at the given scale.
float outlet_font_advance(OutletFont *font, int codepoint, float scale);

/// Rasterize one codepoint into an 8-bit coverage bitmap.
/// Returns 1 on success. Caller must free *bitmap with outlet_bitmap_free.
int outlet_font_rasterize(
    OutletFont *font,
    int codepoint,
    float scale,
    uint8_t **bitmap,
    int *width,
    int *height,
    int *xoff,
    int *yoff,
    float *advance
);

void outlet_bitmap_free(uint8_t *bitmap);

void outlet_font_vmetrics(OutletFont *font, float scale, float *ascent, float *descent, float *line_gap);

#ifdef __cplusplus
}
#endif

#endif

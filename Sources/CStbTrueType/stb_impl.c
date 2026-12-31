#include "CStbTrueType.h"

#define STB_TRUETYPE_IMPLEMENTATION
#define STBTT_STATIC
#include "stb_truetype.h"

#include <stdlib.h>
#include <string.h>

struct OutletFont {
    unsigned char *data;
    int length;
    stbtt_fontinfo info;
};

OutletFont *outlet_font_create(const uint8_t *data, int length) {
    if (data == NULL || length <= 0) {
        return NULL;
    }
    OutletFont *font = (OutletFont *)calloc(1, sizeof(OutletFont));
    if (font == NULL) {
        return NULL;
    }
    font->data = (unsigned char *)malloc((size_t)length);
    if (font->data == NULL) {
        free(font);
        return NULL;
    }
    memcpy(font->data, data, (size_t)length);
    font->length = length;
    int offset = stbtt_GetFontOffsetForIndex(font->data, 0);
    if (offset < 0 || !stbtt_InitFont(&font->info, font->data, offset)) {
        free(font->data);
        free(font);
        return NULL;
    }
    return font;
}

void outlet_font_destroy(OutletFont *font) {
    if (font == NULL) {
        return;
    }
    free(font->data);
    free(font);
}

float outlet_font_scale_for_pixel_height(OutletFont *font, float pixel_height) {
    return stbtt_ScaleForPixelHeight(&font->info, pixel_height);
}

int outlet_font_glyph_index(OutletFont *font, int codepoint) {
    return stbtt_FindGlyphIndex(&font->info, codepoint);
}

float outlet_font_advance(OutletFont *font, int codepoint, float scale) {
    int advance = 0;
    int lsb = 0;
    stbtt_GetCodepointHMetrics(&font->info, codepoint, &advance, &lsb);
    return (float)advance * scale;
}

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
) {
    if (font == NULL || bitmap == NULL) {
        return 0;
    }
    int w = 0;
    int h = 0;
    int xo = 0;
    int yo = 0;
    unsigned char *bmp = stbtt_GetCodepointBitmap(&font->info, 0, scale, codepoint, &w, &h, &xo, &yo);
    int adv = 0;
    int lsb = 0;
    stbtt_GetCodepointHMetrics(&font->info, codepoint, &adv, &lsb);
    *bitmap = bmp;
    *width = w;
    *height = h;
    *xoff = xo;
    *yoff = yo;
    *advance = (float)adv * scale;
    return 1;
}

void outlet_bitmap_free(uint8_t *bitmap) {
    if (bitmap != NULL) {
        stbtt_FreeBitmap(bitmap, NULL);
    }
}

void outlet_font_vmetrics(OutletFont *font, float scale, float *ascent, float *descent, float *line_gap) {
    int a = 0;
    int d = 0;
    int g = 0;
    stbtt_GetFontVMetrics(&font->info, &a, &d, &g);
    if (ascent) {
        *ascent = (float)a * scale;
    }
    if (descent) {
        *descent = (float)d * scale;
    }
    if (line_gap) {
        *line_gap = (float)g * scale;
    }
}

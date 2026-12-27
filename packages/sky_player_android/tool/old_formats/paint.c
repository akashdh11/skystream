#include "old_formats.h"

#include <string.h>

#include <libavutil/common.h>
#include <libavutil/pixdesc.h>

// Beyond this a film isn't from the time of PAL and NTSC.
#define SD_HEIGHT 576
#define SD_WIDTH 1024

int sky_is_bt709(const AVFrame *picture) {
    switch (picture->colorspace) {
        case AVCOL_SPC_BT709:
            return 1;
        case AVCOL_SPC_BT470BG:
        case AVCOL_SPC_SMPTE170M:
        case AVCOL_SPC_FCC:
            return 0;
        default:
            return picture->height > SD_HEIGHT || picture->width > SD_WIDTH;
    }
}

int sky_is_full_range(const AVFrame *picture) {
    return picture->color_range == AVCOL_RANGE_JPEG || picture->format == AV_PIX_FMT_YUVJ420P ||
           picture->format == AV_PIX_FMT_YUVJ422P || picture->format == AV_PIX_FMT_YUVJ444P;
}

static int chroma_stride(int stride) {
    return FFALIGN(stride / 2, 16);
}

int64_t sky_yv12_size(int stride, int height) {
    return (int64_t) stride * height + 2 * (int64_t) chroma_stride(stride) * ((height + 1) / 2);
}

static void shifts(const AVFrame *picture, int *x, int *y) {
    const AVPixFmtDescriptor *format = av_pix_fmt_desc_get(picture->format);
    *x = format->log2_chroma_w;
    *y = format->log2_chroma_h;
}

// What makes numbers of BT.601 with limited range out of others, times 8192: how much of each of a film's Y, U and V goes
// into each of the new ones.
typedef struct Change {
    int y, u_in_y, v_in_y, u, v_in_u, u_in_v, v;
} Change;

static const Change FROM_BT709 = {8192, 814, 1570, 8109, -906, -594, 8056};
static const Change FROM_BT601_FULL = {7035, 0, 0, 7196, 0, 0, 7196};
static const Change FROM_BT709_FULL = {7035, 715, 1379, 7123, -796, -521, 7077};

// One line of colour, `count` of each. `add` takes what it adds to the light of the pixels, two for each.
static void change_colour(const Change *c, const uint8_t *restrict u, const uint8_t *restrict v, int count,
                          uint8_t *restrict u_out, uint8_t *restrict v_out, int16_t *restrict add) {
    int16_t half[SKY_MAX_SIDE / 2];
    for (int x = 0; x < count; x++) {
        const int blue = u[x] - 128, red = v[x] - 128;
        half[x] = (c->u_in_y * blue + c->v_in_y * red + (1 << 12)) >> 13;
        u_out[x] = av_clip_uint8((c->u * blue + c->v_in_u * red + (128 << 13) + (1 << 12)) >> 13);
        v_out[x] = av_clip_uint8((c->u_in_v * blue + c->v * red + (128 << 13) + (1 << 12)) >> 13);
    }
    for (int x = 0; x < count; x++) add[2 * x] = add[2 * x + 1] = half[x];
    add[2 * count] = count ? half[count - 1] : 0; // For the last pixel of an odd number.
}

static void change_light(const uint8_t *restrict from, uint8_t *restrict to, int count, int full, const int16_t *restrict add) {
    if (full) {
        for (int x = 0; x < count; x++) to[x] = av_clip_uint8(((from[x] * FROM_BT601_FULL.y + (1 << 12)) >> 13) + 16 + add[x]);
    } else {
        for (int x = 0; x < count; x++) to[x] = av_clip_uint8((int16_t) (from[x] + add[x]));
    }
}

void sky_paint_yv12(const AVFrame *picture, uint8_t *out, int width, int height, int stride) {
    const int columns = FFMIN(FFMIN3(width, picture->width, stride), SKY_MAX_SIDE);
    const int rows = FFMIN(height, picture->height);
    const int full = sky_is_full_range(picture), bt709 = sky_is_bt709(picture);
    const Change *change = bt709 ? (full ? &FROM_BT709_FULL : &FROM_BT709) : full ? &FROM_BT601_FULL : NULL;

    int shift_x, shift_y;
    shifts(picture, &shift_x, &shift_y);
    const int lines = chroma_stride(stride), half_columns = columns / 2;
    uint8_t *vs = out + (ptrdiff_t) stride * height; // V comes first.
    uint8_t *us = vs + (ptrdiff_t) lines * ((height + 1) / 2);
    uint8_t fewer_u[SKY_MAX_SIDE / 2], fewer_v[SKY_MAX_SIDE / 2];
    int16_t add[SKY_MAX_SIDE + 1];
    for (int y = 0; y < rows; y++) {
        const uint8_t *light = picture->data[0] + (ptrdiff_t) y * picture->linesize[0];
        uint8_t *to = out + (ptrdiff_t) y * stride;
        if (y % 2 == 0) {
            const uint8_t *u = picture->data[1] + (ptrdiff_t) (y >> shift_y) * picture->linesize[1];
            const uint8_t *v = picture->data[2] + (ptrdiff_t) (y >> shift_y) * picture->linesize[2];
            uint8_t *u_to = us + (ptrdiff_t) (y / 2) * lines, *v_to = vs + (ptrdiff_t) (y / 2) * lines;
            // YV12 has a quarter of the colour. Where the film has more, every second sample is left out.
            if (!shift_x) {
                for (int x = 0; x < half_columns; x++) fewer_u[x] = u[2 * x], fewer_v[x] = v[2 * x];
                u = fewer_u;
                v = fewer_v;
            }
            if (change) {
                change_colour(change, u, v, half_columns, u_to, v_to, add);
            } else {
                memcpy(u_to, u, half_columns);
                memcpy(v_to, v, half_columns);
            }
        }
        if (change) {
            change_light(light, to, columns, full, add);
        } else {
            memcpy(to, light, columns);
        }
    }
}

// How much of each goes into red, green and blue, times 8192.
typedef struct Matrix {
    int y, v_red, u_green, v_green, u_blue;
} Matrix;

static const Matrix BT601 = {9539, 13075, -3209, -6660, 16525};
static const Matrix BT709 = {9539, 14686, -1747, -4366, 17305};
static const Matrix BT601_FULL = {8192, 11485, -2819, -5850, 14516};
static const Matrix BT709_FULL = {8192, 12901, -1535, -3835, 15201};

void sky_paint_rgba(const AVFrame *picture, uint8_t *out, int width, int height, int stride) {
    const int full = sky_is_full_range(picture);
    const Matrix m = sky_is_bt709(picture) ? (full ? BT709_FULL : BT709) : (full ? BT601_FULL : BT601);
    const int columns = FFMIN(FFMIN3(width, picture->width, stride), SKY_MAX_SIDE);
    const int rows = FFMIN(height, picture->height);
    const int black = full ? 0 : 16;
    int shift_x, shift_y;
    shifts(picture, &shift_x, &shift_y);

    // What the colour adds, for each pixel of a line. Apart from the brightness the compiler can do many at once.
    int red[SKY_MAX_SIDE + 1], green[SKY_MAX_SIDE + 1], blue[SKY_MAX_SIDE + 1];
    int done = -1;
    for (int row = 0; row < rows; row++) {
        const int colour_row = row >> shift_y;
        if (colour_row != done) {
            const uint8_t *us = picture->data[1] + (ptrdiff_t) colour_row * picture->linesize[1];
            const uint8_t *vs = picture->data[2] + (ptrdiff_t) colour_row * picture->linesize[2];
            for (int x = 0; x < columns; x += 1 + shift_x) {
                const int u = us[x >> shift_x] - 128, v = vs[x >> shift_x] - 128;
                red[x] = red[x + shift_x] = m.v_red * v;
                green[x] = green[x + shift_x] = m.u_green * u + m.v_green * v;
                blue[x] = blue[x + shift_x] = m.u_blue * u;
            }
            done = colour_row;
        }
        const uint8_t *from = picture->data[0] + (ptrdiff_t) row * picture->linesize[0];
        uint8_t *to = out + (ptrdiff_t) row * stride * 4;
        for (int x = 0; x < columns; x++) {
            const int light = m.y * (from[x] - black) + (1 << 12);
            to[4 * x] = av_clip_uint8((light + red[x]) >> 13);
            to[4 * x + 1] = av_clip_uint8((light + green[x]) >> 13);
            to[4 * x + 2] = av_clip_uint8((light + blue[x]) >> 13);
            to[4 * x + 3] = 255;
        }
    }
}

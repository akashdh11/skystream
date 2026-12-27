// Whether a picture has the same colours in both forms that paint.c writes: RGBA, where it does the sum itself, and YV12,
// where Android does it, and takes the numbers for those of BT.601 with limited range. broken.sh builds and runs it.
#include "old_formats.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Each step rounds, and half a number of colour is one of blue.
#define ALLOWED 3

static AVFrame *picture_of(int format, int width, int height, int space, int range) {
    AVFrame *picture = av_frame_alloc();
    picture->format = format;
    picture->width = width;
    picture->height = height;
    picture->colorspace = space;
    picture->color_range = range;
    if (av_frame_get_buffer(picture, 0) < 0) abort();
    return picture;
}

// What Android makes of the YV12 picture in `yv12`.
static void shown(const uint8_t *yv12, uint8_t *rgba, int width, int height, int stride) {
    AVFrame *picture = av_frame_alloc();
    const int lines = FFALIGN(stride / 2, 16);
    picture->format = AV_PIX_FMT_YUV420P;
    picture->width = width;
    picture->height = height;
    picture->colorspace = AVCOL_SPC_BT470BG;
    picture->color_range = AVCOL_RANGE_MPEG;
    picture->data[0] = (uint8_t *) yv12;
    picture->data[2] = picture->data[0] + stride * height;
    picture->data[1] = picture->data[2] + lines * ((height + 1) / 2);
    picture->linesize[0] = stride;
    picture->linesize[1] = picture->linesize[2] = lines;
    sky_paint_rgba(picture, rgba, width, height, width);
    av_frame_free(&picture);
}

// How far the two forms are apart at most, over pictures of random points. Colours that no screen can show are left out: YV12
// has no number for some of them. The colour changes with each block of 2 times 2, so that nothing is lost where YV12 has
// less of it than the film.
static int apart(int format, int space, int range) {
    enum { WIDTH = 34, HEIGHT = 18, STRIDE = 48, PICTURES = 4000 };
    AVFrame *picture = picture_of(format, WIDTH, HEIGHT, space, range);
    const int wide = format == AV_PIX_FMT_YUV444P, high = format != AV_PIX_FMT_YUV420P;
    uint8_t yv12[STRIDE * HEIGHT * 2], direct[WIDTH * HEIGHT * 4], through[WIDTH * HEIGHT * 4];
    int most = 0;
    for (int n = 0; n < PICTURES; n++) {
        for (int y = 0; y < HEIGHT; y++) {
            for (int x = 0; x < WIDTH; x++) picture->data[0][y * picture->linesize[0] + x] = rand() >> 8;
        }
        for (int i = 1; i <= 2; i++) {
            for (int y = 0; y < HEIGHT / 2; y++) {
                for (int x = 0; x < WIDTH / 2; x++) {
                    const uint8_t colour = rand() >> 8;
                    for (int j = 0; j < 1 << high; j++) {
                        uint8_t *line = picture->data[i] + ((y << high) + j) * picture->linesize[i];
                        memset(line + (x << wide), colour, 1 << wide);
                    }
                }
            }
        }
        sky_paint_rgba(picture, direct, WIDTH, HEIGHT, WIDTH);
        sky_paint_yv12(picture, yv12, WIDTH, HEIGHT, STRIDE);
        shown(yv12, through, WIDTH, HEIGHT, STRIDE);
        for (int i = 0; i < WIDTH * HEIGHT * 4; i += 4) {
            const uint8_t *a = direct + i, *b = through + i;
            if (!a[0] || !a[1] || !a[2] || a[0] == 255 || a[1] == 255 || a[2] == 255) continue;
            for (int j = 0; j < 3; j++) most = FFMAX(most, abs(a[j] - b[j]));
        }
    }
    av_frame_free(&picture);
    return most;
}

// Pictures and buffers of any size, each in memory that ends where it does. A sanitizer looks on.
static void stay_inside(int format, int space, int range) {
    for (int n = 0; n < 3000; n++) {
        AVFrame *picture = picture_of(format, 2 + rand() % 70, 2 + rand() % 40, space, range);
        for (int i = 0; i < 3; i++) {
            const int high = i && format == AV_PIX_FMT_YUV420P ? (picture->height + 1) / 2 : picture->height;
            memset(picture->data[i], rand() >> 8, (size_t) picture->linesize[i] * high);
        }
        const int width = rand() % 2 ? picture->width : 2 + rand() % 90, height = rand() % 2 ? picture->height : 2 + rand() % 50;
        const int stride = FFALIGN(width, 16 << rand() % 3);
        uint8_t *yv12 = malloc(sky_yv12_size(stride, height)), *rgba = malloc((size_t) stride * height * 4);
        sky_paint_yv12(picture, yv12, width, height, stride);
        sky_paint_rgba(picture, rgba, width, height, stride);
        free(yv12);
        free(rgba);
        av_frame_free(&picture);
    }
}

int main(void) {
    static const int formats[] = {AV_PIX_FMT_YUV420P, AV_PIX_FMT_YUV422P, AV_PIX_FMT_YUV444P};
    static const int spaces[] = {AVCOL_SPC_SMPTE170M, AVCOL_SPC_BT709};
    static const int ranges[] = {AVCOL_RANGE_MPEG, AVCOL_RANGE_JPEG};
    int code = 0;
    for (int i = 0; i < 12; i++) {
        const int most = apart(formats[i / 4], spaces[i / 2 % 2], ranges[i % 2]);
        printf("%s, %s, %s range: %d apart at most\n", (const char *[]) {"4:2:0", "4:2:2", "4:4:4"}[i / 4],
               i / 2 % 2 ? "BT.709" : "BT.601", i % 2 ? "full" : "limited", most);
        if (most > ALLOWED) code = 1;
        stay_inside(formats[i / 4], spaces[i / 2 % 2], ranges[i % 2]);
    }
    return code;
}

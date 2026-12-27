#include "old_formats.h"

#include <string.h>

#include <libavfilter/bwdifdsp.h>
#include <libavutil/buffer.h>
#include <libavutil/common.h>
#include <libavutil/imgutils.h>
#include <libavutil/mem.h>
#include <libavutil/pixdesc.h>

// FFmpeg's bwdif has fast code that writes whole blocks of 16 where the lines have the room.
#define ALIGN 64

struct SkyDeinterlacer {
    BWDIFDSPContext lines;
    // A film needs the same room again and again, and Android takes a while to find some.
    AVBufferPool *pool;
    size_t pool_size;
};

SkyDeinterlacer *sky_deinterlacer(void) {
    SkyDeinterlacer *deinterlacer = av_mallocz(sizeof(*deinterlacer));
    if (deinterlacer) ff_bwdif_init_filter_line(&deinterlacer->lines, 8);
    return deinterlacer;
}

void sky_deinterlacer_free(SkyDeinterlacer **deinterlacer) {
    // Pictures that are still out there keep what they need of it.
    if (*deinterlacer) av_buffer_pool_uninit(&(*deinterlacer)->pool);
    av_freep(deinterlacer);
}

static AVBufferRef *room_for(SkyDeinterlacer *deinterlacer, size_t size) {
    if (!deinterlacer->pool || deinterlacer->pool_size != size) {
        av_buffer_pool_uninit(&deinterlacer->pool);
        deinterlacer->pool = av_buffer_pool_init(size, NULL);
        deinterlacer->pool_size = size;
    }
    return deinterlacer->pool ? av_buffer_pool_get(deinterlacer->pool) : NULL;
}

// A picture with all that is said of `now`, and nothing painted yet.
static AVFrame *empty_like(SkyDeinterlacer *deinterlacer, const AVFrame *now) {
    AVFrame *made = av_frame_alloc();
    if (!made) return NULL;
    made->format = now->format;
    made->width = now->width;
    made->height = now->height;
    if (av_frame_copy_props(made, now) < 0) goto failed;
    if (av_image_fill_linesizes(made->linesize, now->format, FFALIGN(now->width, ALIGN)) < 0) goto failed;

    const ptrdiff_t strides[4] = {made->linesize[0], made->linesize[1], made->linesize[2], made->linesize[3]};
    size_t sizes[4], size = 0;
    if (av_image_fill_plane_sizes(sizes, now->format, now->height, strides) < 0) goto failed;
    for (int i = 0; i < 4; i++) size += sizes[i];
    made->buf[0] = room_for(deinterlacer, size);
    if (!made->buf[0]) goto failed;
    if (av_image_fill_pointers(made->data, now->format, now->height, made->buf[0]->data, made->linesize) < 0) goto failed;
    made->flags &= ~(AV_FRAME_FLAG_INTERLACED | AV_FRAME_FLAG_TOP_FIELD_FIRST);
    return made;

failed:
    av_frame_free(&made);
    return NULL;
}

static int is_alike(const AVFrame *one, const AVFrame *other) {
    return one && one->width == other->width && one->height == other->height && one->format == other->format &&
           one->linesize[0] == other->linesize[0] && one->linesize[1] == other->linesize[1] &&
           one->linesize[2] == other->linesize[2];
}

// The loop of FFmpeg's vf_bwdif.c, for its mode "send_frame": the lines of the first moment stay, and those of the second
// are made anew.
static void fill(const BWDIFDSPContext *lines, uint8_t *out, int out_stride, const uint8_t *before, const uint8_t *now,
                 const uint8_t *after, int stride, int width, int height, int top_first) {
    for (int y = 0; y < height; y++) {
        const ptrdiff_t at = (ptrdiff_t) y * stride;
        uint8_t *line = out + (ptrdiff_t) y * out_stride;
        const int below = y + 1 < height ? stride : -stride, above = y > 0 ? -stride : stride;
        if (y % 2 != top_first) {
            memcpy(line, now + at, width);
        } else if (!before) {
            lines->filter_intra(line, now + at, width, below, above, y + 3 < height ? 3 * stride : -stride,
                                y > 2 ? -3 * stride : stride, 1, 255);
        } else if (y < 4 || y + 5 > height) {
            lines->filter_edge(line, before + at, now + at, after + at, width, below, above, 2 * stride, -2 * stride, 1, 255,
                               y >= 2 && y + 3 <= height);
        } else if (lines->filter_line3 && y + 6 < height) {
            // Three at once, of which the middle one stays.
            lines->filter_line3(line, out_stride, before + at, now + at, after + at, stride, width, 1, 255);
            y += 2;
        } else {
            lines->filter_line(line, before + at, now + at, after + at, width, stride, -stride, 2 * stride, -2 * stride,
                               3 * stride, -3 * stride, 4 * stride, -4 * stride, 1, 255);
        }
    }
}

AVFrame *sky_deinterlace(SkyDeinterlacer *deinterlacer, const AVFrame *before, const AVFrame *now, const AVFrame *after) {
    const AVPixFmtDescriptor *form = av_pix_fmt_desc_get(now->format);
    const int chroma_width = AV_CEIL_RSHIFT(now->width, form->log2_chroma_w);
    const int chroma_height = AV_CEIL_RSHIFT(now->height, form->log2_chroma_h);
    if (chroma_width < 3 || chroma_height < 4 || now->linesize[0] < now->width || now->linesize[1] < chroma_width ||
        now->linesize[2] < chroma_width) {
        return NULL;
    }
    AVFrame *made = empty_like(deinterlacer, now);
    if (!made) return NULL;
    // What moves is seen only by both neighbours. The first picture after a jump, for one, is made from its own lines.
    const int has_both = is_alike(before, now) && is_alike(after, now);
    for (int i = 0; i < 3; i++) {
        fill(&deinterlacer->lines, made->data[i], made->linesize[i], has_both ? before->data[i] : NULL, now->data[i],
             has_both ? after->data[i] : NULL, now->linesize[i], i ? chroma_width : now->width,
             i ? chroma_height : now->height, !!(now->flags & AV_FRAME_FLAG_TOP_FIELD_FIRST));
    }
    return made;
}

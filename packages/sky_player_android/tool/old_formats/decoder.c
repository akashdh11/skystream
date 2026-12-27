#include "old_formats.h"

#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavutil/mathematics.h>
#include <libavutil/mem.h>
#include <libavutil/pixdesc.h>

#define MAX_EXTRA (1 << 16)
#define MAX_PACKET (1 << 24)
// Pictures that came before anybody asked. One packet seldom gives more than one.
#define MAX_WAITING 4
#define MAX_ERRORS 32
#define SECOND_US 1000000

struct SkyDecoder {
    AVCodecContext *codec;
    AVPacket *packet;
    AVFrame *waiting[MAX_WAITING];
    int waiting_count;
    int decode_order;
    int ends;
    int errors_at_end;
    int64_t last_us, step_us;

    SkyDeinterlacer *deinterlacer; // None where interlaced pictures are wanted as they are.
    int has_laced;                 // Whether there was an interlaced picture at all.
    AVFrame *laced;                // One that waits for the picture after it.
    AVFrame *before;               // The one before that, or before the next.
    AVFrame *behind;               // One that has nothing to wait for, but comes after `laced`.
};

static int size_is_fine(int width, int height) {
    return width >= 2 && height >= 2 && width <= SKY_MAX_SIDE && height <= SKY_MAX_SIDE &&
           (int64_t) width * height <= SKY_MAX_PIXELS;
}

static int format_is_fine(int format) {
    switch (format) {
        case AV_PIX_FMT_YUV420P:
        case AV_PIX_FMT_YUVJ420P:
        case AV_PIX_FMT_YUV422P:
        case AV_PIX_FMT_YUVJ422P:
        case AV_PIX_FMT_YUV444P:
        case AV_PIX_FMT_YUVJ444P:
            return 1;
        default:
            return 0;
    }
}

SkyDecoder *sky_open(const SkyStream *stream) {
    const AVCodec *codec = avcodec_find_decoder_by_name(stream->codec);
    // None at all is fine: most of these formats say their size in the stream itself.
    const int no_size = !stream->width && !stream->height;
    if (!codec || stream->extra_size < 0 || stream->extra_size > MAX_EXTRA) return NULL;
    if (!no_size && !size_is_fine(stream->width, stream->height)) return NULL;

    // Whatever these say is about the file, and nobody would read it.
    av_log_set_level(AV_LOG_QUIET);
    av_max_alloc(SKY_MAX_ALLOCATION);

    SkyDecoder *decoder = av_mallocz(sizeof(*decoder));
    if (!decoder) return NULL;
    decoder->decode_order = stream->decode_order;
    decoder->last_us = AV_NOPTS_VALUE;
    decoder->step_us = SECOND_US / 25;
    decoder->packet = av_packet_alloc();
    if (!stream->keep_lines) decoder->deinterlacer = sky_deinterlacer();
    AVCodecContext *context = decoder->codec = avcodec_alloc_context3(codec);
    if (!decoder->packet || !context || (!stream->keep_lines && !decoder->deinterlacer)) goto failed;

    context->max_pixels = SKY_MAX_PIXELS;
    context->codec_tag = stream->tag;
    context->width = context->coded_width = stream->width;
    context->height = context->coded_height = stream->height;
    context->pkt_timebase = (AVRational){1, SECOND_US};
    context->thread_count = av_clip(stream->threads, 1, 3);
    // By slices where the format has them: by pictures it would hold more of these, and answer later.
    context->thread_type = codec->capabilities & AV_CODEC_CAP_SLICE_THREADS ? FF_THREAD_SLICE : FF_THREAD_FRAME;
    if (stream->extra_size > 0) {
        context->extradata = av_mallocz(stream->extra_size + AV_INPUT_BUFFER_PADDING_SIZE);
        if (!context->extradata) goto failed;
        memcpy(context->extradata, stream->extra, stream->extra_size);
        context->extradata_size = stream->extra_size;
    }
    if (avcodec_open2(context, codec, NULL) < 0) goto failed;
    return decoder;

failed:
    sky_close(decoder);
    return NULL;
}

static int result_of(int error) {
    // A decoder has many words for a packet that makes no sense. Only without memory is there no sense in going on.
    return error == AVERROR(ENOMEM) ? SKY_FAILED : SKY_BAD_DATA;
}

static int receive(SkyDecoder *decoder, AVFrame **picture) {
    AVFrame *frame = av_frame_alloc();
    if (!frame) return SKY_FAILED;
    const int error = avcodec_receive_frame(decoder->codec, frame);
    if (!error) {
        *picture = frame;
        return SKY_OK;
    }
    av_frame_free(&frame);
    if (error == AVERROR(EAGAIN)) return SKY_AGAIN;
    if (error == AVERROR_EOF) return SKY_END;
    return result_of(error);
}

static void take_first(SkyDecoder *decoder, AVFrame **picture) {
    *picture = decoder->waiting[0];
    decoder->waiting_count--;
    memmove(decoder->waiting, decoder->waiting + 1, decoder->waiting_count * sizeof(*decoder->waiting));
}

int sky_send(SkyDecoder *decoder, const uint8_t *data, int size, int64_t time_us) {
    // FFmpeg would take an empty packet for the end.
    if (data && (size <= 0 || size > MAX_PACKET)) return SKY_BAD_DATA;
    if (!data) decoder->ends = 1;

    AVPacket *packet = decoder->packet;
    packet->data = (uint8_t *) data; // It isn't written to: FFmpeg copies it, with the room behind it that it needs.
    packet->size = data ? size : 0;
    packet->pts = decoder->decode_order ? AV_NOPTS_VALUE : time_us;
    packet->dts = decoder->decode_order ? time_us : AV_NOPTS_VALUE;
    int error = avcodec_send_packet(decoder->codec, packet);
    for (int tries = 0; error == AVERROR(EAGAIN) && tries < MAX_ERRORS; tries++) {
        // It takes nothing before somebody has taken a picture from it.
        AVFrame *picture = NULL;
        const int result = receive(decoder, &picture);
        if (result == SKY_FAILED) {
            error = AVERROR(ENOMEM);
            break;
        }
        if (picture) {
            if (decoder->waiting_count == MAX_WAITING) {
                AVFrame *oldest;
                take_first(decoder, &oldest);
                av_frame_free(&oldest);
            }
            decoder->waiting[decoder->waiting_count++] = picture;
        }
        error = avcodec_send_packet(decoder->codec, packet);
    }
    packet->data = NULL;
    packet->size = 0;
    return error < 0 && error != AVERROR_EOF ? result_of(error) : SKY_OK;
}

static void set_time(SkyDecoder *decoder, AVFrame *picture) {
    // Times that count the packets are right for a picture too, if it gets that of the packet that made it come out: a
    // picture that others refer to is held back by as many packets as go before it. Only the last ones get none.
    int64_t time_us = decoder->decode_order ? picture->pkt_dts : picture->pts;
    const int64_t last_us = decoder->last_us;
    if (time_us == AV_NOPTS_VALUE) {
        time_us = last_us == AV_NOPTS_VALUE ? 0 : av_sat_add64(last_us, decoder->step_us);
    } else if (last_us != AV_NOPTS_VALUE && time_us > last_us) {
        decoder->step_us = FFMIN(av_sat_sub64(time_us, last_us), SECOND_US);
    }
    decoder->last_us = picture->pts = time_us;
}

// The next picture as it is in the film.
static int next_picture(SkyDecoder *decoder, AVFrame **picture) {
    int result = SKY_OK;
    if (decoder->waiting_count) {
        take_first(decoder, picture);
    } else {
        result = receive(decoder, picture);
    }
    if (result == SKY_BAD_DATA && decoder->ends && ++decoder->errors_at_end >= MAX_ERRORS) return SKY_END;
    if (result != SKY_OK) return result;

    // What isn't painted here isn't in these formats, apart from the studios' MPEG-4 with 10 bits.
    if (!format_is_fine((*picture)->format) || !size_is_fine((*picture)->width, (*picture)->height)) {
        av_frame_free(picture);
        return SKY_FAILED;
    }
    set_time(decoder, *picture);
    return SKY_OK;
}

// The interlaced picture that has waited, made whole.
static AVFrame *made_whole(SkyDecoder *decoder, const AVFrame *after) {
    AVFrame *now = decoder->laced;
    AVFrame *whole = sky_deinterlace(decoder->deinterlacer, decoder->before, now, after);
    if (!whole) whole = av_frame_clone(now);
    av_frame_free(&decoder->before);
    decoder->before = now;
    decoder->laced = NULL;
    return whole;
}

int sky_receive(SkyDecoder *decoder, AVFrame **picture) {
    *picture = decoder->behind;
    decoder->behind = NULL;
    while (!*picture) {
        AVFrame *next = NULL;
        const int result = next_picture(decoder, &next);
        if (result != SKY_OK && !(result == SKY_END && decoder->laced)) return result;
        const int is_laced = next && decoder->deinterlacer && next->flags & AV_FRAME_FLAG_INTERLACED;
        const int waited = decoder->laced != NULL;
        if (waited) *picture = made_whole(decoder, next);
        if (is_laced) {
            decoder->has_laced = 1;
            decoder->laced = next;
        } else if (next) {
            if (decoder->has_laced) {
                av_frame_free(&decoder->before);
                decoder->before = av_frame_clone(next);
            }
            if (waited && *picture) decoder->behind = next;
            else *picture = next;
        }
    }
    return SKY_OK;
}

static void drop_waiting(SkyDecoder *decoder) {
    for (int i = 0; i < decoder->waiting_count; i++) av_frame_free(&decoder->waiting[i]);
    decoder->waiting_count = 0;
    av_frame_free(&decoder->laced);
    av_frame_free(&decoder->before);
    av_frame_free(&decoder->behind);
}

void sky_flush(SkyDecoder *decoder) {
    drop_waiting(decoder);
    avcodec_flush_buffers(decoder->codec);
    decoder->ends = 0;
    decoder->errors_at_end = 0;
    decoder->last_us = AV_NOPTS_VALUE;
}

void sky_close(SkyDecoder *decoder) {
    if (!decoder) return;
    drop_waiting(decoder);
    sky_deinterlacer_free(&decoder->deinterlacer);
    avcodec_free_context(&decoder->codec);
    av_packet_free(&decoder->packet);
    av_free(decoder);
}

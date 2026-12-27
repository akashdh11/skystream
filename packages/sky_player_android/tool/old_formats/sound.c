#include "old_formats.h"

#include <math.h>
#include <string.h>

#include <libavcodec/avcodec.h>
#include <libavutil/mem.h>
#include <libavutil/samplefmt.h>

#define MAX_EXTRA (1 << 12)
// What a block has for its size: two bytes.
#define MAX_BLOCK 0xffff
#define MAX_CHANNELS 6
#define MAX_RATE 192000
// Of these formats no block gives more: two bits for a sample are the fewest.
#define MAX_BYTES (1 << 21)
// A block gives one frame, and one of WMA's a few.
#define MAX_FRAMES 256
#define SECOND_US 1000000

struct SkySound {
    AVCodecContext *codec;
    AVPacket *packet;
    AVFrame *frame;
    int16_t *samples; // What the last block gave.
    unsigned int room;
    int bytes;
};

SkySound *sky_sound_open(const SkySoundStream *stream) {
    const AVCodec *codec = avcodec_find_decoder_by_name(stream->codec);
    if (!codec || codec->type != AVMEDIA_TYPE_AUDIO || stream->extra_size < 0 || stream->extra_size > MAX_EXTRA) return NULL;
    if (stream->channels < 1 || stream->channels > MAX_CHANNELS || stream->rate < 1 || stream->rate > MAX_RATE) return NULL;
    if (stream->block < 1 || stream->block > MAX_BLOCK) return NULL;

    av_log_set_level(AV_LOG_QUIET);
    av_max_alloc(SKY_MAX_ALLOCATION);

    SkySound *sound = av_mallocz(sizeof(*sound));
    if (!sound) return NULL;
    sound->packet = av_packet_alloc();
    sound->frame = av_frame_alloc();
    AVCodecContext *context = sound->codec = avcodec_alloc_context3(codec);
    if (!sound->packet || !sound->frame || !context) goto failed;

    av_channel_layout_default(&context->ch_layout, stream->channels);
    context->sample_rate = stream->rate;
    context->block_align = stream->block;
    context->bits_per_coded_sample = stream->bits;
    context->bit_rate = 8 * (int64_t) stream->bytes_per_second;
    context->pkt_timebase = (AVRational){1, SECOND_US};
    context->thread_count = 1;
    if (stream->extra_size > 0) {
        context->extradata = av_mallocz(stream->extra_size + AV_INPUT_BUFFER_PADDING_SIZE);
        if (!context->extradata) goto failed;
        memcpy(context->extradata, stream->extra, stream->extra_size);
        context->extradata_size = stream->extra_size;
    }
    if (avcodec_open2(context, codec, NULL) < 0) goto failed;
    return sound;

failed:
    sky_sound_close(sound);
    return NULL;
}

// As FFmpeg's own way from one to the other has it.
static int16_t whole(float sample) {
    return av_clip_int16((int) lrintf(av_clipf(sample, -2, 2) * 32768));
}

// Puts a frame's samples behind those that are there, a sample of each channel in turn.
static int add(SkySound *sound, const AVFrame *frame) {
    const int channels = frame->ch_layout.nb_channels, count = frame->nb_samples;
    // The sound goes out as the file has said.
    if (channels != sound->codec->ch_layout.nb_channels || frame->sample_rate != sound->codec->sample_rate) return SKY_FAILED;
    const int64_t bytes = 2 * (int64_t) channels * count;
    if (bytes > MAX_BYTES - sound->bytes) return SKY_BAD_DATA;
    int16_t *samples = av_fast_realloc(sound->samples, &sound->room, sound->bytes + bytes);
    if (!samples) return SKY_FAILED;
    sound->samples = samples;

    int16_t *out = samples + sound->bytes / 2;
    const int planar = av_sample_fmt_is_planar(frame->format);
    for (int channel = 0; channel < channels; channel++) {
        const uint8_t *in = planar ? frame->extended_data[channel] : frame->extended_data[0];
        const int first = planar ? 0 : channel, step = planar ? 1 : channels;
        switch (av_get_packed_sample_fmt(frame->format)) {
            case AV_SAMPLE_FMT_S16:
                for (int i = 0; i < count; i++) out[i * channels + channel] = ((const int16_t *) in)[first + i * step];
                break;
            case AV_SAMPLE_FMT_FLT:
                for (int i = 0; i < count; i++) out[i * channels + channel] = whole(((const float *) in)[first + i * step]);
                break;
            default:
                return SKY_FAILED;
        }
    }
    sound->bytes += (int) bytes;
    return SKY_OK;
}

int sky_sound_decode(SkySound *sound, const uint8_t *data, int size, int64_t *time_us) {
    sound->bytes = 0;
    if (!data || size <= 0 || size > MAX_BLOCK) return SKY_BAD_DATA;
    AVPacket *packet = sound->packet;
    packet->data = (uint8_t *) data; // It isn't written to: FFmpeg copies it, with the room behind it that it needs.
    packet->size = size;
    packet->pts = packet->dts = *time_us;
    int error = avcodec_send_packet(sound->codec, packet);
    packet->data = NULL;
    packet->size = 0;
    if (error < 0) return error == AVERROR(ENOMEM) ? SKY_FAILED : SKY_BAD_DATA;
    int result = SKY_OK;
    for (int frames = 0;; frames++) {
        if (frames == MAX_FRAMES) return SKY_FAILED;
        error = avcodec_receive_frame(sound->codec, sound->frame);
        if (error == AVERROR(EAGAIN)) break;
        if (error < 0) {
            // It may have more of this block, and has to be empty before the next.
            result = error == AVERROR(ENOMEM) || error == AVERROR_EOF ? SKY_FAILED : SKY_BAD_DATA;
            if (result == SKY_FAILED) break;
            continue;
        }
        if (result == SKY_OK) {
            // A decoder that leaves its first samples out, as WMA's does, begins later than its block.
            if (!sound->bytes && sound->frame->pts != AV_NOPTS_VALUE) *time_us = sound->frame->pts;
            result = add(sound, sound->frame);
        }
        av_frame_unref(sound->frame);
        if (result == SKY_FAILED) break;
    }
    return result == SKY_OK || (result == SKY_BAD_DATA && sound->bytes) ? sound->bytes : result;
}

int sky_sound_take(SkySound *sound, uint8_t *out, int room) {
    const int bytes = FFMIN(sound->bytes, FFMAX(room, 0));
    if (bytes) memcpy(out, sound->samples, bytes);
    sound->bytes = 0;
    return bytes;
}

void sky_sound_flush(SkySound *sound) {
    sound->bytes = 0;
    avcodec_flush_buffers(sound->codec);
}

void sky_sound_close(SkySound *sound) {
    if (!sound) return;
    avcodec_free_context(&sound->codec);
    av_packet_free(&sound->packet);
    av_frame_free(&sound->frame);
    av_free(sound->samples);
    av_free(sound);
}

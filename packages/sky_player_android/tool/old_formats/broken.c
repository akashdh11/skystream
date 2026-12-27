// Tries decoder.c, sound.c and paint.c on a computer, with AddressSanitizer and UndefinedBehaviorSanitizer looking on. broken.sh
// builds it.
//
//   broken plain FILM                          a line for each picture of the film as it is: its time, bytes and checksum
//   broken sound FILM                          the samples of its sound, 16 bits each
//   broken try SEED SECONDS FILM...            damages the films in turn until the time is over
//   broken again SEED ROUND FILM...            one round of that once more, with a line for each step
//
// A round is one player: it opens a film somewhere, sends up to 60 packets with damage done to them, jumps, paints into
// buffers that have exactly the size they say, and closes, at times with pictures still held. What it does depends on
// SEED and the round's number alone.
#include "old_formats.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <time.h>

#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/adler32.h>
#include <libavutil/imgutils.h>

#define MAX_FILMS 64
#define MAX_PACKETS 400
#define HELD 4

typedef struct Packet {
    uint8_t *data;
    int size, key;
    int64_t time_us;
} Packet;

typedef struct Film {
    const char *path;
    SkyStream stream;
    Packet packets[MAX_PACKETS];
    int count;
    SkySoundStream sound; // Where our decoders have a part in it. Else it has no codec.
    Packet blocks[MAX_PACKETS];
    int block_count;
} Film;

static Film films[MAX_FILMS];
static int film_count;
static uint64_t state;
static long seed, current_round;
static int loud;

static void die(const char *what, const char *of) {
    fprintf(stderr, "broken: %s: %s\n", of, what);
    exit(2);
}

static uint64_t random_64(void) {
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    return state;
}

// A number from 0 to below `end`.
static int any(int end) {
    return (int) (random_64() % (uint64_t) end);
}

static void read_film(const char *path) {
    if (film_count == MAX_FILMS) die("too many films", path);
    Film *film = &films[film_count++];
    AVFormatContext *file = NULL;
    AVPacket *packet = av_packet_alloc();
    if (avformat_open_input(&file, path, NULL, NULL) < 0 || avformat_find_stream_info(file, NULL) < 0) {
        die("can't be read", path);
    }
    const int index = av_find_best_stream(file, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    if (index < 0) die("has no picture", path);
    const AVCodecParameters *codec = file->streams[index]->codecpar;
    const AVCodec *decoder = avcodec_find_decoder(codec->codec_id);
    if (!decoder) die("nothing here decodes it", path);
    film->path = path;
    film->stream = (SkyStream){
        .codec = decoder->name,
        .tag = codec->codec_tag,
        .extra = codec->extradata_size ? av_memdup(codec->extradata, codec->extradata_size) : NULL,
        .extra_size = codec->extradata_size,
        .width = codec->width,
        .height = codec->height,
        .threads = 1,
        .decode_order = !strcmp(file->iformat->name, "avi"),
    };
    const int heard = av_find_best_stream(file, AVMEDIA_TYPE_AUDIO, -1, -1, NULL, 0);
    const AVCodec *sound = heard < 0 ? NULL : avcodec_find_decoder(file->streams[heard]->codecpar->codec_id);
    if (sound) {
        const AVCodecParameters *its = file->streams[heard]->codecpar;
        film->sound = (SkySoundStream){
            .codec = sound->name,
            .extra = its->extradata_size ? av_memdup(its->extradata, its->extradata_size) : NULL,
            .extra_size = its->extradata_size,
            .channels = its->ch_layout.nb_channels,
            .rate = its->sample_rate,
            .block = its->block_align,
            .bits = its->bits_per_coded_sample,
            .bytes_per_second = (int) (its->bit_rate / 8),
        };
    }
    while (film->count < MAX_PACKETS && av_read_frame(file, packet) >= 0) {
        if (sound && packet->stream_index == heard && packet->size > 0 && film->block_count < MAX_PACKETS) {
            film->blocks[film->block_count++] = (Packet){
                .data = av_memdup(packet->data, packet->size),
                .size = packet->size,
                .time_us = av_rescale_q(packet->pts, file->streams[heard]->time_base, AV_TIME_BASE_Q),
            };
        }
        if (packet->stream_index == index && packet->size > 0) {
            const int64_t time = film->stream.decode_order || packet->pts == AV_NOPTS_VALUE ? packet->dts : packet->pts;
            film->packets[film->count++] = (Packet){
                .data = av_memdup(packet->data, packet->size),
                .size = packet->size,
                .key = packet->flags & AV_PKT_FLAG_KEY,
                .time_us = av_rescale_q(time, file->streams[index]->time_base, AV_TIME_BASE_Q),
            };
        }
        av_packet_unref(packet);
    }
    if (!film->count) die("has no packet", path);
    av_packet_free(&packet);
    avformat_close_input(&file);
}

static void paint(const AVFrame *picture) {
    // Mostly as large as the picture. At times still as large as the one before, or anything.
    static int last_width = 64, last_height = 64;
    int width = picture->width, height = picture->height;
    if (!any(4)) width = last_width, height = last_height;
    if (!any(16)) width = 2 + any(1918), height = 2 + any(1086);
    last_width = picture->width, last_height = picture->height;
    const int stride = FFALIGN(width, 16 << any(3));
    const int yv12 = any(2);
    uint8_t *out = malloc(yv12 ? sky_yv12_size(stride, height) : (int64_t) stride * height * 4);
    if (yv12) {
        sky_paint_yv12(picture, out, width, height, stride);
    } else {
        sky_paint_rgba(picture, out, width, height, stride);
    }
    free(out);
}

static uint32_t sum_of(const AVFrame *picture, int *size) {
    *size = av_image_get_buffer_size(picture->format, picture->width, picture->height, 1);
    uint8_t *bytes = malloc(*size);
    av_image_copy_to_buffer(bytes, *size, (const uint8_t *const *) picture->data, picture->linesize, picture->format,
                            picture->width, picture->height, 1);
    const uint32_t sum = av_adler32_update(0, bytes, *size);
    free(bytes);
    return sum;
}

static void show_all(const Film *film) {
    SkyDecoder *decoder = sky_open(&film->stream);
    if (!decoder) die("can't be opened", film->path);
    for (int i = 0; i <= film->count; i++) {
        const Packet *packet = &film->packets[i];
        const int sent = i < film->count ? sky_send(decoder, packet->data, packet->size, packet->time_us)
                                         : sky_send(decoder, NULL, 0, 0);
        if (sent != SKY_OK) printf("packet %d: %d\n", i, sent);
        AVFrame *picture;
        int result;
        while ((result = sky_receive(decoder, &picture)) == SKY_OK) {
            int size;
            const uint32_t sum = sum_of(picture, &size);
            printf("%lld %d 0x%08x\n", (long long) picture->pts, size, sum);
            av_frame_free(&picture);
        }
        if (result != SKY_AGAIN && result != SKY_END) printf("after packet %d: %d\n", i, result);
    }
    sky_close(decoder);
}

static void hear_all(const Film *film) {
    SkySound *sound = film->sound.codec ? sky_sound_open(&film->sound) : NULL;
    if (!sound) die("its sound can't be opened", film->path);
    for (int i = 0; i < film->block_count; i++) {
        // An AVI may have several blocks in a piece. The player takes them apart.
        const Packet *piece = &film->blocks[i];
        for (int at = 0; at + film->sound.block <= piece->size; at += film->sound.block) {
            int64_t time_us = piece->time_us;
            const int bytes = sky_sound_decode(sound, piece->data + at, film->sound.block, &time_us);
            if (bytes < 0) fprintf(stderr, "block %d: %d\n", i, bytes);
            if (bytes <= 0) continue;
            uint8_t *out = malloc(bytes);
            fwrite(out, 1, sky_sound_take(sound, out, bytes), stdout);
            free(out);
        }
    }
    sky_sound_close(sound);
}

static int start_code(const uint8_t *data, int size, int from, int to) {
    for (int i = 0; i + 8 < size; i++) {
        if (!data[i] && !data[i + 1] && data[i + 2] == 1 && data[i + 3] >= from && data[i + 3] <= to) return i;
    }
    return -1;
}

// A copy with damage of one kind, in memory that ends where it does.
static uint8_t *damaged(const Film *film, const uint8_t *data, int *size, int kind) {
    int length = *size;
    const Film *other = &films[any(film_count)];
    const int with_header = kind == 5 && other->stream.extra_size && !strcmp(other->stream.codec, film->stream.codec);
    if (kind == 1) length = 1 + any(length);
    if (with_header) length += other->stream.extra_size;
    uint8_t *copy = malloc(length);
    if (with_header) {
        // Another film's header, with another size, in the middle of this one.
        memcpy(copy, other->stream.extra, other->stream.extra_size);
        memcpy(copy + other->stream.extra_size, data, *size);
    } else {
        memcpy(copy, data, length);
    }
    const int front = FFMIN(length, 48);
    switch (kind) {
        case 2: // Bits near the front, where the headers are.
            for (int i = 1 + any(4); i > 0; i--) copy[any(front)] ^= 1 << any(8);
            break;
        case 3: // Bytes anywhere.
            for (int i = 1 + any(12); i > 0; i--) copy[any(length)] = any(256);
            break;
        case 4: { // A stretch that a bad disk has filled.
            const int from = any(length), stretch = 1 + any(200);
            memset(copy + from, any(2) ? 0 : 0xff, FFMIN(length - from, stretch));
            break;
        }
        case 5: { // Another size, in the header of MPEG-1 and MPEG-2.
            const int at = with_header ? -1 : start_code(copy, length, 0xb3, 0xb3);
            if (at >= 0) {
                const int width = 1 + any(4095), height = 1 + any(4095);
                copy[at + 4] = width >> 4;
                copy[at + 5] = (width & 15) << 4 | height >> 8;
                copy[at + 6] = height & 255;
            }
            break;
        }
        case 6: // A start code where none belongs.
            if (length > 8) {
                const int at = any(length - 4);
                copy[at] = copy[at + 1] = 0;
                copy[at + 2] = 1;
                copy[at + 3] = any(256);
            }
            break;
    }
    *size = length;
    return copy;
}

static void round_of(const Film *film) {
    static const uint32_t tags[] = {0, MKTAG('X', 'V', 'I', 'D'), MKTAG('D', 'I', 'V', 'X'), MKTAG('X', 'V', 'I', 'X'),
                                    MKTAG('M', 'P', '4', 'S'), MKTAG('S', 'L', 'I', 'F'), MKTAG('V', 'C', 'R', '2')};
    SkyStream stream = film->stream;
    uint8_t *extra = NULL;
    stream.threads = 1 + any(3);
    if (!any(8)) stream.decode_order = !stream.decode_order;
    stream.keep_lines = !any(4);
    if (!any(8)) stream.tag = tags[any(FF_ARRAY_ELEMS(tags))];
    if (!any(8)) stream.width = any(2000), stream.height = any(1200);
    if (stream.extra_size && !any(3)) {
        stream.extra = extra = damaged(film, stream.extra, &stream.extra_size, 1 + any(6));
    } else if (!any(16)) {
        stream.extra = NULL;
        stream.extra_size = 0;
    }
    // MPEG-4's first version has no encoder, and WMV3 no film here: they get what the nearest one has.
    if (!strcmp(stream.codec, "msmpeg4v2") && any(2)) stream.codec = "msmpeg4v1";
    if (!strcmp(stream.codec, "vc1") && !any(3)) stream.codec = "wmv3";
    if (loud) {
        fprintf(stderr, "open %s %s tag %x extra %d size %dx%d threads %d\n", film->path, stream.codec, stream.tag,
                stream.extra_size, stream.width, stream.height, stream.threads);
    }
    SkyDecoder *decoder = sky_open(&stream);
    free(extra);
    if (!decoder) return;

    AVFrame *held[HELD] = {0};
    const int often = any(3) ? 1 + any(12) : 0; // How seldom a packet is damaged. 0: none is, only their order.
    int at = any(film->count);
    if (any(4)) {
        while (at > 0 && !film->packets[at].key) at--;
    }
    for (int left = 4 + any(57); left > 0; left--) {
        const Film *from = film;
        const int step = any(40);
        if (step == 0) at++;         // One is missing.
        if (step == 1 && at) at--;   // One comes twice.
        if (step == 2) at += any(5); // They come in another order.
        if (step == 3) from = &films[any(film_count)];
        if (step == 4) sky_flush(decoder);
        if (step == 5) sky_send(decoder, film->packets[0].data, 0, 0);
        const Packet *packet = &from->packets[at++ % from->count];
        int size = packet->size;
        const int kind = often && !any(often) ? 1 + any(6) : 0;
        uint8_t *data = damaged(from, packet->data, &size, kind);
        const int64_t time_us = any(50) ? packet->time_us : (int64_t) random_64();
        const int result = sky_send(decoder, data, size, time_us);
        if (loud) fprintf(stderr, "packet %d of %s, %d bytes, damage %d: %d\n", at - 1, from->path, size, kind, result);
        free(data);
        AVFrame *picture;
        // As the player does: one picture for a packet, and now and then all there are.
        for (int most = any(8) ? 1 : 16; most > 0 && sky_receive(decoder, &picture) == SKY_OK; most--) {
            paint(picture);
            const int place = any(HELD);
            av_frame_free(&held[place]);
            held[place] = picture;
        }
    }
    if (any(2)) {
        sky_send(decoder, NULL, 0, 0);
        AVFrame *picture;
        int result, asked = 0;
        while ((result = sky_receive(decoder, &picture)) != SKY_END) {
            if (result == SKY_OK) paint(picture), av_frame_free(&picture);
            if (++asked > 100) {
                fprintf(stderr, "seed %ld round %ld: the end never comes, last answer %d\n", seed, current_round, result);
                abort();
            }
        }
    }
    sky_close(decoder);
    for (int i = 0; i < HELD; i++) {
        if (held[i]) paint(held[i]);
        av_frame_free(&held[i]);
    }
}

// The same for its sound.
static void sound_round_of(const Film *film) {
    SkySoundStream stream = film->sound;
    uint8_t *extra = NULL;
    if (stream.extra_size && !any(3)) {
        stream.extra = extra = damaged(film, stream.extra, &stream.extra_size, 1 + any(4));
    } else if (!any(16)) {
        stream.extra = NULL;
        stream.extra_size = 0;
    }
    if (!any(8)) stream.channels = any(9) - 1;
    if (!any(8)) stream.rate = any(4) ? any(200000) : (int) random_64();
    if (!any(8)) stream.block = any(4) ? any(70000) : (int) random_64();
    if (!any(8)) stream.bits = any(9);
    if (!any(8)) stream.bytes_per_second = any(4) ? any(100000) : (int) random_64();
    // Another's blocks, too.
    if (!any(8)) stream.codec = films[any(film_count)].sound.codec;
    if (!stream.codec) stream.codec = film->sound.codec;
    if (loud) {
        fprintf(stderr, "open the sound of %s %s extra %d channels %d rate %d block %d bits %d bytes %d\n", film->path,
                stream.codec, stream.extra_size, stream.channels, stream.rate, stream.block, stream.bits, stream.bytes_per_second);
    }
    SkySound *sound = sky_sound_open(&stream);
    free(extra);
    if (!sound) return;
    const int often = any(3) ? 1 + any(12) : 0;
    int at = any(film->block_count);
    for (int left = 4 + any(57); left > 0; left--) {
        const int step = any(40);
        if (step == 0) at++;
        if (step == 1 && at) at--;
        if (step == 2) at += any(5);
        if (step == 4) sky_sound_flush(sound);
        const Packet *packet = &film->blocks[at++ % film->block_count];
        int size = any(8) ? FFMIN(packet->size, FFMAX(stream.block, 1)) : packet->size;
        const int kind = often && !any(often) ? 1 + any(4) : 0;
        uint8_t *data = damaged(film, packet->data, &size, kind);
        int64_t time_us = any(50) ? packet->time_us : (int64_t) random_64();
        const int bytes = sky_sound_decode(sound, data, size, &time_us);
        if (loud) fprintf(stderr, "block %d, %d bytes, damage %d: %d\n", at - 1, size, kind, bytes);
        free(data);
        if (bytes <= 0 || !any(8)) continue;
        // Mostly there is room for all of it.
        const int room = any(8) ? bytes : any(bytes);
        uint8_t *out = malloc(room ? room : 1);
        sky_sound_take(sound, out, room);
        free(out);
    }
    sky_sound_close(sound);
}

static void one_round(long number) {
    current_round = number;
    state = ((uint64_t) seed << 32 ^ (uint64_t) number) * 0x9e3779b97f4a7c15u | 1;
    for (int i = 0; i < 8; i++) random_64();
    const Film *film = &films[number % film_count];
    if (film->block_count && any(4)) sound_round_of(film);
    else round_of(film);
}

void __sanitizer_set_death_callback(void (*callback)(void));

static void say_where(void) {
    fprintf(stderr, "seed %ld round %ld: %s\n", seed, current_round, films[current_round % film_count].path);
}

int main(int argc, char **argv) {
    if (argc == 3 && !strcmp(argv[1], "plain")) {
        read_film(argv[2]);
        show_all(&films[0]);
        return 0;
    }
    if (argc == 3 && !strcmp(argv[1], "sound")) {
        read_film(argv[2]);
        hear_all(&films[0]);
        return 0;
    }
    if (argc < 5) die("see its first lines", argv[0]);
    seed = atol(argv[2]);
    const long number = atol(argv[3]);
    for (int i = 4; i < argc; i++) read_film(argv[i]);
    __sanitizer_set_death_callback(say_where);
    if (!strcmp(argv[1], "again")) {
        loud = 1;
        one_round(number);
        return 0;
    }
    const time_t end = time(NULL) + number;
    clock_t longest = 0;
    long longest_round = 0, round = 0;
    for (; time(NULL) < end; round++) {
        const clock_t from = clock();
        one_round(round);
        const clock_t took = clock() - from;
        if (took > longest) longest = took, longest_round = round;
    }
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    printf("seed %ld: %ld rounds, the longest took %.1f s of the processor (round %ld), %ld MB at most\n", seed, round,
           (double) longest / CLOCKS_PER_SEC, longest_round, usage.ru_maxrss >> 20);
    return 0;
}

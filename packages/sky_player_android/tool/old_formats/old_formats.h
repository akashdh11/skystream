// FFmpeg's decoders for old formats of pictures and sound, behind a handful of calls. Only jni.c, their way to Kotlin, knows of Android,
// so that broken.c can try the rest on a computer with files that are broken on purpose.
#ifndef SKY_OLD_FORMATS_H
#define SKY_OLD_FORMATS_H

#include <stdint.h>

#include <libavutil/frame.h>

// Nothing of these formats is larger: 1080p, with the lines that fill it up to whole blocks. Upright it may be too.
#define SKY_MAX_SIDE 1920
#define SKY_MAX_PIXELS (1920 * 1088)

// No table and no plane of a picture that is let in needs more in one piece.
#define SKY_MAX_ALLOCATION (1 << 26)

// OldFormats.kt has the same.
enum {
    SKY_OK = 0,
    SKY_BAD_DATA = -1, // This packet is lost. The next one may be all right.
    SKY_FAILED = -2,   // Nothing more will come.
    SKY_AGAIN = -3,    // It wants another packet first.
    SKY_END = -4,      // That was the last picture.
};

typedef struct SkyDecoder SkyDecoder;

typedef struct SkyStream {
    const char *codec;    // FFmpeg's name for the decoder.
    uint32_t tag;         // The file's own name for the format, or 0. Some encoders' mistakes are known by it.
    const uint8_t *extra; // What the file says about the stream as a whole.
    int extra_size;
    int width, height; // As the file says, or 0.
    int threads;
    int decode_order; // Whether the times count the packets, as in AVI, and not the pictures.
    int keep_lines;   // Whether interlaced pictures come out as they are. Else see sky_deinterlace.
} SkyStream;

// NULL: this stream can't be decoded.
SkyDecoder *sky_open(const SkyStream *stream);

// Without data it is the end: from then on only sky_receive is called, until SKY_END or sky_flush.
int sky_send(SkyDecoder *decoder, const uint8_t *data, int size, int64_t time_us);

// The next picture, which the caller frees with av_frame_free. Its time is in `pts`.
int sky_receive(SkyDecoder *decoder, AVFrame **picture);

// After a jump: nothing from before is left.
void sky_flush(SkyDecoder *decoder);

void sky_close(SkyDecoder *decoder);

typedef struct SkySound SkySound;

typedef struct SkySoundStream {
    const char *codec;
    const uint8_t *extra;
    int extra_size;
    int channels, rate;
    int block;            // How many bytes the decoder takes at once.
    int bits;             // Of a sample in the file.
    int bytes_per_second; // Of the file, too. WMA's decoder goes by it.
} SkySoundStream;

// NULL: this stream can't be decoded.
SkySound *sky_sound_open(const SkySoundStream *stream);

// Decodes one block. The answer is how many bytes of sound it has given, or SKY_BAD_DATA or SKY_FAILED. None at all is no
// fault: some decoders begin a block late. `time_us` is when the block is heard, and then when its sound is.
int sky_sound_decode(SkySound *sound, const uint8_t *data, int size, int64_t *time_us);

// Gives out what that block has given: 16 bits a sample, a sample of each channel in turn.
int sky_sound_take(SkySound *sound, uint8_t *out, int room);

// After a jump.
void sky_sound_flush(SkySound *sound);

void sky_sound_close(SkySound *sound);

typedef struct SkyDeinterlacer SkyDeinterlacer;

SkyDeinterlacer *sky_deinterlacer(void);
void sky_deinterlacer_free(SkyDeinterlacer **deinterlacer);

// Every other line of an interlaced picture is from another moment, so what moves has edges like a comb. This makes a new
// picture of the first moment alone, with FFmpeg's "bwdif". The neighbours are there to tell what moves, and either may be
// missing. NULL: there is no memory, or the picture is too small for it.
AVFrame *sky_deinterlace(SkyDeinterlacer *deinterlacer, const AVFrame *before, const AVFrame *now, const AVFrame *after);

// Whether the colours of a picture are those of BT.709. If the stream doesn't say, its size tells.
int sky_is_bt709(const AVFrame *picture);

int sky_is_full_range(const AVFrame *picture);

// The bytes of a YV12 picture as Android lays it out: `stride` belongs to its first plane.
int64_t sky_yv12_size(int stride, int height);

// Both write a picture into a buffer of `width` times `height` with lines of `stride` pixels, and never beyond it, whatever
// the size of the picture is. YV12 gets the numbers of BT.601 with limited range, whatever the film has: Android's graphics
// chips take every such picture for that, also where the surface was told of BT.709, and only a screen that shows the
// surface by itself goes by what was told.
void sky_paint_yv12(const AVFrame *picture, uint8_t *out, int width, int height, int stride);
void sky_paint_rgba(const AVFrame *picture, uint8_t *out, int width, int height, int stride);

#endif

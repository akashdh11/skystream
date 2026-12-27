// What OldFormats.kt calls. One thread decodes and another paints: each has its own part of Session, and Kotlin lets both
// come to an end before it closes.
#include "old_formats.h"

#include <dlfcn.h>
#include <errno.h>

#include <android/api-level.h>
#include <android/data_space.h>
#include <android/native_window_jni.h>
#include <jni.h>
#include <libavutil/mem.h>

#define YV12 0x32315659 // `ImageFormat.YV12`, which the NDK has no name for.
#define JNI(type, name) JNIEXPORT type JNICALL Java_dev_akash_skyplayer_decode_OldFormats_##name

typedef struct Session {
    SkyDecoder *decoder;
    ANativeWindow *window;
    int width, height, format, space, transform; // What `window` was told last.
    int connected;
    int why_rgba; // Once a surface has not taken YV12: which of the reasons below.
} Session;

// Why pictures go out as RGBA. OldFormats.kt has the same.
enum { NO_ROW_LENGTH = 1, REFUSED = 2, NO_NAME = 3 };

typedef int32_t (*SetInt)(ANativeWindow *, int32_t);

// Android 8 has it. NULL on an older one.
static SetInt set_transform;

// Whether Android can be told what colours a picture has: from version 9 on.
static int names_space;

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    void *windows = dlopen("libnativewindow.so", RTLD_NOW);
    if (windows) set_transform = (SetInt) dlsym(windows, "ANativeWindow_setBuffersTransform");
    names_space = android_get_device_api_level() >= 28;
    return JNI_VERSION_1_6;
}

// Two things that the window itself can do in every Android, and that the NDK has no call for or a narrower one. This is
// NextLib's way, see FORK.md. The fields up to `perform` are part of what drivers are built against, and so are the numbers.
static int tell(ANativeWindow *window, int what, int value) {
    struct Window {
        int magic, version;
        void *reserved[4];
        void (*incRef)(void *);
        void (*decRef)(void *);
        const uint32_t flags;
        const int minSwapInterval, maxSwapInterval;
        const float xdpi, ydpi;
        intptr_t oem[4];
        int (*setSwapInterval)(void *, int);
        int (*dequeueBuffer)(void *, void **);
        int (*lockBuffer)(void *, void *);
        int (*queueBuffer)(void *, void *);
        int (*query)(const void *, int, int *);
        int (*perform)(void *, int, ...);
    };
    return ((struct Window *) window)->perform(window, what, value);
}

// ANativeWindow_lock makes this library the one that paints on the surface, and nothing in the NDK gives it back. Without
// that the device's decoder can't have the surface for the next film.
static int let_go_of(ANativeWindow *window) {
    const int disconnect = 14, cpu = 2;
    return tell(window, disconnect, cpu);
}

// ANativeWindow_setBuffersDataSpace refuses the colours of ordinary films from Android 9 to 13. The window takes them.
static int set_space(ANativeWindow *window, int space) {
    const int set_buffers_dataspace = 19;
    return tell(window, set_buffers_dataspace, space);
}

static void leave_window(Session *session) {
    if (session->window) {
        if (session->space) set_space(session->window, 0);
        if (session->transform && set_transform) set_transform(session->window, 0);
        if (session->connected) let_go_of(session->window);
        ANativeWindow_release(session->window);
    }
    session->window = NULL;
    session->width = session->height = session->format = session->space = session->transform = 0;
    session->connected = 0;
}

// Nothing can be painted here. Android forgets what it was told but the colours, and drops a buffer that was taken.
static int fail(Session *session) {
    let_go_of(session->window);
    session->width = session->height = session->format = session->transform = 0;
    session->connected = 0;
    return SKY_FAILED;
}

// The surface is asked each time: Android puts another window behind the same one, as when the app comes back to the screen.
static int take_window(JNIEnv *env, Session *session, jobject surface) {
    ANativeWindow *window = ANativeWindow_fromSurface(env, surface);
    if (window && window == session->window) {
        ANativeWindow_release(window);
        return 1;
    }
    leave_window(session);
    session->window = window;
    return window != NULL;
}

// YV12 is the film's own form: half the bytes, nothing to calculate, and a TV can show it past its graphics chip.
static int can_be_yv12(const Session *session, const AVFrame *picture) {
    if (session->why_rgba || picture->width % 2 || picture->height % 2) return 0;
    // Its numbers are always those of BT.601, see sky_paint_yv12. Where that can't be said, Android may take a large picture
    // for BT.709 by its size.
    return names_space || !sky_is_bt709(picture);
}

static int paint(Session *session, const AVFrame *picture, int transform, int format) {
    ANativeWindow *window = session->window;
    if (session->width != picture->width || session->height != picture->height || session->format != format) {
        if (ANativeWindow_setBuffersGeometry(window, picture->width, picture->height, format)) return SKY_FAILED;
        session->width = picture->width;
        session->height = picture->height;
        session->format = format;
    }
    const int space = format == YV12 ? ADATASPACE_BT601_625 : 0;
    if (names_space && session->space != space) {
        if (set_space(window, space) && space) return SKY_FAILED;
        session->space = space;
    }
    if (set_transform && session->transform != transform) {
        set_transform(window, transform);
        session->transform = transform;
    }

    ANativeWindow_Buffer buffer;
    const int error = ANativeWindow_lock(window, &buffer, NULL);
    if (error == -ENODEV) return SKY_END; // The view is just going.
    if (error) return fail(session);
    session->connected = 1;
    if (!buffer.bits || buffer.format != format || buffer.width < picture->width || buffer.height < picture->height ||
        buffer.stride < buffer.width) {
        // Newer Androids may leave it at 0 for such pictures. The planes could lie anywhere then.
        if (format == YV12 && buffer.stride <= 0) session->why_rgba = NO_ROW_LENGTH;
        // A locked buffer can only be shown. Android drops that of a painter who has gone.
        const int result = fail(session);
        ANativeWindow_unlockAndPost(window);
        return result;
    }
    if (format == YV12) {
        sky_paint_yv12(picture, buffer.bits, buffer.width, buffer.height, buffer.stride);
    } else {
        sky_paint_rgba(picture, buffer.bits, buffer.width, buffer.height, buffer.stride);
    }
    const int late = ANativeWindow_unlockAndPost(window);
    return late == -ENODEV ? SKY_END : late ? SKY_FAILED : SKY_OK;
}

JNI(jlong, open)(JNIEnv *env, jobject self, jstring codec, jint tag, jbyteArray extra, jint width, jint height,
                 jint threads, jboolean decode_order, jboolean keep_lines) {
    Session *session = av_mallocz(sizeof(*session));
    const char *name = session ? (*env)->GetStringUTFChars(env, codec, NULL) : NULL;
    jbyte *bytes = name && extra ? (*env)->GetByteArrayElements(env, extra, NULL) : NULL;
    if (name && (bytes || !extra)) {
        const SkyStream stream = {
            .codec = name,
            .tag = (uint32_t) tag,
            .extra = (const uint8_t *) bytes,
            .extra_size = bytes ? (*env)->GetArrayLength(env, extra) : 0,
            .width = width,
            .height = height,
            .threads = threads,
            .decode_order = decode_order,
            .keep_lines = keep_lines,
        };
        session->decoder = sky_open(&stream);
    }
    if (bytes) (*env)->ReleaseByteArrayElements(env, extra, bytes, JNI_ABORT);
    if (name) (*env)->ReleaseStringUTFChars(env, codec, name);
    if (session && !session->decoder) av_freep(&session);
    return (jlong) (intptr_t) session;
}

JNI(jint, send)(JNIEnv *env, jobject self, jlong handle, jobject data, jint size, jlong time_us) {
    Session *session = (Session *) (intptr_t) handle;
    if (!data) return sky_send(session->decoder, NULL, 0, time_us);
    const uint8_t *bytes = (*env)->GetDirectBufferAddress(env, data);
    if (!bytes || size > (*env)->GetDirectBufferCapacity(env, data)) return SKY_FAILED;
    return sky_send(session->decoder, bytes, size, time_us);
}

// `out` takes the picture's handle, its time, its size and the shape of its pixels.
JNI(jint, receive)(JNIEnv *env, jobject self, jlong handle, jlongArray out) {
    AVFrame *picture;
    const int result = sky_receive(((Session *) (intptr_t) handle)->decoder, &picture);
    if (result != SKY_OK) return result;
    const jlong values[] = {
        (jlong) (intptr_t) picture,
        picture->pts,
        picture->width,
        picture->height,
        picture->sample_aspect_ratio.num,
        picture->sample_aspect_ratio.den,
    };
    (*env)->SetLongArrayRegion(env, out, 0, sizeof(values) / sizeof(*values), values);
    return SKY_OK;
}

// `transform` is one of `ANativeWindowTransform`, for a film that is to be turned.
JNI(jint, paint)(JNIEnv *env, jobject self, jlong handle, jlong picture_handle, jobject surface, jint transform) {
    Session *session = (Session *) (intptr_t) handle;
    const AVFrame *picture = (const AVFrame *) (intptr_t) picture_handle;
    if (!take_window(env, session, surface)) return SKY_OK; // The view has gone. That is no fault of the film.
    int result = SKY_FAILED;
    if (can_be_yv12(session, picture)) {
        result = paint(session, picture, transform, YV12);
        // Not every surface takes it, whatever Android asks of its makers. Then it stays with the other for good.
        if (result == SKY_FAILED && !session->why_rgba) session->why_rgba = REFUSED;
    }
    if (result == SKY_FAILED) result = paint(session, picture, transform, WINDOW_FORMAT_RGBA_8888);
    if (result != SKY_OK) leave_window(session);
    return result == SKY_END ? SKY_OK : result;
}

// The form of the pixels that went out last, and why it isn't YV12: 0 where it is, or where nothing has been painted.
JNI(jint, paintsAs)(JNIEnv *env, jobject self, jlong handle) {
    return ((Session *) (intptr_t) handle)->format;
}

JNI(jint, whyRgba)(JNIEnv *env, jobject self, jlong handle) {
    const Session *session = (Session *) (intptr_t) handle;
    if (!session->format || session->format == YV12) return 0;
    return session->why_rgba ? session->why_rgba : NO_NAME;
}

JNI(jboolean, canTurn)(JNIEnv *env, jobject self) {
    return set_transform != NULL;
}

JNI(void, free)(JNIEnv *env, jobject self, jlong picture_handle) {
    AVFrame *picture = (AVFrame *) (intptr_t) picture_handle;
    av_frame_free(&picture);
}

JNI(jlong, openSound)(JNIEnv *env, jobject self, jstring codec, jbyteArray extra, jint channels, jint rate, jint block,
                      jint bits, jint bytes_per_second) {
    const char *name = (*env)->GetStringUTFChars(env, codec, NULL);
    jbyte *bytes = name ? (*env)->GetByteArrayElements(env, extra, NULL) : NULL;
    SkySound *sound = NULL;
    if (bytes) {
        const SkySoundStream stream = {
            .codec = name,
            .extra = (const uint8_t *) bytes,
            .extra_size = (*env)->GetArrayLength(env, extra),
            .channels = channels,
            .rate = rate,
            .block = block,
            .bits = bits,
            .bytes_per_second = bytes_per_second,
        };
        sound = sky_sound_open(&stream);
        (*env)->ReleaseByteArrayElements(env, extra, bytes, JNI_ABORT);
    }
    if (name) (*env)->ReleaseStringUTFChars(env, codec, name);
    return (jlong) (intptr_t) sound;
}

// `time` has the block's, and gets that of its sound.
JNI(jint, decodeSound)(JNIEnv *env, jobject self, jlong handle, jobject data, jint size, jlongArray time) {
    const uint8_t *bytes = (*env)->GetDirectBufferAddress(env, data);
    if (!bytes || size > (*env)->GetDirectBufferCapacity(env, data)) return SKY_FAILED;
    jlong at;
    (*env)->GetLongArrayRegion(env, time, 0, 1, &at);
    int64_t time_us = at;
    const int result = sky_sound_decode((SkySound *) (intptr_t) handle, bytes, size, &time_us);
    at = time_us;
    (*env)->SetLongArrayRegion(env, time, 0, 1, &at);
    return result;
}

JNI(jint, takeSound)(JNIEnv *env, jobject self, jlong handle, jobject out) {
    uint8_t *bytes = (*env)->GetDirectBufferAddress(env, out);
    if (!bytes) return SKY_FAILED;
    return sky_sound_take((SkySound *) (intptr_t) handle, bytes, (int) (*env)->GetDirectBufferCapacity(env, out));
}

JNI(void, flushSound)(JNIEnv *env, jobject self, jlong handle) {
    sky_sound_flush((SkySound *) (intptr_t) handle);
}

JNI(void, closeSound)(JNIEnv *env, jobject self, jlong handle) {
    sky_sound_close((SkySound *) (intptr_t) handle);
}

JNI(void, flush)(JNIEnv *env, jobject self, jlong handle) {
    sky_flush(((Session *) (intptr_t) handle)->decoder);
}

JNI(void, close)(JNIEnv *env, jobject self, jlong handle) {
    Session *session = (Session *) (intptr_t) handle;
    leave_window(session);
    sky_close(session->decoder);
    av_free(session);
}

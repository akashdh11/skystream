package dev.akash.skyplayer.previews

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.Format
import androidx.media3.common.util.Size
import androidx.media3.effect.MatrixTransformation
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import androidx.media3.inspector.frame.FrameExtractor
import com.google.common.util.concurrent.ListenableFuture
import dev.akash.skyplayer.Alarms
import dev.akash.skyplayer.LooperClock
import dev.akash.skyplayer.net.SkySource
import dev.akash.skyplayer.net.SourceNetwork
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executor
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

private const val TAG = "SkyPlayer"
private const val QUALITY = 80

/** What isn't for the main thread. It ends when there has been nothing to do for a while. */
private val worker = ThreadPoolExecutor(1, 1, 5, TimeUnit.SECONDS, LinkedBlockingQueue()) {
    Thread(it, "SkyPlayer pictures")
}.apply { allowCoreThreadTimeOut(true) }

/** The film's own decoder is the device's, and there may be only one. Always the same: Media3 compares it. */
private val IN_SOFTWARE = MediaCodecSelector { mimeType, isSecure, isTunneled ->
    MediaCodecSelector.DEFAULT.getDecoderInfos(mimeType, isSecure, isTunneled).filter { it.softwareOnly }
}

/**
 * Has it do [work]. Android may have no thread left to give ("pthread_create failed"), and its error would end the app:
 * then it does nothing, and [orElse] is told at once.
 */
internal fun Executor.executeOr(orElse: () -> Unit, work: Runnable) = try {
    execute(work)
} catch (_: OutOfMemoryError) {
    orElse()
}

/**
 * Whether one of [decoders] shows [picture]. A decoder is asked for the format, not for its type alone: Media3 takes
 * such a track all the same, and Android's own H.264 decoder in software knows no 10 bits. Not for the main thread.
 */
internal fun canDecode(context: Context, picture: Format, decoders: MediaCodecSelector = IN_SOFTWARE): Boolean = try {
    MediaCodecUtil.getDecoderInfosSoftMatch(
        decoders,
        picture,
        /* requiresSecureDecoder= */ false,
        /* requiresTunnelingDecoder= */ false,
    ).any { it.isFormatFunctionallySupported(context, picture) }
} catch (_: MediaCodecUtil.DecoderQueryException) {
    false
} catch (_: RuntimeException) {
    // Media3 cuts a playlist's word for AV1 into pieces that it need not have (`CodecSpecificDataUtil`).
    false
}

/** [jpeg] again, at most [width] pixels wide. [done] hears of it on the main thread. */
internal fun narrow(jpeg: ByteArray, width: Int, done: (ByteArray?) -> Unit) {
    val main = Handler(Looper.getMainLooper())
    worker.executeOr({ main.post { done(null) } }) {
        val narrower = try {
            narrowed(jpeg, width)
        } catch (_: RuntimeException) {
            null
        } catch (_: OutOfMemoryError) {
            null
        }
        main.post { done(narrower) }
    }
}

private fun narrowed(jpeg: ByteArray, width: Int): ByteArray? {
    val picture = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: return null
    if (picture.width <= width) return jpeg
    val size = atMost(width, picture.width, picture.height)
    return Bitmap.createScaledBitmap(picture, size.width, size.height, /* filter= */ true).toJpeg()
}

/** A picture of [width] x [height] in its own shape, at most [most] pixels wide: 854 x 480 is 320 x 180 then. */
internal fun atMost(most: Int, width: Int, height: Int): Size =
    if (width <= most) Size(width, height)
    else Size(most, (height * most.toDouble() / width).roundToInt().coerceAtLeast(1))

private fun Bitmap.toJpeg(): ByteArray =
    ByteArrayOutputStream().also { compress(Bitmap.CompressFormat.JPEG, QUALITY, it) }.toByteArray()

/**
 * Whether Media3's one line of requests for pictures still moves. [PreviewSource.end] ends the one that runs at once.
 * So what still runs [ENDS_MS] later hangs, maybe in a decoder, and all behind it would wait: each open would hold on
 * to its source for nothing. While it does, the line [isBlocked], and nobody makes any. Mostly that is until the app
 * starts anew. But an app that Android had frozen in the background was only late.
 *
 * It is for the main thread.
 */
internal class RequestLine(private val alarms: Alarms) {
    /** Those that hang: whether each has ended after all. */
    private val hanging = mutableListOf<() -> Boolean>()

    val isBlocked: Boolean
        get() {
            hanging.removeAll { hasEnded -> hasEnded() }
            return hanging.isNotEmpty()
        }

    /** The end of the request that runs has been asked for. [hasEnded] tells whether that has come. */
    fun ends(hasEnded: () -> Boolean) = alarms.later(ENDS_MS) { if (!hasEnded()) hanging += hasEnded }

    companion object {
        const val ENDS_MS = 5_000L
    }
}

/**
 * Takes pictures out of a film with Media3's [FrameExtractor]: an ExoPlayer of its own, which reads through
 * [PreviewSource], a decoder in software, and the GPU, which makes the picture small before it gets to the app's memory.
 * It is upright there, in its pixel shape, and in SDR colours.
 *
 * All of the app shares one line of requests in there. It goes on when the one that runs has ended, and so does the
 * end of a [FrameExtractor]. [PreviewSource.end] sees to that.
 */
internal class FrameTaker private constructor(
    private val context: Context,
    source: SkySource,
    network: SourceNetwork,
    /** What the pictures are made of. */
    private val picture: Format,
) : PictureTaker {
    private val main = Handler(Looper.getMainLooper())
    private val film = PreviewSource(source, network)
    private val frames = FrameExtractor.Builder(context, film.item)
        .setMediaSourceFactory(film)
        .setMediaCodecSelector(IN_SOFTWARE)
        // The place itself would mean to decode all the way there, seconds of film.
        .setSeekParameters(SeekParameters.CLOSEST_SYNC)
        .setEffects(listOf(Small))
        .build()

    /** Null while nobody has looked. */
    private var canDecode: Boolean? = null
    private var isOver = false

    /** The last request, over or not. */
    private var last: ListenableFuture<*>? = null

    override val isHopeless: Boolean get() = film.hasFailed || canDecode == false

    override fun take(placeMs: Long, done: (Shot?) -> Unit) {
        if (canDecode == true) return frame(placeMs, done)
        // Without a decoder Media3 chooses no track, and nobody would ever hear of it.
        worker.executeOr({ main.post { done(null) } }) {
            val can = canDecode(context, picture)
            main.post {
                canDecode = can
                if (can && !isOver) frame(placeMs, done) else done(null)
            }
        }
    }

    private fun frame(placeMs: Long, done: (Shot?) -> Unit) {
        val sinceMs = SystemClock.elapsedRealtime()
        val frame = frames.getFrame(placeMs)
        // The seek is only on its way by now. Who still reads for the last place gives it a moment.
        film.picture(isWanted = true)
        last = frame
        frame.addListener({
            // The next one is only asked for behind this.
            film.picture(isWanted = false)
            val shot = try {
                frame.get().run { Shot(presentationTimeMs, bitmap.toJpeg()) }
                    .also { Log.d(TAG, "A picture for the seek bar after ${SystemClock.elapsedRealtime() - sinceMs} ms") }
            } catch (e: Exception) {
                failed(e)
            } catch (e: OutOfMemoryError) {
                failed(e)
            }
            main.post { done(shot) }
        }, { worker.executeOr({ main.post { done(null) } }, it) })
    }

    /** The words stay here: they may hold an address. */
    private fun failed(e: Throwable): Shot? {
        // What the film's own way has to say of that is said there.
        if (!isOver && !film.hasFailed) Log.i(TAG, "No picture for the seek bar: ${(e.cause ?: e).javaClass.name}")
        return null
    }

    override fun end() {
        isOver = true
        film.end()
        last?.let { LINE.ends(it::isDone) }
        frames.close()
    }

    companion object {
        /** There is one for all of the app. */
        private val LINE = RequestLine(LooperClock())

        /** Null where nothing comes of it any more. */
        fun orNone(context: Context, source: SkySource, network: SourceNetwork, picture: Format): FrameTaker? =
            if (LINE.isBlocked) null else FrameTaker(context, source, network, picture)
    }
}

/** At most [PREVIEW_WIDTH] pixels wide, in its own shape. */
private object Small : MatrixTransformation {
    private val asItIs = Matrix()

    override fun configure(inputWidth: Int, inputHeight: Int): Size = atMost(PREVIEW_WIDTH, inputWidth, inputHeight)

    override fun getMatrix(presentationTimeUs: Long): Matrix = asItIs
}

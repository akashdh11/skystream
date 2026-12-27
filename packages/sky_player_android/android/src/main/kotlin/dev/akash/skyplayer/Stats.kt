package dev.akash.skyplayer

import androidx.media3.common.Format
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.analytics.AnalyticsListener.EventTime
import androidx.media3.exoplayer.audio.AudioSink
import dev.akash.skyplayer.decode.PictureRest
import dev.akash.skyplayer.decode.SoundOut
import dev.akash.skyplayer.decode.soundOut
import dev.akash.skyplayer.net.LineSpeed
import dev.akash.skyplayer.net.SourceNetwork
import dev.akash.skyplayer.store.StoredFilm
import dev.akash.skyplayer.pigeon.StatsMessage
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/**
 * What `stats()` answers for one open.
 *
 * Pictures are counted over all of it. Media3 starts at zero with each ExoPlayer and each time the picture
 * is switched on, and a count that falls would look like a picture that stands.
 */
internal class Stats(
    /** Null where nobody knows. */
    private val isHardware: (decoder: String) -> Boolean?,
    /** Runs what may have to wait for the disk. */
    private val offMain: (Runnable) -> Unit,
) {
    private var exo: ExoPlayer? = null
    private var line: LineSpeed? = null

    /** What loads in place of the ExoPlayer, as soon as there is one. */
    private var film: StoredFilm? = null
    private var rest: PictureRest? = null
    private var videoDecoder: String? = null
    private var audioDecoder: String? = null

    /** Of the decoders that are gone. Null while there was none. */
    private var rendered: Long? = null
    private var dropped = 0L

    @Volatile
    private var cachedBytes = 0L
    private val isReadingCache = AtomicBoolean()

    fun follow(exo: ExoPlayer, line: LineSpeed?, film: StoredFilm? = null, rest: PictureRest? = null) {
        this.exo = exo
        this.line = line
        this.film = film
        this.rest = rest
        exo.addAnalyticsListener(news)
    }

    /** The ExoPlayer goes. What it has counted stays. */
    fun leave() {
        val old = exo ?: return
        exo = null
        if (film?.store == null) line?.leave()
        old.removeAnalyticsListener(news)
        val counters = old.videoDecoderCounters?.apply { ensureUpdated() }
        rendered = countedPictures(counters)
        dropped = countedDrops(counters)
        rest = null
        videoDecoder = null
        audioDecoder = null
    }

    /**
     * [heldBytes] and [budgetBytes] are the buffer's, and [sizeBytes] is the film's, where that is one file. The size of the
     * disk cache is the one of the last look.
     */
    fun read(network: SourceNetwork?, heldBytes: Long?, budgetBytes: Long?, sizeBytes: Long?): StatsMessage {
        val exo = exo
        val store = film?.store
        val counters = exo?.videoDecoderCounters?.apply { ensureUpdated() }
        if (network != null) readCache(network)
        val videoBitrate = exo?.videoFormat?.bitsPerSecond
        val audioBitrate = exo?.audioFormat?.bitsPerSecond
        val lengthMs = exo?.lengthMs?.takeIf { it > 0 }
        val filmBitrate =
            if (sizeBytes != null && lengthMs != null) (sizeBytes * 8_000.0 / lengthMs).toLong()
            else videoBitrate?.plus(audioBitrate ?: 0)
        return StatsMessage(
            droppedFrames = countedDrops(counters),
            route = ENGINE_NAME,
            extra = buildMap {
                if (network != null) put("network", network.stack.label)
                if (cachedBytes > 0) put("disk cache", inMiB(cachedBytes))
                if (budgetBytes != null) put("budget", inMiB(budgetBytes))
                // What tells the app whether a server gives as much as the film needs, by the same names on every engine.
                val speed = network?.line?.bytesPerSecond
                if (speed != null) put("networkBytesPerSecond", speed.toString())
                if (speed != null && (store?.rests ?: (exo?.isLoading == false))) put("networkRests", "true")
                if (store != null) put("film store", "${store.aheadMs / 1_000} s ahead")
                if (filmBitrate != null) put("filmBitsPerSecond", filmBitrate.toString())
            },
            videoDecoder = videoDecoder,
            audioDecoder = audioDecoder,
            hardwareVideo = videoDecoder?.let(isHardware),
            videoBitrate = videoBitrate,
            audioBitrate = audioBitrate,
            bufferedBytes = heldBytes,
            renderedFrames = countedPictures(counters),
        )
    }

    /** Of all decoders so far, and of the one that is there with its [counters]. */
    private fun countedPictures(counters: DecoderCounters?): Long? =
        if (counters == null) rendered else (rendered ?: 0L) + counters.renderedOutputBufferCount

    /** The same for those that were dropped, but for what the way back from a [rest] has cost. */
    private fun countedDrops(counters: DecoderCounters?): Long {
        val now = { counters?.droppedBufferCount ?: 0 }
        return dropped + (rest?.counted(now) ?: now())
    }

    private val news = object : AnalyticsListener {
        override fun onIsLoadingChanged(eventTime: EventTime, isLoading: Boolean) {
            if (film?.store == null) line?.loads(isLoading)
        }

        override fun onVideoDecoderInitialized(eventTime: EventTime, name: String, atMs: Long, tookMs: Long) {
            videoDecoder = name
        }

        override fun onAudioDecoderInitialized(eventTime: EventTime, name: String, atMs: Long, tookMs: Long) {
            audioDecoder = name
        }

        override fun onAudioTrackInitialized(eventTime: EventTime, config: AudioSink.AudioTrackConfig) {
            // It leaves as it is in the file, and whoever decodes it is outside.
            if (soundOut(config) == SoundOut.ENCODED) audioDecoder = null
        }

        override fun onVideoDisabled(eventTime: EventTime, decoderCounters: DecoderCounters) {
            decoderCounters.ensureUpdated()
            rendered = countedPictures(decoderCounters)
            dropped += decoderCounters.droppedBufferCount
            videoDecoder = null
        }

        override fun onAudioDisabled(eventTime: EventTime, decoderCounters: DecoderCounters) {
            audioDecoder = null
        }
    }

    private fun readCache(network: SourceNetwork) {
        if (!isReadingCache.compareAndSet(false, true)) return
        offMain(
            Runnable {
                try {
                    cachedBytes = network.cachedBytes
                } finally {
                    isReadingCache.set(false)
                }
            },
        )
    }

    private val Format.bitsPerSecond get() = bitrate.takeIf { it != Format.NO_VALUE }?.toLong()

    private fun inMiB(bytes: Long) = String.format(Locale.ROOT, "%.1f MiB", bytes / (1024.0 * 1024.0))
}

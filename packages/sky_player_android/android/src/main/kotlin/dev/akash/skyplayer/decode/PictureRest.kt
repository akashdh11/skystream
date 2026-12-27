package dev.akash.skyplayer.decode

import androidx.media3.common.C
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.DecoderCounters
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.PlayerMessage
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.source.SampleStream

/**
 * Whether the picture of one ExoPlayer rests: what is only heard needs none, and to decode it costs more than all the
 * rest. Its track stays chosen, so nobody hears of this, and what is loaded of it stays for the way back.
 *
 * It changes and counts on the playback thread, so that whoever asks there hears the same all along.
 */
internal class PictureRest : PlayerMessage.Target {
    var isOn = false
        private set

    /** Whether the decoder has stopped. Until then it needs all that comes before the next key frame. */
    var hasBegun = false

    /** Whether nothing of the picture is loaded for now, see [dev.akash.skyplayer.net.PictureLoads]. */
    var stopsLoading = false

    private var counters: DecoderCounters? = null

    /** So many pictures that were dropped don't count, and nor does any since there were [from], if that isn't null. */
    private class Excuse(val count: Int, val from: Int?)

    /** One object, as the main thread may look at any time. */
    @Volatile
    private var excuse = Excuse(0, from = null)

    /**
     * Whether the decoder is behind the sound because it began there, on the way back. What it drops until it has caught up
     * says nothing of how fast it is.
     */
    fun excusesDrops(isBehind: Boolean) {
        val from = excuse.from
        if (isBehind == (from != null)) return
        val dropped = counters?.droppedBufferCount ?: return
        excuse = if (from == null) Excuse(excuse.count, dropped) else Excuse(excuse.count + dropped - from, null)
    }

    /** How many of the [dropped] pictures count. For any thread. */
    fun counted(dropped: () -> Int): Int {
        // In this order, or the count could fall again.
        val excuse = excuse
        return (excuse.from ?: dropped()) - excuse.count
    }

    override fun handleMessage(messageType: Int, message: Any?) {
        isOn = messageType == ON
        counters = message as DecoderCounters?
    }

    /** For the main thread. */
    fun set(exo: ExoPlayer, isOn: Boolean) {
        exo.createMessage(this).setType(if (isOn) ON else OFF).setPayload(exo.videoDecoderCounters).send()
    }

    companion object {
        /** The kinds of its messages. Each brings the counters of the decoder, if there is one. */
        const val OFF = 0
        const val ON = 1

        /** Has a decoder of pictures go. It gets another as soon as it is to render again. */
        const val MSG_LET_GO = Renderer.MSG_CUSTOM_BASE + 14
    }
}

/**
 * What a decoder of pictures reads from. While that rests, somebody has to go on in its place: what it would have
 * read is thrown away, and a new format that lies there is kept for it, as it is told only once.
 */
internal class PictureStream(val stream: SampleStream) : SampleStream {
    private val next = DecoderInputBuffer.newNoDataInstance()
    private val seen = FormatHolder()

    /** Whether the decoder gets no key frame any more: where it stops it has to be able to begin again. */
    var isToStop = false

    /** Whether the decoder has got anything since it was sent to a place. */
    private var hasGiven = false

    /**
     * The decoder is sent to a place. It gets what is there, up to the second key frame: the first may lie behind the place,
     * and the film would wait there for ever for a decoder that has nothing.
     */
    fun begins() {
        hasGiven = false
    }

    override fun isReady() = seen.format != null || stream.isReady

    override fun maybeThrowError() = stream.maybeThrowError()

    override fun getFlags() = stream.flags

    override fun skipData(positionUs: Long) = stream.skipData(positionUs)

    override fun readData(formatHolder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int): Int {
        if (isToStop && hasGiven && isAtKeyFrame) return C.RESULT_NOTHING_READ
        val format = seen.format ?: return stream.readData(formatHolder, buffer, readFlags)
            .also { if (it == C.RESULT_BUFFER_READ) hasGiven = true }
        formatHolder.format = format
        formatHolder.drmSession = seen.drmSession
        seen.clear()
        return C.RESULT_FORMAT_READ
    }

    private val isAtKeyFrame get() = look() && next.isKeyFrame && !next.isEndOfStream

    /** Whether the film has come to the key frame that is next. The decoder has shown all before it by then. */
    fun mayStop(positionUs: Long) = isAtKeyFrame && next.timeUs <= positionUs

    /** Throws away what isn't needed at [positionUs], and tells whether that is behind the last picture. */
    fun passes(positionUs: Long): Boolean {
        stream.skipData(positionUs)
        return look() && next.isEndOfStream
    }

    /** Whether there is something to come, which [next] tells of then. */
    private fun look(): Boolean {
        next.clear()
        var result = peek()
        if (result == C.RESULT_FORMAT_READ) result = peek()
        return result == C.RESULT_BUFFER_READ
    }

    private fun peek() = stream.readData(seen, next, SampleStream.FLAG_PEEK or SampleStream.FLAG_OMIT_SAMPLE_DATA)
}

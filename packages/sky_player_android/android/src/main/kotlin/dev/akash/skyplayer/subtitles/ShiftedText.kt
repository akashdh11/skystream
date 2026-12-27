package dev.akash.skyplayer.subtitles

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.ForwardingRenderer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.RendererConfiguration
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream

/** Makes the film's own subtitles later by [delayMs], or earlier where it is less than zero. At once, also while paused. */
internal fun ExoPlayer.shiftText(delayMs: Long) {
    for (i in 0 until rendererCount) {
        val renderer = getRenderer(i) as? ShiftedText ?: continue
        createMessage(renderer).setType(ShiftedText.MSG_DELAY).setPayload(delayMs).send()
    }
}

/**
 * Media3's renderer of the film's own subtitles, which is shown another time than it is: that is how they come
 * later or earlier. The idea is NextLib's `NextTextRenderer`; what it leaves open is settled here.
 *
 * - **They never hold up the film.** Text that comes later ends later, and Media3 waits with the end of the
 *   film for every renderer. It also waits for text whose own playlist can't be had.
 * - **A new delay counts at once.** Media3's renderer forgets a line when it has gone by. So what the track gave
 *   in the last minute is kept, and given once more. That is also what shows after a seek back.
 *
 * The limit: after a seek forward nobody has read the lines from just before that place. With a delay of 5 s
 * the first text may take 5 s.
 *
 * All of it runs on the playback thread.
 */
internal class ShiftedText(private val text: Renderer) : ForwardingRenderer(text) {
    private val lines = KeptLines()
    private var delayUs = 0L

    /** Where the film is, and where its stream begins, as renderers count. */
    private var atUs = 0L
    private var offsetUs = 0L

    /** Whether each line has an end of its own. Others show until the next one, and a gap would make them stay. */
    private var haveEnds = false

    override fun handleMessage(messageType: Int, message: Any?) {
        if (messageType != MSG_DELAY) return super.handleMessage(messageType, message)
        val wanted = message as Long * 1_000
        if (wanted == delayUs) return
        delayUs = wanted
        if (state == Renderer.STATE_DISABLED) return
        val isFinal = isCurrentStreamFinal
        lines.again()
        super.resetPosition(atUs - delayUs, /* sampleStreamIsResetToKeyFrame = */ true)
        // The reset has made it forget.
        if (isFinal) setCurrentStreamFinal()
    }

    override fun enable(
        configuration: RendererConfiguration,
        formats: Array<Format>,
        stream: SampleStream,
        positionUs: Long,
        joining: Boolean,
        mayRenderStartOfStream: Boolean,
        startPositionUs: Long,
        offsetUs: Long,
        mediaPeriodId: MediaSource.MediaPeriodId,
    ) {
        atUs = positionUs
        follow(formats, stream, offsetUs)
        super.enable(
            configuration,
            formats,
            lines,
            positionUs - delayUs,
            joining,
            mayRenderStartOfStream,
            startPositionUs,
            offsetUs,
            mediaPeriodId,
        )
    }

    override fun replaceStream(
        formats: Array<Format>,
        stream: SampleStream,
        startPositionUs: Long,
        offsetUs: Long,
        mediaPeriodId: MediaSource.MediaPeriodId,
    ) {
        follow(formats, stream, offsetUs)
        super.replaceStream(formats, lines, startPositionUs, offsetUs, mediaPeriodId)
    }

    private fun follow(formats: Array<Format>, stream: SampleStream, offsetUs: Long) {
        lines.follow(stream)
        this.offsetUs = offsetUs
        haveEnds = formats[0].run {
            sampleMimeType == MimeTypes.APPLICATION_MEDIA3_CUES &&
                cueReplacementBehavior == Format.CUE_REPLACEMENT_BEHAVIOR_MERGE
        }
    }

    /** Media3 compares it with its own, to see who reads what. */
    override fun getStream(): SampleStream? = if (super.getStream() == null) null else lines.source

    override fun resetPosition(positionUs: Long, sampleStreamIsResetToKeyFrame: Boolean) {
        atUs = positionUs
        // From the new place on the stream gives them itself.
        lines.sought(if (delayUs > 0 && haveEnds) positionUs - offsetUs else null)
        super.resetPosition(positionUs - delayUs, sampleStreamIsResetToKeyFrame)
    }

    override fun render(positionUs: Long, elapsedRealtimeUs: Long) {
        atUs = positionUs
        lines.forgetBefore(positionUs - delayUs - offsetUs - KEPT_US)
        // Media3's takes one line at a time, and a jump may pass over many.
        var turns = 0
        do {
            val taken = lines.taken
            super.render(positionUs - delayUs, elapsedRealtimeUs)
        } while (lines.taken != taken && ++turns < MOST_TURNS)
    }

    override fun isReady() = true
    override fun isEnded() = true

    /** The next part of the film doesn't wait for text of this one that still has to show. */
    override fun hasReadStreamToEnd() = delayUs > 0 || lines.isAtEnd

    companion object {
        /** Its payload is a Long, in milliseconds. Media3's own numbers end below 10 000. */
        const val MSG_DELAY = Renderer.MSG_CUSTOM_BASE + 13

        /** A line that has gone by for longer isn't shown again. */
        private const val KEPT_US = 60_000_000L

        /** So many lines at most in one turn of the playback thread. */
        private const val MOST_TURNS = 100
    }
}

/** What [source] gives, and once more what it gave a short while ago. Encoded, as it comes: a line has 300 bytes. */
private class KeptLines : SampleStream {
    private class Line(val timeUs: Long, val flags: Int, val bytes: ByteArray)

    private val lines = ArrayDeque<Line>()
    private var size = 0

    /** The one to be given next. Behind the last of them it is the [source]'s turn. */
    private var next = 0

    lateinit var source: SampleStream
        private set

    /** How many were read, of either. The end isn't one. */
    var taken = 0L
        private set

    /** Whether all of the [source] has been read. */
    var isAtEnd = false
        private set

    fun follow(stream: SampleStream) {
        source = stream
        sought(null)
    }

    /** Gives all of them once more. */
    fun again() {
        next = 0
    }

    /** The [source] goes on from another place. What was before [toUs] is given once more; null: nothing. */
    fun sought(toUs: Long?) {
        while (lines.isNotEmpty() && (toUs == null || lines.last().timeUs >= toUs)) size -= lines.removeLast().bytes.size
        next = 0
        isAtEnd = false
    }

    fun forgetBefore(timeUs: Long) {
        while (next > 0 && (lines.first().timeUs < timeUs || size > MOST_KEPT)) {
            size -= lines.removeFirst().bytes.size
            next--
        }
    }

    override fun readData(formatHolder: FormatHolder, buffer: DecoderInputBuffer, readFlags: Int): Int {
        val isLook = readFlags and SampleStream.FLAG_PEEK != 0
        val hasBytes = readFlags and SampleStream.FLAG_OMIT_SAMPLE_DATA == 0
        if (next < lines.size && readFlags and SampleStream.FLAG_REQUIRE_FORMAT == 0) {
            val line = lines[next]
            buffer.setFlags(line.flags)
            buffer.timeUs = line.timeUs
            if (hasBytes) {
                buffer.ensureSpaceForWrite(line.bytes.size)
                buffer.data!!.put(line.bytes)
            }
            if (!isLook) {
                next++
                taken++
            }
            return C.RESULT_BUFFER_READ
        }
        val result = source.readData(formatHolder, buffer, readFlags)
        if (result != C.RESULT_BUFFER_READ || isLook) return result
        if (buffer.isEndOfStream) {
            // It may be read again and again, until Media3 knows that nothing follows.
            isAtEnd = true
        } else {
            taken++
            if (hasBytes && !buffer.isEncrypted) keep(buffer)
        }
        return result
    }

    private fun keep(buffer: DecoderInputBuffer) {
        val written = buffer.data?.duplicate() ?: return
        written.flip()
        val bytes = ByteArray(written.remaining()).also(written::get)
        lines += Line(buffer.timeUs, if (buffer.isKeyFrame) C.BUFFER_FLAG_KEY_FRAME else 0, bytes)
        size += bytes.size
        next = lines.size
    }

    override fun isReady() = next < lines.size || source.isReady
    override fun maybeThrowError() = source.maybeThrowError()
    override fun skipData(positionUs: Long) = source.skipData(positionUs)

    private companion object {
        /** Only pictures come to that: a few hundred kilobytes a minute. */
        const val MOST_KEPT = 1024 * 1024
    }
}

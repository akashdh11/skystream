package dev.akash.skyplayer.extract

import android.media.AudioFormat
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.ts.ElementaryStreamReader
import androidx.media3.extractor.ts.TsPayloadReader.TrackIdGenerator

/** The most that a packet can hold: its length has 16 bits. */
private const val MOST_BYTES = 0xFFFF

/** What stands in front of the samples: how many bytes follow, which channels, how fast, and how fine. */
private const val HEAD_BYTES = 4

/**
 * Whose place each channel takes that Android wants, by the number that a Blu-ray has for the loudspeakers. It puts the
 * low tones last, and the seventh and eighth channel in the middle; Android has the low tones fourth, and the sides last.
 * As in FFmpeg's `pcm-bluray.c`.
 */
private val CHANNELS = mapOf(
    1 to "0", 3 to "01", 4 to "012", 5 to "012", 6 to "0123", 7 to "0123", 8 to "01234", 9 to "012534", 10 to "0124536", 11 to "01274536",
).mapValues { (_, order) -> order.map(Char::digitToInt) }

private const val FRONT = AudioFormat.CHANNEL_OUT_FRONT_LEFT or AudioFormat.CHANNEL_OUT_FRONT_RIGHT

/**
 * The loudspeakers of those that Media3 would play on others: it goes by the number of channels alone, and takes three for
 * the front, four for the corners of a room, and seven for two sides, one behind and the low tones.
 */
private val LOUDSPEAKERS = mapOf(
    5 to (FRONT or AudioFormat.CHANNEL_OUT_BACK_CENTER),
    6 to (FRONT or AudioFormat.CHANNEL_OUT_FRONT_CENTER or AudioFormat.CHANNEL_OUT_BACK_CENTER),
    10 to (
        FRONT or AudioFormat.CHANNEL_OUT_FRONT_CENTER or
            AudioFormat.CHANNEL_OUT_BACK_LEFT or AudioFormat.CHANNEL_OUT_BACK_RIGHT or
            AudioFormat.CHANNEL_OUT_SIDE_LEFT or AudioFormat.CHANNEL_OUT_SIDE_RIGHT
        ),
)

private val SAMPLE_RATES = mapOf(1 to 48_000, 4 to 96_000, 5 to 192_000)

/** Reads the plain samples of a Blu-ray. Each packet is a piece of its own, with [HEAD_BYTES] in front. */
internal class LpcmReader(private val language: String?, private val roles: Int, private val container: String) : ElementaryStreamReader {
    private val packet = ParsableByteArray(MOST_BYTES)
    private val samples = ParsableByteArray()
    private var size = 0
    private var timeUs = C.TIME_UNSET
    private var id: String? = null
    private var format: Format? = null
    private lateinit var output: TrackOutput

    override fun createTracks(extractorOutput: ExtractorOutput, idGenerator: TrackIdGenerator) {
        idGenerator.generateNewId()
        id = idGenerator.formatId
        output = extractorOutput.track(idGenerator.trackId, C.TRACK_TYPE_AUDIO)
    }

    override fun seek() {
        size = 0
    }

    override fun packetStarted(pesTimeUs: Long, flags: Int) {
        size = 0
        timeUs = pesTimeUs
    }

    override fun consume(data: ParsableByteArray) {
        val count = minOf(data.bytesLeft(), MOST_BYTES - size)
        data.readBytes(packet.data, size, count)
        size += count
        data.skipBytes(data.bytesLeft())
    }

    override fun packetFinished() {
        if (size <= HEAD_BYTES || timeUs == C.TIME_UNSET) return
        val bytes = packet.data
        val layout = bytes[2].toInt() and 0xFF shr 4
        val channels = CHANNELS[layout] ?: return
        val rate = SAMPLE_RATES[bytes[2].toInt() and 0xF] ?: return
        val width = when (bytes[3].toInt() and 0xFF shr 6) {
            1 -> 2
            2, 3 -> 3 // 20 bits have the place of 24.
            else -> return
        }
        // There is always an even number of them. The last one may be empty.
        val step = (channels.size + 1) / 2 * 2 * width
        val moments = (size - HEAD_BYTES) / step
        if (moments == 0) return
        samples.reset(moments * channels.size * width)
        var next = 0
        for (moment in 0..<moments) {
            val from = HEAD_BYTES + moment * step
            for (channel in channels) {
                // The first byte of a sample is its highest here, and its lowest in Android.
                for (byte in width - 1 downTo 0) samples.data[next++] = bytes[from + channel * width + byte]
            }
        }
        val encoding = if (width == 2) C.ENCODING_PCM_16BIT else C.ENCODING_PCM_24BIT
        tell(channels.size, LOUDSPEAKERS[layout] ?: Format.NO_VALUE, rate, encoding)
        output.sampleData(samples, next)
        output.sampleMetadata(timeUs, C.BUFFER_FLAG_KEY_FRAME, next, 0, null)
        size = 0
    }

    private fun tell(channels: Int, loudspeakers: Int, rate: Int, encoding: Int) {
        val last = format
        if (last?.channelCount == channels && last.channelMask == loudspeakers && last.sampleRate == rate &&
            last.pcmEncoding == encoding
        ) {
            return
        }
        format = Format.Builder()
            .setId(id)
            .setContainerMimeType(container)
            .setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setChannelCount(channels)
            .setChannelMask(loudspeakers)
            .setSampleRate(rate)
            .setPcmEncoding(encoding)
            .setLanguage(language)
            .setRoleFlags(roles)
            .build()
            .also(output::format)
    }
}

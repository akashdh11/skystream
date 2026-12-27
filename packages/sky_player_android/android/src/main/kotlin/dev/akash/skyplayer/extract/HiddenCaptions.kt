package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.container.NalUnitUtil
import androidx.media3.container.ReorderingBufferQueue
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.exoplayer.hls.playlist.HlsMultivariantPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylist
import androidx.media3.exoplayer.hls.playlist.HlsPlaylistParserFactory
import androidx.media3.exoplayer.upstream.ParsingLoadable
import androidx.media3.extractor.CeaUtil
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.TrackOutput
import dev.akash.skyplayer.net.with
import java.io.EOFException

/** Two channels in each of the two fields that a television's picture had. */
private const val CHANNELS = 4

/** Farther than Media3's own numbers go: the tracks of an MP4 count from 0 on, a transport stream's by its packets. */
private const val APART = 1 shl 24

/** Ends the id of a format that is one of these, before the number of its channel. */
private const val MARK = "/hidden-cc"

/** So many samples of a channel wait for its first word, a few seconds of them. */
private const val MOST_HELD = 100

/** No message with captions is anywhere near as long, and a unit that says so is broken. */
private const val MOST_BYTES = 1 shl 16

/**
 * The channel of captions that this format stands for if they lie in the picture and nobody says so. They are to be
 * offered once they are [HiddenCaptions.seen]. Null for any other format.
 */
internal val Format.hiddenChannel: Int?
    get() = id?.substringAfterLast(MARK, "")?.toIntOrNull()?.takeIf { sampleMimeType == MimeTypes.APPLICATION_CEA608 }

/** One of the four, in place of [this], which says nothing. */
private fun Format.ofChannel(channel: Int) =
    buildUpon().setId("${id.orEmpty()}$MARK$channel").setAccessibilityChannel(channel).build()

/** What a picture has of captions, kept for later. */
private class Sample(private val timeUs: Long, private val flags: Int, private val data: ByteArray) {
    fun into(track: TrackOutput) {
        track.sampleData(ParsableByteArray(data), data.size)
        track.sampleMetadata(timeUs, flags, data.size, /* offset= */ 0, /* cryptoData= */ null)
    }
}

/** Media3 hands over bytes in a shorter way too, which its own class passes on past whoever only knows the longer one. */
private abstract class Passing(track: TrackOutput) : ForwardingTrackOutput(track) {
    override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean): Int =
        sampleData(input, length, allowEndOfInput, TrackOutput.SAMPLE_DATA_PART_MAIN)

    override fun sampleData(data: ParsableByteArray, length: Int) = sampleData(data, length, TrackOutput.SAMPLE_DATA_PART_MAIN)
}

/** Captions of which nothing is known. */
private val UNNAMED = Format.Builder().setSampleMimeType(MimeTypes.APPLICATION_CEA608).build()

/**
 * The captions of American television (CEA-608) lie in the picture itself, in up to four channels, and many an HLS stream
 * carries them without a word in its playlist. Most streams have none, and many send empty ones without an end. So each
 * channel has a track of its own from the start, for a player can't add one later, and it is [seen] as soon as something
 * is said in it, until the source ends. [onSeen] hears of that on the thread that loads.
 *
 * Where the playlist names captions, or says that there are none, that holds.
 */
internal class HiddenCaptions(private val onSeen: () -> Unit) {
    /** The channels in which something has been said, of 1 to 4. */
    @Volatile
    var seen: Set<Int> = emptySet()
        private set

    @Synchronized
    private fun see(channel: Int) {
        if (channel in seen) return
        seen += channel
        onSeen()
    }

    /**
     * Has a playlist of [inner] name all four where it says nothing. Where that names the codecs as well, which most do,
     * Media3 lists the tracks by the playlist alone, and leaves out what is in the stream besides
     * (`HlsMediaPeriod.buildAndPrepareMainSampleStreamWrapper`).
     */
    fun over(inner: HlsPlaylistParserFactory): HlsPlaylistParserFactory = object : HlsPlaylistParserFactory by inner {
        override fun createPlaylistParser() = inner.createPlaylistParser().let { parser ->
            ParsingLoadable.Parser<HlsPlaylist> { uri, input ->
                val playlist = parser.parse(uri, input)
                val isUnsaid = playlist is HlsMultivariantPlaylist && playlist.muxedCaptionFormats == null
                if (isUnsaid) playlist.with(muxedCaptionFormats = (1..CHANNELS).map(UNNAMED::ofChannel)) else playlist
            }
        }
    }

    /** Has the readers of [media3] find them. They hear nothing of the four, so a transport stream may name its own. */
    fun over(media3: HlsExtractorFactory): HlsExtractorFactory = object : ForwardingHlsExtractors(media3) {
        override fun createExtractor(
            uri: Uri,
            format: Format,
            muxedCaptionFormats: List<Format>?,
            timestampAdjuster: TimestampAdjuster,
            responseHeaders: Map<String, List<String>>,
            sniffingExtractorInput: ExtractorInput,
            playerId: PlayerId,
        ): HlsMediaChunkExtractor {
            val isUnsaid = muxedCaptionFormats == null || muxedCaptionFormats.any { it.hiddenChannel != null }
            val reader = media3.createExtractor(
                uri,
                format,
                muxedCaptionFormats.takeUnless { isUnsaid },
                timestampAdjuster,
                responseHeaders,
                sniffingExtractorInput,
                playerId,
            )
            return if (isUnsaid) Reader(reader) else reader
        }
    }

    private inner class Reader(private val media3: HlsMediaChunkExtractor) : HlsMediaChunkExtractor by media3 {
        override fun init(extractorOutput: ExtractorOutput) = media3.init(over(extractorOutput))

        override fun recreate(): HlsMediaChunkExtractor = Reader(media3.recreate())
    }

    private fun over(output: ExtractorOutput) = object : ForwardingExtractorOutput(output) {
        override fun track(id: Int, type: Int): TrackOutput {
            val track = super.track(id, type)
            // Media3 has no place for it, and [LostHlsPictures] has to see that.
            if (track is DiscardingTrackOutput) return track
            return when (type) {
                C.TRACK_TYPE_TEXT -> Unnamed(track) { super.track(id + (it - 1) * APART, type) }
                C.TRACK_TYPE_VIDEO -> Mp4Picture(track) { super.track(it * APART, C.TRACK_TYPE_TEXT) }
                else -> track
            }
        }
    }

    /**
     * In a transport stream Media3 looks for captions by itself, and has one [track] for all channels. As it turns out to
     * be that, it's the first channel's, and [track] of 2 to 4 gives the others.
     */
    private inner class Unnamed(private val first: TrackOutput, private val track: (channel: Int) -> TrackOutput) :
        Passing(first) {
        /** Null for any other text. */
        private var channels: Channels? = null

        override fun format(format: Format) {
            val isUnnamed = format.sampleMimeType == MimeTypes.APPLICATION_CEA608 &&
                format.accessibilityChannel == Format.NO_VALUE && format.language == null && format.label == null
            if (!isUnnamed) {
                channels = null
                return super.format(format)
            }
            val all = channels ?: Channels(listOf(first) + (2..CHANNELS).map(track)).also { channels = it }
            all.format(format)
        }

        override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) =
            channels?.sampleData(data, length, sampleDataPart) ?: super.sampleData(data, length, sampleDataPart)

        override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int): Int {
            check(channels == null) { "Captions come out of a picture that has been read" }
            return super.sampleData(input, length, allowEndOfInput, sampleDataPart)
        }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) =
            channels?.sampleMetadata(timeUs, flags, size, offset, cryptoData)
                ?: super.sampleMetadata(timeUs, flags, size, offset, cryptoData)
    }

    /**
     * The picture of an MP4, in whose messages captions may lie. Media3 looks into those only where it is told a format of
     * captions beforehand. But then it reads ahead in each unit, and breaks off at an empty one, which some files are filled
     * up with (`FragmentedMp4Extractor.readSample`). So this looks at what goes by, and changes nothing of it.
     *
     * Media3 hands on four bytes for each unit's beginning, then its content, and asks for all that is left of it each time.
     */
    private inner class Mp4Picture(picture: TrackOutput, private val track: (channel: Int) -> TrackOutput) :
        Passing(picture) {
        private var channels: Channels? = null
        private lateinit var format: Format

        /** The bytes that say what a unit is. 0 where there are no units, or not in an MP4. */
        private var headSize = 0

        /** The unit that goes by, as long as it may be a message. */
        private var unit = ByteArray(256)
        private var size = 0
        private var isLooking = false

        /** The messages of the picture that goes by, without their heads. */
        private val messages = mutableListOf<ParsableByteArray>()
        private val piece = ParsableByteArray()

        /** Pictures come as they are decoded, captions as they are shown. */
        private val inOrder = ReorderingBufferQueue { timeUs, message ->
            CeaUtil.consume(timeUs, message, arrayOf<TrackOutput>(channels!!))
        }

        override fun format(format: Format) {
            super.format(format)
            this.format = format
            val isMp4 = format.containerMimeType == MimeTypes.VIDEO_MP4
            headSize = if (isMp4) NalUnitUtil.numberOfBytesInNalUnitHeader(format) else 0
            isLooking = false
            if (headSize == 0) return
            inOrder.setMaxSize(format.maxNumReorderSamples.coerceAtLeast(0))
            if (channels == null) channels = Channels((1..CHANNELS).map(track)).also { it.format(UNNAMED) }
        }

        override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) {
            if (headSize > 0 && length > 0 && sampleDataPart == TrackOutput.SAMPLE_DATA_PART_MAIN) {
                if (length == 4 && data.peekInt() == 1) {
                    size = 0
                    isLooking = true
                } else if (isLooking) {
                    grow(length)
                    data.data.copyInto(unit, size, data.position, data.position + length)
                    size += length
                    isLooking = isMessage()
                }
            }
            super.sampleData(data, length, sampleDataPart)
        }

        override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int): Int {
            if (isLooking && size + length > MOST_BYTES && size >= headSize) isLooking = false
            if (!isLooking || sampleDataPart != TrackOutput.SAMPLE_DATA_PART_MAIN) {
                return super.sampleData(input, length, allowEndOfInput, sampleDataPart)
            }
            val wanted = if (size < headSize) minOf(headSize - size, length) else length
            grow(wanted)
            val count = input.read(unit, size, wanted)
            if (count == C.RESULT_END_OF_INPUT) return if (allowEndOfInput) count else throw EOFException()
            piece.reset(unit, size + count)
            piece.position = size
            super.sampleData(piece, count, sampleDataPart)
            size += count
            isLooking = isMessage()
            if (isLooking && count == length) {
                isLooking = false
                val end = NalUnitUtil.unescapeStream(unit, size)
                if (end > headSize) messages += ParsableByteArray(unit.copyOfRange(headSize, end))
            }
            return count
        }

        private fun grow(more: Int) {
            if (size + more > unit.size) unit = unit.copyOf(maxOf(size + more, 2 * unit.size))
        }

        /** Or may be one, as long as not enough of it is there. */
        private fun isMessage() = size < headSize || NalUnitUtil.isNalUnitSei(format, unit, 0)

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) {
            super.sampleMetadata(timeUs, flags, size, offset, cryptoData)
            for (message in messages) inOrder.add(timeUs, message)
            messages.clear()
            if (flags and C.BUFFER_FLAG_END_OF_STREAM != 0) inOrder.flush()
        }
    }

    /**
     * Captions of which nobody says whose they are, for [tracks], one for each channel. A track gets nothing before its channel
     * is seen. Then it gets what has come since that caption's beginning, without which nobody could show it, and from there
     * on all, so that a player that is switched to it has them at once.
     */
    private inner class Channels(private val tracks: List<TrackOutput>) : TrackOutput {
        /** What has come since each channel's last caption began, as long as the channel isn't seen. */
        private val waiting = arrayOfNulls<MutableList<Sample>>(CHANNELS)
        private val words = CaptionWords(onBegin = { if (it !in seen) waiting[it - 1] = mutableListOf() }, onWord = ::see)
        private val sample = ParsableByteArray()

        override fun format(format: Format) = tracks.forEachIndexed { index, track -> track.format(format.ofChannel(index + 1)) }

        override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int): Int =
            error("Captions come out of a picture that has been read")

        override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) {
            val there = sample.limit()
            sample.ensureCapacity(there + length)
            sample.setLimit(there + length)
            data.readBytes(sample.data, there, length)
        }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) {
            words.read(sample.data, sample.limit())
            val now by lazy(LazyThreadSafetyMode.NONE) { Sample(timeUs, flags, sample.data.copyOf(sample.limit())) }
            val seen = seen
            for ((index, track) in tracks.withIndex()) {
                val before = waiting[index]
                if (index + 1 in seen) {
                    before?.forEach { it.into(track) }
                    waiting[index] = null
                    sample.position = 0
                    track.sampleData(sample, sample.limit())
                    track.sampleMetadata(timeUs, flags, size, offset, cryptoData)
                } else if (before != null) {
                    if (before.size < MOST_HELD) before += now else waiting[index] = null
                }
            }
            sample.reset(0)
        }
    }
}

/**
 * Tells [onWord] of each channel of CEA-608 in which something is written, by the rules of Media3's own decoder
 * (`Cea608Decoder.decode`), and [onBegin] of each order that a caption begins with. Its two fields go on beside each other,
 * and each serves two channels in turn. In between comes what is no caption: a station's name, a whole page of text. Before a
 * field's first order nobody knows whose words they are.
 */
internal class CaptionWords(
    private val onBegin: (channel: Int) -> Unit = {},
    private val onWord: (channel: Int) -> Unit,
) {
    private class Field {
        var channel: Int? = null
        var isCaption = true
    }

    private val fields = listOf(Field(), Field())

    /** [data] has [size] bytes of them, three for each two letters or order. */
    fun read(data: ByteArray, size: Int) {
        for (at in 0..size - 3 step 3) {
            val kind = data[at].toInt()
            // Not in use, or of the younger CEA-708.
            if (kind and IS_VALID == 0 || kind and IS_708 != 0) continue
            if (!isWhole(data[at + 1]) || !isWhole(data[at + 2])) continue
            read(kind and IS_SECOND_FIELD, data[at + 1].toInt() and 0x7F, data[at + 2].toInt() and 0x7F)
        }
    }

    private fun isWhole(byte: Byte) = Integer.bitCount(byte.toInt() and 0xFF) % 2 == 1

    private fun read(number: Int, one: Int, two: Int) {
        val field = fields[number]
        val isWord = when (one) {
            0 -> return
            in 0x01..0x0F -> {
                field.isCaption = false
                return
            }
            in 0x10..0x1F -> {
                val channel = 2 * number + 1 + (one shr 3 and 1)
                field.channel = channel
                if (one and 0xF6 == 0x14) {
                    field.isCaption = two in BEGINS || two == SHOW || two !in TEXTS && field.isCaption
                    if (two in BEGINS) onBegin(channel)
                }
                // Letters with an accent, and a note for music.
                one and 0xF7 == 0x11 && two and 0xF0 == 0x30 || one and 0xF6 == 0x12 && two and 0xE0 == 0x20
            }
            else -> one > ' '.code || two > ' '.code
        }
        if (isWord && field.isCaption) field.channel?.let(onWord)
    }

    private companion object {
        const val IS_VALID = 4
        const val IS_708 = 2
        const val IS_SECOND_FIELD = 1

        /** The orders that a caption begins with, for one that comes at once, by lines or word by word. */
        val BEGINS = setOf(0x20, 0x25, 0x26, 0x27, 0x29)

        /** Shows the one that has come meanwhile. */
        const val SHOW = 0x2F

        /** Those that begin a page of text. */
        val TEXTS = setOf(0x2A, 0x2B)
    }
}

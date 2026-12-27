package dev.akash.skyplayer.extract

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceUtil
import androidx.media3.datasource.DataSpec
import androidx.media3.extractor.ChunkIndex
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ForwardingExtractor
import androidx.media3.extractor.ForwardingExtractorInput
import androidx.media3.extractor.ForwardingExtractorOutput
import androidx.media3.extractor.ForwardingTrackOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekMap.SeekPoints
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.TrackOutput
import dev.akash.skyplayer.errors.isCancelled
import dev.akash.skyplayer.net.Spare
import dev.akash.skyplayer.store.withoutMark
import java.io.EOFException
import java.io.IOException
import java.net.SocketTimeoutException

/** So much is here of picture and sound before the end is asked for: that may take a moment, and nobody is to wait for it. */
private const val ENOUGH_US = 8_000_000L

/** A track may have nothing there. The others don't wait for it for longer. */
private const val MORE_THAN_ENOUGH_US = 4 * ENOUGH_US

/** So much of a file's end is asked for. A table of four hours lies in there, with a fragment every two seconds. */
private const val END_BYTES = 256 shl 10

/** For so long the film waits for its end, all in all. */
private const val LONGEST_MS = 8_000L

/** No film is longer: a hundred hours. */
internal const val LONGEST_FILM_US = 360_000_000_000L

/** By so much a table may count otherwise than an index in front. */
private const val SAME_TIME_US = 1_000_000L

/** Media3 takes a last sample to be this long. */
private const val LAST_SAMPLE_US = 10_000L

/** A length that is wrong by less stays as it was told. */
private const val HARDLY_WRONG_US = 500_000L

/** Where the fragments of a film begin, and at what times. Both only go forward. */
internal class Fragments(private val timesUs: LongArray, private val places: LongArray) {
    val lastUs get() = timesUs.last()
    val lastAt get() = places.last()

    /** The time of the first one that begins in the [stretch] of the file, if any does. */
    fun timeIn(stretch: LongRange): Long? {
        val found = places.binarySearch(stretch.first)
        val at = if (found >= 0) found else -found - 1
        return if (at < places.size && places[at] in stretch) timesUs[at] else null
    }

    /** Nobody says how long the last one is: no longer than the longest, or most likely not. Null for a single one. */
    val lengthUs: Long? get() = (1..<timesUs.size).maxOfOrNull { timesUs[it] - timesUs[it - 1] }?.let { lastUs + it }

    fun around(timeUs: Long): SeekPoints {
        val found = timesUs.binarySearch(timeUs)
        val at = if (found >= 0) found else (-found - 2).coerceAtLeast(0)
        val point = SeekPoint(timesUs[at], places[at])
        if (point.timeUs >= timeUs || at == places.lastIndex) return SeekPoints(point)
        return SeekPoints(point, SeekPoint(timesUs[at + 1], places[at + 1]))
    }
}

/**
 * What the end of a fragmented MP4 has said. It lives as long as the open: the next extractor of the same film knows it from
 * its first moment, and where there was no answer, it doesn't ask again.
 */
internal class FragmentIndex {
    private class Table(val fileBytes: Long, val fragments: Fragments)

    @Volatile
    private var table: Table? = null

    @Volatile
    private var isAnswered = false

    /** Where the end is asked for, once the film has shown that it says too little in front. */
    @Volatile
    private var endAt = C.INDEX_UNSET.toLong()

    /** Whoever goes elsewhere before the end has come asks for it once more. */
    val mayAsk get() = !isAnswered

    /** Another extractor begins at the film's start. The last one may have been let go on its way to the end. */
    fun begins() {
        endAt = C.INDEX_UNSET.toLong()
    }

    /** The film of so many [bytes] says too little in front. Gives the place of its end. */
    fun endOf(bytes: Long): Long = (bytes - END_BYTES).also { endAt = it }

    /** Whether [place] is that of the end, and wanted for its table. The loader opens it before the extractor hears of it. */
    fun isEnd(place: Long) = !isAnswered && place == endAt

    /** The end of a film of so many [bytes] has come, with a table or without one, or it can't be had. */
    fun answers(bytes: Long, fragments: Fragments?) {
        isAnswered = true
        table = fragments?.let { Table(bytes, it) }
    }

    fun of(bytes: Long): Fragments? = table?.takeIf { it.fileBytes == bytes }?.fragments
}

/**
 * [media3], the extractor for an MP4 in fragments, for a film that doesn't say in front how long it is, or where in it
 * something lies. ffmpeg writes most of them so, with a table of all fragments at the end ("mfra").
 *
 * Where no index lies in front, Media3 reads that table before the film begins, and doesn't say what it means for the length.
 * Where one lies in front of each fragment ("sidx"), Media3 knows no more of the film than what has come, or on the device
 * reads all of it first. So its end is asked for: once the film has begun, and only whoever begins farther on waits for that,
 * or at once for a film that is [here][isOnDevice]. Between two samples Media3 doesn't notice that somebody was elsewhere.
 *
 * Without a table, or with one that makes no sense, a film on the device stays as Media3 has it, and any other is sought in by
 * what has been read of it ([readIndex]).
 */
internal class FragmentedFilm(
    media3: Extractor,
    private val index: FragmentIndex,
    private val readIndex: ReadIndex,
    private val isOnDevice: Boolean,
) : ForwardingExtractor(media3) {
    private val tracks = Mp4Tracks()
    private var areTracksKnown = false
    private var output: ExtractorOutput = ExtractorOutput.PLACEHOLDER
    private var fileBytes = C.LENGTH_UNSET.toLong()
    private val reached = mutableListOf<Reached>()
    private var reachedUs = 0L

    /** The last that Media3 has said, whether that is of a part only, and what stands in its place. */
    private var said: SeekMap = SeekMap.Unseekable(C.TIME_UNSET)
    private var isOfPart = false
    private var whole: Whole? = null
    private var isByRead = false
    private var withoutIndexes: WithoutIndexes? = null

    private val mayAsk
        get() = isOfPart && whole == null && !isByRead && fileBytes > 2 * END_BYTES && index.mayAsk

    /** Where the end is read next, while it is. */
    private var endAt: Long? = null

    /** Where the film goes on, and to which time, if that is a jump that waits for its end. */
    private var goesTo: Long? = null
    private var jumpUs: Long? = null

    /** What has to be read through on the way to a place that nobody knows. */
    private var missing = 0L

    /** What ends before that is of no use to whoever is on this way, and is passed by, for now as far as to [passesTo]. */
    private var neededFromUs = 0L
    private var passesTo = 0L

    /** The film in all: its [points], and its length. In its last fragment, from [lastUs] on, that is seen to be shorter. */
    private class Whole(val lastUs: Long, private val lengthUs: Long, private val points: (Long) -> SeekPoints) : SeekMap {
        override fun isSeekable() = true

        override fun getDurationUs() = lengthUs

        override fun getSeekPoints(timeUs: Long) = points(timeUs)

        fun within(lengthUs: Long) = Whole(lastUs, lengthUs, points)
    }

    override fun init(output: ExtractorOutput) {
        this.output = output
        super.init(object : ForwardingExtractorOutput(output) {
            override fun track(id: Int, type: Int): TrackOutput {
                val track = super.track(id, type)
                return if (type == C.TRACK_TYPE_VIDEO || type == C.TRACK_TYPE_AUDIO) Reached(track).also(reached::add) else track
            }

            override fun endTracks() {
                areTracksKnown = true
                super.endTracks()
            }

            override fun seekMap(seekMap: SeekMap) = says(seekMap)
        })
    }

    private inner class Reached(track: TrackOutput) : ForwardingTrackOutput(track) {
        private var fromUs = C.TIME_UNSET

        /** How much of it is here since the last jump. */
        var aheadUs = 0L
            private set

        fun beginsAt(timeUs: Long) {
            fromUs = if (timeUs > 0) timeUs else C.TIME_UNSET
            aheadUs = 0
        }

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) {
            if (fromUs == C.TIME_UNSET) fromUs = timeUs
            aheadUs = maxOf(aheadUs, timeUs - fromUs)
            reachedUs = maxOf(reachedUs, timeUs)
            super.sampleMetadata(timeUs, flags, size, offset, cryptoData)
        }
    }

    /** Whether the film plays for a while by what is here. ffmpeg writes all pictures of a fragment in front of its sound. */
    private val hasEnough
        get() = isOnDevice || reached.isNotEmpty() &&
            (reached.all { it.aheadUs >= ENOUGH_US } || reached.any { it.aheadUs >= MORE_THAN_ENOUGH_US })

    private fun says(map: SeekMap) {
        // The index of each further fragment says less.
        if (whole != null) return
        said = map
        if (isByRead) return notes()
        isOfPart = map is ChunkIndex && isOfPart(map)
        val byMedia3 = if (map.isSeekable && map !is ChunkIndex && !hasLength(map)) wholeOf(map) else null
        val table = if (isOfPart) index.of(fileBytes)?.takeIf(::fits) else null
        when {
            byMedia3 != null -> tells(byMedia3)
            table != null -> tells(wholeOf(table))
            mayAsk -> output.seekMap(SoFar(map, index.endOf(fileBytes)))
            isOfPart && !isOnDevice -> goesByWhatIsRead()
            else -> output.seekMap(map)
        }
    }

    /**
     * What Media3 knows of the film. It has no length: one that grows counts for none, and so would the right one behind it.
     * And whoever goes farther on is led to the film's end first, for the loader opens a place before [seek] hears of it.
     */
    private class SoFar(private val map: SeekMap, private val endAt: Long) : SeekMap by map {
        override fun getDurationUs() = C.TIME_UNSET

        override fun getSeekPoints(timeUs: Long) =
            if (timeUs < map.durationUs) map.getSeekPoints(timeUs) else SeekPoints(SeekPoint(timeUs, endAt))
    }

    /** Whether the [map] ends long before the film. What is of all of it leaves out no more than what lies behind that. */
    private fun isOfPart(map: ChunkIndex) = map.length > 0 && fileBytes != C.LENGTH_UNSET.toLong() &&
        fileBytes - map.offsets.last() - map.sizes.last() > fileBytes / 10

    /** ffmpeg writes the length of the first fragment as the film's, if it doesn't leave it out. */
    private fun hasLength(map: SeekMap) =
        map.durationUs != C.TIME_UNSET && map.durationUs >= map.getSeekPoints(Long.MAX_VALUE).first.timeUs

    private fun wholeOf(fragments: Fragments) = Whole(fragments.lastUs, checkNotNull(fragments.lengthUs), fragments::around)

    /** Media3 has read the table by itself. Null where that has one fragment only, or makes no sense. */
    private fun wholeOf(map: SeekMap): Whole? {
        val last = map.getSeekPoints(Long.MAX_VALUE).first
        if (last.timeUs !in 0..LONGEST_FILM_US || fileBytes != C.LENGTH_UNSET.toLong() && last.position >= fileBytes) return null
        val points = generateSequence(last) { behind ->
            map.getSeekPoints(behind.timeUs - 1).first.takeIf { behind.timeUs > 0 && it.position < behind.position }
        }.toList().asReversed()
        val fragments = Fragments(LongArray(points.size) { points[it].timeUs }, LongArray(points.size) { points[it].position })
        return Whole(last.timeUs, fragments.lengthUs ?: return null, map::getSeekPoints)
    }

    /** Whether the table is this film's: each fragment that has come lies where that says, and at that time. */
    private fun fits(table: Fragments): Boolean {
        val come = said as ChunkIndex
        return table.lengthUs != null && table.lastAt < fileBytes && come.offsets.indices.all {
            // One may begin without a key frame, but not the first.
            val timeUs = table.timeIn(come.offsets[it]..<come.offsets[it] + come.sizes[it]) ?: return@all it > 0
            timeUs in come.timesUs[it] - SAME_TIME_US..come.timesUs[it] + come.durationsUs[it] + SAME_TIME_US
        }
    }

    private fun tells(map: Whole) {
        whole = map
        output.seekMap(map)
    }

    /**
     * The end can't be had, or knows nothing of it. So it is sought in as a Matroska film without an index is: by what has been
     * read of it, and beyond that by reading on, if that isn't too much.
     */
    private fun goesByWhatIsRead() {
        isByRead = true
        readIndex.begins(C.TIME_UNSET, (said as ChunkIndex).offsets[0], fileBytes)
        notes()
        output.seekMap(readIndex)
    }

    private fun notes() {
        val come = said as? ChunkIndex ?: return
        val from = come.timesUs.indexOfLast { !readIndex.isBeyond(it) } + 1
        for (i in from..<come.length) readIndex.add(come.timesUs[i], come.offsets[i], come.durationsUs[i])
    }

    /** How much lies between what is known and [timeUs], if it goes on as so far. */
    private fun bytesTo(timeUs: Long): Long {
        val come = said as? ChunkIndex ?: return 0
        val bytesPerUs = come.sizes.sumOf(Int::toLong).toDouble() / come.durationsUs.sum().coerceAtLeast(1)
        return ((timeUs - readIndex.lastUs) * bytesPerUs).toLong()
    }

    override fun seek(position: Long, timeUs: Long) {
        if (!areTracksKnown) tracks.forget()
        reached.forEach { it.beginsAt(timeUs) }
        // Whoever was on the way to the end asks for it later, or now once more.
        endAt = null
        goesTo = null
        jumpUs = null
        missing = 0
        neededFromUs = 0
        passesTo = 0
        if (!mayAsk || timeUs < said.durationUs) return jumps(position, timeUs)
        asksForEnd()
        goesTo = position
        jumpUs = timeUs
    }

    /** Whoever asks for [position] may not have heard of all places yet, or was led to the end. */
    private fun jumps(position: Long, timeUs: Long) {
        val map = whole ?: if (isByRead) readIndex else said
        val to = if (isOfPart && timeUs > 0) map.getSeekPoints(timeUs).first.position else position
        if (map === readIndex && readIndex.isBeyond(timeUs)) {
            missing = bytesTo(timeUs)
            neededFromUs = timeUs - readIndex.leadUs
        }
        goesTo = to
        jumpUs = null
        super.seek(to, timeUs)
    }

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int {
        if (endAt == null) {
            fileBytes = input.length
            if (mayAsk && hasEnough) {
                goesTo = input.position
                asksForEnd()
            }
        }
        endAt?.let {
            // So it is too where a connection broke on the way.
            if (input.position != it) return seekPosition.goTo(it)
            isBack(tableIn(input))
        }
        if (missing > 0) missing.let {
            missing = 0
            readIndex.readsThrough(it)
        }
        goesTo?.let { if (it != input.position) return seekPosition.goTo(it) }
        goesTo = null
        val seen = when {
            !areTracksKnown -> WithoutIndexes(BoxInput(input, tracks))
            isOfPart -> withoutIndexes?.takeIf { it.of === input } ?: WithoutIndexes(input).also { withoutIndexes = it }
            else -> input
        }
        val result = super.read(seen, seekPosition)
        if (result == Extractor.RESULT_END_OF_INPUT) isThrough()
        return result
    }

    /**
     * Behind the first one, Media3 passes by the indexes of the fragments: they say nothing new, or on the device nothing yet.
     * There it would gather them all at the second one.
     *
     * And on the way to a place that nobody has read, it passes by the fragments before that: it would keep and decode all
     * their pictures.
     */
    private inner class WithoutIndexes(val of: ExtractorInput) : ForwardingExtractorInput(of) {
        override fun readFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean {
            // Where a fragment begins, nothing else is read than the head of its first box.
            if (offset == 0 && length == Mp4Pictures.HEADER) passes(of)
            val isThere = super.readFully(target, offset, length, allowEndOfInput)
            val isHeader = isThere && offset == 0 && length == Mp4Pictures.HEADER
            val isUseless = isOfPart && (whole != null || isOnDevice && mayAsk)
            if (isHeader && isUseless && target.letters(4, length) == "sidx") "free".toByteArray().copyInto(target, 4)
            return isThere
        }
    }

    /** In pieces that count: where a connection breaks, the next one goes on from there. */
    private fun passes(input: ExtractorInput) {
        while (true) {
            if (input.position >= passesTo) passesTo = uselessTo(input.position) ?: return
            if (input.skip((passesTo - input.position).toInt()) == C.RESULT_END_OF_INPUT) return
        }
    }

    /** Where the fragment at [place] ends, if it is one that nobody needs. */
    private fun uselessTo(place: Long): Long? {
        val come = (said as? ChunkIndex)?.takeIf { isByRead && neededFromUs > 0 } ?: return null
        val at = come.offsets.binarySearch(place)
        return if (at < 0 || come.timesUs[at] + come.durationsUs[at] > neededFromUs) null else place + come.sizes[at]
    }

    private fun PositionHolder.goTo(place: Long): Int {
        position = place
        return Extractor.RESULT_SEEK
    }

    private fun asksForEnd() {
        endAt = index.endOf(fileBytes)
    }

    /** The table is the last thing in the file, and its last box says how long it is. Null where there is none, or a longer one. */
    private fun tableIn(input: ExtractorInput): Fragments? {
        val bytes = ByteArray(END_BYTES)
        try {
            input.readFully(bytes, 0, bytes.size)
        } catch (_: EOFException) {
            return null
        }
        if (bytes.letters(bytes.size - 12, bytes.size) != "mfro") return null
        val size = bytes.long(bytes.size - 4, 4, bytes.size)?.takeIf { it <= bytes.size } ?: return null
        return tracks.fragments(bytes, (bytes.size - size).toInt())?.takeIf(::fits)
    }

    /** From the end, with its [table] or without one. */
    private fun isBack(table: Fragments?) {
        endAt = null
        index.answers(fileBytes, table)
        if (table != null) tells(wholeOf(table)) else if (isOnDevice) output.seekMap(said) else goesByWhatIsRead()
        jumpUs?.let { jumps(checkNotNull(goesTo), it) }
    }

    /** All has been read. If that was the last fragment too, it is known now how long that is. */
    private fun isThrough() {
        val whole = whole ?: return
        val lengthUs = reachedUs + LAST_SAMPLE_US
        if (reachedUs >= whole.lastUs && lengthUs < whole.durationUs - HARDLY_WRONG_US) tells(whole.within(lengthUs))
    }
}

/**
 * A film's [source], where its end may be asked for only for the table there ([FragmentIndex.isEnd]). The server may refuse
 * that, break off, or say nothing for long: that is as if there were nothing. The film itself goes on.
 *
 * That request says where it ends. A server that wants to hear this takes it at once.
 */
internal class EndOrNothing(
    private val source: DataSource,
    private val index: FragmentIndex,
    private val nowMs: () -> Long = { System.nanoTime() / 1_000_000 },
) : DataSource by source {
    private var asked = Uri.EMPTY
    private var isEnd = false
    private var instead: Uri? = null
    private var untilMs = 0L

    override fun open(dataSpec: DataSpec): Long {
        asked = dataSpec.uri
        instead = null
        isEnd = index.isEnd(dataSpec.position)
        if (!isEnd) return source.open(dataSpec)
        untilMs = nowMs() + LONGEST_MS
        val end = dataSpec.buildUpon().setLength(END_BYTES.toLong()).setCustomData(Spare).build()
        return orNothing(0) { source.open(end) }
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int = when {
        instead != null -> C.RESULT_END_OF_INPUT
        !isEnd -> source.read(buffer, offset, length)
        else -> orNothing(C.RESULT_END_OF_INPUT) {
            if (nowMs() > untilMs) throw SocketTimeoutException()
            source.read(buffer, offset, length)
        }
    }

    private inline fun <T> orNothing(nothing: T, what: () -> T): T = try {
        what()
    } catch (e: IOException) {
        if (isCancelled(e)) throw e
        DataSourceUtil.closeQuietly(source)
        instead = asked
        nothing
    }

    override fun getUri(): Uri? = instead ?: source.uri

    /**
     * Without the mark of the file. Media3 asks for the next place only if that is still the same (`If-Range`), and a host
     * that makes a new one for each answer would send all of the film again.
     */
    override fun getResponseHeaders(): Map<String, List<String>> =
        if (instead == null) withoutMark(source.responseHeaders) else emptyMap()
}

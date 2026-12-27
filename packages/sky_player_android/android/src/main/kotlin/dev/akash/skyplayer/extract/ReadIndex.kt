package dev.akash.skyplayer.extract

import androidx.media3.common.C
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekMap.SeekPoints
import androidx.media3.extractor.SeekPoint
import java.io.EOFException

/**
 * The index of a Matroska film that has none for us: it isn't there, or lies where the server doesn't begin. And that of an MP4
 * in fragments whose table can't be had ([FragmentedFilm]), which has no length then. It knows what has
 * been read of the film. A jump inside of that is as good as any, and one beyond it reads through to its place ([ReadThrough]).
 * So the film can be sought in from the first moment, for Media3 asks once.
 *
 * It lives as long as the open. Each extractor of the same film goes on with it, on its loader's thread, while the playback
 * thread asks.
 *
 * [readsThrough] is told how many bytes lie between what is known and the place of a jump, and throws where that is too much.
 */
internal class ReadIndex(val readsThrough: (bytes: Long) -> Unit = {}) : SeekMap {
    /** The times of key frames, and where the cluster of each begins. Both only go forward. */
    private var times = LongArray(256)
    private var places = LongArray(256)
    private var count = 0

    private var lengthUs = C.TIME_UNSET

    /** Where the first cluster begins, and where the last one ends, if anybody has said so. */
    private var firstAt = 0L
    private var endsAt: Long? = null

    /** The longest time from a key frame to the next so far. */
    private var longestUs = 0L

    /** An extractor has come to the first cluster. What is known stays, unless that belongs to another file. */
    @Synchronized
    fun begins(lengthUs: Long, firstAt: Long, endsAt: Long?) {
        val isSame = lengthUs == this.lengthUs && firstAt == this.firstAt &&
            (endsAt == null || this.endsAt == null || endsAt == this.endsAt)
        if (!isSame) {
            count = 0
            longestUs = 0
            this.endsAt = null
        }
        this.lengthUs = lengthUs
        this.firstAt = firstAt
        this.endsAt = endsAt ?: this.endsAt
    }

    /**
     * There is a key frame at [timeUs], [stepUs] behind the last one, in the cluster that begins at [place]. One a second is
     * enough: in some films, and in sound, each frame is one. Where a file's own clock jumps back, those behind that place
     * aren't found by their times. But the search still finds all others.
     */
    @Synchronized
    fun add(timeUs: Long, place: Long, stepUs: Long = 0) {
        longestUs = maxOf(longestUs, stepUs)
        if (count > 0 && (timeUs < times[count - 1] + LEAST_STEP_US || place < places[count - 1])) return
        if (count == times.size) {
            times = times.copyOf(count * 2)
            places = places.copyOf(count * 2)
        }
        times[count] = timeUs
        places[count] = place
        count++
    }

    /**
     * How long before a place the pictures have to come for one of them to be a key frame: by the longest step so far, for the
     * place is one that nobody has seen.
     */
    val leadUs: Long
        @Synchronized get() = (longestUs * 3 / 2).coerceIn(LEAST_LEAD_US, MOST_LEAD_US)

    /** As far as it is known. */
    val lastUs: Long
        @Synchronized get() = if (count == 0) 0 else times[count - 1]

    /** Whether nobody has read as far as to [timeUs]. */
    @Synchronized
    fun isBeyond(timeUs: Long): Boolean = count == 0 || timeUs > times[count - 1]

    /** How many bytes lie between what is known and [timeUs], as if each second had as many. In doubt too many. Not without a length. */
    @Synchronized
    fun bytesTo(timeUs: Long): Long {
        if (!isBeyond(timeUs)) return 0
        val fromUs = if (count == 0) 0 else times[count - 1]
        val from = if (count == 0) firstAt else places[count - 1]
        if (timeUs <= fromUs) return 0
        val endsAt = endsAt ?: return Long.MAX_VALUE
        return ((timeUs - fromUs).toDouble() / (lengthUs - fromUs).coerceAtLeast(1) * (endsAt - from)).toLong()
    }

    override fun isSeekable() = true

    @Synchronized
    override fun getDurationUs(): Long = lengthUs

    /**
     * A place that nobody has read yet counts as one where the film may begin. Or a fast jump, which goes to the nearest of
     * these, would end where the last known one is.
     */
    @Synchronized
    override fun getSeekPoints(timeUs: Long): SeekPoints {
        if (isBeyond(timeUs)) return SeekPoints(SeekPoint(timeUs, if (count == 0) firstAt else places[count - 1]))
        val found = times.binarySearch(timeUs, 0, count)
        val at = if (found >= 0) found else -found - 2
        if (at < 0) return SeekPoints(SeekPoint(timeUs, firstAt))
        val point = SeekPoint(times[at], places[at])
        return if (found >= 0) SeekPoints(point) else SeekPoints(point, SeekPoint(times[at + 1], places[at + 1]))
    }

    private companion object {
        const val LEAST_STEP_US = 1_000_000L
        const val LEAST_LEAD_US = 5_000_000L
        const val MOST_LEAD_US = 30_000_000L
    }
}

/**
 * What one extractor does for the [index]: it notes what it reads, and on the way to a place beyond that it throws away what
 * nobody will see. Media3 does so only where each sample is a key frame (`SampleQueue.sampleMetadata`). Of a film it would keep
 * and decode all pictures up to the place.
 */
internal class ReadThrough(private val index: ReadIndex) {
    /** Whether the film has no other index. */
    private var isNeeded = false

    /** Where the element begins that is read, and whether a connection broke in the middle of it. */
    private var elementAt = 0L
    private var isInside = false

    /** Where the cluster that is read begins. */
    private var clusterAt = UNKNOWN
    private var fileBytes = UNKNOWN

    /** The last key frame since the last jump. */
    private var keyUs = C.TIME_UNSET

    /** The place that it is on its way to, how much lies before that, and where the block ends that is thrown away. */
    private var targetUs = C.TIME_UNSET
    private var missing = 0L
    private var skipsTo = 0L

    /** The next element is about to be read, or the rest of one that broke off. */
    fun reads(input: ExtractorInput) {
        if (!isInside) elementAt = input.position
        isInside = true
        fileBytes = input.length
        val bytes = missing
        missing = 0
        if (bytes > 0) index.readsThrough(bytes)
    }

    fun hasRead() {
        isInside = false
    }

    /** The element that was begun last is a cluster of the film, and none that lies where something else should be. */
    fun clusterBegins() {
        clusterAt = elementAt
    }

    /**
     * There is no index for a film of [lengthUs], whose Segment has so many bytes behind [segmentAt]. What doesn't say how long
     * it is may be a channel.
     */
    fun indexOf(lengthUs: Long, segmentAt: Long, segmentBytes: Long): SeekMap {
        if (lengthUs == C.TIME_UNSET || clusterAt == UNKNOWN) return SeekMap.Unseekable(lengthUs)
        isNeeded = true
        val end = if (isSaid(segmentBytes)) segmentAt + segmentBytes else fileBytes
        index.begins(lengthUs, clusterAt, end.takeIf { it > clusterAt })
        return index
    }

    fun seeks(timeUs: Long) {
        isInside = false
        clusterAt = UNKNOWN
        keyUs = C.TIME_UNSET
        val isOnItsWay = isNeeded && index.isBeyond(timeUs)
        targetUs = if (isOnItsWay) timeUs else C.TIME_UNSET
        missing = if (isOnItsWay) index.bytesTo(timeUs) else 0
    }

    /** The track that counts has a key frame at [timeUs]. */
    fun keyFrame(timeUs: Long) {
        if (!isNeeded || clusterAt == UNKNOWN) return
        index.add(timeUs, clusterAt, stepUs = if (keyUs == C.TIME_UNSET) 0 else timeUs - keyUs)
        keyUs = timeUs
    }

    /**
     * Whether a block at [timeUs] lies too far before the place to be of use to anybody. Then its last [bytes] are to be
     * [skip]ped. The track that counts tells when the place is reached.
     */
    fun skips(timeUs: Long, isOfThatTrack: Boolean, input: ExtractorInput, bytes: Int): Boolean {
        if (targetUs == C.TIME_UNSET) return false
        if (timeUs < targetUs - index.leadUs) {
            skipsTo = input.position + bytes
            return true
        }
        if (isOfThatTrack && timeUs >= targetUs) targetUs = C.TIME_UNSET
        return false
    }

    /** In pieces that count: where a connection breaks, the next one goes on from there. */
    fun skip(input: ExtractorInput) {
        while (input.position < skipsTo) {
            if (input.skip((skipsTo - input.position).toInt()) == C.RESULT_END_OF_INPUT) throw EOFException()
        }
    }

    private companion object {
        const val UNKNOWN = -1L

        /** All ones stand for a size that nobody knew, in each of the eight lengths. Some leave a zero there. */
        fun isSaid(bytes: Long) = bytes > 0 && (1..8).none { bytes == (1L shl 7 * it) - 1 }
    }
}
